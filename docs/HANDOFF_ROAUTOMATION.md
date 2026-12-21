# Project handoff for the RoAutomation plan agent

_Written by Claude Code on 2026-12-21 (Windows desktop) from the repo, DEVLOG and Claude's design notes. Everything below is the state as of this date._

---

You are taking over development of my Roblox game **"Grow a Fruit for Power"** (working title). Until now it was built by Claude Code (gameplay, systems, UI, docs) and OpenAI Codex (animations and VFX only). I'm continuing on my MacBook with you. Read this whole brief before planning anything. It covers the game's purpose, every major system, the decisions we made (with reasons), the code layout, the rules that keep the game from breaking, and exactly where we left off.

## 0. Ground rules (please follow these)

1. **The game lives in Roblox Studio's cloud:** place **"grow a fruit"**, placeId **120415389439375**. My private GitHub repo **TheFruitDev/GrowAFruit** holds the script mirror, docs, tools and art, **not** the place.
2. **Read the repo docs if you can access the files:**
   - `docs/START_HERE.md` (onboarding, code map, testing recipe)
   - `DEVLOG.md`: full history; the newest entries are at the bottom of "Completed Features", followed by In-Progress, Known Bugs, Design Decisions and Next Steps
   - `docs/claude-notes/` (design notes)
   - `docs/vfx/` (the VFX pipeline)

   If this brief and DEVLOG disagree, DEVLOG's newest entries win.
3. **I'm the designer and an equal partner.** Routine building and editing are pre-approved. **Discuss major design changes with me first.** Explain risks plainly (I'm fairly new to Roblox dev). Report exactly what changed after each task.
4. **Build one feature at a time and test it in a Studio playtest** before calling it done.
5. **Server-authoritative everything.** Clients only send intents; the server validates. **Every tunable number goes in `ReplicatedStorage.Shared.Config`**, never hard-coded.
6. **Never test on real player data** (see §10). Never publish the place unless I ask.
7. **Keep the log detailed:** at the end of every session, add a detailed `DEVLOG.md` entry and update `docs/START_HERE.md` §4 "Current status". If you use git, commit and push with a detailed message (rules in START_HERE §9). The next session may be on a different computer or tool with no memory of this one.

---

## 1. What the game is

- **Genre / pitch:** a colorful, bouncy, anime-flavored **garden + fighting simulator** (Grow a Garden meets Blox Fruits / Anime Fighting Simulator energy, but kid-friendly and readable).
- **Goal:** a **commercial game that earns Robux**. Retention and an addictive **collection loop** matter most.
- **Audience:** kids and teens, often on phones, with short attention spans. Text stays short, guidance is visual, and moves are fast and easy.
- **Core fantasy:** grow rare, heavy, mutated fruit, **eat a fruit to gain its power**, and fight through 8 biome zones to collect rarer fruits, pets and passives.

## 2. Core loop and systems (all built and playtested)

1. **Garden plots.** Each player gets an open Grow-a-Garden-style plot and plants seeds anywhere (seed hotbar + placement preview; plant cap is upgradable).
   - Each plant is a **tree with 3 fruit slots**. Each slot regrows its fruit on its own and rolls a **weight** (cosmetic size; heavier sells for more) and a **mutation** (raises value plus a small combat bonus, "nothing too crazy").
2. **Seed shop:** **one global stock shared by all servers**, restocking every 5 minutes. All 15 shop fruits are sold; each fruit has its own in-stock chance and quantity, and Legendary/Mythic are very rarely in stock.
   - Because the stock is global, **Luck must never give personal shop rerolls**.
   - Mutation odds are shown in the shop (Roblox policy, §8).
3. **Money:** the currency is **Cash ($)**.
   - **Plants don't earn passively.** Income = **selling fruit** + **enemy/boss kills**.
   - Idle income only comes from **4 income capsules** at the front of the plot. Capsule N unlocks after the Zone N boss, then is bought with cash. One fruit in a capsule earns $/s (fruit rate × mutation × weight), and you can take it out any time.
