---
name: studio-playtest-gotchas
description: "Non-obvious Studio playtest traps that broke the game UI (viewport size at start, edits during Play)"
metadata:
  node_type: memory
  type: project
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-25T23:42:03.487Z
---

- In Studio playtests the client viewport reads 1x1, then a half-height size (e.g. 1791x546) for 0.8-1.5 s, then the real size. UIKit's phone/desktop check therefore waits 2.5 s for a stable size in Studio, and HUD pieces use UIKit.WatchCompact to re-layout. Don't shorten that wait.
- Script edits made while a playtest is running are not exercised by that test. Always restart Play and check that PlayerGui has ~22 ScreenGuis and the console has no errors. A mid-line `--` comment once broke EnemyViewController and killed the whole client UI and powers.

**Why:** both slipped past my tests and the user saw a broken game (2026-10-25).
**How to apply:** after any client edit, stop/start Play and verify the GUI count + console; never put code after a `--` comment on the same line.

Related: [[project-grow-a-fruit]]
