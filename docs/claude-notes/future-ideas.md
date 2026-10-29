---
name: future-ideas
description: "The user's queued feature ideas for Grow a Fruit (achievement currency, fruit awakenings via trials, PvP colosseum, crafting/DNA, trading) and my input on each"
metadata:
  node_type: memory
  type: project
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-21T23:36:40.540Z
---

Ideas the user raised on 2026-10-21 for [[project-grow-a-fruit]]. Not built yet; quests, NPCs and the bigger hub came first. See [[design-decisions]] for the pacing philosophy they serve.

- **BUILT 2026-10-21:** achievements + Medals (Hall of Fame board behind the shop, Medal Shop with Curator Goldie). The user wants features like this as physical places in the hub (boards/NPCs), and is fine with expanding the hub, but **never leave objects lying in the middle of open areas**: place things along edges or on their own plazas.
- **Achievements + achievement currency (original idea):** a currency earned only from achievements, spent on things that normally cost Robux (e.g. extra plant slots) if you save up. My input: price items so a free player earns one in ~2–3 weeks. Never sell the currency for Robux. Avoid luck items in that shop (paid-random-items policy).
- **Fruit awakenings via trials:** NPCs in zone structures (the camp huts were built with interiors for this) send you to a trial. You must own the fruit being awakened. In the trial you lose your combat and movement moves and get one special trial move (e.g. Light = 5 s invisibility, 5 s cooldown, a stealth course where you must not be spotted). Completing it gives a passive to all fruits of that type (e.g. Light: at ≤5% HP go invisible for 10 s). Trials also count as side quests.
- **PvP / colosseum:** later, once dodging and combat maneuvering exist.
- **Crafting, plant DNA / combos, trading of limited plants:** optional grinder content, never required to progress.

**Why:** the user wants many optional side activities so zones don't feel like mindless grinding, while keeping core progress casual-friendly.
**How to apply:** when building these, reuse Structures/TownGen (huts, NpcSpot parts), the Quests system (trials as quest kinds) and Config-driven scaling.
