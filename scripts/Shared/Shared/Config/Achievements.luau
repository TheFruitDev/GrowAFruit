--!strict
-- Achievements (Hall of Fame board) and the Medal Shop (Curator Goldie).
--
-- Each achievement has tiers (Bronze, Silver, Gold, Diamond, Rainbow...). When your stat reaches
-- a tier's goal you claim it at the board for Medals. Medals are ONLY earned here (never sold for
-- Robux), and buy permanent perks + titles in the Medal Shop.
--
-- Built to scale: "Explorer" gets one entry per zone and "Collector"/"Hoarder" top out at the
-- number of fruits, so new zones and fruits extend them automatically. Tycoon goals are geometric.
-- Pacing target: ~60-100 Medals in the first session, ~40-60 a week after; ~1,600 total today.

local Zones = require(script.Parent.Zones)
local Fruits = require(script.Parent.Fruits)
local World = require(script.Parent.World)
local Trials = require(script.Parent.Trials)
local Mutations = require(script.Parent.Mutations)

export type AchievementDef = {
	Id: string,
	Name: string,
	Icon: string,
	Text: string, -- "%s" becomes the tier's goal
	TextOne: string?, -- wording when the goal is exactly 1 ("Defeat your first boss")
	Stat: string, -- see Achievements.Value
	Goals: { number },
	Medals: { number },
	Secret: boolean?, -- hidden ("???") until the first tier is reached
	Announce: number?, -- tiers at or above this are announced to the server
}

export type ShopItem = {
	Id: string,
	Name: string,
	Icon: string,
	Text: string,
	Price: number,
	Max: number?, -- how many times it can be bought (nil = unlimited)
	Kind: string, -- "Potion" | "Storage" | "Offline" | "Plants" | "BattleSlot" | "Title"
	Requires: { Id: string, Tier: number }?, -- titles: an achievement tier you must have claimed
	Title: string?,
}

local Achievements = {}

Achievements.TierNames = { "I", "II", "III", "IV", "V", "VI", "VII" }
Achievements.TierColors = { "CD7F32", "C0C7D0", "FFC21A", "7FE8FF", "FF6FD8", "FF6FD8", "FF6FD8" }
Achievements.PotionMinutes = 30 -- 2x Cash potion
Achievements.StorageStep = 5 -- backpack slots per purchase
Achievements.OfflineHours = 6
Achievements.ExtraPlants = 2

