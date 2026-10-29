# Pilot Brief: Ember "Phoenix Rise" (`EmberPhoenixRise`)

Read `01_VFX_PRODUCTION_OVERVIEW.md` first: architecture, rules, budgets, tool workflow and testing protocol. This brief only adds what is specific to this move.

Tags:

- **[VERIFIED]** read in code or observed in a Studio playtest on 2026-10-28.
- **[PROPOSED]** creative/technical direction. Codex may improve it, but must stay inside the verified constraints.

---

## 0. Why this move is the pilot

- **High exposure.** Ember is an Uncommon fruit, the first unique C move many players get, and it's used every 12 s.
- **Exercises every pipeline step in one move:**
  - a custom hero mesh from Blender (the phoenix)
  - a new character pose clip
  - `CombatFX.Register` for the cast
  - `MoveFX.Override("Linger")` for the server-driven lane
  - ground decals, trails/ribbons, emitters
  - a light camera kick
  - pooling and cleanup with overlapping casts
- **Has a quality reference in the same fruit.** Ember's M1/Z/X (`EmberJab`, `EmberFireball`, `EmberDash`) are already bespoke, so the pilot must look like it belongs to that family and also raise the bar.
- **Short cast lock (0.35 s)** stress-tests the fire-and-forget rule.

---

## 1. Identity

| Field | Value |
|---|---|
| Fruit | Ember (Uncommon), "fire brawler". Fighting style **Brawler** [VERIFIED `Poses.luau`] |
| Move | **Phoenix Rise**, key **C**, Tier **Signature** [VERIFIED] |
| Effect id | `EmberPhoenixRise` [VERIFIED] |
| Combat role | Lane clear / zone denial. Hits everything in a straight lane in front of you, sets enemies on fire, and leaves a burning strip that keeps hurting for 3 s |
| Gameplay status | **Implemented and tested** (2026-10-28: 73 damage on a Seed Spitter + `Linger` event received) |
| Visual status | **Placeholder:** `CombatFX` fallback for Kind `Line` (a themed `TBeam`) + `MoveFX` placeholder `Linger` strip |

---

## 2. Gameplay behavior [VERIFIED]

Data row: `ReplicatedStorage.Shared.Config.Abilities`, Ember Skills `C`:

```lua
C = { Name = "Phoenix Rise", Tier = "Signature", Kind = "Line", Damage = 36, Cooldown = 12, Range = 45, Width = 10, Delay = 0.3,
      Burn = { Dps = 6, Seconds = 3 }, Linger = { Duration = 3, TickEvery = 0.5, Damage = 6 }, Cast = { Lock = 0.35 }, Effect = "EmberPhoenixRise" }
```

**Client side** (`CombatController.use`):

1. The character turns to face the flat aim direction.
2. `CastLockLocal` is set for **0.35 s**, so walk speed is 0 (`SprintController`) and other moves are blocked.
3. Then `CombatFX.Play(ability, origin, target, primary, secondary, true, character)` runs **immediately** on press.
   - `origin` = `HumanoidRootPart.Position + (0, 1.2, 0)`.
   - `target` = the mouse hit point (or auto-aim at the nearest enemy in front), clamped to **45 studs** from origin.

**Server side** (`CombatService.onUseAbility` → `resolve` → `CombatMechanics.Line`):

- Sets `CastLockUntil = now + 0.35` (no invulnerability for this move).
- Lane geometry:
  - **Direction** = flat (Y removed) unit vector from the server's root position toward `target`.
  - **Length is always the full 45 studs**, even if the aim point is closer.
  - **Width** = 10 studs. The hit test allows +2 studs of slack on each side and 2 studs before/after the ends.
- **At +0.30 s after the server receives the cast:**
  - one damage pass on every enemy inside the lane: 36 × the player's multiplier
  - each hit enemy is set on fire: `Burn` 6 dps for 3 s, shown by the existing `CombatFX.WatchBurn` via enemy attributes `BurnUntil` / `BurnKind`
  - charges no ultimate meter (Ember has none)
