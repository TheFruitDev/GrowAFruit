--!strict
-- General game rules and economy constants. Initial test values.

local GameSettings = {}

-- Data
GameSettings.DataStoreName = "PlayerData_v1" -- changing this wipes everyone's progress; never rename after launch
GameSettings.DataVersion = 4 -- bump when adding a migration in DataService

-- Plots (garden bases)
GameSettings.MaxBases = 8
GameSettings.PlotSize = Vector2.new(72, 64) -- plantable soil, studs (plot-local X by Z)
GameSettings.StartingPlantCap = 8
GameSettings.PlantCapPerExpansion = 2
GameSettings.MaxPlantCap = 40
GameSettings.PlantDistance = 40 -- how close you must stand to your plot to plant / eat
-- Plant size by rarity rank (Common..Secret). Rarer plants are bigger so they can be seen across the hub.
GameSettings.PlantScaleByRank = { 1.8, 2.1, 2.5, 2.9, 3.4, 4.0, 4.6 }
GameSettings.PlantRadiusPerScale = 2.4 -- canopy radius at scale 1; used for spacing between plants

-- Fruit on trees: every grown plant carries FruitSlots fruits. Each one ripens with its own
-- weight + mutation roll; eating (later: plucking) one starts that slot regrowing.
GameSettings.FruitSlots = 3
GameSettings.RegrowSecondsByRank = { 60, 120, 240, 420, 720, 1200, 1800 } -- Common..Secret

-- Backpack: your seeds (stacks) + every fruit you picked (data.Storage). The 9-slot hotbar shows
-- items from it (data.Hotbar). Fruit capacity:
GameSettings.StartingStorage = 150 -- was 40 (raised 2026-10-25)
GameSettings.MaxStorageFromZones = 8 -- +1 fruit slot per zone cleared, up to this many
GameSettings.MaxStorage = 250 -- hard cap including Robux slots (was 100)
GameSettings.HotbarSlots = 9
GameSettings.EatSeconds = 4 -- absorbing a battle-slot fruit in a combat area (cancelled by damage)
-- Battle slots: the only fruits you can swap to inside combat areas. Slot 1 is bought with cash,
-- slots 2 and 3 are game passes (Config.Monetization BattleSlot2 / BattleSlot3).
GameSettings.BattleSlotPrice = 1000000

-- Hover travel (Q / right stick click / touch button): float above the ground to get around.
-- Fast in the hub and in zones whose boss you've beaten; a smaller boost in uncleared zones.
-- Not allowed in boss fights. Purely movement: you can still be hit.
GameSettings.HoverHeight = 2.6 -- extra studs above the ground
GameSettings.HoverSpeed = 34 -- uncleared zones
GameSettings.HoverFastSpeed = 110 -- hub + cleared zones (~1.4x the old 80)
-- Hover Speed upgrade (Config/Upgrades "HoverSpeed"): each level adds this much. In the Upgrades
-- window the player can drag that row's bar (or use -/+) to hover at any level they own
-- (saved as data.HoverLevelPick, -1 = their highest).
GameSettings.HoverSpeedPerUpgrade = 10 -- hub + cleared zones: 110 -> 510 at level 40
GameSettings.HoverSlowPerUpgrade = 2 -- uncleared zones: 34 -> 114 at level 40
-- Dodge roll (tap Q / R3, or the touch button): a quick dash with a moment of invulnerability.
-- Holding Q / R3 for HoverHoldSeconds toggles hover instead.
GameSettings.HoverHoldSeconds = 1
GameSettings.DodgeSpeed = 70 -- studs/s burst
GameSettings.DodgeSeconds = 0.22 -- dash duration
GameSettings.DodgeInvulnerable = 0.4 -- seconds of invulnerability (server)
GameSettings.DodgeCooldown = 1.1

-- Income capsules (front of your plot): put one fruit in each and it earns cash every second
-- (fruit income x mutation x weight). Capsule N unlocks after beating Zone N's boss, then is
-- bought with cash. Plants themselves no longer earn; selling fruit + kills are the main income.
GameSettings.CapsuleCount = 4
GameSettings.CapsulePrices = { 5000, 75000, 1000000, 15000000 }
GameSettings.CapsulePayoutSeconds = 1 -- capsule cash is paid every second (the HUD coin pops each payout)
-- A picked fruit sells for this many seconds of its plant's base income x mutation x weight.
GameSettings.FruitSellSeconds = 45

-- Leaderboards (OrderedDataStores). Bump the version suffix to reset a board.
GameSettings.LeaderboardVersion = "v1"
GameSettings.LeaderboardRefreshSeconds = 120
GameSettings.LeaderboardFlushSeconds = 60

-- Movement
GameSettings.WalkSpeed = 16
GameSettings.SprintSpeed = 26 -- hold Shift (or the run button on mobile)
GameSettings.SpeedPerUpgrade = 0.5 -- extra studs/s per Speed upgrade level (Phase 5)
GameSettings.SlowFactor = 0.55 -- movement multiplier while slowed (frost attacks); player attribute SlowUntil

-- Starting inventory for brand-new players
GameSettings.StartingCash = 0
GameSettings.StartingSeeds = { Sprout = 1 }

-- Economy
GameSettings.SellRefund = 0.5 -- fraction of seed price refunded when selling a plant (x mutation multiplier)
GameSettings.OfflineIncomeRate = 0.5
GameSettings.OfflineBaseCapHours = 8
GameSettings.OfflineCapPerZoneHours = 2
GameSettings.OfflinePassBonusHours = 12
GameSettings.StagesPerZone = 5

-- Seed shop
GameSettings.ShopRestockSeconds = 300
GameSettings.ShopAnnounceMinRank = 5 -- Legendary and above get a server-wide "in stock!" banner

-- Announce grown plants server-wide when the fruit is this rarity rank or higher,
-- or when the mutation is at least this rare (chance <=)
GameSettings.AnnounceFruitMinRank = 5
GameSettings.AnnounceMutationMaxChance = 0.0075

-- Networking: default per-remote rate limit for client -> server requests
GameSettings.DefaultRateLimit = { PerSecond = 8, Burst = 16 }

return GameSettings
