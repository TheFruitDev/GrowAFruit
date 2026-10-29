--!strict
-- Planting, growth, fruit slots and selling of plants on the player's garden plot.
--
-- Plants are placed freely on the plot's soil (plot-local X/Z saved in data, checked with
-- Economy.CanPlace so the client preview and the server agree). Growth is timestamp based
-- (PlantedAt + GrowTime), so plants keep growing while the player is offline.
--
-- A grown plant carries GameSettings.FruitSlots fruits. Each slot ripens at ReadyAt and rolls its
-- own weight (Config.Weights) and mutation at that moment; the roll is saved, so rejoining can
-- never reroll it. Eating a fruit (PowerService) empties its slot and starts the regrow timer.
-- The plant earns from the BEST mutation it has ever grown (BestMut), so eating never costs income.
-- One 1 s scheduler grows plants and ripens slots for everyone online.
--
-- Plant models live in <plot>.Plants (named by plant uid) and carry attributes for the client:
--   PlantUid, Fruit, BestMutation, BestKg, PlantedAt, Grown, OwnerUserId, BaseScale

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage.Shared
local Fruits = require(Shared.Config.Fruits)
local Mutations = require(Shared.Config.Mutations)
local Rarities = require(Shared.Config.Rarities)
local Weights = require(Shared.Config.Weights)
local GameSettings = require(Shared.Config.GameSettings)
local Economy = require(Shared.Economy)
local RNG = require(Shared.RNG)
local Net = require(Shared.Net)
local Format = require(Shared.Util.Format)
local Signal = require(Shared.Util.Signal)
local PlantModels = require(ServerScriptService.Modules.PlantModels)
local DataService = require(script.Parent.DataService)
local QuestService = require(script.Parent.QuestService)
local AchievementService = require(script.Parent.AchievementService)
local BaseService = require(script.Parent.BaseService)
local CashService = require(script.Parent.CashService)
local IncomeService = require(script.Parent.IncomeService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local GardenService = {}

local models: { [Player]: { [string]: Model } } = {}
local debugNextMutation: { [Player]: string } = {} -- Studio testing only (DevHook)
local debugNextWeight: { [Player]: number } = {} -- Studio testing only (DevHook), a multiplier

GardenService.RecordBeaten = Signal.new() -- (player, fruitId, kg) a new personal heaviest fruit

-- Helpers -------------------------------------------------------------------------

local function replicatePlants(player: Player)
	DataService.Update(player, "Plants", function()
		return nil
	end)
end

local function destroyModel(player: Player, uid: string)
	local perPlayer = models[player]
	local model = perPlayer and perPlayer[uid]
	if model then
		model:Destroy()
		perPlayer[uid] = nil
	end
end

local function emptySlots(readyAt: number): { any }
	local slots = {}
	for i = 1, GameSettings.FruitSlots do
		slots[i] = { Ripe = false, ReadyAt = readyAt, Mut = "", Kg = 0 }
	end
	return slots
end

local function renderPlant(player: Player, uid: string, plant: any)
	destroyModel(player, uid)
	local plot = BaseService.GetBase(player)
	local at = BaseService.PlotToWorld(player, plant.X, plant.Z)
	if not plot or not at then
		return
	end
	local model = PlantModels.Build(plant.Fruit, plant.Grown and plant.BestMut or "", plant.Grown and plant.Slots or nil)
	model.Name = uid
	model:SetAttribute("BaseScale", Economy.PlantScale(plant.Fruit))
	PlantModels.SetGrowth(model, Economy.GrowthProgress(plant, os.time()))
	model:PivotTo(at * CFrame.Angles(0, math.rad(plant.Rot or 0), 0))
	model:SetAttribute("PlantUid", uid)
	model:SetAttribute("Fruit", plant.Fruit)
	model:SetAttribute("BestMutation", plant.Grown and plant.BestMut or "")
	model:SetAttribute("BestKg", plant.BestKg or 0)
	model:SetAttribute("PlantedAt", plant.PlantedAt)
	model:SetAttribute("Grown", plant.Grown)
	model:SetAttribute("OwnerUserId", player.UserId)
	model.Parent = (plot :: any).Plants
	models[player] = models[player] or {}
	models[player][uid] = model
end

-- Luck upgrade x 2x Luck pass (capped in RNG.MutationOdds). The pass is a probability
-- modifier, so it's inactive for players restricted from paid random items.
local function mutationChanceMultiplier(player: Player, data: any): number
	return Economy.LuckMultiplier(data, player:GetAttribute("PaidRandomRestricted") == false)
end

local function fruitName(fruit: any, mutationId: string): string
	local mutation = mutationId ~= "" and Mutations.Get(mutationId) or nil
	return (mutation and (mutation.DisplayName:upper() .. " ") or "") .. fruit.DisplayName
end

-- Server-wide shout-outs for rare outcomes. Returns true if anything was announced.
local function announceRipe(player: Player, fruit: any, slot: any, tier: Weights.WeightTier?): boolean
	local rarity = Rarities.Get(fruit.Rarity)
	local mutation = slot.Mut ~= "" and Mutations.Get(slot.Mut) or nil
	local rareMutation = mutation ~= nil and mutation.Chance <= GameSettings.AnnounceMutationMaxChance
	local huge = tier ~= nil and tier.Announce
	if not rareMutation and not huge then
		return false
	end
	local name = (huge and "HUGE " or "") .. fruitName(fruit, slot.Mut)
	local odds = rareMutation and mutation and ` ({RNG.OneIn(mutation.Chance)})` or ""
	local color = (mutation and mutation.Color) or (tier and tier.Color) or rarity.Color
	AnnouncementService.Announce(`✨ {player.DisplayName} grew a {name} ({Format.Kg(slot.Kg)})!{odds}`, color)
	return true
end

-- Ripen one fruit slot: roll weight + mutation, maybe upgrade the plant's best mutation.
-- Returns true if something worth saving immediately happened.
local function ripenSlot(player: Player, data: any, uid: string, plant: any, index: number, quiet: boolean): boolean
	local fruit = Fruits.Get(plant.Fruit)
	local slot = plant.Slots[index]
	if not fruit or not slot or slot.Ripe then
		return false
	end
	local now = os.time()
	local mutation = debugNextMutation[player] or RNG.RollMutation(mutationChanceMultiplier(player, data))
	local multiplier = debugNextWeight[player] or RNG.RollWeightMultiplier()
	debugNextMutation[player] = nil
	debugNextWeight[player] = nil
	local kg = math.round(Weights.Base(fruit.Rarity) * multiplier * 100) / 100
	slot.Ripe = true
	slot.Mut = mutation
	slot.Kg = kg
	QuestService.Record(player, "Grow", { Fruit = plant.Fruit, Mut = mutation })
	if mutation ~= "" then
		AchievementService.Bump(player, "Mutated")
	end
	local tier = Weights.TierFor(multiplier)

	-- records
	local upgraded = false
	if Economy.BetterMutation(mutation, plant.BestMut) then
		-- bank what the plant earned at its old rate before the rate goes up
		plant.Banked = Economy.PendingCash(plant, now)
		plant.IncomeSince = now
		plant.BestMut = mutation
		upgraded = true
	end
	if kg > (plant.BestKg or 0) then
		plant.BestKg = kg
	end
	if kg > (data.Records[plant.Fruit] or 0) then
		data.Records[plant.Fruit] = kg
		GardenService.RecordBeaten:Fire(player, plant.Fruit, kg)
	end
	data.Index.Discovered[plant.Fruit] = data.Index.Discovered[plant.Fruit] or now
	if mutation ~= "" then
		data.Index.Mutations[plant.Fruit] = data.Index.Mutations[plant.Fruit] or {}
		data.Index.Mutations[plant.Fruit][mutation] = true
	end

	local special = mutation ~= "" or tier ~= nil
	if not quiet then
		Net.Fire("FruitRipened", player, uid, index, plant.Fruit, mutation, kg, tier and tier.Id or "", upgraded)
		announceRipe(player, fruit, slot, tier)
	end
	return special or upgraded
end

-- Finish a plant: start income, record discovery; every fruit slot ripens right away.
local function completeGrowth(player: Player, data: any, uid: string, plant: any, quiet: boolean)
	local fruit = Fruits.Get(plant.Fruit)
	if not fruit or plant.Grown then
		return
	end
	local now = os.time()
	local grownAt = math.min(now, plant.PlantedAt + fruit.GrowTime)
	plant.Grown = true
	plant.IncomeSince = grownAt
	plant.Banked = plant.Banked or 0
	plant.Slots = emptySlots(grownAt)
	data.Stats.Grown += 1
	local important = Rarities.Get(fruit.Rarity).Rank >= GameSettings.AnnounceFruitMinRank
	for i = 1, GameSettings.FruitSlots do
		important = ripenSlot(player, data, uid, plant, i, quiet) or important
	end

	replicatePlants(player)
	DataService.Update(player, "Index", function()
		return nil
	end)
	DataService.Update(player, "Stats", function()
		return nil
	end)
	renderPlant(player, uid, plant)
	if not quiet then
		Net.Fire("PlantGrown", player, uid, plant.Fruit, plant.BestMut)
		if Rarities.Get(fruit.Rarity).Rank >= GameSettings.AnnounceFruitMinRank then
			AnnouncementService.Announce(`🌳 {player.DisplayName} grew a {fruit.DisplayName} tree!`, Rarities.Get(fruit.Rarity).Color)
		end
	end
	if important then
		DataService.SaveNow(player)
	end
end

-- Ripen every due slot on every grown plant. quiet = offline catch-up (no per-fruit popups).
local function ripenDue(player: Player, data: any, quiet: boolean)
	local now = os.time()
	local important = false
	for uid, plant in data.Plants do
		if plant.Grown and plant.Slots then
			local changed = false
			for i, slot in plant.Slots do
				if not slot.Ripe and now >= slot.ReadyAt then
					important = ripenSlot(player, data, uid, plant, i, quiet) or important
					changed = true
				end
			end
			if changed then
				renderPlant(player, uid, plant)
			end
		end
	end
	return important
end

-- Remote handlers ---------------------------------------------------------------------

local function onPlantSeed(player: Player, fruitId: string, x: number, z: number): (boolean, string)
	local data = DataService.Get(player)
	if not data or not BaseService.GetBase(player) then
		return false, "Your garden isn't ready yet."
	end
	local fruit = Fruits.Get(fruitId)
	if not fruit then
		return false, "Unknown seed."
	end
	if (data.Seeds[fruitId] or 0) < 1 then
		return false, `You don't have any {fruit.DisplayName} seeds.`
	end
	if not BaseService.IsNearPlot(player, GameSettings.PlantDistance) then
		return false, "Go to your garden to plant."
	end
	local ok, reason = Economy.CanPlace(data, fruitId, x, z)
	if not ok then
		return false, reason
	end

	local uid = HttpService:GenerateGUID(false)
	local plant = {
		Fruit = fruitId,
		PlantedAt = os.time(),
		Grown = false,
		X = math.round(x * 10) / 10,
		Z = math.round(z * 10) / 10,
		Rot = math.random(0, 359),
		BestMut = "",
		BestKg = 0,
		Slots = emptySlots(0),
		Banked = 0,
		IncomeSince = 0,
	}
	DataService.Update(player, "Seeds", function(seeds)
		seeds[fruitId] -= 1
		if seeds[fruitId] <= 0 then
			seeds[fruitId] = nil
		end
		return nil
	end)
	data.Plants[uid] = plant
	replicatePlants(player)
	renderPlant(player, uid, plant)
	QuestService.Record(player, "Plant")
	return true, `Planted {fruit.DisplayName}! Ready in {Format.Clock(fruit.GrowTime)}`
end

local function onSellPlant(player: Player, uid: string): (boolean, string)
	local data = DataService.Get(player)
	local plant = data and data.Plants[uid]
	if not data or not plant then
		return false, "That plant doesn't exist."
	end
	local fruit = Fruits.Get(plant.Fruit)
	local collected = IncomeService.Collect(player, uid)
	local value = Economy.SellValue(plant)

	data.Plants[uid] = nil
	replicatePlants(player)
	destroyModel(player, uid)
	if value > 0 then
		CashService.Add(player, value, "SellPlant")
	end
	local name = fruit and fruit.DisplayName or "plant"
	local extra = collected > 0 and ` (+{Format.Cash(collected)} collected)` or ""
	return true, `Sold {name} for {Format.Cash(value)}{extra}`
end

-- Lifecycle ------------------------------------------------------------------------

local function onBaseAssigned(player: Player, _plot: Model)
	local data = DataService.Get(player)
	if not data then
		return
	end
	-- 1) catch up plants that finished growing while offline
	local now = os.time()
	for uid, plant in data.Plants do
		local fruit = Fruits.Get(plant.Fruit)
		if not fruit then
			warn(`GardenService: unknown fruit {plant.Fruit} in {player.Name}'s data`)
		elseif not plant.Grown and now >= plant.PlantedAt + fruit.GrowTime then
			completeGrowth(player, data, uid, plant, true)
		end
	end
	-- 2) bank offline income (before offline ripening, so a new best mutation never pays backwards)
	IncomeService.ApplyOffline(player)
	-- 3) ripen fruit that regrew while offline, then show every plant
	if ripenDue(player, data, true) then
		DataService.SaveNow(player)
	end
	replicatePlants(player)
	for uid, plant in data.Plants do
		if Fruits.Get(plant.Fruit) then
			renderPlant(player, uid, plant)
		end
	end
