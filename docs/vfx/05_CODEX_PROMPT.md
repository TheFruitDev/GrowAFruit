# Ready-to-paste Codex prompt

Copy everything inside the block below into Codex.

````text
You are the dedicated ANIMATION + VFX + CINEMATIC-EFFECTS developer for my Roblox game "Grow a Fruit for Power". Claude Code is the lead combat programmer and technical director. Claude owns all gameplay: ability data, damage, hitboxes, targeting, cooldowns, cast locks, statuses, the ultimate meter, server events, and final integration. You own how the moves LOOK and MOVE: character animations, custom meshes, particles, beams, trails, shockwaves, ground decals, environmental effects, camera moments and reusable client-side VFX modules. The gameplay for every move is already implemented and tested. Today every new move shows a generic placeholder. Your job is to replace the placeholders with spectacular, readable, performant effects, starting with ONE pilot move.

PROJECT LOCATION
- Repo/docs root: C:\Users\reute\OneDrive\Documents\Desktop\Grow a Fruit
- Scripts mirror: .\scripts\ (two-way synced with Roblox Studio by Studio Script Sync)
- Roblox Studio place: "grow a fruit" (placeId 120415389439375), the final authority for whether anything works.

READ FIRST, IN THIS ORDER (do not skip)
1. docs/vfx/README.md
2. docs/vfx/01_VFX_PRODUCTION_OVERVIEW.md: architecture (verified), ownership, art direction, reusable VFX library spec, budgets, tool workflow, production process, testing protocol
3. docs/vfx/02_MOVE_INVENTORY.md: every move and its status (context only; don't build them yet)
4. docs/vfx/03_PILOT_EMBER_PHOENIX_RISE.md: your task right now
5. docs/vfx/04_ASSET_AND_INTEGRATION_MANIFEST.md: you must fill this in
6. Reference: MOVES_HANDOFF.md (repo root) for every move's numbers and visual concept; ANIMATION_PROMPTS.md for animation rules; CLAUDE.md for project rules.
Items in the docs are tagged [VERIFIED] (true in the project today) or [PROPOSED] (a recommendation; it may not exist yet). Never call a [PROPOSED] function as if it exists. Build it, or note that it's missing.

THEN INSPECT THE REAL PROJECT BEFORE WRITING CODE
- Read scripts/ClientModules/ClientModules/CombatFX.luau (effect registry, Kit helpers, THEMES palettes, Ember's bespoke EmberJab/EmberFireball/EmberDash = your quality floor and fire style reference) and MoveFX.luau (server-event visuals, Override, StatusLook, the MoveEffects loader in MoveFX.Start).
- Read Poses.luau (pose player; Poses.Named / Poses.Play / Poses.For) and the clip list in PoseData.luau (generated, ~500 KB: read only the headers). Read Sounds.luau (IDS + Sounds.Event).
- Read the pilot's data row in scripts/Shared/Shared/Config/Abilities.luau (Ember Skills C) and the server code that resolves it: scripts/Services/Services/CombatMechanics.luau (Line, Linger). Read only. Don't edit.
- Connect to Studio: call list_roblox_studios (ids change every time Studio restarts) and confirm the place. Check which other tools you actually have (Blender MCP? a VFX editor MCP?). Verify each one responds and that its output can actually become Roblox instances or assets before relying on it. If a tool is missing, use the Roblox-native fallback in 01 §6 and say so in the manifest.

WHAT TO BUILD NOW (pilot only; stop for review afterwards)
A. The first version of the shared client VFX library described in 01 §4 (ClientModules/VFX/VFXCore, VFXCamera, VFXParts, VFXEmitters, VFXAssets). Keep it small: only what the pilot needs, but designed to scale to ~46 moves (pooling, deterministic timelines, quality tiers High/Medium/Low, distance LOD, guaranteed cleanup, caster-only camera effects with capped shake/flash).
B. The pilot effect "Phoenix Rise" (Effect id EmberPhoenixRise) per docs/vfx/03_PILOT_EMBER_PHOENIX_RISE.md:
   - New ModuleScript StarterPlayer.StarterPlayerScripts.ClientModules.MoveEffects.Ember (create the MoveEffects Folder; disk path scripts/ClientModules/ClientModules/MoveEffects/Ember.luau). After creating it, CHECK in Studio that Script Sync created the Folder + ModuleScript. If not, create them in Studio.
   - CombatFX.Register("EmberPhoenixRise", fn) for the cast (pose, hand fire, ground-crack telegraph, eruption at 0.30 s, the phoenix flying the FULL 45-stud lane, exit feather burst).
   - MoveFX.Override("Linger", "EmberPhoenixRise", fn) for the 3 s burning lane, drawn from the server's event data so it matches the hitbox exactly. Don't override "Linger","*".
   - A custom low-poly phoenix mesh (Blender if available, otherwise a Roblox-native fallback), stored as a template under ReplicatedStorage.Assets.VFX.Ember.EmberPhoenixRise.
   - Animation: use the verified interim pose Poses.Named(character, "GroundSlam") (impact 0.32 s) right away. Optionally author the custom clip Ember_PhoenixRise (impact 0.30 s) with the Blender → FBX → tools/fbx2poses.py pipeline, writing ONLY to a NEW scripts/ClientModules/ClientModules/PoseDataVFX.luau. NEVER overwrite PoseData.luau: its 26 source FBXs are not in the repo.
C. Fill in docs/vfx/04_ASSET_AND_INTEGRATION_MANIFEST.md: every module, template path, real asset id, pose clip, measured budget, test result, screenshot path, known issue, and any "Requests to Claude".

QUALITY BAR
Spectacular, anime-inspired, instantly readable, and still a stylized Roblox look. Lead with a bold silhouette (the phoenix), strong anticipation → fast release → punchy impact → satisfying aftermath, layered shockwaves and light, restrained particles, and a footprint that matches the hitbox. It must clearly belong to the Ember family (same fire palette and style as EmberFireball/EmberDash) while raising the bar. No generic particle spam, no realistic textures, no strobing, flashes ≤ 0.35 alpha, camera effects only for the caster and only through VFXCamera.

HARD RULES
- Never edit gameplay: Config/Abilities, CombatService, CombatMechanics, EnemyService, CombatController, SprintController, Net, the Bootstrap scripts, the internals of CombatFX.Play/fallback/Register, the MoveFX dispatch/loader, or PoseData.luau. If you need a change there (a timing tweak, an exported helper, loading PoseDataVFX, FOV integration with SprintController), write it under "Requests to Claude" in the manifest and keep going with a workaround.
- Client-only, cosmetic only. Every effect part: Anchored, CanCollide=false, CanQuery=false, CanTouch=false, parented under CombatFX.Folder() (workspace.LocalFX). No server Scripts, no RemoteEvents.
- Timing must match the data (server hit + lane start at 0.30 s; lane 45 × 10 studs, 3 s; cast lock 0.35 s). Read the numbers from ctx.Ability / the event data, never hard-code copies.
- StreamingEnabled is on: never assume a part exists on the client; use WaitForChild or nil checks.
- Luau style: --!strict, match the surrounding code, and NEVER put code after a "--" comment on the same line (it once broke the whole client).
- Any free/toolbox model must be scanned for Scripts/LocalScripts/ModuleScripts before use (the original map shipped malware). Prefer your own assets.
- Never invent asset ids, function names, paths or results. No placeholder presented as finished. If something isn't done or wasn't tested, say so plainly.
- Any UI text you add uses the FredokaOne font only.

TESTING (Studio is the judge; see 01 §7.3 for the full checklist)
1. Before Play: in ReplicatedStorage.Shared.Config.GameSettings set DataStoreName = "PlayerData_movetest". AFTER testing, set it back to exactly "PlayerData_v1" and confirm.
2. Play. In the server command bar run game.Players:GetPlayers()[1]:SetAttribute("EquippedFruit", "Ember"). Walk (or teleport) into Zone 1, Verdant Meadows (around 419, 55, 529), where enemies spawn. Press C, or from the client: game.ReplicatedStorage.Shared.Remotes.UseAbility:FireServer("C", x, y, z).
3. Check: 0 Output errors; the phoenix reaches enemies as damage numbers appear; the full 45-stud flight even at short aim; lane flames match the hitbox (4 studs off center = inside, 8 studs = outside); full cleanup (workspace.LocalFX back to its previous child count) after 10 repeated casts; two overlapping casts stay independent; the other-player path (CombatFX.Play with isLocal=false, origin without +1.2) never moves the camera; resetting the character mid-cast still cleans up; front/side/top/behind camera angles and with camera lock (Ctrl); the phone emulator at the Low tier stays readable; budget within Signature limits (≤ 40 parts, ≤ 4 emitters, ≤ 2 lights on High). Take screenshots, including Phoenix Rise next to Ember's Fireball and Blazing Dash.
4. Edits made during Play don't apply until you restart Play. Re-test after every edit.

DELIVERABLE + STOP
When the pilot passes your tests, set its manifest status to "Ready for review", summarize what you built (files, Studio paths, assets, measured budgets, what you could and couldn't verify, Requests to Claude), and STOP. Don't start other moves. The owner reviews the pilot in Studio and may ask for revisions. After approval, the same pipeline and library will be used for the remaining moves, wave by wave, from new briefs that Claude writes.
````
