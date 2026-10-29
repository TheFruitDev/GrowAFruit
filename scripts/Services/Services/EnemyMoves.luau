--!strict
-- Attack kit for zone 2+ enemies and the boss move sets. Every attack is telegraphed (red / colored
-- shape on the ground for its wind-up), then resolved on the server with a simple distance check,
-- so they are fair and dodgeable. EnemyService injects its helpers with EnemyMoves.Init(ctx).
--
-- Primitives:  Circle(center, radius) | Ring(center, inner..outer) | Line(start, dir, length, width)
--              Lob (arcing projectile, optional puddle) | Pool (puddle that hurts over time)
-- Options on hits: Slow = seconds (frost), Knock = push power (away from the attack's center;
-- negative pulls in), Pool = { Radius, Duration, Dps, Color, Slow? }.
--
-- Bosses list their moves in Config.Enemies (def.Moves); BossTurn picks one each turn.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local EnemyMoves = {}

type Ctx = {
	Hurt: (run: any, amount: number) -> (),
	Fx: (run: any, kind: string, ...any) -> (),
	Target: (run: any) -> BasePart?,
	Ground: (state: any) -> number,
	Alive: (state: any) -> boolean,
	Face: (state: any, at: Vector3) -> (),
	MoveTo: (state: any, at: Vector3, force: boolean?) -> (),
	Stop: (state: any) -> (),
}

local ctx: Ctx
local pools: { { Run: any, Center: Vector3, Radius: number, Until: number, Dps: number, Slow: boolean? } } = {}

local RED = "FF3B3B"

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function pose(state: any, name: string, duration: number)
	ctx.Fx(state.Run, "Pose", state.Root, name, duration)
end

local function damage(state: any, mult: number)
	ctx.Hurt(state.Run, state.Def.Damage * mult * state.Scale)
end

function EnemyMoves.Slow(player: Player, seconds: number)
	player:SetAttribute("SlowUntil", math.max(player:GetAttribute("SlowUntil") or 0, Workspace:GetServerTimeNow() + seconds))
end

-- Push the player away from `from` (negative power pulls toward it). Applied by their client.
function EnemyMoves.Knock(state: any, from: Vector3, power: number)
	local t = ctx.Target(state.Run)
	if not t then
		return
	end
	local dir = flat(t.Position - from)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, 1)
	ctx.Fx(state.Run, "Knock", dir * power + Vector3.new(0, math.abs(power) * 0.35, 0))
end

local function onHit(state: any, opts: any?, from: Vector3?)
	if opts and opts.Slow then
		EnemyMoves.Slow(state.Run.Player, opts.Slow)
	end
	if opts and opts.Knock and from then
		EnemyMoves.Knock(state, from, opts.Knock)
	end
end

-- Ground point under the player right now (where most attacks aim).
local function playerSpot(state: any): Vector3?
	local t = ctx.Target(state.Run)
	return t and Vector3.new(t.Position.X, ctx.Ground(state), t.Position.Z)
end

function EnemyMoves.Pool(state: any, center: Vector3, radius: number, duration: number, dpsMult: number, color: string, slow: boolean?)
	ctx.Fx(state.Run, "Pool", { Center = center, Radius = radius, Duration = duration, Color = color })
	table.insert(pools, { Run = state.Run, Center = center, Radius = radius, Until = os.clock() + duration, Dps = state.Def.Damage * dpsMult * state.Scale, Slow = slow })
end

-- Telegraphed circle; returns immediately (hit lands after windup).
function EnemyMoves.Circle(state: any, center: Vector3, radius: number, windup: number, mult: number, opts: any?)
	local color = opts and opts.Color or RED
	ctx.Fx(state.Run, "Tele", { Shape = "Circle", Center = center, Radius = radius, Windup = windup, Color = opts and opts.TeleColor or RED })
	task.delay(windup, function()
		if not ctx.Alive(state) then
			return
		end
		ctx.Fx(state.Run, "Hit", { Shape = "Circle", Center = center, Radius = radius, Color = color })
		local t = ctx.Target(state.Run)
		if t and flat(t.Position - center).Magnitude <= radius then
			damage(state, mult)
			onHit(state, opts, center)
		end
		if opts and opts.Pool then
			EnemyMoves.Pool(state, center, opts.Pool.Radius or radius, opts.Pool.Duration, opts.Pool.Dps, opts.Pool.Color, opts.Pool.Slow)
		end
	end)
end

