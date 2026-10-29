# VFX Production Overview: Grow a Fruit for Power

**Owner of this doc:** Claude Code (combat programmer / technical director).
**Audience:** Codex (animation + VFX developer) and the project owner (art director / reviewer).
**Last verified against the project:** 2026-10-28, Studio place `grow a fruit` (placeId 120415389439375) + `scripts/` mirror.

Facts in this doc are tagged by status:

- **[VERIFIED]** read in the code or observed in a Studio playtest on 2026-10-28.
- **[PROPOSED]** a recommendation that doesn't exist yet. Codex builds it, or Claude integrates it on request.

Never treat a [PROPOSED] name as if it already exists.

---

## 1. The game in one paragraph

A colorful, bouncy, anime-flavored Roblox fighting simulator for kids and teens. You grow fruit trees in your garden, eat a fruit to gain its power, and fight personal PvE enemies and zone bosses across 8 biome zones (meadow → desert → swamp → tundra → volcano → crystal caves → sky islands → space). There are 23 fruits in 7 rarities, and each fruit is a combat kit. The UI is a "garden bed" look (dirt panels, grass trim, vines; FredokaOne font only). The world is stylized low-poly with bright saturated colors. Players mostly fight in third person from 15–30 studs away, often on phones.

---

## 2. Ownership

| Area | Owner | Notes |
|---|---|---|
| Ability data (numbers, timings, Kinds, Effect ids) | **Claude** | `ReplicatedStorage.Shared.Config.Abilities` |
| Damage, hitboxes, targeting, cooldowns, cast locks, statuses, ultimate meter, server events | **Claude** | `CombatService`, `CombatMechanics`, `EnemyService` |
| Input, move bar, cooldown UI, walk-speed lock | **Claude** | `CombatController`, `SprintController` |
| Effect dispatch core (`CombatFX.Play`, fallback, `Register`; `MoveFX` dispatch, `Override`, loader) | **Claude** | Codex may *call* these. Changes go through Claude |
| Character animations (new clips, baked pose data) | **Codex** | via the Blender → FBX → converter pipeline (§6) or hand-keyed `Poses.Play` frames |
| Effect visuals: meshes, particles, beams, trails, shockwaves, debris, decals, lighting, camera moments | **Codex** | |
| Reusable VFX library modules (client) | **Codex** | spec in §4 |
| Per-move effect modules (`ClientModules/MoveEffects/<Fruit>`) | **Codex** | |
| Authored VFX assets in Studio (template folders, uploaded meshes/textures) | **Codex** | listed in the asset manifest (`04_ASSET_AND_INTEGRATION_MANIFEST.md`) |
| Final integration, review of anything that touches gameplay files | **Claude** | |
| Art direction approval | **Project owner** | |

**Hard rules for Codex:**

1. Don't change gameplay numbers, hit logic, cooldowns or server code.
2. If a visual needs a timing change, write it in the manifest's "Requests to Claude" section.
3. Visual code is client-only. No server Scripts and no RemoteEvents.

---

## 3. Verified architecture (how a move becomes pixels)

### 3.1 Runtime facts [VERIFIED]

- **Rig:** R15 (`Humanoid.RigType = R15`) with **AnimationConstraints for joints (15), not Motor6Ds**. An `Animator` is present.
- **Grip attachments:** `RightGripAttachment`, `LeftGripAttachment` and `RootAttachment` exist. There is no StarterCharacter, so players wear their own avatars.
- **StreamingEnabled = true.** Never assume a far part exists on a client.
- **Camera:** default `Custom`, FOV 70.
  - `SprintController` tweens FOV to 78 while sprinting and back to 70.
  - `CameraLockController` has an optional over-shoulder lock on Ctrl.
- **Lighting post FX already in place:** `Bloom`, `SunRays`, `Atmosphere`, `DepthOfField`, `Sky`. Neon parts glow through the existing Bloom.
- **Existing VFX assets: none authored.**
  - `ReplicatedStorage` holds 0 ParticleEmitters and 0 Animation objects.
  - Every current effect is built in code from primitives (Parts, SpecialMesh, built-in particle textures `rbxasset://textures/particles/sparkles_main.dds`, `smoke_main.dds`, `fire_main.dds`).
  - `ReplicatedStorage.Assets` holds only `FruitModels`, `EnemyModels` and `Icons`.