- **At the same +0.30 s, the lingering lane starts** (`CombatMechanics.Linger`):
  - The server fires **`MoveFX` "Linger"** to all clients:
    ```lua
    { UserId = <caster>, Theme = "Ember", Effect = "EmberPhoenixRise",
      Origin = <server root position at cast, NOT ground level (about 3 studs above the floor)>,
      Direction = <flat unit vector>, Length = 45, Width = 10, Duration = 3 }
    ```
  - Then every **0.5 s for 3 s** (6 ticks), every enemy in the same lane takes 6 × multiplier and is re-ignited.
- **Other players:** receive `AbilityFX(userId, "Ember", "C", origin, target)`. Their client calls the same `CombatFX.Play` with `isLocal = false`, the caster's character, and `origin` = the server's root position (no +1.2).

The **move's whole footprint**:

- a 45 × 10 stud rectangle starting at the caster's feet and pointing at the aim
- a burst of damage at 0.3 s
- a burning floor strip for 3 s after that

The visual must make that footprint obvious.

---

## 3. Visual concept [PROPOSED]

> *The ground in front of you cracks with molten light. You drive both fists down, and a **phoenix made of living flame** bursts out of the cracks right in front of you. It spreads its wings over the whole lane, screeches forward low over the ground and sweeps all 45 studs in a fraction of a second, setting everything it touches ablaze. At the far end it climbs and dissolves into a shower of glowing feathers. Behind it the lane stays on fire: a river of short dancing flames with drifting embers and a scorched floor that cools to black.*

- **Hero shape:** a stylized, low-poly phoenix.
  - Chunky faceted body, a long sweeping tail of 3–5 flame ribbons, wings whose span reads as the lane **width (≈10 studs)**.
  - Built from a Blender mesh (Neon / gradient vertex colors).
  - It must read as a *bird* in silhouette from 30 studs and from above.
- **Palette** [VERIFIED Ember fire colors in `CombatFX`]:
  - core `FFE066` (yellow), body `FF7A1A` (orange), edges `E8352B` (red), smoke/scorch `3A1A10` / `1C120E`
  - optional white-hot `FFF6D8` for the eye and wing leading edges
- **Materials:** Neon for the flame body (it glows through the existing Bloom), SmoothPlastic for the scorch decal. No realistic fire textures; the built-in `fire_main.dds` particle is fine for embers and flames.
- **Scale:** big but brief. The phoenix is about 10 studs wingspan and 6 studs long, which makes it the biggest thing on screen for about 0.4 s.
- **Family resemblance** with Ember M1/Z/X: the same fire particle color sequence (`FIRE_SEQUENCE`), shock rings, light flashes and scorch marks. The new signature motif, **flame feathers**, should later be reusable in Ember's other moves.

---

## 4. Animation

| | |
|---|---|
| Interim [VERIFIED, available today] | `Poses.Named(ctx.Character, "GroundSlam")`, a baked `Skill_GroundSlam` clip: Length 0.60 s, **Impact 0.32 s**. That matches the 0.30 s hit delay almost exactly. Use it until the custom clip exists |
| Target [PROPOSED new clip] | `Ember_PhoenixRise`, 0.60–0.70 s, impact at **0.30 s** |

The target clip, beat by beat:

| Time | Pose |
|---|---|
| 0.00–0.20 | **Anticipation:** crouch back, both fists pulled to the right hip, torso twisted away. Fire gathers in the hands |
| 0.20–0.30 | **Strike:** explode forward, both fists drive down and forward into the ground in front, with a big lean |
| 0.30–0.34 | **Impact hold** (1–2 frames) |
| 0.34–0.65 | **Follow-through:** rise up, one arm sweeping forward and up to "launch" the bird, then back to the neutral Brawler stance |