function EnemyMoves.Ring(state: any, center: Vector3, inner: number, outer: number, windup: number, mult: number, opts: any?)
	ctx.Fx(state.Run, "Tele", { Shape = "Ring", Center = center, Inner = inner, Outer = outer, Windup = windup, Color = RED })
	task.delay(windup, function()
		if not ctx.Alive(state) then
			return
		end
		ctx.Fx(state.Run, "Hit", { Shape = "Ring", Center = center, Inner = inner, Outer = outer, Color = opts and opts.Color or "FF8A3D" })
		local t = ctx.Target(state.Run)
		local d = t and flat(t.Position - center).Magnitude
		if d and d >= inner and d <= outer then
			damage(state, mult)
			onHit(state, opts, center)
		end
	end)
end

function EnemyMoves.Line(state: any, start: Vector3, dir: Vector3, length: number, width: number, windup: number, mult: number, opts: any?)
	dir = flat(dir).Unit
	ctx.Fx(state.Run, "Tele", { Shape = "Line", Start = start, Dir = dir, Length = length, Width = width, Windup = windup, Color = RED })
	task.delay(windup, function()
		if not ctx.Alive(state) then
			return
		end
		ctx.Fx(state.Run, "Hit", { Shape = "Line", Start = start, Dir = dir, Length = length, Width = width, Color = opts and opts.Color or "FFFFFF" })
		local t = ctx.Target(state.Run)
		if t then
			local rel = flat(t.Position - start)
			local along = rel:Dot(dir)
			local side = (rel - dir * along).Magnitude
			if along >= -1 and along <= length and side <= width / 2 + 1 then
				damage(state, mult)
				local sideways = rel - dir * along
				local nudge = sideways.Magnitude > 0.05 and sideways.Unit or dir
				onHit(state, opts, start + dir * along - nudge * 0.5) -- knock away from the line
			end
		end
		if opts and opts.Pool then
			local count = math.max(2, math.floor(length / 14))
			for i = 1, count do
				EnemyMoves.Pool(state, start + dir * (length * i / (count + 1)), opts.Pool.Radius, opts.Pool.Duration, opts.Pool.Dps, opts.Pool.Color, opts.Pool.Slow)
			end
		end
	end)
end

-- Arcing projectile at a ground point. Hits if you're still within 4 studs when it lands.
function EnemyMoves.Lob(state: any, landing: Vector3, mult: number, opts: any?)
	local origin = state.Root.Position + Vector3.new(0, (state.Def.Size or 3) * 0.4, 0)
	local speed = state.Def.ProjectileSpeed or 45
	local travel = math.max(0.45, (landing - origin).Magnitude / speed)
	local radius = opts and opts.Radius or 4
	ctx.Fx(state.Run, "Lob", { Origin = origin, Landing = landing, Travel = travel, Size = opts and opts.Size or 1.2, Color = opts and opts.Color or "7A4A26", MarkerRadius = radius })
	task.delay(travel, function()
		local t = ctx.Target(state.Run)
		if t and flat(t.Position - landing).Magnitude <= radius then
			damage(state, mult)
			onHit(state, opts, landing)
		end
		if opts and opts.Pool and state.Run.Folder.Parent then
			EnemyMoves.Pool(state, landing, opts.Pool.Radius, opts.Pool.Duration, opts.Pool.Dps, opts.Pool.Color, opts.Pool.Slow)
		end
	end)
end

-- Boss moves ------------------------------------------------------------------------------------
-- Each returns how long the boss is busy (seconds) before its cooldown starts.

local Moves: { [string]: (state: any, target: BasePart, distance: number) -> number } = {}

