--!strict
-- Witch Hazel (the Zone 3 swamp hut). Her quest W1 (Config/Quests) asks for a Venom Seed from the
-- Zone 3 boss; while it's active the boss drops Venom at VenomChance. Handing it in gives one
-- permanent perk of your choice. After that she has daily brews (chores) that each pay a random
-- potion, kept in the backpack and drunk from the hotbar. Potion time only ticks while you play.

local Witch = {}

Witch.VenomChance = 0.3 -- Zone 3 boss Venom Seed chance while W1 is active (normally 3%)
Witch.PerkBonus = 0.1 -- the permanent perk: +10%
Witch.DailyCount = 2 -- brews per day (same 12am EST reset as the Quest Board)

export type Perk = { Id: string, Name: string, Icon: string, Color: string }
-- Perk ids are the stat they boost (Economy.WitchBonus).
Witch.Perks = {
	{ Id = "Luck", Name = "Luck", Icon = "\u{1F340}", Color = "5CE65C" },
	{ Id = "Damage", Name = "Damage", Icon = "\u{2694}\u{FE0F}", Color = "FF7A4D" },
	{ Id = "Health", Name = "Health", Icon = "\u{2764}\u{FE0F}", Color = "FF4D6D" },
} :: { Perk }

export type Potion = { Id: string, Name: string, Stat: string, Boost: number, Minutes: number, Color: string, Icon: string }
Witch.Potions = {
	{ Id = "Health", Name = "Health Potion", Stat = "Health", Boost = 0.5, Minutes = 30, Color = "FF4D6D", Icon = "\u{2764}\u{FE0F}" },
	{ Id = "Luck", Name = "Luck Potion", Stat = "Luck", Boost = 0.2, Minutes = 30, Color = "5CE65C", Icon = "\u{1F340}" },
	{ Id = "Strength", Name = "Strength Potion", Stat = "Damage", Boost = 0.45, Minutes = 30, Color = "FF9A3D", Icon = "\u{1F4AA}" },
} :: { Potion }

Witch.PerkById = {} :: { [string]: Perk }
for _, perk in Witch.Perks do
	Witch.PerkById[perk.Id] = perk
end
Witch.PotionById = {} :: { [string]: Potion }
for _, potion in Witch.Potions do
	Witch.PotionById[potion.Id] = potion
end

-- Daily brews: Goal works like any quest goal (Config/Quests). Reward = one random potion.
export type Brew = { Id: string, Title: string, Text: string, Goal: any }
Witch.Daily = {
	{ Id = "WBog", Title = "Bog Hunt", Text = "Defeat 25 monsters in the swamp.", Goal = { Kind = "Kill", Count = 25, Zone = 3 } },
	{ Id = "WToad", Title = "Toad Trouble", Text = "Defeat 8 Toad Spitters.", Goal = { Kind = "Kill", Count = 8, Enemy = "ToadSpitter" } },
	{ Id = "WHydra", Title = "Hydra Scales", Text = "Beat the swamp boss.", Goal = { Kind = "Kill", Count = 1, Zone = 3, Boss = true } },
	{ Id = "WHerbs", Title = "Herb Garden", Text = "Grow 6 fruits.", Goal = { Kind = "Grow", Count = 6 } },
	{ Id = "WMash", Title = "Monster Mash", Text = "Defeat 40 monsters.", Goal = { Kind = "Kill", Count = 40 } },
	{ Id = "WShiny", Title = "Shiny Things", Text = "Open 2 treasure chests.", Goal = { Kind = "Chest", Count = 2 } },
} :: { Brew }
Witch.DailyById = {} :: { [string]: Brew }
for _, def in Witch.Daily do
	Witch.DailyById[def.Id] = def
end

-- Today's brews for a player (same all day; different per player and day).
function Witch.DailyFor(userId: number, day: number): { string }
	local rng = Random.new(day * 4111 + userId % 100000 + 17)
	local pool = {}
	for _, def in Witch.Daily do
		table.insert(pool, def.Id)
	end
	local picked = {}
	for _ = 1, math.min(Witch.DailyCount, #pool) do
		table.insert(picked, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	return picked
end

return Witch
