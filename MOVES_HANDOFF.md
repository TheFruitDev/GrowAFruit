# Fruit Moves Handoff (for Codex): animations + effects

> **Start at `docs/vfx/README.md`.** That folder is the production process: overview, move inventory, pilot brief, manifest and the Codex prompt. This file is the per-move reference: numbers and a short visual concept for every move.

**Game:** Grow a Fruit for Power (Roblox). Colorful, bouncy, anime-style fighting simulator for kids, with a Blox Fruits / Anime Fighting Simulator feel. Moves must be **big, readable and fast**: bright silhouettes, a strong wind-up, a punchy impact and a quick fade.
**Status (2026-10-28):** all **gameplay logic for every move is done and tested** (server damage, statuses, cast locks, ultimate meter, freeze, forms). Every move already shows a **themed placeholder visual**. **Your job:** replace those placeholders with real, unique effects and animations. You should not need to touch any gameplay code.

---

## 0. TL;DR for Codex

1. Each move has an **Effect id** (for example `EmberPhoenixRise`). The per-fruit list is in §7.
2. Write the effect as a client function and register it:
   ```lua
   CombatFX.Register("EmberPhoenixRise", function(ctx) ... end)
   ```
   A registered effect always replaces the placeholder.
3. Some visuals are decided by the **server while the move plays out**: chain hops, lasting zones, summons and their attacks, marks, lingering lanes, shields and the ultimate freeze. Replace those with:
   ```lua
   MoveFX.Override("<EventKind>", "<EffectId>", function(data, theme, isMine) ... end)
   ```
   The event kinds and their data are in §4.
4. Enemy status looks (stunned, frozen, floating, and so on) are replaced with `MoveFX.StatusLook("<Status>", fn)` (§5).
5. Put new effect code in **new ModuleScripts** in a `MoveEffects` folder under `StarterPlayerScripts/ClientModules/` (for example `Ember`, `Cosmic`). Each module calls `Register` / `Override` when it's required. `MoveFX.Start()` already loads every module in that folder (§3.4).
6. **Never change numbers or gameplay** in `Config/Abilities`, `CombatService`, `CombatMechanics` or `EnemyService`. Timing in your visuals must **match** the numbers there (Delay, phase `At`, Duration, Cast.Lock). If a visual truly needs different timing, flag it to the team. Don't edit the data yourself.

---

## 1. File map (where EVERYTHING is)

Paths are Studio paths. The disk mirror lives in `scripts/` and is kept in sync by Studio Script Sync.

| What | Studio path | Disk path |
|---|---|---|
| **Move data** (every move, every number, Effect ids) | `ReplicatedStorage.Shared.Config.Abilities` | `scripts/Shared/Shared/Config/Abilities.luau` |
| Fruit list / rarities / colors | `ReplicatedStorage.Shared.Config.Fruits` | `scripts/Shared/Shared/Config/Fruits.luau` |
| Remote definitions (`AbilityFX`, `MoveFX`, ...) | `ReplicatedStorage.Shared.Net` | `scripts/Shared/Shared/Net.luau` |
| Server: input check, cooldowns, cast lock, ultimate gate, damage, classic kinds | `ServerScriptService.Services.CombatService` | `scripts/Services/Services/CombatService.luau` |
| Server: new kinds (Line, Chain, Zone, Summon, Mark, Buff extras, Linger, Freeze) and statuses | `ServerScriptService.Services.CombatMechanics` | `scripts/Services/Services/CombatMechanics.luau` |
| Server: enemy AI and status primitives (Stun, Freeze, Lift, Banish, Taunt, Silence, shields) | `ServerScriptService.Services.EnemyService` | `scripts/Services/Services/EnemyService.luau` |
| **Client: per-cast visuals**, effect registry, generic themed effects, theme palettes, `Kit` helpers | `StarterPlayer.StarterPlayerScripts.ClientModules.CombatFX` | `scripts/ClientModules/ClientModules/CombatFX.luau` |
| **Client: server-driven visuals**, status looks, shield bubble, cast aura, ultimate cinematic | `StarterPlayer.StarterPlayerScripts.ClientModules.MoveFX` | `scripts/ClientModules/ClientModules/MoveFX.luau` |
| Client: character poses / baked animations | `...ClientModules.Poses` (+ `PoseData`) | `scripts/ClientModules/ClientModules/Poses.luau` |
| Client: sounds | `...ClientModules.Sounds` | `scripts/ClientModules/ClientModules/Sounds.luau` |
| Client: input, move bar UI, ultimate meter, cast-lock input block | `...Controllers.CombatController` | `scripts/Controllers/Controllers/CombatController.luau` |
| Client: walk speed (set to 0 during a cast lock) | `...Controllers.SprintController` | `scripts/Controllers/Controllers/SprintController.luau` |
| Animation brief used for the existing baked clips | | `ANIMATION_PROMPTS.md` |