- **Animations are not Roblox AnimationTracks.** They are procedural/baked keyframes played by `ClientModules.Poses`, which overrides joint Transforms each frame (works with Motor6D or AnimationConstraint). Baked clips live in `ClientModules.PoseData`, which is **generated** by `tools/fbx2poses.py`. No animation asset uploads are needed.
- **Sounds:** `ClientModules.Sounds` already has a table of Roblox sound asset ids (`IDS`) and per-fruit event sets.
  - Call it with `Sounds.Event(fruitId, "Swing"|"Hit"|"Cast"|"Impact"|"Beam"|"Dash"|"Big"|"Buff", position, volume)`.
  - Ember maps `Cast = Fire`, `Impact = FireBlast`, `Dash = Flame`, `Big = FireBlast`.
  - There are **no move-specific sounds**. Any new sound needs a real, verified asset id.

### 3.2 Flow of one cast [VERIFIED]

```
Player presses key
  └─ CombatController.use(slot)                 (Controllers/CombatController.luau)
       - checks cooldown / CastLockLocal / UltCharge (G)
       - sets CastLockLocal (client-only attribute) if ability.Cast.Lock
       - CombatFX.Play(ability, origin, target, primary, secondary, isLocal=true, character)   ← CASTER SEES IT INSTANTLY
       - Net.Send("UseAbility", slot, x, y, z)
Server CombatService.onUseAbility                (Services/CombatService.luau)
       - re-validates, sets CastLockUntil / InvulnUntil / UltCharge, Freeze, Form
       - Net.Fire("AbilityFX", every OTHER player, userId, fruitId, slot, origin, target)
             └─ their CombatController → CombatFX.Play(..., isLocal=false, casterCharacter) ← OTHERS SEE IT
       - resolve(): timers, hit tests, damage → enemy attributes (Stunned, Floating, …)
       - CombatMechanics fires Net "MoveFX"(kind, data) to ALL clients for server-decided visuals
             └─ ClientModules.MoveFX dispatch → MoveFX.Override(kind, effectId) or placeholder
```

- `origin` on the caster = `root.Position + (0, 1.2, 0)`. On other clients it's the **server's** `root.Position` (no +1.2).
- `target` = the aim point, clamped to the ability's `Range` (or `Radius`).
- Damage numbers come from the server (`DamageNumber` event), so they appear about one round trip after the caster's local visual. Visual impacts should **cover a window** rather than a single frame (§5.4).

### 3.3 Existing extension points [VERIFIED]

| API | File | Use |
|---|---|---|
| `CombatFX.Register(effectId, fn(ctx))` | `ClientModules/CombatFX.luau` | per-cast visual. Overrides the placeholder |
| `CombatFX.Has(effectId)` | same | check |
| `CombatFX.Theme(fruitId)` | same | palette `{A, B, C, Light, Tex, Bit, Lightning}` |
| `CombatFX.Kit.*` | same | Part, Tween, Cleanup, GroundAt, Ring, Shockwave, LightFlash, Shake, ThemeBurst, ThemeEmitter, ScatterBits, MakeBit, Lightning, RiseFromGround |
| `CombatFX.Folder()` | same | `workspace.LocalFX`, parent for all effect instances |
| `MoveFX.Override(kind, effectId \| "*", fn(data, theme, isMine))` | `ClientModules/MoveFX.luau` | server-driven visuals (Zone, Summon, Chain, Linger, …) |
| `MoveFX.StatusLook(name, fn(model, head) -> cleanup)` | same | enemy status looks |
| `MoveEffects` loader | same, `MoveFX.Start()` | requires every ModuleScript in `ClientModules/MoveEffects/` (pcall) at client start |
| `Poses.Named(character, name)`, `Poses.Play(character, frames, length, opts)`, `Poses.For(fruitId, role)` | `ClientModules/Poses.luau` | character animation |
| `Sounds.Event(...)`, `Sounds.Play(name, at, volume, pitch)` | `ClientModules/Sounds.luau` | sound |