-- Dune Wyrm: dives underground (can't be hit), erupts under you 3 times, then resurfaces there.
Moves.Erupt = function(state, target, _distance)
	local count = state.Enraged and 4 or 3
	local rig = state.Root.Parent
	pose(state, "Burrow", 0.6)
	rig:SetAttribute("Burrowed", true)
	ctx.Stop(state)
	local last = state.Root.Position
	for i = 1, count do
		task.delay(0.6 + (i - 1) * 0.85, function()
			local spot = playerSpot(state)
			if spot and ctx.Alive(state) then
				last = spot
				EnemyMoves.Circle(state, spot, 8, 0.85, 1.1, { Color = "E0B470" })
			end
		end)
	end
	local total = 0.6 + count * 0.85 + 0.3
	task.delay(total, function()
		if ctx.Alive(state) then
			-- resurface where the last eruption hit (inside its arena)
			local home = state.Home
			local offset = flat(last - home)
			if offset.Magnitude > 38 then
				last = home + offset.Unit * 38
			end
			state.Root.CFrame = CFrame.new(last.X, state.Root.Position.Y, last.Z) * state.Root.CFrame.Rotation
			rig:SetAttribute("Burrowed", false)
			pose(state, "Emerge", 0.5)
		end
	end)
	return total + 0.5
end

-- Dune Wyrm: sprays sand balls in two rings around itself; stand between them.
Moves.SandRing = function(state, _target, _distance)
	pose(state, "Cast", 0.8)
	ctx.Stop(state)
	local center = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	task.delay(0.8, function()
		if not ctx.Alive(state) then
			return
		end
		for ringIndex, radius in { 12, 26 } do
			local n = ringIndex == 1 and 10 or 16
			for i = 1, n do
				local a = (i / n) * math.pi * 2 + ringIndex * 0.3
				EnemyMoves.Lob(state, center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius), 0.7, { Color = "E0B470", Radius = 4.5, Size = 1.6 })
			end
		end
	end)
	return 2.2
end

-- Sweeping lines fanned toward you (sand blades / frost waves / tidal surge).
local function fanLines(state: any, target: BasePart, count: number, spreadDeg: number, width: number, length: number, windup: number, mult: number, opts: any?)
	pose(state, "Cast", windup)
	ctx.Stop(state)
	ctx.Face(state, target.Position)
	local start = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	local base = flat(target.Position - start)
	base = base.Magnitude > 0.1 and base.Unit or state.Root.CFrame.LookVector
	for i = 1, count do
		local angle = count == 1 and 0 or math.rad(-spreadDeg / 2 + spreadDeg * (i - 1) / (count - 1))
		local dir = CFrame.Angles(0, angle, 0) * base
		EnemyMoves.Line(state, start, dir, length, width, windup, mult, opts)
	end
	return windup + 0.5
end

Moves.SandBlades = function(state, target, _distance)
	return fanLines(state, target, state.Enraged and 5 or 3, 50, 5, 60, 1.0, 1.0, { Color = "F0D28A" })
end

-- Murk Hydra: three heads spit poison that leaves puddles around you.
Moves.PoisonSpit = function(state, target, _distance)
	pose(state, "Windup", 0.6)
	ctx.Stop(state)
	ctx.Face(state, target.Position)
	task.delay(0.6, function()
		local spot = playerSpot(state)
		if not spot or not ctx.Alive(state) then
			return
		end
		local n = state.Enraged and 5 or 3
		for i = 1, n do
			local off = i == 1 and Vector3.zero or Vector3.new(math.random(-9, 9), 0, math.random(-9, 9))
			EnemyMoves.Lob(state, spot + off, 0.8, { Color = "8CE65C", Radius = 5, Size = 2,
				Pool = { Radius = 6, Duration = 5, Dps = 0.25, Color = "7FD957" } })
		end
	end)
	return 1.4
end

-- Murk Hydra: a huge wave straight at you.
Moves.Tidal = function(state, target, _distance)
	return fanLines(state, target, 1, 0, 16, 75, 1.3, 1.6, { Color = "5FD0F5" })
end

-- Lots of small circles raining around you; every third one right on you.
local function rain(state: any, count: number, radius: number, spread: number, windup: number, mult: number, opts: any)
	pose(state, "Cast", 1.2)
	ctx.Stop(state)
	local n = state.Enraged and math.floor(count * 1.5) or count
	for i = 1, n do
		task.delay(0.3 + i * 0.16, function()
			local spot = playerSpot(state)
			if spot and ctx.Alive(state) then
				local off = i % 3 == 0 and Vector3.zero or Vector3.new(math.random(-spread, spread), 0, math.random(-spread, spread))
				EnemyMoves.Circle(state, spot + off, radius, windup, mult, opts)
			end
		end)
	end
	return 0.5 + n * 0.16 + windup
end

-- Frost Giant: icicles rain around you (each hit slows).
Moves.IcicleRain = function(state, _target, _distance)
	return rain(state, 9, 4.5, 14, 1.0, 0.7, { Color = "BFEFFF", Slow = 2 })
end

-- Crystal Queen: crystal shards rain down.
Moves.ShardStorm = function(state, _target, _distance)
	return rain(state, 10, 5, 16, 0.95, 0.8, { Color = "C77DFF" })