**Do not edit:** `Bootstrap` / `ClientBootstrap`. They are Studio-only, with backups in `scripts/_manual-backups/`.

---

## 2. Move rules: tiers, counts and cast budgets

| Rarity | Fruits | Skills | Notes |
|---|---|---|---|
| Common | Sprout, Stone, Breeze | Z X | basics only |
| Uncommon | Ember, Bubble, Syrup | Z X **C** | C = Signature |
| Rare | Frost, Volt, Magnet | Z X C V | |
| Epic | Prism, Echo, Rift, Bramble, Dune, Venom | Z X C V | "OP": bigger numbers; V is a showpiece (cast up to ~1 s) |
| Legendary | Gravity, Tempest, Aurora, Magma | Z X C V **F** | F = **mini-ultimate** (40 s cooldown) |
| Mythic | Eclipse, Gem (Royal), Thunderbird | Z X C V **F** | bigger F (45 s) that ends in a **Form** (8 s powered-up state) |
| Secret | Cosmic | Z X C V F **G** | G = **true ULTIMATE**: needs a full meter, freezes enemies, 4 s cinematic |

Every skill has a `Tier`:

- **`Basic`** (Z/X): quick and simple. These use the shared generic `T*` effects; upgrading them is lower priority.
- **`Signature`**: unique moves. They are fire-and-forget: the player is locked for at most `Cast.Lock` seconds (usually 0–0.5 s, Epic V up to 1 s). After that the move **plays out in the world** while the player keeps fighting. **Visuals must not need the player to stand still longer than Cast.Lock.**
- **`MiniUlt`**: Cast.Lock is 1.8–2.2 s and the player is **invulnerable** while casting. Long cooldown. This is a big moment: camera shake, a light flash, maybe a small FOV punch.
- **`Ultimate`**: Cast.Lock is 4 s, the player is invulnerable, and enemies within 90 studs are **frozen** for 4.2 s. A full cinematic is allowed: camera work, letterbox, slow-mo feel.

Move-bar outlines show the tier: Signature = blue, MiniUlt = gold, Ultimate = pink.

**Effect budget (performance):** this has to run on phones.

- Aim for ≤ 40 live parts and ≤ 3 active ParticleEmitters per Signature at once.
- MiniUlt ≤ 80 parts. Ultimate ≤ 150 parts.
- Clean up everything (the `Kit.Cleanup` / `Debris` pattern).
- Parent effects to `CombatFX.Folder()` (workspace `LocalFX`).
- Effect parts must be `Anchored`, `CanCollide=false`, `CanQuery=false`, `CanTouch=false`.
- No server-side visuals.

---

## 3. How visuals plug in

### 3.1 Flow of one cast

1. Player presses a key. `CombatController.use(slot)` checks the cooldown, cast lock and ultimate meter. It then calls `CombatFX.Play(ability, origin, target, ...)` **locally right away**, and sends `UseAbility` to the server.
2. The server (`CombatService.onUseAbility`) re-checks everything and sets `CastLockUntil` / `InvulnUntil` / `UltCharge`. It sends **`AbilityFX`** to every *other* client, and those clients call the same `CombatFX.Play`. The server then resolves hits. Some kinds fire **`MoveFX`** events to **all** clients while the move plays out.
3. Result: **your registered effect runs on every client**, with `ctx.IsLocal` true only for the caster. Use `IsLocal` for camera shake, screen effects and anything else that should only happen on the caster's screen.

### 3.2 `CombatFX.Register(effectId, fn)`

```lua
ctx = {
  Origin: Vector3,     -- caster's position (+1.2 Y) at cast time
  Target: Vector3,     -- aim point, already clamped to the move's Range
  Ability: table,      -- the move's data row (all numbers: Delay, Radius, Range, Width, Waves, Phases, Cast...)
  Primary: Color3, Secondary: Color3,  -- fruit colors
  IsLocal: boolean,    -- true on the caster's own screen
  Character: Model?,   -- the caster's character (for poses, hand positions)
}
```

