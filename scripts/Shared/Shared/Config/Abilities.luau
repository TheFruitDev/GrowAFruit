--!strict
-- Fruit ability kits (data only). Server CombatService (+ CombatMechanics) resolves hits, damage
-- and status effects from these values; the client uses the same table for the move bar,
-- cooldowns, cast locks and visuals. FULL DESIGN + VISUAL BRIEF: MOVES_HANDOFF.md (repo root).
--
-- MOVE COUNTS (2026-10-28 overhaul): M1 basic attack + skills on Z X C V F G
--   Common 2 (Z X) | Uncommon 3 (+C) | Rare 4 (+V) | Epic 4 (same keys as Rare, but OP numbers and
--   a Signature V) | Legendary 5 (+F mini-ultimate) | Mythic 5 (bigger F mini-ultimate + a Form
--   afterwards) | Secret 6 (+G true ULTIMATE, charged by the ultimate meter, freezes enemies).
--   Z and X are each fruit's "basic" moves (kept from the old kits). C onward are unique moves.
--
-- Tier (on every skill; drives UI + handoff doc):
--   "Basic"     Z / X. Fast, simple.
--   "Signature" a unique move. Fire-and-forget: you are locked <= ~0.5 s (Epic V up to ~1 s).
--   "MiniUlt"   Legendary/Mythic F. Long cooldown, Cast.Lock ~1.8-2.2 s, you can't be hurt while
--               casting, damage capped on bosses (BossCap). Mythic adds Form afterwards.
--   "Ultimate"  Secret G. Needs a FULL ultimate meter (no cooldown), freezes nearby enemies
--               (Freeze) for the 3-5 s cinematic, invulnerable, big BossCap.
--
-- Kind (how the server finds targets):
--   Melee       arc in front of you (Range, Arc degrees); Combo + Finisher on the last hit
--   Projectile  toward the aim at Speed; first enemy within Radius of the path. Count + Spread =
--               fan; Pierce = instant beam hitting everything on the line; Splash = explodes
--   GroundAoE   circle of Radius at the aim point (max Range away) after Delay; Waves = rings
--   SelfAoE     circle of Radius around you after Delay; Waves = expanding rings
--   Dash        you dash Range studs toward the aim; enemies within Radius of the path are hit
--   Line        rectangle from you toward the aim: Range long, Width wide, after Delay. Waves +
--               WaveInterval = several pulses down the same lane (sweeping beams)
--   Chain       hits the enemy nearest the aim (within Range of you), then Bounces more times to
--               the nearest un-hit enemy within BounceRange; each hop x Falloff damage
--   Zone        a lasting area at the aim (Anchor "Target") or on you (Anchor "Caster"):
--               Radius, Duration, TickEvery; every tick hits everyone inside for Damage and
--               re-applies the move's statuses (Slow / Silence / Root ...)
--   Summon      Count helpers for Duration (Anchor "Caster" = follow you, "Target" = stay at the
--               aim). Every TickEvery each one hits up to Targets enemies within Reach for Damage.
--               Taunt = enemies within Reach chase the summon and can't attack you.
--               EndBurst = { Radius, Damage, Knockback? } explosion when it expires
--   Mark        marks up to MaxTargets enemies within Radius of you (closest first); after Delay
--               each mark explodes: Damage to everything within Splash of it
--   Buff        self buff for Duration: DamageMult, CooldownMult, Shield = { Hits } (absorbs that
--               many enemy hits), Aura = zone on you { Radius, TickEvery, Damage, Burn? },
--               EndBurst = { Radius, Damage, Knockback? } when it ends
-- Every Kind can also have:
--   Phases = { { At = seconds after cast, Kind = ..., Damage = ..., Radius = ..., ... } }: the move
--     is a timed sequence of sub-hits (each phase is a full ability table minus Name/Cooldown).
--     The top-level Kind is then only used for aiming/visual fallback.
--   Cast = { Lock = seconds you can't move/act, Invulnerable = true while locked }
--   Freeze = { Radius, Seconds } (Ultimate) every enemy of yours in Radius stops completely
--   BossCap = max share of a boss's MaxHealth one hit can take (mini-ults / ultimate)
--   Form = { Name, Seconds, DamageMult, CooldownMult } (Mythic F) applied when the cast ends
--   Linger = { Duration, TickEvery, Damage, Width? } (Line / Dash) burning/sticky lane left behind
-- Statuses applied on hit (enemies; bosses resist: see CombatMechanics.BOSS_RESIST):
--   Root = s (can't move) | Slow = { Factor, Seconds } | Burn = { Dps, Seconds, Kind? "Poison",
--   Spread = { Radius, Jumps } } | Knockback = studs/s | Pull = studs/s toward the center |
--   Stun = s (frozen in place, can't attack) | Float = { Seconds, Height, Crash = damage mult on
--   landing } | Silence = s (can't attack) | Banish = { Seconds, Return = damage mult when it comes
--   back } (gone into the void: can't act or be hit) | Shatter = { Seconds, Mult } (next hit in
--   time does x Mult)
-- Damage is a base value; final = Damage x rarity tier x Strength x (1 + mutation) x buffs.
-- Effect = the client visual id (ClientModules.CombatFX effects table). New ids not built yet
-- fall back to a themed generic look in ClientModules.MoveFX until Codex implements them.

export type Ability = { [string]: any }

export type Kit = {
	M1: Ability,
	Skills: { [string]: Ability },
	Placeholder: boolean,
}

local Fruits = require(script.Parent.Fruits)

local Abilities = {}

Abilities.SlotOrder = { "M1", "Z", "X", "C", "V", "F", "G" }
Abilities.SlotKeys = { M1 = "Click", Z = "Z", X = "X", C = "C", V = "V", F = "F", G = "G" }
Abilities.ComboWindow = 1.1 -- seconds between M1 hits that keep a combo going

-- Ultimate meter (only kits with a Tier "Ultimate" move). 0..1, kept in the player's UltCharge
-- attribute (not saved). Each enemy hit adds this much; full = the ultimate can be cast.
Abilities.UltCharge = {
	M1 = 0.008, -- per basic-attack hit
	Skill = 0.02, -- per skill hit
	Tick = 0.003, -- per zone / summon / burn tick
}

-- Used when no fruit is eaten.
Abilities.Fists = {
	M1 = { Name = "Punch", Kind = "Melee", Damage = 6, Cooldown = 0.4, Range = 7, Arc = 100, Effect = "Punch" },
	Skills = {},
	Placeholder = false,
} :: Kit

local kits: { [string]: Kit } = {
	-- ============================================================================================
	-- COMMON (2 skills: Z X) - unchanged basics
	-- ============================================================================================
	-- Sprout: nature trickster. Vines, thorns, roots.
	Sprout = {
		M1 = { Name = "Vine Lash", Kind = "Melee", Damage = 9, Cooldown = 0.34, Range = 12, Arc = 70, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2, Knockback = 30 } },
		Skills = {
			Z = { Name = "Thorn Volley", Tier = "Basic", Kind = "Projectile", Damage = 14, Cooldown = 4, Range = 75, Speed = 130, Radius = 2.5, Count = 3, Spread = 24, Delay = 0.12, Effect = "TBolt" },
			X = { Name = "Root Snare", Tier = "Basic", Kind = "GroundAoE", Damage = 22, Cooldown = 9, Range = 55, Radius = 11, Delay = 0.35, Root = 2.5, Effect = "TBurst" },
		},
		Placeholder = false,
	},
	-- Stone: heavy hitter. Slow, big knockback.
	Stone = {
		M1 = { Name = "Rock Fist", Kind = "Melee", Damage = 12, Cooldown = 0.45, Range = 9, Arc = 90, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.4, Knockback = 55 } },
		Skills = {
			Z = { Name = "Boulder Toss", Tier = "Basic", Kind = "Projectile", Damage = 34, Cooldown = 5, Range = 70, Speed = 90, Radius = 3.5, Splash = 8, Delay = 0.25, Knockback = 40, Effect = "TBolt" },
			X = { Name = "Earthquake", Tier = "Basic", Kind = "SelfAoE", Damage = 26, Cooldown = 12, Radius = 18, Delay = 0.45, Waves = 2, WaveInterval = 0.25, Knockback = 45, Slow = { Factor = 0.6, Seconds = 2 }, Effect = "TNova" },
		},
		Placeholder = false,
	},
	-- Breeze: speed and range.
	Breeze = {
		M1 = { Name = "Gust Palm", Kind = "Melee", Damage = 8, Cooldown = 0.28, Range = 14, Arc = 60, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 1.8, Knockback = 50 } },
		Skills = {
			Z = { Name = "Wind Blade", Tier = "Basic", Kind = "Projectile", Damage = 24, Cooldown = 3.5, Range = 90, Speed = 160, Radius = 3, Pierce = true, Delay = 0.12, Effect = "TBeam" },
			X = { Name = "Tailwind Dash", Tier = "Basic", Kind = "Dash", Damage = 18, Cooldown = 6, Range = 34, Radius = 6, Knockback = 35, Effect = "TDash" },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- UNCOMMON (3 skills: Z X + Signature C)
	-- ============================================================================================
	-- Ember: fire brawler. Everything sets enemies ablaze.
	Ember = {
		M1 = {
			Name = "Flame Jab", Kind = "Melee", Damage = 9, Cooldown = 0.32, Range = 10, Arc = 80, Effect = "EmberJab",
			Combo = 3, Finisher = { DamageMult = 2.2, Knockback = 38, Burn = { Dps = 4, Seconds = 2 } },
		},
		Skills = {
			Z = { Name = "Fireball", Tier = "Basic", Kind = "Projectile", Damage = 30, Cooldown = 5, Range = 90, Speed = 115, Radius = 3, Splash = 9, Delay = 0.18, Burn = { Dps = 5, Seconds = 3 }, Effect = "EmberFireball" },
			X = { Name = "Blazing Dash", Tier = "Basic", Kind = "Dash", Damage = 24, Cooldown = 7, Range = 30, Radius = 6, Burn = { Dps = 4, Seconds = 3 }, Effect = "EmberDash" },
			-- a fire phoenix bursts out of the ground in front of you and sweeps down the lane
			C = { Name = "Phoenix Rise", Tier = "Signature", Kind = "Line", Damage = 36, Cooldown = 12, Range = 45, Width = 10, Delay = 0.3,
				Burn = { Dps = 6, Seconds = 3 }, Linger = { Duration = 3, TickEvery = 0.5, Damage = 6 }, Cast = { Lock = 0.35 }, Effect = "EmberPhoenixRise" },
		},
		Placeholder = false,
	},
	-- Bubble: bubbles that trap and pop.
	Bubble = {
		M1 = { Name = "Bubble Pop", Kind = "Melee", Damage = 9, Cooldown = 0.32, Range = 11, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2, Knockback = 30 } },
		Skills = {
			Z = { Name = "Bubble Barrage", Tier = "Basic", Kind = "Projectile", Damage = 10, Cooldown = 4, Range = 70, Speed = 80, Radius = 3, Count = 5, Spread = 40, Delay = 0.12, Slow = { Factor = 0.7, Seconds = 1.5 }, Effect = "TBolt" },
			X = { Name = "Foam Geyser", Tier = "Basic", Kind = "GroundAoE", Damage = 26, Cooldown = 8, Range = 50, Radius = 10, Delay = 0.4, Knockback = 25, Slow = { Factor = 0.5, Seconds = 2.5 }, Effect = "BubbleFoamGeyser" },
			-- big bubbles: anything hit gets wrapped, floats up helplessly and pops
			C = { Name = "Bubble Trap", Tier = "Signature", Kind = "Projectile", Damage = 12, Cooldown = 12, Range = 70, Speed = 70, Radius = 3.5, Count = 4, Spread = 36, Delay = 0.15,
				Float = { Seconds = 1.4, Height = 8, Crash = 2.2 }, Effect = "BubbleBubbleTrap" },
		},
		Placeholder = false,
	},
	-- Syrup: sticky traps and bees.
	Syrup = {
		M1 = { Name = "Honey Slap", Kind = "Melee", Damage = 9, Cooldown = 0.34, Range = 11, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2, Knockback = 25 } },
		Skills = {
			Z = { Name = "Syrup Shot", Tier = "Basic", Kind = "Projectile", Damage = 26, Cooldown = 4.5, Range = 80, Speed = 100, Radius = 3, Splash = 7, Delay = 0.15, Slow = { Factor = 0.5, Seconds = 2 }, Effect = "TBolt" },
			X = { Name = "Sticky Puddle", Tier = "Basic", Kind = "GroundAoE", Damage = 18, Cooldown = 9, Range = 50, Radius = 12, Delay = 0.35, Root = 2, Effect = "TBurst" },
			-- a swarm of honey bees around you stings up to 3 enemies at a time and sticks them
			C = { Name = "Bee Swarm", Tier = "Signature", Kind = "Summon", Anchor = "Caster", Count = 1, Duration = 5, TickEvery = 0.5, Targets = 3, Reach = 24,
				Damage = 7, Cooldown = 13, Slow = { Factor = 0.5, Seconds = 1 }, Effect = "SyrupBeeSwarm" },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- RARE (4 skills: Z X + Signature C V)
	-- ============================================================================================
	-- Frost: freezes and slows.
	Frost = {
		M1 = { Name = "Frost Jab", Kind = "Melee", Damage = 9, Cooldown = 0.32, Range = 11, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.2, Knockback = 30 }, Slow = { Factor = 0.8, Seconds = 1 } },
		Skills = {
			Z = { Name = "Ice Shards", Tier = "Basic", Kind = "Projectile", Damage = 13, Cooldown = 4, Range = 80, Speed = 140, Radius = 2.5, Count = 3, Spread = 18, Delay = 0.12, Slow = { Factor = 0.7, Seconds = 1.5 }, Effect = "TBolt" },
			X = { Name = "Glacier Spikes", Tier = "Basic", Kind = "GroundAoE", Damage = 30, Cooldown = 8, Range = 55, Radius = 11, Delay = 0.35, Root = 2, Effect = "TBurst" },
			-- you stomp; a sheet of ice spreads at the aim and stays: enemies on it slip (slow) and chill
			C = { Name = "Frost Floor", Tier = "Signature", Kind = "Zone", Anchor = "Target", Damage = 5, Cooldown = 11, Range = 50, Radius = 14, Delay = 0.15,
				Duration = 4, TickEvery = 0.5, Slow = { Factor = 0.45, Seconds = 0.8 }, Cast = { Lock = 0.3 }, Effect = "FrostFrostFloor" },
			-- an ice bolt freezes one enemy solid; the next hit shatters it for big damage
			V = { Name = "Glacier Tomb", Tier = "Signature", Kind = "Projectile", Damage = 30, Cooldown = 14, Range = 75, Speed = 160, Radius = 3.5, Delay = 0.15,
				Stun = 2.5, Shatter = { Seconds = 3, Mult = 1.8 }, Effect = "FrostGlacierTomb" },
		},
		Placeholder = false,
	},
	-- Volt: fast lightning damage.
	Volt = {
		M1 = { Name = "Shock Jab", Kind = "Melee", Damage = 8, Cooldown = 0.26, Range = 11, Arc = 80, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2, Knockback = 35 } },
		Skills = {
			Z = { Name = "Thunderbolt", Tier = "Basic", Kind = "Projectile", Damage = 26, Cooldown = 3.5, Range = 90, Speed = 220, Radius = 3, Pierce = true, Delay = 0.15, Effect = "TBeam" },
			X = { Name = "Lightning Step", Tier = "Basic", Kind = "Dash", Damage = 22, Cooldown = 5.5, Range = 36, Radius = 6, Effect = "TDash" },
			-- lightning jumps from enemy to enemy
			C = { Name = "Static Chain", Tier = "Signature", Kind = "Chain", Damage = 24, Cooldown = 8, Range = 60, Bounces = 4, BounceRange = 22, Falloff = 0.85,
				Stun = 0.3, Effect = "VoltStaticChain" },
			-- quick windup, then a huge piercing rail beam down the lane
			V = { Name = "Railgun", Tier = "Signature", Kind = "Projectile", Damage = 60, Cooldown = 15, Range = 120, Speed = 400, Radius = 4.5, Pierce = true, Delay = 0.4,
				Knockback = 40, Cast = { Lock = 0.4 }, Effect = "VoltRailgun" },
		},
		Placeholder = false,
	},
	-- Magnet: pulls enemies together.
	Magnet = {
		M1 = { Name = "Polar Punch", Kind = "Melee", Damage = 10, Cooldown = 0.34, Range = 11, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.2, Knockback = 40 } },
		Skills = {
			Z = { Name = "Iron Spikes", Tier = "Basic", Kind = "Projectile", Damage = 14, Cooldown = 4, Range = 75, Speed = 130, Radius = 2.5, Count = 4, Spread = 30, Delay = 0.12, Effect = "TBolt" },
			X = { Name = "Magnetic Pull", Tier = "Basic", Kind = "SelfAoE", Damage = 20, Cooldown = 9, Radius = 22, Delay = 0.35, Pull = 60, Effect = "TNova", Pose = "PalmThrust" },
			-- yanks every enemy near the aim into one spot, then they crash together
			C = { Name = "Magnet Crash", Tier = "Signature", Kind = "GroundAoE", Damage = 0, Cooldown = 11, Range = 55, Radius = 20, Effect = "MagnetMagnetCrash",
				Phases = {
					{ At = 0.15, Kind = "GroundAoE", Damage = 8, Radius = 20, Pull = 70 },
					{ At = 0.55, Kind = "GroundAoE", Damage = 34, Radius = 8, Knockback = 30, Stun = 0.5 },
				} },
			-- scrap metal orbits you and blocks 4 hits, then flies out in every direction
			V = { Name = "Scrap Shield", Tier = "Signature", Kind = "Buff", Damage = 0, Cooldown = 16, Duration = 4, Shield = { Hits = 4 },
				EndBurst = { Radius = 18, Damage = 34, Knockback = 40 }, Effect = "MagnetScrapShield" },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- EPIC (4 skills, OP: Z X ~+20% over the old kits, Signature C, Signature V ~1 s showpiece)
	-- ============================================================================================
	-- Prism: light beams and crystals.
	Prism = {
		M1 = { Name = "Crystal Strike", Kind = "Melee", Damage = 11, Cooldown = 0.3, Range = 13, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.3, Knockback = 38 } },
		Skills = {
			Z = { Name = "Prism Beam", Tier = "Basic", Kind = "Projectile", Damage = 36, Cooldown = 4, Range = 110, Speed = 250, Radius = 3.5, Pierce = true, Delay = 0.2, Effect = "TBeam" },
			X = { Name = "Shard Fan", Tier = "Basic", Kind = "Projectile", Damage = 14, Cooldown = 5, Range = 80, Speed = 150, Radius = 2.5, Count = 7, Spread = 55, Delay = 0.12, Effect = "TBolt" },
			-- three crystal copies of you appear and fight beside you
			C = { Name = "Mirror Clones", Tier = "Signature", Kind = "Summon", Anchor = "Caster", Count = 3, Duration = 6, TickEvery = 0.7, Targets = 1, Reach = 30,
				Damage = 16, Cooldown = 16, Effect = "PrismMirrorClones" },
			-- a sweeping rainbow beam: burns, slows and staggers
			V = { Name = "Spectrum Cannon", Tier = "Signature", Kind = "Line", Damage = 26, Cooldown = 18, Range = 110, Width = 9, Delay = 0.3, Waves = 3, WaveInterval = 0.2,
				Burn = { Dps = 5, Seconds = 3 }, Slow = { Factor = 0.6, Seconds = 2 }, Stun = 0.3, Cast = { Lock = 0.9 }, Effect = "PrismSpectrumCannon" },
		},
		Placeholder = false,
	},
	-- Echo: sound waves.
	Echo = {
		M1 = { Name = "Sonic Jab", Kind = "Melee", Damage = 11, Cooldown = 0.3, Range = 14, Arc = 70, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.3, Knockback = 48 } },
		Skills = {
			Z = { Name = "Sound Blast", Tier = "Basic", Kind = "Projectile", Damage = 34, Cooldown = 4, Range = 80, Speed = 200, Radius = 5, Pierce = true, Delay = 0.15, Knockback = 32, Effect = "TBeam" },
			X = { Name = "Echo Shots", Tier = "Basic", Kind = "Projectile", Damage = 17, Cooldown = 5, Range = 85, Speed = 120, Radius = 3, Count = 3, Spread = 20, Delay = 0.1, Effect = "TBolt" },
			-- a dome of silence: enemies inside can't attack
			C = { Name = "Silence Dome", Tier = "Signature", Kind = "Zone", Anchor = "Target", Damage = 4, Cooldown = 15, Range = 45, Radius = 18, Delay = 0.2,
				Duration = 4, TickEvery = 0.5, Silence = 0.7, Effect = "EchoSilenceDome" },
			-- giant speakers rise and drop the bass four times, each beat bigger
			V = { Name = "Sonic Concert", Tier = "Signature", Kind = "GroundAoE", Damage = 0, Cooldown = 18, Range = 60, Radius = 22, Cast = { Lock = 1 }, Effect = "EchoSonicConcert",
				Phases = {
					{ At = 0.3, Kind = "GroundAoE", Damage = 18, Radius = 12 },
					{ At = 0.7, Kind = "GroundAoE", Damage = 22, Radius = 15 },
					{ At = 1.1, Kind = "GroundAoE", Damage = 26, Radius = 18, Slow = { Factor = 0.6, Seconds = 2 } },
					{ At = 1.5, Kind = "GroundAoE", Damage = 40, Radius = 22, Knockback = 60 },
				} },
		},
		Placeholder = false,
	},
	-- Rift: portals and void.
	Rift = {
		M1 = { Name = "Void Claw", Kind = "Melee", Damage = 11, Cooldown = 0.3, Range = 13, Arc = 90, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.3, Knockback = 38 } },
		Skills = {
			Z = { Name = "Void Orb", Tier = "Basic", Kind = "Projectile", Damage = 40, Cooldown = 4.5, Range = 95, Speed = 100, Radius = 3.5, Splash = 10, Delay = 0.2, Pull = 28, Effect = "TBolt" },
			X = { Name = "Blink", Tier = "Basic", Kind = "Dash", Damage = 29, Cooldown = 5, Range = 46, Radius = 6.5, Effect = "TDash" },
			-- a portal opens under the enemies and drops them back down from the sky
			C = { Name = "Rift Drop", Tier = "Signature", Kind = "GroundAoE", Damage = 12, Cooldown = 11, Range = 60, Radius = 13, Delay = 0.25,
				Float = { Seconds = 0.7, Height = 16, Crash = 3 }, Effect = "RiftRiftDrop" },
			-- enemies get pulled into a pocket of the void and spat back out battered
			V = { Name = "Pocket Dimension", Tier = "Signature", Kind = "GroundAoE", Damage = 10, Cooldown = 18, Range = 55, Radius = 15, Delay = 0.35,
				Banish = { Seconds = 2, Return = 4 }, Cast = { Lock = 0.8 }, Effect = "RiftPocketDimension" },
		},
		Placeholder = false,
	},
	-- Bramble (boss fruit, Zone 1): thorns that root and pierce.
	Bramble = {
		M1 = { Name = "Thorn Whip", Kind = "Melee", Damage = 12, Cooldown = 0.3, Range = 14, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.3, Knockback = 38 } },
		Skills = {
			Z = { Name = "Bramble Spear", Tier = "Basic", Kind = "Projectile", Damage = 36, Cooldown = 4, Range = 100, Speed = 240, Radius = 3.5, Pierce = true, Delay = 0.15, Effect = "TBeam" },
			X = { Name = "Strangling Briars", Tier = "Basic", Kind = "GroundAoE", Damage = 31, Cooldown = 9, Range = 60, Radius = 13, Delay = 0.35, Root = 3, Effect = "TBurst" },
			-- a ring of thorn walls springs up and holds everyone inside, scratching them
			C = { Name = "Thorn Maze", Tier = "Signature", Kind = "Zone", Anchor = "Target", Damage = 7, Cooldown = 14, Range = 55, Radius = 16, Delay = 0.25,
				Duration = 4, TickEvery = 0.5, Root = 0.6, Effect = "BrambleThornMaze" },
			-- a giant treant arm bursts out of the ground and smashes down
			V = { Name = "Wake the Forest", Tier = "Signature", Kind = "GroundAoE", Damage = 85, Cooldown = 17, Range = 60, Radius = 16, Delay = 0.7,
				Knockback = 70, Stun = 0.8, Cast = { Lock = 0.8 }, Effect = "BrambleWakeTheForest" },
		},
		Placeholder = false,
	},
	-- Dune (boss fruit, Zone 2): sand that slows, swallows and buries.
	Dune = {
		M1 = { Name = "Sand Fist", Kind = "Melee", Damage = 12, Cooldown = 0.32, Range = 13, Arc = 90, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.3, Knockback = 42 } },
		Skills = {
			Z = { Name = "Sand Spear", Tier = "Basic", Kind = "Projectile", Damage = 36, Cooldown = 4, Range = 95, Speed = 220, Radius = 3.5, Pierce = true, Delay = 0.15, Effect = "TBeam" },
			X = { Name = "Quicksand", Tier = "Basic", Kind = "GroundAoE", Damage = 24, Cooldown = 9, Range = 60, Radius = 14, Delay = 0.35, Slow = { Factor = 0.4, Seconds = 3 }, Effect = "TBurst" },
			-- a sand clone of you at the aim: enemies near it chase it (and stop attacking you), then it explodes
			C = { Name = "Sand Decoy", Tier = "Signature", Kind = "Summon", Anchor = "Target", Count = 1, Duration = 4, TickEvery = 0.5, Targets = 0, Reach = 30,
				Damage = 0, Range = 50, Taunt = true, EndBurst = { Radius = 14, Damage = 50, Knockback = 40 }, Cooldown = 15, Effect = "DuneSandDecoy" },
			-- a giant sandworm erupts down the lane, swallows everything in its path and spits it out
			V = { Name = "Sandworm", Tier = "Signature", Kind = "Line", Damage = 30, Cooldown = 17, Range = 70, Width = 12, Delay = 0.5,
				Banish = { Seconds = 1.2, Return = 2.5 }, Cast = { Lock = 0.8 }, Effect = "DuneSandworm" },
		},
		Placeholder = false,
	},
	-- Venom (boss fruit, Zone 3): poison that keeps eating health.
	Venom = {
		M1 = { Name = "Venom Fang", Kind = "Melee", Damage = 11, Cooldown = 0.28, Range = 13, Arc = 80, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.1, Knockback = 32, Burn = { Dps = 7, Seconds = 3, Kind = "Poison" } } },
		Skills = {
			Z = { Name = "Toxic Spit", Tier = "Basic", Kind = "Projectile", Damage = 29, Cooldown = 4, Range = 90, Speed = 120, Radius = 3, Splash = 9, Delay = 0.15, Burn = { Dps = 8, Seconds = 4, Kind = "Poison" }, Effect = "TBolt" },
			X = { Name = "Acid Pool", Tier = "Basic", Kind = "GroundAoE", Damage = 19, Cooldown = 9, Range = 60, Radius = 13, Delay = 0.35, Slow = { Factor = 0.6, Seconds = 3 }, Burn = { Dps = 9, Seconds = 4, Kind = "Poison" }, Effect = "TBurst" },
			-- a poison cloud whose poison jumps from enemy to enemy
			C = { Name = "Plague Mist", Tier = "Signature", Kind = "GroundAoE", Damage = 10, Cooldown = 12, Range = 55, Radius = 14, Delay = 0.3,
				Burn = { Dps = 9, Seconds = 6, Kind = "Poison", Spread = { Radius = 16, Jumps = 2 } }, Effect = "VenomPlagueMist" },
			-- a three-headed serpent rises at the aim and bites everything around it
			V = { Name = "Hydra", Tier = "Signature", Kind = "Summon", Anchor = "Target", Count = 1, Duration = 6, TickEvery = 0.6, Targets = 3, Reach = 26,
				Damage = 20, Range = 45, Burn = { Dps = 6, Seconds = 3, Kind = "Poison" }, Cast = { Lock = 0.7 }, Cooldown = 18, Effect = "VenomHydra" },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- LEGENDARY (5 skills: Z X + Signature C V + MINI-ULTIMATE F)
	-- ============================================================================================
	-- Gravity: crushes, pulls and lifts.
	Gravity = {
		M1 = { Name = "Heavy Palm", Kind = "Melee", Damage = 11, Cooldown = 0.32, Range = 12, Arc = 90, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.4, Knockback = 50 } },
		Skills = {
			Z = { Name = "Gravity Orb", Tier = "Basic", Kind = "Projectile", Damage = 34, Cooldown = 4.5, Range = 85, Speed = 95, Radius = 3.5, Splash = 10, Delay = 0.2, Pull = 30, Effect = "TBolt" },
			X = { Name = "Crushing Field", Tier = "Basic", Kind = "GroundAoE", Damage = 30, Cooldown = 8, Range = 55, Radius = 12, Delay = 0.4, Root = 2, Effect = "TBurst" },
			-- gravity switches off around you: enemies float helplessly, then drop hard
			C = { Name = "Zero-G", Tier = "Signature", Kind = "SelfAoE", Damage = 14, Cooldown = 13, Radius = 24, Delay = 0.3,
				Float = { Seconds = 2.5, Height = 12, Crash = 3 }, Effect = "GravityZeroG" },
			-- flings enemies at the aim straight up and slams them back down
			V = { Name = "Gravity Flip", Tier = "Signature", Kind = "GroundAoE", Damage = 18, Cooldown = 11, Range = 60, Radius = 14, Delay = 0.25,
				Float = { Seconds = 0.6, Height = 20, Crash = 3.5 }, Effect = "GravityGravityFlip" },
			-- MINI-ULT: you rip a meteor out of the sky and crash it down on the aim
			F = { Name = "Meteor Fall", Tier = "MiniUlt", Kind = "GroundAoE", Damage = 0, Cooldown = 40, Range = 70, Radius = 34, BossCap = 0.08,
				Cast = { Lock = 1.8, Invulnerable = true }, Effect = "GravityMeteorFall",
				Phases = {
					{ At = 1.4, Kind = "GroundAoE", Damage = 170, Radius = 26, Knockback = 90, Stun = 1 },
					{ At = 1.7, Kind = "GroundAoE", Damage = 40, Radius = 34 },
				} },
		},
		Placeholder = false,
	},
	-- Tempest: huge storms.
	Tempest = {
		M1 = { Name = "Storm Strike", Kind = "Melee", Damage = 11, Cooldown = 0.28, Range = 13, Arc = 90, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2.2, Knockback = 55 } },
		Skills = {
			Z = { Name = "Chain Lightning", Tier = "Basic", Kind = "Projectile", Damage = 30, Cooldown = 3.5, Range = 95, Speed = 260, Radius = 3.5, Pierce = true, Delay = 0.15, Effect = "TBeam" },
			X = { Name = "Gale Shots", Tier = "Basic", Kind = "Projectile", Damage = 14, Cooldown = 5, Range = 80, Speed = 150, Radius = 3, Count = 5, Spread = 45, Delay = 0.1, Effect = "TBolt" },
			-- a lightning rod spikes into the ground and zaps nearby enemies on its own
			C = { Name = "Lightning Rod", Tier = "Signature", Kind = "Summon", Anchor = "Target", Count = 1, Duration = 6, TickEvery = 0.6, Targets = 2, Reach = 22,
				Damage = 18, Range = 50, Cooldown = 14, Effect = "TempestLightningRod" },
			-- you dash as a storm cloud, zapping everything you pass
			V = { Name = "Storm Dash", Tier = "Signature", Kind = "Dash", Damage = 34, Cooldown = 7, Range = 42, Radius = 8, Stun = 0.4, Effect = "TempestStormDash" },
			-- MINI-ULT: a giant hurricane lifts everything around you, then a thunder strike brings it down
			F = { Name = "Eye of the Hurricane", Tier = "MiniUlt", Kind = "SelfAoE", Damage = 0, Cooldown = 40, Radius = 30, BossCap = 0.08,
				Cast = { Lock = 1.9, Invulnerable = true }, Effect = "TempestEyeOfTheHurricane",
				Phases = {
					{ At = 0.2, Kind = "SelfAoE", Damage = 20, Radius = 30, Float = { Seconds = 1.4, Height = 18, Crash = 0 } },
					{ At = 1.6, Kind = "SelfAoE", Damage = 150, Radius = 30, Knockback = 60 },
				} },
		},
		Placeholder = false,
	},
	-- Aurora (boss fruit, Zone 4): northern lights that freeze in place.
	Aurora = {
		M1 = { Name = "Aurora Palm", Kind = "Melee", Damage = 12, Cooldown = 0.28, Range = 13, Arc = 90, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2.2, Knockback = 45 }, Slow = { Factor = 0.8, Seconds = 1 } },
		Skills = {
			Z = { Name = "Polar Beam", Tier = "Basic", Kind = "Projectile", Damage = 34, Cooldown = 4, Range = 95, Speed = 260, Radius = 3.5, Pierce = true, Delay = 0.2, Slow = { Factor = 0.6, Seconds = 2 }, Effect = "TBeam" },
			X = { Name = "Shimmer Shards", Tier = "Basic", Kind = "Projectile", Damage = 15, Cooldown = 5, Range = 80, Speed = 150, Radius = 2.5, Count = 5, Spread = 40, Delay = 0.12, Slow = { Factor = 0.7, Seconds = 1.5 }, Effect = "TBolt" },
			-- three ribbons of light shoot out and wrap enemies in place
			C = { Name = "Ribbon Bind", Tier = "Signature", Kind = "Projectile", Damage = 18, Cooldown = 11, Range = 75, Speed = 170, Radius = 3, Count = 3, Spread = 30, Delay = 0.12,
				Root = 2.5, Effect = "AuroraRibbonBind" },
			-- you dash as a ribbon of light, chilling what you pass
			V = { Name = "Light Dash", Tier = "Signature", Kind = "Dash", Damage = 32, Cooldown = 7, Range = 42, Radius = 8, Slow = { Factor = 0.5, Seconds = 2 }, Effect = "AuroraLightDash" },
			-- MINI-ULT: the sky goes dark, curtains of aurora light descend and beams rain down
			F = { Name = "Borealis", Tier = "MiniUlt", Kind = "GroundAoE", Damage = 0, Cooldown = 40, Range = 70, Radius = 26, BossCap = 0.08,
				Cast = { Lock = 1.8, Invulnerable = true }, Effect = "AuroraBorealis",
				Phases = {
					{ At = 0.6, Kind = "GroundAoE", Damage = 45, Radius = 26, Slow = { Factor = 0.5, Seconds = 3 } },
					{ At = 0.9, Kind = "GroundAoE", Damage = 45, Radius = 26 },
					{ At = 1.2, Kind = "GroundAoE", Damage = 45, Radius = 26 },
					{ At = 1.5, Kind = "GroundAoE", Damage = 60, Radius = 26, Stun = 0.8 },
				} },
		},
		Placeholder = false,
	},
	-- Magma (boss fruit, Zone 5): lava that burns everything.
	Magma = {
		M1 = { Name = "Magma Fist", Kind = "Melee", Damage = 13, Cooldown = 0.3, Range = 12, Arc = 90, Effect = "TCombo", Combo = 3, Finisher = { DamageMult = 2.4, Knockback = 50, Burn = { Dps = 8, Seconds = 3 } } },
		Skills = {
			Z = { Name = "Lava Bomb", Tier = "Basic", Kind = "Projectile", Damage = 36, Cooldown = 4.5, Range = 85, Speed = 100, Radius = 3.5, Splash = 11, Delay = 0.2, Burn = { Dps = 8, Seconds = 4 }, Effect = "TBolt" },
			X = { Name = "Magma Geyser", Tier = "Basic", Kind = "GroundAoE", Damage = 32, Cooldown = 8, Range = 55, Radius = 12, Delay = 0.4, Knockback = 40, Burn = { Dps = 8, Seconds = 4 }, Effect = "TBurst" },
			-- obsidian plates cover you: block 5 hits, and anything close gets burned
			C = { Name = "Obsidian Armor", Tier = "Signature", Kind = "Buff", Damage = 0, Cooldown = 18, Duration = 6, Shield = { Hits = 5 },
				Aura = { Radius = 10, TickEvery = 0.5, Damage = 6, Burn = { Dps = 6, Seconds = 2 } }, Effect = "MagmaObsidianArmor" },
			-- you dash on a wave of lava that leaves a burning streak behind
			V = { Name = "Lava Streak", Tier = "Signature", Kind = "Dash", Damage = 32, Cooldown = 7, Range = 42, Radius = 8, Burn = { Dps = 7, Seconds = 3 },
				Linger = { Duration = 3, TickEvery = 0.5, Damage = 6, Width = 8 }, Effect = "MagmaLavaStreak" },
			-- MINI-ULT: a volcano rises out of the ground at the aim, erupts and rains lava bombs
			F = { Name = "Volcano Birth", Tier = "MiniUlt", Kind = "GroundAoE", Damage = 0, Cooldown = 40, Range = 70, Radius = 30, BossCap = 0.08,
				Cast = { Lock = 2, Invulnerable = true }, Effect = "MagmaVolcanoBirth",
				Phases = {
					{ At = 0.9, Kind = "GroundAoE", Damage = 90, Radius = 18, Knockback = 70 },
					{ At = 1.2, Kind = "GroundAoE", Damage = 30, Radius = 30, Burn = { Dps = 8, Seconds = 4 } },
					{ At = 1.5, Kind = "GroundAoE", Damage = 30, Radius = 30 },
					{ At = 1.8, Kind = "GroundAoE", Damage = 40, Radius = 30, Burn = { Dps = 10, Seconds = 4 } },
				} },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- MYTHIC (5 skills: Z X + Signature C V + BIG MINI-ULTIMATE F that ends in a Form)
	-- Form = { Seconds, DamageMult, CooldownMult }: uses the BuffMult/BuffUntil attributes (aura).
	-- ============================================================================================
	-- Eclipse: sun and moon.
	Eclipse = {
		M1 = { Name = "Solar Flare Jab", Kind = "Melee", Damage = 12, Cooldown = 0.28, Range = 13, Arc = 90, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2.4, Knockback = 55, Burn = { Dps = 6, Seconds = 3 } } },
		Skills = {
			Z = { Name = "Sunbeam", Tier = "Basic", Kind = "Projectile", Damage = 34, Cooldown = 4, Range = 100, Speed = 260, Radius = 3.5, Pierce = true, Delay = 0.2, Burn = { Dps = 5, Seconds = 3 }, Effect = "TBeam" },
			X = { Name = "Crescent Moons", Tier = "Basic", Kind = "Projectile", Damage = 16, Cooldown = 5, Range = 85, Speed = 150, Radius = 3, Count = 5, Spread = 40, Delay = 0.12, Slow = { Factor = 0.7, Seconds = 1.5 }, Effect = "TBolt" },
			-- a sun blade and a moon blade fly out together, piercing everything
			C = { Name = "Eclipse Blades", Tier = "Signature", Kind = "Projectile", Damage = 40, Cooldown = 8, Range = 100, Speed = 220, Radius = 4, Count = 2, Spread = 16, Pierce = true, Delay = 0.15,
				Burn = { Dps = 6, Seconds = 3 }, Slow = { Factor = 0.6, Seconds = 2 }, Effect = "EclipseEclipseBlades" },
			-- a moon crashes down on the aim
			V = { Name = "Moonfall", Tier = "Signature", Kind = "GroundAoE", Damage = 95, Cooldown = 13, Range = 70, Radius = 18, Delay = 0.6, Knockback = 60, Stun = 0.6,
				Cast = { Lock = 0.5 }, Effect = "EclipseMoonfall" },
			-- MINI-ULT: the sun and moon collide above you, the world goes dark, then it all explodes
			F = { Name = "Total Eclipse", Tier = "MiniUlt", Kind = "SelfAoE", Damage = 0, Cooldown = 45, Radius = 36, BossCap = 0.1,
				Cast = { Lock = 2.2, Invulnerable = true }, Effect = "EclipseTotalEclipse",
				Form = { Name = "Eclipse Form", Seconds = 8, DamageMult = 1.3, CooldownMult = 0.7 },
				Phases = {
					{ At = 1, Kind = "SelfAoE", Damage = 60, Radius = 34, Pull = 60 },
					{ At = 2, Kind = "SelfAoE", Damage = 220, Radius = 36, Knockback = 90, Burn = { Dps = 10, Seconds = 4 } },
				} },
		},
		Placeholder = false,
	},
	-- Royal Gem (boss fruit, Zone 6): jewels and royalty.
	Gem = {
		M1 = { Name = "Gem Strike", Kind = "Melee", Damage = 13, Cooldown = 0.26, Range = 13, Arc = 90, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2.4, Knockback = 55 } },
		Skills = {
			Z = { Name = "Diamond Lance", Tier = "Basic", Kind = "Projectile", Damage = 38, Cooldown = 4, Range = 100, Speed = 260, Radius = 3.5, Pierce = true, Delay = 0.2, Effect = "TBeam" },
			X = { Name = "Jewel Spray", Tier = "Basic", Kind = "Projectile", Damage = 16, Cooldown = 5, Range = 85, Speed = 160, Radius = 2.5, Count = 7, Spread = 60, Delay = 0.12, Effect = "TBolt" },
			-- two gem knights appear beside you and fight for you
			C = { Name = "Royal Guard", Tier = "Signature", Kind = "Summon", Anchor = "Caster", Count = 2, Duration = 8, TickEvery = 0.8, Targets = 1, Reach = 26,
				Damage = 26, Cooldown = 18, Effect = "GemRoyalGuard" },
			-- giant gems rain down on the aim
			V = { Name = "Treasury Rain", Tier = "Signature", Kind = "GroundAoE", Damage = 30, Cooldown = 12, Range = 70, Radius = 18, Delay = 0.4, Waves = 4, WaveInterval = 0.22,
				Sky = true, Stun = 0.3, Effect = "GemTreasuryRain", Pose = "Eruption" },
			-- MINI-ULT: a giant crown descends, cages the enemies in gems, then shatters
			F = { Name = "Crown Judgment", Tier = "MiniUlt", Kind = "GroundAoE", Damage = 0, Cooldown = 45, Range = 70, Radius = 26, BossCap = 0.1,
				Cast = { Lock = 2.2, Invulnerable = true }, Effect = "GemCrownJudgment",
				Form = { Name = "Radiant Form", Seconds = 8, DamageMult = 1.3, CooldownMult = 0.7 },
				Phases = {
					{ At = 0.8, Kind = "GroundAoE", Damage = 30, Radius = 24, Stun = 1.3 },
					{ At = 2, Kind = "GroundAoE", Damage = 230, Radius = 26, Knockback = 80 },
				} },
		},
		Placeholder = false,
	},
	-- Thunderbird (boss fruit, Zone 7): storm bird.
	Thunderbird = {
		M1 = { Name = "Talon Strike", Kind = "Melee", Damage = 13, Cooldown = 0.24, Range = 13, Arc = 90, Effect = "TCombo", Combo = 4, Finisher = { DamageMult = 2.4, Knockback = 55 } },
		Skills = {
			Z = { Name = "Thunder Feathers", Tier = "Basic", Kind = "Projectile", Damage = 17, Cooldown = 4.5, Range = 85, Speed = 170, Radius = 2.5, Count = 5, Spread = 40, Delay = 0.1, Effect = "TBolt" },
			X = { Name = "Sky Dive", Tier = "Basic", Kind = "Dash", Damage = 32, Cooldown = 5.5, Range = 42, Radius = 7, Knockback = 45, Effect = "TDash" },
			-- razor feathers spiral out from you in three waves
			C = { Name = "Feather Storm", Tier = "Signature", Kind = "SelfAoE", Damage = 22, Cooldown = 9, Radius = 22, Delay = 0.15, Waves = 3, WaveInterval = 0.18, Effect = "ThunderbirdFeatherStorm" },
			-- a thunder shockwave bursts out of you
			V = { Name = "Thunderclap", Tier = "Signature", Kind = "SelfAoE", Damage = 60, Cooldown = 12, Radius = 22, Delay = 0.3, Knockback = 80, Stun = 0.8, Effect = "ThunderbirdThunderclap" },
			-- MINI-ULT: you become a giant thunderbird, soar up and dive-bomb the aim
			F = { Name = "Thunderbird Descent", Tier = "MiniUlt", Kind = "GroundAoE", Damage = 0, Cooldown = 45, Range = 70, Radius = 34, BossCap = 0.1,
				Cast = { Lock = 2.1, Invulnerable = true }, Effect = "ThunderbirdThunderbirdDescent",
				Form = { Name = "Storm Form", Seconds = 8, DamageMult = 1.3, CooldownMult = 0.7 },
				Phases = {
					{ At = 1.6, Kind = "GroundAoE", Damage = 240, Radius = 26, Knockback = 90, Stun = 1 },
					{ At = 1.9, Kind = "GroundAoE", Damage = 40, Radius = 34 },
				} },
		},
		Placeholder = false,
	},

	-- ============================================================================================
	-- SECRET (6 skills: Z X + Signature C V F + TRUE ULTIMATE G)
	-- ============================================================================================
	-- Cosmic: space itself.
	Cosmic = {
		M1 = { Name = "Star Strike", Kind = "Melee", Damage = 14, Cooldown = 0.22, Range = 14, Arc = 100, Effect = "TCombo", Combo = 5, Finisher = { DamageMult = 2.6, Knockback = 60 } },
		Skills = {
			Z = { Name = "Nebula Beam", Tier = "Basic", Kind = "Projectile", Damage = 42, Cooldown = 3.2, Range = 110, Speed = 300, Radius = 4, Pierce = true, Delay = 0.2, Effect = "TBeam" },
			X = { Name = "Comet Barrage", Tier = "Basic", Kind = "Projectile", Damage = 17, Cooldown = 4, Range = 90, Speed = 180, Radius = 3, Count = 7, Spread = 60, Delay = 0.1, Effect = "TBolt" },
			-- a black hole at the aim sucks everything in and crushes it
			C = { Name = "Black Hole", Tier = "Signature", Kind = "GroundAoE", Damage = 24, Cooldown = 10, Range = 60, Radius = 26, Delay = 0.3, Waves = 3, WaveInterval = 0.35,
				Pull = 85, Effect = "CosmicBlackHole", Pose = "PalmThrust" },
			-- you step through a wormhole, tearing everything along the path
			V = { Name = "Wormhole", Tier = "Signature", Kind = "Dash", Damage = 40, Cooldown = 6, Range = 55, Radius = 8, Effect = "CosmicWormhole" },
			-- star lines link up to 8 enemies into a constellation, then every star explodes
			F = { Name = "Constellation", Tier = "Signature", Kind = "Mark", Damage = 70, Cooldown = 18, Radius = 40, MaxTargets = 8, Delay = 1, Splash = 10,
				Cast = { Lock = 0.8 }, Effect = "CosmicConstellation" },
			-- ULTIMATE: asteroids gather into a whole planet above you; you hurl it down on the aim.
			-- Needs a full ultimate meter. Freezes your enemies for the whole cinematic.
			G = { Name = "Planet Crash", Tier = "Ultimate", Kind = "GroundAoE", Damage = 0, Cooldown = 5, Range = 80, Radius = 48, BossCap = 0.15,
				Cast = { Lock = 4, Invulnerable = true }, Freeze = { Radius = 90, Seconds = 4.2 }, Effect = "CosmicPlanetCrash",
				Phases = {
					{ At = 3.6, Kind = "GroundAoE", Damage = 400, Radius = 34, Knockback = 100, Stun = 1.5 },
					{ At = 3.9, Kind = "GroundAoE", Damage = 80, Radius = 48 },
				} },
		},
		Placeholder = false,
	},
}

