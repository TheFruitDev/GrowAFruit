--!strict
-- Enemy types. Stats are the zone-1 baseline; ZoneService multiplies Health and Damage by the
-- zone's Scale (Config.Zones). Later zones reuse the four AI kinds with new looks (EnemyModels).
-- All numbers are initial test values.
--
-- Kind:
--   Melee     walks up and bites when in AttackRange (SlowOnHit = seconds of slow)
--   Ranged    turret: stays put, faces you, lobs dodgeable shots
--             (Shots + Spread = fan, Pool = leaves a puddle, Snipe = red line then a fast shot)
--   Charger   red lane, then charges (Charges = repeats, EndSlam = slam radius at the end,
--             Trail = puddle color left along the lane)
--   Burrower  digs underground (can't be hit), tunnels to you, bursts up under you
--   Leaper    jumps onto your spot (red circle shows the landing)
--   Bomber    runs at you, swells up glowing, explodes (BlastRadius)
--   Boss      Bramble King pattern (slam, volley, summons) or, with Moves, a move list from
--             EnemyMoves (Erupt, SandRing, SandBlades, PoisonSpit, Tidal, IcicleRain, FrostWave,
--             FreezeSlam, Meteors, Eruption, LavaCross, Slam, Summon). Enrages at 50%.
-- ShotColor tints projectiles / impacts.

export type EnemyDef = {
	Id: string,
	DisplayName: string,
	Kind: string,
	Health: number,
	Damage: number,
	WalkSpeed: number,
	AttackRange: number,
	AttackCooldown: number,
	Windup: number, -- seconds of telegraph before the hit lands
	PreferredRange: number?,
	ProjectileSpeed: number?,
	Size: number, -- rough body size (studs), used by the model builder
	CashBonus: number, -- extra cash per kill (small; most reward comes from clearing)
	SlowOnHit: number?,
	Shots: number?,
	Spread: number?,
	ShotColor: string?,
	Pool: { Radius: number, Duration: number, Dps: number, Color: string }?,
	Snipe: boolean?,
	Charges: number?,
	EndSlam: number?,
	Trail: string?,
	BlastRadius: number?,
	Moves: { string }?,
	SpinRadius: number?, -- melee: spins in place hitting a circle around itself
	KnockOnHit: number?, -- pushes you away on hit
	Bolts: number?, -- ranged: calls this many bolts down on you instead of lobbing
	MoveColor: string?, -- recolors shared boss moves (meteors, rings, beams, dive)
	BurrowSeconds: number?, -- burrower: longest time underground (can't be hit) per dive, default 3
}

local Enemies = {}

Enemies.ById = {
	Sproutling = { Id = "Sproutling", DisplayName = "Sproutling", Kind = "Melee", Health = 100, Damage = 4, WalkSpeed = 14,
		AttackRange = 5, AttackCooldown = 1.5, Windup = 0.35, Size = 3, CashBonus = 2 },
	SeedSpitter = { Id = "SeedSpitter", DisplayName = "Seed Spitter", Kind = "Ranged", Health = 80, Damage = 9, WalkSpeed = 11,
		AttackRange = 50, AttackCooldown = 2.4, Windup = 0.6, PreferredRange = 28, ProjectileSpeed = 45, Size = 3.4, CashBonus = 3 },
	Thornback = { Id = "Thornback", DisplayName = "Thornback", Kind = "Charger", Health = 650, Damage = 20, WalkSpeed = 9,
		AttackRange = 40, AttackCooldown = 5, Windup = 1.1, Size = 6, CashBonus = 15 },
	BrambleKing = { Id = "BrambleKing", DisplayName = "Bramble King", Kind = "Boss", Health = 3000, Damage = 22, WalkSpeed = 10,
		AttackRange = 60, AttackCooldown = 2.6, Windup = 1.2, ProjectileSpeed = 55, Size = 12, CashBonus = 0 },
} :: { [string]: EnemyDef }

-- Later zones: same four kinds, new names (looks come from EnemyModels).
local function reskin(id: string, displayName: string, base: string, tweaks: { [string]: any }?)
	local def = table.clone(Enemies.ById[base])
	def.Id = id
	def.DisplayName = displayName
	for k, v in tweaks or {} do
		(def :: any)[k] = v
	end
	Enemies.ById[id] = def
end
-- Zone 2: Sunscorch Desert. Burrowing cacti, fan-shooting spitters, double-charging scorpions.
-- (softened 2026-10-21: a bot measured Zone 2 at ~1.5x par difficulty, so cacti stay hittable
-- longer, spitter fans hit softer, scorpions rest longer between double charges, and all three
-- have less HP to make up for the time spent chasing burrowers and kiting spitters)
reskin("Cactling", "Cactling", "Sproutling", { Kind = "Burrower", Health = 70, AttackCooldown = 4.5, Windup = 0.7, BurrowSeconds = 1.8, ShotColor = "7FBF3F" })
reskin("DustSpitter", "Dust Spitter", "SeedSpitter", { Health = 60, Shots = 3, Spread = 24, Damage = 6, ShotColor = "E0B470", AttackCooldown = 3.4 })
reskin("SandScorpion", "Sand Scorpion", "Thornback", { Health = 500, Damage = 15, WalkSpeed = 10, Charges = 2, AttackCooldown = 7 })
reskin("DuneWyrm", "Dune Wyrm", "BrambleKing", { Health = 3200, AttackCooldown = 1.6, Moves = { "Erupt", "SandRing", "SandBlades", "Slam", "Summon" } })
-- Zone 3: Murkmire Swamp. Leaping boglings, toads that leave poison puddles, crocs that chomp.
reskin("Bogling", "Bogling", "Sproutling", { Kind = "Leaper", AttackRange = 22, Windup = 0.9, AttackCooldown = 2.6, WalkSpeed = 12, ShotColor = "6F8F3A" })
reskin("ToadSpitter", "Toad Spitter", "SeedSpitter", { ShotColor = "8CE65C", Pool = { Radius = 5, Duration = 4, Dps = 0.3, Color = "7FD957" } })
reskin("CrocCharger", "Croc Charger", "Thornback", { EndSlam = 9, ShotColor = "4F6B2A" })
reskin("MurkHydra", "Murk Hydra", "BrambleKing", { Health = 3400, AttackCooldown = 1.5, Moves = { "PoisonSpit", "Tidal", "Slam", "Summon" } })
-- Zone 4: Frostbite Tundra. Everything slows you: freezing bites, ice snipers, yetis that slam.
reskin("Frostling", "Frostling", "Sproutling", { WalkSpeed = 15, SlowOnHit = 1.5 })
reskin("IceArcher", "Ice Archer", "SeedSpitter", { Snipe = true, Windup = 1.1, AttackCooldown = 3, AttackRange = 60, ShotColor = "BFEFFF", SlowOnHit = 2 })
reskin("YetiCharger", "Yeti Charger", "Thornback", { EndSlam = 13, SlowOnHit = 2, ShotColor = "DDEFFF" })
reskin("FrostGiant", "Frost Giant", "BrambleKing", { Health = 3600, AttackCooldown = 1.5, Moves = { "IcicleRain", "FrostWave", "FreezeSlam", "Summon" } })
-- Zone 5: Ember Peaks. Exploding cinders, lava-puddle spitters, rams that leave fire trails.
reskin("Cinderling", "Cinderling", "Sproutling", { Kind = "Bomber", WalkSpeed = 17, AttackRange = 6, Windup = 1.2, BlastRadius = 9, ShotColor = "FF7A1F",
	Pool = { Radius = 5, Duration = 3, Dps = 0.3, Color = "FF5A1F" } })
-- Trial of Fire (Config/Trials): weak melee imps that come in big waves. Uses the Cinderling art.
reskin("FireImp", "Fire Imp", "Sproutling", { Health = 60, Damage = 3, WalkSpeed = 16, AttackCooldown = 1.6, ShotColor = "FF7A1F" })
-- Trial of Prism: slow crystal golems with long, clear charge telegraphs and a big slam. They hit
-- very hard (survive, don't trade blows). Uses the Geode Golem art.
reskin("PrismGolem", "Prism Golem", "Thornback", { Health = 4000, Damage = 45, WalkSpeed = 6, Charges = 1, Windup = 1.7, AttackRange = 34, AttackCooldown = 3.5, EndSlam = 13, ShotColor = "C77DFF" })
reskin("MagmaSpitter", "Magma Spitter", "SeedSpitter", { Shots = 2, Spread = 14, ShotColor = "FF7A1F", Pool = { Radius = 4.5, Duration = 4, Dps = 0.35, Color = "FF5A1F" } })
reskin("LavaRam", "Lava Ram", "Thornback", { WalkSpeed = 11, Charges = 2, Trail = "FF5A1F" })
reskin("VolcanoGolem", "Volcano Golem", "BrambleKing", { Health = 3800, AttackCooldown = 1.4, Moves = { "Meteors", "Eruption", "LavaCross", "Slam", "Summon" } })

-- Zone 6: Crystal Caverns. Spinning shardlings, prism turrets that split into 3 beams, geodes
-- that dash three times.
reskin("Shardling", "Shardling", "Sproutling", { WalkSpeed = 16, SpinRadius = 7, Windup = 0.6, AttackCooldown = 1.8, AttackRange = 6, ShotColor = "C77DFF" })
reskin("PrismTurret", "Prism Turret", "SeedSpitter", { Snipe = true, Shots = 3, Spread = 22, Windup = 1.0, AttackCooldown = 3, AttackRange = 60, ShotColor = "E6CCFF" })
reskin("GeodeGolem", "Geode Golem", "Thornback", { Charges = 3, Windup = 0.9, AttackRange = 32, AttackCooldown = 6 })
reskin("CrystalQueen", "Crystal Queen", "BrambleKing", { Health = 4000, AttackCooldown = 1.3, MoveColor = "C77DFF", Moves = { "PrismBeams", "CrystalPrison", "ShardStorm", "Slam", "Summon" } })
-- Zone 7: Skyreach Isles. Gusting pufflings knock you around, sprites call lightning, rams bowl
-- you over.
reskin("Puffling", "Puffling", "Sproutling", { WalkSpeed = 16, KnockOnHit = 45, ShotColor = "FFFFFF" })
reskin("StormSprite", "Storm Sprite", "SeedSpitter", { Bolts = 3, Windup = 0.5, AttackCooldown = 3.2, AttackRange = 55, ShotColor = "FFE53B" })
reskin("SkyRam", "Sky Ram", "Thornback", { WalkSpeed = 12, KnockOnHit = 70, EndSlam = 10, ShotColor = "DDF3F7" })
reskin("StormRoc", "Storm Roc", "BrambleKing", { Health = 4200, AttackCooldown = 1.3, MoveColor = "FFE53B", Moves = { "Dive", "LightningStorm", "GaleWave", "Slam", "Summon" } })
-- Zone 8: Celestial Expanse (final zone). Phasing starlings, gravity-puddle comets, meteor beasts
-- with void trails, and the Void Emperor who uses everything.
reskin("Starling", "Starling", "Sproutling", { Kind = "Burrower", WalkSpeed = 15, AttackCooldown = 2.4, Windup = 0.55, ShotColor = "9B6BFF" })
reskin("CometCaster", "Comet Caster", "SeedSpitter", { Shots = 2, Spread = 16, ShotColor = "9B6BFF", Pool = { Radius = 5, Duration = 4, Dps = 0.3, Color = "6B4FD0", Slow = true } })
reskin("MeteorBeast", "Meteor Beast", "Thornback", { WalkSpeed = 11, Charges = 2, EndSlam = 11, Trail = "6B4FD0", ShotColor = "9B6BFF" })
reskin("VoidEmperor", "Void Emperor", "BrambleKing", { Health = 4600, AttackCooldown = 1.2, MoveColor = "9B6BFF",
	Moves = { "GravityWell", "Meteors", "Eruption", "PrismBeams", "Dive", "Summon" } })

function Enemies.Get(id: string): EnemyDef?
	return Enemies.ById[id]
end

return Enemies
