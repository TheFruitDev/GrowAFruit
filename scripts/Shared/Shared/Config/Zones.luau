--!strict
-- What lives in each biome zone of the open world (Config.World has the layout).
--
-- Enemies are personal: ZoneService spawns a player's own set when they walk into a zone and
-- removes it when they leave. Spawns sit at a fraction (0..1) of the way along the zone's path,
-- Side = offset left/right of the path center. Normal enemies respawn RespawnSeconds after dying.
-- The boss stands near the zone's end and comes back BossRespawnSeconds after a kill.
--
-- Zones you haven't "unlocked" (the previous zone's boss not beaten yet) are still open, but every
-- enemy there notices you the moment you step in.

export type Spawn = { Enemy: string, At: number, Side: number }
export type ZoneDef = {
	Id: number,
	Scale: number, -- multiplies enemy Health and Damage
	Recommended: string, -- fruit rarity suggested on the gate sign
	Spawns: { Spawn },
	Boss: string,
	BossAt: number,
	KillCash: number, -- per normal enemy
	BossCash: number, -- every boss kill
	FirstClearCash: number, -- extra on the first kill of this boss
	FirstClearSeeds: { [string]: number },
	SeedDrop: { Chance: number, Pool: { string } }, -- per normal kill
	BossSeedDrop: { Chance: number, Pool: { string } }, -- per boss kill (repeat kills)
	BossFruit: { Fruit: string, Chance: number }, -- small chance per boss kill to drop its fruit (Fruits.BossList)
}

local Zones = {}

Zones.AggroRange = 40 -- studs: enemies notice you this close (in unlocked zones)
Zones.LeashRange = 110 -- studs from their spawn before they give up and walk home
Zones.ChaseRange = 50 -- normal enemies stop chasing once you are this far from their spawn
Zones.BossArenaRange = 40 -- the boss never leaves this circle around its spawn; leave it and the boss resets
Zones.RespawnSeconds = 20
Zones.BossRespawnSeconds = 180
Zones.BossArenaRadius = 45 -- the BossFight flag (no fruit swaps) is on while you're this close to an awake boss

local function zone(id: number, scale: number, recommended: string, critter: string, spitter: string, chargerId: string, bossId: string,
	killCash: number, bossCash: number, firstCash: number, firstSeeds: { [string]: number }, drops: { string }, bossDrops: { string }): ZoneDef
	return {
		Id = id,
		Scale = scale,
		Recommended = recommended,
		Spawns = {
			{ Enemy = critter, At = 0.18, Side = -18 },
			{ Enemy = critter, At = 0.3, Side = 20 },
			{ Enemy = spitter, At = 0.45, Side = -22 },
			{ Enemy = spitter, At = 0.58, Side = 24 },
			{ Enemy = chargerId, At = 0.72, Side = 0 },
		},
		Boss = bossId,
		BossAt = 0.9,
		KillCash = killCash,
		BossCash = bossCash,
		FirstClearCash = firstCash,
		FirstClearSeeds = firstSeeds,
		SeedDrop = { Chance = 0.05, Pool = drops },
		BossSeedDrop = { Chance = 0.35, Pool = bossDrops },
	}
end

Zones.List = {
	zone(1, 1, "Common", "Sproutling", "SeedSpitter", "Thornback", "BrambleKing",
		25, 600, 2000, { Frost = 1, Ember = 2 }, { "Sprout", "Stone", "Breeze" }, { "Ember", "Bubble", "Syrup" }),
	zone(2, 3, "Uncommon", "Cactling", "DustSpitter", "SandScorpion", "DuneWyrm",
		90, 2500, 9000, { Volt = 1, Syrup = 2 }, { "Ember", "Syrup", "Stone" }, { "Frost", "Volt", "Magnet" }),
	zone(3, 9, "Rare", "Bogling", "ToadSpitter", "CrocCharger", "MurkHydra",
		320, 10000, 40000, { Magnet = 1, Frost = 2 }, { "Bubble", "Syrup", "Frost" }, { "Volt", "Magnet", "Prism" }),
	zone(4, 27, "Rare", "Frostling", "IceArcher", "YetiCharger", "FrostGiant",
		1100, 40000, 160000, { Prism = 1, Volt = 2 }, { "Frost", "Volt", "Magnet" }, { "Prism", "Echo", "Rift" }),
	zone(5, 81, "Epic", "Cinderling", "MagmaSpitter", "LavaRam", "VolcanoGolem",
		4000, 150000, 600000, { Echo = 1, Prism = 1 }, { "Ember", "Magnet", "Prism" }, { "Echo", "Rift", "Gravity" }),
	zone(6, 243, "Epic", "Shardling", "PrismTurret", "GeodeGolem", "CrystalQueen",
		14000, 550000, 2200000, { Rift = 1, Echo = 1 }, { "Prism", "Echo", "Magnet" }, { "Rift", "Gravity", "Tempest" }),
	zone(7, 729, "Legendary", "Puffling", "StormSprite", "SkyRam", "StormRoc",
		50000, 2000000, 8000000, { Gravity = 1 }, { "Breeze", "Volt", "Echo" }, { "Gravity", "Tempest" }),
	zone(8, 2187, "Legendary", "Starling", "CometCaster", "MeteorBeast", "VoidEmperor",
		180000, 7500000, 30000000, { Tempest = 1 }, { "Rift", "Prism", "Gravity" }, { "Tempest", "Eclipse" }),
}

-- Boss fruit drops (chance per kill; bosses respawn every BossRespawnSeconds).
local BOSS_FRUITS = {
	{ Fruit = "Bramble", Chance = 0.05 },
	{ Fruit = "Dune", Chance = 0.04 },
	{ Fruit = "Venom", Chance = 0.03 },
	{ Fruit = "Aurora", Chance = 0.02 },
	{ Fruit = "Magma", Chance = 0.015 },
	{ Fruit = "Gem", Chance = 0.01 },
	{ Fruit = "Thunderbird", Chance = 0.0075 },
	{ Fruit = "Cosmic", Chance = 0.004 },
}
for i, def in Zones.List do
	def.BossFruit = BOSS_FRUITS[i]
end

Zones.ById = {} :: { [number]: ZoneDef }
for _, def in Zones.List do
	Zones.ById[def.Id] = def
end

function Zones.Get(id: number): ZoneDef?
	return Zones.ById[id]
end

-- Is zone id unlocked for this player's data? (zone 1 always; otherwise the previous boss is beaten)
function Zones.Unlocked(data: any, id: number): boolean
	return id <= 1 or (data.Bosses and (data.Bosses[tostring(id - 1)] or 0) > 0) == true
end

-- How many different zone bosses this player has beaten (storage slots, offline cap).
function Zones.Cleared(data: any): number
	local count = 0
	for _, kills in data.Bosses or {} do
		if kills > 0 then
			count += 1
		end
	end
	return count
end

return Zones
