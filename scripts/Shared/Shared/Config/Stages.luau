--!strict
-- Linear stage list. Stages are numbered globally (zone 1 = stages 1-5, zone 2 = 6-10, ...).
-- data.Stages.Highest = highest stage cleared; you can play any stage <= Highest + 1.
--
-- Objective:
--   Defeat   kill every enemy in every wave
--   Survive  waves come on a timer; stay alive until the last wave is cleared
--   Boss     defeat the boss (minions may appear)
-- Waves: list of { [enemyId] = count }. The next wave spawns when the current one is cleared
-- (or after WaveInterval seconds for Survive).
-- Reward: minimum cash; actual = max(Reward, total cash/sec x RewardSeconds). First clear x3.

export type StageDef = {
	Number: number,
	Zone: number,
	Name: string,
	Objective: "Defeat" | "Survive" | "Boss",
	Waves: { { [string]: number } },
	WaveInterval: number?,
	Reward: number,
	FirstClearSeeds: { [string]: number }?,
}

local Stages = {}

Stages.RewardSeconds = 90 -- reward scales with your income so stages stay worth playing
Stages.FirstClearMultiplier = 3
Stages.Zones = {
	{ Number = 1, Name = "Verdant Meadows", Color = Color3.fromHex("74DB3F") },
}

Stages.List = {
	{ Number = 1, Zone = 1, Name = "Meadow Path", Objective = "Defeat", Reward = 60,
		Waves = { { Sproutling = 3 }, { Sproutling = 4 } } },
	{ Number = 2, Zone = 1, Name = "Seed Patch", Objective = "Defeat", Reward = 100,
		Waves = { { Sproutling = 4 }, { Sproutling = 3, SeedSpitter = 2 } } },
	{ Number = 3, Zone = 1, Name = "Overgrown Field", Objective = "Survive", WaveInterval = 25, Reward = 160,
		Waves = { { Sproutling = 4, SeedSpitter = 1 }, { Sproutling = 4, SeedSpitter = 2 }, { Sproutling = 5, SeedSpitter = 3 } } },
	{ Number = 4, Zone = 1, Name = "Thornback Den", Objective = "Defeat", Reward = 260,
		Waves = { { Sproutling = 4, SeedSpitter = 2 }, { Thornback = 1, Sproutling = 3 } } },
	{ Number = 5, Zone = 1, Name = "Throne of Brambles", Objective = "Boss", Reward = 900,
		Waves = { { BrambleKing = 1 } }, FirstClearSeeds = { Frost = 1, Ember = 2 } },
} :: { StageDef }

function Stages.Get(number: number): StageDef?
	return Stages.List[number]
end

-- Health/damage multiplier for a stage: x3 per zone, x1.2 per stage inside a zone.
function Stages.Scale(number: number): number
	local def = Stages.List[number]
	if not def then
		return 1
	end
	local indexInZone = (number - 1) % 5
	return 3 ^ (def.Zone - 1) * 1.2 ^ indexInZone
end

function Stages.TotalEnemies(def: StageDef): number
	local total = 0
	for _, wave in def.Waves do
		for _, count in wave do
			total += count
		end
	end
	return total
end

return Stages