-- Every ability (and phase) knows its fruit (CombatFX draws it in that fruit's theme) and its slot.
for fruitId, kit in kits do
	(kit.M1 :: any).Theme = fruitId;
	(kit.M1 :: any).Slot = "M1"
	for slot, ability in kit.Skills do
		ability.Theme = fruitId
		ability.Slot = slot
		for i, phase in ability.Phases or {} do
			phase.Theme = fruitId
			phase.Slot = slot
			phase.Name = phase.Name or `{ability.Name} #{i}`
			phase.Effect = phase.Effect or `{ability.Effect}_{i}`
			phase.BossCap = phase.BossCap or ability.BossCap
		end
	end
end

-- Placeholder kit for fruits whose real kit isn't designed yet. Same balance as Sprout so
-- rarity tier still matters; names and colors come from the fruit.
local function genericKit(fruitId: string): Kit
	local fruit = Fruits.Get(fruitId)
	local short = fruit and fruit.DisplayName:gsub(" Fruit", "") or fruitId
	return {
		M1 = { Name = `{short} Strike`, Kind = "Melee", Damage = 10, Cooldown = 0.5, Range = 11, Arc = 80, Effect = "GenericStrike" },
		Skills = {
			Z = { Name = `{short} Bolt`, Tier = "Basic", Kind = "Projectile", Damage = 28, Cooldown = 4, Range = 80, Speed = 110, Radius = 3, Effect = "GenericBolt" },
			X = { Name = `{short} Burst`, Tier = "Basic", Kind = "GroundAoE", Damage = 20, Cooldown = 8, Range = 50, Radius = 10, Delay = 0.35, Effect = "GenericBurst" },
		},
		Placeholder = true,
	}
end

local genericCache: { [string]: Kit } = {}

-- Kit for a fruit id; "" or nil = fists.
function Abilities.ForFruit(fruitId: string?): Kit
	if not fruitId or fruitId == "" then
		return Abilities.Fists
	end
	if kits[fruitId] then
		return kits[fruitId]
	end
	if not genericCache[fruitId] then
		genericCache[fruitId] = genericKit(fruitId)
	end
	return genericCache[fruitId]
end

function Abilities.Get(fruitId: string?, slot: string): Ability?
	local kit = Abilities.ForFruit(fruitId)
	if slot == "M1" then
		return kit.M1
	end
	return kit.Skills[slot]
end

-- The kit's ultimate slot ("G" for Cosmic), or nil when the kit has none.
function Abilities.UltimateSlot(fruitId: string?): string?
	local kit = Abilities.ForFruit(fruitId)
	for slot, ability in kit.Skills do
		if ability.Tier == "Ultimate" then
			return slot
		end
	end
	return nil
end

-- Every kit (for tools / tests / the handoff doc).
function Abilities.All(): { [string]: Kit }
	return kits
end

return Abilities
