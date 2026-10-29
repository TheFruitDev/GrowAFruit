--!strict
-- Open-world zone combat. Every player has their OWN enemies (no kill stealing, no carrying):
-- walk into a biome zone and your personal set of that zone's enemies + its boss spawns
-- (Config.Zones); walk out and they are removed. Only the zone you are standing in exists, so a
-- full server costs at most players x (5 enemies + boss).
--
-- All zones are open. If you haven't beaten the previous zone's boss, the zone is "locked":
-- every enemy there aggros on you as soon as you step in (run.AlwaysAggro).
-- Rewards: cash per kill, a small seed-drop chance, and on boss kills cash + seeds; the first kill
-- of a boss pays FirstClearCash + FirstClearSeeds and unlocks the next zone (data.Bosses).
-- While a player's boss is awake and they are near it, the player attribute "BossFight" is set
-- (PowerService blocks fruit swaps).

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Enemies = require(Shared.Config.Enemies)
local Fruits = require(Shared.Config.Fruits)
local World = require(Shared.Config.World)
local Zones = require(Shared.Config.Zones)
local Witch = require(Shared.Config.Witch)
local Rarities = require(Shared.Config.Rarities)
local Economy = require(Shared.Economy)
local GameSettings = require(Shared.Config.GameSettings)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local AchievementService = require(script.Parent.AchievementService)
local PetService = require(script.Parent.PetService)
local CashService = require(script.Parent.CashService)
local EnemyService = require(script.Parent.EnemyService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local ZoneService = {}

type Run = {
	Player: Player,
	Zone: number,
	Folder: Folder,
	Alive: number,
	AlwaysAggro: boolean,
	Models: { [Model]: number }, -- enemy model -> spawn index (0 = boss, -1 = minion)
	SpawnMinions: (count: number) -> (),
	Closed: boolean,
}

local runs: { [Player]: Run } = {}
local bossReadyAt: { [Player]: { [number]: number } } = {} -- per player per zone: when the boss may respawn
local enemiesRoot: Folder

-- Path geometry ----------------------------------------------------------------------------

-- Ground point at fraction `at` along zone `id`, `side` studs off the path center.
local function spawnPoint(id: number, at: number, side: number): CFrame
	local startZ, endZ = World.ZoneRange(id)
	local z = startZ + (endZ - startZ) * at
	local x = World.CenterX(z) + side * (World.PathHalfWidth / 62) -- spawn sides were tuned for a 62-stud half width
	local ahead = Vector3.new(World.CenterX(z + 2) - World.CenterX(z - 2), 0, 4) -- face back toward the plaza
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, World.GroundY + 60, z), Vector3.new(0, -120, 0), params)
	local y = hit and hit.Position.Y or World.GroundY
	local position = Vector3.new(x, y, z)
	return CFrame.lookAt(position, position + ahead.Unit)
end

-- Spawning -----------------------------------------------------------------------------------

local function spawnOne(run: Run, enemyId: string, cf: CFrame, index: number)
	if run.Closed then
		return
	end
	local def = Zones.Get(run.Zone)
	local model = EnemyService.Spawn(enemyId, cf, def and def.Scale or 1, run)
	if model then
		run.Models[model] = index
	end
end

local function spawnBoss(run: Run)
	local def = Zones.Get(run.Zone)
	if not def or run.Closed then
		return
	end
	local readyAt = bossReadyAt[run.Player] and bossReadyAt[run.Player][run.Zone] or 0
	if os.time() < readyAt then
		return
	end
	spawnOne(run, def.Boss, spawnPoint(run.Zone, def.BossAt, 0), 0)
end

local function closeRun(player: Player)
	local run = runs[player]
	if not run then
		return
	end
	run.Closed = true
	runs[player] = nil
	EnemyService.ClearRun(run)
	run.Folder:Destroy()
	player:SetAttribute("BossFight", nil)
end

