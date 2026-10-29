# VFX & Animation Production (Codex handoff)

Collaboration: **Claude Code** builds the gameplay. **Codex** builds the animations and visual effects. **The owner** reviews and approves.

| File | What it is | Who uses it |
|---|---|---|
| `01_VFX_PRODUCTION_OVERVIEW.md` | Verified architecture, ownership, art direction, reusable VFX library spec, budgets, tool workflow, production waves, testing protocol | Everyone, read first |
| `02_MOVE_INVENTORY.md` | All 115 moves: which 46 need VFX, gameplay/visual status, production wave, server events used | Planning |
| `03_PILOT_EMBER_PHOENIX_RISE.md` | Implementation-ready brief for the pilot move | Codex, now |
| `04_ASSET_AND_INTEGRATION_MANIFEST.md` | What Codex created + test results + requests to Claude | Codex writes, Claude integrates |
| `05_CODEX_PROMPT.md` | Ready-to-paste prompt that starts Codex on the pilot | Owner pastes into Codex |
| `../../MOVES_HANDOFF.md` | Per-move numbers + a short visual concept for every move (the earlier spec) | Reference for later waves |

Workflow:

1. Codex builds the pilot and the shared library, then fills in the manifest.
2. The owner reviews in Studio. Revisions as needed.
3. Claude integrates the requests.
4. Claude writes the next wave's briefs in the pilot format.
5. Repeat.
