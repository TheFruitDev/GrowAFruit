--!strict
-- Server-authoritative combat. The client only says "use slot X aimed at point P".
-- The server checks the cooldown, clamps the aim to the ability's range, finds hits itself
-- (enemies only: anything tagged "Enemy" with a Humanoid; players are never damaged = PvE).
-- Zone enemies are personal (OwnerUserId attribute): you can only hit your own. Training dummies
-- have no owner, so everyone can hit them.
-- and computes damage:  Damage x rarity tier x Strength (3x per 10 levels) x (1 + mutation bonus).
-- Visuals: the caster renders their own effects instantly; everyone else gets AbilityFX.
-- Training dummies (tag "TrainingDummy") never die and heal back up when left alone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Abilities = require(Shared.Config.Abilities)
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Rarities = require(Shared.Config.Rarities)
local Monetization = require(Shared.Config.Monetization)
local Trials = require(Shared.Config.Trials)
local Economy = require(Shared.Economy)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local CombatMechanics = require(script.Parent.CombatMechanics) -- new move kinds + statuses (2026-10-28)

local CombatService = {}

local ENEMY_TAG = "Enemy"
local DUMMY_TAG = "TrainingDummy"
local COOLDOWN_TOLERANCE = 0.08 -- seconds of latency forgiveness
local SEARCH_RADIUS = 140
local DUMMY_REGEN_DELAY = 3

local BURN_TICK = 0.5
local BURN_COLOR = Color3.fromHex("FF7A1A")

local cooldowns: { [Player]: { [string]: number } } = {}
local dummyLastHit: { [Model]: number } = {}
local combos: { [Player]: { Count: number, Last: number } } = {}
local trialHits: { [Player]: number } = {} -- attacks that reached an enemy (trial passives count every Nth)
-- burning enemies: damage every BURN_TICK until Until (refreshing a burn keeps the stronger one)
local burns: { [Model]: { Until: number, Dps: number, Attacker: Player } } = {}

-- Helpers ------------------------------------------------------------------------

local function enemyRoot(model: Model): BasePart?
	return (model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart) :: BasePart?
end

local function canHit(model: Model, attacker: Player): boolean
	if model:GetAttribute("Burrowed") then
		return false -- underground (Cactlings, Dune Wyrm dive)
	end
	local owner = model:GetAttribute("OwnerUserId")
	return owner == nil or owner == attacker.UserId
end

local function enemiesNear(position: Vector3, radius: number, attacker: Player): { Model }
	local list = {}
	for _, model in CollectionService:GetTagged(ENEMY_TAG) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) and canHit(model, attacker) then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = enemyRoot(model)
			if humanoid and humanoid.Health > 0 and root and (root.Position - position).Magnitude <= radius then
				table.insert(list, model)
			end
		end
	end
	return list
end

function CombatService.DamageMultiplier(player: Player): number
	local fruitId = player:GetAttribute("EquippedFruit") or ""
	local mutationId = player:GetAttribute("EquippedMutation") or ""
	local fruit = Fruits.Get(fruitId)
	local tier = fruit and Rarities.Get(fruit.Rarity).DamageTier or 1
	local mutation = Mutations.Get(mutationId)
	local data = DataService.Get(player)
	local strength = data and Economy.StatMultiplier(Economy.UpgradeLevel(data, "Strength")) or 1
	local pass = data and Economy.HasPass(data, "Strength") and Monetization.StrengthMultiplier or 1
	local buff = 1
	if (player:GetAttribute("BuffUntil") or 0) > workspace:GetServerTimeNow() then
		buff = player:GetAttribute("BuffMult") or 1
	end
	local pets = data and (1 + Economy.PetBonus(data, "Damage")) or 1
	local witch = data and (1 + Economy.WitchBonus(data, "Damage")) or 1 -- perk + Strength Potion
	return tier * strength * (1 + (mutation and mutation.DamageBonus or 0)) * pass * buff * pets * witch
end

-- Ultimate meter: kits with an Ultimate move fill the player's UltCharge (0..1) by landing hits.
local function chargeUltimate(player: Player, kind: string?)
	local gain = kind and Abilities.UltCharge[kind]
	if not gain then
		return
	end
	local fruitId = player:GetAttribute("EquippedFruit") or ""
	if not Abilities.UltimateSlot(fruitId) then
		return
	end
	local charge = player:GetAttribute("UltCharge") or 0
	if charge < 1 then
		player:SetAttribute("UltCharge", math.min(1, charge + gain))
	end