Ember's bespoke effects in `CombatFX.luau` (`effects.EmberJab`, `EmberFireball`, `EmberDash`) are the current **quality floor** and the fire style reference. They use local helpers (`fireEmitter`, `fireBurst`, `scorch`, `lightFlash`, `shockwave`, the `FIRE_*` colors) that are **not** exported through `Kit` yet.

---

## 4. Reusable VFX architecture [PROPOSED; Codex builds it, Claude reviews]

Goal: every move is unique, but built from a shared toolbox, so 46+ effects stay consistent, performant and cheap to make.

### 4.1 Module layout (client, under `StarterPlayerScripts/ClientModules/`)

```
ClientModules/
  CombatFX            [exists] dispatch + generic T* looks + Kit
  MoveFX              [exists] server-event dispatch + statuses + loader
  Poses / PoseData    [exist]  animation player + generated clips
  VFX/                [PROPOSED] Codex's shared library (ModuleScripts)
    VFXCore           spawn / pool / cleanup / quality tier / distance LOD / timeline runner
    VFXCamera         the ONE owner of camera FX: shake, FOV punch, short focus moves; settings-aware
    VFXParts          shockwave rings, energy orbs, beams, ribbons/trails, ground decals, debris, light flashes
    VFXEmitters       ParticleEmitter presets per element (fire, ice, spark, void, ...) built from templates
    VFXAssets         lookup of authored templates in ReplicatedStorage.Assets.VFX (clone + pool)
  MoveEffects/        [loader exists, folder does not] one ModuleScript per fruit: Ember, Cosmic, ...
  PoseDataVFX         [PROPOSED] generated clips for new moves (see §6.2)
ReplicatedStorage.Assets.VFX/   [PROPOSED] authored templates: <Fruit>/<EffectId>/... (meshes, emitters, beams)
```

### 4.2 Shared interfaces [PROPOSED]

```lua
-- VFXCore
VFXCore.Quality()                 -- "High" | "Medium" | "Low" (from SavedQualityLevel + a future settings toggle)
VFXCore.Budget(kind)              -- particle/part caps for this tier (kind = "Basic"|"Signature"|"MiniUlt"|"Ultimate")
VFXCore.Spawn(template, cframe, lifetime) -> Instance    -- pooled clone, auto-returns after lifetime
VFXCore.Timeline(ctx, steps)      -- run { {At=0, Do=fn}, {At=0.3, Do=fn}, ... } from ONE start clock (deterministic, cancels if character dies)
VFXCore.IsNear(position, studs)   -- distance check vs local camera for LOD (skip/simplify far effects)
VFXCore.Track(instance)           -- register for guaranteed cleanup on caster death / leave / effect cancel

-- VFXCamera  (local player only; never on others' casts)
VFXCamera.Shake(strength, seconds)           -- respects the "reduced camera" setting
VFXCamera.Punch(fovDelta, inTime, outTime)   -- ADDITIVE on top of the base FOV; SprintController must read VFXCamera's offset (Claude integrates)
VFXCamera.Flash(color, alpha, seconds)       -- capped alpha (≤ 0.35), no strobing; disabled by the reduced-flash setting

-- VFXParts (all return instances already tracked + tweened)
VFXParts.Shockwave(center, radius, color, seconds, opts)
VFXParts.GroundDecal(center, size, textureOrColor, seconds)   -- scorch / crack / frost marks on the floor
VFXParts.Ribbon(attachmentA, attachmentB, colorSeq, lifetime) -- trails for swooping meshes
VFXParts.Beam(fromPos, toPos, width, colorSeq, seconds)
VFXParts.Debris(at, material, count, power)
VFXParts.Light(at, color, brightness, range, seconds)
```

### 4.3 Rules the architecture must enforce

