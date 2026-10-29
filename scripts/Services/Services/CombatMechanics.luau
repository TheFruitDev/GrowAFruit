--!strict
-- Server mechanics for the 2026-10-28 fruit move overhaul (see MOVES_HANDOFF.md). CombatService
-- owns damage, cooldowns and the classic Kinds (Melee / Projectile / GroundAoE / SelfAoE / Dash);
-- this module adds everything new:
--
--   Kinds:    Chain, Line, Zone, Summon, Mark, Buff extras (Shield / Aura / EndBurst), Linger lanes
--   Statuses: Stun, Float, Silence, Banish, Shatter, Taunt, spreading poison (Burn.Spread)
--
-- It is required by CombatService only (not a Bootstrap service) and gets CombatService's
-- internals through Init(ctx), the same pattern as EnemyMoves. Enemy-side state (AI pausing,
-- lifting, banishing...) lives in EnemyService; this module decides WHEN and to WHOM.
--
-- Visuals: every server-decided picture (where a chain hopped, which enemies got marked, where a
-- summon stands...) goes to all clients as Net "MoveFX" (kind, data). ClientModules.MoveFX draws
-- them (placeholder looks for now; Codex makes them pretty). Status looks are driven by enemy
-- attributes set in EnemyService (Stunned / Frozen / Floating / Banished / Silenced / Taunted)
-- and here (ShatterUntil).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local EnemyService = require(script.Parent.EnemyService)

local CombatMechanics = {}

-- Bosses are too big to toss around: these statuses are scaled / swapped on bosses.
local BOSS_RESIST = {
	StunMult = 0.35, -- bosses are stunned for 35% of the time
	FloatStun = 0.4, -- Float on a boss = a short stun instead (the crash damage still lands)
	BanishStun = 0.5, -- Banish on a boss = a short stun instead (the return damage still lands)
}
CombatMechanics.BOSS_RESIST = BOSS_RESIST

-- Filled by CombatService.Init (its private helpers).
type Ctx = {
	Damage: (model: Model, amount: number, attacker: Player, color: Color3, info: any?) -> (),
	EnemiesNear: (position: Vector3, radius: number, attacker: Player) -> { Model },
	Hit: (model: Model, ability: any, amount: number, player: Player, color: Color3, from: Vector3, knock: number?, charge: string?) -> (),
	Ignite: (model: Model, burn: any, attacker: Player) -> (),
	Root: (model: Model) -> BasePart?,
	Resolve: (player: Player, ability: any, origin: Vector3, target: Vector3, amount: number, color: Color3) -> (),
	Multiplier: (player: Player) -> number,
}
local ctx: Ctx = nil :: any

function CombatMechanics.Init(context: Ctx)
	ctx = context
end

local function fx(kind: string, data: { [string]: any })
	Net.FireAll("MoveFX", kind, data)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and humanoid.Health > 0 and root then
		return root
	end
	return nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Statuses on hit ------------------------------------------------------------------------------

