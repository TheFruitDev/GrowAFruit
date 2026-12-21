# Phoenix Rise — owner visually approved 2026-11-03

Owner accepted the final scorch revision and authorized moving to the next step. Completed the source-script/pipeline handoff and filled the integration manifest, listing all real assets, results and remaining release checks. iPhone 17 Pro Low landscape VFX view was reviewed (750 x 381 reported viewport); physical phone performance remains unmeasured. Library APIs stay compatible; Bubble Trap is the first new Wave A move. Historical WIP notes below describe the original pilot work and must not be read as current approval status.

## Latest revision — 2026-11-03

Creator approved the overall move and requested only the ground trail change. Replaced repeated circular scorch patches and random red bars with a continuous ragged charcoal scar, thin connected ember fissure and tapered branches. Only MoveEffects/Ember changed. Verified actual Studio visuals, High/Medium/Low lane geometry and three-second emission, overlap cleanup, combined cast+lane cleanup and VFX-disabled behavior. Latest combined High peak: 26 Parts / 62 Beams / 4 emitters / 2 lights. Ground lane uses 3 Parts and 48/30/18 Beams by quality. Original mechanics and nine protected source files unchanged relative to the start of this revision. Test store restored to PlayerData_v1 and Studio returned to Edit. See scorch-trail-tests.json and scorch-trail-review.jpg; vault notes: Phoenix Ground Trail.md. The checks below describe the earlier implementation unless stated otherwise.

Paused on 2026-10-28 after the user stopped Computer Use with Escape. Studio returned to Edit and GameSettings.DataStoreName restored to PlayerData_v1 (confirmed). No further Computer Use actions were attempted.

Implemented in Studio: five ClientModules/VFX modules, MoveEffects/Ember, PoseDataVFX, and the 11-MeshPart Phoenix template under ReplicatedStorage.Assets.VFX.Ember.EmberPhoenixRise. Blender source and FBXs are in this folder. The phoenix is 476 triangles, ~10 studs across. Custom animation is 0.6667 s, impact 0.30 s, with lower-body channels released after 0.35 s.

## Verified

- Actual client runtime registration, paired server cast/Linger event, full-range hit when aiming only 10 studs forward. A real Seed Spitter lost health and received BurnUntil; subsequent lane/burn ticks killed it in the isolated test store.
- High peak: 39 parts, 4 emitters, 2 lights. Medium: 24/4/0. Low: 11/2/0.
- Two simultaneous High casts: 78 parts, 8 emitters, 4 lights, then zero live instances.
- Thirty overlapping cosmetic casts (10 at each quality) cleaned up with zero Output errors.
- Final tier tests returned zero live parts/emitters/lights and zero active scopes.
- Non-caster path left a fixed camera and FOV unchanged.
- Reduced-camera and reduced-flash attributes suppressed their effects.
- Character-death probe cleaned up; world lane expired normally.
- Animation-only attribute path played the pose with zero VFX instances. This is a hook for the future setting, not a global game-wide UI toggle.
- Nine protected gameplay/core files retained their original hashes (protected-before.json).
- Test-store switch was initially rejected by automatic approval review; creator explicitly approved it through the clarification UI. Test store used only during unpublished Studio sessions; restored to PlayerData_v1 afterward.

## Remaining before Ready for review

- Final visual review after the last scorch/ground-sampling/material refinements. Runtime budget/cleanup tests passed after these edits, but final screenshots still need replacing.
- Phone emulator review / desktop frame-time measurements. No physical mobile performance claim has been made.
- Final front/side/top/behind and camera-lock captures; side-by-side comparisons with Ember Fireball/Dash.
- Copy converter wrapper and source build scripts into the deliverable folder; document the explicit rest-FBX calibration adjustment. Fill the project's asset/integration manifest with the real MeshIds and tested limits.
- Review and refine the look with the creator; do not start other moves.

## Pipeline details

Mesh FBX import succeeded through Studio's native 3D Importer. Imported parts needed scale normalization and PivotOffset reset. Only the Breast/Core meshes are Neon; outer red/orange facets use SmoothPlastic for silhouette clarity.

Animation FBX exported from Blender writes an active pose into static transforms. work/vfx/convert_animation.py wraps the existing converter and calibrates against R15_Rest.fbx; this produced zero rest-skeleton mismatch. Original PoseData and converter files were not changed.

No extra VFX editor MCP was required. No new sounds were sourced. Existing Ember sound events are used.
