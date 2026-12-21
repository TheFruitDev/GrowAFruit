# START HERE: onboarding for a new Claude session

This page gets a fresh Claude Code session (on the Windows desktop or the MacBook) up to speed fast. Read it fully, then the files it points to. **Keep the "Current status" section true.** Update it at the end of every session (see "Logging rules").

_Last updated: 2026-12-21 by Claude (Windows desktop). Switching to RoAutomation on the MacBook? Give it `docs/HANDOFF_ROAUTOMATION.md`._

---

## 1. The project in 60 seconds

- **What:** "Grow a Fruit for Power" (working title), a **commercial Roblox game** built to earn Robux. Retention and an addictive collection loop matter most.
- **Loop:** you grow fruit trees on your garden plot. Trees earn cash per second and grow fruit with random weight and mutation rolls. You **eat a fruit to get its power** (one at a time). Then you fight personal PvE enemies and zone bosses through **8 biome zones** (meadow → desert → swamp → tundra → volcano → crystal caves → sky islands → space), earning cash, seeds, pet tokens and boss fruits.
- **Content:** 23 fruits in 7 rarities (Common, Uncommon, Rare, Epic, Legendary, Mythic, Secret; 15 shop fruits + 8 boss fruits), each a combat kit. Also quests + tutorial, a witch with potions, pets and eggs, 3 trials (Fire, Prism, Cosmos), gardening packs, upgrades, achievements, a Robux store, leaderboards.
- **Look:** bright stylized low-poly. The UI is a "garden bed" style (dirt panels, grass trim, vines) in the **FredokaOne font only**.
- **Where the game lives:** Roblox Studio place **"grow a fruit" (placeId 120415389439375)**, saved in Roblox's cloud. **This repo is not the game.** It holds the script mirror, docs, tools and art.

## 2. People and roles

- **Owner** (GitHub `TheFruitDev`): designer and art director, an equal partner. New-ish to Roblox dev, so explain risks plainly.
  - Routine building and editing are pre-approved. Discuss major design changes first.
  - Credits are limited: be efficient.
  - Report exactly what changed.
- **Claude Code (you):** lead programmer and technical director. You own gameplay, server logic, data, UI scripting, integration, and the docs.
- **Codex:** animation and VFX developer. Works from `docs/vfx/`. Never touches gameplay code; asks Claude through "Requests to Claude" in `docs/vfx/04_ASSET_AND_INTEGRATION_MANIFEST.md`.

## 3. Read these next (in order)

1. `CLAUDE.md`: project rules (short, mandatory).
2. `docs/claude-notes/`: Claude's memory notes from earlier sessions (design decisions, working style, gotchas, roadmap). Claude's memory does **not** sync between computers; this folder is the copy.
3. `DEVLOG.md`, especially the last 3–4 entries under "Completed Features" (newest at the bottom of that section), then "In-Progress", "Known Bugs / Issues", "Design Decisions", "Next Steps".
4. `DEVELOPMENT_PLAN.md`: approved direction, architecture and balance (older; the DEVLOG wins where they differ).
5. Only for combat/VFX work: `MOVES_HANDOFF.md` and `docs/vfx/README.md`.

## 4. Current status (keep this updated)

**Done and playtested:**
- garden v2 (plots, trees with 3 fruit slots, storage, selling, likes/leaderboards)
- all 8 zones with unique enemies and bosses
- upgrades, quests + tutorial, witch/potions, pets/eggs, 3 trials, gardening packs, achievements
- Robux store + gifts
- dodge roll + hover speed
- HUD cleanup

**Last big feature, the fruit move overhaul (2026-10-28):**
- **Move counts:** Common 2 / Uncommon 3 / Rare 4 / Epic 4 (stronger) / Legendary 5 (F mini-ultimate) / Mythic 5 (F + an 8 s Form) / Secret 6 (G ultimate with a meter that freezes enemies).
- All gameplay logic is built and tested. Every new move shows a placeholder look.
- Code: `Config/Abilities`, `CombatService`, `CombatMechanics`, `EnemyService`, client `CombatFX` + `MoveFX`.