4. **Inventory:** a custom **9-slot hotbar + Minecraft-style backpack** (backpack size upgraded to **150**). The Roblox backpack is disabled.
5. **Powers (absorb):** absorbing takes a fruit from your backpack and gives you its move kit; un-absorbing returns it. **You never lose a fruit. One power at a time.**
   - **Battle slots:** 0 at start. Slot 1 is bought with cash ($1M); slots 2–3 are Robux passes.
   - In combat you can only swap to battle-slot fruits, using a **4 s absorb that damage cancels**. No swaps during a boss fight.
6. **Zones:** **8 biome zones in one open, linear walkable world** (no portals):

   | # | Zone | Normal enemies | Boss | Boss fruit |
   |---|---|---|---|---|
   | 1 | Verdant Meadows | Sproutling, Seed Spitter, Thornback | Bramble King | Bramble |
   | 2 | Sunscorch Desert | Cactling, Dust Spitter, Sand Scorpion | Dune Wyrm | Dune |
   | 3 | Murkmire Swamp | Bogling, Toad Spitter, Croc Charger | Murk Hydra | Venom |
   | 4 | Frostbite Tundra | Frostling, Ice Archer, Yeti Charger | Frost Giant | Aurora |
   | 5 | Ember Peaks | Cinderling, Magma Spitter, Lava Ram | Volcano Golem | Magma |
   | 6 | Crystal Caverns | Shardling, Prism Turret, Geode Golem | Crystal Queen | Gem ("Royal") |
   | 7 | Skyreach Isles | Puffling, Storm Sprite, Sky Ram | Storm Roc | Thunderbird |
   | 8 | Celestial Expanse | Starling, Comet Caster, Meteor Beast | Void Emperor | Cosmic (Secret, about 0.4% drop) |

   - **The world is shared, but enemies are personal:** each player gets their own enemies and boss (no kill stealing or carrying).
   - Each zone has 4–5 normal enemies plus 1 boss, which spawns when you enter.
   - Enemy strength scales **×3 per zone** (zone scale 1, 3, 9 … 2187). Every zone has unique enemy kits and boss move sets with telegraphs.
   - **No hard gates:** you can walk anywhere, but if you haven't beaten the previous zone's boss, every enemy in the new zone aggros on you at once.
   - **Bosses drop SEEDS** (boss fruits are plantable and grow like others; rarer grows longer) plus a small chance of the fruit itself.
7. **Movement:**
   - Sprint: Shift.
   - Camera lock: Ctrl (over the shoulder).
   - **Hover:** hold Q for 1 s. Speed is an upgrade, and the player picks a level up to what they've bought, on a slider bar.
   - **Dodge roll:** tap Q. The server grants a short invulnerability (`DodgeUntil`) and owns the cooldown.
8. **Upgrades:**
   - Strength and Health, **zone-capped** (×3 per 10 levels, matching enemy scaling)
   - Cash Boost, Luck, Garden Size, Speed, Hover Speed
