--!strict
-- Owns every player's saved data (ProfileStore session-locked profiles).
--
-- Rules:
--  * Other services read with DataService.Get(player) and write ONLY through
--    DataService.Set / DataService.Update so changes are replicated to the owner.
--  * If a profile cannot be loaded the player is kicked. We never play on blank data,
--    so a DataStore outage can never overwrite real progress.
--  * Schema changes: bump GameSettings.DataVersion and add a function to MIGRATIONS.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ProfileStore = require(ServerScriptService.Packages.ProfileStore)
local Shared = ReplicatedStorage.Shared
local GameSettings = require(Shared.Config.GameSettings)
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)

local DataService = {}

DataService.ProfileLoaded = Signal.new() -- (player, data)
DataService.ProfileReleasing = Signal.new() -- (player, data) fired before the session ends

-- Saved fields for a brand-new player. ProfileStore:Reconcile() also uses this to fill
-- fields that older profiles don't have yet. No nil values allowed here.
local TEMPLATE = {
	DataVersion = GameSettings.DataVersion,
	StarterGiven = false,

	Cash = 0,
	Upgrades = { Strength = 0, Health = 0, Cash = 0, Luck = 0, Speed = 0, PlantCap = 0, HoverSpeed = 0 },
	HoverLevelPick = -1, -- Hover Speed level picked on the Upgrades bar; -1 = their highest

	Seeds = {}, -- [fruitId] = count
	-- [plantUid] = { Fruit, PlantedAt, Grown, X, Z (plot-local position, studs), Rot (degrees),
	--               BestMut (best mutation ever grown = income), BestKg (heaviest fruit ever),
	--               Slots = { { Ripe, ReadyAt, Mut, Kg } x GameSettings.FruitSlots },
	--               Banked (uncollected cash), IncomeSince (timestamp income counts from) }
	Plants = {},
	-- The fruit you have eaten (its power is yours). Fruit = "" when none.
	Power = { Fruit = "", Mut = "", Kg = 0 },
	-- Picked fruits you keep: { { Id, Fruit, Mut, Kg } }. Size limit = Economy.StorageCap.
	Storage = {},
	StorageBonus = 0, -- extra storage slots bought with Robux
	Hotbar = {}, -- ["1".."9"] = "S:<fruitId>" (seed stack) or "F:<storageId>" (picked fruit)
	BattleSlots = 0, -- battle slots bought with cash (0 or 1); passes add the rest
	Battle = {}, -- storage ids of the fruits in your battle slots (in order)
	CapsulesOwned = 0, -- income capsules bought (0-4, bought in order)
	Capsules = {}, -- ["1".."4"] = { Id, Fruit, Mut, Kg } fruit sitting in that capsule

	Likes = 0, -- likes other players gave your garden (all time)
	LikesGiven = {}, -- [ownerUserId as string] = day number you last liked them (1 like per garden per day)
	Records = {}, -- [fruitId] = heaviest kg you ever grew (feeds the global leaderboards)

	ShopWindow = 0, -- restock window the ShopBought counts belong to
	ShopBought = {}, -- [fruitId] = seeds bought this restock window

	Index = { Discovered = {}, Mutations = {} },
	Stages = { Highest = 0 }, -- old private-arena stages (retired); kept so old saves load
	Bosses = {}, -- [zoneId as string] = times you beat that zone's boss
	-- Active = { [questId] = progress }, Done = { [questId] = true },
	-- Daily = { Day, Ids, Progress = { [id] = n }, Claimed = { [id] = true }, Bonus }
	Quests = { Active = {}, Done = {}, Daily = { Day = 0, Ids = {}, Progress = {}, Claimed = {}, Bonus = false } },
	Chests = {}, -- [chestId] = os.time() it was last opened
	Streak = { Day = 0, Last = 0 },
	LastOnline = 0,
	Passes = {}, -- [passKey] = true (Config.Monetization); also Starter = true after the Starter Pack
	Receipts = {}, -- [PurchaseId] = os.time() of developer products already granted
	LastGift = 0, -- os.time() the free gift was last claimed
	Stats = { Grown = 0, Kills = 0, BossKills = 0, CashEarned = 0, Mutated = 0, Chests = 0, Quests = 0, DailyBonus = 0, Deaths = 0, CommonBoss = 0 },
	Achievements = {}, -- [achievementId] = tiers claimed (Config/Achievements)
	Medals = 0,
	MedalShop = {}, -- [itemId] = times bought
	Title = "", -- equipped title shown over your head ("" = none)
	PotionUntil = 0, -- 2x Cash potion active until this os.time()
	Absorbed = {}, -- [fruitId] = true for every fruit you've ever absorbed
	PetTokens = 0,
	WitchPerk = "", -- "Luck" | "Damage" | "Health": Witch Hazel's permanent +10% (Config/Witch)
	Potions = {}, -- [potionId] = count in the backpack (Config/Witch)
	PotionTime = {}, -- [potionId] = seconds left of a drunk potion (ticks only while online)
	Trials = {}, -- [trialId] = true once won + claimed: that fruit's trial passive (Config/Trials)
	Pets = {}, -- [petUid] = petId (Config/Pets)
	PetEquipped = {}, -- list of equipped pet uids
	PetStorage = 0, -- storage upgrades bought from Pet Keeper Pip (tokens)
	PetStorageRobux = 0, -- "PetStorage" Robux products bought (+50 each)
	Codes = {}, -- [code] = true for store codes already redeemed
	Packs = {}, -- [zoneId as string] = Gardening Packs of that zone (Config/Packs)
	Boosters = {}, -- [boosterId] = count (Config/Packs)
	PetMultiOpen = 0, -- Pip upgrades: +1 egg per open each (Pets.MultiOpenMax)
	PetAutoOpen = false, -- Pip upgrade: the egg window can auto-hatch
	PetIndex = {}, -- [petId] = true once hatched (egg window shows silhouettes until then)
	PetSlots = 0, -- extra slots bought with tokens (0 or 1); the Robux pass adds another
}

