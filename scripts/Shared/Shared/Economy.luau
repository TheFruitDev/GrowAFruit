--!strict
-- Pure economy math shared by server and client, so the numbers the UI shows are
-- computed exactly the way the server pays them. No side effects in here.

local Config = script.Parent.Config
local Fruits = require(Config.Fruits)
local Mutations = require(Config.Mutations)
local Rarities = require(Config.Rarities)
local Weights = require(Config.Weights)
local Zones = require(Config.Zones)
local GameSettings = require(Config.GameSettings)
local Monetization = require(Config.Monetization)
local Upgrades = require(Config.Upgrades)
local Achievements = require(Config.Achievements)
local Pets = require(Config.Pets)
local Witch = require(Config.Witch)

local Economy = {}

function Economy.MutationMultiplier(mutationId: string?): number
	local mutation = mutationId and Mutations.Get(mutationId)
	return mutation and mutation.CashMultiplier or 1
end

-- Cash per second a grown plant earns (0 while still growing). Uses the BEST mutation the plant
-- has ever grown, so eating or plucking its fruit never lowers income.
-- Plants no longer earn passively (income comes from capsules, fruit sales and kills). Kept so
-- old callers keep working.
function Economy.PlantCashRate(_plant: any): number
	return 0
end

-- Cash per second of one fruit sitting in an income capsule.
function Economy.CapsuleRate(record: any): number
	local fruit = record and Fruits.Get(record.Fruit)
	if not fruit then
		return 0
	end
	return fruit.CashPerSecond * Economy.MutationMultiplier(record.Mut) * Economy.WeightMultiplier(record.Fruit, record.Kg)
end

-- Capsule i can be bought once Zone i's boss is beaten (and the previous capsule is owned).
function Economy.CapsuleUnlocked(data: any, index: number): boolean
	return data.Bosses ~= nil and (data.Bosses[tostring(index)] or 0) > 0
end

-- Is mutation a better than mutation b? ("" = none)
function Economy.BetterMutation(a: string, b: string): boolean
	return Economy.MutationMultiplier(a) > Economy.MutationMultiplier(b)
end

-- Seconds for an emptied fruit slot to ripen again.
function Economy.RegrowTime(fruitId: string): number
	local fruit = Fruits.Get(fruitId)
	local rank = fruit and Rarities.Get(fruit.Rarity).Rank or 1
	return GameSettings.RegrowSecondsByRank[rank] or 60
end

-- Fruit storage slots: starting slots + 1 per zone cleared (capped) + bought slots.
function Economy.StorageCap(data: any): number
	local zonesCleared = Zones.Cleared(data)
	local slots = GameSettings.StartingStorage + math.min(zonesCleared, GameSettings.MaxStorageFromZones) + (data.StorageBonus or 0)
		+ Achievements.Owned(data, "Storage") * Achievements.StorageStep
	return math.min(slots, GameSettings.MaxStorage)
end

-- Sell price of one picked fruit.
function Economy.FruitValue(fruitId: string, mutationId: string, kg: number): number
	local fruit = Fruits.Get(fruitId)
	if not fruit then
		return 0
	end
	local weight = kg / Weights.Base(fruit.Rarity)
	return math.max(1, math.floor(fruit.CashPerSecond * GameSettings.FruitSellSeconds * Economy.MutationMultiplier(mutationId) * weight))
end

-- Weight multiplier of a fruit (1 = average) from its kg.
function Economy.WeightMultiplier(fruitId: string, kg: number): number
	local fruit = Fruits.Get(fruitId)
	return kg / Weights.Base(fruit and fruit.Rarity or "Common")
end

-- Does this player own a game pass? (data.Passes is kept in sync by MonetizationService)
function Economy.HasPass(data: any, key: string): boolean
	return data.Passes ~= nil and data.Passes[key] == true
end