9. **Side systems:**
   - **Quests are discovered by talking to NPCs, never auto-given.** The only exception is Elder Bloom's intro popup, which leads to the "Getting Started" tutorial. Elder then gives one "beat the Zone N boss" quest per zone.
   - **NPC chat UI:** Undertale-style but colorful. Portrait plus short NPC lines only (no player replies), and the same box for every NPC.
   - **Tutorial guidance:** exactly ONE "!" marker over the target plus a ground arrow trail, never two markers. The top-bar Garden/Shop teleport buttons are taught with an arrow.
   - **Dailies:** reset at 12am EST (fixed, no daylight saving), with rewards scaled to progress. Finishing all of them gives a gardening pack whose seed matches your furthest zone.
   - **Pets** (Pet Keeper Pip, Zone 2):
     - Collect 50 pet tokens (from zone 2+ bosses; tokens are not consumed) to unlock eggs. Eggs are in zones 2/4/6/8, with 6 pets each (heal/damage/health/luck/money buffs).
     - The rarest pet of each egg **fights beside you** if your fruit's class matches (Z2 Nature, Z4 Brawler, Z6 Kicker, Z8 Mage).
     - Pet slots: 1 by default, the 2nd for tokens, the 3rd for Robux.
     - Egg prices are 25 / 90 / 230 / 600 tokens; slot 2 costs 300 tokens.
   - **Witch Hazel** (swamp hut):
     - Beat the Zone 3 boss and bring her a Venom fruit (Venom drops at 30% while her quest is active).
     - The reward is a choice of permanent +10% luck, damage or health.
     - She then unlocks witch dailies that give random potions (+50% health / +20% luck / +45% strength, 30 min each, ticking only while online), 2 brews a day.
   - **Trials:** solo, personal instances, entered through a portal against the zone wall after beating that zone's boss. You need the right fruit absorbed. A failure sends you back to the start. A win grants a **passive for every fruit of that type** plus an achievement.
     - **Fire** (Zone 5, Ember): 3 waves of weak melee imps. The passive "Fire Wave" gives every 3rd hit a 25% chance of a burning wave.
     - **Prism** (Zone 6): survive 45 s against slow, huge-damage golems, with the trial move "Crystallize" (3 s invulnerability). The passive "Crystal Guard": a fatal hit gives 12 s of invulnerability instead (2 min cooldown).
     - **Cosmos** (Zone 8, Cosmic): a low-gravity planet-jumping obby. It was made harder on 2026-10-28: gravity 90, 18 planets, fading icy planets, and a 150 s oxygen timer. The passive "Gravitational Force": at ≤10% HP, attackers float 5 s and then crash (60 s cooldown).
   - **Gardening packs:** rolling-animation packs with the zone boss's seed at 2× its normal odds, plus plant boosters (Watering Can, Fertilizer). They come from dailies and quests; Robux versions later must show odds.
   - **Achievements + Medals:** a Hall of Fame board behind the shop and a Medal Shop with Curator Goldie. Medals are earned only from achievements and must **never be sold for Robux** (no luck items in that shop).
   - **Gifts:** a free gift every 15 min.
   - **Show-off:** server announcements for great rolls, heaviest-fruit leaderboards, inspecting other players' plots, and a "Like" button.

## 3. Fruits (23 total: 15 shop fruits + 8 boss fruits), 7 rarities

| Rarity | Fruits |
|---|---|
| Common | Sprout, Stone, Breeze |
| Uncommon | Ember, Bubble, Syrup |
| Rare | Frost, Volt, Magnet |
| Epic | Prism, Echo, Rift (shop) + Bramble, Dune, Venom (boss) |
| Legendary | Gravity, Tempest (shop) + Aurora, Magma (boss) |
| Mythic | Eclipse (shop) + Gem/Royal, Thunderbird (boss) |
| Secret | Cosmic (Zone 8 boss only, very rare) |

- **Fighting style per fruit** (it drives poses and pet matching):

  | Style | Fruits |
  |---|---|
  | Brawler | Ember, Magma, Stone, Gravity, Magnet |
  | Kicker | Breeze, Volt, Tempest, Thunderbird |
  | Mage | Prism, Gem, Echo, Rift, Cosmic, Aurora, Eclipse |
  | Nature | Sprout, Bramble, Venom, Syrup, Bubble, Frost, Dune |

- I made the fruit 3D models myself; they live in `ReplicatedStorage.Assets.FruitModels`.
  - The **Royal (Gem) model imports gray**. Its textures are uploaded (ids in DEVLOG, 2026-10-28) but still need attaching as a SurfaceAppearance.
  - One open naming question: Asteroid.png was set up as Gravity, while Gravity.png looks like Rift.

## 4. Combat (overhauled 2026-10-28; all logic built and tested)

**Move counts by rarity.** Every fruit has an M1 basic attack, plus skills on the keys below:

| Rarity | Skills |
|---|---|
| Common | Z X |
| Uncommon | + C |
| Rare | + V |
| Epic | same 4 keys, but stronger numbers and a showpiece V |
| Legendary | + **F mini-ultimate** (40 s cooldown) |
| Mythic | bigger F (45 s) followed by an **8 s Form** (×1.3 damage, ×0.7 cooldowns) |
| Secret (Cosmic) | + **G true ultimate** |

- Z/X are each fruit's basic moves; C/V/F/G are unique. **Why:** I found 7 moves overwhelming. Moves must stay short, fast and easy because players use them constantly.
- **Fire-and-forget:**
  - Signature moves lock you in place for ≤ about 0.5 s (Epic V up to 1 s), and then the effect plays out in the world.
  - Mini-ults lock you for 1.8–2.2 s, you're **invulnerable** while casting, and one hit can't take more than a set share of a boss's HP (`BossCap`).