- Use `CombatFX.Theme(ctx.Ability.Theme)` to get the fruit palette `{ A, B, C, Light, Tex, Bit, Lightning }`.
- **Phased moves** (moves with `Phases`): if you register the main id (for example `GravityMeteorFall`), **your function draws the whole sequence**. Schedule your own `task.delay(phase.At, ...)`. If you don't register it, the placeholder plays a charge-up and then each phase's own id at its `At`. You can also register the per-phase ids `GravityMeteorFall_1`, `GravityMeteorFall_2`, and so on.
- **Mythic forms:** while the Form is active the player has the `BuffEffect` attribute `"<Effect>_Form"` (for example `EclipseTotalEclipse_Form`), plus `BuffTheme` and `FormName`. The aura comes from `CombatFX.WatchBuff`; restyle it there per `FormName` if wanted.

### 3.3 `CombatFX.Kit`: shared building blocks

`Part(props)`, `Tween(inst, t, goal, style?, dir?)`, `Cleanup(inst, after)`, `GroundAt(pos)`, `Ring(center, radius, color, t, transp?)`, `Shockwave(center, radius, color, t, thick?)`, `LightFlash(pos, brightness, range, t, color?)`, `Shake(intensity, t)`, `ThemeBurst(pos, theme, count, size, speed, dir?, spread?)`, `ThemeEmitter(parent, theme, rate, size, speed, spread, life?)`, `ScatterBits(at, theme, count, power, scale?)`, `MakeBit(theme, at, scale)`, `Lightning(from, to, theme, thick?)`, `RiseFromGround(at, theme, height, width, hold)`.

- Poses: `Poses.Named(character, Poses.For(fruitId, role))`. Roles: `Combo`, `Finisher`, `Bolt`, `Beam`, `Burst`, `Nova`, `Dash`, `Buff`, `Sky`, `Push`. You can also add baked clips to `PoseData` (rules in `ANIMATION_PROMPTS.md`: R15, 30 fps, no root motion).
- Sounds: `Sounds.Event(fruitId, "Cast"|"Hit"|"Impact"|"Big"|"Beam"|"Dash"|"Buff"|"Swing", position, volume)`.

### 3.4 `MoveFX.Override(kind, effectId, fn)` and where to put your code

```lua
-- fn(data, theme, isMine)   data = the event table (§4), theme = CombatFX.Theme(data.Theme),
-- isMine = the local player cast it
MoveFX.Override("Summon", "SyrupBeeSwarm", function(data, theme, isMine) ... end)
MoveFX.Override("Zone", "*", fn)   -- default for every zone without its own override
```

- If you override `Summon`, also override `SummonAttack` and `SummonEnd` for the same effect id. Keep your own table keyed by `data.Id`; the placeholder's table is private.
- Structure (already wired): create a Folder `ClientModules/MoveEffects` with one ModuleScript per fruit (`Ember`, `Cosmic`, ...). Each module requires `CombatFX` / `MoveFX` (`script.Parent.Parent.CombatFX`), calls `CombatFX.Register` / `MoveFX.Override` / `MoveFX.StatusLook` at require time and returns `{}`. `MoveFX.Start()` already requires every module in that folder (in a pcall) before listening for events. On disk: `scripts/ClientModules/ClientModules/MoveEffects/<Fruit>.luau`.
- Wrap risky code in `pcall`. MoveFX already pcalls handlers, so an error in one effect never breaks combat.

---

## 4. `MoveFX` server events (Net remote `MoveFX`, args `(kind, data)`, sent to ALL clients)

Every event's `data` has `UserId` (the caster), `Theme` (fruit id) and `Effect` (the move's Effect id), except where noted.