end

-- info (optional): Cap = max share of a boss's MaxHealth this hit can take (mini-ults / ultimate),
-- Charge = "M1" | "Skill" | "Tick" (ultimate meter gain, see Abilities.UltCharge).
local function damage(model: Model, amount: number, attacker: Player, color: Color3, info: any?)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = enemyRoot(model)
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	-- Shatter (Glacier Tomb): the caster's next hit on a frozen target does x ShatterMult
	local shatterUntil = model:GetAttribute("ShatterUntil")
	if shatterUntil and shatterUntil > workspace:GetServerTimeNow() and model:GetAttribute("ShatterBy") == attacker.UserId and not (info and (info.NoShatter or info.Charge == "Tick")) then
		-- zone / summon / burn ticks never cash in a shatter; a real move hit does
		amount *= model:GetAttribute("ShatterMult") or 1.5
		model:SetAttribute("ShatterUntil", nil)
		Net.FireAll("MoveFX", "Shatter", { UserId = attacker.UserId, Position = root.Position })
	end
	if info and info.Cap and model:GetAttribute("IsBoss") then
		amount = math.min(amount, humanoid.MaxHealth * info.Cap)
	end
	if info then
		chargeUltimate(attacker, info.Charge)
	end
	amount = math.max(1, math.floor(amount + 0.5))
	if CollectionService:HasTag(model, DUMMY_TAG) then
		dummyLastHit[model] = os.clock()
		if humanoid.Health - amount <= 0 then
			humanoid.Health = humanoid.MaxHealth
			Net.FireAll("DamageNumber", root.Position + Vector3.new(0, 4, 0), amount, "FFC21A", "KO!")
			return
		end
	end
	model:SetAttribute("LastAttacker", attacker.UserId)
	humanoid:TakeDamage(amount)
	if model:GetAttribute("OwnerUserId") then
		Net.Fire("DamageNumber", attacker, root.Position + Vector3.new(0, 3, 0), amount, color:ToHex()) -- personal enemy
	else
		Net.FireAll("DamageNumber", root.Position + Vector3.new(0, 3, 0), amount, color:ToHex())
	end
end

local function rootEnemy(model: Model, seconds: number)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or model:GetAttribute("Rooted") then
		return
	end
	model:SetAttribute("Rooted", true)
	local speed = humanoid.WalkSpeed
	humanoid.WalkSpeed = 0
	task.delay(seconds, function()
		if humanoid.Parent then
			humanoid.WalkSpeed = speed
		end
		model:SetAttribute("Rooted", nil)
	end)
end

-- Set an enemy on fire (Burn = { Dps, Seconds }). The BurnUntil attribute (server time) drives the
-- client's flames on the enemy.
local function ignite(model: Model, burn: any, attacker: Player)
	if not burn then
		return
	end
	local now = os.clock()
	local current = burns[model]
	local untilTime = now + burn.Seconds
	if current and current.Until > now and current.Dps > burn.Dps then
		current.Until = math.max(current.Until, untilTime)
	else
		burns[model] = { Until = untilTime, Dps = burn.Dps, Attacker = attacker }
	end
	model:SetAttribute("BurnKind", burn.Kind or "Fire")
	model:SetAttribute("BurnUntil", workspace:GetServerTimeNow() + (burns[model].Until - now))
end

-- ignite + Burn.Spread (Plague Mist): the poison then hops to nearby enemies on its own
local function igniteSpreading(model: Model, burn: any, attacker: Player)
	if not burn then
		return
	end
	ignite(model, burn, attacker)
	if burn.Spread then
		CombatMechanics.SpreadBurn(model, burn, attacker, 0)
	end
end

-- Slow = { Factor, Seconds }: walk speed x Factor for a while (not stacked).
local function slowEnemy(model: Model, slow: any)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or not slow or model:GetAttribute("Slowed") or model:GetAttribute("Rooted") then
		return
	end
	model:SetAttribute("Slowed", true)
	model:SetAttribute("SlowUntil", workspace:GetServerTimeNow() + slow.Seconds)
	local speed = humanoid.WalkSpeed
	humanoid.WalkSpeed = speed * slow.Factor
	task.delay(slow.Seconds, function()
		if humanoid.Parent and humanoid.WalkSpeed < speed then
			humanoid.WalkSpeed = speed
		end
		model:SetAttribute("Slowed", nil)
	end)