-- Applies the move's special statuses to one enemy it just hit (called from CombatService.hit after
-- damage / burn / root / slow / knockback). amount = the hit's damage (Float crash / Banish return
-- deal a multiple of it).
function CombatMechanics.Statuses(model: Model, ability: any, amount: number, player: Player, color: Color3)
	local boss = EnemyService.IsBoss(model)
	if ability.Stun then
		EnemyService.Stun(model, boss and ability.Stun * BOSS_RESIST.StunMult or ability.Stun)
	end
	if ability.Silence then
		EnemyService.Silence(model, ability.Silence)
	end
	if ability.Float then
		local float = ability.Float
		local crash = (float.Crash or 0) * amount
		local lifted = EnemyService.Lift(model, float.Seconds or 1, float.Height or 10, function(m)
			if crash > 0 then
				ctx.Damage(m, crash, player, color, { Cap = ability.BossCap, Charge = "Tick" })
			end
		end)
		if not lifted then
			-- boss (or already airborne): a short stun, and the crash still lands on time
			EnemyService.Stun(model, BOSS_RESIST.FloatStun)
			if crash > 0 then
				task.delay(float.Seconds or 1, function()
					ctx.Damage(model, crash, player, color, { Cap = ability.BossCap, Charge = "Tick" })
				end)
			end
		end
	end
	if ability.Banish then
		local banish = ability.Banish
		local back = (banish.Return or 0) * amount
		local gone = EnemyService.Banish(model, banish.Seconds or 1.5, function(m)
			if back > 0 then
				ctx.Damage(m, back, player, color, { Cap = ability.BossCap, Charge = "Tick" })
			end
			local root = ctx.Root(m)
			if root then
				fx("BanishReturn", { UserId = player.UserId, Theme = ability.Theme, Position = root.Position })
			end
		end)
		if not gone then
			EnemyService.Stun(model, BOSS_RESIST.BanishStun)
			if back > 0 then
				task.delay(banish.Seconds or 1.5, function()
					ctx.Damage(model, back, player, color, { Cap = ability.BossCap, Charge = "Tick" })
				end)
			end
		end
	end
	if ability.Shatter then
		-- the NEXT hit from this player within Seconds does x Mult (CombatService.damage consumes it)
		model:SetAttribute("ShatterUntil", workspace:GetServerTimeNow() + ability.Shatter.Seconds)
		model:SetAttribute("ShatterMult", ability.Shatter.Mult)
		model:SetAttribute("ShatterBy", player.UserId)
	end
end

-- Spreading poison (Burn.Spread = { Radius, Jumps }): after igniting `model`, the poison jumps to
-- the nearest enemy that isn't already poisoned, up to Jumps times along the chain.
function CombatMechanics.SpreadBurn(model: Model, burn: any, attacker: Player, depth: number?)
	local spread = burn and burn.Spread
	depth = depth or 0
	if not spread or (depth :: number) >= (spread.Jumps or 1) then
		return
	end
	task.delay(0.6, function()
		local root = ctx.Root(model)
		if not root then
			return
		end
		local best: Model? = nil
		local bestDistance = math.huge
		for _, other in ctx.EnemiesNear(root.Position, spread.Radius or 14, attacker) do
			local otherRoot = ctx.Root(other)
			if other ~= model and otherRoot and (other:GetAttribute("BurnUntil") or 0) <= workspace:GetServerTimeNow() then
				local d = (otherRoot.Position - root.Position).Magnitude
				if d < bestDistance then
					best, bestDistance = other, d
				end
			end
		end
		if best then
			local bestRoot = ctx.Root(best) :: BasePart
			ctx.Ignite(best, burn, attacker)
			fx("Spread", { UserId = attacker.UserId, From = root.Position, To = bestRoot.Position, Kind = burn.Kind or "Fire" })
			CombatMechanics.SpreadBurn(best, burn, attacker, (depth :: number) + 1)
		end
	end)
end

-- Kinds -------------------------------------------------------------------------------------

-- Everyone inside a lane: Range long from origin toward dir, Width wide.
local function inLane(player: Player, origin: Vector3, dir: Vector3, length: number, width: number): { Model }
	local list = {}
	for _, model in ctx.EnemiesNear(origin + dir * length / 2, length / 2 + width + 4, player) do
		local root = ctx.Root(model) :: BasePart
		local rel = flat(root.Position - origin)
		local t = rel:Dot(dir)
		if t >= -2 and t <= length + 2 and (rel - dir * t).Magnitude <= width / 2 + 2 then
			table.insert(list, model)
		end
	end
	return list
end