- **Client-only, cosmetic.** No effect may change collisions, physics or gameplay. All parts must be `Anchored`, `CanCollide=false`, `CanQuery=false`, `CanTouch=false`, parented under `CombatFX.Folder()`.
- **Deterministic timing.** Schedule every step from one `os.clock()` start (`VFXCore.Timeline`), not chained `task.wait`s that drift.
- **Cleanup guarantee.**
  - Everything is destroyed or returned to the pool by its lifetime, even if the caster dies or leaves mid-move.
  - `workspace.LocalFX` must go back to empty after any test.
- **Pooling** for anything spawned often (rings, orbs, debris chunks, emitter templates). Pre-warm small pools on first use, not at startup.
- **Quality tiers:**

  | Tier | Effects |
  |---|---|
  | High | full |
  | Medium | ~60% particles, fewer debris, no extra lights |
  | Low | (phones / `SavedQualityLevel` ≤ 3) core silhouette only: the main mesh + one ring + one emitter, no PointLights beyond 1, no screen effects |

- **Distance LOD.** Other players' casts beyond ~120 studs drop to Low; beyond ~250 studs skip everything except Ultimates.
- **Concurrency.** Up to 8 players can each fire effects at the same time. Never use global singletons that break when two Phoenix Rises overlap: all state is per-cast.
- **Camera only for the caster** (`ctx.IsLocal` / `isMine`), and only through `VFXCamera`.
- **Accessibility.**
  - No full-screen flashes over 0.35 alpha, nothing that flickers above about 3 Hz, and shake is capped.
  - Two settings to wire later (Claude adds the toggles): **Reduce camera motion** and **Reduce flashes**.

### 4.4 Budgets (High tier; Medium/Low scale down) [PROPOSED]

| Tier | Live parts | Active emitters | Lights | Screen FX | Max visual lifetime |
|---|---|---|---|---|---|
| Basic (M1/Z/X) | ≤ 15 | ≤ 2 | ≤ 1 | shake ≤ 1 | ≤ 1.0 s |
| Signature (C/V) | ≤ 40 | ≤ 4 | ≤ 2 | small shake, no FOV | move duration + 0.5 s |
| MiniUlt (F) | ≤ 80 | ≤ 6 | ≤ 3 | shake + FOV punch ≤ +8 | ≤ 3 s |
| Ultimate (G) | ≤ 150 | ≤ 10 | ≤ 4 | full cinematic | 4.2 s (must end with the freeze) |

---

## 5. Art direction and quality bar

### 5.1 The standard

We want **spectacular, anime-inspired, readable** abilities: moves people stop to watch, while still feeling like a stylized Roblox game.

| Principle | What it means here |
|---|---|
| **Anticipation → action → impact → aftermath** | Every move has a clear wind-up the eye can catch, a fast release, a punchy impact frame (flash + ring + debris), then a slower satisfying fade |
| **Silhouette first** | One bold, recognizable shape per move (a phoenix, a planet, a crown, a sandworm). Particles support the shape; they never replace it |
| **Stylized, not realistic** | Neon, SmoothPlastic, Glass, ForceField and cel-like gradients. Chunky low-poly custom meshes. Avoid photoreal smoke and textures |
| **Scale ladder** | Basic = crisp and small. Signature = memorable shape. MiniUlt = arena-sized, a short camera moment. Ultimate = full cinematic (letterbox, sky change, time-stop) |
| **Restraint** | Fewer, bigger, better-timed elements beat particle spam. Leave space so enemies and telegraphs stay readable |
| **Gameplay truth** | The visual footprint matches the hitbox (lane width, radius, duration). Players learn ranges from the effects |
| **Family resemblance** | All of a fruit's moves share palette, materials and a motif (Ember = feathers of flame + embers + scorch marks). Each move still has its own hero shape |

### 5.2 Fruit visual identities

Colors come from `CombatFX` THEMES [VERIFIED]. Motifs are [PROPOSED] art direction.