end

local function knockback(model: Model, from: Vector3, power: number)
	local root = enemyRoot(model)
	if not root or root.Anchored then
		return
	end
	local direction = (root.Position - from) * Vector3.new(1, 0, 1)
	if direction.Magnitude < 0.1 then
		return
	end
	root.AssemblyLinearVelocity = direction.Unit * power + Vector3.new(0, math.abs(power) * 0.35, 0)
end

-- Resolution per ability kind ------------------------------------------------------------

-- One enemy hit by a move: damage, then every status the move carries. charge = ultimate meter
-- gain kind (defaults: M1 for basic attacks, Skill for everything else).
local function hit(model: Model, ability: any, amount: number, player: Player, color: Color3, from: Vector3, knock: number?, charge: string?)
	damage(model, amount, player, color, { Cap = ability.BossCap, Charge = charge or (ability.Slot == "M1" and "M1" or "Skill") })
	igniteSpreading(model, ability.Burn, player)
	if ability.Root then
		rootEnemy(model, ability.Root)
	end
	if ability.Slow then
		slowEnemy(model, ability.Slow)
	end
	local power = knock or ability.Knockback or (ability.Pull and -ability.Pull)
	if power then
		knockback(model, from, power)
	end
	-- Stun / Float / Silence / Banish / Shatter (CombatMechanics)
	if ability.Stun or ability.Float or ability.Silence or ability.Banish or ability.Shatter then
		CombatMechanics.Statuses(model, ability, amount, player, color)
	end
end

