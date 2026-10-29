--!strict
-- Mutations are rolled once, when a plant finishes growing. Independent of which fruit it is.
-- Chance values are per grown plant (0-1). Initial test values (DEVELOPMENT_PLAN.md §4.2).

export type MutationDef = {
	Id: string,
	DisplayName: string,
	Chance: number,
	CashMultiplier: number,
	DamageBonus: number, -- additive, 0.05 = +5% damage while this fruit is eaten
	Color: Color3,
}

local Mutations = {}

Mutations.List = {
	{ Id = "Giant", DisplayName = "Giant", Chance = 0.04, CashMultiplier = 1.5, DamageBonus = 0.03, Color = Color3.fromHex("8BD17C") },
	{ Id = "Glowing", DisplayName = "Glowing", Chance = 0.02, CashMultiplier = 2, DamageBonus = 0.03, Color = Color3.fromHex("FFF59E") },
	{ Id = "Golden", DisplayName = "Golden", Chance = 0.015, CashMultiplier = 3, DamageBonus = 0.05, Color = Color3.fromHex("FFC21A") },
	{ Id = "Crystal", DisplayName = "Crystal", Chance = 0.0075, CashMultiplier = 4, DamageBonus = 0.06, Color = Color3.fromHex("9FF3FF") },
	{ Id = "Corrupted", DisplayName = "Corrupted", Chance = 0.004, CashMultiplier = 5, DamageBonus = 0.08, Color = Color3.fromHex("7A2BB8") },
	{ Id = "Celestial", DisplayName = "Celestial", Chance = 0.0008, CashMultiplier = 10, DamageBonus = 0.1, Color = Color3.fromHex("C9D7FF") },
} :: { MutationDef }

Mutations.ById = {} :: { [string]: MutationDef }
for _, def in Mutations.List do
	Mutations.ById[def.Id] = def
end

-- Upper bound for the Luck / mutation upgrades: chances can at most be multiplied by this.
Mutations.MaxChanceMultiplier = 4 -- Luck upgrade (up to x2) x 2x Luck pass

function Mutations.Get(id: string): MutationDef?
	return Mutations.ById[id]
end

return Mutations
