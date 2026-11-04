---
name: detailed-logging-two-machines
description: "Owner works on Windows desktop + MacBook via GitHub (TheFruitDev/GrowAFruit); every session must end with a very detailed DEVLOG entry, START_HERE status update and detailed commit+push"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-11-04T02:40:58.743Z
---

Since 2026-11-03 the owner works from two computers (Windows desktop + MacBook), synced through the private GitHub repo `TheFruitDev/GrowAFruit`. Claude memory does not sync between them. The repo copy in `docs/claude-notes/` and the onboarding page `docs/START_HERE.md` carry the context.

Every session must:
1. start with `git pull`
2. end with a **very detailed** DEVLOG entry: goal, per-file changes, Studio-only changes, exact tests and results, what's not done, decisions, next step; plus refreshed In-Progress / Known Bugs / Next Steps
3. update START_HERE §4 "Current status" and its date line
4. commit and push with a detailed message: summary, per-area bullets, "Tested:", "Not done:", Co-Authored-By

When a memory note is saved or changed, copy it into `docs/claude-notes/` (and its MEMORY.md) in the same commit.

**Why:** The owner said the next session (often on the other machine) won't have this conversation's context, so the written record has to be enough on its own.
**How to apply:** Treat the DEVLOG/START_HERE/commit trio as part of "done" for every task. Never work on both machines at once. Related: [[project-grow-a-fruit]], [[user-working-style]].
