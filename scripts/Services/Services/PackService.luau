--!strict
-- Gardening Packs (Config/Packs): OpenPack rolls a pack of one zone (server side) and gives the
-- reward; the client plays the rolling strip, landing on what you got. UseBooster spends a booster
-- to take time off every growing plant and every regrowing fruit slot in your garden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Packs = require(Shared.Config.Packs)
local Fruits = require(Shared.Config.Fruits)
local Rarities = require(Shared.Config.Rarities)
local Net = require(Shared.Net)
local DataService = require(script.Parent.DataService)
local AnnouncementService = require(script.Parent.AnnouncementService)

local PackService = {}

local function onOpen(player: Player, zoneKey: string): (boolean, string, any?)
	local data = DataService.Get(player)
	local zoneId = tonumber(zoneKey)
	if not data or not zoneId or ((data.Packs or {})[zoneKey] or 0) < 1 then
		return false, "You don't have that pack."
	end
	local entry = Packs.Roll(zoneId)
	DataService.Update(player, "Packs", function(packs)
		packs[zoneKey] -= 1
		if packs[zoneKey] <= 0 then
			packs[zoneKey] = nil
		end
		return nil
	end)
	local message
	if entry.Kind == "Booster" then
		local booster = Packs.BoosterById[entry.Id]
		DataService.Update(player, "Boosters", function(boosters)
			boosters = boosters or {}
			boosters[entry.Id] = (boosters[entry.Id] or 0) + 1
			return boosters
		end)
		message = `You got a {booster.Name}!`
	else
		local fruit = Fruits.Get(entry.Id)
		DataService.Update(player, "Seeds", function(seeds)
			seeds[entry.Id] = (seeds[entry.Id] or 0) + 1
			return nil
		end)
		local name = fruit and (fruit.DisplayName:gsub(" Fruit$", "")) .. " Seed" or entry.Id
		message = `You got a {name}!`
		if Fruits.IsBoss(entry.Id) and fruit then
			AnnouncementService.Announce(`\u{1F4E6} {player.DisplayName} got a {fruit.Rarity:upper()} {name} from a Gardening Pack!`, Rarities.Get(fruit.Rarity).Color)
		end
	end
	DataService.SaveNow(player)
	return true, message, { Kind = entry.Kind, Id = entry.Id }
end

local function onUseBooster(player: Player, id: string): (boolean, string)
	local data = DataService.Get(player)
	local booster = Packs.BoosterById[id]
	if not data or not booster or ((data.Boosters or {})[id] or 0) < 1 then
		return false, "You don't have that booster."
	end
	-- only worth it if something is growing
	local growing = 0
	local now = os.time()
	for _, plant in data.Plants do
		local fruit = Fruits.Get(plant.Fruit)
		if fruit and not plant.Grown then
			plant.PlantedAt -= booster.Seconds
			growing += 1
		end
		for _, slot in plant.Grown and plant.Slots or {} do
			if not slot.Ripe and not slot.Spent and slot.ReadyAt > now then
				slot.ReadyAt -= booster.Seconds
				growing += 1
			end
		end
	end
	if growing == 0 then
		return false, "Nothing is growing right now!"
	end
	DataService.Update(player, "Boosters", function(boosters)
		boosters[id] -= 1
		if boosters[id] <= 0 then
			boosters[id] = nil
		end
		return nil
	end)
	DataService.Update(player, "Plants", function()
		return nil
	end)
	return true, `{booster.Icon} {booster.Name}! {growing} plants grew faster.`
end

function PackService.Init()
	Net.OnInvoke("OpenPack", onOpen)
	Net.OnInvoke("UseBooster", onUseBooster)
end

function PackService.Start() end

return PackService