| Fruit | Palette (A / B / C) | Motif / materials |
|---|---|---|
| Sprout | 5DBB4A / 3E9E22 / FF8AD8 | vines, leaves, pink blossoms |
| Stone | 8D8A85 / 6E9E4F / C9B79C | chunky slate boulders, mossy cracks |
| Breeze | DDF3F7 / 8FD3E0 / FFFFFF | swirling wind ribbons, cloud puffs |
| Ember | Ember uses fire colors: FFE066 / FF7A1A / E8352B / dark 3A1A10 | fire feathers, embers, scorch decals, heat shimmer |
| Bubble | 7FD6FF / FF8AD8 / E6C9FF | glossy soap bubbles, foam, rainbow sheen |
| Syrup | F2A922 / B8640F / FFE066 | honey drips, bees, hexagon combs |
| Frost | BFEFFF / 4FA8E0 / FFFFFF | faceted ice, frost decals, snowflakes |
| Volt | FFE53B / 2F7DFF / FFFFFF | zig-zag lightning, sparks, rails |
| Magnet | E8352B / 2F6BFF / D7DEE8 | horseshoe magnets, scrap metal, field lines |
| Prism | E6F7FF / C77DFF / 7FFFE0 | crystal shards, rainbow refraction |
| Echo | 4A5BD9 / 5FD0F5 / FFFFFF | sound rings, equalizer bars, speakers |
| Rift | 3A1A66 / C35BFF / FF4FD8 | portals, starry void tears |
| Gravity | 2A1145 / 9B6BFF / 6E6A80 | orbit rings, floating rocks, meteors |
| Tempest | D7DEE8 / 2BB3B1 / FFE53B | storm clouds, funnels, lightning |
| Eclipse | FFC93C / 1B2A6B / FFFFFF | sun disc + crescent moon, corona |
| Bramble | 2E6B2A / 8C3FA6 / C7F27A | thorn vines, treant wood, purple blooms |
| Dune | E8C47A / B5833A / FFF1C9 | sand waves, dunes, sandworm |
| Venom | 6BD13A / 3A1F4F / C8FF5A | toxic slime, bubbles, serpents |
| Aurora | 7FFFD4 / B98CFF / E6FFFF | flowing light ribbons, curtains |
| Magma | FF4A1A / 2A1A1A / FFD34D | obsidian plates, lava cracks, volcano |
| Gem (Royal) | FF4FD8 / 5BE3FF / FFE066 | cut gems, crowns, knights |
| Thunderbird | 3FC8FF / FFD34D / FFFFFF | feathers, wings, thunder |
| Cosmic | 8C5CFF / 1A0B3D / FFFFFF | stars, nebula, constellations, planets |

### 5.3 Animation style [VERIFIED rules from `ANIMATION_PROMPTS.md`]

- R15, 30 fps authoring, **no root motion** (HumanoidRootPart never moves; lunges use LowerTorso).
- Snappy and exaggerated: strong anticipation, a 1–2 frame impact hold, overshoot and follow-through.
- Attacks start and end in the neutral fighting stance.
- Fighting styles per fruit [VERIFIED, `Poses.luau`]:

  | Style | Fruits |
  |---|---|
  | Brawler | Ember, Magma, Stone, Gravity, Magnet |
  | Kicker | Breeze, Volt, Tempest, Thunderbird |
  | Mage | Prism, Gem, Echo, Rift, Cosmic, Aurora, Eclipse |
  | Nature | Sprout, Bramble, Venom, Syrup, Bubble, Frost, Dune |

- Existing baked clips (usable today): `Brawler_JabR/JabL/PalmThrust`, `Kicker_KickR/KickL/SpinKick`, `Mage_CastR/CastL/CastTwo`, `Nature_SweepR/SweepL`, `Skill_Throw/Dash/GroundSlam/Eruption/CastUp/CastDown/Spin/Stomp/Leap/Glide`, `Hover_Loop`, `Absorb`, `NPC_Idle/Talk`, `Victory`. Play them via the pose names in `Poses.BAKED_FOR` (e.g. `Poses.Named(char, "GroundSlam")`).

### 5.4 Timing sync rules