| kind | data fields | when | used by |
|---|---|---|---|
| `Chain` | `Points = {origin, hop1, hop2, ...}` | Chain move resolved, all at once; animate the hops in sequence about 0.07 s apart | Volt Static Chain |
| `Zone` | `Center, Radius, Duration, Follow` (bool: rides on the caster) | zone starts; hits start after the move's `Delay`, tick every `TickEvery` | Frost Frost Floor, Echo Silence Dome, Bramble Thorn Maze, Magma Obsidian Armor aura (`Effect = "MagmaObsidianArmor_Aura"`) |
| `Summon` | `Id, Count, Follow, Positions = {..}, Duration, Reach` | helpers appear (Follow = they stay around the caster) | Syrup Bee Swarm, Prism Mirror Clones, Dune Sand Decoy, Venom Hydra, Tempest Lightning Rod, Gem Royal Guard |
| `SummonAttack` | `Id, Index (which helper), From, Targets = {enemy positions}` | each helper attack tick | same |
| `SummonEnd` | `Id, Positions, Burst` (bool: explodes) | helpers expire | same (Dune decoy explodes) |
| `Mark` | `Origin, Positions = {..}, Delay` | targets marked; the blast follows after `Delay` | Cosmic Constellation |
| `MarkBlast` | `Positions` | each mark explodes | Cosmic Constellation |
| `Linger` | `Origin, Direction (unit), Length, Width, Duration` | a damaging lane left on the ground | Ember Phoenix Rise, Magma Lava Streak |
| `Spread` | `From, To, Kind ("Poison"/"Fire")`; no Theme/Effect | poison or fire jumps to another enemy | Venom Plague Mist |
| `BanishReturn` | `Position` | an enemy pops back out of the void | Rift Pocket Dimension, Dune Sandworm |
| `Shatter` | `Position`; no Theme/Effect | a shatter-marked enemy took the big hit | Frost Glacier Tomb |
| `BuffBurst` | `Center, Radius` | a buff ends with an explosion | Magnet Scrap Shield |
| `Freeze` | `Center, Radius, Seconds, Count` (enemies frozen) | ultimate cast; the caster also gets the cinematic | Cosmic Planet Crash |

---

## 5. Status attributes (read these for looks; never write them)

**On enemy models** (set by EnemyService / CombatMechanics):

| Attribute | Meaning | Placeholder look (MoveFX) |
|---|---|---|
| `Stunned` (+`StunnedUntil`) | can't move or attack | yellow "★ STUNNED ★" badge → make it dizzy stars circling the head |
| `Frozen` (+`FrozenUntil`) | ultimate freeze; the root is anchored | blue tint → ice crystals, time-stop shimmer |
| `Floating` (+`FloatingUntil`) | lifted into the air, crashes down for bonus damage | bubble tint → wrapped in the caster's theme (a bubble for Bubble, void for Rift, gravity rings for Gravity, wind for Tempest) |
| `Banished` (+`BanishedUntil`), `Burrowed` | gone 60 studs underground; can't act or be hit | nothing (it's away). Draw the *exit* on `BanishReturn` |
| `Silenced` (+`SilencedUntil`) | can't attack | purple "SILENCED" → musical notes crossed out, muted sound waves |
| `Taunted` (+`TauntedUntil`) | chasing a decoy | red "!" → angry anime vein mark |
| `MarkedUntil` (server time) | will explode soon | white ◎ → glowing star reticle, star-line links between marks |
| `ShatterUntil`, `ShatterMult`, `ShatterBy` | the next real hit from `ShatterBy` does ×Mult | "CRACKED" → frozen-solid ice block with cracks |
| `Slowed` (existing) | slowed | frosty tint (CombatFX.WatchSlow) |
| `IsBoss` | boss | bosses **resist**: no Float / Banish / Taunt (they get a short stun instead). Stun is ×0.35. One hit can't take more than `BossCap` of their max HP |

Replace a look with `MoveFX.StatusLook("Stunned", function(model, head) ...; return cleanupFn end)`. Names: `Stunned Frozen Floating Silenced Taunted Marked Shatter`.

**On players:**

