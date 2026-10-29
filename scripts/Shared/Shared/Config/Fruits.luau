--!strict
-- The fruit roster. Every system (shop, pots, index, combat) reads fruit data from here.
-- All numbers are initial test values (see DEVELOPMENT_PLAN.md §4.1).
--
-- CashPerSecond  income of a grown plant, before mutation/upgrade multipliers
-- SeedPrice      shop price in Cash
-- GrowTime       seconds from planting to a grown plant
-- StockChance    chance (0-1) the seed is in stock on a given 5-minute restock
-- StockMin/Max   quantity per player when in stock
-- Colors         placeholder model colors until the real meshes arrive
-- Model          name of the model under ServerStorage.Assets.FruitModels (nil = placeholder)

export type FruitDef = {
	Id: string,
	DisplayName: string,
	Rarity: string,
	Theme: string,
	Role: string,
	CashPerSecond: number,
	SeedPrice: number,
	GrowTime: number,
	StockChance: number,
	StockMin: number,
	StockMax: number,
	Colors: { Color3 },
	Model: string?,
}

local Fruits = {}

local list: { FruitDef } = {
	-- Common
	{ Id = "Sprout", DisplayName = "Sprout Fruit", Rarity = "Common", Theme = "Nature", Role = "Crowd control",
		CashPerSecond = 1, SeedPrice = 25, GrowTime = 20, StockChance = 1, StockMin = 3, StockMax = 6,
		Colors = { Color3.fromHex("F2E6C9"), Color3.fromHex("5DBB4A") } },
	{ Id = "Stone", DisplayName = "Stone Fruit", Rarity = "Common", Theme = "Earth", Role = "Defense & heavy melee",
		CashPerSecond = 2, SeedPrice = 70, GrowTime = 30, StockChance = 0.85, StockMin = 2, StockMax = 5,
		Colors = { Color3.fromHex("8D8A85"), Color3.fromHex("6E9E4F") } },
	{ Id = "Breeze", DisplayName = "Breeze Fruit", Rarity = "Common", Theme = "Wind", Role = "Mobility & range",
		CashPerSecond = 2, SeedPrice = 70, GrowTime = 30, StockChance = 0.85, StockMin = 2, StockMax = 5,
		Colors = { Color3.fromHex("DDF3F7"), Color3.fromHex("8FD3E0") } },
	-- Uncommon
	{ Id = "Ember", DisplayName = "Ember Fruit", Rarity = "Uncommon", Theme = "Fire", Role = "Damage over time",
		CashPerSecond = 6, SeedPrice = 600, GrowTime = 90, StockChance = 0.55, StockMin = 1, StockMax = 3,
		Colors = { Color3.fromHex("FF7A1A"), Color3.fromHex("E8352B") } },
	{ Id = "Bubble", DisplayName = "Bubble Fruit", Rarity = "Uncommon", Theme = "Bubbles", Role = "Defensive utility",
		CashPerSecond = 7, SeedPrice = 750, GrowTime = 90, StockChance = 0.5, StockMin = 1, StockMax = 3,
		Colors = { Color3.fromHex("7FD6FF"), Color3.fromHex("FF8AD8") } },
	{ Id = "Syrup", DisplayName = "Syrup Fruit", Rarity = "Uncommon", Theme = "Honey", Role = "Trapping & slows",
		CashPerSecond = 8, SeedPrice = 900, GrowTime = 90, StockChance = 0.45, StockMin = 1, StockMax = 3,
		Colors = { Color3.fromHex("F2A922"), Color3.fromHex("B8640F") } },
	-- Rare
	{ Id = "Frost", DisplayName = "Frost Fruit", Rarity = "Rare", Theme = "Ice", Role = "Crowd control & movement",
		CashPerSecond = 30, SeedPrice = 7500, GrowTime = 240, StockChance = 0.25, StockMin = 1, StockMax = 2,
		Colors = { Color3.fromHex("BFEFFF"), Color3.fromHex("4FA8E0") } },
	{ Id = "Volt", DisplayName = "Volt Fruit", Rarity = "Rare", Theme = "Electricity", Role = "Fast damage & mobility",
		CashPerSecond = 35, SeedPrice = 9500, GrowTime = 240, StockChance = 0.2, StockMin = 1, StockMax = 2,
		Colors = { Color3.fromHex("FFE53B"), Color3.fromHex("2F7DFF") } },
	{ Id = "Magnet", DisplayName = "Magnet Fruit", Rarity = "Rare", Theme = "Magnetism", Role = "Utility & pulls",
		CashPerSecond = 40, SeedPrice = 11500, GrowTime = 240, StockChance = 0.16, StockMin = 1, StockMax = 2,
		Colors = { Color3.fromHex("E8352B"), Color3.fromHex("2F6BFF") } },
	-- Epic
	{ Id = "Prism", DisplayName = "Prism Fruit", Rarity = "Epic", Theme = "Light & crystal", Role = "Ranged tactics",
		CashPerSecond = 150, SeedPrice = 90000, GrowTime = 480, StockChance = 0.09, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("E6F7FF"), Color3.fromHex("C77DFF") } },
	{ Id = "Echo", DisplayName = "Echo Fruit", Rarity = "Epic", Theme = "Sound", Role = "Burst & crowd control",
		CashPerSecond = 180, SeedPrice = 115000, GrowTime = 480, StockChance = 0.065, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("4A5BD9"), Color3.fromHex("5FD0F5") } },
	{ Id = "Rift", DisplayName = "Rift Fruit", Rarity = "Epic", Theme = "Portals", Role = "Advanced mobility",
		CashPerSecond = 220, SeedPrice = 150000, GrowTime = 480, StockChance = 0.045, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("3A1A66"), Color3.fromHex("C35BFF") } },
	-- Legendary
	{ Id = "Gravity", DisplayName = "Gravity Fruit", Rarity = "Legendary", Theme = "Gravity", Role = "Area control",
		CashPerSecond = 1000, SeedPrice = 1500000, GrowTime = 900, StockChance = 0.02, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("2A1145"), Color3.fromHex("9B6BFF") } },
	{ Id = "Tempest", DisplayName = "Tempest Fruit", Rarity = "Legendary", Theme = "Storms", Role = "Large-scale AoE",
		CashPerSecond = 1400, SeedPrice = 2300000, GrowTime = 900, StockChance = 0.012, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("D7DEE8"), Color3.fromHex("2BB3B1") } },
	-- Mythic
	{ Id = "Eclipse", DisplayName = "Eclipse Fruit", Rarity = "Mythic", Theme = "Sun & moon", Role = "Flexible solar/lunar",
		CashPerSecond = 6000, SeedPrice = 18000000, GrowTime = 1800, StockChance = 0.004, StockMin = 1, StockMax = 1,
		Colors = { Color3.fromHex("FFC93C"), Color3.fromHex("1B2A6B") } },
}