- **Ultimate (Cosmic G, "Planet Crash"):**
  - It needs a full **ultimate meter** (`UltCharge`, filled by hitting enemies). Only Secret fruits have one.
  - It **freezes your enemies within 90 studs** for the 4.2 s cinematic, you're invulnerable, impact lands at 3.6 s, and one hit takes at most 15% of a boss's max HP.
- **Statuses:** Root, Slow, Burn/Poison (poison can spread), Knockback, Pull, Stun, Float (lift and crash), Silence, Banish (into the void and back), Shatter (the next hit deals extra), Taunt (decoys).
  - **Bosses resist:** no Float/Banish/Taunt (they get a short stun instead), and Stun lasts 35% as long.
- **Out of scope for the overhaul:** trial passives stay as they are.

## 5. Economy and pacing decisions (very important)

- **Pacing target: about 8 hours of active play to REACH Zone 8.** I rejected 23 h. Kids have short attention spans, and without side content long zones feel like mindless grinding, so keep zones short until side activities exist.
- **Balance for casual players first** (school, or 40+ h/week jobs), but not "Zone 8 in 2 hours". Grinders and AFK players get **optional** extras (crafting, plant DNA/combos, trading limited plants) that are never required to progress.
- **No rebirth.** It conflicts with collecting and with what players keep.
- **Live-ops plan:** launch with 8 zones, then add a new zone (plus fruits) every 1–2 weeks; later, new worlds with their own themes and currencies.
- **Steal (future, Robux):** gives the buyer a **temporary copy** of someone's fruit. The victim never loses theirs.
- **PvE only for now.** A PvP colosseum may come later; don't hard-code PvE-only assumptions.
- **Hub layout rule:** new features are physical places (boards, NPCs) along the edges or on their own plazas, **never objects dropped in the middle of open areas**.
- **"Fun first" monetization** (2026-10-28): I removed aggressive pop-ups (starter bundle, 2× cash) and moved rewards to the left side.

## 6. UI and art direction

- **One font for everything: FredokaOne.**
- **Every window/popup uses the "garden bed" look:** a semi-transparent brown dirt body under a solid green grass banner, with subtle texture. It's built once in `UIKit` (`UIKit.Window` / `UIKit.Popup` / `GardenPanel`); never restyle per window. The HUD (side buttons, top bar, hotbar, cash) keeps its brighter look.
- **Chat box:** dirt + a green vine border with flowers and thorns, an NPC portrait on the left, text on the right.
- **Store layout:** Bundles → Passes → Currency (cash, then pet tokens) → Codes.
- **Pets UI:** search, equipped x/y with a +, storage x/y with a +, equipped pets first, then rarest.
- **Icons:** static icons everywhere; only big featured packs animate. The seed shop shows seed images, not fruits. Fruit models aren't reused as generic icons.
- **World:** bright, stylized low-poly, a generated original world (the original free-model map contained malware and was a copy, so it was removed).

## 7. Monetization (Config/Monetization; all product ids are still 0 placeholders)

- **Passes:** DoubleCash, DoubleLuck, VIP, ExtraPlants, Strength, Speed, BattleSlot2, BattleSlot3, Teleport, PetSlot3, OfflineBoost.
- **Products:** Starter bundle, Cash S/M/L/XL, Tokens S/M/L, PetStorage.
- **Codes:** `Monetization.Codes` (add a few before launch).

## 8. Roblox paid-random-items policy (must keep)

- Show mutation odds in the shop as percentages that sum to 100%.
- **Disclose luck-boost numbers** (2× Luck = ×2 mutation chance) before purchase, and update the shown odds while a boost is active.
- **Hide and disable** cash packs and luck products for players whose `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` is true.
- Robux gardening packs must show odds and be gated the same way.

## 9. Code architecture (Studio ↔ repo `scripts/`, synced both ways by Studio Script Sync)