| Attribute | Meaning | Visual |
|---|---|---|
| `CastLockUntil`, `CastSlot` | casting (can't move or use moves) | the placeholder cast aura shows for F/G locks of 0.6 s or more |
| `CastLockLocal` | client-only instant copy (input feel) | n/a |
| `InvulnUntil` | can't be hurt (mini-ult / ultimate cast) | optional shimmer |
| `ShieldHits`, `ShieldUntil`, `ShieldEffect`, `ShieldTheme` | blocks the next N hits | bubble around the player, pulsing on each blocked hit (`ShieldHits` drops by 1). Make Magnet = orbiting scrap metal, Magma = obsidian plates |
| `UltCharge` (0..1) | ultimate meter (Cosmic only) | drawn on the G button; make it glow and pulse at 1 |
| `BuffUntil`, `BuffMult`, `BuffCdMult`, `BuffEffect`, `BuffTheme`, `FormName` | Mythic Form after F | aura (CombatFX.WatchBuff) |

---

## 6. Ultimate meter, freeze and cinematic

- **Meter:** `UltCharge` gains `+0.008` per basic-attack hit, `+0.02` per skill hit and `+0.003` per zone/summon/burn tick (numbers in `Abilities.UltCharge`). It resets to 0 when cast, when switching fruits, and on a new server session.
- **G (Planet Crash)** works only at 1.0. Cast.Lock is 4 s and the player is invulnerable. Every enemy of the caster within 90 studs is frozen for 4.2 s. Damage lands at **3.6 s** (radius 34, 400 dmg, stun 1.5) and **3.9 s** (radius 48, 80 dmg). Bosses take at most 15% of their max HP per hit.
- **Placeholder cinematic** (in `MoveFX`, `cinematic()`, triggered by the `Freeze` event on the caster's screen): letterbox bars, a tint in the fruit colors, an FOV pull and the move name. Replace it with the real cinematic. **It must end by `Seconds`** and restore the camera, Lighting and GUI exactly.

---

## 7. Every move: data, timing and visual direction

Format: **Key: Name** `EffectId` (Kind). Then the timing and numbers your visual must line up with, then the look. Z/X basics already work with the shared themed effects (`T*`). Ember's Z/X/M1 already have bespoke effects, which are the quality bar to match.

### COMMON (Z X only; no new moves). Sprout, Stone, Breeze
Optional polish only.

### UNCOMMON
**Ember** (fire brawler; orange/red/yellow; bespoke EmberJab/Fireball/Dash already exist as reference)
- **C: Phoenix Rise** `EmberPhoenixRise` (Line)
  - Timing: Cast.Lock 0.35. Lane 45 long × 10 wide; hits at 0.3 s. Leaves a burning lane (Linger 3 s, event `Linger`).
  - Look: a flaming phoenix bursts out of the ground in front of you, wings spread, and swoops low down the lane leaving fire. The lane keeps flickering with flames for 3 s.

**Bubble** (pastel blue/pink bubbles)
- **C: Bubble Trap** `BubbleBubbleTrap` (Projectile ×4 fan, 36°)
  - Timing: speed 70. Enemies hit **Float** 1.4 s up 8 studs, then crash (×2.2).
  - Look: four big wobbling soap bubbles drift out. A hit enemy gets wrapped in a bubble and floats up helplessly, then the bubble POPS with a splash of foam as they drop. Floating status look = the enemy inside a bubble.

**Syrup** (honey gold, bees)
- **C: Bee Swarm** `SyrupBeeSwarm` (Summon, follows you, 5 s)
  - Timing: every 0.5 s stings up to 3 enemies within 24 studs.
  - Look: a buzzing cloud of cartoon bees circles you, with little honey drips. On each `SummonAttack`, a bee darts to each target and leaves a honey splat (they're slowed).

### RARE
**Frost** (ice blue/white)
- **C: Frost Floor** `FrostFrostFloor` (Zone at aim)
  - Timing: radius 14, 4 s. Cast.Lock 0.3.
  - Look: you stomp and a glossy sheet of ice races out across the ground at the aim. Frosty mist hangs over it, and enemies on it skid (slowed).
- **V: Glacier Tomb** `FrostGlacierTomb` (Projectile)
  - Timing: speed 160. Stun 2.5 s + **Shatter** (next real hit ×1.8 within 3 s; event `Shatter`).
  - Look: a jagged ice spear. On hit, the enemy is encased in a big ice block (status `Stunned` + `ShatterUntil`). The next hit makes the block explode into shards (the `Shatter` event).

**Volt** (yellow/electric blue, lightning)
- **C: Static Chain** `VoltStaticChain` (Chain)
  - Timing: first target near the aim, then 4 hops (22 studs each), stun 0.3 per hop.
  - Look: a crackling lightning bolt leaps from your hand to enemy to enemy, with a bright flash and a zap at each one.
- **V: Railgun** `VoltRailgun` (Pierce beam)
  - Timing: 0.4 s charge (Cast.Lock 0.4), then an instant beam 120 long.
  - Look: electric rails form around your arm and charge up with a whine, then a thick blue-white rail beam fires straight through everything. Strong shake for the caster.

**Magnet** (red/blue magnet, metal)
- **C: Magnet Crash** `MagnetMagnetCrash` (Phases at the aim)
  - Timing: phase 1 at 0.15 s pulls everything within 20 to the center. Phase 2 at 0.55 s crashes (radius 8, stun 0.5).
  - Look: a giant horseshoe magnet appears above the aim and yanks enemies together, then they SLAM into each other with a metallic clang and a spark burst.
- **V: Scrap Shield** `MagnetScrapShield` (Buff)
  - Timing: blocks 4 hits for 4 s, then `BuffBurst` (radius 18).
  - Look: nuts, bolts and gears orbit you as a rotating shield and flash when they block a hit. At the end, they fly out in every direction.

### EPIC (OP; V is a ~1 s showpiece)
**Prism** (white/violet/mint crystal light)
- **C: Mirror Clones** `PrismMirrorClones` (Summon ×3 around you, 6 s)
  - Timing: each fires every 0.7 s within 30 studs.
  - Look: three translucent crystal copies of your character (a Highlight / glass clone of the character model is ideal), each shooting a thin light beam on `SummonAttack`. They shatter into glitter on `SummonEnd`.
- **V: Spectrum Cannon** `PrismSpectrumCannon` (Line, 3 waves)
  - Timing: 110 long × 9 wide; waves at 0.3, 0.5, 0.7 s. Cast.Lock 0.9.
  - Look: a huge rainbow beam that sweeps and pulses three times, with prism-split colors and sparkles.

**Echo** (indigo/cyan sound)
- **C: Silence Dome** `EchoSilenceDome` (Zone at aim, radius 18, 4 s)
  - Look: a translucent soundproof dome with equalizer bars around the base. Enemies inside get the `Silenced` look (muted notes).
- **V: Sonic Concert** `EchoSonicConcert` (4 phases at 0.3/0.7/1.1/1.5 s; radii 12/15/18/22)
  - Timing: Cast.Lock 1.
  - Look: giant speakers rise out of the ground around the aim and drop the bass four times. Each beat is a bigger ring-shaped shockwave and the camera pulses. The last beat is a huge boom.

**Rift** (deep purple/magenta void)
- **C: Rift Drop** `RiftRiftDrop` (GroundAoE)
  - Timing: radius 13. Float 0.7 s up 16 studs, then crash ×3.
  - Look: a portal opens under the enemies and they fall in. A second portal opens in the sky and drops them back down hard.
- **V: Pocket Dimension** `RiftPocketDimension` (GroundAoE)
  - Timing: radius 15. **Banish** 2 s, return ×4 damage (`BanishReturn` event). Cast.Lock 0.8.
  - Look: space tears open and swallows the enemies into a starry void pocket that hangs in the air for 2 s. It then spits them back out with a burst.

**Bramble** (dark green/purple thorns; Zone 1 boss fruit)
- **C: Thorn Maze** `BrambleThornMaze` (Zone, radius 16, 4 s, roots)
  - Look: a ring of thorny walls springs up and keeps scratching whatever is inside.
- **V: Wake the Forest** `BrambleWakeTheForest` (GroundAoE)
  - Timing: 0.7 s delay, radius 16, big knockback + stun 0.8. Cast.Lock 0.8.
  - Look: a giant treant arm bursts out of the ground and smashes down.

**Dune** (sand gold; Zone 2 boss fruit)
- **C: Sand Decoy** `DuneSandDecoy` (Summon at aim, 4 s; Taunt; explodes with EndBurst radius 14)
  - Look: a sand statue of your character waves at enemies. They run at it (`Taunted` "!" look), then it bursts into a sand explosion.
- **V: Sandworm** `DuneSandworm` (Line 70 × 12)
  - Timing: 0.5 s delay. **Banish** 1.2 s, return ×2.5. Cast.Lock 0.8.
  - Look: a giant sandworm erupts down the lane, swallows everything in its path, dives, then spits them out.

**Venom** (toxic green/dark purple; Zone 3 boss fruit)
- **C: Plague Mist** `VenomPlagueMist` (GroundAoE, radius 14)
  - Timing: poison 6 s that **spreads** to 2 more enemies within 16 (`Spread` events).
  - Look: a bubbling green cloud. A glowing green blob jumps between enemies on each spread.
- **V: Hydra** `VenomHydra` (Summon at aim, 6 s)
  - Timing: bites 3 enemies within 26 every 0.6 s. Cast.Lock 0.7.
  - Look: a three-headed serpent rises from a poison pool. Each head lunges and bites on `SummonAttack` (use `Index`/`Targets`).

### LEGENDARY (F = mini-ultimate: invulnerable cast, 40 s cooldown)
**Gravity** (dark purple/violet, rings, floating rocks)
- **C: Zero-G** `GravityZeroG` (SelfAoE, radius 24)
  - Timing: Float 2.5 s up 12, then crash ×3.
  - Look: gravity rings ripple out, enemies and rocks float in slow motion, then everything drops.
- **V: Gravity Flip** `GravityGravityFlip` (GroundAoE, radius 14)
  - Timing: Float 0.6 s up 20, then crash ×3.5.
  - Look: the ground at the aim flips; enemies get flung straight up, then slammed down.
- **F: Meteor Fall** `GravityMeteorFall`
  - Timing: Lock 1.8. Phases at 1.4 s (radius 26, stun 1) and 1.7 s (radius 34).
  - Look: you raise your arms and a huge flaming meteor is ripped out of the sky. It crashes on the aim with a crater and a dust ring.

**Tempest** (storm grey/teal, lightning)
- **C: Lightning Rod** `TempestLightningRod` (Summon at aim, 6 s)
  - Timing: zaps 2 enemies within 22 every 0.6 s.
  - Look: a metal rod spikes into the ground with a storm cloud above it, and lightning arcs to enemies.
- **V: Storm Dash** `TempestStormDash` (Dash 42, stun 0.4)
  - Look: you become a streak of storm cloud and lightning.
- **F: Eye of the Hurricane** `TempestEyeOfTheHurricane`
  - Timing: Lock 1.9. Phase 0.2 s lifts everything within 30 (Float 1.4). Phase 1.6 s thunder strike (150 dmg).
  - Look: a huge hurricane forms around you and lifts enemies into the swirl, then a massive lightning strike brings it all down.

**Aurora** (mint/lavender light; Zone 4 boss fruit)
- **C: Ribbon Bind** `AuroraRibbonBind` (Projectile ×3, roots 2.5 s)
  - Look: three flowing light ribbons that wrap enemies in place.
- **V: Light Dash** `AuroraLightDash` (Dash 42, slows)
  - Look: you become a ribbon of aurora light.
- **F: Borealis** `AuroraBorealis`
  - Timing: Lock 1.8. 4 phases at 0.6/0.9/1.2/1.5 s, radius 26; the last one stuns.
  - Look: the sky darkens, curtains of aurora descend over the aim, and beams of light rain down in four pulses.

**Magma** (lava orange/black; Zone 5 boss fruit)
- **C: Obsidian Armor** `MagmaObsidianArmor` (Buff 6 s)
  - Timing: Shield 5 hits + burning Aura radius 10 (Zone event `MagmaObsidianArmor_Aura`).
  - Look: black obsidian plates with glowing lava cracks cover you, and heat shimmers around you.
- **V: Lava Streak** `MagmaLavaStreak` (Dash 42 + Linger lane 3 s, width 8)
  - Look: you surf a wave of lava that leaves a burning streak behind.
- **F: Volcano Birth** `MagmaVolcanoBirth`
  - Timing: Lock 2. Phases at 0.9 s (radius 18, knockback), then 1.2/1.5/1.8 s (radius 30, burns).
  - Look: a volcano rises out of the ground at the aim, erupts, and rains lava bombs.

### MYTHIC (bigger F, 45 s cooldown, then **Form** 8 s: ×1.3 damage, ×0.7 cooldowns)
**Eclipse** (sun gold / moon navy)
- **C: Eclipse Blades** `EclipseEclipseBlades` (Pierce ×2)
  - Look: a sun blade and a moon blade fly out side by side and pierce through everything.
- **V: Moonfall** `EclipseMoonfall` (GroundAoE)
  - Timing: 0.6 s delay, radius 18. Cast.Lock 0.5.
  - Look: a moon crashes down on the aim.
- **F: Total Eclipse** `EclipseTotalEclipse`
  - Timing: Lock 2.2. Phase 1.0 s pulls within 34. Phase 2.0 s explodes within 36 (220 dmg).
  - Look: the sun and moon collide above you, the world goes dark (local Lighting dim, restored after), then everything explodes. After that comes **Eclipse Form**: a sun-and-moon halo with a gold/navy aura.

**Gem / Royal** (pink/cyan/gold jewels; Zone 6 boss fruit)
- **C: Royal Guard** `GemRoyalGuard` (Summon ×2 around you, 8 s)
  - Look: two gem knights with crystal swords; they slash on `SummonAttack`.
- **V: Treasury Rain** `GemTreasuryRain` (GroundAoE, 4 waves, Sky)
  - Look: giant gems rain down on the aim.
- **F: Crown Judgment** `GemCrownJudgment`
  - Timing: Lock 2.2. Phase 0.8 s cages everything (stun 1.3). Phase 2.0 s (230 dmg).
  - Look: a giant crown descends, gem cages trap the enemies, then it all shatters. Then **Radiant Form**: a floating crown and a sparkle aura.

**Thunderbird** (sky blue/gold, feathers, lightning; Zone 7 boss fruit)
- **C: Feather Storm** `ThunderbirdFeatherStorm` (SelfAoE, 3 waves)
  - Look: razor feathers spiral outward.
- **V: Thunderclap** `ThunderbirdThunderclap` (SelfAoE, radius 22, stun 0.8)
  - Look: you clap your wings and a thunder shockwave bursts out.
- **F: Thunderbird Descent** `ThunderbirdThunderbirdDescent`
  - Timing: Lock 2.1. Phase 1.6 s (240 dmg, radius 26). Phase 1.9 s (radius 34).
  - Look: a giant spectral thunderbird forms around you, soars up and dive-bombs the aim. Then **Storm Form**: lightning wings and a crackling aura.

### SECRET: Cosmic (purple/white stars, space)
- **C: Black Hole** `CosmicBlackHole` (GroundAoE, 3 waves, strong Pull)
  - Look: a black hole with a glowing accretion ring sucks everything in and crushes it.
- **V: Wormhole** `CosmicWormhole` (Dash 55)
  - Look: you step into a wormhole and out the other end, tearing space along the path.
- **F: Constellation** `CosmicConstellation` (Mark up to 8 within 40)
  - Timing: blast 1 s later (`Mark` / `MarkBlast`), splash 10. Cast.Lock 0.8.
  - Look: star points appear on each enemy, glowing lines link them into a constellation, then every star goes nova.
- **G: Planet Crash** `CosmicPlanetCrash` (**ULTIMATE**, see §6)
  - Timing: 0–3.6 s, asteroids gather above you and fuse into a whole planet (rings, glowing cracks). You throw it at the aim. At 3.6 s it impacts (huge white flash, crater, shockwave, camera shake). At 3.9 s the debris ring blasts out.
  - Look: the camera pulls back and up to show the planet, then drops into the impact. Frozen enemies show a time-stop look.

---

## 8. Testing (Studio)

1. **Use a temp DataStore:** in `ReplicatedStorage.Shared.Config.GameSettings`, set `DataStoreName = "PlayerData_movetest"`. **Restore `"PlayerData_v1"` when done.**
2. Play. In the server command bar, set the fruit and the meter:
   ```lua
   local p = game.Players:GetPlayers()[1]
   p:SetAttribute("EquippedFruit", "Cosmic")
   p:SetAttribute("UltCharge", 1)
   ```
   Changing the fruit resets UltCharge, so set the meter after the fruit.
3. Walk into Zone 1 (Verdant Meadows, around `419, 55, 529`) for enemies, then press the move keys.
4. Cooldowns are per **key** (not per fruit). After swapping fruits, wait out the old cooldown.
5. Check:
   - no errors in Output
   - effects line up with the hit timing (damage numbers)
   - everything cleans up (`workspace.LocalFX` returns to empty)
   - camera, Lighting and GUI restore after the ultimate
   - it still looks fine on a phone-size viewport

## 9. Acceptance checklist per move
- [ ] Registered effect id matches §7 exactly. The placeholder no longer shows.
- [ ] Impact visuals land on the same frame as the server's damage (Delay / phase At).
- [ ] The caster isn't asked to stand still longer than Cast.Lock.
- [ ] Other players see it too (it runs from AbilityFX / MoveFX; nothing depends on `IsLocal` except screen effects).
- [ ] Within the part/emitter budget. Everything is destroyed afterwards.
- [ ] Reads clearly from a distance on mobile. The theme colors match `CombatFX` THEMES.