local list: { AchievementDef } = {
	{ Id = "Fighter", Name = "Fighter", Icon = "\u{2694}\u{FE0F}", Text = "Defeat %s enemies", Stat = "Kills", Goals = { 50, 250, 1000, 5000, 25000 }, Medals = { 5, 10, 20, 35, 60 }, Announce = 5 },
	{ Id = "BossSlayer", Name = "Boss Slayer", Icon = "\u{1F451}", Text = "Defeat %s bosses", TextOne = "Defeat your first boss", Stat = "BossKills", Goals = { 1, 10, 50, 200, 1000 }, Medals = { 5, 10, 20, 35, 60 }, Announce = 5 },
	{ Id = "Gardener", Name = "Gardener", Icon = "\u{1F331}", Text = "Grow %s fruits", Stat = "Grown", Goals = { 25, 100, 500, 2500, 10000 }, Medals = { 5, 10, 20, 35, 60 }, Announce = 5 },
	{ Id = "Mutant", Name = "Mutation Hunter", Icon = "\u{2728}", Text = "Grow %s mutated fruits", TextOne = "Grow your first mutated fruit", Stat = "Mutated", Goals = { 1, 10, 50, 250 }, Medals = { 5, 10, 20, 40 } },
	{ Id = "MutTypes", Name = "Rare Finds", Icon = "\u{1F48E}", Text = "Find %s different mutations", TextOne = "Find your first mutation", Stat = "MutTypes", Goals = { 1, 2, 3, 4, 5, #Mutations.List }, Medals = { 5, 5, 10, 15, 20, 30 }, Announce = 6 },
	{ Id = "Collector", Name = "Collector", Icon = "\u{1F4D6}", Text = "Discover %s fruits in your Index", Stat = "Discovered", Goals = { 3, 6, 10, 13, #Fruits.List }, Medals = { 5, 10, 20, 35, 60 }, Announce = 5 },
	{ Id = "Treasure", Name = "Treasure Hunter", Icon = "\u{1F4B0}", Text = "Open %s treasure chests", Stat = "Chests", Goals = { 10, 50, 200, 1000, 5000 }, Medals = { 5, 10, 20, 35, 60 } },
	{ Id = "Questing", Name = "Adventurer", Icon = "\u{1F4DC}", Text = "Complete %s quests", Stat = "Quests", Goals = { 5, 25, 100 }, Medals = { 5, 15, 30 } },
	{ Id = "Dedicated", Name = "Dedicated", Icon = "\u{1F4C5}", Text = "Claim the daily bonus %s times", Stat = "DailyBonus", Goals = { 3, 7, 30, 100 }, Medals = { 5, 15, 30, 60 }, Announce = 4 },
	{ Id = "Tycoon", Name = "Tycoon", Icon = "\u{1F3E6}", Text = "Earn $%s in total", Stat = "CashEarned", Goals = { 1e4, 1e6, 1e8, 1e10, 1e12 }, Medals = { 5, 10, 20, 35, 60 }, Announce = 5 },
	{ Id = "Training", Name = "Training Arc", Icon = "\u{2B06}\u{FE0F}", Text = "Buy %s upgrade levels", Stat = "UpgradeLevels", Goals = { 10, 50, 100, 250 }, Medals = { 5, 10, 20, 40 } },
	{ Id = "Hoarder", Name = "Fruit Master", Icon = "\u{1F34E}", Text = "Absorb %s different fruits", Stat = "Absorbed", Goals = { 5, 15, #Fruits.List + #Fruits.BossList }, Medals = { 10, 20, 40 }, Announce = 3 },
	-- secrets
	{ Id = "Clumsy", Name = "Never Give Up", Icon = "\u{1F4AB}", Text = "Get knocked out %s times", Stat = "Deaths", Goals = { 10 }, Medals = { 25 }, Secret = true },
	{ Id = "Underdog", Name = "Underdog", Icon = "\u{1F94A}", Text = "Beat a boss with a Common fruit", Stat = "CommonBoss", Goals = { 1 }, Medals = { 25 }, Secret = true },
	{ Id = "AllChests", Name = "Map Master", Icon = "\u{1F5FA}\u{FE0F}", Text = "Open every chest in the world (%s)", Stat = "UniqueChests", Goals = { #World.Zones * 3 }, Medals = { 25 }, Secret = true, Announce = 1 },
	{ Id = "Celestial", Name = "Written in the Stars", Icon = "\u{1F30C}", Text = "Grow a Celestial fruit", Stat = "Celestial", Goals = { 1 }, Medals = { 25 }, Secret = true, Announce = 1 },
}
-- Explorer: one per zone (new zones add themselves)
for _, zone in Zones.List do
	local name = World.Zones[zone.Id] and World.Zones[zone.Id].Name or `Zone {zone.Id}`
	table.insert(list, { Id = `Zone{zone.Id}`, Name = `Conqueror: {name}`, Icon = "\u{1F5FA}\u{FE0F}", Text = `Defeat the boss of {name}`, Stat = `Zone:{zone.Id}`, Goals = { 1 }, Medals = { 10 + zone.Id * 5 }, Announce = zone.Id >= 4 and 1 or nil })
end
-- One per awakening trial (Config/Trials)
for _, trial in Trials.List do
	table.insert(list, { Id = `Trial{trial.Id}`, Name = trial.Name, Icon = trial.Icon, Text = `Complete the {trial.Name}`, Stat = `Trial:{trial.Id}`, Goals = { 1 }, Medals = { 30 }, Announce = 1 })
end
Achievements.List = list

local byId: { [string]: AchievementDef } = {}
for _, def in list do
	byId[def.Id] = def
end
function Achievements.Get(id: string): AchievementDef?
	return byId[id]
end

-- Medal Shop ---------------------------------------------------------------------------------
Achievements.Shop = {
	{ Id = "Potion", Name = "2x Cash Potion", Icon = "\u{1F9EA}", Text = "Double ALL cash for 30 minutes (stacks time).", Price = 40, Kind = "Potion" },
	{ Id = "Storage", Name = "+5 Backpack Slots", Icon = "\u{1F392}", Text = "Carry 5 more fruits (up to 4 times).", Price = 150, Max = 4, Kind = "Storage" },
	{ Id = "Offline", Name = "+6h Offline Income", Icon = "\u{1F319}", Text = "Capsules keep earning 6 more hours while you're away.", Price = 200, Max = 1, Kind = "Offline" },
	{ Id = "Plants", Name = "+2 Plant Slots", Icon = "\u{1F333}", Text = "Grow 2 more plants (stacks with the Robux pass).", Price = 400, Max = 1, Kind = "Plants" },
	{ Id = "BattleSlot", Name = "Battle Slot 2", Icon = "\u{2694}\u{FE0F}", Text = "Carry a 2nd fruit you can swap to mid-battle.", Price = 800, Max = 1, Kind = "BattleSlot" },
	{ Id = "TFighter", Name = "Title: Brawler", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Brawler] over your head.", Price = 25, Max = 1, Kind = "Title", Title = "Brawler", Requires = { Id = "Fighter", Tier = 2 } },
	{ Id = "TGardener", Name = "Title: Green Thumb", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Green Thumb] over your head.", Price = 25, Max = 1, Kind = "Title", Title = "Green Thumb", Requires = { Id = "Gardener", Tier = 2 } },
	{ Id = "TTreasure", Name = "Title: Treasure Hunter", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Treasure Hunter] over your head.", Price = 40, Max = 1, Kind = "Title", Title = "Treasure Hunter", Requires = { Id = "Treasure", Tier = 2 } },
	{ Id = "TBoss", Name = "Title: Boss Slayer", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Boss Slayer] over your head.", Price = 60, Max = 1, Kind = "Title", Title = "Boss Slayer", Requires = { Id = "BossSlayer", Tier = 3 } },
	{ Id = "TLucky", Name = "Title: Lucky", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Lucky] over your head.", Price = 60, Max = 1, Kind = "Title", Title = "Lucky", Requires = { Id = "MutTypes", Tier = 4 } },
	{ Id = "TTycoon", Name = "Title: Tycoon", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Tycoon] over your head.", Price = 100, Max = 1, Kind = "Title", Title = "Tycoon", Requires = { Id = "Tycoon", Tier = 3 } },
	{ Id = "TLegend", Name = "Title: Legend", Icon = "\u{1F3F7}\u{FE0F}", Text = "Show [Legend] over your head.", Price = 150, Max = 1, Kind = "Title", Title = "Legend", Requires = { Id = "Zone8", Tier = 1 } },
} :: { ShopItem }
local shopById: { [string]: ShopItem } = {}
for _, item in Achievements.Shop do
	shopById[item.Id] = item
end
function Achievements.ShopItem(id: string): ShopItem?
	return shopById[id]
end

-- Progress -----------------------------------------------------------------------------------

local function count(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

-- Current value of an achievement's stat for this player's data.
function Achievements.Value(def: AchievementDef, data: any): number
	local stats = data.Stats or {}
	local stat = def.Stat
	local zoneId = stat:match("^Zone:(%d+)$")
	local trialId = stat:match("^Trial:(%w+)$")
	if trialId then
		return (data.Trials and data.Trials[trialId]) and 1 or 0
	elseif zoneId then
		return (data.Bosses and (data.Bosses[zoneId] or 0) > 0) and 1 or 0
	elseif stat == "BossKills" then
		local total = 0
		for _, kills in data.Bosses or {} do
			total += kills
		end
		return math.max(stats.BossKills or 0, total) -- boss kills before this stat existed still count
	elseif stat == "MutTypes" or stat == "Celestial" then
		local found = {}
		for _, muts in (data.Index and data.Index.Mutations) or {} do
			for mut in muts do
				found[mut] = true
			end
		end
		if stat == "Celestial" then
			return found.Celestial and 1 or 0
		end
		return count(found)
	elseif stat == "Discovered" then
		return count(data.Index and data.Index.Discovered)
	elseif stat == "UniqueChests" then
		return count(data.Chests)
	elseif stat == "Absorbed" then
		return count(data.Absorbed)
	elseif stat == "UpgradeLevels" then
		local total = 0
		for _, level in data.Upgrades or {} do
			total += level
		end
		return total
	end
	return stats[stat] or 0
end

-- Tiers already claimed (0 = none).
function Achievements.Claimed(def: AchievementDef, data: any): number
	return (data.Achievements and data.Achievements[def.Id]) or 0
end

-- The next tier you could claim right now (nil = nothing to claim).
function Achievements.Claimable(def: AchievementDef, data: any): number?
	local nextTier = Achievements.Claimed(def, data) + 1
	local goal = def.Goals[nextTier]
	if goal and Achievements.Value(def, data) >= goal then
		return nextTier
	end
	return nil
end

function Achievements.ClaimableCount(data: any): number
	local n = 0
	for _, def in list do
		if Achievements.Claimable(def, data) then
			n += 1
		end
	end
	return n
end

-- How many of a Medal Shop item this player owns.
function Achievements.Owned(data: any, itemId: string): number
	return (data.MedalShop and data.MedalShop[itemId]) or 0
end

return Achievements