local function openRun(player: Player, zoneId: number)
	closeRun(player)
	local def = Zones.Get(zoneId)
	local data = DataService.Get(player)
	if not def or not data then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = enemiesRoot
	local unlocked = Zones.Unlocked(data, zoneId)
	local run: Run
	run = {
		Player = player,
		Zone = zoneId,
		Folder = folder,
		Alive = 0,
		AlwaysAggro = not unlocked,
		-- zone already cleared (its boss beaten): enemies leave you alone until you hit them
		Passive = (data.Bosses[tostring(zoneId)] or 0) > 0,
		Models = {},
		Closed = false,
		SpawnMinions = function(count: number)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			for _ = 1, count do
				local around = root and root.Position or spawnPoint(zoneId, def.BossAt, 0).Position
				local offset = Vector3.new(math.random(-14, 14), 0, math.random(-14, 14))
				local cf = spawnPoint(zoneId, def.BossAt, 0)
				spawnOne(run, def.Spawns[1].Enemy, CFrame.new(Vector3.new(around.X + offset.X, cf.Y, around.Z + offset.Z)), -1)
			end
		end,
	}
	runs[player] = run
	for i, spawn in def.Spawns do
		spawnOne(run, spawn.Enemy, spawnPoint(zoneId, spawn.At, spawn.Side), i)
	end
	spawnBoss(run)
	Net.Fire("ZoneEntered", player, zoneId, unlocked, def.Recommended)
end

-- Rewards -----------------------------------------------------------------------------------

local function giveSeeds(player: Player, seeds: { [string]: number })
	DataService.Update(player, "Seeds", function(owned)
		for fruitId, count in seeds do
			owned[fruitId] = (owned[fruitId] or 0) + count
		end
		return nil
	end)
end

local function seedsText(seeds: { [string]: number }): string
	local parts = {}
	for fruitId, count in seeds do
		local fruit = Fruits.Get(fruitId)
		table.insert(parts, `{count}x {fruit and fruit.DisplayName or fruitId} Seed`)
	end
	return table.concat(parts, ", ")
end