-- Battle slots: 1 bought with cash + one per battle-slot pass.
function Economy.BattleSlotCount(data: any): number
	local count = math.min(data.BattleSlots or 0, 1)
	if Economy.HasPass(data, "BattleSlot2") or Achievements.Owned(data, "BattleSlot") > 0 then
		count += 1
	end
	if Economy.HasPass(data, "BattleSlot3") then
		count += 1
	end
	return count
end

-- Multiplies every capsule payout (2x Cash pass x Cash Boost upgrade).
function Economy.CashMultiplier(data: any): number
	local pass = Economy.HasPass(data, "DoubleCash") and Monetization.DoubleCashMultiplier or 1
	return pass * Economy.IncomeBoost(data)
end

-- Upgrades (see Config/Upgrades) ---------------------------------------------------------

function Economy.UpgradeLevel(data: any, id: string): number
	return data.Upgrades and data.Upgrades[id] or 0
end

-- Hover speed at a given Hover Speed level (cleared = hub or a zone whose boss they've beaten).
function Economy.HoverSpeedAt(level: number, cleared: boolean): number
	if cleared then
		return GameSettings.HoverFastSpeed + level * GameSettings.HoverSpeedPerUpgrade
	end
	return GameSettings.HoverSpeed + level * GameSettings.HoverSlowPerUpgrade
end

-- The Hover Speed level the player hovers at: their pick (-1 = highest), never above what they own.
function Economy.HoverLevel(data: any): number
	local owned = Economy.UpgradeLevel(data, "HoverSpeed")
	local pick = data.HoverLevelPick or -1
	if pick < 0 then
		return owned
	end
	return math.clamp(pick, 0, owned)
end

-- Hover speed actually used.
function Economy.HoverSpeed(data: any, cleared: boolean): number
	return Economy.HoverSpeedAt(Economy.HoverLevel(data), cleared)
end

-- Highest level this player may own right now (grows with zone bosses beaten).
function Economy.UpgradeCap(data: any, id: string): number
	local def = Upgrades.Get(id)
	if not def then
		return 0
	end
	local cap = def.Cap.Base + def.Cap.PerBoss * Zones.Cleared(data)
	return def.Cap.Max and math.min(cap, def.Cap.Max) or cap
end

-- Price of going from level to level + 1.
function Economy.UpgradeCost(id: string, level: number): number
	local def = Upgrades.Get(id)
	return def and math.floor(def.Base * def.Growth ^ level) or math.huge
end

-- How many levels (and the total price) the player can buy now, up to `want` levels.
function Economy.UpgradeAffordable(data: any, id: string, want: number): (number, number)
	local level = Economy.UpgradeLevel(data, id)
	local room = math.min(want, Economy.UpgradeCap(data, id) - level)
	local count, total = 0, 0
	while count < room do
		local price = Economy.UpgradeCost(id, level + count)
		if total + price > (data.Cash or 0) then
			break
		end
		total += price
		count += 1
	end
	return count, total
end

-- x3 per 10 levels: matches the 3x enemy scaling per zone.
function Economy.StatMultiplier(level: number): number
	return Upgrades.ZoneRatio ^ (level / Upgrades.LevelsPerZone)
end

function Economy.MaxHealth(data: any): number
	return math.floor(Upgrades.HealthBase * Economy.StatMultiplier(Economy.UpgradeLevel(data, "Health")) * (1 + Economy.PetBonus(data, "Health")) * (1 + Economy.WitchBonus(data, "Health")))
end

-- Witch Hazel: the permanent perk picked for her Venom quest + any potion being drunk right now.
-- stat = "Health" | "Luck" | "Damage".
function Economy.WitchBonus(data: any, stat: string): number
	local total = data.WitchPerk == stat and Witch.PerkBonus or 0
	for _, potion in Witch.Potions do
		if potion.Stat == stat and ((data.PotionTime or {})[potion.Id] or 0) > 0 then
			total += potion.Boost
		end
	end
	return total
end

-- Pets ------------------------------------------------------------------------------------------

-- Pet slots: 1, +1 bought with tokens, +1 from the Robux pass.
function Economy.PetSlots(data: any): number
	local slots = Pets.SlotDefault + math.min(data.PetSlots or 0, 1)
	if Economy.HasPass(data, Pets.Slot3Pass) then
		slots += 1
	end
	return slots
end

-- Sum of one buff over your equipped pets (0.08 = +8%).
function Economy.PetBonus(data: any, stat: string): number
	local total = 0
	for _, uid in data.PetEquipped or {} do
		local petId = data.Pets and data.Pets[uid]
		local pet = petId and Pets.Get(petId)
		if pet and pet.Buffs[stat] then
			total += pet.Buffs[stat]
		end
	end
	return total
end

-- Eggs you can open in one go (1 + Pip's multi-open upgrades).
function Economy.EggsPerOpen(data: any): number
	return 1 + math.min(data.PetMultiOpen or 0, Pets.MultiOpenMax)
end

-- Has this pet ever been hatched (or owned)? Undiscovered pets are silhouettes in the egg window.
function Economy.PetDiscovered(data: any, petId: string): boolean
	if data.PetIndex and data.PetIndex[petId] then
		return true
	end
	for _, owned in data.Pets or {} do
		if owned == petId then
			return true
		end
	end
	return false
end

-- How many pets you can own (Config/Pets storage rules).
function Economy.PetStorage(data: any): number
	return Pets.StorageBase + Pets.StorageRobuxStep * (data.PetStorageRobux or 0) + Pets.StorageStep * math.min(data.PetStorage or 0, Pets.StorageUpgrades)
end

function Economy.PetCount(data: any): number
	local count = 0
	for _ in data.Pets or {} do
		count += 1
	end
	return count
end

-- Has the Pet Keeper's quest been finished (eggs + pets unlocked)?
function Economy.PetsUnlocked(data: any): boolean
	return data.Quests ~= nil and data.Quests.Done ~= nil and data.Quests.Done.PK1 == true
end

-- Cash Boost upgrade x 2x Cash potion (Medal Shop): capsule, kill, boss, chest and sale cash.
function Economy.IncomeBoost(data: any): number
	local potion = (data.PotionUntil or 0) > os.time() and 2 or 1
	return (1 + Upgrades.CashPerLevel * Economy.UpgradeLevel(data, "Cash")) * potion * (1 + Economy.PetBonus(data, "Cash"))
end

-- Mutation chance multiplier: Luck upgrade x 2x Luck pass (the pass is a paid probability
-- modifier, so it only counts for players allowed paid random items). Capped in RNG.MutationOdds.
function Economy.LuckMultiplier(data: any, paidRandomAllowed: boolean): number
	local luck = (1 + Upgrades.LuckPerLevel * Economy.UpgradeLevel(data, "Luck")) * (1 + Economy.PetBonus(data, "Luck")) * (1 + Economy.WitchBonus(data, "Luck"))
	if paidRandomAllowed and Economy.HasPass(data, "DoubleLuck") then
		luck *= Monetization.LuckMultiplier
	end
	return luck
end

-- Total cash per second from every grown plant on the plot (pass multiplier included).
-- Total passive cash per second: every filled capsule (2x Cash pass included).
function Economy.TotalCashRate(data: any): number
	local total = 0
	for _, record in data.Capsules or {} do
		total += Economy.CapsuleRate(record)
	end
	return total * Economy.CashMultiplier(data)
end

-- Uncollected cash of one plant right now.
function Economy.PendingCash(plant: any, now: number): number
	return (plant.Banked or 0) + Economy.PlantCashRate(plant) * math.max(0, now - (plant.IncomeSince or now))
end

-- Everything waiting at the plot's collector.
function Economy.PendingTotal(data: any, now: number): number
	local total = 0
	for _, plant in data.Plants do
		total += Economy.PendingCash(plant, now)
	end
	return total * Economy.CashMultiplier(data)
end

function Economy.SellValue(plant: any): number
	local fruit = Fruits.Get(plant.Fruit)
	if not fruit then
		return 0
	end
	local multiplier = plant.Grown and Economy.MutationMultiplier(plant.BestMut) or 1
	-- boss seeds have no shop price: they sell for what one of their fruits would
	local base = fruit.SeedPrice > 0 and fruit.SeedPrice * GameSettings.SellRefund or fruit.CashPerSecond * GameSettings.FruitSellSeconds
	return math.floor(base * multiplier)
end

-- 0..1 growth progress.
function Economy.GrowthProgress(plant: any, now: number): number
	if plant.Grown then
		return 1
	end
	local fruit = Fruits.Get(plant.Fruit)
	if not fruit then
		return 0
	end
	return math.clamp((now - plant.PlantedAt) / fruit.GrowTime, 0, 1)
end

-- Plot ---------------------------------------------------------------------------------

function Economy.PlantCap(data: any): number
	local count = GameSettings.StartingPlantCap + (data.Upgrades.PlantCap or 0) * GameSettings.PlantCapPerExpansion
	count = math.clamp(count, 0, GameSettings.MaxPlantCap)
	if Economy.HasPass(data, "ExtraPlants") then
		count += Monetization.ExtraPlants
	end
	if Achievements.Owned(data, "Plants") > 0 then
		count += Achievements.ExtraPlants
	end
	return count
end

function Economy.PlantCount(data: any): number
	local count = 0
	for _ in data.Plants do
		count += 1
	end
	return count
end

-- Model scale of a fully grown plant (bigger for rarer fruit).
function Economy.PlantScale(fruitId: string): number
	local fruit = Fruits.Get(fruitId)
	local rank = fruit and Rarities.Get(fruit.Rarity).Rank or 1
	return GameSettings.PlantScaleByRank[rank] or 1
end

-- Footprint radius used to keep plants from overlapping.
function Economy.PlantRadius(fruitId: string): number
	return Economy.PlantScale(fruitId) * GameSettings.PlantRadiusPerScale
end

-- Can a fruitId seed go at plot-local (x, z)? Shared so the placement preview matches the server.
-- ignoreUid lets a plant be checked against everything but itself (for moving plants later).
function Economy.CanPlace(data: any, fruitId: string, x: number, z: number, ignoreUid: string?): (boolean, string)
	if not Fruits.Get(fruitId) then
		return false, "Unknown seed."
	end
	if Economy.PlantCount(data) >= Economy.PlantCap(data) then
		return false, `Your garden is full ({Economy.PlantCap(data)} plants). Sell one or expand your plot.`
	end
	local r = Economy.PlantRadius(fruitId)
	local half = GameSettings.PlotSize / 2
	if math.abs(x) > half.X - r * 0.6 or math.abs(z) > half.Y - r * 0.6 then
		return false, "Too close to the edge of your garden."
	end
	for uid, plant in data.Plants do
		if uid ~= ignoreUid and plant.X then
			local gap = Vector2.new(plant.X - x, plant.Z - z).Magnitude
			if gap < (r + Economy.PlantRadius(plant.Fruit)) * 0.75 then
				return false, "Too close to another plant."
			end
		end
	end
	return true, ""
end

-- How many seconds of offline income a player can bank.
-- Grows with zone bosses beaten and the offline game pass.
function Economy.OfflineCapSeconds(data: any): number
	local zonesCleared = Zones.Cleared(data)
	local hours = GameSettings.OfflineBaseCapHours + zonesCleared * GameSettings.OfflineCapPerZoneHours
	if data.Passes and data.Passes.OfflineBoost then
		hours += GameSettings.OfflinePassBonusHours
	end
	if Achievements.Owned(data, "Offline") > 0 then
		hours += Achievements.OfflineHours
	end
	return hours * 3600
end

return Economy
