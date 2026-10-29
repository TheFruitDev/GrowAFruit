---
name: design-decisions
description: "Confirmed design rulings for Grow a Fruit for Power — greenhouse/capsule-pot model, cash per second, shop restock, rarities, PvE"
metadata:
  node_type: memory
  type: project
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-21T23:19:24.560Z
---

Confirmed by the user on 2026-10-18 for [[project-grow-a-fruit]]. The authoritative copy is DEVELOPMENT_PLAN.md v2 in the project folder.

- **Greenhouse model (the core):** the base is a lab/greenhouse with capsule pots, and you expand the base to get more pots. A seed grows into a bonsai-sized plant in a pot, and each plant earns **cash per second** (Steal a Brainrot style). Pluck the fruit → you **must eat it immediately** (it can't be carried) → you get its moves. Unequip → the fruit goes back onto its plant. One equipped at a time. The user will make a custom eating animation later. This replaces the brief's Power Library, Mystery Seeds and loose fruit inventory.
- **Shop:** all 15 fruits are sold, Grow-a-Garden style: a 5-minute restock where each fruit has its own in-stock chance and quantity, and Legendary/Mythic are very rarely in stock.
- **Rarities:** brief names and grading (3 Common, 3 Uncommon, 3 Rare, 3 Epic, 2 Legendary = Gravity and Tempest, 1 Mythic = Eclipse), plus a new top tier **Secret**, obtainable only from late-game bosses and random server events (no Secret fruits designed yet).
- **Boss drops:** postponed; the user will design them.
- **Mutations:** raise value (now cash/sec) and give a small combat bonus, "nothing too crazy."
- **PvE only for now**, with a possible PvP arena after the MVP. **Launch with 3 zones.**
- **Art:** the user makes the fruit models; we use swappable placeholders.
- **Persistence:** ProfileStore. **Workflow:** I build directly in Studio via MCP and mirror scripts to `src/` as a backup.
- Answered 2026-10-18: selling a plant loses its power (removed too if it's the equipped one; the sell menu lists base plants). A plant earns the same cash/sec whether or not its fruit is eaten (it becomes a bare bush). Offline income has an 8 h base cap, raised by zone clears and a game pass. Cash packs are sold. The currency is **Cash ($)**.
- **Launch scope revised: publish with 4–5 zones.** The user does not want to rush.
- Planned: **plant storage** for grown plants (details TBD). The schema saves plants by UID separately from pots.
- **Animation strategy** (plan §11): a shared library of ~15 animations; uniqueness comes from VFX/sound/camera, scaling with rarity, with Mythic getting a cutscene ultimate. I build the framework + VFX + draft animations. The user uses Roblox Animation Capture (video→R15) and/or commissions Legendary/Mythic animations. Build 3 fruits end-to-end first (Common, Rare, Eclipse).

- **2026-10-19 redesign (agreed and BUILT as Garden v2 stages 1–4).** It supersedes the greenhouse, capsule and "fruit returns to plant" rules above.
  - **Plots:** open Grow-a-Garden-style plots where you plant wherever you like (no fixed pots).
  - **Income:** tycoon-style combined income from all plants, collected at once.
  - **Eating:** an eaten fruit is consumed. The fruit then **regrows** and re-rolls its **weight** (cosmetic size, no stats) and its **mutation**.
  - **Plant income** comes from the **best mutation that plant ever grew**.
  - **Fruit storage:** start with 1 slot, earn 2–3 more through progression, buy more with Robux. Players can **carry several fruits** to swap powers mid-fight.
  - **Approved extras:** server announcements for great rolls, heaviest-fruit leaderboards, inspecting other players' plants, and a "Like this base" button.
  - **Planned:** a Robux "steal" feature that takes someone's fruit for a limited time.
  - **Fruit names:** use the brief's names. Update 2026-10-20: the user delivered a separate Rift model, so the existing 'Gravity' model stays Gravity. All 15 fruit models are done.
  - **The user is making seed models.**
  - **More decisions (same day):**
    - **Trees:** each tree has **3 fruit slots**, and each slot regrows with its own rolls.
    - **Steal:** gives a **temporary copy**; the victim never loses their fruit.
    - **Plot cosmetics:** later, not now; fundamentals first.
    - **Contextual UI:** no second hotbar while fighting. The garden hotbar shows on plots and the hub; in battle zones the move bar shows instead.
    - **Battle slots = fruit storage:** swapping powers puts the old fruit back into storage. Swapping mid-fight should be limited (no swaps during fights, or a long eat animation).
- **Zone gameplay (decided 2026-10-20):**
  - Open world is shared, but **enemies are personal**: each player has their own enemies and boss. No kill credit, no carrying.
  - **4–5 normal enemies per zone + 1 boss.** The boss spawns for a player when they enter that zone.
  - **All zones are always accessible (no hard gates).** If you haven't beaten the previous zone's boss, every enemy in the next zone aggros on you as soon as you step in. Harder, but possible.
  - The user wants nicer-looking enemies/bosses with basic animations made by me. They may also make rendered models (rig in Blender → FBX → Studio).
  - **After the user finishes the fruit models, the plants get redesigned:** smoother, less blocky, to match the polished fruit renders. Keep the ideas (sunflower for Syrup, ice under the Frost tree). The fruit models were finished on 2026-10-20, so this is now unblocked; confirm with the user before starting.

- **2026-10-20 economy + inventory rework (BUILT; supersedes plant income, storage window, eating):**
  - **Plants don't earn.** Income = selling fruit + enemy/boss kills (Grow-a-Garden style). Idle income only from **4 income capsules** at the plot front: capsule N unlocks after the Zone N boss, then is bought with cash; one fruit per capsule earns $/s (fruit rate x mutation x weight); take it out any time and it stops earning.
  - **Absorb, never lose fruit:** absorbing takes a fruit from the backpack; un-absorbing returns it.
  - **Inventory:** custom 9-slot hotbar + Minecraft-style backpack panel above it (only non-hotbar items); Roblox backpack disabled; no Fruits button.
  - **Battle slots:** start with 0; slot 1 bought with cash ($1M), slots 2-3 Robux passes. In combat you can only swap to battle-slot fruits (4 s absorb, damage cancels).

- **2026-10-21 long-term scaling philosophy (user, very important):**
  - Launch with 8 zones, then add a new zone (plus fruits) every 1–2 weeks. Later, new worlds with their own themes and currencies.
  - **No rebirth**: it conflicts with collecting and with what players keep.
  - Balance for **casual players** first (40+ h/week jobs or school), but not "zone 8 in 2 hours". Hardcore grinders and AFK players get **optional** extras that aren't required to progress: crafting, plant DNA/combos, trading limited plants.
  - The game must take time to beat or catch up, and stay interesting at the max zone.
  - **Pacing target: ~8 h of active play to REACH Zone 8** (the user rejected 23 h). Kids have short attention spans, there are many similar games, and with no side content yet long zones would be mindless grinding. Keep each zone short until side activities exist.
  - **The seed shop is ONE global stock shared by all servers**, so Luck must never give personal shop rerolls (decided 2026-10-21). Possible later idea: a personal reroll that keeps the global refresh timer.
  - Upgrades: zone-capped Strength/Health (x3 per 10 levels to match the 3x enemy scaling), Cash Boost, Luck, Garden Size, Speed (DEVELOPMENT_PLAN §4.6).

**Why:** These define the data schema and every system built on it.
**How to apply:** Check DEVELOPMENT_PLAN.md and DEVLOG.md before building; record new rulings in both.