local resolve: (player: Player, ability: any, origin: Vector3, target: Vector3, amount: number, color: Color3) -> ()
function resolve(player: Player, ability: any, origin: Vector3, target: Vector3, amount: number, color: Color3)
	if ability.Phases then
		-- timed sequence of sub-hits (mini-ultimates, the ultimate, multi-beat moves). SelfAoE phases
		-- center on where you are when the phase lands; everything else on the original aim.
		for _, phase in ability.Phases do
			task.delay(phase.At or 0, function()
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if not root or not player.Parent then
					return
				end
				local now = root.Position
				resolve(player, phase, now, target, (phase.Damage or 0) * CombatService.DamageMultiplier(player), color)
			end)
		end
		return
	end
	if ability.Kind == "Buff" then
		-- self buff: more damage / shorter cooldowns for Duration seconds (attributes drive the aura
		-- on every client), plus CombatMechanics extras (Shield, Aura, EndBurst)
		if ability.DamageMult or ability.CooldownMult then
			player:SetAttribute("BuffMult", ability.DamageMult or 1)
			player:SetAttribute("BuffUntil", workspace:GetServerTimeNow() + (ability.Duration or 10))
			player:SetAttribute("BuffEffect", ability.Effect)
			player:SetAttribute("BuffTheme", ability.Theme or "")
			player:SetAttribute("BuffCdMult", ability.CooldownMult or 1)
		end
		CombatMechanics.Buff(player, ability, color)
		return
	end
	if ability.Kind == "Line" then
		CombatMechanics.Line(player, ability, origin, target, amount, color)
		return
	elseif ability.Kind == "Chain" then
		CombatMechanics.Chain(player, ability, origin, target, amount, color)
		return
	elseif ability.Kind == "Zone" then
		CombatMechanics.Zone(player, ability, origin, target, color)
		return
	elseif ability.Kind == "Summon" then
		CombatMechanics.Summon(player, ability, origin, target, color)
		return
	elseif ability.Kind == "Mark" then
		CombatMechanics.Mark(player, ability, origin, amount, color)
		return
	end
	local flat = (target - origin) * Vector3.new(1, 0, 1)
	local forward = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)

	if ability.Kind == "Melee" then
		-- combos: the last hit of the chain is the Finisher (more damage, knockback, burn)
		local finisher = nil
		if ability.Combo then
			local now = os.clock()
			local state = combos[player]
			if not state or now - state.Last > Abilities.ComboWindow then
				state = { Count = 0, Last = now }
				combos[player] = state
			end
			state.Count = state.Count % ability.Combo + 1
			state.Last = now
			if state.Count == ability.Combo then
				finisher = ability.Finisher
			end
		end
		local halfArc = math.rad((ability.Arc or 90) / 2)
		for _, model in enemiesNear(origin, (ability.Range or 8) + 3, player) do
			local root = enemyRoot(model) :: BasePart
			local to = (root.Position - origin) * Vector3.new(1, 0, 1)
			if to.Magnitude < 3 or math.acos(math.clamp(to.Unit:Dot(forward), -1, 1)) <= halfArc then
				if finisher then
					damage(model, amount * (finisher.DamageMult or 1), player, color, { Charge = "M1" })
					igniteSpreading(model, finisher.Burn, player)
					if finisher.Knockback then
						knockback(model, origin, finisher.Knockback)
					end
				else
					hit(model, ability, amount, player, color, origin)
				end
			end
		end

	elseif ability.Kind == "Projectile" and (ability.Count or 1) > 1 then
		-- fan of projectiles: each one resolves on its own
		local count = ability.Count :: number
		local spread = math.rad(ability.Spread or 30)
		local base = (target - origin).Magnitude > 0.1 and (target - origin).Unit or forward
		local single = table.clone(ability)
		single.Count = 1
		for i = 1, count do
			local angle = (i - (count + 1) / 2) * spread / math.max(count - 1, 1)
			local dir = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(base)
			resolve(player, single, origin, origin + dir * (single.Range or 60), amount, color)
		end

	elseif ability.Kind == "Projectile" and ability.Pierce then
		-- beam: everything along the line, instantly (after the windup)
		local range = ability.Range or 60
		local direction = (target - origin).Magnitude > 0.1 and (target - origin).Unit or forward
		task.delay(ability.Delay or 0, function()
			for _, model in enemiesNear(origin + direction * range / 2, range / 2 + (ability.Radius or 3) + 2, player) do
				local root = enemyRoot(model) :: BasePart
				local rel = root.Position - origin
				local t = rel:Dot(direction)
				if t > 0 and t <= range and (rel - direction * t).Magnitude <= (ability.Radius or 3) + 2 then
					hit(model, ability, amount, player, color, origin)
				end
			end
		end)

	elseif ability.Kind == "Projectile" then
		local range = ability.Range or 60
		local direction = (target - origin).Magnitude > 0.1 and (target - origin).Unit or forward
		local best: Model? = nil
		local bestT = math.huge
		for _, model in enemiesNear(origin, range + 5, player) do
			local root = enemyRoot(model) :: BasePart
			local rel = root.Position - origin
			local t = rel:Dot(direction)
			if t > 0 and t <= range then
				local miss = (rel - direction * t).Magnitude
				if miss <= (ability.Radius or 2) + 2 and t < bestT then
					best, bestT = model, t
				end
			end
		end
		local windup = ability.Delay or 0
		if ability.Splash then
			-- explodes where it hits an enemy, or at the aim point
			local impactT = best and bestT or math.min((target - origin).Magnitude, range)
			local impact = origin + direction * impactT
			task.delay(windup + impactT / (ability.Speed or 100), function()
				for _, model in enemiesNear(impact, ability.Splash, player) do
					hit(model, ability, amount, player, color, impact)
				end
			end)
		elseif best then
			local victim = best
			task.delay(windup + bestT / (ability.Speed or 100), function()
				hit(victim, ability, amount, player, color, origin)
			end)
		end

	elseif ability.Kind == "Dash" then
		-- everyone within Radius of the dash path (the client moves the character)
		local path = target - origin
		local length = math.min(path.Magnitude, ability.Range or 30)
		local direction = path.Magnitude > 0.1 and path.Unit or forward
		task.delay(0.12, function()
			for _, model in enemiesNear(origin + direction * length / 2, length / 2 + (ability.Radius or 5), player) do
				local root = enemyRoot(model) :: BasePart
				local rel = root.Position - origin
				local t = math.clamp(rel:Dot(direction), 0, length)
				if (rel - direction * t).Magnitude <= (ability.Radius or 5) + 1 then
					hit(model, ability, amount, player, color, origin + direction * t)
				end
			end
		end)
		if ability.Linger then
			-- a burning lane left along the dash path (Lava Streak)
			local flatDir = direction * Vector3.new(1, 0, 1)
			CombatMechanics.Linger(player, ability, origin, flatDir.Magnitude > 0.1 and flatDir.Unit or forward, length, color)
		end

	else -- GroundAoE / SelfAoE
		local center = ability.Kind == "SelfAoE" and origin or target
		local waves = ability.Waves or 1
		local radius = ability.Radius or 8
		for wave = 1, waves do
			-- each wave hits the ring between the previous wave's radius and its own
			local inner = radius * (wave - 1) / waves - 2
			local outer = radius * wave / waves
			task.delay((ability.Delay or 0) + (wave - 1) * (ability.WaveInterval or 0.2), function()
				for _, model in enemiesNear(center, outer, player) do
					local root = enemyRoot(model) :: BasePart
					if waves == 1 or ((root.Position - center) * Vector3.new(1, 0, 1)).Magnitude >= inner then
						hit(model, ability, amount, player, color, center)
					end
				end
			end)
		end
	end