**In progress:**
- **Phoenix Rise visually approved by the owner (2026-11-03)**, including the continuous ragged scorch trail. Real mesh IDs, source files, results and unverified release checks are now in `docs/vfx/04_ASSET_AND_INTEGRATION_MANIFEST.md`.
- **Bubble C "Bubble Trap": first version ready for owner review.** New `MoveEffects/Bubble`, `VFX/VFXBubble`, `VFX/BubblePose`; shared Part acquisition resets Name/Reflectance. Actual hit/lift/crash and High/Medium/Low cleanup passed. No gameplay/core edits. Working brief: `docs/vfx/06_WAVE_A_BUBBLE_TRAP_BRIEF.md` (Codex-derived from existing handoff).
- **Claude integration still pending:** answer the manifest requests, especially Floating source metadata and future VFX/reduced-motion settings. PoseDataVFX is played directly; no FOV integration is needed. Review remaining phone-performance/network/camera-matrix gaps before launch. Do not start Syrup until Bubble Trap owner review.
- **Syrup C "Bee Swarm"** (`MoveEffects/Syrup.luau`): ready for owner review (2026-11-08). **Also present but undocumented:** a Bubble X "Foam Geyser" effect (`BubbleFoamGeyser`; Bubble X's Effect id changed in Abilities) and a dodge-roll visual (`VFX/VFXDodge`, hooked in HoverController). Claude hasn't code-reviewed any Codex changes yet.
- Handoff source/test bundles: `docs/vfx/assets/PhoenixRise/` and `docs/vfx/assets/BubbleTrap/`. Studio left in Edit with default viewport and PlayerData_v1 restored. No place published.

**Open items / known gaps:**
- Moves for Gravity, Tempest, Aurora, Gem and Thunderbird haven't been fired one by one in a test (same code paths as tested moves).
- The 7-button move bar hasn't been checked on a phone screen.
- The Fruits `Role` texts still describe the old kits.
- Royal (Gem) fruit model imports gray. The textures are uploaded; see DEVLOG 2026-10-28.
- Asteroid.png / Gravity.png naming question (CLAUDE.md).
- Before launch:
  - real pass/product ids in `Config/Monetization` (all 0 now)
  - `Players.MaxPlayers = 8`
  - change `GameSettings.DataStoreName` so launch starts fresh

## 5. Repo map

```
CLAUDE.md                 project rules (read every session)
DEVLOG.md                 full history + status (update every session)
DEVELOPMENT_PLAN.md       original approved plan
MOVES_HANDOFF.md          every fruit move: numbers + visual concept
ANIMATION_PROMPTS.md      rules + prompts for Blender animations (R15, 30 fps, no root motion)
CODEX_PET_PROMPT.md       earlier Codex prompt for pet models
SETUP_MAC.md              how the MacBook gets the repo (light clone without art)
docs/START_HERE.md        this page
docs/claude-notes/        Claude memory copy (index: MEMORY.md)
docs/vfx/                 Codex VFX handoff (overview, inventory, pilot brief, manifest, prompt)
scripts/                  two-way Studio Script Sync mirror (see §6)
tools/fbx2poses.py        Blender FBX → Luau pose data converter (+ r15_rest.json)
3D gen/ Milestones/ Seed Images/   art + place backups (.rbxl); skipped on the Mac's light clone
```

## 6. How the code is organized (Studio ↔ `scripts/`)

| Studio location | Disk (`scripts/…`) | What |
|---|---|---|
| `ServerScriptService.Services` | `Services/Services/*.luau` | 25 server modules. Boot order lives in the Bootstrap `ORDER` list: Announcement, Cash, Base, Income, Garden, Power, Combat, Enemy, Zone, Upgrade, Quest, Achievement, Gift, Pet, Witch, Trial, Pack, Chest, Shop, Leaderboard, Monetization, Data. Each has `Init()` then `Start()`. `CombatMechanics` and `EnemyMoves` are helper modules (required by Combat/Enemy, not in `ORDER`). `StageService` is legacy (the old private-arena stages) and isn't booted |
| `StarterPlayer.StarterPlayerScripts.Controllers` | `Controllers/Controllers/*.luau` | client controllers (HUD, Combat, Garden, Pets, Quests, ...), same Init/Start pattern |
| `StarterPlayer.StarterPlayerScripts.ClientModules` | `ClientModules/ClientModules/*.luau` | UIKit (all UI building), CombatFX, MoveFX, Poses/PoseData, Sounds, PetModels, Codex's VFX/ and MoveEffects/ |
| `ReplicatedStorage.Shared` | `Shared/Shared/` | `Net` (all remotes, defined by name), `Economy`, `RNG`, `EnemyModels`, `Util/Signal`, and **`Config/*`**: every tunable number (Abilities, Fruits, Zones, Enemies, Upgrades, Quests, Pets, Trials, Monetization, GameSettings...) |
| `ServerScriptService` Bootstrap, `StarterPlayerScripts` ClientBootstrap | `_manual-backups/` | **Not synced.** Edit them in Studio with execute_luau, then mirror the change into `_manual-backups/` by hand |
| `ServerStorage.DevHook` (BindableFunction) | (inside Bootstrap) | Studio-only test hook: `AddCash`, `GetData`, `SetUpgrade`, `GivePet`, `GiveSeed`, `FinishGrowing`, `NextMutation`, `SetBossKills`, `GrantPass`, `GiveBossFruit`, `AcceptQuest`, `SimulateOffline`, … (full list in the Bootstrap) |
| `ServerStorage.Tools.WorldGen` | — | seeded world generator (`BuildAll()`). In execute_luau use `require(WorldGen:Clone())` |

Player data uses **ProfileStore** (session-locked) through `DataService`. Everything is **server-authoritative**: clients send intents over `Net`, and the server validates.

## 7. Tools and how to work

- **Roblox Studio MCP** (tools `mcp__Roblox_Studio__*`): run `list_roblox_studios` first every session, because ids change when Studio restarts. `execute_luau` runs in Edit, Server or Client datamodels.
- **Script Sync is two-way:** edit `scripts/` on disk with normal file tools and it lands in Studio (and the other way round). Before pressing Play, check that Studio's Source actually picked up a disk edit.
- **Git:**
  - `git pull` at the start, then commit and push at the end of every session (detailed messages, see §9).
  - Never work on both computers at once.
  - Repo: `TheFruitDev/GrowAFruit` (private).
- **Images:** Studio's `upload_image` only takes http URLs. Serve a local folder with `python -m http.server 8765 --bind 127.0.0.1` (see `docs/claude-notes/image-upload-workflow.md`).
- **3D:** Studio `generate_mesh` works only in Edit mode. Mascot/toy wording passes moderation better.

## 8. Testing recipe and gotchas

**Testing**
- **Never test on real data.** Before Play, set `GameSettings.DataStoreName = "PlayerData_movetest"` (or similar). **Set it back to exactly `"PlayerData_v1"` afterwards** and confirm on disk. Renaming it for real wipes everyone's progress.
- Start and stop Play with `start_stop_play`. After every client edit, **restart Play**: edits made during Play aren't exercised.
- A healthy client has about 22 ScreenGuis in PlayerGui, and Output shows `[Bootstrap] 22 services started` with 0 errors.
- In execute_luau, `require`-ing a service gives a **fresh copy**, not the live one. Use the `DevHook` to drive live services.
- Background threads (`task.spawn`) started by an execute_luau call can die when the call returns. Keep each test inside one call (under ~2 minutes), or store results in `_G`.
- `Net.Send` doesn't work from a command context. Fire the remote directly: `game.ReplicatedStorage.Shared.Remotes.<Name>:FireServer(...)`.
- Zone 1 enemies spawn around `419, 55, 529`. Set a fruit with `player:SetAttribute("EquippedFruit", "<Fruit>")` (server). Move cooldowns are per key, not per fruit.

**Gotchas that broke the game before**
- **Never put code after a `--` comment on the same line.** It once killed the whole client UI.
- Tuple-style table types like `{ { string, number } }` are a parse error that breaks every script requiring that module.
- `(x):y()` at the start of a line right after a plain statement is a Luau parse error.
- With **StreamingEnabled** on, never assume a part exists on the client; use `WaitForChild` / nil checks.
- BillboardGuis must not sit inside a ScreenGui. ProximityPrompts and BillboardGuis are made client-side.
- At Play start the Studio viewport is half-height for about 1 s. UIKit waits 2.5 s before choosing the phone/desktop layout. Don't shorten that.
- Scan any free/toolbox model for scripts before keeping it. The original map shipped malware.
- **Roblox paid-random-items policy:** show odds and disclose luck numbers, and hide cash packs and luck products from PolicyService-restricted players.

## 9. Logging rules (required, because sessions move between computers)

**Every session ends with all three:**

1. **DEVLOG.md:** a new `###` entry under "Completed Features" (dated, with the machine name), detailed enough that a Claude with **zero context** could continue:
   - **Goal / request:** what the owner asked for, quoted or close to it.
   - **What changed, per file:** the path, and what and why (function names, new Config fields, new remotes or attributes).
   - **Studio-only changes:** instances added or moved, with paths. These are not in git.
   - **How it was tested:** the exact steps, and what was observed (numbers, errors, screenshots).
   - **Not done / not tested / known issues.**
   - **Decisions made with the owner.** Also add them to the Design Decisions table.
   - **Next step:** what the next session should do first.

   Also refresh "In-Progress", "Known Bugs / Issues" and "Next Steps" so they stay true.
2. **docs/START_HERE.md §4 "Current status":** update it, and the `_Last updated_` line.
3. **Git commit + push**, with a detailed message:
   - a summary line
   - a blank line
   - bullets per area (server / client / config / docs / Studio-only)
   - a "Tested:" line and a "Not done:" line
   - end with the Co-Authored-By line

Also: if you save or change a Claude memory note, copy it into `docs/claude-notes/` (and its `MEMORY.md` index) in the same commit.
