--!strict
-- Enemy spawning + AI. One 10 Hz loop drives every enemy (no per-enemy threads except short
-- attack sequences). Everything here is server-authoritative; clients only get EnemyFX events for
-- telegraphs/projectiles so attacks are readable and dodgeable.
--
-- Enemies are PERSONAL: each belongs to a run = one player's set of enemies in one zone
-- (ZoneService). The server spawns an invisible logic rig (EnemyModels.Rig) tagged "Enemy" with
-- OwnerUserId; only the owner's client builds and animates the visible body.
-- run = { Player, Folder, Alive, AlwaysAggro?, SpawnMinions?(count), Bounds? = { Center, Radius } }
-- Aggro: an enemy idles at home until its player comes within Zones.AggroRange (or immediately if
-- run.AlwaysAggro), and gives up + heals if dragged further than Zones.LeashRange from home.

local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Enemies = require(Shared.Config.Enemies)
local Zones = require(Shared.Config.Zones)
local World = require(Shared.Config.World)
local EnemyModels = require(Shared.EnemyModels)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local AnnouncementService = require(script.Parent.AnnouncementService)
local EnemyMoves = require(script.Parent.EnemyMoves)

local EnemyService = {}

EnemyService.Died = Signal.new() -- (model, def, run)

type State = {
	Def: any,
	Run: any,
	Scale: number,
	Humanoid: Humanoid,
	Root: BasePart,
	ReadyAt: number,
	Busy: boolean,
	LastMove: number,
	Enraged: boolean,
	AttackCount: number,
	Home: Vector3,
	Aggro: boolean,
	LastBossMove: string?,
	-- move statuses (set through the EnemyService.Stun/Freeze/Silence/Taunt/Lift/Banish API)
	DisabledUntil: number?, -- stunned / frozen / floating / banished: no AI, no attacks
	TauntUntil: number?, -- chasing a decoy instead of the player
	TauntPos: Vector3?,
}

local active: { [Model]: State } = {}
local TICK = 0.1
local MOVE_REFRESH = 0.3
local ARENA_HALF_WIDTH = World.PathHalfWidth - 20 -- side hills reach ~16 studs inside the walls

local function now(): number
	return os.clock()
end

local function targetRoot(run: any): BasePart?
	local character = run.Player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and root and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function groundY(state: State): number
	return state.Root.Position.Y - state.Root.Size.Y / 2 - state.Humanoid.HipHeight
end

local function fx(run: any, kind: string, ...: any)
	Net.Fire("EnemyFX", run.Player, kind, ...)
end

