# Asset and Integration Manifest

Updated by Codex, 2026-11-03. Owner visually approved Phoenix Rise, including the revised continuous scorch trail, and authorized proceeding to the next move. No place publishing or gameplay changes performed. `Approved` below means owner visual approval, not Claude integration sign-off or certified physical-device performance.

## Shared library

Studio root: `StarterPlayer.StarterPlayerScripts.ClientModules`. Disk root: `scripts/ClientModules/ClientModules/`.

| Module | Relative path | Public functions | Status / notes |
|---|---|---|---|
| VFXCore | `VFX/VFXCore.luau` | `Begin`, `Quality`, `IsNear`, `Metrics`, `ResetMetrics` | Implemented/tested. Scope methods `Track`, `Acquire`, `Release`, `At`, `Update`, `Finish`; one Heartbeat timeline, bounded pools, quality/distance selection and lifecycle cleanup. Runtime scope folders still use the pilot's `PhoenixRise_` prefix. |
| VFXCamera | `VFX/VFXCamera.luau` | `Shake`, `Flash` | Implemented/tested. Capped rotation/flash, reduced-motion/reduced-flash attributes, no FOV ownership. Call only for local caster. |
| VFXParts | `VFX/VFXParts.luau` | `GroundAt`, `Part`, `Ring`, `Light`, `Ribbon` | Implemented/tested. Ground ignores characters, tagged enemies and LocalFX. Pooled Part creation resets Name/Reflectance as well as Shape/Material for soap/fire reuse. |
| VFXEmitters | `VFX/VFXEmitters.luau` | `Fire`; `FireColor` | Implemented/tested. Stock `rbxasset://textures/particles/fire_main.dds`, quality-scaled rates. |
| VFXAssets | `VFX/VFXAssets.luau` | `Phoenix` | Implemented/tested. 11/9/4-part High/Medium/Low templates; resets pooled model scale/part transforms. |
| VFXBubble | `VFX/VFXBubble.luau` | `Create`, `Pop` | Bubble Trap implementation. Glass membrane, curved colored sheen and foam. Native geometry; no asset upload. See Bubble entry for validation. |
| BubblePose | `VFX/BubblePose.luau` | data: `Length`, `Impact`, `Baked`, `Frames` | Hand-keyed 0.42 s upper-body pose; release 0.15 s. Played directly with Poses.Play. No root/lower-body channels. |

Shared APIs remain compatible with the pilot. Only additive helpers and default pooled-property resets were added for Bubble. Existing core loaders/dispatch and original PoseData are untouched. Optional player attributes: `VFXQuality` (High/Medium/Low), `VFXEnabled`, `ReduceCameraMotion`, `ReduceFlashes`. These are implementation hooks; a player-facing settings UI is not included.

## Pose clips

| Clip | Length | Impact | Loop | Source | Runtime |
|---|---|---|---|---|---|
| `Ember_PhoenixRise` | 0.6667 s | 0.30 s | No | `C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise/Ember_PhoenixRise.fbx` | `ClientModules.PoseDataVFX.Ember_PhoenixRise`, direct Poses.Play, Baked=true. Lower-body channels released after 0.35 s. |
| Bubble Trap | 0.42 s | 0.15 s | No | Authored keyframes, `VFX/BubblePose.luau`; no FBX | Direct Poses.Play, timing scales from ability.Delay. |

Phoenix FBX conversion uses an explicit `R15_Rest.fbx` calibration export because Blender's animated FBX static transforms include the active pose. `source/convert_animation.py` wraps the existing converter; the original converter and original 26-clip PoseData were preserved. Zero rest mismatch was checked.

## EmberPhoenixRise — Ember C, Phoenix Rise

| Field | Value |
|---|---|
| Status | **Approved — owner visual approval 2026-11-03.** Technical limits/unverified items below remain visible for Claude. |
| Module | `StarterPlayer.StarterPlayerScripts.ClientModules.MoveEffects.Ember`; disk `scripts/ClientModules/ClientModules/MoveEffects/Ember.luau` |
| Registrations | Exact `CombatFX.Register("EmberPhoenixRise", cast)` and `MoveFX.Override("Linger", "EmberPhoenixRise", lane)`; no wildcard override |
| Template | `ReplicatedStorage.Assets.VFX.Ember.EmberPhoenixRise.Phoenix`, Model, PrimaryPart PhoenixBody; 11 MeshParts, 476 triangles, 9.9 x 2.113 x 5.75 studs |
| Source files | `C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise/PhoenixRise.blend`, `PhoenixRise.fbx`, `Ember_PhoenixRise.fbx`, `R15_Rest.fbx`, `source/`; pipeline notes `PIPELINE.md` |
| Pose | Custom `Ember_PhoenixRise`, direct playback, no dependency on Poses.Library integration |
| Sound | Existing Ember Cast/Impact events: Fire `118217695193917`, FireBlast `2741718865`. No new sound search/upload. |
| Timing | Data-driven 0.30 s simultaneous lane eruption; phoenix travels full 45-stud lane as follow-through. Existing 0.35 s cast lock, 45 x 10 lane, three-second linger unchanged. |
| Ground revision | One continuous ground-plane scar, irregular edges, narrow connected ember fissure and branches. No repeated discs/random bars. Ground follows existing projection helper. |
| Current measured High | Combined cast + lane peak **26 Parts / 62 Beams / 4 emitters / 2 lights**, then zero owned instances. |
| Current lane tiers | High **3 Parts / 48 Beams / 2 emitters / 1 light**; Medium **3/30/2/0**; Low **3/18/2/0**. Post-revision combined Medium/Low peaks were not separately remeasured; historical pre-ground-revision peaks were 24/4/0 and 11/2/0 Parts/emitters/lights. |
| Quality limits | High meets Signature limits of 40 Parts, 4 emitters, 2 lights. Beam counts stated separately; do not equate lower Part count with measured mobile GPU savings. |
| Screenshots | `C:/Users/reute/Documents/Codex/2026-10-25/oka/outputs/phoenix-rise/scorch-trail-review.jpg` (frozen cosmetic review frame). iPhone Low review was observed through screen_capture; no persisted file yet. |