local function rollDrop(drop: { Chance: number, Pool: { string } }): string?
	if #drop.Pool > 0 and math.random() < drop.Chance then
		return drop.Pool[math.random(1, #drop.Pool)]
	end
	return nil
end

-- Boss seed drop: a seed of the boss's fruit goes into the backpack (planted like any seed; the
-- fruit's weight + mutation roll when it grows) with a server-wide announcement.
-- While Witch Hazel's Venom quest is active the Zone 3 boss drops Venom far more often.
-- forced = Studio test hook.
local debugForceFruit: { [Player]: boolean } = {} -- Studio: the next boss kill drops its seed
local function rollBossFruit(player: Player, zoneId: number, forced: boolean?): string?
	local def = Zones.Get(zoneId)
	local drop = def and def.BossFruit
	if not drop then
		return nil
	end
	local chance = drop.Chance
	local data = DataService.Get(player)
	local quests = data and data.Quests
	if drop.Fruit == "Venom" and quests and quests.Active and quests.Active.W1 ~= nil and (data.Seeds.Venom or 0) == 0 then
		chance = math.max(chance, Witch.VenomChance)
	end
	if not (forced or debugForceFruit[player] or math.random() < chance) then
		return nil
	end
	debugForceFruit[player] = nil
	local fruit = Fruits.Get(drop.Fruit)
	if not fruit then
		return nil
	end
	DataService.Update(player, "Seeds", function(seeds)
		seeds[fruit.Id] = (seeds[fruit.Id] or 0) + 1
		return nil
	end)
	local name = (fruit.DisplayName:gsub(" Fruit$", "")) .. " Seed"
	local color = Rarities.Get(fruit.Rarity).Color
	AnnouncementService.Announce(`\u{1F389} {player.DisplayName} got a {fruit.Rarity:upper()} {name} from the boss! ({math.round(chance * 1000) / 10}% drop)`, color)
	AnnouncementService.Notify(player, `\u{1F331} The boss dropped a {name}! Plant it in your garden.`, color)
	QuestService.Record(player, "BossSeed", { Fruit = fruit.Id })
	return fruit.Id
end

-- Hover travel state (drives everyone's hover visuals). Refused during boss fights.
local function onSetHover(player: Player, on: boolean)
	local run = runs[player]
	if on and player:GetAttribute("NoMoves") then
		on = false -- obby trials: no hovering over the gaps
	end
	if on and player:GetAttribute("BossFight") and not (run and run.Passive) then
		on = false
	end
	if on and (player:GetAttribute("EquippedFruit") or "") == "" then
		on = false -- hover comes from your fruit's power: no fruit, no hover
	end
	player:SetAttribute("Hovering", on)
end

-- Dodge roll: the client dashes (its character is client-owned); the server grants a short
-- invulnerability window (DodgeUntil, checked by EnemyService) and owns the cooldown.
local lastDodge: { [Player]: number } = {}
local function onDodge(player: Player)
	local now = workspace:GetServerTimeNow()
	if now - (lastDodge[player] or 0) < GameSettings.DodgeCooldown * 0.9 then
		return -- small slack for network jitter
	end
	if player:GetAttribute("NoMoves") then
		return -- obby trials: no dashing over the gaps
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	lastDodge[player] = now
	player:SetAttribute("DodgeUntil", now + GameSettings.DodgeInvulnerable)
end

-- The Hover Speed level picked on the Upgrades bar (-1 or your highest = always your highest).
local function onSetHoverLevel(player: Player, level: number)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local owned = Economy.UpgradeLevel(data, "HoverSpeed")
	DataService.Set(player, "HoverLevelPick", (level < 0 or level >= owned) and -1 or level)
end

function ZoneService.DebugForceBossFruit(player: Player)
	debugForceFruit[player] = true
end

-- Studio testing: give zoneId's boss fruit right now (same path as a real drop).
function ZoneService.DebugGiveBossFruit(player: Player, zoneId: number): string?
	return rollBossFruit(player, zoneId, true)
end

local function onEnemyDied(model: Model, enemyDef: any, run: any)
	if run.Closed == nil or runs[run.Player] ~= run then
		return -- not a zone run (or already closed)
	end
	local player: Player = run.Player
	local def = Zones.Get(run.Zone)
	local data = DataService.Get(player)
	local index = run.Models[model]
	run.Models[model] = nil
	if not def or not data or index == nil then
		return
	end

	if index == 0 then
		-- boss
		local key = tostring(run.Zone)
		local firstClear = (data.Bosses[key] or 0) == 0
		run.Passive = true -- zone cleared: from now on enemies here only fight back
		DataService.Update(player, "Bosses", function(bosses)
			bosses[key] = (bosses[key] or 0) + 1
			return nil
		end)
		local cash = math.floor((def.BossCash + (firstClear and def.FirstClearCash or 0)) * Economy.IncomeBoost(data))
		CashService.Add(player, cash, "Boss")
		QuestService.Record(player, "Kill", { Zone = run.Zone, Enemy = model:GetAttribute("EnemyId"), Boss = true })
		AchievementService.Bump(player, "BossKills")
		local fruit = Fruits.Get(player:GetAttribute("EquippedFruit") or "")
		if fruit and fruit.Rarity == "Common" then
			AchievementService.Bump(player, "CommonBoss")
		end
		-- bosses only ever drop their own seed (rollBossFruit), never shop seeds
		local seeds = {}
		rollBossFruit(player, run.Zone)
		PetService.BossTokens(player, run.Zone)
		bossReadyAt[player] = bossReadyAt[player] or {}
		bossReadyAt[player][run.Zone] = os.time() + Zones.BossRespawnSeconds
		player:SetAttribute("BossFight", nil)
		Net.Fire("BossDefeated", player, run.Zone, enemyDef.DisplayName, cash, firstClear, seedsText(seeds))
		if firstClear then
			AnnouncementService.Announce(`\u{1F451} {player.DisplayName} defeated the {enemyDef.DisplayName} for the first time!`, Color3.fromHex("FFC21A"))
			-- the next zone is no longer locked; reopen it softly if they're standing in it later
		end
		DataService.SaveNow(player)
		-- boss comes back later while the player stays in the zone
		task.delay(Zones.BossRespawnSeconds, function()
			if runs[player] == run then
				spawnBoss(run)
			end
		end)
		return
	end

	-- normal enemy (or a boss minion)
	if index > 0 then
		local cash = math.floor(def.KillCash * Economy.IncomeBoost(data))
		CashService.Add(player, cash, "Kill")
		QuestService.Record(player, "Kill", { Zone = run.Zone, Enemy = model:GetAttribute("EnemyId") })
		AchievementService.Bump(player, "Kills")
		Net.Fire("DamageNumber", player, model:GetPivot().Position + Vector3.new(0, 5, 0), cash, "5CE65C", `+{Format.Cash(cash)}`)
		local drop = rollDrop(def.SeedDrop)
		if drop then
			giveSeeds(player, { [drop] = 1 })
			local fruit = Fruits.Get(drop)
			AnnouncementService.Notify(player, `\u{1F331} It dropped a {fruit and fruit.DisplayName or drop} Seed!`, Color3.fromHex("5CE65C"))
		end
		local spawn = def.Spawns[index]
		task.delay(Zones.RespawnSeconds, function()
			if runs[player] == run and spawn then
				spawnOne(run, spawn.Enemy, spawnPoint(run.Zone, spawn.At, spawn.Side), index)
			end
		end)
	end
end

-- Tracking ------------------------------------------------------------------------------------

local function update(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or not humanoid or humanoid.Health <= 0 or not DataService.Get(player) then
		closeRun(player)
		return
	end
	local zoneId = World.ZoneAt(root.Position)
	local run = runs[player]
	if zoneId == 0 or not Zones.Get(zoneId) then
		closeRun(player)
		return
	end
	if not run or run.Zone ~= zoneId then
		openRun(player, zoneId)
		run = runs[player]
	end
	-- boss fight flag: boss awake and you're close to it
	if run then
		local awake, at = EnemyService.BossActive(run)
		local fighting = awake and at ~= nil and (root.Position - at).Magnitude <= Zones.BossArenaRadius
		player:SetAttribute("BossFight", fighting or nil)
		-- no hovering against a boss you haven't beaten yet (rematches are fine)
		if fighting and not run.Passive and player:GetAttribute("Hovering") then
			player:SetAttribute("Hovering", false)
		end
	end
end

function ZoneService.Init()
	Net.On("SetHover", onSetHover)
	Net.On("Dodge", onDodge)
	Net.On("SetHoverLevel", onSetHoverLevel)
	Players.PlayerRemoving:Connect(function(player)
		lastDodge[player] = nil
	end)
	-- un-absorbing your fruit drops you out of hover
	local function watchFruit(player: Player)
		player:GetAttributeChangedSignal("EquippedFruit"):Connect(function()
			if (player:GetAttribute("EquippedFruit") or "") == "" and player:GetAttribute("Hovering") then
				player:SetAttribute("Hovering", false)
			end
		end)
	end
	for _, player in Players:GetPlayers() do
		watchFruit(player)
	end
	Players.PlayerAdded:Connect(watchFruit)
	-- enemies don't physically bump players (attacks are distance checks), or each other
	pcall(function()
		PhysicsService:RegisterCollisionGroup("Enemies")
		PhysicsService:RegisterCollisionGroup("Players")
		PhysicsService:CollisionGroupSetCollidable("Enemies", "Players", false)
		PhysicsService:CollisionGroupSetCollidable("Enemies", "Enemies", false)
	end)
	enemiesRoot = workspace:FindFirstChild("ZoneEnemies") :: Folder
	if not enemiesRoot then
		enemiesRoot = Instance.new("Folder")
		enemiesRoot.Name = "ZoneEnemies"
		enemiesRoot.Parent = workspace
	end
end

function ZoneService.Start()
	EnemyService.Died:Connect(onEnemyDied)
	local function onCharacter(character: Model)
		for _, d in character:GetDescendants() do
			if d:IsA("BasePart") then
				d.CollisionGroup = "Players"
			end
		end
		character.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then
				d.CollisionGroup = "Players"
			end
		end)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		closeRun(player)
		bossReadyAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(update, player)
				if not ok then
					warn("ZoneService:", err)
				end
			end
		end
	end)
end

-- Studio/test helper (DevHook): forget this player's boss cooldowns.
function ZoneService.DebugResetBoss(player: Player)
	bossReadyAt[player] = nil
end

return ZoneService