- Rules [VERIFIED, `ANIMATION_PROMPTS.md`]: R15, 30 fps authoring, **no root motion** (lean/crouch via LowerTorso only), start and end in the neutral fighting stance.
- The lock is only 0.35 s: the player can walk again right after the impact. The follow-through must still look fine while the legs walk, because Poses overrides joints the clip animates and the walk animation keeps playing elsewhere.
- Pipeline: `01` §6.2. Output into a **new** `PoseDataVFX.luau` (never overwrite `PoseData.luau`). Until Claude wires `PoseDataVFX` into `Poses.Library`, play it with `Poses.Play(ctx.Character, clip.Frames, clip.Length, { Baked = true })`.
- **Attachment points:** `RightHand` / `LeftHand` parts (the existing `handOf` helper pattern), `RightGripAttachment` / `LeftGripAttachment`, `HumanoidRootPart`. All [VERIFIED] present on the character.

---

## 5. Effect timeline

Times are from `CombatFX.Play` start (the key press, for the caster). The 0.30 s mark is [VERIFIED] (the server hit). Everything else is [PROPOSED].

| t (s) | Beat | What happens |
|---|---|---|
| 0.00 | Anticipation | Pose starts. Small fire orbs grow in both fists (`fireEmitter` style). The `Sounds.Event("Ember","Cast")` whoosh. **A thin glowing crack line races out along the lane on the ground** (shows the 45-stud footprint early: a telegraph for teammates) |
| 0.15 | Charge | The crack glows brighter, with heat-shimmer embers rising along it. The fists are fully lit |
| 0.30 | **Eruption / impact** | Fists hit the ground. A flash (PointLight, short). A ground shock ring at the caster's front. **The phoenix bursts out of the ground** 3–4 studs in front, wings snapping open. A fire burst upward. `Sounds.Event("Ember","Impact")`. Caster only: a light camera kick (`VFXCamera.Shake`, small) |
| 0.30–0.65 | Sweep | The phoenix flies low (about 3–5 studs above the ground) along the lane direction to the 45-stud end, with a slight banking wobble. Two ribbon trails from the wingtips, plus a tail of flame. Ember particles shed behind. Each enemy it passes gets a small flame splash, and the burn status look takes over from there |
| 0.65–0.85 | Exit | At the lane end the phoenix pulls up, flares (scale up + fade) and bursts into ~12 glowing feather pieces that drift and fade |
| 0.30–3.30 | **Lingering lane** (from the `Linger` event) | The 45 × 10 strip burns: low flames along the strip, a scorch decal under it, embers drifting up, a faint warm light. **The flames must visibly cover the full width**, because enemies standing in it take damage |
| 3.30–3.70 | Cool-down | Flames shrink, the scorch fades from glowing red to black and is transparent by 3.7 s. Everything is gone |

Notes:

- Caster vs others: on other clients the same sequence starts when `AbilityFX` arrives (about half a round trip later). That's fine; don't try to compensate.
- The lane visual comes from **two sources**: the cast (`CombatFX.Play`, which knows the aim) and the `Linger` event (which knows the server's exact lane). Draw the **flying phoenix** from the cast. Draw the **burning lane** only from the `Linger` event, so the lane matches the server hitbox exactly.
- Use the **full lane length** `ctx.Ability.Range` (45) for the phoenix flight, **not** `(ctx.Target - ctx.Origin).Magnitude`. The target may be closer than 45 but the server lane is always 45.
- `Linger.Origin` is the server's root position (in the air). Project the strip to the floor with `CombatFX.Kit.GroundAt` at several points along the lane (the floor may not be flat). Sample about every 5 studs and lay segments, or use one part if the ground is flat enough.

---

## 6. VFX components [PROPOSED]

| # | Component | Build | Reusable as (library) |
|---|---|---|---|
| 1 | Hand fire orbs | ParticleEmitter (fire texture, `FIRE_SEQUENCE`) on 2 attachments at `RightHand`/`LeftHand` + small Neon ball | `VFXEmitters.Fire(parent, preset)` |
| 2 | Ground crack telegraph | thin Neon strips segmented along the lane, ground-projected; grow from origin to 45 studs over ~0.25 s | `VFXParts.GroundLine(origin, dir, length, width, color, growTime)` |
| 3 | Eruption | upward fire burst + shock ring at the caster's front + PointLight flash | `VFXParts.Shockwave`, `VFXParts.Light` |
| 4 | **Phoenix hero mesh** | Blender low-poly bird (≤ 3k tris), Neon, gradient by vertex color or 3 sub-meshes (body/wings/tail). Wing flap = 2–3 poses swapped or wing parts rotated by CFrame tween | template at `ReplicatedStorage.Assets.VFX/Ember/EmberPhoenixRise/Phoenix` |
| 5 | Wing trails | 2 `Trail` objects on wingtip attachments; Color = fire sequence, LightEmission 1, Lifetime ~0.25 | `VFXParts.Ribbon` |
| 6 | Tail flames | 1 ParticleEmitter on the tail attachment | `VFXEmitters.Fire` |
| 7 | Exit feathers | ~12 small flat Neon "feather" parts (or a mesh), scattered and faded | `VFXParts.Debris` with a feather template |
| 8 | Burning lane | segmented strip: flame emitters (box shape, low height), a scorch decal (dark SmoothPlastic or a Decal/Texture), 1 PointLight at mid-lane | `VFXParts.GroundDecal` + `VFXEmitters.Fire` |
| 9 | Hit flares | small fire puff where the phoenix passes each enemy (optional, client-side guess from `CollectionService` "Enemy" positions near the lane) | `VFXParts.Burst` |

Keep the shared parts generic (inputs = theme / colors / sizes) so Magma Lava Streak, Frost Frost Floor and other lane/floor moves can reuse them.

---

## 7. Camera and sound

**Camera** (caster only, through `VFXCamera` [PROPOSED]):

- One small shake at 0.30 s (about the strength of the existing Ember finisher, `shake(1.4, 0.22)`).
- **No FOV punch** for Signature moves (the overview's budget). It would also fight `SprintController`'s FOV tween.

**Sound** [VERIFIED ids exist in `Sounds.IDS`]:

| t (s) | Call |
|---|---|
| 0.00 | `Sounds.Event("Ember", "Cast", origin, 0.5)` (Fire) |
| 0.30 | `Sounds.Event("Ember", "Impact", impactPos, 0.8)` (FireBlast) |
| 0.30–0.65 | optional `Sounds.Play("Flame", phoenixPos, 0.4)` whoosh as it flies |

- A phoenix screech would be great, but **no screech sound exists**. Only add one with a real, verified Roblox asset id, recorded in the manifest. Otherwise leave a "Requests to Claude" note.
- Lane loop: none needed. If added, it must stop when the lane ends.

---

## 8. Technical integration

| Item | Exact location / interface |
|---|---|
| Codex module | **New** ModuleScript `StarterPlayer.StarterPlayerScripts.ClientModules.MoveEffects.Ember` (disk: `scripts/ClientModules/ClientModules/MoveEffects/Ember.luau`). The `MoveEffects` folder does not exist yet: create it. `MoveFX.Start()` [VERIFIED] already requires every ModuleScript in it inside a pcall |
| Cast visual | inside that module: `CombatFX.Register("EmberPhoenixRise", function(ctx) ... end)`, where `CombatFX = require(script.Parent.Parent.CombatFX)` |
| Lane visual | `MoveFX.Override("Linger", "EmberPhoenixRise", function(data, theme, isMine) ... end)`, where `MoveFX = require(script.Parent.Parent.MoveFX)`. Data fields are in §2. **Don't override `"Linger", "*"`**: Magma Lava Streak also uses Linger |
| `ctx` fields | `Origin, Target, Ability (the data row above, with .Theme="Ember", .Slot="C"), Primary, Secondary, IsLocal, Character` [VERIFIED] |
| Shared library | `ClientModules/VFX/*` per `01` §4 (built during this pilot) |
| Templates | `ReplicatedStorage.Assets.VFX.Ember.EmberPhoenixRise.*` (create; clone at runtime, never modify the template) |
| Pose clip | `scripts/ClientModules/ClientModules/PoseDataVFX.luau` (generated) → entry `Ember_PhoenixRise = { Length, Loop=false, Baked=true, Impact=0.30, Frames }` |
| Claude-side integration after delivery | (1) load `PoseDataVFX` into `Poses.Library`; (2) export any requested `CombatFX` helpers; (3) wire `VFXCamera` FOV with `SprintController` (later moves); (4) re-run the gameplay test |
| Don't touch | `Config/Abilities`, `CombatService`, `CombatMechanics`, `EnemyService`, `CombatController`, `SprintController`, `CombatFX.Play`/fallback/`Register` internals, `MoveFX` dispatch/loader, `PoseData.luau`, Bootstrap scripts |

Module skeleton [PROPOSED shape; the APIs it calls are VERIFIED]:

```lua
--!strict
-- Ember move effects (Codex). Loaded by MoveFX.Start().
local CombatFX = require(script.Parent.Parent.CombatFX)
local MoveFX = require(script.Parent.Parent.MoveFX)
-- local VFX = require(script.Parent.Parent.VFX.VFXCore)   -- shared library built in the pilot

CombatFX.Register("EmberPhoenixRise", function(ctx)
	-- pose + hand fire + crack telegraph (t=0), eruption + phoenix flight (t=0.30), exit burst (~0.65)
end)

MoveFX.Override("Linger", "EmberPhoenixRise", function(data, theme, isMine)
	-- burning lane: data.Origin/Direction/Length/Width/Duration, ground-projected
end)

return {}
```

---

## 9. Performance [PROPOSED targets within the Signature budget]

| | High | Medium | Low |
|---|---|---|---|
| Phoenix | mesh + 2 trails + tail emitter | mesh + 1 trail | mesh only |
| Lane | 6–9 emitter segments (box), scorch, 1 light | 4 segments, scorch | 2 segments, scorch, no light |
| Telegraph crack | yes | yes | yes (it carries gameplay info) |
| Feathers | 12 | 6 | 0 |
| Live parts peak | ≤ 40 | ≤ 25 | ≤ 12 |

- Lifetime: everything from the cast gone by ~1.2 s; everything from the lane gone by Duration + 0.5 s (3.5 s).
- Pool the phoenix mesh (more than one Ember player can cast at once), feather pieces and lane segments.
- Distance LOD: other players' casts > 120 studs → Low; > 250 studs → skip (the burn status still shows on enemies).
- If the caster dies or leaves mid-move: the phoenix finishes or vanishes cleanly and the lane still expires on time (it's world-anchored).

---

## 10. Acceptance criteria

1. Pressing **C** with Ember equipped plays the new effect: **no** generic beam, no placeholder strip. `CombatFX.Has("EmberPhoenixRise") == true`.
2. A phoenix shape is clearly recognizable from 30 studs (third person), from above, and in the Studio phone emulator.
3. The phoenix flies the **full 45 studs** along the aim direction even when aiming at a spot 10 studs away.
4. The phoenix's flight passes over enemies at the moment damage numbers appear. With normal latency, no hit visibly lands before the bird gets there.
5. The burning lane matches the server hitbox: an enemy standing 4 studs off the center line is visibly inside the flames; one 8 studs off is visibly outside.
6. The lane burns for 3 s and is fully faded by 3.7 s after the cast. `workspace.LocalFX` child count goes back to its pre-cast value.
7. The caster is free to move at 0.35 s, and the effect keeps playing in the world without following the player.
8. Two Ember casts overlapping (simulated: two `CombatFX.Play` calls with different origins + two `Linger` events) render independently with no shared-state glitches.
9. Other players' view (`isLocal=false`, origin without +1.2): it looks the same and never moves the local camera.
10. 10 casts in a row → no leak, 0 Output errors, frame time stable on Low.
11. Fits the Signature budget (≤ 40 live parts, ≤ 4 emitters, ≤ 2 lights on High). The measured numbers are written in the manifest.
12. It looks like part of the Ember family next to Fireball and Blazing Dash (side-by-side screenshots in the manifest), and the owner approves it.