-- Set by TrialService: called when a hit would knock the player out; return true to cancel it
-- (Prism's Crystal Guard passive).
EnemyService.LethalGuard = nil :: ((player: Player) -> boolean)?
-- Set by TrialService: called after every hit that lands (Cosmic's Gravitational Force).
EnemyService.AfterHit = nil :: ((player: Player, run: any) -> ())?

local function hurtPlayer(run: any, amount: number)
	local character = run.Player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	-- turned to crystal (Crystallize / Crystal Guard): nothing gets through
	if (run.Player:GetAttribute("CrystalUntil") or 0) > workspace:GetServerTimeNow() then
		Net.Fire("DamageNumber", run.Player, root.Position + Vector3.new(0, 2.5, 0), 0, "C77DFF", "BLOCKED")
		return
	end
	-- mid dodge-roll (ZoneService sets DodgeUntil): the hit misses
	if (run.Player:GetAttribute("DodgeUntil") or 0) > workspace:GetServerTimeNow() then
		Net.Fire("DamageNumber", run.Player, root.Position + Vector3.new(0, 2.5, 0), 0, "9FE8FF", "DODGED")
		return
	end
	-- casting a mini-ultimate / ultimate (CombatService sets InvulnUntil): untouchable
	if (run.Player:GetAttribute("InvulnUntil") or 0) > workspace:GetServerTimeNow() then
		return
	end
	-- shield moves (Scrap Shield, Obsidian Armor): each hit uses up one charge
	local shieldHits = run.Player:GetAttribute("ShieldHits") or 0
	if shieldHits > 0 and (run.Player:GetAttribute("ShieldUntil") or 0) > workspace:GetServerTimeNow() then
		run.Player:SetAttribute("ShieldHits", shieldHits - 1)
		Net.Fire("DamageNumber", run.Player, root.Position + Vector3.new(0, 2.5, 0), 0, "D7DEE8", "BLOCKED")
		return
	end
	amount = math.max(1, math.floor(amount + 0.5))
	if amount >= humanoid.Health and EnemyService.LethalGuard and EnemyService.LethalGuard(run.Player) then
		Net.Fire("DamageNumber", run.Player, root.Position + Vector3.new(0, 2.5, 0), 0, "C77DFF", "CRYSTAL GUARD!")
		return
	end
	humanoid:TakeDamage(amount)
	Net.Fire("DamageNumber", run.Player, root.Position + Vector3.new(0, 2.5, 0), amount, "FF4D4D", `-{amount}`)
	if EnemyService.AfterHit and humanoid.Health > 0 then
		task.spawn(EnemyService.AfterHit, run.Player, run)
	end
end

-- Keep walk targets on the flat middle of the zone's path: never up the side hills or past the
-- invisible walls (enemy roots don't collide, so this is what keeps them in), and never into
-- the next/previous zone.
local function clampToArena(state: State, position: Vector3): Vector3
	-- runs with their own round arena (trial instances): stay inside the circle
	local bounds = state.Run.Bounds
	if bounds then
		local offset = Vector3.new(position.X - bounds.Center.X, 0, position.Z - bounds.Center.Z)
		if offset.Magnitude > bounds.Radius then
			offset = offset.Unit * bounds.Radius
		end
		return Vector3.new(bounds.Center.X + offset.X, position.Y, bounds.Center.Z + offset.Z)
	end
	local zone = state.Run.Zone
	local z = position.Z
	if zone then
		local startZ, endZ = World.ZoneRange(zone)
		z = math.clamp(z, endZ + 6, startZ - 6)
	end
	local cx = World.CenterX(z)
	local x = math.clamp(position.X, cx - ARENA_HALF_WIDTH, cx + ARENA_HALF_WIDTH)
	return Vector3.new(x, position.Y, z)
end

local function moveTo(state: State, position: Vector3, force: boolean?)
	local t = now()
	if force or t - state.LastMove >= MOVE_REFRESH then
		state.LastMove = t
		state.Humanoid:MoveTo(clampToArena(state, position))
	end
end

local function stop(state: State)
	state.Humanoid:MoveTo(state.Root.Position)
end

-- Turn to look at the target (standing enemies don't turn on their own).
local function face(state: State, target: Vector3)
	local from = state.Root.Position
	local dir = flat(target - from)
	if dir.Magnitude > 0.1 then
		state.Root.CFrame = CFrame.lookAt(from, from + dir)
	end
end

local function alive(state: State): boolean
	return state.Humanoid.Health > 0 and state.Root.Parent ~= nil
end

-- Alive AND not stunned / frozen / floating / banished. Attack windups check this right before
-- they land, so a stun (or an ultimate's freeze) cancels a swing that was already coming.
local function canAct(state: State): boolean
	return alive(state) and (state.DisabledUntil or 0) <= now()
end

-- Behaviours ------------------------------------------------------------------------

local function melee(state: State, target: BasePart, distance: number)
	local def = state.Def
	if distance <= def.AttackRange and now() >= state.ReadyAt then
		state.Busy = true
		stop(state)
		face(state, target.Position)
		if def.SpinRadius then
			-- spins in place: a red circle around itself
			local center = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
			fx(state.Run, "Pose", state.Root, "Spin", def.Windup + 0.4)
			EnemyMoves.Circle(state, center, def.SpinRadius, def.Windup, 1, { Color = def.ShotColor, Knock = def.KnockOnHit, Slow = def.SlowOnHit })
			task.delay(def.Windup + 0.3, function()
				state.ReadyAt = now() + def.AttackCooldown
				state.Busy = false
			end)
			return
		end
		fx(state.Run, "Windup", state.Root, def.Windup)
		task.delay(def.Windup, function()
			local t = targetRoot(state.Run)
			if canAct(state) and t and flat(t.Position - state.Root.Position).Magnitude <= def.AttackRange + 2 then
				hurtPlayer(state.Run, def.Damage * state.Scale)
				fx(state.Run, "Bite", t.Position)
				if def.SlowOnHit then
					EnemyMoves.Slow(state.Run.Player, def.SlowOnHit)
				end
				if def.KnockOnHit then
					EnemyMoves.Knock(state, state.Root.Position, def.KnockOnHit)
				end
			end
			state.ReadyAt = now() + def.AttackCooldown
			state.Busy = false
		end)
	else
		moveTo(state, target.Position)
	end
end

local function ranged(state: State, target: BasePart, distance: number)
	local def = state.Def
	-- turret: stays on its spot and keeps facing you
	stop(state)
	face(state, target.Position)
	if distance <= def.AttackRange and now() >= state.ReadyAt then
		state.Busy = true
		fx(state.Run, "Windup", state.Root, def.Windup)
		if def.Snipe then
			-- sniper: long red line(s) show the shot, then it fires down them (Shots > 1 = prism split)
			local start = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
			local base = flat(target.Position - start)
			local shots = def.Shots or 1
			for i = 1, shots do
				local angle = shots == 1 and 0 or math.rad((def.Spread or 20) * (i - (shots + 1) / 2))
				EnemyMoves.Line(state, start, CFrame.Angles(0, angle, 0) * base, def.AttackRange + 10, 3, def.Windup, 1, { Color = def.ShotColor or "BFEFFF", Slow = def.SlowOnHit })
			end
		elseif def.Bolts then
			-- calls bolts down on you: circles at your feet, one after another
			for i = 1, def.Bolts do
				task.delay((i - 1) * 0.45, function()
					local t = targetRoot(state.Run)
					if t and canAct(state) then
						EnemyMoves.Circle(state, Vector3.new(t.Position.X, groundY(state), t.Position.Z), 4.5, 0.85, 1, { Color = def.ShotColor or "FFE53B", Knock = def.KnockOnHit })
					end
				end)
			end
		end
		task.delay(def.Windup, function()
			local t = targetRoot(state.Run)
			if canAct(state) and t and not def.Snipe and not def.Bolts then
				local landing = Vector3.new(t.Position.X, groundY(state), t.Position.Z)
				local shots = def.Shots or 1
				local base = flat(landing - state.Root.Position)
				for i = 1, shots do
					local spot = landing
					if shots > 1 and base.Magnitude > 0.1 then
						-- fan of shots across your path
						local angle = math.rad((def.Spread or 20) * (i - (shots + 1) / 2))
						spot = Vector3.new(state.Root.Position.X, landing.Y, state.Root.Position.Z) + (CFrame.Angles(0, angle, 0) * base)
					end
					EnemyMoves.Lob(state, spot, 1, { Color = def.ShotColor, Pool = def.Pool, Slow = def.SlowOnHit, Radius = def.Pool and 4.5 or 4 })
				end
			end
			state.ReadyAt = now() + def.AttackCooldown
			state.Busy = false
		end)
	end
end

local function chargeOnce(state: State, target: BasePart, windup: number): boolean
	local def = state.Def
	stop(state)
	local dir = flat(target.Position - state.Root.Position)
	dir = dir.Magnitude > 0.1 and dir.Unit or state.Root.CFrame.LookVector
	face(state, state.Root.Position + dir)
	local length = def.AttackRange + 8
	local start = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
	fx(state.Run, "ChargeWarn", start, dir, length, windup)
	task.wait(windup)
	if not canAct(state) then
		return false
	end
	local speed = state.Humanoid.WalkSpeed
	state.Humanoid.WalkSpeed = 55
	moveTo(state, state.Root.Position + dir * length, true)
	local hit = false
	local started = now()
	while canAct(state) and now() - started < length / 55 + 0.2 do
		local t = targetRoot(state.Run)
		if not hit and t and (t.Position - state.Root.Position).Magnitude <= 6 then
			hit = true
			hurtPlayer(state.Run, def.Damage * state.Scale)
			fx(state.Run, "Bite", t.Position)
			if def.KnockOnHit then
				EnemyMoves.Knock(state, state.Root.Position - dir * 3, def.KnockOnHit)
			end
		end
		task.wait(0.05)
	end
	if not alive(state) then
		return false
	end
	state.Humanoid.WalkSpeed = speed
	if def.Trail then
		-- burning hoofprints along the lane
		for i = 1, 3 do
			EnemyMoves.Pool(state, start + dir * (length * i / 4), 4, 4, 0.3, def.Trail, def.SlowOnHit ~= nil)
		end
	end
	if def.EndSlam then
		-- skids to a stop and slams the ground
		fx(state.Run, "Pose", state.Root, "SlamRaise", 0.6)
		local center = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
		EnemyMoves.Circle(state, center, def.EndSlam, 0.6, 1, { Color = def.ShotColor or "C9A063", Slow = def.SlowOnHit })
		task.wait(0.7)
	end
	return true
end

local function charger(state: State, target: BasePart, distance: number)
	local def = state.Def
	if distance <= def.AttackRange and now() >= state.ReadyAt then
		state.Busy = true
		task.spawn(function()
			for i = 1, def.Charges or 1 do
				local t = targetRoot(state.Run)
				if not t or not chargeOnce(state, t, i == 1 and def.Windup or def.Windup * 0.6) then
					break
				end
			end
			state.ReadyAt = now() + def.AttackCooldown
			state.Busy = false
		end)
	else
		moveTo(state, target.Position)
	end
end

-- Digs under the ground (can't be hit), tunnels to you, then bursts up under your feet.
local function burrower(state: State, target: BasePart, distance: number)
	local def = state.Def
	local rig = state.Root.Parent :: Model
	if now() < state.ReadyAt then
		moveTo(state, target.Position)
		return
	end
	state.Busy = true
	task.spawn(function()
		fx(state.Run, "Pose", state.Root, "Burrow", 0.5)
		task.wait(0.5)
		if not alive(state) then
			return
		end
		rig:SetAttribute("Burrowed", true)
		local speed = state.Humanoid.WalkSpeed
		state.Humanoid.WalkSpeed = speed * 1.5
		local started = now()
		while alive(state) and now() - started < (def.BurrowSeconds or 3) do
			local t = targetRoot(state.Run)
			if not t or flat(t.Position - state.Root.Position).Magnitude <= 4 then
				break
			end
			moveTo(state, t.Position, true)
			task.wait(0.15)
		end
		stop(state)
		state.Humanoid.WalkSpeed = speed
		local spot = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
		EnemyMoves.Circle(state, spot, 5, 0.7, 1.2, { Color = def.ShotColor or "E0B470" })
		task.wait(0.7)
		if alive(state) then
			rig:SetAttribute("Burrowed", false)
			fx(state.Run, "Pose", state.Root, "Emerge", 0.45)
		end
		state.ReadyAt = now() + def.AttackCooldown
		state.Busy = false
	end)
end

-- Leaps onto where you're standing (red circle shows the landing).
local function leaper(state: State, target: BasePart, distance: number)
	local def = state.Def
	if distance <= def.AttackRange and now() >= state.ReadyAt then
		state.Busy = true
		stop(state)
		face(state, target.Position)
		local spot = Vector3.new(target.Position.X, groundY(state), target.Position.Z)
		EnemyMoves.Circle(state, spot, 5, def.Windup, 1, { Color = def.ShotColor or "6F8F3A", Slow = def.SlowOnHit })
		fx(state.Run, "Pose", state.Root, "Leap", def.Windup)
		task.delay(def.Windup * 0.35, function()
			if alive(state) then
				local speed = state.Humanoid.WalkSpeed
				state.Humanoid.WalkSpeed = 60
				moveTo(state, spot, true)
				task.delay(def.Windup * 0.65, function()
					if alive(state) then
						state.Humanoid.WalkSpeed = speed
					end
				end)
			end
		end)
		task.delay(def.Windup + 0.1, function()
			state.ReadyAt = now() + def.AttackCooldown
			state.Busy = false
		end)
	else
		moveTo(state, target.Position)
	end
end

-- Runs at you, swells up glowing, and explodes (taking itself out).
local function bomber(state: State, target: BasePart, distance: number)
	local def = state.Def
	if distance <= def.AttackRange then
		state.Busy = true
		stop(state)
		local center = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
		fx(state.Run, "Pose", state.Root, "Swell", def.Windup)
		EnemyMoves.Circle(state, center, def.BlastRadius or 9, def.Windup, 1.6, { Color = def.ShotColor or "FF7A1F",
			Pool = def.Pool })
		task.delay(def.Windup + 0.05, function()
			if alive(state) then
				state.Humanoid.Health = 0
			end
		end)
	else
		moveTo(state, target.Position)
	end
end

local SLAM_RADIUS = 18

local function enrageCheck(state: State)
	local def = state.Def
	local run = state.Run
	if not state.Enraged and state.Humanoid.Health <= state.Humanoid.MaxHealth * 0.5 then
		state.Enraged = true
		state.Humanoid.WalkSpeed = def.WalkSpeed * 1.3
		local rig = state.Root.Parent
		if rig then
			rig:SetAttribute("Enraged", true) -- clients play the enraged look
		end
		AnnouncementService.Notify(run.Player, `\u{1F525} The {def.DisplayName} is enraged!`, Color3.fromHex("FF4D4D"))
		fx(run, "Roar", state.Root)
		if run.SpawnMinions then
			run.SpawnMinions(3)
		end
	end
end

-- Bosses with a move list (Config.Enemies Moves) fight with EnemyMoves; walk toward you inside
-- their arena between moves.
local function movesBoss(state: State, target: BasePart, distance: number)
	local def = state.Def
	enrageCheck(state)
	local toward = target.Position
	local fromHome = flat(toward - state.Home)
	if fromHome.Magnitude > Zones.BossArenaRange then
		toward = state.Home + fromHome.Unit * Zones.BossArenaRange
	end
	if now() < state.ReadyAt then
		if distance > 14 then
			moveTo(state, toward)
		else
			stop(state)
			face(state, target.Position)
		end
		return
	end
	state.Busy = true
	face(state, target.Position)
	local busy = EnemyMoves.BossTurn(state, target, distance)
	local cooldown = def.AttackCooldown * (state.Enraged and 0.65 or 1)
	task.delay(busy, function()
		state.ReadyAt = now() + cooldown
		state.Busy = false
	end)
end

local function boss(state: State, target: BasePart, distance: number)
	local def = state.Def
	local run = state.Run
	if def.Moves then
		movesBoss(state, target, distance)
		return
	end
	enrageCheck(state)
	-- walk toward you, but never out of its arena
	local toward = target.Position
	local fromHome = flat(toward - state.Home)
	if fromHome.Magnitude > Zones.BossArenaRange then
		toward = state.Home + fromHome.Unit * Zones.BossArenaRange
	end
	if distance > SLAM_RADIUS - 4 then
		moveTo(state, toward)
	else
		stop(state)
		face(state, target.Position)
	end
	if now() < state.ReadyAt then
		return
	end
	state.Busy = true
	face(state, target.Position)
	state.AttackCount += 1
	local cooldown = def.AttackCooldown * (state.Enraged and 0.7 or 1)
	local windup = def.Windup * (state.Enraged and 0.8 or 1)

	if state.Enraged and state.AttackCount % 4 == 0 and run.SpawnMinions and run.Alive < 6 then
		-- summon
		fx(run, "Roar", state.Root)
		run.SpawnMinions(2)
		state.ReadyAt = now() + cooldown
		state.Busy = false
	elseif distance <= SLAM_RADIUS then
		-- ground slam: red circle, then a shockwave
		stop(state)
		local center = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z)
		fx(run, "SlamWarn", center, SLAM_RADIUS, windup)
		task.delay(windup, function()
			if canAct(state) then
				fx(run, "Slam", center, SLAM_RADIUS)
				local t = targetRoot(run)
				if t and flat(t.Position - center).Magnitude <= SLAM_RADIUS then
					hurtPlayer(run, def.Damage * 1.4 * state.Scale)
				end
			end
			state.ReadyAt = now() + cooldown
			state.Busy = false
		end)
	else
		-- thorn volley: 5 seeds fanned toward the player, each landing spot marked
		fx(run, "Windup", state.Root, 0.6)
		task.delay(0.6, function()
			local t = targetRoot(run)
			if canAct(state) and t then
				local origin = state.Root.Position + Vector3.new(0, 5, 0)
				local toTarget = flat(t.Position - state.Root.Position)
				local distanceToTarget = math.clamp(toTarget.Magnitude, 10, 60)
				local base = toTarget.Magnitude > 0.1 and toTarget.Unit or state.Root.CFrame.LookVector
				local hitOnce = false
				for _, degrees in { -24, -12, 0, 12, 24 } do
					local dir = (CFrame.Angles(0, math.rad(degrees), 0) * base)
					local landing = Vector3.new(state.Root.Position.X, groundY(state), state.Root.Position.Z) + dir * distanceToTarget
					local travel = (landing - origin).Magnitude / (def.ProjectileSpeed or 50)
					fx(run, "Seed", origin, landing, travel, 1.8)
					task.delay(travel, function()
						local now2 = targetRoot(run)
						if not hitOnce and now2 and flat(now2.Position - landing).Magnitude <= 4.5 then
							hitOnce = true
							hurtPlayer(run, def.Damage * 0.6 * state.Scale)
						end
					end)
				end
			end
			state.ReadyAt = now() + cooldown
			state.Busy = false
		end)
	end
end

local BEHAVIOURS: { [string]: (State, BasePart, number) -> () } = {
	Melee = melee,
	Ranged = ranged,
	Charger = charger,
	Boss = boss,
	Burrower = burrower,
	Leaper = leaper,
	Bomber = bomber,
}

-- Public API -----------------------------------------------------------------------

-- Spawn an enemy standing on groundCf (position = ground point, rotation = facing).
function EnemyService.Spawn(enemyId: string, groundCf: CFrame, scale: number, run: any): Model?
	local def = Enemies.Get(enemyId)
	if not def then
		warn(`EnemyService: unknown enemy {enemyId}`)
		return nil
	end
	local model = EnemyModels.Rig(enemyId)
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	humanoid.MaxHealth = math.floor(def.Health * scale)
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = def.WalkSpeed
	model:SetAttribute("EnemyId", enemyId)
	model:SetAttribute("OwnerUserId", run.Player.UserId)
	model:SetAttribute("Scale", scale)
	if def.Kind == "Boss" then
		model:SetAttribute("IsBoss", true)
	end
	model:PivotTo(groundCf * CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	model.Parent = run.Folder
	root:SetNetworkOwner(nil)
	root.CollisionGroup = "Enemies"
	CollectionService:AddTag(model, "Enemy")

	local state: State = {
		Def = def,
		Run = run,
		Scale = scale,
		Humanoid = humanoid,
		Root = root,
		ReadyAt = now() + 1 + math.random(),
		Busy = false,
		LastMove = 0,
		Enraged = false,
		AttackCount = 0,
		Home = groundCf.Position,
		Aggro = run.AlwaysAggro == true,
	}
	active[model] = state
	model:SetAttribute("Aggro", state.Aggro)
	run.Alive += 1
	fx(run, "Spawn", groundCf.Position, def.Size)

	-- getting hit from outside aggro range still wakes it up
	local lastHealth = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < lastHealth and not state.Aggro then
			state.Aggro = true
			model:SetAttribute("Aggro", true)
		end
		lastHealth = health
	end)

	humanoid.Died:Connect(function()
		if not active[model] then
			return
		end
		active[model] = nil
		run.Alive -= 1
		CollectionService:RemoveTag(model, "Enemy")
		fx(run, "Death", root.Position, def.Size)
		EnemyService.Died:Fire(model, def, run)
		task.delay(0.4, function()
			model:Destroy()
		end)
	end)
	return model
end

-- Is this run's boss awake and fighting? (ZoneService uses it for the BossFight flag)
function EnemyService.BossActive(run: any): (boolean, Vector3?)
	for _, state in active do
		if state.Run == run and state.Def.Kind == "Boss" and state.Aggro and alive(state) then
			return true, state.Root.Position
		end
	end
	return false, nil
end

-- Gravitational Force: every live enemy of `run` within radius of `center` floats up for `seconds`
-- (frozen, can't act), then crashes down taking `fraction` of its max health (bosses less).
function EnemyService.Float(run: any, center: Vector3, radius: number, seconds: number, fraction: number): number
	local count = 0
	for model, state in active do
		if state.Run == run and alive(state) and flat(state.Root.Position - center).Magnitude <= radius then
			count += 1
			state.Busy = true
			stop(state)
			local root = state.Root
			local home = root.CFrame
			root.Anchored = true
			model:SetAttribute("Floating", true)
			TweenService:Create(root, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = home + Vector3.new(0, 14, 0) }):Play()
			task.delay(seconds, function()
				if not alive(state) then
					return
				end
				local slam = TweenService:Create(root, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = home })
				slam:Play()
				slam.Completed:Wait()
				root.Anchored = false
				model:SetAttribute("Floating", nil)
				if alive(state) then
					local share = state.Def.Kind == "Boss" and fraction * 0.4 or fraction
					state.Humanoid:TakeDamage(state.Humanoid.MaxHealth * share)
					fx(run, "Death", root.Position, state.Def.Size * 0.5) -- dust burst on the crash
				end
				state.ReadyAt = now() + 1
				state.Busy = false
			end)
		end
	end
	return count
end

-- Move statuses (fruit moves, see CombatMechanics) ------------------------------------------------
-- All of these work on one enemy model and return false when it isn't a live enemy of ours (or,
-- for Lift / Banish, when it's a boss: bosses are too big to toss around). Client visuals read the
-- attributes: Stunned / Frozen / Floating / Banished / Silenced / Taunted (+ StatusUntil = server time).

local function statusAttr(model: Model, name: string, seconds: number)
	model:SetAttribute(name, true)
	model:SetAttribute(name .. "Until", workspace:GetServerTimeNow() + seconds)
	task.delay(seconds, function()
		if model.Parent and (model:GetAttribute(name .. "Until") or 0) <= workspace:GetServerTimeNow() + 0.05 then
			model:SetAttribute(name, nil)
		end
	end)
end

-- Stops the enemy's AI and attacks for `seconds` (a stun refreshes, never shortens).
local function disable(state: State, seconds: number)
	local untilTime = now() + seconds
	if (state.DisabledUntil or 0) < untilTime then
		state.DisabledUntil = untilTime
	end
	stop(state)
end

function EnemyService.IsBoss(model: Model): boolean
	local state = active[model]
	return state ~= nil and state.Def.Kind == "Boss"
end

-- Stunned: frozen in place, can't attack (a windup in progress is cancelled).
function EnemyService.Stun(model: Model, seconds: number): boolean
	local state = active[model]
	if not state or not alive(state) or seconds <= 0 then
		return false
	end
	disable(state, seconds)
	statusAttr(model, "Stunned", seconds)
	return true
end

-- Ultimate freeze: like a stun, but the body is pinned completely (anchored) so it hangs
-- mid-motion for the cinematic. Returns how many enemies froze.
function EnemyService.Freeze(player: Player, center: Vector3, radius: number, seconds: number): number
	local count = 0
	for model, state in active do
		if state.Run.Player == player and alive(state) and flat(state.Root.Position - center).Magnitude <= radius then
			count += 1
			disable(state, seconds)
			statusAttr(model, "Frozen", seconds)
			if not state.Root.Anchored then
				state.Root.Anchored = true
				task.delay(seconds, function()
					if state.Root.Parent and model:GetAttribute("Floating") ~= true and model:GetAttribute("Banished") ~= true then
						state.Root.Anchored = false
					end
				end)
			end
		end
	end
	return count
end

-- Silenced: can still move, can't start an attack.
function EnemyService.Silence(model: Model, seconds: number): boolean
	local state = active[model]
	if not state or not alive(state) then
		return false
	end
	state.ReadyAt = math.max(state.ReadyAt, now() + seconds)
	statusAttr(model, "Silenced", seconds)
	return true
end

-- Taunted: walks to `position` (a decoy) instead of fighting you.
function EnemyService.Taunt(model: Model, position: Vector3, seconds: number): boolean
	local state = active[model]
	if not state or not alive(state) or state.Def.Kind == "Boss" then
		return false
	end
	state.TauntUntil = now() + seconds
	state.TauntPos = position
	statusAttr(model, "Taunted", seconds)
	return true
end

-- Lifted: floats `height` studs up for `seconds` (helpless), then slams down; onLand(model) runs on
-- the landing (the caller deals the crash damage). Bosses can't be lifted.
function EnemyService.Lift(model: Model, seconds: number, height: number, onLand: ((Model) -> ())?): boolean
	local state = active[model]
	if not state or not alive(state) or state.Def.Kind == "Boss" or model:GetAttribute("Floating") or model:GetAttribute("Banished") then
		return false
	end
	disable(state, seconds + 0.3)
	local root = state.Root
	local home = root.CFrame
	root.Anchored = true
	statusAttr(model, "Floating", seconds + 0.25)
	TweenService:Create(root, TweenInfo.new(math.min(0.5, seconds * 0.5), Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = home + Vector3.new(0, height, 0) }):Play()
	task.delay(seconds, function()
		if not alive(state) then
			return
		end
		local slam = TweenService:Create(root, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = home })
		slam:Play()
		slam.Completed:Wait()
		if model:GetAttribute("Frozen") ~= true then
			root.Anchored = false
		end
		model:SetAttribute("Floating", nil)
		if alive(state) then
			fx(state.Run, "Death", root.Position, state.Def.Size * 0.4) -- dust burst on the crash
			if onLand then
				onLand(model)
			end
		end
	end)
	return true
end

-- Banished: pulled into the void for `seconds` (gone: can't act or be hit), then dropped back
-- where it was; onReturn(model) runs when it reappears (the caller deals the return damage).
-- Bosses can't be banished.
function EnemyService.Banish(model: Model, seconds: number, onReturn: ((Model) -> ())?): boolean
	local state = active[model]
	if not state or not alive(state) or state.Def.Kind == "Boss" or model:GetAttribute("Banished") then
		return false
	end
	disable(state, seconds + 0.2)
	local root = state.Root
	local home = root.CFrame
	root.Anchored = true
	model:SetAttribute("Burrowed", true) -- CombatService.canHit: can't be hit while gone
	statusAttr(model, "Banished", seconds)
	root.CFrame = home - Vector3.new(0, 60, 0) -- out of sight under the map
	task.delay(seconds, function()
		if not root.Parent then
			return
		end
		root.CFrame = home
		if model:GetAttribute("Frozen") ~= true then
			root.Anchored = false
		end
		model:SetAttribute("Burrowed", false)
		model:SetAttribute("Banished", nil)
		if alive(state) and onReturn then
			onReturn(model)
		end
	end)
	return true
end

-- Every live enemy model of this player's runs (summons and zones look for targets here too).
function EnemyService.EnemiesOf(player: Player): { Model }
	local list = {}
	for model, state in active do
		if state.Run.Player == player and alive(state) then
			table.insert(list, model)
		end
	end
	return list
end

function EnemyService.ClearRun(run: any)
	for model, state in active do
		if state.Run == run then
			active[model] = nil
			model:Destroy()
		end
	end
	run.Alive = 0
end

function EnemyService.Init()
	EnemyMoves.Init({
		Hurt = hurtPlayer,
		Fx = fx,
		Target = targetRoot,
		Ground = function(state)
			return groundY(state)
		end,
		Alive = function(state)
			return canAct(state) -- boss moves stop landing while the boss is stunned / frozen
		end,
		Face = function(state, at)
			face(state, at)
		end,
		MoveTo = function(state, at, force)
			moveTo(state, at, force)
		end,
		Stop = function(state)
			stop(state)
		end,
	})
end

function EnemyService.Start()
	task.spawn(function()
		while true do
			task.wait(TICK)
			for model, state in active do
				if alive(state) and not state.Busy and (state.DisabledUntil or 0) <= now() then
					local target = targetRoot(state.Run)
					if (state.TauntUntil or 0) > now() and state.TauntPos then
						-- chasing a decoy (Sand Decoy): walk to it, no attacks
						moveTo(state, state.TauntPos)
						state.ReadyAt = math.max(state.ReadyAt, now() + 0.3)
						continue
					end
					if target then
						local distance = flat(target.Position - state.Root.Position).Magnitude
						local isBoss = state.Def.Kind == "Boss"
						local reach = isBoss and Zones.BossArenaRange + 15 or Zones.ChaseRange
						local targetFromHome = flat(target.Position - state.Home).Magnitude
						-- passive runs (zone already cleared) only wake up when hit (see the HealthChanged hook)
						if not state.Aggro and not state.Run.Passive and (state.Run.AlwaysAggro or distance <= Zones.AggroRange) and (state.Run.AlwaysAggro or targetFromHome <= reach) then
							state.Aggro = true
							model:SetAttribute("Aggro", true)
							if isBoss then
								fx(state.Run, "Roar", state.Root)
								AnnouncementService.Notify(state.Run.Player, `\u{1F451} The {state.Def.DisplayName} awakens!`, Color3.fromHex("FFC21A"))
							end
						elseif state.Aggro and not state.Run.AlwaysAggro and (targetFromHome > reach or flat(state.Root.Position - state.Home).Magnitude > Zones.LeashRange) then
							-- dragged too far: give up, walk home and heal
							state.Aggro = false
							model:SetAttribute("Aggro", false)
							state.Humanoid.Health = state.Humanoid.MaxHealth
						end
						if state.Aggro then
							local ok, err = pcall(BEHAVIOURS[state.Def.Kind], state, target, distance)
							if not ok then
								warn("EnemyService AI error:", err)
							end
						elseif flat(state.Root.Position - state.Home).Magnitude > 3 then
							moveTo(state, state.Home)
						end
					else
						stop(state)
					end
				end
			end
		end
	end)
end

return EnemyService