end

-- Storm Roc: lightning strikes all around you.
Moves.LightningStorm = function(state, _target, _distance)
	return rain(state, 12, 5, 18, 0.8, 0.8, { Color = "FFE53B" })
end

-- Crystal Queen: prism beams sweep around her one after another.
Moves.PrismBeams = function(state, target, _distance)
	pose(state, "Cast", 2.4)
	ctx.Stop(state)
	ctx.Face(state, target.Position)
	local start = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	local base = flat(target.Position - start)
	local baseAngle = math.atan2(base.Z, base.X)
	local n = state.Enraged and 12 or 8
	local direction = math.random() < 0.5 and 1 or -1
	for i = 0, n - 1 do
		task.delay(i * 0.25, function()
			if ctx.Alive(state) then
				local a = baseAngle + direction * i * math.rad(30)
				EnemyMoves.Line(state, start, Vector3.new(math.cos(a), 0, math.sin(a)), 55, 4, 0.9, 0.9, { Color = state.Def.MoveColor or "E6CCFF" })
			end
		end)
	end
	return n * 0.25 + 1
end

-- Crystal Queen: a crystal prison closes around you (stay INSIDE the ring)... then the middle
-- shatters (get OUT). Two quick decisions.
Moves.CrystalPrison = function(state, _target, _distance)
	pose(state, "Cast", 1.2)
	ctx.Stop(state)
	local spot = playerSpot(state)
	if not spot then
		return 0.5
	end
	EnemyMoves.Ring(state, spot, 6, 18, 1.1, 1.2, { Color = "C77DFF" })
	task.delay(1.3, function()
		if ctx.Alive(state) then
			EnemyMoves.Circle(state, spot, 6, 0.75, 1.4, { Color = "7FE3FF" })
		end
	end)
	return 2.3
end

-- Storm Roc: gusts fan out and blow you away.
Moves.GaleWave = function(state, target, _distance)
	return fanLines(state, target, state.Enraged and 7 or 5, 80, 7, 60, 1.0, 0.8, { Color = "DDF3F7", Knock = 70 })
end

-- Storm Roc / Void Emperor: leaps into the air and crashes down on you.
Moves.Dive = function(state, _target, _distance)
	local spot = playerSpot(state)
	if not spot then
		return 0.5
	end
	ctx.Stop(state)
	pose(state, "Leap", 1.3)
	EnemyMoves.Circle(state, spot, 12, 1.3, 1.5, { Color = state.Def.MoveColor or "FFFFFF", Knock = 55 })
	task.delay(0.45, function()
		if ctx.Alive(state) then
			local humanoid = state.Humanoid
			local speed = humanoid.WalkSpeed
			humanoid.WalkSpeed = 80
			ctx.MoveTo(state, spot, true)
			task.delay(0.85, function()
				if humanoid.Parent then
					humanoid.WalkSpeed = speed
				end
			end)
		end
	end)
	return 1.8
end

-- Void Emperor: a gravity well drags you toward it, then implodes. Sprint away!
Moves.GravityWell = function(state, _target, _distance)
	pose(state, "Cast", 2.6)
	ctx.Stop(state)
	local center = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	EnemyMoves.Circle(state, center, 16, 2.6, 2, { Color = state.Def.MoveColor or "9B6BFF" })
	for i = 1, 9 do
		task.delay(i * 0.26, function()
			if ctx.Alive(state) then
				EnemyMoves.Knock(state, center, -18) -- pull
			end
		end)
	end
	return 3.1
end

Moves.FrostWave = function(state, target, _distance)
	return fanLines(state, target, state.Enraged and 5 or 3, 70, 6, 55, 1.0, 1.0, { Color = "9FE3FF", Slow = 2.5 })
end

-- Big slam around the boss (frost version slows).
Moves.FreezeSlam = function(state, _target, _distance)
	pose(state, "SlamRaise", 1.1)
	ctx.Stop(state)
	local center = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	EnemyMoves.Circle(state, center, 20, 1.1, 1.4, { Color = "BFEFFF", Slow = 3 })
	return 1.7
end