-- A lane left behind that keeps hurting (Linger = { Duration, TickEvery, Damage, Width? }).
function CombatMechanics.Linger(player: Player, ability: any, origin: Vector3, dir: Vector3, length: number, color: Color3)
	local linger = ability.Linger
	if not linger then
		return
	end
	local width = linger.Width or ability.Width or (ability.Radius or 5) * 2
	fx("Linger", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Origin = origin, Direction = dir, Length = length, Width = width, Duration = linger.Duration })
	local tick = { Name = ability.Name, Theme = ability.Theme, Burn = ability.Burn, Slow = ability.Slow, BossCap = ability.BossCap }
	task.spawn(function()
		local ends = os.clock() + (linger.Duration or 3)
		while os.clock() < ends do
			task.wait(linger.TickEvery or 0.5)
			if not player.Parent then
				return
			end
			local amount = (linger.Damage or 0) * ctx.Multiplier(player)
			for _, model in inLane(player, origin, dir, length, width) do
				ctx.Hit(model, tick, amount, player, color, origin, nil, "Tick")
			end
		end
	end)
end

-- Line: a lane from you toward the aim (Range x Width), Waves pulses WaveInterval apart.
function CombatMechanics.Line(player: Player, ability: any, origin: Vector3, target: Vector3, amount: number, color: Color3)
	local dir = flat(target - origin)
	dir = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(0, 0, -1)
	local length = ability.Range or 40
	local width = ability.Width or 8
	for wave = 1, ability.Waves or 1 do
		task.delay((ability.Delay or 0) + (wave - 1) * (ability.WaveInterval or 0.2), function()
			for _, model in inLane(player, origin, dir, length, width) do
				ctx.Hit(model, ability, amount, player, color, origin, nil, "Skill")
			end
		end)
	end
	if ability.Linger then
		task.delay(ability.Delay or 0, function()
			CombatMechanics.Linger(player, ability, origin, dir, length, color)
		end)
	end
end

-- Chain: the enemy nearest the aim (within Range of you), then Bounces hops to the nearest un-hit
-- enemy within BounceRange; each hop does x Falloff of the previous.
function CombatMechanics.Chain(player: Player, ability: any, origin: Vector3, target: Vector3, amount: number, color: Color3)
	local first: Model? = nil
	local bestDistance = math.huge
	for _, model in ctx.EnemiesNear(origin, (ability.Range or 60) + 4, player) do
		local root = ctx.Root(model) :: BasePart
		local d = (root.Position - target).Magnitude
		if d < bestDistance then
			first, bestDistance = model, d
		end
	end
	if not first then
		fx("Chain", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Points = { origin, target } })
		return
	end
	task.delay(ability.Delay or 0.05, function()
		local points = { origin }
		local hitSet: { [Model]: boolean } = {}
		local current: Model? = first
		local damage = amount
		for _ = 0, ability.Bounces or 3 do
			if not current then
				break
			end
			local model = current :: Model
			local root = ctx.Root(model)
			if not root then
				break
			end
			hitSet[model] = true
			table.insert(points, root.Position)
			ctx.Hit(model, ability, damage, player, color, root.Position, nil, "Skill")
			damage *= ability.Falloff or 0.85
			-- next hop
			local nextModel: Model? = nil
			local nextDistance = math.huge
			for _, other in ctx.EnemiesNear(root.Position, ability.BounceRange or 20, player) do
				local otherRoot = ctx.Root(other)
				if not hitSet[other] and otherRoot then
					local d = (otherRoot.Position - root.Position).Magnitude
					if d < nextDistance then
						nextModel, nextDistance = other, d
					end
				end
			end
			current = nextModel
		end
		fx("Chain", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Points = points })
	end)
end

-- Zone: a lasting area. center = the aim (Anchor "Target") or follows you (Anchor "Caster").
-- Every TickEvery: Damage + the move's statuses on everyone inside.
function CombatMechanics.Zone(player: Player, ability: any, origin: Vector3, target: Vector3, color: Color3)
	local followCaster = ability.Anchor == "Caster"
	local center = followCaster and origin or target
	local radius = ability.Radius or 12
	local duration = ability.Duration or 4
	fx("Zone", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Center = center, Radius = radius, Duration = duration, Follow = followCaster })
	task.spawn(function()
		task.wait(ability.Delay or 0)
		local ends = os.clock() + duration
		while os.clock() < ends and player.Parent do
			if followCaster then
				local root = rootOf(player)
				if root then
					center = root.Position
				end
			end
			local amount = (ability.Damage or 0) * ctx.Multiplier(player)
			for _, model in ctx.EnemiesNear(center, radius, player) do
				ctx.Hit(model, ability, amount, player, color, center, nil, "Tick")
			end
			task.wait(ability.TickEvery or 0.5)
		end
	end)
