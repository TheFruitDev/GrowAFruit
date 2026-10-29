# Asset and Integration Manifest

**Codex fills this in as it works. Claude reads it to integrate and verify.** One section per effect, plus shared library entries.

Rules:

- Only list things that exist and were tested.
- Asset ids must come from a real upload or import result. Never guess or reuse an example id.
- Mark anything partial as `WIP` and say what's missing.

Status values: `WIP` → `Ready for review` → `Approved` (owner) → `Integrated` (Claude).

---

## Shared library (`ClientModules/VFX/*`)

| Module | Studio path | Disk path | Public functions | Status | Notes |
|---|---|---|---|---|---|
| | | | | | |

## Pose clips (`PoseDataVFX`)

| Clip name | Length | Impact (s) | Loop | Source FBX (path) | Generated into | Status |
|---|---|---|---|---|---|---|
| | | | | | | |

## Effects

### `EmberPhoenixRise` (Ember C, Phoenix Rise): PILOT
| Field | Value |
|---|---|
| Status | |
| Module | `ClientModules.MoveEffects.Ember` |
| Registrations | `CombatFX.Register("EmberPhoenixRise")`, `MoveFX.Override("Linger", "EmberPhoenixRise")` |
| Templates created | e.g. `ReplicatedStorage.Assets.VFX.Ember.EmberPhoenixRise.Phoenix` (MeshPart). List each |
| Uploaded / imported assets | name → real asset id / MeshId / TextureId |
| Blender source files | path(s) |
| Pose | interim `GroundSlam` / clip `Ember_PhoenixRise` |
| Sounds used | event names / verified ids |
| Measured budget (High/Med/Low) | peak parts, emitters, lights |
| Tests run | the checklist from `01` §7.3, each item: pass/fail + what was observed |
| Screenshots | file paths (e.g. `docs/vfx/screens/EmberPhoenixRise_*.png`) |
| Known issues | |

---

## Requests to Claude

Gameplay or core-code changes Codex needs. Claude answers here with **Done / Declined + reason**.

| # | From effect | Request | Why | Claude's answer |
|---|---|---|---|---|
| 1 | (pilot) | Load `PoseDataVFX` into `Poses.Library` | play new clips by name | |
| | | | | |

## Change log

| Date | Who | Change |
|---|---|---|
| 2026-10-28 | Claude | Created manifest |
