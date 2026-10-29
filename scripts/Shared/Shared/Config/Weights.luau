--!strict
-- Fruit weight rolls. Every fruit that ripens on a tree rolls a weight (purely for show: it
-- changes the fruit's size and sell value, never combat stats). Odds must stay disclosed in the
-- shop/index (Roblox paid-random-items policy), so keep every number here.
--
-- weight = BaseKg[rarity] * multiplier, where the multiplier comes from the first tier that hits
-- (rolled rarest first), else a normal roll between NormalMin and NormalMax.

export type WeightTier = {
	Id: string,
	DisplayName: string,
	Chance: number, -- per ripened fruit (0-1)
	Min: number, -- multiplier range
	Max: number,
	Color: Color3,
	Announce: boolean, -- server-wide announcement when it rolls
}

local Weights = {}

Weights.BaseKg = {
	Common = 1,
	Uncommon = 1.5,
	Rare = 2.5,
	Epic = 4,
	Legendary = 6,
	Mythic = 10,
	Secret = 15,
}

Weights.NormalMin = 0.75
Weights.NormalMax = 1.3

-- Rarest first.
Weights.Tiers = {
	{ Id = "Huge", DisplayName = "HUGE", Chance = 0.008, Min = 3, Max = 5, Color = Color3.fromHex("FF6BD8"), Announce = true },
	{ Id = "Big", DisplayName = "Big", Chance = 0.06, Min = 1.6, Max = 2.2, Color = Color3.fromHex("FFB547"), Announce = false },
} :: { WeightTier }

-- How the multiplier shows on the model: size = multiplier ^ VisualPower, capped so a fruit
-- still hangs under its canopy.
Weights.VisualPower = 0.6
Weights.MaxVisualScale = 2.1

function Weights.Base(rarity: string): number
	return Weights.BaseKg[rarity] or 1
end

function Weights.TierFor(multiplier: number): WeightTier?
	for _, tier in Weights.Tiers do
		if multiplier >= tier.Min then
			return tier
		end
	end
	return nil
end

function Weights.VisualScale(multiplier: number): number
	return math.min(multiplier ^ Weights.VisualPower, Weights.MaxVisualScale)
end

return Weights
