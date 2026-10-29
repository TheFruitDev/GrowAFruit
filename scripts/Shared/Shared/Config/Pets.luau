--!strict
-- Pets: pet tokens, eggs, pets and their buffs.
--
-- Pet tokens drop from every zone boss from Zone 2 on (more each zone). Talk to the Pet Keeper in
-- Zone 2 and collect 50 tokens (they are NOT taken) to unlock eggs and pets. Eggs stand next to the
-- camps in Zones 2 / 4 / 6 / 8 and cost tokens. Every egg has 6 pets; rarer = stronger. The
-- rarest pet of each egg also FIGHTS next to you while your absorbed fruit's class matches.
-- Eggs are only bought with tokens (never Robux), but the odds are always shown anyway.
-- Individually sculpted voxel creatures; explicit stable IDs preserve saved collections.
-- Shape is only a broad category; PetModels owns each creature\'s actual anatomy.

export type PetDef = {
	Id: string,
	Name: string,
	Egg: string,
	Rarity: string, -- Common | Uncommon | Rare | Epic | Legendary | Mythic
	Chance: number, -- 0..1 within its egg
	Buffs: { [string]: number }, -- Damage / Health / Luck / Cash = +fraction, Heal = fraction of max HP every HealEvery s
	Class: string?, -- rarest pet only: fights with you when your fruit's class matches
	Shape: string, -- blob | cat | bird | dragon | bug
	Color: string,
	Accent: string,
}
export type EggDef = { Id: string, Name: string, Zone: number, Price: number, Color: string, Pets: { string } }

local Pets = {}

Pets.KeeperGoal = 50 -- tokens handed in to the Pet Keeper (his quest PK1)
Pets.SlotDefault = 1
Pets.Slot2Price = 300 -- tokens, bought from Pet Keeper Pip after his quest
Pets.Slot3Pass = "PetSlot3" -- Robux pass key (Config/Monetization)
-- Pet storage (how many pets you can own): 50 to start, +50 per Robux "PetStorage" product
-- (repeatable), +StorageStep per upgrade bought from Pip with tokens (StorageUpgrades max).
Pets.StorageBase = 50
Pets.StorageRobuxStep = 50
Pets.StorageStep = 25
Pets.StorageUpgrades = 8
function Pets.StoragePrice(bought: number): number -- tokens for Pip's next storage upgrade
	return 150 * (bought + 1)
end
-- Pip also sells: open more eggs at once (+1 per upgrade, up to +MultiOpenMax) and Auto-Open
-- (the egg window keeps hatching by itself until you switch it off).
Pets.MultiOpenMax = 4
function Pets.MultiOpenPrice(bought: number): number
	return 250 * (bought + 1)
end
Pets.AutoOpenPrice = 600
Pets.HealEvery = 5 -- seconds between Heal ticks
Pets.FightEvery = 1.4 -- seconds between fighting-pet hits
Pets.FightRange = 40 -- studs from you
Pets.FightDamage = 14 -- x your damage multiplier x egg tier
Pets.SellShare = 0.3 -- selling refunds this share of the egg's price in tokens

-- Tokens per boss kill: Zone 2 drops 18-30, every later zone x1.6. Zone 1 drops none.
function Pets.TokenRange(zoneId: number): (number, number)
	if zoneId < 2 then
		return 0, 0
	end
	local scale = 1.6 ^ (zoneId - 2)
	return math.floor(18 * scale), math.floor(30 * scale)
end

-- Which class each fruit fights as (same groups as the fighting styles in Poses).
Pets.FruitClass = {
	Ember = "Brawler", Magma = "Brawler", Stone = "Brawler", Gravity = "Brawler", Magnet = "Brawler",
	Breeze = "Kicker", Volt = "Kicker", Tempest = "Kicker", Thunderbird = "Kicker",
	Prism = "Mage", Gem = "Mage", Echo = "Mage", Rift = "Mage", Cosmic = "Mage", Aurora = "Mage", Eclipse = "Mage",
	Sprout = "Nature", Bramble = "Nature", Venom = "Nature", Syrup = "Nature", Bubble = "Nature", Frost = "Nature", Dune = "Nature",
}

Pets.RarityColors = {
	Common = "A0A7B0", Uncommon = "4CC95E", Rare = "3D8BFF", Epic = "A259FF", Legendary = "FFC21A", Mythic = "FF3D7F",
}

-- Each egg: tier scales the buffs. The same six slots in every egg, themed per zone.
local RARITIES = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic" }
local CHANCES = { 0.45, 0.28, 0.15, 0.08, 0.035, 0.005 }
local function buffsFor(slot: number, tier: number): { [string]: number }
	local t = ({ 1, 1.6, 2.4, 3.4 })[tier]
	if slot == 1 then
		return { Cash = 0.05 * t }
	elseif slot == 2 then
		return { Health = 0.08 * t }
	elseif slot == 3 then
		return { Damage = 0.08 * t }
	elseif slot == 4 then
		return { Luck = 0.1 * t }
	elseif slot == 5 then
		return { Heal = 0.02 * t, Cash = 0.05 * t }
	end
	return { Damage = 0.15 * t, Health = 0.15 * t }
end