### Imported Phoenix MeshIds

All TextureIds are empty. Only Breast/Core surfaces use Neon; outer facets SmoothPlastic. Import scale was normalized by 0.01 and every PivotOffset reset to identity.

| MeshPart | MeshId |
|---|---|
| PhoenixBody | `rbxassetid://95946961804869` |
| PhoenixBreast | `rbxassetid://93772180201539` |
| PhoenixCrest | `rbxassetid://117399590564948` |
| PhoenixTail | `rbxassetid://137783334349642` |
| PhoenixTailCore | `rbxassetid://78501680230559` |
| PhoenixWingLeft | `rbxassetid://98739823631835` |
| PhoenixWingLeftCore | `rbxassetid://82734637936164` |
| PhoenixWingLeftFlame | `rbxassetid://126422103585470` |
| PhoenixWingRight | `rbxassetid://77476865686638` |
| PhoenixWingRightCore | `rbxassetid://100025742339263` |
| PhoenixWingRightFlame | `rbxassetid://109277934873188` |

### Phoenix test record

- PASS: actual live-client registration and paired server cast/Linger event. Real Seed Spitter received hit/burn/lane ticks; short ten-stud aim still produced full-range hit/flight. Simultaneous impact preserves the existing server mechanics.
- PASS: ground-revision High/Medium/Low geometry = one scar, 45 studs, within the ten-stud visual lane. Flames disabled after three seconds; all owned Parts/Beams/emitters/lights/scopes removed after fade. VFX-off, two overlapping lanes and paired High cast all cleaned up. Detailed `scorch-trail-tests.json` and `test_scorch_trail.client.luau` in workspace.
- PASS (initial pilot): 30 overlapping cosmetic casts, independent two-cast effects, death cleanup, animation-only path, fixed non-caster camera/FOV, reduced camera/flash attributes, no module errors. Later ground edit did not alter the cast/camera/animation code.
- PASS (2026-11-03): iPhone 17 Pro simulator, LandscapeLeft, TouchEnabled=true, explicit Low tier, reported viewport 750 x 381. Low bird/path readable from a close behind/elevated view. Game StarterGui.ScreenOrientation is Sensor. This was a VFX view with HUD hidden, not a full mobile UI audit. Studio simulator reset after review.
- NOT VERIFIED: physical-phone frame time/30 FPS, real two-client network session, server target pair explicitly at four/eight studs lateral, complete front/side/top/enemy-view plus Ctrl-lock comparison and saved Fireball/Dash comparison captures. Do not report these as passed. Existing server hitbox code was preserved; visual lane bounds were measured independently.
- Test sessions used PlayerData_movetest with prior owner authorization; restored PlayerData_v1 after each finished session. Unpublished. No production inventory grants. Nine protected core/gameplay source hashes matched the ground revision baseline.

### Known limits

No extra VFX-editor MCP was required; Blender + Roblox-native instances/importer suffice. Physical device performance remains a release check. Current shared-library scope names/diagnostic warning prefix retain PhoenixRise; cosmetic only. Library pooling is bounded per template; no global eight-player VFX capacity governor exists yet.

## BubbleBubbleTrap — Bubble C, first Wave A move

Status: **Ready for review — first version, not owner-approved or Claude-integrated.** Owner authorized moving on after the pilot approval. Existing inventory/handoff provides the starting concept; `06_WAVE_A_BUBBLE_TRAP_BRIEF.md` is a Codex working brief, not a new Claude-authored brief.