-- Volcano Golem: meteors chase you, leaving lava.
Moves.Meteors = function(state, _target, _distance)
	pose(state, "Roar", 1.0)
	ctx.Stop(state)
	local n = state.Enraged and 8 or 5
	for i = 1, n do
		task.delay(0.4 + i * 0.45, function()
			local spot = playerSpot(state)
			if spot and ctx.Alive(state) then
				local color = state.Def.MoveColor or "FF5A1F"
				EnemyMoves.Circle(state, spot, 8, 1.0, 1.0, { Color = color,
					Pool = { Radius = 5, Duration = 4, Dps = 0.3, Color = color, Slow = state.Def.MoveColor ~= nil } })
			end
		end)
	end
	return 0.6 + n * 0.45 + 1
end

-- Volcano Golem: rings of fire burst outward one after another. Step into the ring that just fired.
Moves.Eruption = function(state, _target, _distance)
	pose(state, "SlamRaise", 0.9)
	ctx.Stop(state)
	local center = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	local bands = { { 0, 10 }, { 10, 20 }, { 20, 30 }, { 30, 40 } }
	for i, band in bands do
		task.delay((i - 1) * 0.7, function()
			if ctx.Alive(state) then
				EnemyMoves.Ring(state, center, band[1], band[2], 0.9, 1.2, { Color = state.Def.MoveColor or "FF5A1F" })
			end
		end)
	end
	return 0.9 + #bands * 0.7
end

-- Volcano Golem: lava lines in a cross (enraged: diagonal cross too), leaving fire.
Moves.LavaCross = function(state, _target, _distance)
	pose(state, "Cast", 1.1)
	ctx.Stop(state)
	local start = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	local count = state.Enraged and 8 or 4
	local twist = math.random() * math.pi
	for i = 1, count do
		local a = twist + (i / count) * math.pi * 2
		EnemyMoves.Line(state, start, Vector3.new(math.cos(a), 0, math.sin(a)), 50, 6, 1.1, 1.2,
			{ Color = "FF7A1F", Pool = { Radius = 4, Duration = 3.5, Dps = 0.3, Color = "FF5A1F" } })
	end
	return 1.8
end

-- Generic close-range slam (Wyrm tail slam, Hydra stomp, Golem fist).
Moves.Slam = function(state, _target, _distance)
	pose(state, "SlamRaise", 1.0)
	ctx.Stop(state)
	local center = Vector3.new(state.Root.Position.X, ctx.Ground(state), state.Root.Position.Z)
	EnemyMoves.Circle(state, center, 16, 1.0, 1.4, { Color = "C9A063" })
	return 1.6
end

-- Calls minions (uses the run's summon hook).
Moves.Summon = function(state, _target, _distance)
	pose(state, "Roar", 1.2)
	ctx.Fx(state.Run, "Roar", state.Root)
	if state.Run.SpawnMinions and state.Run.Alive < 7 then
		state.Run.SpawnMinions(state.Enraged and 3 or 2)
	end
	return 1.3
end

-- Picks and runs one move for a Moves-based boss. Returns busy seconds.
-- Close-range moves only when you're near; everything else anywhere in the arena.
local CLOSE = { Slam = true, FreezeSlam = true, Eruption = true, GravityWell = true }
function EnemyMoves.BossTurn(state: any, target: BasePart, distance: number): number
	local list = state.Def.Moves :: { string }
	local options = {}
	for _, name in list do
		if Moves[name] and (not CLOSE[name] or distance <= 22) and name ~= state.LastBossMove then
			table.insert(options, name)
		end
	end
	if #options == 0 then
		options = { list[1] }
	end
	local name = options[math.random(1, #options)]
	state.LastBossMove = name
	return Moves[name](state, target, distance)
end

function EnemyMoves.HasMove(name: string): boolean
	return Moves[name] ~= nil
end

-- Puddles tick damage twice a second.
local function tickPools()
	local now = os.clock()
	for i = #pools, 1, -1 do
		local p = pools[i]
		if now > p.Until or not p.Run.Folder.Parent then
			table.remove(pools, i)
		else
			local t = ctx.Target(p.Run)
			if t and flat(t.Position - p.Center).Magnitude <= p.Radius then
				ctx.Hurt(p.Run, p.Dps * 0.5)
				if p.Slow then
					EnemyMoves.Slow(p.Run.Player, 1)
				end
			end
		end
	end
end

function EnemyMoves.Init(context: Ctx)
	ctx = context
	task.spawn(function()
		while true do
			task.wait(0.5)
			local ok, err = pcall(tickPools)
			if not ok then
				warn("EnemyMoves pools:", err)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for i = #pools, 1, -1 do
			if pools[i].Run.Player == player then
				table.remove(pools, i)
			end
		end
	end)
end

return EnemyMoves