end

-- Summon: Count helpers for Duration. Anchor "Caster" = they hover around you, "Target" = they
-- stand at the aim. Each TickEvery, each one hits up to Targets enemies within Reach (nearest
-- first). Taunt: enemies within Reach chase it. EndBurst: it explodes when time runs out.
local summonIds = 0
function CombatMechanics.Summon(player: Player, ability: any, origin: Vector3, target: Vector3, color: Color3)
	local count = ability.Count or 1
	local followCaster = ability.Anchor == "Caster"
	local anchor = followCaster and origin or target
	local duration = ability.Duration or 5
	summonIds += 1
	local id = `{player.UserId}_{summonIds}`
	-- where each helper stands, relative to the anchor (a ring around you / around the aim)
	local function spots(): { Vector3 }
		local list = {}
		local root = followCaster and rootOf(player)
		local base = root and root.Position or anchor
		local facing = root and flat(root.CFrame.LookVector) or Vector3.new(0, 0, -1)
		for i = 1, count do
			if count == 1 and not followCaster then
				table.insert(list, base)
			else
				local angle = math.pi + (i - (count + 1) / 2) * 0.9 -- behind / beside you
				local offset = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(facing) * (followCaster and 6 or 4)
				table.insert(list, base + offset)
			end
		end
		return list
	end
	fx("Summon", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Id = id, Count = count, Follow = followCaster, Positions = spots(), Duration = duration, Reach = ability.Reach })
	task.spawn(function()
		task.wait(ability.Delay or 0.2)
		local ends = os.clock() + duration
		while os.clock() < ends and player.Parent do
			local positions = spots()
			for i, position in positions do
				if ability.Taunt then
					for _, model in ctx.EnemiesNear(position, ability.Reach or 20, player) do
						EnemyService.Taunt(model, position, (ability.TickEvery or 0.5) + 0.3)
					end
				end
				local targets = ability.Targets or 1
				if targets > 0 and (ability.Damage or 0) > 0 then
					local near = ctx.EnemiesNear(position, ability.Reach or 20, player)
					table.sort(near, function(a, b)
						local ra, rb = ctx.Root(a), ctx.Root(b)
						return ra ~= nil and rb ~= nil and (ra.Position - position).Magnitude < (rb.Position - position).Magnitude
					end)
					local hits = {}
					for k = 1, math.min(targets, #near) do
						local model = near[k]
						local root = ctx.Root(model)
						if root then
							ctx.Hit(model, ability, ability.Damage * ctx.Multiplier(player), player, color, position, nil, "Tick")
							table.insert(hits, root.Position)
						end
					end
					if #hits > 0 then
						fx("SummonAttack", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Id = id, Index = i, From = position, Targets = hits })
					end
				end
			end
			task.wait(ability.TickEvery or 0.5)
		end
		-- time's up
		local final = spots()
		if ability.EndBurst then
			local burst = ability.EndBurst
			local burstAbility = { Name = ability.Name, Theme = ability.Theme, Knockback = burst.Knockback, BossCap = ability.BossCap }
			for _, position in final do
				for _, model in ctx.EnemiesNear(position, burst.Radius or 12, player) do
					ctx.Hit(model, burstAbility, (burst.Damage or 0) * ctx.Multiplier(player), player, color, position, nil, "Skill")
				end
			end
		end
		fx("SummonEnd", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Id = id, Positions = final, Burst = ability.EndBurst ~= nil })
	end)
end

