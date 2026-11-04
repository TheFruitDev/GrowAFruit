# Grow a Fruit for Power — project notes for Claude

Commercial Roblox game (working title). The game itself lives in Roblox Studio (place "grow a fruit", placeId 120415389439375), edited directly through the Roblox Studio MCP. This folder holds the docs, concept art, and script backups (`scripts/` is kept in sync automatically by Studio Script Sync; `scripts/_manual-backups/` has the two Bootstrap scripts).

This folder is the GitHub repo `TheFruitDev/GrowAFruit` (private), shared between the owner's Windows desktop and MacBook. Pull before working; commit and push at the end of a session. The Roblox place itself lives in Roblox's cloud, not in git.

**New session or other computer? Read `docs/START_HERE.md` first**: current status, code map, testing recipe, gotchas.

**Logging is detailed, every session** (the next session may be on the other computer with zero context). End each session with:
1. a DEVLOG entry: goal, per-file changes, Studio-only changes, how it was tested and the results, what's not done, decisions, next step; plus refreshed In-Progress / Known Bugs / Next Steps
2. an update to START_HERE §4 "Current status"
3. a commit + push with a detailed message: bullets per area, plus "Tested:" and "Not done:" lines

Full rules: `docs/START_HERE.md` §9.

Read these first, every session:
- `docs/claude-notes/`: Claude's memory notes (project history, decisions, working style). Read them when this machine's Claude memory is empty, and keep them updated when memory changes
- `DEVELOPMENT_PLAN.md`: approved direction, architecture, balance numbers, roadmap
- `DEVLOG.md`: what's done, in progress, known bugs, design decisions, security log. **Update it after every work session.**

Folder contents:
- `3D gen/Images/`: the user's 15 fruit concept images (file names differ from game names: Wood=Sprout, Rock=Stone, FIre=Ember, Honey=Syrup, Ice=Frost, Electricity=Volt, Poison.png=Echo, Riptide.png=Tempest. Open question: the Asteroid.png model was set up as **Gravity** (rings + orbiting chunks matches the brief's Gravity), while Gravity.png matches the brief's Rift; waiting on the user)
- Fruit 3D models live in Studio at `ReplicatedStorage.Assets.FruitModels` (10 imported; Sprout, Ember, Bubble, Volt, Rift still missing). The user makes them; placeholders fill the gaps automatically.

Working rules:
- Server-authoritative everything. All tunable numbers go in `ReplicatedStorage/Shared/Config`, never hard-coded.
- Build one feature at a time, test it in a Studio playtest, and report exactly what changed.
- Discuss major design changes before making them. Routine building and editing are pre-approved.
- Studio connection IDs change when Studio restarts: call list_roblox_studios first.
- With StreamingEnabled, never assume a part exists on the client at startup (use WaitForChild or service-level events like ProximityPromptService.PromptTriggered).
- Scan any inserted free model for scripts before keeping it (the original map shipped with malware).
- Respect Roblox's paid-random-items policy: show mutation odds in the shop, disclose luck-boost numbers, hide cash packs and luck products from PolicyService-restricted players (DEVELOPMENT_PLAN §8).