local EGGS = {
	{ Id = "DesertEgg", Name = "Desert Egg", Zone = 2, Price = 25, Color = "F2C14E", Class = "Nature",
		Pets = {
			{ "Sand Tortoise", "blob", "E0B97A", "C99A5B", "Sandling" }, { "Cactus Cat", "cat", "7FBF3F", "4F8F3F", "CactusCat" }, { "Dune Scorpion", "bug", "D9A066", "8C5E3C", "DuneHopper" },
			{ "Mirage Fennec", "cat", "FF9A3D", "FFF4D6", "MirageFox" }, { "Sun Griffin", "bird", "FFC21A", "FF6A1A", "Sunbird" }, { "Oasis Drake", "dragon", "3FC8E8", "5BE36B", "OasisDragon" },
		} },
	{ Id = "FrostEgg", Name = "Frost Egg", Zone = 4, Price = 90, Color = "9FE3FF", Class = "Brawler",
		Pets = {
			{ "Snowy Hare", "cat", "F2F6FF", "BFE8FF", "Snowpuff" }, { "Frost Penguin", "bird", "BFE8FF", "6FB7E8", "FrostCat" }, { "Ice Ram", "cat", "6FB7E8", "2F6F9F", "IceBeetle" },
			{ "Tundra Yeti", "blob", "FFFFFF", "9FE3FF", "PolarPup" }, { "Aurora Kirin", "cat", "8CF2C8", "B98CFF", "AuroraOwl" }, { "Glacier Wyvern", "dragon", "6FB7E8", "F2F6FF", "GlacierDragon" },
		} },
	{ Id = "CrystalEgg", Name = "Crystal Egg", Zone = 6, Price = 230, Color = "B66BFF", Class = "Kicker",
		Pets = {
			{ "Shard Golem", "blob", "D8C2FF", "B66BFF", "Shardling" }, { "Gem Snail", "bug", "B66BFF", "FF8AD8", "GemCat" }, { "Prism Fairy", "bug", "9FF3FF", "B66BFF", "PrismMoth" },
			{ "Geode Basilisk", "dragon", "8C5CFF", "FFC21A", "GeodeFox" }, { "Crystal Hippogriff", "bird", "C9A6FF", "9FF3FF", "CrystalHawk" }, { "Amethyst Dragon", "dragon", "8C5CFF", "FF8AD8", "AmethystDragon" },
		} },
	{ Id = "CosmicEgg", Name = "Cosmic Egg", Zone = 8, Price = 600, Color = "FF8AD8", Class = "Mage",
		Pets = {
			{ "Star Sprite", "blob", "4A3A80", "FFE066", "Stardust" }, { "Comet Serpent", "dragon", "2E2A40", "FF8AD8", "CometCat" }, { "Moon Moth", "bug", "C9CED6", "8C5CFF", "MoonMite" },
			{ "Nebula Manta", "bug", "6B3FA0", "3FC8E8", "NebulaFox" }, { "Star Phoenix", "bird", "FF8AD8", "FFE066", "StarPhoenix" }, { "Void Leviathan", "dragon", "1E1430", "FF8AD8", "VoidDragon" },
		} },
}

Pets.Eggs = {} :: { EggDef }
Pets.EggById = {} :: { [string]: EggDef }
Pets.ById = {} :: { [string]: PetDef }

for tier, egg in EGGS do
	local def: EggDef = { Id = egg.Id, Name = egg.Name, Zone = egg.Zone, Price = egg.Price, Color = egg.Color, Pets = {} }
	for slot, info in egg.Pets do
		-- Explicit IDs preserve saved collections when display names or species change.
		local id = info[5] :: string
		local pet: PetDef = {
			Id = id, Name = info[1], Egg = egg.Id, Rarity = RARITIES[slot], Chance = CHANCES[slot],
			Buffs = buffsFor(slot, tier), Class = slot == 6 and egg.Class or nil,
			Shape = info[2], Color = info[3], Accent = info[4],
		}
		Pets.ById[id] = pet
		table.insert(def.Pets, id)
	end
	table.insert(Pets.Eggs, def)
	Pets.EggById[def.Id] = def
end

function Pets.Get(id: string): PetDef?
	return Pets.ById[id]
end

-- Egg tier (1-4) of a pet, for scaling its fighting damage.
function Pets.Tier(pet: PetDef): number
	for i, egg in Pets.Eggs do
		if egg.Id == pet.Egg then
			return i
		end
	end
	return 1
end

-- Roll a pet from an egg (weighted by Chance).
function Pets.Roll(eggId: string, rng: Random?): string?
	local egg = Pets.EggById[eggId]
	if not egg then
		return nil
	end
	local roll = (rng or Random.new()):NextNumber()
	local total = 0
	for _, id in egg.Pets do
		total += Pets.ById[id].Chance
		if roll <= total then
			return id
		end
	end
	return egg.Pets[1]
end

-- "+8% Damage, +8% Health" style text for a pet's buffs.
function Pets.BuffText(pet: PetDef): string
	local parts = {}
	for _, stat in { "Damage", "Health", "Luck", "Cash", "Heal" } do
		local v = pet.Buffs[stat]
		if v then
			if stat == "Heal" then
				table.insert(parts, `Heals {math.floor(v * 100 + 0.5)}% HP every {Pets.HealEvery}s`)
			else
				table.insert(parts, `+{math.floor(v * 100 + 0.5)}% {stat}`)
			end
		end
	end
	if pet.Class then
		table.insert(parts, `Fights with {pet.Class} fruits`)
	end
	return table.concat(parts, ", ")
end

return Pets