| Studio | Repo | What |
|---|---|---|
| `ServerScriptService.Services` | `scripts/Services/Services/` | Server modules with `Init()`/`Start()`, booted in this order by the Bootstrap script: Announcement, Cash, Base, Income, Garden, Power, Combat, Enemy, Zone, Upgrade, Quest, Achievement, Gift, Pet, Witch, Trial, Pack, Chest, Shop, Leaderboard, Monetization, **Data (ProfileStore, last)**. Helpers: `CombatMechanics` (new move kinds + statuses), `EnemyMoves`. `StageService` is legacy and unused |
| `StarterPlayer.StarterPlayerScripts.Controllers` | `scripts/Controllers/Controllers/` | Client controllers (HUD, Combat, Garden, Hover, Sprint, Pets, Quests, Tutorial, …) |
| `StarterPlayer.StarterPlayerScripts.ClientModules` | `scripts/ClientModules/ClientModules/` | `UIKit` (all UI), `CombatFX` (per-cast visuals + effect registry), `MoveFX` (server-driven visuals + enemy status looks), `Poses`/`PoseData` (animation player + baked clips), `Sounds`, `PetModels`, and Codex's `VFX/` + `MoveEffects/` |
| `ReplicatedStorage.Shared` | `scripts/Shared/Shared/` | `Net` (all RemoteEvents/Functions, defined by name; the remotes live in `Shared.Remotes`), `Economy`, `RNG`, `Config/*` (Abilities, Fruits, Zones, Enemies, Upgrades, Quests, Pets, Trials, Witch, Packs, Achievements, Gifts, Monetization, Mutations, Weights, Rarities, SeedImages, World, GameSettings) |
| Bootstrap (server) + ClientBootstrap | `scripts/_manual-backups/` | **Not synced:** edit in Studio and copy the change into `_manual-backups/` by hand |
| `ServerStorage.DevHook` (BindableFunction) | inside Bootstrap | Studio-only test hook: `AddCash`, `GetData`, `SetUpgrade`, `GivePet`, `GiveSeed`, `FinishGrowing`, `NextMutation`, `NextWeight`, `SetBossKills`, `GrantPass`, `GrantProduct`, `GiveBossFruit`, `AcceptQuest`, `QuestRecord`, `SetPotionTime`, `GivePack`, `ForceRestock`, `SimulateOffline`, … |
| `ServerStorage.Tools.WorldGen` | — | Seeded world generator (`BuildAll()`). In command scripts use `require(WorldGen:Clone())`, because require caches |

**Player data:** ProfileStore (session-locked) through DataService, under `GameSettings.DataStoreName = "PlayerData_v1"`.

**Rig:** players are R15 with **AnimationConstraint joints** (not Motor6D). `Poses` overrides joint transforms each frame; animations are baked keyframe data, not uploaded AnimationIds.

## 10. Testing recipe and gotchas (each of these broke the game once)

**Testing**
- **Temp data store:**
  - Before pressing Play, set `ReplicatedStorage.Shared.Config.GameSettings.DataStoreName` to a temp name (e.g. `"PlayerData_movetest"`).
  - **Set it back to exactly `"PlayerData_v1"` afterwards** and confirm.
  - Studio API access is ON, so playtests save real data. Renaming the store for real would wipe everyone's progress.
- **Restart Play after every edit.** Edits made during Play aren't exercised.
- **Healthy start:** Output shows `[Bootstrap] 22 services started` with 0 errors, and PlayerGui has about 22 ScreenGuis.
- **Command scripts:**
  - Requiring a service in a command script gives a **fresh copy**, not the live one. Use `ServerStorage.DevHook` to drive live services.
  - Background threads started by a command script may die when it returns.
  - To fire a remote from a client command, use `game.ReplicatedStorage.Shared.Remotes.<Name>:FireServer(...)`.
- **Combat test setup:**
  - Set a fruit with `player:SetAttribute("EquippedFruit", "<Fruit>")` on the server.
  - Zone 1 enemies spawn around `419, 55, 529`.
  - Move cooldowns are per key, not per fruit.

**Gotchas**
- **Never put code after a `--` comment on the same line.** That once killed the whole client UI.
- Tuple table types like `{ { string, number } }` are a Luau parse error that breaks every requiring script.
- `(x):y()` at the start of a line right after a plain statement is a parse error.
- **StreamingEnabled is on:** never assume a part exists on the client; use `WaitForChild` or nil checks.
- BillboardGuis must not sit inside a ScreenGui.
- At Play start the Studio viewport is half-height for about 1 s, so UIKit waits 2.5 s before choosing the phone/desktop layout. Don't shorten that.
- **Scan any free/toolbox model for scripts before keeping it.** The original map shipped malware: a fake "Studio Recovery" popup that asked you to paste Command Bar code.
- Studio's `generate_mesh` works only in Edit mode. "Mascot/toy figure" wording passes moderation better.

