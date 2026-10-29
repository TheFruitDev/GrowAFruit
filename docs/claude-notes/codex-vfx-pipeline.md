---
name: codex-vfx-pipeline
description: "How move VFX/animation work is split with Codex (2026-10-28) — docs/vfx handoff, pilot Ember Phoenix Rise, what Claude must integrate after"
metadata:
  node_type: memory
  type: project
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-28T06:09:50.032Z
---

Since 2026-10-28 the user splits combat work: Claude owns gameplay logic and integration, and **Codex** owns animations and VFX. The handoff lives in `docs/vfx/` (README, 01 overview, 02 inventory, 03 pilot brief, 04 manifest, 05 ready-to-paste prompt). `MOVES_HANDOFF.md` at the root is the per-move reference.

- Codex plugs in through `CombatFX.Register(effectId)`, `MoveFX.Override(kind, effectId)`, `MoveFX.StatusLook`, and modules in `ClientModules/MoveEffects/` (auto-loaded by `MoveFX.Start`). Its shared library goes in `ClientModules/VFX/` and its templates in `ReplicatedStorage.Assets.VFX`.
- The pilot is **Ember C Phoenix Rise**. After the owner approves it, Claude writes the next wave's briefs in the same format (waves A–F in 01 §7.1).
- Claude's to-dos: read the "Requests to Claude" in `04_ASSET_AND_INTEGRATION_MANIFEST.md`. Known so far:
  - load the new `PoseDataVFX.luau` into Poses (never overwrite PoseData: its source FBXs are missing)
  - SprintController FOV ↔ VFXCamera integration
  - reduce-flash / reduce-camera-motion toggles
  - a hook for the shield bubble / Form aura

**Why:** The user wanted a scalable, documented split so Codex never touches gameplay code.
**How to apply:** When the user returns with Codex output, read the manifest first, verify it in Studio, do the requested integrations, then write the next briefs. Related: [[project-grow-a-fruit]], [[design-decisions]].
