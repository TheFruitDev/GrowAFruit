--!strict
-- Random rolls + the odds tables the UI displays. The UI must show RNG.MutationOdds(),
-- which is computed from the same config the server rolls with, so shown odds are real.

local Mutations = require(script.Parent.Config.Mutations)
local Weights = require(script.Parent.Config.Weights)

local RNG = {}

export type Odds = { { Id: string, Chance: number } }

-- Odds for every mutation outcome (including "" = no mutation), summing to exactly 1.
-- chanceMultiplier comes from luck upgrades/boosts and is capped by Mutations.MaxChanceMultiplier.
function RNG.MutationOdds(chanceMultiplier: number?): Odds
	local multiplier = math.clamp(chanceMultiplier or 1, 0, Mutations.MaxChanceMultiplier)
	local odds: Odds = {}
	local total = 0
	for _, def in Mutations.List do
		local chance = def.Chance * multiplier
		total += chance
		table.insert(odds, { Id = def.Id, Chance = chance })
	end
	table.insert(odds, 1, { Id = "", Chance = math.max(0, 1 - total) })
	return odds
end

function RNG.RollMutation(chanceMultiplier: number?, rng: Random?): string
	local roll = (rng or Random.new()):NextNumber()
	local odds = RNG.MutationOdds(chanceMultiplier)
	-- check rarest first so float rounding can never steal from the rare outcomes
	for i = #odds, 2, -1 do
		if roll < odds[i].Chance then
			return odds[i].Id
		end
		roll -= odds[i].Chance
	end
	return ""
end

-- Weight multiplier for a ripening fruit (see Config.Weights). Tiers are checked rarest first.
function RNG.RollWeightMultiplier(rng: Random?): number
	local r = rng or Random.new()
	local roll = r:NextNumber()
	for _, tier in Weights.Tiers do
		if roll < tier.Chance then
			return r:NextNumber(tier.Min, tier.Max)
		end
		roll -= tier.Chance
	end
	return r:NextNumber(Weights.NormalMin, Weights.NormalMax)
end

-- "1 in 1,250" style label for a probability.
function RNG.OneIn(chance: number): string
	if chance <= 0 then
		return "never"
	end
	local n = math.floor(1 / chance + 0.5)
	return `1 in {n}`
end

return RNG