## 11. VFX pipeline (Codex) and where it stands

- **Split of work:** Claude owns gameplay. Codex owns animations and VFX, client-side only, and **never edits gameplay**.
- **How effects plug in:**
  - `CombatFX.Register("<EffectId>", fn)` for cast visuals.
  - `MoveFX.Override("<EventKind>", "<EffectId>", fn)` for server-driven visuals (zones, summons, chains, lingering lanes, …).
  - `MoveFX.StatusLook` for enemy status looks.
  - Effect modules live in `ClientModules/MoveEffects/<Fruit>` (auto-loaded), and the shared library in `ClientModules/VFX/` (VFXCore, VFXCamera, VFXParts, VFXEmitters, VFXAssets, VFXBubble, VFXDodge, BubblePose).
  - Templates: `ReplicatedStorage.Assets.VFX`.
- **Docs:** `docs/vfx/01`–`06` (overview, inventory of all 115 moves with the 46 that need VFX, the pilot brief, the asset manifest, the Codex prompt, and the Bubble Trap brief). `MOVES_HANDOFF.md` has every move's numbers and visual concept.
- **Status:**

  | Effect | Status |
  |---|---|
  | **Ember C "Phoenix Rise"** (pilot) | **approved by me** 2026-11-03: custom 11-part phoenix mesh, custom pose clip, continuous scorch trail |
  | **Bubble C "Bubble Trap"** | ready for my review |
  | **Syrup C "Bee Swarm"** | ready for my review (2026-11-08) |
  | Bubble X "Foam Geyser" (`BubbleFoamGeyser`) | effect present in code, **not documented or reviewed yet** |
  | Dodge roll visual (`VFX/VFXDodge`, hooked in `HoverController`) | effect present in code, **not documented or reviewed yet** |

  Next in Wave A after review: Frost Floor, then the rest of Wave A (Frost V, Volt C/V, Magnet C/V).
- **Open "Requests to Claude" in the manifest** (now yours to answer):
  1. Optionally merge `PoseDataVFX` into `Poses.Library` (not blocking).
  2. Player-facing settings for `VFXEnabled`, `VFXQuality`, `ReduceFlashes`, `ReduceCameraMotion` (the modules already honor these attributes).
  3. Set a `FloatingEffect` (+ optional `FloatingTheme`) attribute on enemies when applying Float, so the client knows which move lifted them.
  4. Consider an authoritative cosmetic projectile-hit event.

## 12. Current status and open items

- **Done:**
  - garden, shop, economy, inventory, absorb/battle slots
  - all 8 zones with bosses
  - upgrades, quests + tutorial, witch, pets, 3 trials, packs, achievements/medals, gifts
  - store, leaderboards
  - hover/dodge, the HUD cleanup
  - the full combat move overhaul
- **Not verified yet:**
  - Gravity, Tempest, Aurora, Gem and Thunderbird moves haven't been fired one by one (same code paths as the tested moves).
  - The 7-button move bar hasn't been checked on a phone screen.
- **To do:**
  - Refresh the Fruits `Role` description texts for the new kits.
  - Fix the gray Royal (Gem) model.
- **Before launch:**
  - real pass/product ids in Config/Monetization
  - `Players.MaxPlayers = 8`
  - change `DataStoreName` so launch starts fresh
  - recheck the paid-random policy
  - add codes

## 13. What I'd like you to do first

1. Confirm you can reach the Studio place (and the repo files, if available). Read `docs/START_HERE.md` and the last entries of `DEVLOG.md`.
2. Summarize back to me in a few lines: what the game is, where we left off, and what you suggest next. **Don't change anything yet.**
3. Likely next tasks, for me to choose from:
   - review Bubble Trap, Bee Swarm, Foam Geyser and the dodge-roll VFX in Studio with me
   - answer Codex's requests (especially `FloatingEffect`)
   - fire the untested mini-ults
   - check the phone layout
   - refresh the fruit Role texts