-- Boss fruits: never sold in the shop. Each zone's boss has a small chance to drop its SEED
-- (Config.Zones BossFruit); it's planted and grown like any other seed (GrowTime set below by
-- rarity: rarer = longer). Placeholder look = Colors until the real model is in
-- ReplicatedStorage.Assets.FruitModels.<Id>.
local boss: { FruitDef } = {
	{ Id = "Bramble", DisplayName = "Bramble Fruit", Rarity = "Epic", Theme = "Thorns", Role = "Root & pierce (Zone 1 boss)",
		CashPerSecond = 300, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("2E6B2A"), Color3.fromHex("8C3FA6") } },
	{ Id = "Dune", DisplayName = "Dune Fruit", Rarity = "Epic", Theme = "Sand", Role = "Slow & control (Zone 2 boss)",
		CashPerSecond = 360, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("E8C47A"), Color3.fromHex("B5833A") } },
	{ Id = "Venom", DisplayName = "Venom Fruit", Rarity = "Epic", Theme = "Poison", Role = "Poison damage over time (Zone 3 boss)",
		CashPerSecond = 420, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("6BD13A"), Color3.fromHex("3A1F4F") } },
	{ Id = "Aurora", DisplayName = "Aurora Fruit", Rarity = "Legendary", Theme = "Northern lights", Role = "Slows & beams (Zone 4 boss)",
		CashPerSecond = 1500, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("7FFFD4"), Color3.fromHex("B98CFF") } },
	{ Id = "Magma", DisplayName = "Magma Fruit", Rarity = "Legendary", Theme = "Lava", Role = "Burning area damage (Zone 5 boss)",
		CashPerSecond = 1800, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("FF4A1A"), Color3.fromHex("2A1A1A") } },
	{ Id = "Gem", DisplayName = "Royal Gem Fruit", Rarity = "Mythic", Theme = "Jewels", Role = "Crystal barrages + Radiance buff (Zone 6 boss)",
		CashPerSecond = 8000, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("FF4FD8"), Color3.fromHex("5BE3FF") } },
	{ Id = "Thunderbird", DisplayName = "Thunderbird Fruit", Rarity = "Mythic", Theme = "Storm bird", Role = "Lightning & dives + Rolling Thunder buff (Zone 7 boss)",
		CashPerSecond = 9500, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("3FC8FF"), Color3.fromHex("FFD34D") } },
	{ Id = "Cosmic", DisplayName = "Cosmic Fruit", Rarity = "Secret", Theme = "Galaxy", Role = "Everything + Cosmic Awakening (Zone 8 boss)",
		CashPerSecond = 40000, SeedPrice = 0, GrowTime = 0, StockChance = 0, StockMin = 0, StockMax = 0,
		Colors = { Color3.fromHex("1A0B3D"), Color3.fromHex("8C5CFF") } },
}

Fruits.List = list -- shop / garden fruits, ordered by rarity, then roster order
Fruits.BossList = boss -- boss seed drops (not in the shop, plantable)
local isBoss: { [string]: boolean } = {}
for _, def in boss do
	isBoss[def.Id] = true
end
-- Boss seeds grow slower than shop seeds of the same rarity.
local BOSS_GROW_TIME = { Epic = 600, Legendary = 1200, Mythic = 2400, Secret = 3600 }
for _, def in boss do
	def.GrowTime = BOSS_GROW_TIME[def.Rarity] or 600
end

Fruits.ById = {} :: { [string]: FruitDef }
for _, group in { list, boss } do
	for _, def in group do
		assert(not Fruits.ById[def.Id], `Duplicate fruit id {def.Id}`)
		Fruits.ById[def.Id] = def
	end
end

-- Boss fruits grow 3 fruits once and don't regrow: the plant is gone when all 3 are picked.
function Fruits.IsBoss(id: string): boolean
	return isBoss[id] == true
end

function Fruits.Get(id: string): FruitDef?
	return Fruits.ById[id]
end

return Fruits