-- Mark: up to MaxTargets enemies within Radius of you (closest first) get a mark; after Delay every
-- mark explodes, hitting everything within Splash of it for Damage.
function CombatMechanics.Mark(player: Player, ability: any, origin: Vector3, amount: number, color: Color3)
	local near = ctx.EnemiesNear(origin, ability.Radius or 30, player)
	table.sort(near, function(a, b)
		local ra, rb = ctx.Root(a), ctx.Root(b)
		return ra ~= nil and rb ~= nil and (ra.Position - origin).Magnitude < (rb.Position - origin).Magnitude
	end)
	local marked: { Model } = {}
	local positions = {}
	for i = 1, math.min(ability.MaxTargets or 6, #near) do
		local root = ctx.Root(near[i])
		if root then
			table.insert(marked, near[i])
			table.insert(positions, root.Position)
			near[i]:SetAttribute("MarkedUntil", workspace:GetServerTimeNow() + (ability.Delay or 1))
		end
	end
	fx("Mark", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Origin = origin, Positions = positions, Delay = ability.Delay or 1 })
	task.delay(ability.Delay or 1, function()
		local blasts = {}
		for _, model in marked do
			local root = ctx.Root(model)
			if root then
				table.insert(blasts, root.Position)
			end
		end
		for _, position in blasts do
			for _, model in ctx.EnemiesNear(position, ability.Splash or 8, player) do
				ctx.Hit(model, ability, amount, player, color, position, nil, "Skill")
			end
		end
		fx("MarkBlast", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Positions = blasts })
	end)
end

-- Buff extras: Shield (absorbs Hits enemy hits), Aura (a zone following you), EndBurst (explodes
-- when the buff ends). DamageMult / CooldownMult use the classic BuffMult attributes (CombatService).
function CombatMechanics.Buff(player: Player, ability: any, color: Color3)
	local duration = ability.Duration or 5
	local serverNow = workspace:GetServerTimeNow()
	if ability.Shield then
		player:SetAttribute("ShieldHits", ability.Shield.Hits or 3)
		player:SetAttribute("ShieldUntil", serverNow + duration)
		player:SetAttribute("ShieldEffect", ability.Effect)
		player:SetAttribute("ShieldTheme", ability.Theme or "")
	end
	if ability.Aura then
		local aura = ability.Aura
		local zone = { Name = ability.Name, Theme = ability.Theme, Effect = ability.Effect .. "_Aura", Anchor = "Caster", Radius = aura.Radius,
			Duration = duration, TickEvery = aura.TickEvery, Damage = aura.Damage, Burn = aura.Burn, Slow = aura.Slow }
		local root = rootOf(player)
		if root then
			CombatMechanics.Zone(player, zone, root.Position, root.Position, color)
		end
	end
	task.delay(duration, function()
		if ability.Shield and (player:GetAttribute("ShieldUntil") or 0) <= workspace:GetServerTimeNow() + 0.1 then
			player:SetAttribute("ShieldHits", 0)
		end
		local root = rootOf(player)
		if ability.EndBurst and root then
			local burst = ability.EndBurst
			local burstAbility = { Name = ability.Name, Theme = ability.Theme, Knockback = burst.Knockback, BossCap = ability.BossCap }
			fx("BuffBurst", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Center = root.Position, Radius = burst.Radius })
			for _, model in ctx.EnemiesNear(root.Position, burst.Radius or 14, player) do
				ctx.Hit(model, burstAbility, (burst.Damage or 0) * ctx.Multiplier(player), player, color, root.Position, nil, "Skill")
			end
		end
	end)
end

-- Ultimate freeze: every enemy of yours within Radius stops dead for Seconds.
function CombatMechanics.Freeze(player: Player, ability: any, center: Vector3)
	local freeze = ability.Freeze
	if not freeze then
		return
	end
	local count = EnemyService.Freeze(player, center, freeze.Radius or 80, freeze.Seconds or 4)
	fx("Freeze", { UserId = player.UserId, Theme = ability.Theme, Effect = ability.Effect, Center = center, Radius = freeze.Radius, Seconds = freeze.Seconds, Count = count })
end

Players.PlayerRemoving:Connect(function(player)
	player:SetAttribute("ShieldHits", 0)
end)

return CombatMechanics