end

local function onBaseReleased(player: Player, _plot: Model)
	for uid in models[player] or {} do
		destroyModel(player, uid)
	end
	models[player] = nil
	debugNextMutation[player] = nil
	debugNextWeight[player] = nil
end

local function tick()
	local now = os.time()
	for _, player in Players:GetPlayers() do
		local data = DataService.Get(player)
		local perPlayer = models[player]
		if data and perPlayer then
			for uid, plant in data.Plants do
				if not plant.Grown then
					local progress = Economy.GrowthProgress(plant, now)
					if progress >= 1 then
						completeGrowth(player, data, uid, plant, false)
					elseif perPlayer[uid] then
						PlantModels.SetGrowth(perPlayer[uid], progress)
					end
				end
			end
			local before = false
			for _, plant in data.Plants do
				for _, slot in plant.Grown and plant.Slots or {} do
					if not slot.Ripe and now >= slot.ReadyAt then
						before = true
					end
				end
			end
			if before then
				if ripenDue(player, data, false) then
					DataService.SaveNow(player)
				end
				replicatePlants(player)
			end
		end
	end
end

-- Public API ------------------------------------------------------------------------

-- Re-render one plant after its data changed.
function GardenService.RefreshPlant(player: Player, uid: string)
	local data = DataService.Get(player)
	local plant = data and data.Plants[uid]
	if plant then
		renderPlant(player, uid, plant)
	end
