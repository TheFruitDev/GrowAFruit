---
name: ui-garden-bed-style
description: "The user's required UI look (2026-10-24 PDF mockups): dirt + grass windows, vine chat box, FredokaOne only, pets/store layouts, tutorial guidance rules"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-23T18:32:23.538Z
---

Every window/popup = semi-transparent brown dirt body under a solid green grass banner (texture subtle, "not too much"). Built once in UIKit.GardenPanel; never restyle per window. HUD (side buttons, top bar, hotbar, cash) keeps its bright look. One font for the whole game: FredokaOne (the user picked it from in-game samples; no Arcade/Gotham anywhere).

- Chat box: dirt + green vine border with a few flowers and thorns, NPC portrait shoulders-up on the left, text on the right.
- Pets UI: banner = PETS, name search, paw equipped x/y with + (Robux slot pass), backpack storage x/y with + (Robux +50, repeatable); tiles sorted equipped first (check badge) then rarest. Natural upgrades come from Pet Keeper Pip for tokens.
- Store: basket + STORE, flowers/tree decor on the banner; order Bundles (full width, stacked) > Passes > Currency (cash, then pet tokens) > Codes. Future event bundles (e.g. yin-yang fruit) go in Bundles.
- Tutorial: teach the top-bar Garden/Shop teleport buttons with an arrow instead of walking; exactly ONE marker ("!") over a target plus a ground arrow trail, never two markers.

**Why:** the user reviewed the game and drew mockups; they want a consistent, immersive garden feel and clean guidance for kids.
**How to apply:** any new window/popup must use UIKit.Window/Popup and FredokaOne; new guidance uses the "!" + trail pattern. Related: [[image-upload-workflow]], [[project-grow-a-fruit]]
