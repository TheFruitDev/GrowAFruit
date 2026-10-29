---
name: image-upload-workflow
description: "How to get user-made images (ChatGPT seed art etc.) into Roblox via Studio MCP, and the user's art preferences for UI"
metadata:
  node_type: memory
  type: reference
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-20T17:28:49.048Z
---

Studio MCP upload_image only takes http URLs. Workflow: convert to PNG (PIL, make white background transparent) in scratchpad/img, run `python -m http.server 8765 --bind 127.0.0.1` in the background, then upload_image with http://localhost:8765/<file>. Returns rbxassetid (Image type); it may stay blank until Roblox moderation passes.

generate_mesh fails while Studio is in Play mode ("should only be called from the server"); stop play first. Words like money/dollar can fail; "paper bills" passes.

User UI preferences (2026-10-20): static icons everywhere, animation only for big featured packs (starter/event packs); no reusing fruit models as generic icons; seed shop shows seeds (ChatGPT images), not the fruit. Seed art goes in Config/SeedImages.luau. Related: [[project-grow-a-fruit]]