-- MIGRATIONS[n] upgrades a profile from version n-1 to n.
local MIGRATIONS: { [number]: (data: any) -> () } = {
	-- v2: capsule pots -> open garden plots. Old pot plants get laid out on a grid.
	[2] = function(data)
		local i = 0
		for _, plant in data.Plants do
			if plant.X == nil then
				local col, row = i % 4, i // 4
				plant.X = -27 + col * 18
				plant.Z = -22 + row * 15
				plant.Rot = 0
				i += 1
			end
			plant.Pot = nil
		end
		if data.Upgrades then
			-- Reconcile already added PlantCap = 0, so carry the old pot upgrades over explicitly
			data.Upgrades.PlantCap = math.max(data.Upgrades.PlantCap or 0, data.Upgrades.Pots or 0)
			data.Upgrades.Pots = nil
		end
	end,
	-- v3: one fruit per plant -> 3 regrowing fruit slots; the eaten fruit becomes data.Power.
	[3] = function(data)
		local now = os.time()
		for uid, plant in data.Plants do
			if plant.BestMut == nil then
				plant.BestMut = plant.Mut or ""
			end
			plant.BestKg = plant.BestKg or 0
			if plant.Slots == nil then
				plant.Slots = {}
				for i = 1, 3 do
					plant.Slots[i] = { Ripe = false, ReadyAt = now, Mut = "", Kg = 0 }
				end
			end
			if data.Equipped == uid and plant.Grown then
				data.Power = { Fruit = plant.Fruit, Mut = plant.Mut or "", Kg = 0 }
			end
			plant.Mut = nil
			plant.Plucked = nil
		end
		data.Equipped = nil
	end,
	-- v4: arena stages -> open-world zone bosses. Beating stage 5 (the Bramble King) = zone 1 boss.
	[4] = function(data)
		data.Bosses = data.Bosses or {}
		if (data.Stages and data.Stages.Highest or 0) >= 5 then
			data.Bosses["1"] = math.max(data.Bosses["1"] or 0, 1)
		end
	end,
}

local store = ProfileStore.New(GameSettings.DataStoreName, TEMPLATE)
local profiles: { [Player]: any } = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

local function migrate(data: any)
	local version = data.DataVersion or 1
	while version < GameSettings.DataVersion do
		version += 1
		local step = MIGRATIONS[version]
		if step then
			step(data)
		end
		data.DataVersion = version
	end
end

local function giveStarterItems(data: any)
	if data.StarterGiven then
		return
	end
	data.StarterGiven = true
	data.Cash = GameSettings.StartingCash
	for fruitId, count in GameSettings.StartingSeeds do
		data.Seeds[fruitId] = (data.Seeds[fruitId] or 0) + count
	end
end

local function replicate(player: Player, key: string, value: any)
	Net.Fire("DataSync", player, key, value)
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile == nil then
		if player.Parent == Players then
			player:Kick("Your data couldn't be loaded right now. Your progress is safe, please rejoin in a moment.")
		end
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	migrate(profile.Data)
	giveStarterItems(profile.Data)

	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if player.Parent == Players then
			player:Kick("Your data was opened on another server. Please rejoin.")
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	profiles[player] = profile
	DataService.ProfileLoaded:Fire(player, profile.Data)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Data.LastOnline = os.time()
	DataService.ProfileReleasing:Fire(player, profile.Data)
	profile:EndSession()
end

-- Public API ---------------------------------------------------------------------

-- Returns the live data table, or nil if the profile isn't loaded (yet / anymore).
-- Treat it as read-only; write through Set/Update.
function DataService.Get(player: Player): any?
	local profile = profiles[player]
	return profile and profile.Data
end

function DataService.IsLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

-- Yields until the player's data is loaded; returns nil if they leave first.
function DataService.WaitFor(player: Player): any?
	while player.Parent == Players do
		local data = DataService.Get(player)
		if data then
			return data
		end
		task.wait(0.1)
	end
	return nil
end

-- Replace a top-level field and replicate it.
function DataService.Set(player: Player, key: string, value: any)
	local data = DataService.Get(player)
	assert(data, `DataService.Set: no profile for {player.Name}`)
	assert(TEMPLATE[key] ~= nil, `DataService.Set: unknown key {key}`)
	data[key] = value
	replicate(player, key, value)
end

-- Mutate a top-level field in place (tables) or return a new value (primitives).
-- fn(current) -> newValue?   If fn returns nil the field is assumed mutated in place.
function DataService.Update(player: Player, key: string, fn: (any) -> any?)
	local data = DataService.Get(player)
	assert(data, `DataService.Update: no profile for {player.Name}`)
	assert(TEMPLATE[key] ~= nil, `DataService.Update: unknown key {key}`)
	local result = fn(data[key])
	if result ~= nil then
		data[key] = result
	end
	replicate(player, key, data[key])
end

-- Force a save now (after big rewards or Robux purchases).
function DataService.SaveNow(player: Player)
	local profile = profiles[player]
	if profile and profile:IsActive() then
		profile:Save()
	end
end

function DataService.Init()
	Net.On("ClientReady", function(player)
		local data = DataService.WaitFor(player)
		if data then
			replicate(player, "*", deepCopy(data))
		end
	end)
end

function DataService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return DataService