- Your visual's **impact moment must match the data**: `Delay`, a phase's `At`, `Duration`, `TickEvery`. The server applies damage at those times after it receives the cast.
- The caster's visual is about half a round trip *ahead* of server damage, and other players' visuals are about half a round trip *behind* the caster. Design impacts as **sweeps/windows of ≥ 0.2 s** so hits always land "inside" the visual.
- Never require the caster to stand still longer than `Cast.Lock` (walk speed is 0 only during the lock).

---

## 6. Tool workflow

Codex must **verify** each tool before relying on it. If a tool is missing, use the Roblox-native fallback, and say so in the manifest.

| Environment | Use it for | Verify first | Fallback if unavailable |
|---|---|---|---|
| **Roblox Studio (MCP)** | **Final authority.** Build and inspect effects, run playtests, read Output, measure part counts, screenshots, mobile emulation | `list_roblox_studios` returns the place. Call it every session, because ids change when Studio restarts | none. Studio is required |
| **Blender (MCP)** | custom meshes (phoenix, planet, crown, sandworm...), mesh UV/vertex colors, R15 character animation clips | the Blender MCP responds; R15 rig available (`tools/r15_rest.json` holds the rest pose the converter expects) | **meshes:** Studio `generate_mesh` (AI mesh) or primitive/union compositions. **animation:** hand-keyed `Poses.Play` keyframes in Lua |
| **VFX editor (MCP)** | previewing and authoring emitter / beam / flipbook looks | that it exists, and that its output can become **Roblox instances** (ParticleEmitter / Beam / Trail properties, or a PNG flipbook you can upload) | author emitters directly in Studio; preview in a playtest |

### 6.1 Mesh / texture path

1. Model in Blender: low-poly (Signature ≤ 2–4k tris, Ultimate hero ≤ 10k), clean normals, vertex colors or one small texture.
2. Export FBX/OBJ and import to Studio (Studio MCP / 3D importer).
3. Set the MeshPart to `Anchored`, `CanCollide=false`, `CanQuery=false`, `CanTouch=false`, `CastShadow=false`.
4. Store the template under `ReplicatedStorage.Assets.VFX/<Fruit>/<EffectId>/`.
5. Record the real asset id / instance path in the manifest. **Never write an asset id you didn't get from an actual upload or import result.**

### 6.2 Animation path [VERIFIED tool, PROPOSED integration]

1. Animate an R15 armature in Blender using the rules in `ANIMATION_PROMPTS.md` (no root motion, neutral start/end).
2. Export binary FBX, armature only, named like `Ember_PhoenixRise.fbx`.
3. Convert:
   ```
   python -I tools/fbx2poses.py <fbx_dir> <manifest.json> tools/r15_rest.json <out.luau>
   ```
   - The manifest is a list of `{name, duration_seconds, loop, impact_seconds}`. Add `--check` for a dry run.
   - **WARNING:** the converter writes a *complete* module. The 26 original source FBXs are **not** in the repo, so **do not overwrite `PoseData.luau`**.
   - Write to `scripts/ClientModules/ClientModules/PoseDataVFX.luau` instead.
4. Integration is done by **Claude**: `Poses.luau` will also load `PoseDataVFX` into `Poses.Library`. Until then, Codex can play the clip directly with `Poses.Play(character, clip.Frames, clip.Length, { Baked = true })`.
5. **Fallback without Blender:** hand-key a short pose list `{ {T=0, J={...}}, ... }` and play it with `Poses.Play`. `Poses.luau` contains many hand-made examples.

### 6.3 What "done" means

- An effect is done only when it **runs in a Studio playtest** with 0 Output errors, matches its brief, passes the testing protocol (§7.3), and is listed in the manifest.
- Screenshots or a short description of what was observed go in the manifest.
- Never report an effect as finished from code alone.

---

## 7. Production process

### 7.1 Phases

