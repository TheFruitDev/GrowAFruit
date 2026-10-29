--!strict
-- Player upgrades (Upgrades window), bought with Cash. Built to scale with new zones:
--
--   * Every zone multiplies enemy Health/Damage by ZoneRatio (3x, see Zones.luau Scale), and
--     each zone pays about CashRatio (~3.6x) more per kill.
--   * Strength and Health give exactly ZoneRatio per LevelsPerZone levels, so zone z at level
--     10 x (z - 1) plays like zone 1 at level 0 (measured with a bot, 2026-10-21). Beating a
--     zone's boss takes most of that zone's 10 levels (zone 1 boss: level 0-5 loses a
--     face-tank fight, level 10 wins in 20 s). Better fruits/mutations put you ahead of the
--     curve (Secret fruit ~ one zone ahead); they never replace upgrades.
--   * Zone-capped upgrades: the max level grows with every zone boss you've beaten
--     (Cap.Base + Cap.PerBoss x bosses), so adding zone 9, 10, ... automatically extends them.
--   * Costs are Base x Growth^level, so 10 levels cost Growth^10 (~4.8x) more each zone.
--
-- Pacing (bot-measured kill rates x 0.6 for real players, 40% of income on Strength/Health):
-- Zones 1-5 ~40-60 min each, Zones 6-7 ~1.5-2 h: ~8 h active play to REACH Zone 8, ~10.5 h to beat it
-- (user target 2026-10-21: short attention spans, no side content yet, so no long grinds).
-- Future zones: give them a cash ratio of ~4.5x per zone (kills, bosses, new fruits) so each
-- new zone takes about as long as the last one.
-- Capsules and offline income keep casual players moving between sessions.
-- All numbers are tuning values; change them here only.

export type UpgradeDef = {
	Id: string,
	Name: string,
	Icon: string,
	Color: string,
	Description: string,
	Base: number, -- cost of level 0 -> 1
	Growth: number, -- cost multiplier per level
	Cap: { Base: number, PerBoss: number, Max: number? }, -- max level = min(Max, Base + PerBoss x bosses beaten)
}

local Upgrades = {}

Upgrades.ZoneRatio = 3 -- must match the zone Scale ratio in Zones.luau
Upgrades.LevelsPerZone = 10
Upgrades.HealthBase = 100 -- player max HP at Health level 0
Upgrades.LuckPerLevel = 0.05 -- +5% mutation chance per level (multiplies the base odds)
Upgrades.CashPerLevel = 0.05 -- +5% capsule, kill, boss, chest and fruit-sale cash per level (additive)
-- Speed per level = GameSettings.SpeedPerUpgrade, plants per level = GameSettings.PlantCapPerExpansion
Upgrades.MaxBuy = 100 -- most levels one "Max" press can buy

Upgrades.List = {
	{
		Id = "Strength", Name = "Strength", Icon = "\u{1F4AA}", Color = "FF5A4D",
		Description = "Damage of every move",
		Base = 65, Growth = 1.17, Cap = { Base = 10, PerBoss = 10 },
	},
	{
		Id = "Health", Name = "Health", Icon = "\u{2764}\u{FE0F}", Color = "FF4F8B",
		Description = "Max HP (enemies hit 3x harder each zone)",
		Base = 52, Growth = 1.17, Cap = { Base = 10, PerBoss = 10 },
	},
	{
		Id = "Cash", Name = "Cash Boost", Icon = "\u{1F4B0}", Color = "FFC21A",
		Description = "Capsule, kill, boss, chest and fruit-sale cash",
		Base = 300, Growth = 1.35, Cap = { Base = 5, PerBoss = 5 },
	},
	{
		Id = "Luck", Name = "Luck", Icon = "\u{1F340}", Color = "5BE36B",
		Description = "Mutation chance when fruit ripens",
		Base = 1000, Growth = 1.55, Cap = { Base = 20, PerBoss = 0, Max = 20 },
	},
	{
		Id = "PlantCap", Name = "Garden Size", Icon = "\u{1F331}", Color = "3FC8FF",
		Description = "More plants in your garden",
		Base = 2000, Growth = 1.6, Cap = { Base = 2, PerBoss = 2, Max = 16 },
	},
	{
		Id = "Speed", Name = "Speed", Icon = "\u{1F45F}", Color = "8C5CFF",
		Description = "Walk and sprint speed",
		Base = 150, Growth = 1.3, Cap = { Base = 20, PerBoss = 0, Max = 20 },
	},
	{
		Id = "HoverSpeed", Name = "Hover Speed", Icon = "\u{1F6F8}", Color = "3FC8E8",
		Description = "Hover faster. Drag the bar to hover at any level you own",
		Base = 400, Growth = 1.2, Cap = { Base = 40, PerBoss = 0, Max = 40 },
	},
} :: { UpgradeDef }

local byId: { [string]: UpgradeDef } = {}
for _, def in Upgrades.List do
	byId[def.Id] = def
end

function Upgrades.Get(id: string): UpgradeDef?
	return byId[id]
end

return Upgrades
