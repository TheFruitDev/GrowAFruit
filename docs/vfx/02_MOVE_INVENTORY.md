# Move Inventory

Generated from `ReplicatedStorage.Shared.Config.Abilities` on 2026-10-28 [VERIFIED]. If the data changes, Claude regenerates this file.

## Legend

**Visual status** [VERIFIED against the effects registered in `CombatFX.luau`]:

- **Bespoke**: a hand-made effect exists (quality reference).
- **Generic themed**: plays a shared `T*` effect (TCombo/TBolt/TBeam/TBurst/TNova/TDash/TBuff) recolored by the fruit theme. It works and is readable, but it isn't unique.
- **Placeholder**: no effect registered for this id. `CombatFX` falls back to a generic look by Kind, and `MoveFX` draws placeholder event looks. **These need VFX.**

**Logic status** (Claude's side):

- **Tested**: fired in a Studio playtest on 2026-10-28 and observed damage/statuses/events.
- **Built**: same code paths as tested moves, not fired individually yet. Claude re-tests before that move's wave.

**Wave:** the proposed production order (`01_VFX_PRODUCTION_OVERVIEW.md` §7.1). "Pilot" = first.

Full per-move numbers and a short visual concept for every move: `MOVES_HANDOFF.md` §7 (repo root).

## Summary

| | Count |
|---|---|
| Fruits | 23 (15 shop fruits + 8 boss fruits) |
| Moves total | 115 (23 M1 + 46 Z/X basics + 46 new C/V/F/G) |
| Bespoke today | 3 (Ember M1/Z/X) |
| Generic themed | 66 (basics on 22 fruits) |
| **Placeholder (need VFX)** | **46**: 38 Signature, 7 MiniUlt, 1 Ultimate |
| Extra visual systems needing VFX | 13 MoveFX event looks, 7 enemy status looks, 3 Mythic Form auras, shield bubble, cast aura, ultimate cinematic |

## A. New moves that need VFX (46)

| Wave | Fruit (rarity) | Key | Move | Effect id | Kind | Tier | Logic | Server events it uses |
|---|---|---|---|---|---|---|---|---|
| **Pilot** | Ember (Uncommon) | C | Phoenix Rise | `EmberPhoenixRise` | Line | Signature | Tested | `Linger` |
| A | Bubble (Uncommon) | C | Bubble Trap | `BubbleBubbleTrap` | Projectile ×4 | Signature | Tested | status `Floating` |
| A | Syrup (Uncommon) | C | Bee Swarm | `SyrupBeeSwarm` | Summon | Signature | Tested | `Summon`, `SummonAttack`, `SummonEnd` |
| A | Frost (Rare) | C | Frost Floor | `FrostFrostFloor` | Zone | Signature | Tested | `Zone` |
| A | Frost (Rare) | V | Glacier Tomb | `FrostGlacierTomb` | Projectile | Signature | Tested | `Shatter`, status `Stunned`/`Shatter` |
| A | Volt (Rare) | C | Static Chain | `VoltStaticChain` | Chain | Signature | Tested | `Chain` |
| A | Volt (Rare) | V | Railgun | `VoltRailgun` | Projectile (Pierce) | Signature | Tested | |
| A | Magnet (Rare) | C | Magnet Crash | `MagnetMagnetCrash` | GroundAoE, 2 Phases | Signature | Tested | |
| A | Magnet (Rare) | V | Scrap Shield | `MagnetScrapShield` | Buff (Shield) | Signature | Tested | `BuffBurst`, shield attributes |
| B | Prism (Epic) | C | Mirror Clones | `PrismMirrorClones` | Summon ×3 | Signature | Tested | Summon events |
| B | Prism (Epic) | V | Spectrum Cannon | `PrismSpectrumCannon` | Line, 3 waves | Signature | Tested | |
| B | Echo (Epic) | C | Silence Dome | `EchoSilenceDome` | Zone | Signature | Tested | `Zone`, status `Silenced` |
| B | Echo (Epic) | V | Sonic Concert | `EchoSonicConcert` | GroundAoE, 4 Phases | Signature | Tested | |
| B | Rift (Epic) | C | Rift Drop | `RiftRiftDrop` | GroundAoE | Signature | Tested | status `Floating` |
| B | Rift (Epic) | V | Pocket Dimension | `RiftPocketDimension` | GroundAoE | Signature | Built | `BanishReturn` |
| B | Bramble (Epic) | C | Thorn Maze | `BrambleThornMaze` | Zone | Signature | Built | `Zone` |
| B | Bramble (Epic) | V | Wake the Forest | `BrambleWakeTheForest` | GroundAoE | Signature | Built | |
| B | Dune (Epic) | C | Sand Decoy | `DuneSandDecoy` | Summon (Taunt) | Signature | Tested | Summon events, status `Taunted` |
| B | Dune (Epic) | V | Sandworm | `DuneSandworm` | Line | Signature | Tested | `BanishReturn` |
| B | Venom (Epic) | C | Plague Mist | `VenomPlagueMist` | GroundAoE | Signature | Tested (spread not observed: needs 2+ enemies) | `Spread` |
| B | Venom (Epic) | V | Hydra | `VenomHydra` | Summon | Signature | Tested | Summon events |
| C | Gravity (Legendary) | C | Zero-G | `GravityZeroG` | SelfAoE | Signature | Built | status `Floating` |
| C | Gravity (Legendary) | V | Gravity Flip | `GravityGravityFlip` | GroundAoE | Signature | Built | status `Floating` |
| C | Gravity (Legendary) | F | Meteor Fall | `GravityMeteorFall` | GroundAoE, 2 Phases | MiniUlt | Built | cast attributes |
| C | Tempest (Legendary) | C | Lightning Rod | `TempestLightningRod` | Summon | Signature | Built | Summon events |
| C | Tempest (Legendary) | V | Storm Dash | `TempestStormDash` | Dash | Signature | Built | |
| C | Tempest (Legendary) | F | Eye of the Hurricane | `TempestEyeOfTheHurricane` | SelfAoE, 2 Phases | MiniUlt | Built | status `Floating` |
| C | Aurora (Legendary) | C | Ribbon Bind | `AuroraRibbonBind` | Projectile ×3 | Signature | Built | |
| C | Aurora (Legendary) | V | Light Dash | `AuroraLightDash` | Dash | Signature | Built | |
| C | Aurora (Legendary) | F | Borealis | `AuroraBorealis` | GroundAoE, 4 Phases | MiniUlt | Built | |
| C | Magma (Legendary) | C | Obsidian Armor | `MagmaObsidianArmor` | Buff (Shield + Aura) | Signature | Tested | `Zone` with effect `MagmaObsidianArmor_Aura`, shield attributes |
| C | Magma (Legendary) | V | Lava Streak | `MagmaLavaStreak` | Dash + Linger | Signature | Tested | `Linger` |
| C | Magma (Legendary) | F | Volcano Birth | `MagmaVolcanoBirth` | GroundAoE, 4 Phases | MiniUlt | Tested | |
| D | Eclipse (Mythic) | C | Eclipse Blades | `EclipseEclipseBlades` | Projectile ×2 (Pierce) | Signature | Tested | |
| D | Eclipse (Mythic) | V | Moonfall | `EclipseMoonfall` | GroundAoE | Signature | Built | |
| D | Eclipse (Mythic) | F | Total Eclipse (+ Eclipse Form) | `EclipseTotalEclipse` (+ `_Form`) | SelfAoE, 2 Phases | MiniUlt | Tested (Form verified) | Buff attributes |
| D | Gem (Mythic) | C | Royal Guard | `GemRoyalGuard` | Summon ×2 | Signature | Built | Summon events |
| D | Gem (Mythic) | V | Treasury Rain | `GemTreasuryRain` | GroundAoE, 4 waves | Signature | Built | |
| D | Gem (Mythic) | F | Crown Judgment (+ Radiant Form) | `GemCrownJudgment` (+ `_Form`) | GroundAoE, 2 Phases | MiniUlt | Built | Buff attributes |
| D | Thunderbird (Mythic) | C | Feather Storm | `ThunderbirdFeatherStorm` | SelfAoE, 3 waves | Signature | Built | |
| D | Thunderbird (Mythic) | V | Thunderclap | `ThunderbirdThunderclap` | SelfAoE | Signature | Built | |
| D | Thunderbird (Mythic) | F | Thunderbird Descent (+ Storm Form) | `ThunderbirdThunderbirdDescent` (+ `_Form`) | GroundAoE, 2 Phases | MiniUlt | Built | Buff attributes |
| E | Cosmic (Secret) | C | Black Hole | `CosmicBlackHole` | GroundAoE, 3 waves | Signature | Tested | |
| E | Cosmic (Secret) | V | Wormhole | `CosmicWormhole` | Dash | Signature | Tested | |
| E | Cosmic (Secret) | F | Constellation | `CosmicConstellation` | Mark | Signature | Tested | `Mark`, `MarkBlast`, `MarkedUntil` |
| E | Cosmic (Secret) | G | **Planet Crash** (ULTIMATE) | `CosmicPlanetCrash` | GroundAoE, 2 Phases + Freeze | Ultimate | Tested | `Freeze`, status `Frozen`, cinematic |

Notes:

- Cosmic F is tier **Signature** in the data (not MiniUlt). Cosmic is the only fruit with a true Ultimate (G).
- Phased moves without a registered effect play the placeholder charge-up and then per-phase ids `<EffectId>_<n>` (e.g. `MagnetMagnetCrash_1`). A Codex effect registered on the main id draws the whole sequence itself.

## B. Shared visual systems that need VFX (wave A unless noted)

| System | Hook | Placeholder today | Used by |
|---|---|---|---|
| Event `Chain` | `MoveFX.Override("Chain", id)` | two zig-zag lightning lines | Volt C |
| Event `Zone` | `Override("Zone", id)` | flat disc + edge ring + emitter | Frost C, Echo C, Bramble C, Magma C aura |
| Events `Summon` / `SummonAttack` / `SummonEnd` | `Override(...)` ×3 per id | floating themed piece; bits fly to targets | Syrup C, Prism C, Dune C, Venom V, Tempest C, Gem C |
| Events `Mark` / `MarkBlast` | `Override(...)` | ring + sky beam | Cosmic F |
| Event `Linger` | `Override("Linger", id)` | glowing strip + emitter | Ember C (pilot), Magma V |
| Event `Spread` | `Override("Spread", "*")` (no Effect field) | green/orange blob hop | Venom C |
| Event `BanishReturn` | `Override("BanishReturn", "*")` | ring + burst | Rift V, Dune V |
| Event `Shatter` | `Override("Shatter", "*")` | ice bits | Frost V |
| Event `BuffBurst` | `Override("BuffBurst", id)` | shockwave + burst | Magnet V |
| Event `Freeze` (+ cinematic) | `Override("Freeze", id)` | ForceField dome; letterbox + tint + FOV + title (caster) | Cosmic G (wave E) |
| Enemy statuses (7) | `MoveFX.StatusLook(name, fn)` | text badges + Highlight | Stunned, Frozen, Floating, Silenced, Taunted, Marked, Shatter |
| Shield bubble | `MoveFX` `watchPlayer` (core; ask Claude for a hook) | ForceField ball | Magnet V, Magma C |
| Cast aura (F/G locks ≥ 0.6 s) | same | themed emitter + light | all MiniUlt / Ultimate |
| Mythic Forms (3) | `CombatFX.WatchBuff` (core; ask Claude for a hook) | Highlight + light + emitter | Eclipse, Gem, Thunderbird (wave D) |

## C. Existing moves that already work (lower priority, wave F)

All 23 fruits' **M1** and **Z/X** basics play generic themed effects (`TCombo`, `TBolt`, `TBeam`, `TBurst`, `TNova`, `TDash`), except **Ember**, whose M1 `EmberJab`, Z `EmberFireball` and X `EmberDash` are bespoke. Upgrading a basic means registering a new unique Effect id. Claude must change that move's `Effect` field in the data, because the shared `T*` ids are used by many fruits and must not be replaced globally.

| Fruit | M1 | Z | X |
|---|---|---|---|
| Sprout | Vine Lash | Thorn Volley | Root Snare |
| Stone | Rock Fist | Boulder Toss | Earthquake |
| Breeze | Gust Palm | Wind Blade | Tailwind Dash |
| Ember | Flame Jab ✅ | Fireball ✅ | Blazing Dash ✅ |
| Bubble | Bubble Pop | Bubble Barrage | Foam Geyser |
| Syrup | Honey Slap | Syrup Shot | Sticky Puddle |
| Frost | Frost Jab | Ice Shards | Glacier Spikes |
| Volt | Shock Jab | Thunderbolt | Lightning Step |
| Magnet | Polar Punch | Iron Spikes | Magnetic Pull |
| Prism | Crystal Strike | Prism Beam | Shard Fan |
| Echo | Sonic Jab | Sound Blast | Echo Shots |
| Rift | Void Claw | Void Orb | Blink |
| Bramble | Thorn Whip | Bramble Spear | Strangling Briars |
| Dune | Sand Fist | Sand Spear | Quicksand |
| Venom | Venom Fang | Toxic Spit | Acid Pool |
| Gravity | Heavy Palm | Gravity Orb | Crushing Field |
| Tempest | Storm Strike | Chain Lightning | Gale Shots |
| Aurora | Aurora Palm | Polar Beam | Shimmer Shards |
| Magma | Magma Fist | Lava Bomb | Magma Geyser |
| Eclipse | Solar Flare Jab | Sunbeam | Crescent Moons |
| Gem | Gem Strike | Diamond Lance | Jewel Spray |
| Thunderbird | Talon Strike | Thunder Feathers | Sky Dive |
| Cosmic | Star Strike | Nebula Beam | Comet Barrage |

## D. Out of scope for now
- Trial passives (`FireWave` and the trial reward moves): the owner said to keep them as they are.
- Legacy effects still in `CombatFX` that no kit uses (`VineWhip`, `ThornShot`, `RootSnare`, `BloomBurst`, `EmberEruption`). Leave them alone.
- Enemy and boss attack visuals (`CombatFX.EnemyFX`): separate future task.
