--!strict
-- Quests. Nothing is handed out automatically: players discover quests by talking to NPCs.
--   * Elder Bloom: "Getting Started" (the tutorial: a few guided steps with arrows), then one
--     main quest per zone boss.
--   * Daily quests from the Quest Board (reset at 12am EST, fixed, no daylight saving).
-- Also the loot chests hidden in every zone.
--
-- Every quest has one Goal = { Kind, Count, ...filters }. Services report what players do with
-- QuestService.Record(player, kind, info, amount) and any active quest whose filters match moves.
--   Kill     info { Zone, Enemy, Boss }    filters: Zone?, Enemy?, Boss? (true = bosses only)
--   Plant / Absorb / Capsule / BuySeed      (no filters)
--   Upgrade  amount = levels bought
--   Grow     info { Fruit, Mut }            filters: Mutated? (true = only mutated fruit)
--   Sell     a fruit sold
--   Chest    info { Zone }                  filters: Zone?
--   Talk     info { Npc }                   filters: Npc
--   BossSeed info { Fruit }                 filters: Fruit (a boss dropped that fruit's seed)
--   TrialWin info { Fruit }                 filters: Fruit (won the trial for that fruit)
--
-- Cash rewards scale with the zone automatically: Reward.Kills = N pays N x that zone's KillCash
-- (Zones.luau), Reward.Bosses = N pays N x BossCash. New zones get a boss quest and chests
-- automatically.

local Zones = require(script.Parent.Zones)
local Enemies = require(script.Parent.Enemies)
local World = require(script.Parent.World)

export type Goal = { Kind: string, Count: number, Zone: number?, Enemy: string?, Boss: boolean?, Mutated: boolean?, Npc: string?, Fruit: string? }
export type Reward = { Cash: number?, Kills: number?, Bosses: number?, Zone: number?, Seeds: { [string]: number }?, BossSeed: number?, Trial: string?, Pack: number? }
export type QuestDef = { Id: string, Npc: string, Title: string, Text: string, Goal: Goal, Reward: Reward, Requires: string?, OfferLines: { string }?, ClaimLines: { string }? }
-- One tutorial step: Kind/Count/Zone/Npc work like a Goal; Target is where the "!" and the arrow
-- trail lead ("Elder" | "Garden" | "Shop" | "Gate" | "Achievements"). Garden and Shop targets
-- are reached with the top-bar teleport buttons: while you're far away an arrow points at that
-- button instead. Lines are Elder Bloom's speech.
export type TutorialStep = { Id: string, Kind: string, Count: number?, Zone: number?, Npc: string?, Target: string, Label: string, Lines: { string } }
export type NpcDef = {
	Id: string, Name: string, Title: string, Zone: number, Theme: number,
	Hello: string, Done: string, -- dialog lines (after the chain is finished: Done)
	Skin: string, Shirt: string, Pants: string,
	-- placement: hub NPCs use Position/Facing; zone NPCs stand inside their camp hut;
	-- trial keepers (Trial = trial id) stand in each player's trial instance (TrialService)
	Position: Vector3?, Facing: Vector3?, At: number?, Side: number?, Trial: string?,
	Where: string?, -- where to find them, for the Quests window ("through the portal in ...")
}

local Quests = {}

Quests.DailyCount = 3
Quests.ChestCooldown = 15 * 60 -- seconds before the same chest can be opened again (per player)
Quests.ChestKills = 15 -- a chest pays this many of its zone's kills in cash
Quests.ChestSeedChance = 0.25 -- and may give a seed from the zone's drop pool
Quests.CampAt = 0.1 -- zone camp huts (scenery; the witch lives in the swamp one) sit just inside each zone's entrance
Quests.CampSide = 72 -- studs from the path center (walls are at World.PathHalfWidth)
Quests.TownCenter = Vector3.new(371.5, 41, 1350) -- fountain in the town square behind the seed shop
Quests.BoardPosition = Vector3.new(408, 41, 1319) -- daily Quest Board, facing the shop

-- NPCs ---------------------------------------------------------------------------------------

Quests.Npcs = {} :: { [string]: NpcDef }
Quests.NpcList = {} :: { NpcDef }

local function addNpc(def: NpcDef)
	Quests.Npcs[def.Id] = def
	table.insert(Quests.NpcList, def)
end

addNpc({
	Id = "Elder", Name = "Elder Bloom", Title = "Town Elder", Zone = 0, Theme = 0,
	Hello = "Welcome, young grower! Let me show you around.",
	Done = "You've beaten every boss! You're a true legend.",
	Skin = "E8B98F", Shirt = "5BA35B", Pants = "6B4423",
	Position = Vector3.new(335, 41, 1312), Facing = Vector3.new(335, 41, 1270),
})
addNpc({
	Id = "Smith", Name = "Smith Brutus", Title = "Upgrades", Zone = 0, Theme = 0,
	Hello = "Strength, Health, Luck... I can make you tougher. For a price!",
	Done = "Strength, Health, Luck... I can make you tougher. For a price!",
	Skin = "C68E63", Shirt = "3B3B44", Pants = "4A3220",
	Position = Vector3.new(455, 41.5, 1459), Facing = Vector3.new(455, 41.5, 1400), -- inside his forge (TownGen)
})

addNpc({
	Id = "PetKeeper", Name = "Pet Keeper Pip", Title = "Pets", Zone = 2, Theme = 2,
	Hello = "Pets make you stronger! Want one?",
	Done = "Need more room for pets? I can help!", -- then his upgrades window opens (PetController)
	Skin = "F1C27D", Shirt = "FF9A3D", Pants = "6B4423",
	-- stands inside the Zone 2 camp hut (TownGen.PlaceZoneNpcs)
})
addNpc({
	Id = "Witch", Name = "Witch Hazel", Title = "Potions", Zone = 3, Theme = 3,
	Hello = "Hee hee! Welcome to my swamp, dearie.",
	Done = "Come back tomorrow for more brews!",
	Skin = "A8C98A", Shirt = "4B2A6B", Pants = "2E2A40",
	-- stands inside the Zone 3 (swamp) camp hut (TownGen.PlaceZoneNpcs); see Config/Witch
})
addNpc({
	Id = "TrialFire", Name = "Ignis", Title = "Trial of Fire", Zone = 5, Theme = 5, Trial = "Fire",
	Where = "through the fire portal in Ember Peaks",
	Hello = "Only a true Ember master may pass.",
	Done = "The flames bow to you, Ember master!",
	Skin = "C68E63", Shirt = "D9531E", Pants = "1E1E1E",
})
addNpc({
	Id = "TrialPrism", Name = "Lumi", Title = "Trial of Prism", Zone = 6, Theme = 6, Trial = "Prism",
	Where = "through the crystal portal in Crystal Caverns",
	Hello = "Only a true Prism master may pass.",
	Done = "The crystals shine for you, Prism master!",
	Skin = "F1C27D", Shirt = "8C5CFF", Pants = "4C4866",
})
addNpc({
	Id = "TrialCosmic", Name = "Nova", Title = "Trial of Cosmos", Zone = 8, Theme = 8, Trial = "Cosmic",
	Where = "through the cosmic portal in Celestial Expanse",
	Hello = "Only a true Cosmic master may pass.",
	Done = "The stars bow to you, Cosmic master!",
	Skin = "E8B98F", Shirt = "2E2A40", Pants = "2E2A40",
})
addNpc({
	Id = "Poppy", Name = "Poppy", Title = "Seed Shop", Zone = 0, Theme = 0,
	Hello = "Fresh seeds every few minutes! Have a look.",
	Done = "Fresh seeds every few minutes! Have a look.",
	Skin = "FFDBC4", Shirt = "FF8AC8", Pants = "6B4423",
	-- stands behind the seed shop counter (TownGen.DecorateSeedShop)
})
addNpc({
	Id = "Curator", Name = "Curator Goldie", Title = "Medal Shop", Zone = 0, Theme = 0,
	Hello = "Medals for your achievements? Let's see what they'll buy!",
	Done = "Medals for your achievements? Let's see what they'll buy!",
	Skin = "F1C27D", Shirt = "FFC21A", Pants = "6B4423",
	-- stands behind the MEDALS stall by the achievements board (TownGen)
})

-- Quests ---------------------------------------------------------------------------------------

Quests.ById = {} :: { [string]: QuestDef }
Quests.Chains = {} :: { [string]: { string } } -- npcId -> quest ids in order

local function add(def: QuestDef)
	Quests.ById[def.Id] = def
	local chain = Quests.Chains[def.Npc]
	if not chain then
		chain = {}
		Quests.Chains[def.Npc] = chain
	end
	def.Requires = chain[#chain]
	table.insert(chain, def.Id)
end

-- Elder Bloom: Getting Started (the tutorial). Short lines on purpose: most players are kids.
Quests.Tutorial = {
	{ Id = "Garden", Kind = "Visit", Target = "Garden", Label = "Go to your garden", Lines = { "Your garden is where plants grow.", "Click the Garden button at the top!" } },
	{ Id = "Shop", Kind = "ShopVisit", Target = "Shop", Label = "Visit the seed shop", Lines = { "Seeds come from Poppy's shop.", "Click the Shop button at the top!" } },
	{ Id = "Plant", Kind = "Plant", Target = "Garden", Label = "Plant a seed", Lines = { "Now plant a seed!", "Use the Garden button to go home.", "Pick a seed in your hotbar, then click your garden." } },
	{ Id = "Absorb", Kind = "Absorb", Target = "Garden", Label = "Absorb a fruit", Lines = { "When your fruit grows, press E on the tree.", "Absorb it to get its powers!" } },
	{ Id = "Fight", Kind = "Kill", Count = 3, Zone = 1, Target = "Gate", Label = "Defeat 3 monsters", Lines = { "Time to fight!", "Beat 3 monsters past the gate." } },
	{ Id = "Awards", Kind = "Talk", Npc = "Achievements", Target = "Achievements", Label = "Check the achievements board", Lines = { "Great job!", "Check the achievements board for Medals." } },
} :: { TutorialStep }
Quests.TutorialDone = { "You did it!", "Come back to me for a reward!" }

add({ Id = "GS", Npc = "Elder", Title = "Getting Started", Text = "Follow Elder Bloom's tips around Fruit Town.", Goal = { Kind = "Tutorial", Count = #Quests.Tutorial }, Reward = { Cash = 500 } })

-- Pet Keeper Pip (Zone 2): collect pet tokens from bosses to unlock eggs and pets.
add({ Id = "PK1", Npc = "PetKeeper", Title = "Pet Tokens", Text = "Bring Pip 50 pet tokens. Zone bosses drop them!", Goal = { Kind = "Token", Count = 50 }, Reward = {},
	OfferLines = { "Pets make you stronger!", "Bring me 50 pet tokens.", "Zone bosses drop them!" },
	ClaimLines = { "50 tokens, thank you!", "Now you can open eggs!", "Try the egg next to my hut." } })

-- Witch Hazel (Zone 3): bring her a Venom Seed from the swamp boss (30% drop while this is
-- active). Handing it in = pick a permanent +10% perk (WitchService), then her daily brews open.
-- Progress is "holding a Venom Seed"; she takes the seed when you claim.
add({ Id = "W1", Npc = "Witch", Title = "A Taste of Venom", Text = "Beat the swamp boss and bring Witch Hazel a Venom Seed.", Goal = { Kind = "BossSeed", Count = 1, Fruit = "Venom" }, Reward = {},
	OfferLines = { "Hee hee! I need Venom for my brew.", "Beat the swamp boss for a Venom Seed.", "Don't plant it! Bring it to me." },
	ClaimLines = { "Venom! Perfect!", "Now pick a gift.", "It lasts forever!" } })

-- Trial keepers (Config/Trials): win the trial, then claim = the trial's passive forever.
add({ Id = "FT1", Npc = "TrialFire", Title = "Trial of Fire", Text = "Absorb an Ember Fruit and survive 3 waves of Fire Imps.", Goal = { Kind = "TrialWin", Count = 1, Fruit = "Ember" }, Reward = { Trial = "Fire" },
	OfferLines = { "Only a true Ember master may pass.", "Beat 3 waves of Fire Imps.", "In here, every 3rd hit makes a Fire Wave!", "Talk to me when you're ready." },
	ClaimLines = { "You did it!", "Your Ember Fruit now holds the Fire Wave.", "Every 3rd hit, it may burst out!" } })

add({ Id = "PT1", Npc = "TrialPrism", Title = "Trial of Prism", Text = "Absorb a Prism Fruit and survive 45 seconds against the Prism Golems.", Goal = { Kind = "TrialWin", Count = 1, Fruit = "Prism" }, Reward = { Trial = "Prism" },
	OfferLines = { "Only a true Prism master may pass.", "Survive 45 seconds against my golems.", "They hit HARD. Watch the red lines!", "Press T to turn to crystal and block a hit." },
	ClaimLines = { "You did it!", "Your Prism Fruit now holds Crystal Guard.", "A knockout hit turns you to crystal instead!" } })

add({ Id = "CT1", Npc = "TrialCosmic", Title = "Trial of Cosmos", Text = "Absorb a Cosmic Fruit and hop across the planets to the star.", Goal = { Kind = "TrialWin", Count = 1, Fruit = "Cosmic" }, Reward = { Trial = "Cosmic" },
	OfferLines = { "Only a true Cosmic master may pass.", "Jump from planet to planet to the star before your oxygen runs out.", "Sprint for the long jumps, and watch the icy planets. They fade away!" },
	ClaimLines = { "You reached the stars!", "Your Cosmic Fruit now holds Gravitational Force.", "When you're hurt, your enemies float away!" } })

-- Then one main quest per zone boss (new zones add themselves).
for _, zone in Zones.List do
	local bossDef = Enemies.Get(zone.Boss)
	local bossName = bossDef and bossDef.DisplayName or zone.Boss
	local zoneName = World.Zones[zone.Id] and World.Zones[zone.Id].Name or `Zone {zone.Id}`
	add({ Id = `ZB{zone.Id}`, Npc = "Elder", Title = `Defeat the {bossName}`, Text = `Beat the boss at the end of {zoneName}.`, Goal = { Kind = "Kill", Count = 1, Zone = zone.Id, Boss = true }, Reward = { Bosses = 3, Zone = zone.Id, Pack = 1 } })
end

-- Daily quests (Quest Board) -------------------------------------------------------------------
-- Three per day (reset 12am EST, fixed), the same three for a player all day. Rewards use the player's newest
-- zone (the furthest zone they can fight in), so dailies stay worth doing at every stage.
Quests.Daily = {
	{ Id = "DKill", Title = "Monster Hunter", Text = "Defeat 40 enemies (any zone).", Goal = { Kind = "Kill", Count = 40 }, Reward = { Kills = 60 } },
	{ Id = "DBoss", Title = "Boss Rush", Text = "Defeat 2 bosses (rematches count).", Goal = { Kind = "Kill", Count = 2, Boss = true }, Reward = { Kills = 70 } },
	{ Id = "DGrow", Title = "Green Thumb", Text = "Grow 8 fruits on your plants.", Goal = { Kind = "Grow", Count = 8 }, Reward = { Kills = 45 } },
	{ Id = "DMut", Title = "Lucky Harvest", Text = "Grow a mutated fruit.", Goal = { Kind = "Grow", Count = 1, Mutated = true }, Reward = { Kills = 60 } },
	{ Id = "DChest", Title = "Treasure Seeker", Text = "Open 3 treasure chests.", Goal = { Kind = "Chest", Count = 3 }, Reward = { Kills = 45 } },
	{ Id = "DPlant", Title = "Gardener", Text = "Plant 4 seeds.", Goal = { Kind = "Plant", Count = 4 }, Reward = { Kills = 30 } },
	{ Id = "DUpgrade", Title = "Training Day", Text = "Buy 5 upgrade levels.", Goal = { Kind = "Upgrade", Count = 5 }, Reward = { Kills = 40 } },
	{ Id = "DSell", Title = "Market Day", Text = "Sell 5 fruits.", Goal = { Kind = "Sell", Count = 5 }, Reward = { Kills = 35 } },
} :: { QuestDef }
Quests.DailyBonus = { Kills = 80, Pack = 1 } -- for finishing all of today's dailies (a Gardening Pack of your furthest zone)
Quests.DailyById = {} :: { [string]: QuestDef }
for _, def in Quests.Daily do
	def.Npc = "Board"
	Quests.DailyById[def.Id] = def
end

-- Chests: three per zone, near the path walls ------------------------------------------------
Quests.ChestSpots = {} :: { { Id: string, Zone: number, At: number, Side: number } }
for zoneId = 1, #World.Zones do
	local flip = zoneId % 2 == 1 and 1 or -1
	for i, spot in { { At = 0.32, Side = 72 }, { At = 0.56, Side = -74 }, { At = 0.8, Side = 70 } } do
		table.insert(Quests.ChestSpots, { Id = `Z{zoneId}C{i}`, Zone = zoneId, At = spot.At, Side = spot.Side * flip })
	end
end

-- Helpers ----------------------------------------------------------------------------------

function Quests.Get(id: string): QuestDef?
	return Quests.ById[id] or Quests.DailyById[id]
end

-- World CFrame for something placed At (0..1) along a zone's path, Side studs off the center.
function Quests.ZonePoint(zoneId: number, at: number, side: number): Vector3
	local a, b = World.ZoneRange(zoneId)
	local z = a + (b - a) * at
	return Vector3.new(World.CenterX(z) + side, World.GroundY, z)
end

-- Does an event match a goal's filters?
function Quests.Matches(goal: Goal, kind: string, info: any): boolean
	if goal.Kind ~= kind then
		return false
	end
	info = info or {}
	if goal.Zone and info.Zone ~= goal.Zone then
		return false
	end
	if goal.Enemy and info.Enemy ~= goal.Enemy then
		return false
	end
	if goal.Boss and not info.Boss then
		return false
	end
	if goal.Mutated and (info.Mut == nil or info.Mut == "") then
		return false
	end
	if goal.Npc and info.Npc ~= goal.Npc then
		return false
	end
	if goal.Fruit and info.Fruit ~= goal.Fruit then
		return false
	end
	return true
end

-- Cash a reward pays. zoneId is the zone the reward scales with (reward.Zone wins).
function Quests.RewardCash(reward: Reward, zoneId: number): number
	local zone = Zones.Get(reward.Zone or zoneId) or Zones.Get(1)
	local cash = reward.Cash or 0
	if zone then
		cash += (reward.Kills or 0) * zone.KillCash + (reward.Bosses or 0) * zone.BossCash
	end
	return math.floor(cash)
end

-- The furthest zone this player can fight in (scales daily rewards).
function Quests.FrontierZone(data: any): number
	return math.clamp(Zones.Cleared(data) + 1, 1, #Zones.List)
end

-- Today's daily quest ids for a player (same all day; different per player and day).
function Quests.DailyFor(userId: number, day: number): { string }
	local rng = Random.new(day * 7919 + userId % 100000)
	local pool = {}
	for _, def in Quests.Daily do
		table.insert(pool, def.Id)
	end
	local picked = {}
	for _ = 1, math.min(Quests.DailyCount, #pool) do
		table.insert(picked, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	return picked
end

-- Day number for dailies: days roll over at 12am EST (UTC-5) all year, no daylight saving.
Quests.DayOffset = -5 * 3600
function Quests.Today(): number
	return math.floor((os.time() + Quests.DayOffset) / 86400)
end

-- Seconds (server time) when today's dailies end.
function Quests.NextReset(now: number): number
	return (math.floor((now + Quests.DayOffset) / 86400) + 1) * 86400 - Quests.DayOffset
end

return Quests
