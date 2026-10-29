--!strict
-- Rarity tiers, in ascending order. Colors are used everywhere (UI borders, pot rings,
-- announcements, harvest effects), so change them here and nowhere else.

export type RarityInfo = {
	Rank: number,
	Color: Color3,
	DamageTier: number, -- multiplier in the combat damage formula
	LuckK: number, -- how strongly Luck boosts this tier's odds
}

local Rarities = {}

Rarities.Order = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" }

Rarities.Info = {
	Common = { Rank = 1, Color = Color3.fromHex("A0A7B0"), DamageTier = 1.0, LuckK = 0 },
	Uncommon = { Rank = 2, Color = Color3.fromHex("4CC95E"), DamageTier = 1.25, LuckK = 0.5 },
	Rare = { Rank = 3, Color = Color3.fromHex("3D8BFF"), DamageTier = 1.55, LuckK = 1 },
	Epic = { Rank = 4, Color = Color3.fromHex("A259FF"), DamageTier = 1.9, LuckK = 1.5 },
	Legendary = { Rank = 5, Color = Color3.fromHex("FFC21A"), DamageTier = 2.3, LuckK = 2 },
	Mythic = { Rank = 6, Color = Color3.fromHex("FF3D7F"), DamageTier = 2.7, LuckK = 2.5 },
	Secret = { Rank = 7, Color = Color3.fromHex("FFFFFF"), DamageTier = 3.2, LuckK = 3 },
} :: { [string]: RarityInfo }

function Rarities.Get(name: string): RarityInfo
	local info = Rarities.Info[name]
	assert(info, `Unknown rarity {name}`)
	return info
end

return Rarities