end

-- Awakening trial passives (Config/Trials). Every Nth attack that reaches an enemy: during the
-- trial itself the Fire Wave always goes off; after winning it, Passive.Chance of the time.
-- Only for the trial's fruit.
local function trialPassive(player: Player, fruitId: string, ability: any, origin: Vector3, color: Color3)
	local trial = Trials.ByFruit[fruitId]
	if not trial or trial.Passive.Kind ~= "FireWave" or ability.Kind == "Buff" then
		return
	end
	local inTrial = player:GetAttribute("InTrial") == trial.Id
	local data = DataService.Get(player)
	if not inTrial and not (data and data.Trials and data.Trials[trial.Id]) then
		return
	end
	if #enemiesNear(origin, (ability.Range or ability.Radius or 10) + 4, player) == 0 then
		return -- swinging at nothing doesn't count
	end
	trialHits[player] = (trialHits[player] or 0) + 1
	if trialHits[player] % (trial.Passive.Every or 3) ~= 0 or (not inTrial and math.random() >= (trial.Passive.Chance or 0)) then
		return
	end
	local wave = Trials.FireWave
	Net.FireAll("AbilityFX", player.UserId, fruitId, "FireWave", origin, origin)
	resolve(player, wave, origin, origin, wave.Damage * CombatService.DamageMultiplier(player), color)
end

