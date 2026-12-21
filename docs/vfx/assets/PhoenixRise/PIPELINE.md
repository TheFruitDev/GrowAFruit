# Phoenix Rise source handoff

Owner visual approval: 2026-11-03, after the continuous ground-scorch revision.

`PhoenixRise.blend` contains the authored flame bird and canonical `Phoenix_R15` animation rig. `scene-before.blend` preserves the original scene. `PhoenixRise.fbx` is the mesh import source; `Ember_PhoenixRise.fbx` is the animation; `R15_Rest.fbx` is the explicit neutral calibration skeleton. The original imported Uthana rig was preserved.

Build/export scripts are copied into `source/`. They contain this workstation's absolute project/output paths. Update those paths when moving machines. The converter wrapper loads the original project's `tools/fbx2poses.py` without its trailing main call, substitutes calibration against `R15_Rest.fbx`, strips lower-body channels after 0.35 s, then invokes the converter. Do not overwrite the original PoseData or original converter. Generate into PoseDataVFX only. Rest calibration was checked at zero mismatch.

The imported mesh required 0.01 scale normalization and identity PivotOffset on each MeshPart. The body is PrimaryPart at the model origin. Keep outer facets SmoothPlastic and only Breast/Core meshes Neon. Eleven MeshParts, 476 triangles, 9.9-stud wingspan. Do not reupload unnecessarily; real MeshIds are recorded in the integration manifest.

Current runtime source is in Studio and Script Sync; `modules/` and `PoseDataVFX.luau` here are handoff copies. `scorch-trail-tests.json` records the final ground revision checks. The screenshot is a frozen review frame, not a video. Physical phone performance and multi-client networking have not been measured.
