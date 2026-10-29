--!strict
-- Gardening Packs: a crate you open from the backpack/hotbar with a rolling animation. Each pack
-- belongs to a zone (the furthest zone you could fight in when you earned it): it holds that zone's
-- boss seed at 2x the boss's own drop chance, plant boosters, or one of the zone's seeds.
-- Earned from the daily bonus and Elder Bloom's zone-boss quests (Robux packs later: then the odds
-- must stay shown and they'd be hidden from PolicyService-restricted players).
-- Boosters (also backpack items, "Use" them in your garden): they take time off every growing
-- plant and every regrowing fruit slot.

local Zones = require(script.Parent.Zones)

local Packs = {}

Packs.BossSeedBoost = 2 -- boss seed chance = 2x the boss's drop chance

export type Booster = { Id: string, Name: string, Icon: string, Color: string, Seconds: number, Text: string }
Packs.Boosters = {
	{ Id = "WateringCan", Name = "Watering Can", Icon = "\u{1F4A7}", Color = "3FC8E8", Seconds = 120, Text = "Every plant grows 2 minutes faster." },
	{ Id = "Fertilizer", Name = "Fertilizer", Icon = "\u{1F33F}", Color = "8C5E3C", Seconds = 600, Text = "Every plant grows 10 minutes faster." },
} :: { Booster }
Packs.BoosterById = {} :: { [string]: Booster }
for _, b in Packs.Boosters do
	Packs.BoosterById[b.Id] = b
end

-- What a zone's pack can give: { Kind = "Seed" | "Booster", Id, Chance } (chances add up to 1).
export type Entry = { Kind: string, Id: string, Chance: number }
function Packs.Table(zoneId: number): { Entry }
	local zone = Zones.Get(zoneId) or Zones.Get(1)
	local list: { Entry } = {}
	local boss = zone and zone.BossFruit
	local bossChance = boss and boss.Chance * Packs.BossSeedBoost or 0
	if boss then
		table.insert(list, { Kind = "Seed", Id = boss.Fruit, Chance = bossChance })
	end
	table.insert(list, { Kind = "Booster", Id = "Fertilizer", Chance = 0.08 })
	table.insert(list, { Kind = "Booster", Id = "WateringCan", Chance = 0.22 })
	-- the rest: the zone's own seeds, split evenly
	local pool = zone and zone.SeedDrop.Pool or {}
	local rest = 1 - bossChance - 0.3
	for _, fruitId in pool do
		table.insert(list, { Kind = "Seed", Id = fruitId, Chance = rest / #pool })
	end
	return list
end

function Packs.Roll(zoneId: number, rng: Random?): Entry
	local list = Packs.Table(zoneId)
	local roll = (rng or Random.new()):NextNumber()
	local total = 0
	for _, entry in list do
		total += entry.Chance
		if roll <= total then
			return entry
		end
	end
	return list[#list]
end

return Packs