local function onUseAbility(player: Player, slot: string, x: number, y: number, z: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or humanoid.Health <= 0 then
		return
	end
	if player:GetAttribute("NoMoves") then
		return -- obby trials: no fruit moves
	end
	local fruitId = player:GetAttribute("EquippedFruit") or ""
	local ability = Abilities.Get(fruitId, slot)
	if not ability then
		return -- slot doesn't exist for this kit
	end
	local serverNow = workspace:GetServerTimeNow()
	if (player:GetAttribute("CastLockUntil") or 0) > serverNow + COOLDOWN_TOLERANCE then
		return -- still casting a mini-ultimate / ultimate / signature move
	end
	if ability.Tier == "Ultimate" and (player:GetAttribute("UltCharge") or 0) < 1 then
		return -- the ultimate needs a full meter
	end

	local now = os.clock()
	local perPlayer = cooldowns[player]
	if not perPlayer then
		perPlayer = {}
		cooldowns[player] = perPlayer
	end
	if (perPlayer[slot] or 0) > now + COOLDOWN_TOLERANCE then
		return
	end
	-- Cosmic Awakening etc. shorten cooldowns while active (never the buff itself)
	local cdMult = 1
	if ability.Kind ~= "Buff" and (player:GetAttribute("BuffUntil") or 0) > workspace:GetServerTimeNow() then
		cdMult = player:GetAttribute("BuffCdMult") or 1
	end
	perPlayer[slot] = now + ability.Cooldown * cdMult

	-- clamp the aim to the ability's reach from the SERVER's view of the character
	local origin = root.Position
	local target = Vector3.new(x, y, z)
	local offset = target - origin
	local reach = ability.Range or ability.Radius or 10
	if offset.Magnitude > reach then
		target = origin + offset.Unit * reach
	end

	local fruit = Fruits.Get(fruitId)
	local color = fruit and fruit.Colors[1] or Color3.new(1, 1, 1)
	local amount = ability.Damage * CombatService.DamageMultiplier(player)

	-- casting: locked in place for Cast.Lock seconds (the client also stops you), maybe untouchable
	if ability.Tier == "Ultimate" then
		player:SetAttribute("UltCharge", 0)
	end
	local cast = ability.Cast
	if cast and (cast.Lock or 0) > 0 then
		player:SetAttribute("CastLockUntil", serverNow + cast.Lock)
		player:SetAttribute("CastSlot", slot)
		if cast.Invulnerable then
			player:SetAttribute("InvulnUntil", serverNow + cast.Lock + 0.15)
		end
	end
	if ability.Freeze then
		CombatMechanics.Freeze(player, ability, origin)
	end
	if ability.Form then
		-- Mythic mini-ultimates: a powered-up Form once the cast ends (classic buff attributes + aura)
		local form = ability.Form
		task.delay(cast and cast.Lock or 0, function()
			if not player.Parent then
				return
			end
			player:SetAttribute("BuffMult", form.DamageMult or 1.3)
			player:SetAttribute("BuffUntil", workspace:GetServerTimeNow() + (form.Seconds or 8))
			player:SetAttribute("BuffEffect", ability.Effect .. "_Form")
			player:SetAttribute("BuffTheme", ability.Theme or "")
			player:SetAttribute("BuffCdMult", form.CooldownMult or 1)
			player:SetAttribute("FormName", form.Name or "")
		end)
	end

	-- other players see the move; the caster already drew it locally
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Net.Fire("AbilityFX", other, player.UserId, fruitId, slot, origin, target)
		end
	end
	resolve(player, ability, origin, target, amount, color)
	trialPassive(player, fruitId, ability, origin, color)
end

-- Deal damage to an enemy for a player (used by fighting pets). Returns false if it can't be hit.
function CombatService.DamageEnemy(model: Model, amount: number, attacker: Player, color: Color3): boolean
	if not canHit(model, attacker) then
		return false
	end
	damage(model, amount, attacker, color)
	return true
end

function CombatService.Init()
	Net.On("UseAbility", onUseAbility)
	CombatMechanics.Init({
		Damage = damage,
		EnemiesNear = enemiesNear,
		Hit = hit,
		Ignite = ignite,
		Root = enemyRoot,
		Resolve = resolve,
		Multiplier = CombatService.DamageMultiplier,
	})
end

function CombatService.Start()
	Players.PlayerRemoving:Connect(function(player)
		cooldowns[player] = nil
		combos[player] = nil
		trialHits[player] = nil
	end)
	-- a new character starts with an empty ultimate meter and no cast lock / shield
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("CastLockUntil", nil)
			player:SetAttribute("InvulnUntil", nil)
			player:SetAttribute("ShieldHits", 0)
		end)
	end)
	-- switching fruits resets the ultimate meter
	local function watchFruit(player: Player)
		player:GetAttributeChangedSignal("EquippedFruit"):Connect(function()
			player:SetAttribute("UltCharge", 0)
		end)
	end
	for _, player in Players:GetPlayers() do
		watchFruit(player)
	end
	Players.PlayerAdded:Connect(watchFruit)
	-- burn ticks
	task.spawn(function()
		while true do
			task.wait(BURN_TICK)
			local now = os.clock()
			for model, burn in burns do
				local humanoid = model.Parent and model:FindFirstChildOfClass("Humanoid")
				if not humanoid or humanoid.Health <= 0 or burn.Until <= now or not burn.Attacker.Parent then
					burns[model] = nil
					if model.Parent then
						model:SetAttribute("BurnUntil", nil)
					end
				else
					damage(model, burn.Dps * BURN_TICK * CombatService.DamageMultiplier(burn.Attacker), burn.Attacker, BURN_COLOR, { Charge = "Tick", NoShatter = true })
				end
			end
		end
	end)
	-- training dummies heal back to full after a few seconds without being hit
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = os.clock()
			for _, model in CollectionService:GetTagged(DUMMY_TAG) do
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health < humanoid.MaxHealth and now - (dummyLastHit[model] or 0) > DUMMY_REGEN_DELAY then
					humanoid.Health = humanoid.MaxHealth
				end
			end
		end
	end)
end

return CombatService