end

-- World position of a plant's base (for distance checks), or nil.
function GardenService.GetPlantPosition(player: Player, uid: string): Vector3?
	local data = DataService.Get(player)
	local plant = data and data.Plants[uid]
	local at = plant and BaseService.PlotToWorld(player, plant.X, plant.Z)
	return at and at.Position
end

-- Take a ripe fruit off a plant (eat / pluck). Returns the fruit record or nil.
-- The slot starts regrowing immediately, except on boss plants: their 3 fruits grow once, and the
-- plant disappears when the last one is picked.
function GardenService.TakeFruit(player: Player, uid: string, index: number): { Fruit: string, Mut: string, Kg: number }?
	local data = DataService.Get(player)
	local plant = data and data.Plants[uid]
	local slot = plant and plant.Grown and plant.Slots and plant.Slots[index]
	if not plant or not slot or not slot.Ripe then
		return nil
	end
	local taken = { Fruit = plant.Fruit, Mut = slot.Mut, Kg = slot.Kg }
	slot.Ripe = false
	slot.Mut = ""
	slot.Kg = 0
	slot.ReadyAt = os.time() + Economy.RegrowTime(plant.Fruit)
	if Fruits.IsBoss(plant.Fruit) then
		slot.Spent = true
		slot.ReadyAt = 2 ^ 31 -- never regrows
		local left = false
		for _, other in plant.Slots do
			if not other.Spent then
				left = true
			end
		end
		if not left then
			IncomeService.Collect(player, uid)
			data.Plants[uid] = nil
			replicatePlants(player)
			destroyModel(player, uid)
			return taken
		end
	end
	replicatePlants(player)
	renderPlant(player, uid, plant)
	return taken
end

-- Studio/test helpers (called from the DevHook only) --------------------------------

function GardenService.DebugSetNextMutation(player: Player, mutationId: string)
	debugNextMutation[player] = mutationId
end

function GardenService.DebugSetNextWeight(player: Player, multiplier: number)
	debugNextWeight[player] = multiplier
end

-- Finish growing every plant and make every empty slot due now.
function GardenService.DebugFinishGrowing(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local now = os.time()
	for _, plant in data.Plants do
		local fruit = Fruits.Get(plant.Fruit)
		if fruit and not plant.Grown then
			plant.PlantedAt = now - fruit.GrowTime
		end
		for _, slot in plant.Slots or {} do
			if not slot.Ripe and not slot.Spent then -- spent boss slots stay spent
				slot.ReadyAt = now
			end
		end
	end
end

function GardenService.Init()
	Net.OnInvoke("PlantSeed", onPlantSeed)
	Net.OnInvoke("SellPlant", onSellPlant)
end

function GardenService.Start()
	BaseService.BaseAssigned:Connect(onBaseAssigned)
	BaseService.BaseReleased:Connect(onBaseReleased)
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(tick)
			if not ok then
				warn("GardenService tick error:", err)
			end
		end
	end)
end

return GardenService