1. **Pilot:** `EmberPhoenixRise` (Ember C). Brief: `03_PILOT_EMBER_PHOENIX_RISE.md`. The pilot also delivers the first version of the shared VFX library (§4) and proves every pipeline step: Blender mesh → Studio, new pose clip, `CombatFX.Register`, `MoveFX.Override`, pooling/cleanup, quality tiers, camera policy, the manifest.
2. **Review gate:** the owner reviews the pilot in Studio. Revisions happen until it's approved. The library API is frozen (additive changes only).
3. **Production waves** [PROPOSED order, by how many players see the move]:

   | Wave | Moves |
   |---|---|
   | A | Uncommon/Rare signatures (Bubble C, Syrup C, Frost C/V, Volt C/V, Magnet C/V) + all `MoveFX` event looks + status looks |
   | B | Epic signatures (Prism, Echo, Rift, Bramble, Dune, Venom C/V) |
   | C | Legendary C/V + mini-ults F (Gravity, Tempest, Aurora, Magma) |
   | D | Mythic C/V/F + the 3 Forms (Eclipse, Gem, Thunderbird) |
   | E | Cosmic C/V/F + **Planet Crash ultimate** cinematic |
   | F | Basic Z/X/M1 upgrades per fruit (the themed generic T* effects already work) |

   Claude writes a detailed brief per move (in the pilot's format) right before each wave, and verifies the code facts at that time.

4. **Per-move loop:** read the brief → build in Studio → playtest → fix errors → measure budget → optimize → screenshots → update manifest → hand to the owner for review.

### 7.2 Integration handshake

- Codex delivers only into its own files: `ClientModules/VFX/*`, `ClientModules/MoveEffects/*`, `ReplicatedStorage.Assets.VFX/*`, `PoseDataVFX`.
- Each effect registers itself with `CombatFX.Register` / `MoveFX.Override`. **No gameplay file needs to change for a new effect to appear.**
- Anything that does need a core change (exporting a helper, SprintController FOV integration, loading `PoseDataVFX`, a new data field) goes in the manifest's **Requests to Claude**. Claude implements and confirms.

### 7.3 Testing protocol (every move)

Studio setup [VERIFIED procedure]:

1. Set `GameSettings.DataStoreName = "PlayerData_movetest"`. **Restore `"PlayerData_v1"` afterwards.**
2. Start Play.
3. In the server command bar run `game.Players:GetPlayers()[1]:SetAttribute("EquippedFruit", "<Fruit>")`. For Cosmic G also set `UltCharge` to 1 **after** setting the fruit (switching fruits resets it).
4. Go to Zone 1 (Verdant Meadows, about `419, 55, 529`) for enemies, or fire from the client with `ReplicatedStorage.Shared.Remotes.UseAbility:FireServer(slot, x, y, z)`.

Note: cooldowns are per key, not per fruit.

Checks:

- [ ] 0 errors/warnings from your modules in Output.
- [ ] Impact visuals overlap the server damage timing (watch damage numbers).
- [ ] Footprint matches the hitbox (lane length/width, radius, duration).
- [ ] **Camera angles:** front, side, top-down, behind the caster, and from an enemy's point of view. Also with camera lock (Ctrl) on.
- [ ] **Repeat:** cast 10× back to back (as cooldown allows). No growth in `workspace.LocalFX` child count after effects end; no pool leaks.
- [ ] **Concurrency:** two casts overlapping (call `CombatFX.Play` twice locally with offset origins to simulate two players). Nothing cross-talks.
- [ ] **Other players' view:** the effect plays from `AbilityFX` (`isLocal=false`). It works with the server origin (no +1.2) and never moves the local camera.
- [ ] **Death mid-cast:** reset the character during the effect. Everything still cleans up.
- [ ] **Mobile:** Studio device emulator (phone), Low quality tier. The silhouette is still readable. Check frame time in the MicroProfiler / Stats.
- [ ] **Accessibility:** no flash over 0.35 alpha and no strobing. Shake respects the reduced setting.
- [ ] **Sound sync:** if sounds were added, they fire at the matching beats, using only verified asset ids.
- [ ] Manifest updated with the instance paths, asset ids, budgets measured, and what was observed.