- Module: `ClientModules.MoveEffects.Bubble`; exact effect registration and existing Floating status hook. Helpers `VFX.VFXBubble` and `VFX.BubblePose`.
- Four glossy seven-stud-diameter membranes, fan angles -18/-6/+6/+18 degrees, release at data Delay=0.15, Speed=70, Range=70. Fast hand-keyed two-palm release. Trapped shell follows actual enemy root; lift/descent/health remain server controlled. Foam burst on release/death. Low tier reduces sheen/foam, retains four projectiles.
- Native Glass sphere + Beam highlights and pooled foam Parts. No new meshes, textures or asset IDs. Existing Bubble Cast/Hit/Impact sound events use `109359226723492` with the existing event pitch settings.
- Actual server tests passed registration, hit, Floating, eight-stud lift (42.7 to 50.7), descent and crash damage (initial run 80 -> 50 -> 17 -> -16; two inner fan rays hit the same enemy according to existing mechanics). Final-revision phone playtest also observed the prison and foam pop. No Output errors or effect warnings.
- Final miss-path measured peaks: High **28 Parts / 60 Beams / 0 emitters / 1 light**; Medium **20/44/0/0**; Low **12/24/0/0**. All under Signature instance limits. Projectiles measured at -18/-6/+6/+18 degrees. Ten overlapping cosmetic casts, status timeout, death pop, target removal and VFX-disabled path returned zero owned instances. Non-caster fixed camera/FOV remained unchanged. Shared pool Name/Reflectance reset checked. Results: `assets/BubbleTrap/tests.json`; probe source alongside it. These peaks were measured on a four-miss flight/pop path, not claimed as a full four-live-target worst-case measurement.
- Phone review: iPhone 17 Pro simulator, LandscapeLeft, TouchEnabled, Low tier, reported viewport 750 x 381. Enemy remained visible in the captured bubble; foam observed. Soap membrane is intentionally transparent and particularly subtle in night lighting; owner should assess contrast. HUD hidden for VFX review. No physical-device FPS or full mobile-UI claim. Screenshot is a frozen review copy of effects and a visible enemy body from the live test.
- Not yet verified: physical-phone performance, real multi-client session/network delay, actual boss hit in this revision, ten real cooldown-limited server casts, complete camera-lock/angle matrix and four simultaneous live-target maximum. Boss visual path checks existing IsBoss and does not draw a prison without server Floating; gameplay resistance was read, not individually re-proven here.
- Attribution limit: Floating has no source effect metadata. Uses predicted victims/recent Bubble casts per enemy owner; unclaimed Floating keeps the existing generic badge/tint. Optional FloatingEffect attribute, if Claude adds it, takes priority. This is best-effort cosmetic attribution, not a confirmed impact stream. See Requests to Claude.

## Requests to Claude

| # | From | Request | Why / current workaround | Claude answer |
|---|---|---|---|---|
| 1 | Pilot | Optionally merge PoseDataVFX into Poses.Library | No blocker: Phoenix calls Poses.Play with the clip directly; original PoseData untouched. | Pending |
| 2 | Shared | Expose player-facing VFXEnabled, VFXQuality, ReduceFlashes and ReduceCameraMotion settings | Modules honor attributes now; no settings UI in Codex scope. | Pending |
| 3 | Bubble | Add/clear `FloatingEffect` and optionally `FloatingTheme` metadata when applying Float, before setting Floating=true | Removes ambiguity between Bubble, Rift, Gravity, Tempest and trial passives. Existing enemy owner + cosmetic cast prediction is the interim workaround. New Bubble code honors FloatingEffect if present. | Pending |
| 4 | Projectile moves | Consider authoritative cosmetic projectile-hit event (effect ID, caster, victim, position) | Current server chooses targets at cast time; client streaming/latency can differ. Cosmetics predict existing logic without changing gameplay. | Pending |
| 5 | Shared | No FOV integration requested for the pilot | VFXCamera does not write FOV; SprintController remains sole 70/78 owner. | Not required |

## Change log

| Date | Who | Change |
|---|---|---|
| 2026-10-28 | Claude | Created original manifest template |
| 2026-11-03 | Codex | Filled real pilot modules, source paths, MeshIds, measured tests/limits; recorded owner approval, phone Low reviews and tested Bubble Trap first version ready for owner review. |

## SyrupBeeSwarm — Syrup C, Bee Swarm

**Ready for owner review, 2026-11-08.** Script Sync module `ClientModules/MoveEffects/Syrup.luau`. The module registers the cast and the exact Summon, SummonAttack and SummonEnd overrides. The visuals use native pooled parts, built-in meshes, the existing CastUp pose and Syrup sounds.

Four striped bees on High and Medium orbit the caster, fly to the server's reported hit positions, leave honey splats, and return. Low uses three bees and one stripe per bee. High live test peaked at 39 parts including the cast cue, zero emitters and zero lights. Low's swarm used 27 parts in the event probe. Studio gameplay test reported ten volleys of three targets. Each in-range target took 90 scaled damage and showed Slow. The out-of-range target took zero damage. The swarm followed a seven-stud caster move. End, missing-end timeout and VFX-off probes cleared the swarm. Studio Output showed no errors. The original data store was restored and temporary review instances were removed.

Frost Floor is next after owner review.
