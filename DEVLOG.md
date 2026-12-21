# Grow a Fruit for Power — Development Log

Working title. Roblox Studio place: **"grow a fruit"** (placeId `120415389439375`).
Goal: a polished, commercially viable Roblox game. Greenhouse of capsule pots → grow fruit plants that earn cash/sec → pluck & eat a fruit to use its powers → PvE combat lane → upgrades.

---

## Completed Features
### Phase 1 — Foundation (built + tested 2026-10-19)
- **Project structure** in Studio: `ReplicatedStorage.Shared` (Config, Net, Util), `ServerScriptService` (Bootstrap, Services, Packages), `StarterPlayerScripts` (ClientBootstrap, Controllers), `ServerStorage.Assets`. Backups in `src/` (mirrors Studio paths).
- **Config:** `Fruits` (15 fruits: rarity, cash/sec, price, grow time, stock chance), `Rarities` (7 tiers + colors), `Mutations` (6), `GameSettings`.
- **ProfileStore** installed from loleris' official Creator Store asset 109379033046155 (verified: same release as GitHub main, whitespace-only diff, no HTTP/require calls).
- **DataService:** session-locked profiles, kick on failed load (never plays on blank data), migrations scaffold, starter items (1 Sprout seed), replication to client (snapshot + per-key updates).
- **Net:** declared remotes only; type/NaN/length validation; per-player token-bucket rate limits.
- **CashService:** server-only Add/Spend (rejects NaN, negative, overspend), leaderstats "Cash".
- **BaseService + greenhouse template:** 8 glass lab greenhouses (4 per side of the spawn plaza), 24 capsule pots each (4 start unlocked, locked ones dimmed with a lock icon), owner sign with name + avatar, spawn at your base, "Base" button teleport.
- **HUD:** animated cash counter, side menu (Base / Shop / Plants / Index / Upgrades; non-Base show "coming soon"), toasts, auto-scaling for phones.
- **Studio-only DevHook** (`ServerStorage.DevHook`, not created on live servers) for testing.

**Tests passed (Studio playtest, solo):** base assigned + sign + spawn; +$50/−$20 reflected on server, leaderstats and HUD; NaN/negative/overspend rejected; pot upgrade unlocks 8 pots; junk-argument remote rejected; remote spam rate-limited; client firing the server→client remote ignored; server cash unchanged by client tampering; zero errors from our scripts.

**Not yet tested:** real save/rejoin persistence (needs Studio API access ON), failed-load kick on real DataStore errors, 2-player base assignment (needs a multi-client test).

### Phase 2 — Greenhouse loop (built + tested 2026-10-19)
- **Greenhouse v2** (`ServerStorage.Assets.Greenhouse`): 40×80 two-floor glass lab, gallery layout — 6 pots down each wall per floor (12 per floor, 24 total, ~11 studs apart for showing plants off), center aisle, purple **lift pads** at the back of each floor (Upstairs/Downstairs), green **$ collect pad** in front of every pot. Capsules are now a single **union** (tube + dome), fixing the sphere showing through the tube. Unlock order: ground floor front→back, then upper floor. 8 bases re-anchored for the deeper footprint (x=193 / x=546).
- **Seed Shop stall** in the plaza center (`Workspace.Hub.SeedShop`) with restock timer billboard + "Open Shop" prompt.
- **ShopService:** global deterministic 5-min restock (same stock in every server, secret salt), per-fruit stock chance + quantity from `Config.Fruits`, per-player quantities saved (`ShopWindow`/`ShopBought`), server-wide banner when a Legendary+ is in stock.
- **GreenhouseService:** plant a seed into an unlocked empty pot, timestamp growth (continues offline), 5 visual growth stages, **mutation rolled once on completion and saved**, index discovery recorded, server-wide banner for Legendary+ fruit or rare mutations (≤0.75%), sell plant (pays uncollected cash + 50% seed price × mutation; selling the eaten plant clears the equipped power).
- **IncomeService:** cash/sec per plant via Banked + IncomeSince (no per-second ticking), collect by stepping on the pad, offline income at 50% capped at 8 h (cap grows with zones/pass), LastOnline heartbeat every 30 s for crash safety, "Welcome back" popup.
- **PlantModels:** placeholder bonsai (trunk, leaf clusters, fruit) colored per fruit; mutation looks (Giant scale, Glowing neon+light, Golden foil+sparkles, Crystal glass, Corrupted dark+smoke, Celestial neon+stars). **Drop a real model named after the fruit id into `ServerStorage.Assets.FruitModels` and it replaces the placeholder fruit automatically.**
- **Shared:** `Economy` (all cash math, shared by server + UI), `RNG` (mutation rolls + the exact odds shown in UI).
- **Client:** `UIKit` (shared look, windows, confirm/alert), HUD rewrite (cash + **cash/sec**, working Shop/Plants buttons, announcement banners, toasts), **Shop window** (all 15 fruits incl. NO STOCK, countdown, mutation odds disclosure), **Plants window** (My Plants with status/income/sell + confirm; Seeds tab), **pot labels** (name, rarity/mutation, timer or $/s) + pending-cash labels on own pads, client-side "Plant Seed" prompts + seed picker, grow-reveal sparkle burst, "+$" float on collect, first-session hint.
- **DevHook** additions: GiveSeed, FinishGrowing, NextMutation, ForceRestock, SimulateOffline.

**Tests passed (Studio solo playtest):** stock generated + identical restock math; buying limited to stock (3/3); no-cash / fake fruit rejected; planting into locked/occupied pot or without seed rejected; growth stages scale model; forced Celestial/Crystal mutations render + labels + HUD $/s correct (+$12/s → +$43/s); walking onto pad collected ~$540; offline 2 h × $12/s × 50% = **$43,200 exactly**; welcome-back popup; sell paid uncollected + value, double-sell & fake uid rejected, pot freed and prompt restored; lift pad moved player to upper floor; Shop + Plants windows render correctly; **zero errors from our scripts**.

**Not yet tested:** real DataStore persistence (API access still off), 2-player interactions (visitor sees labels, can't collect your pads), mobile layout on a phone-size viewport.

### UI restyle + fruit models + Index (built + tested 2026-10-19)
- **Fruit models imported:** the user's 10 generated meshes (they were 10 `AuxScene` models in Workspace) identified against the concept art and moved to `ReplicatedStorage.Assets.FruitModels` as clean normalized Models (1-stud, centered, upright): Magnet, Eclipse, Frost, Stone, Tempest, Breeze, Echo, Syrup, Gravity, Prism. Originals kept in `ServerStorage.Assets.ImportedRaw`. Still missing: Sprout, Ember, Bubble, Volt, Rift. Plants use the real model (bigger, 2.3 studs) automatically; mutation recolors tint the SurfaceAppearance.
- **UI restyle ("bright garden"):** UIKit rewritten — wooden-plank frames, grass-green glossy title bars, cream inner panels, glossy rarity-colored cards, chunky dark-brown outlines, hover-grow buttons, white cash pill with glossy coin, glossy colorful menu buttons with captions. **3D fruit icons** (ViewportFrame of the real model, swatch fallback) in Shop, Plants, seed picker, Index, ability badge.
- **Index window:** all 15 fruits (shop fruits not mystery: names always shown; undiscovered = dark silhouette + ?), rarity, shop odds ("Always in stock" / "In stock 1 in N restocks"), 6 mutation dots per fruit, discovered progress bar, mutations found count, Secret "???" teaser card.

### Phase 3 — Powers + combat foundation (built + tested 2026-10-19)
- **PowerService:** "Eat Fruit" prompt on your own grown plant (must be within 16 studs — server-checked) → fruit eaten, plant becomes a bare bush that keeps earning, power equipped (player attributes EquippedFruit/EquippedMutation). Eating another fruit returns the previous one to its plant. "Put Fruit Back" prompt + HUD Put Back button. Restored on rejoin. Selling the eaten plant clears the power.
- **Config.Abilities:** data-driven kits. **Sprout (real kit):** Vine Whip (M1 melee), Thorn Shot (Z projectile), Root Snare (X ground AoE + root 2.5 s), Bloom Burst (C self AoE + knockback). **All other fruits: clearly-labelled placeholder kit** (`<Fruit> Strike/Bolt/Burst/Nova`, fruit-colored) until their real kits are designed. Fists (Punch) when nothing eaten.
- **CombatService (server-authoritative):** per-slot cooldowns (+80 ms latency tolerance), aim clamped to ability range from the server's character position, server-side hit detection (melee arc, projectile line, AoE circles), enemies only (tag `Enemy`; players never damaged = PvE), damage = base × rarity tier × 1.06^Strength × (1 + mutation bonus), knockback/root, damage numbers broadcast, other players see your moves (AbilityFX).
- **Training dummies** (3, `Workspace.Hub.TrainingDummies`, tags Enemy + TrainingDummy, 600 HP, never die — "KO!" + refill, heal to full after 3 s idle, ModelStreamingMode Atomic) + sign.
- **Client:** CombatController (PC: click/hold = M1, Z/X/C; mobile: tap buttons with auto-aim; gamepad R2/X/Y/B), ability bar with key chips + cooldown sweep + seconds, equipped-fruit badge with 3D icon + Put Back, enemy health bars; CombatFX module (vine lash, spinning thorn with trail, root spikes + ring, pink petal bloom + camera shake, generic strike/bolt/burst/nova, bold gold damage numbers, fruit-eating effect).
- **No character animations yet** (effects only) — per plan §11 animations come later.

**Tests passed (Studio solo):** eat unripe rejected; eat → attributes set, plant plucked, prompt flips to Put Back, ability bar shows the kit; eating Magnet returned Sprout to its plant; eating from across the plaza rejected; Put Back + double Put Back rejected; damage exact (Golden Sprout +5%: Whip 11, Thorn 29, Roots 15, Bloom 53); cooldown spam, fake slot "Q", NaN aim rejected; dummy regen; Root Snare + Bloom Burst visuals; health bars; damage numbers; no errors from our scripts.

### Polish pass (2026-10-19, user feedback)
- **Upper-floor flicker fixed:** `UpperTrim` top was exactly at the upper floor surface (y=16) → z-fighting. Trim now 1 stud thick with top at 15.85; upper aisle strip lifted to 16.06.
- **Ground-floor lights:** 5 warm ceiling panels (`Greenhouse.Lights`, neon + SurfaceLight Range 24, Angle 150) under the upper slab.
- **Fruit hangs under the canopy:** bonsai redesigned (taller trunk, 4-cluster canopy in natural green tinted 25% toward the fruit color); the fruit (real model 1.75 studs / placeholder 1.4) dangles on a stem under the front leaves. Plants are rotated so the fruit faces the center aisle.
- **Shop button teleports to the stall** (server `GoToShop`, lands ~8 studs from the counter facing it); the shop only opens via the stall prompt (E) and auto-closes if you walk >30 studs away.
- Toasts moved above the ability bar/badge so they're not hidden.
- `Format.Rate` keeps one decimal for small $/s (Giant Sprout = $1.5/s).

### Phase 4 — Zone 1 combat: Verdant Meadows (built + tested 2026-10-19)
- **Design decision:** each stage runs in a **private arena copy per player** (cloned from `ServerStorage.Assets.Arenas.Zone1` into a free slot at x = 3000 + 260·slot), so players never interfere with each other's stages. The lane stays the route: each zone's **Stage Portal** sits along it (Zone 1's at the lane entrance, `Workspace.Hub.StagePortal`, prompt "Choose Stage").
- **Config:** `Config.Enemies` (Sproutling melee chaser, Seed Spitter ranged kiter with lobbed dodgeable seeds, Thornback telegraphed charger, Bramble King boss) and `Config.Stages` (5 stages: Meadow Path, Seed Patch, Overgrown Field [survive 3 timed waves], Thornback Den, Throne of Brambles [boss]). Enemy HP/damage scale ×1.2 per stage and ×3 per zone (boss: zone scaling only).
- **EnemyService:** one 10 Hz AI loop; Humanoid:MoveTo movement; wind-up telegraphs (red Highlight) before every hit; Seed Spitters keep ~28 studs away and lob seeds at where you *were* (red landing ring, hit only if still within 4 studs); Thornback shows a red charge lane then charges; **Bramble King**: telegraphed ground slam (red circle → shockwave), 5-seed thorn volley fan, enrages at 50% (+30% speed, −30% cooldowns, summons Sproutlings).
- **StageService:** unlock check (stage n needs n−1 cleared), 3-2-1 countdown, waves (Defeat / Survive on a timer / Boss), win → cash = max(stage minimum, total $/s × 90) ×3 on first clear + small per-kill bonus, first-clear seeds on the boss (1 Frost + 2 Ember), Stages.Highest + Kills/BossKills stats, save, server-wide "conquered Verdant Meadows" banner on first boss clear; fail on death / Leave button / leaving the arena (>140 studs, e.g. Base/Shop button); arena + enemies always cleaned up.
- **Client:** Stage Select window at the portal (cleared/next/locked cards, objective, reward incl. first-clear ×3 + seeds), objective tracker with progress bar + Leave, 3-2-1-GO countdown, big boss health bar, results popup; enemy FX (wind-up flash, lobbed seeds with landing rings, charge lane, slam warning + shockwave + shake, roar, spawn/death poofs); enemy health bars.
- **Fixed:** prompts now listen via `ProximityPromptService.PromptTriggered` (the portal's prompt part could stream in after the client looked for it, so it never connected) — same fix applied to the Seed Shop prompt.
- **Balance tweak:** Sproutling damage 6 → 4, attack cooldown 1.3 → 1.5 s (a standing-still test bot nearly died on stage 1).

**Tests passed (Studio, real DataStore now):** saved data loaded across sessions (cash, eaten Sprout, 8 h offline cap); locked stage / double start rejected; stage 1 won in 25 s, reward exactly $90×3 + $14 = $284, stage 2 unlocked; dying in a stage → run cleaned up, respawn at base; stage 3 (survive) and stage 4 (Thornback + mixed waves, 10 kills, $295 replay) completed; boss: 3,000 HP bar, volley landing markers, enrage at 50% (speed 10 → 13, +3 Sproutlings), kill → Highest = 5, +1 Frost +2 Ember seeds, +$2,700, BossKills = 1, results popup; stage select window; no errors from our scripts.

**Not yet tested:** a real human playthrough of the boss with a Common fruit (feel/difficulty), mobile layout of the stage HUD.

### Original linear world replaces the copied lane (built + tested 2026-10-19)
- **Why:** the free-model lane was a 1:1 copy of Steal an Egg. The user wants the same *idea* (walk forward through biome zones until space) with an original layout.
- **Removed:** the whole `Steal an Egg Map By Liam` model (~1,300 parts) and the 2048-stud Baseplate (moved to `ServerStorage.Shelved`). Kept: the spawn plaza (`Workspace.Map.Plaza`), greenhouses, shop, dummies.
- **Shelved, not deleted:** the Stage Portal → `ServerStorage.Shelved.StagePortal`. StageService + private arenas + Config.Stages still exist for possible later use (dungeons/challenges).
- **New `Config.World`:** path layout (starts at the plaza's front opening z=845, y=41, heads −Z), winding centerline `CenterX(z)`, 8 zones × 330 studs (`ZoneRange`, `ZoneAt`), zone colors + a lighting **Mood** per zone.
- **New `ServerStorage.Tools.WorldGen`** (Studio-only, seeded so rebuilds are identical): smooth-terrain floor + a center path strip per biome, side hills, biome specials, seeded part props, a gate arch with a "ZONE n / Name" sign at each zone start (each gate has an invisible `Barrier` part for boss-locking later), and invisible boundary walls (±62 studs) + end cap. Rebuild everything: `require(game.ServerStorage.Tools.WorldGen).BuildAll()`. Output lives in `Workspace.Map.World` (+ Terrain).
- **Zones:**
  1. Verdant Meadows: trees, flowers, dirt path.
  2. Sunscorch Desert: cacti, mesas, bones, dunes.
  3. Murkmire Swamp: boardwalk path, dead trees, mushrooms, reeds, water pools.
  4. Frostbite Tundra: pines, snowmen, ice spikes, frozen lakes.
  5. Ember Peaks: basalt spikes with lava cracks, lava pools, two volcanoes.
  6. Crystal Caverns: rock arches overhead, glowing crystals and mushrooms.
  7. Skyreach Isles: floating path over the void, clouds, floating islands, marble ruins.
  8. Celestial Expanse: night sky, asteroids, stars, planets, neon edges.
- **Combat room:** the middle 60 studs of the path are kept clear of props.
- **New client `ZoneController`:** detects the player's zone every 0.5 s. On entering a zone it tweens ClockTime, Atmosphere and a ColorCorrection tint to the zone's Mood, and shows a banner with the zone name (HUDController.Banner).
- **Tests:** no script errors. Teleporting to zone 8 switched to night lighting. Walking from zone 1 into zone 2 switched the mood. Pushing sideways stopped at the invisible wall (x 484 vs wall 486).
- **Not yet tested:** the full walk on foot end to end; how it looks on mobile.

### Spawn hub revamp (built + tested 2026-10-19, user feedback)
- **Problems:**
  - The old Steal-an-Egg plaza walls didn't match the new world.
  - There was a 4-stud hole between the plaza floor and the meadow terrain.
  - Zone 1 hills were bulging through the plaza walls.
- **Old plaza moved to the shelf:** walls and floor parts → `ServerStorage.Shelved.OldPlaza`.
- **New `WorldGen.BuildHub()`:** a fenced meadow clearing (fence lines x 138–602, z 845–1058).
  - **Ground:** one terrain grass slab that overlaps the start of zone 1, so there's no seam.
  - **Paths:** dirt paths run from the exit to the shop, plus one in front of each greenhouse row and two cross paths.
  - **Greenhouse footprints:** the ground under each one is sunk 1 stud so its floor never z-fights.
  - **Decor:** a pond, wooden fence (with invisible walls behind it), warm lamp posts, trees, flowers, and rolling hills plus trees all around outside the fence.
  - **Exit:** the front fence leaves the path opening.
- **Zone hills:** they're now skipped if they'd reach into the hub (z + radius ≥ StartZ).
- **Unchanged:** greenhouses (runtime clones on the same anchors), SeedShop, dummies, SpawnLocation.
- **Studio gotchas:**
  - In execute_luau, `require` caches the module across calls. Edit the Source, then `require(module:Clone())` to get the new code.
  - Smooth-terrain water only filled reliably when the FillBlock was aligned to the 4-stud voxel grid.

### Garden v2, stage 1: plots, free planting, collector, seed hotbar (built + tested 2026-10-19)
- **Hub re-laid out:** 8 open garden plots, 4 per side, with gates facing a central avenue (spawn, dummies, shop, pond, lamps). Hub fence is x 190–553, z 845–1234. Plot anchors are at x 240/503, z 905/995/1085/1175.
- **`ServerStorage.Assets.Plot` template:**
  - 72×64 soil with raked rows and wooden edging.
  - Picket fence with a gate arch carrying the owner sign.
  - **Collector:** a green $ pad plus a register.
  - SpawnPoint at the gate, and a `Plants` folder.
  - The old Greenhouse template is in `ServerStorage.Shelved`.
- **Data v2 (`DataVersion` 2):**
  - Plants store plot-local `X`, `Z`, `Rot` instead of `Pot`.
  - `Upgrades.Pots` is now `Upgrades.PlantCap`.
  - The migration lays old pot plants out on a grid (tested on the dev account's 3 plants).
- **Shared `Economy`:** added `PlantCap` (8 + 2 per expansion, max 40), `PlantScale`/`PlantRadius` (bigger plants for rarer fruit, 1.8×–4.6×), `CanPlace` (soil bounds, spacing, cap; shared by preview and server) and `PendingTotal`.
- **Server:**
  - `BaseService` was rewritten for plots, with `PlotToWorld` and `IsNearPlot`.
  - New `GardenService` replaces GreenhouseService: free placement, growth, selling, and plant models with attributes.
  - `IncomeService` now does `CollectAll` from the collector pad.
  - `PowerService` checks distance to the plant itself.
  - DevHook `SetPotUpgrade` is now `SetPlantCap`.
- **Client:**
  - New `GardenController`: plant labels, Eat/Put Back prompts, collector "$ pending" label, +$ popups.
  - New `HotbarController`: seed slots 1–9 and a placement preview disc (green/red). Click/tap plants; same key, Q or right-click cancels.
  - `ZoneController` sets `CombatArea` (zones, arenas, training dummies). The **seed hotbar shows outside combat areas and the move bar inside them**.
  - Combat M1 is ignored while placing.
- **Tests passed:**
  - Migration kept all 3 old plants and rendered them on the plot.
  - Planting at a valid spot worked. Too close to another plant and off the edge were both refused with clear messages.
  - The collector paid out exactly the pending total ($115,528).
  - Eating a plant's fruit from beside it worked, and prompts updated.
  - The hotbar shows in the hub and the move bar is hidden there.
  - No script errors.
- **Not yet tested by hand:** dragging the preview with a real mouse, mobile tap-to-plant, and the look of big Legendary/Mythic plants.
- **Fixed (user report): plants and soil looked sunk into the ground.**
  - **Cause:** smooth terrain's walkable surface lands **2 studs above** the top of a FillBlock or FillBall (measured: fill top 41 gave a surface of 43.02).
  - **Effect:** the whole world was walking at y≈43 while all parts sit at y=41 (soil, plants, shop, gates). That had been true since the world was first generated.
  - **Fix:** WorldGen routes all terrain writes through a shim that lowers them by `TERRAIN_LIFT = 2`. After rebuilding everything, the surface measures exactly 41.00 in the hub, on the plots, and in zones 1, 4 and 7.
- **Studio note:** Script Sync works **both ways**. Edit `scripts/` on disk and Studio updates. The two Bootstrap scripts aren't synced; keep `_manual-backups/` in step.

### Garden v2, stage 2: trees with 3 regrowing fruit slots (built + tested 2026-10-19)
- **Data v3:**
  - Plants have `Slots = { {Ripe, ReadyAt, Mut, Kg} ×3 }`, `BestMut` (best mutation ever grown, which sets income) and `BestKg`.
  - `Equipped` (a plant uid) became `Power = {Fruit, Mut, Kg}`, the fruit you ate. `Plant.Mut` and `Plucked` are gone.
  - The migration gives every grown plant 3 slots that ripen right away.
- **New `Config.Weights`:** base kg by rarity (Common 1 kg … Secret 15 kg). Normal rolls are ×0.75–1.3, **Big** ×1.6–2.2 (6%) and **HUGE** ×3–5 (0.8%, announced server-wide). The fruit model grows with weight (capped at 2.1× so it still hangs under the canopy).
- **New `RNG.RollWeightMultiplier`, `Format.Kg`, `Economy.RegrowTime`, `BetterMutation` and `WeightMultiplier`.** Regrow time by rarity is 60 s for Common up to 30 min for Secret (`GameSettings.RegrowSecondsByRank`).
- **`PlantModels` rewritten:**
  - Taller tree with a 5-ball canopy and 3 hang points.
  - Each ripe slot hangs its own fruit (real model if one exists), sized by weight and styled by its own mutation. HUGE fruits sparkle.
  - The canopy shows the tree's best mutation.
  - Plant spacing radius went up (2.4 per scale) to fit the bigger canopy.
- **`GardenService`:**
  - When a plant finishes growing, all 3 slots ripen.
  - Each slot rolls mutation + weight when it ripens, and the roll is saved (no rerolls).
  - A better mutation banks the old income first, then raises `BestMut`.
  - Offline regrowth ripens quietly on join, after offline income is banked.
  - New `TakeFruit(uid, slot)` empties a slot and starts its regrow timer.
  - `FruitRipened` event for client effects; announcements for rare mutations and HUGE fruit.
- **`PowerService`:** `EatFruit(uid, slot)` eats one ripe fruit, which becomes `Power` and starts that slot regrowing. Eating another fruit replaces your power. **For now the old fruit is lost; stage 3 storage fixes that.** The "Put Back" button is removed.
- **Client:**
  - **New `TreeController`:** the "View Fruits" prompt on your tree opens a panel showing income, best mutation and heaviest fruit, plus 3 cards (mutation, weight/tier, Eat button, or a regrow timer).
  - **Labels** show "$/s 🍎 2/3".
  - **Ripen toasts and bursts** for mutated or Big/HUGE fruit, plus an "income upgraded" toast.
- **DevHook:** `NextWeight` (multiplier for the next ripening fruit) is new. `FinishGrowing` also makes empty slots due now.
- **Tests passed:**
  - The migration produced 3 ripe slots on all 4 plants. It also rolled 2 natural Giants, which upgraded those trees' best mutation.
  - Eating slot 1 worked, the fruit vanished from the tree, and eating the same slot again was refused. The regrow timer was 60 s.
  - A forced Golden + ×4 roll ripened as a 4 kg Golden HUGE fruit. Best mutation became Golden, the canopy turned gold and income tripled ($1 → $3/s). The fruit model was 6 studs wide.
  - "View Fruits" prompts exist on all grown trees, and the tree window is built.
  - No script errors.
- **Not yet tested by hand:** clicking through the tree panel UI, and the offline-regrow catch-up.

### Unique plant for every fruit (built 2026-10-19, user request)
- **`PlantModels.Builders`:** one builder per fruit, all made from Studio primitives (no imports). Ellipsoids use a Sphere `SpecialMesh`, which follows part size, so plants still scale with rarity.
- **The 15 plants:**
  - **Sprout:** leafy oak.
  - **Stone:** stacked-rock trunk with mossy boulders.
  - **Breeze:** windswept thin tree with wispy leaves and streamers.
  - **Ember:** charred trunk with a layered flame crown, glowing tip and fire particles.
  - **Bubble:** pink coral with glass bubbles.
  - **Syrup:** giant honey flower with drips and a little hive.
  - **Frost:** stepped snowy pine with an ice star and ice shards.
  - **Volt:** zig-zag storm tree with neon orbs and lightning bolts.
  - **Magnet:** red/blue horseshoe arch with fruit hanging inside.
  - **Prism:** glass trunk with a crystal crown and a glowing core.
  - **Echo:** giant blue mushroom with glowing spots and sound rings.
  - **Rift:** twisted void trunk, floating rocks and a portal ring.
  - **Gravity:** stump with a floating crown, orbit band and moonlets.
  - **Tempest:** storm-cloud crown with lightning and rain.
  - **Eclipse:** half-sun, half-moon crown with a halo, sun and moon orbs.
- **Shared rules:** each builder returns its 3 hang points (all ≥ ~4 studs up so HUGE fruit fits). Parts named "Leaves" take the best-mutation recolor. Unknown fruits fall back to the oak.
- **Checked:** all 15 built without errors in a Studio showcase (screenshots reviewed). The Frost and Prism shapes were revised after the first look.
- **Not yet checked:** how they look with each mutation's recolor, and in a full playtest garden.

### Garden v2, stage 3: fruit storage, swapping, selling fruit (built + tested 2026-10-19)
- **Data:** `Storage = { {Id, Fruit, Mut, Kg} }` and `StorageBonus` (Robux slots later). No migration needed.
- **`Economy.StorageCap`:** 1 slot, +1 per zone cleared (up to +3), plus bought slots, max 30.
- **`Economy.FruitValue`:** a picked fruit sells for 45 s of its plant's base income × mutation × weight multiplier (`GameSettings.FruitSellSeconds`).
- **`PowerService` rewritten. It owns your eaten fruit (`Power`) and `Storage`:**
  - `EatFruit` from a tree: your old fruit goes into storage if there's room, otherwise it's lost. The client confirms first.
  - `PluckFruit` puts a tree fruit into storage.
  - `SellHanging` sells straight off the tree; `SellStored` sells from storage.
  - `Unequip` stores your current fruit (hub only).
  - **`EatStored`** swaps a stored fruit with your current one. It's **instant outside combat areas**. **In combat areas it's a 4 s channel cancelled by any damage** (server watches `Humanoid.HealthChanged`).
  - Swaps are refused while the player attribute `BossFight` is set; zone bosses must set this. A swap is also cancelled if the character is removed.
  - The server decides "combat area" with the same rule as the client (`World.ZoneAt`, arenas, training dummies).
- **Client:**
  - Tree panel cards now have **Eat / Pick / Sell ($value)**.
  - New **`FruitsController`:** a "🍎 Fruits" HUD button opens **My Fruits** (your eaten fruit with a Store button, and storage x/cap with Eat and Sell). It also adds the **battle swap column** (up to 4 stored fruits next to the move bar, combat areas only; click to eat) and the **eating progress bar**.
- **Tests passed:**
  - Pick went into storage. Sell off the tree paid $388. Eating from a tree put the old Sprout into storage, and picking an empty slot was refused.
  - In the hub, eating from storage was an instant swap.
  - In zone 1 it was a 4 s channel with the progress bar, and it swapped on completion.
  - Taking damage at second 4 cancelled the eat ("You took damage!") and the fruit stayed.
  - Storing was refused when storage was full. Selling from storage paid $376. Storing in the hub worked.
  - In the zone the battle column showed 2 slots and the seed hotbar hid.
- **Bug caught:** a bad Luau type annotation in FruitsController stopped the **whole client** from loading. Any client module syntax error breaks every controller, so always check the console after adding a client module.
- **Not yet tested by hand:** clicking through the new windows and the battle column with a mouse, and how they look on mobile.

### Garden v2, stage 4: inspect, likes, leaderboards, announcements (built + tested 2026-10-19)
- **Inspect:** other players' grown trees get an "Inspect" prompt. It opens the tree panel read-only (owner, best mutation, heaviest, each hanging fruit's mutation/weight/worth), built from the model attributes the server already sets.
- **Likes:**
  - Every other player's plot gets a "❤ Like Garden" prompt (key F) at its gate.
  - **One like per garden per day** (`data.LikesGiven`, pruned daily). Totals are saved in `data.Likes` and shown on the plot sign ("@name • ❤ 12").
  - The owner gets a toast.
  - New `BaseService.RefreshSign` / `GetOwner`.
- **Records:** `data.Records[fruitId]` = heaviest kg ever grown, updated when a fruit ripens (`GardenService.RecordBeaten` signal) and backfilled from existing trees on join.
- **New `LeaderboardService`:**
  - OrderedDataStores `Heaviest_<Fruit>_v1` (grams) and `GardenLikes_v1`.
  - Writes are batched every 60 s and only ever increase.
  - Boards refresh every 120 s.
  - Beating this server's best for a fruit triggers a "🏆 new server record" announcement.
  - If DataStores fail, the boards show this server's bests.
  - Bump `GameSettings.LeaderboardVersion` to reset.
- **Hub boards:** `Workspace.Hub.Leaderboards`. "🏆 Heaviest Fruits" lists all 15 fruits with kg and holder; "❤ Most Liked Gardens" shows the top 10. They flank the Seed Shop.
- **Announcements:** every server announcement (rare mutation, HUGE fruit, Legendary+ tree, server record, shop restock of Legendary+) now also posts in chat as a colored system message, alongside the banner.
- **Tests passed:**
  - The Heaviest board filled in (Sprout 4.00 kg, Ember 1.89 kg, Syrup 1.86 kg, Frost 2.62 kg, all A_bluBanana).
  - The Likes board shows "No likes yet!".
  - The sign shows ❤ 0. Liking your own garden or an empty plot is refused with a clear message.
  - No script errors after fixing a bad type annotation in LeaderboardService.
- **Not tested (needs 2 players):** an actual like, the Inspect prompt and window on someone else's tree, and like prompts appearing on other plots. Use Studio's Test → Clients and Servers with 2 players to check these.

### Zone gameplay v1: personal enemies, bosses, locked-zone aggro (built + tested 2026-10-20)
- **Design (user):**
  - The open world is shared, but **every player fights their own enemies** (no kill-stealing or carrying).
  - **5 enemies + 1 boss per zone.** The boss spawns when you enter the zone.
  - **All zones are always open.** If you haven't beaten the previous zone's boss, **every enemy in the zone hunts you on sight.**
- **How it stays cheap:** a player only ever has the zone they're standing in spawned: 6 server enemies per player, removed when they leave.
- **Server rigs:** the server spawns invisible logic rigs (root + Humanoid from `EnemyModels.Rig`, tagged `Enemy`, `OwnerUserId`).
- **Client bodies:** the owner's client builds the visible body and animates it (`EnemyViewController`). Others never see it, so the cost is near zero.
- **Collision:** "Enemies" vs "Players" collision groups, so personal enemies never physically block anyone.
- **New `Config.Zones`:**
  - Zones 1–5: 5 spawns (2 critters, 2 spitters, 1 charger) along the path, plus the boss at 90% of the zone.
  - Scale ×1/3/9/27/81, a recommended rarity, and cash per kill / per boss / first clear.
  - First-clear seed bundles; seed drops 5% per kill and 35% per boss kill from zone pools.
  - Aggro 40 studs, leash 110, respawn 20 s, boss respawn 180 s, boss arena 45 studs.
  - `Zones.Unlocked` / `Zones.Cleared`.
- **Enemies:**
  - `Config.Enemies` has 16 new zone 2–5 types reusing the 4 AI kinds: Cactling / Dust Spitter / Sand Scorpion / **Dune Wyrm**, Bogling / Toad Spitter / Croc Charger / **Murk Hydra**, Frostling / Ice Archer / Yeti Charger / **Frost Giant**, Cinderling / Magma Spitter / Lava Ram / **Volcano Golem**.
  - `EnemyModels` moved to `ReplicatedStorage.Shared` (the client needs it). It has 4 archetype bodies × zone palettes. **These are placeholders**; real looks come next.
- **`EnemyService`:**
  - Owner attribute and collision group.
  - **Aggro:** idle at home until you're within 40 studs or you hit them. **Leash:** dragged more than 110 studs away, they go home and heal.
  - `AlwaysAggro` for locked zones. `BossActive()`. Boss enrage text uses the boss's name.
- **New `ZoneService`:**
  - Opens and closes a player's run as they cross zones (checked every 0.5 s).
  - Respawns enemies and the boss on their timers.
  - Pays rewards and records `data.Bosses[zone]` kills.
  - Sets the `BossFight` attribute near an awake boss, which blocks fruit swaps.
  - First-clear server announcement.
- **`CombatService`:** you can only hit enemies you own (dummies are still shared), and damage numbers go only to the owner.
- **Client:**
  - **`EnemyViewController`:** builds your enemies' bodies and animates them procedurally. Idle breathing; walking bounce with stepping feet and swinging arms; a red flash with lean-back on wind-ups; a white flash and jolt when hit; shrink-away on death. Also health bars (a big gold-named bar for bosses).
  - **`ZoneController`:** toast on entering a zone ("⚠ you haven't beaten X: everything here will hunt you!" or "Recommended: Rare fruit"), plus a boss-defeated reward popup.
- **Data v4:** `Bosses = {}`. The migration turns old "stage 5 cleared" into zone-1 boss beaten. Storage slots and offline cap now count bosses beaten.
- **Retired:** StageService, StageController and the private arenas (no longer in the bootstraps; files kept). DevHook `SetHighestStage` became `SetBossKills` + `ResetBossTimer`.
- **Tests passed:**
  - Migration gave `Bosses {"1":1}`. Entering zone 1 spawned 5 enemies + Bramble King, with bodies and health bars drawn; a Sproutling aggroed and hit the player.
  - A Sproutling kill paid +$25 and the count dropped (respawns in 20 s). A boss kill paid +$600, set Bosses 1→2 and showed the popup.
  - **Locked zone 3:** all 6 enemies (even the boss 267 studs away) closed in within 4 s. The test player at 100 HP died fast, which is expected at 9× scale.
  - **Unlocked zone 2:** enemies stayed home until approached.
  - No script errors.
- **Not yet tested by hand:** a full fight with real abilities, the wind-up and hit animations up close, boss mechanics in zones 2–5, and performance with 8 players.

### Real enemy & boss art: 20 AI-generated meshes (built + tested 2026-10-20)
- **All 20 zone 1–5 enemies and bosses** now have textured stylized meshes, made with Studio's AI mesh generator (generate_mesh via MCP).
  - **Bosses:** Bramble King (tree king with gold crown), Dune Wyrm (crowned sand worm), Murk Hydra (multi-headed swamp dragon), Frost Giant (ice golem), Volcano Golem (rock golem with a volcano on its head).
  - **Critters:** pear sprout, walnut spitter, leafy thorn boar, cactus, goggled sand blob, scorpion, lily-pad blob, frog, croc, snowball, ice crystal, yeti, ember rock, magma blob, lava ram.
- **Where they live:** `ReplicatedStorage.Assets.EnemyModels.<EnemyId>`. Each is a flat Model of MeshParts named `Head` / `Foot` / `Leg` / `Arm` for the animator. The pivot is at bottom-center, rotated so the creature's face points along the pivot's LookVector (attribute `Facing` records which axis the mesh faced).
- **How they're used:** `EnemyModels.Build` uses the template when one exists. Its parts replace the primitive body on the same rig, so hitbox, AI and every procedural animation are unchanged; the primitive body is now only a fallback.
- **Generator notes:**
  - Running too many jobs at once makes them fail; **2 at a time** worked.
  - Some prompts failed moderation ("toad", "spits", "angry"). Neutral wording ("mascot", "toy figure") passed.
  - Models face inconsistent directions (-X or -Z), so check each before saving.
- **Tested in play:**
  - Zone 1: the Bramble King mesh stood on the ground, faced the player and showed its boss bar.
  - Zone 5 (locked): Magma Spitters, Cinderlings, Lava Ram and the Volcano Golem all converged on the player with the new art and health bars.
  - No client or server errors.
- **Not yet checked:** every model up close in motion (feet/arm animation on meshes), and the facing of the small round critters (some were judged from one angle).

### Zone 1 polish: short grass, enemies stay in bounds, real animations (2026-10-20, user feedback)
- **Tall grass hid small enemies.** Scripts can't change grass length, and only the `Grass` material grows blades. Zone 1's walkable area inside the walls is now `LeafyGrass` (same green, no blades); the hills outside keep the lush tall grass. The theme field `inner` and `WorldGen.PaintInner(id)` do this, and BuildTerrain runs it so rebuilds keep it.
- **Spitters ran up the hills and through the invisible walls.** Enemy roots don't collide, so the walls never stopped them. `EnemyService` now clamps every walk target to the flat middle of its zone's path: ±42 studs (`PathHalfWidth - 20`, because the hills reach ~16 studs inside the walls), and inside the zone's own Z range. Kiting back-off is shorter (12 → 8 studs). **Test:** over 12 s of fighting at the path edge, the furthest any enemy got from center was 33 studs.
- **Animations looked like a very fast hop.** `EnemyViewController.animate` was rewritten:
  - **Pace:** speed comes from the replicated root velocity (smoothed), with one bounce per step of length `max(2.5, size × 1.6)`. Bigger enemies take slower, heavier steps.
  - **Feet:** alternate left/right with lift + reach. Four-legged enemies move diagonal pairs.
  - **Arms:** swing from the shoulder, opposite the feet.
  - **Body:** leans forward and rolls side to side while walking. Idle has breathing, sway and slow looking around.
  - **Wind-up and lunge:** a wind-up leans back, raises the arms and flashes red, then a 0.22 s lunge forward.
  - **Hits:** a gentle jolt + white flash.
  - **Smoothing:** all pose values ease (exponential smoothing), so nothing snaps.
  - **Measured:** a chasing Sproutling bobs ~0.25 studs ~2.7 times/s.
- **Known, deferred (user):** zones 2–5 reuse the same 4 AI kinds under new names. Per-zone behaviours/mechanics come later; we're focusing on zone 1 until its feel is right.

### Zone 1 fight feel: telegraphs back, boss arena, turret spitters, chase limit (2026-10-20, user feedback)
- **The red telegraphs were missing.** Enemy telegraph FX (`EnemyFX`) used to be drawn by StageController, which was retired with the arenas. `EnemyViewController` now forwards every EnemyFX to `CombatFX.EnemyFX`, so the boss slam circle + shockwave, volley landing rings, the charger's **red charge lane**, roars and spawn/death poofs are back.
- **Boss feels like a boss again:**
  - It stays inside a 40-stud arena around its spawn (`Zones.BossArenaRange`) instead of chasing, and stands and faces you to attack.
  - Roar + "👑 The Bramble King awakens!" when it wakes.
  - A **big boss bar at the top of the screen** while it's awake (the floating bar is hidden for bosses).
  - Leaving the arena area resets it (heals, walks home).
- **Spitters are turrets:** they never move from their spot and always turn to face you (tested: 0 studs moved, facing 1.00 while circling them).
- **Melee and chargers face their target before attacking.** Chargers turn to the charge direction.
- **Chase limit:** normal enemies give up, walk home and heal once you're more than **50 studs from their spawn** (`Zones.ChaseRange`; tested: aggro drops and the Sproutling walks back to its spawn). Locked zones (`AlwaysAggro`) still hunt you everywhere in the zone.
- **Last 5 fruit models added:** the user's 5 "AuxScene" meshes were identified by look and filed into `ReplicatedStorage.Assets.FruitModels` as **Bubble** (bubble cluster), **Volt** (blue/yellow lightning), **Ember** (red flame), **Sprout** (green/cream vine bulb) and **Rift** (purple swirl). **All 15 fruits now have real models.** The existing "Gravity" model stays Gravity, since a separate Rift model now exists.
- **Tests:** charge lane and Thornback wind-up seen in play. Boss SlamWarn → Slam fired with the red circle, the top boss bar was visible and BossFight was on. Chase limit and turret tests passed. No errors.

### Enemy animation "pop" pass: squash & stretch, boss poses (2026-10-20, user feedback: "lackluster", boss "too nonchalant")
- **`EnemyViewController` animator rewritten (client only, zero server cost):**
  - **Squash & stretch on the real meshes** (MeshPart Size scaled around the ground point so feet stay planted). Bodies stretch on the way up of each step and squash on landing.
  - **Spawn** pops in with an elastic overshoot. **Death** hops, spins 200° and shrinks away.
  - **Ready stance** when aggroed: crouched bounce for critters, heavy breathing with clenched arms for big enemies.
  - **Action poses driven by the telegraph events**, so the body always matches the attack:
    - `Windup`: crouch + lean back + arms back + tremble + red flash, then `Strike`: a stretched lunge.
    - `SlamWarn`: **boss rises, stretches and lifts both arms high** (measured: +2.2 studs, arms +8.6, height 12.5→14.3, red flash), then `SlamHit`: **crashes down** (−2.9 studs, squashed to 10.1) with screen shake.
    - `Roar`: chest out, head back, arms wide, shaking (on waking and when summoning).
    - `ChargeWarn`: charger crouches low, nose down, paws the ground, then a stretched-out dash.
    - `Seed`: spitters recoil after firing.
  - **Heavy enemies stomp:** dust at every step; boss steps shake the camera when you're within 60 studs.
  - **Enraged bosses** get a pulsing red outline and move 40% faster (server now sets the `Enraged` attribute).
  - **Hits:** a squash punch + white flash (half strength on bosses).
- **`CombatFX.Shake` / `CombatFX.Dust`** are exposed for this.
- **Workflow gotcha:** a playtest started right after editing files can run the *old* script, because Script Sync hadn't pushed the change yet. Check the Studio Source (or wait a couple of seconds) before pressing Play.
- **Tests:** the boss slam pose was measured as above and screenshotted mid-wind-up (red, arms up over the red circle). No errors.

### Sprint + every zone plays differently: new enemy kits and boss move sets (2026-10-20)
- **Sprint:** new `SprintController`. Hold **Shift** (touch: 🏃 toggle button) for 26 studs/s instead of 16, with the FOV widening 70→78.
  - It also applies the Speed upgrade (`GameSettings.SpeedPerUpgrade`, Phase 5) and **slows** (player attribute `SlowUntil`, ×0.55; tested 16→8.8→16).
  - `StarterPlayer.EnableMouseLockOption` is off so Shift is free.
- **New attack kit `Services/EnemyMoves`** (server; telegraphed, dodgeable, distance-checked):
  - Circle, Ring (donut; you dodge by stepping into the ring that just fired) and Line attacks.
  - Lob (colored arcing shot with a landing ring) and Pool (puddle that hurts twice a second).
  - Slow-on-hit. FX kinds `Tele` / `Hit` / `Pool` / `Lob` / `Pose` drawn by CombatFX.
- **Zone enemy kits** (`Config.Enemies`, new Kinds and fields):
  - **Desert:** Cactling **burrows** (can't be hit), tunnels to you and bursts up under a red circle. Dust Spitter fires a **3-shot fan**. Sand Scorpion **double-charges**.
  - **Swamp:** Bogling **leaps** onto your spot. Toad Spitter's shots leave **poison puddles**. Croc charges then **chomps** (end slam).
  - **Tundra:** Frostling bites **slow** you. Ice Archer is a **sniper** (red line, then a fast slowing shot). Yeti charges then **slams** (slows).
  - **Ember:** Cinderling runs in, **swells up and explodes**, leaving fire. Magma Spitter fires 2 shots that leave **lava puddles**. Lava Ram double-charges and leaves a **fire trail**.
- **Boss move sets** (`Moves` list; a boss never repeats the same move twice in a row; enraged at 50% = faster cooldowns and bigger versions):
  - **Dune Wyrm:** Erupt (dives underground, can't be hit; 3–4 eruptions under you; resurfaces at the last one), SandRing (two rings of sand balls; stand between), SandBlades (3–5 fanned lines), Slam, Summon.
  - **Murk Hydra:** PoisonSpit (3–5 lobs leaving poison puddles), Tidal (huge wide wave line), Slam, Summon.
  - **Frost Giant:** IcicleRain (9–14 small circles around you, each slows), FrostWave (fanned slowing lines), FreezeSlam (20-stud slow slam), Summon.
  - **Volcano Golem:** Meteors (5–8 circles chasing you, leaving lava), Eruption (4 fire rings bursting outward one after another), LavaCross (4–8 lava lines leaving fire), Slam, Summon.
  - The Bramble King keeps its original pattern.
- **New client poses:** Burrow / Emerge, Leap (crouch, arc, squash landing), Swell (puffing up, trembling, red), Cast (arms raised, channelling). Burrowed enemies shrink underground and leave a dust trail. Spitters recoil on every shot.
- **Bug found and fixed:** the boss's "last move" note shared the `LastMove` field with the movement timer, which broke every enemy's AI after a boss's first move. It's renamed to `LastBossMove`.
- **Tests (automated tour with a healed test character):** every kit above was observed firing its FX and poses in zones 2, 3, 4 and 5; the slow was applied in zone 4. Screenshots: Wyrm SandBlades lanes and Golem fire rings. No client or server errors.
- **Not yet tested by hand:** difficulty/balance of each zone with a real fruit (all numbers are first guesses), holding Shift with a real keyboard (the logic is tested; key simulation isn't allowed), and mobile.

### Zones 6–8 finished: Crystal Caverns, Skyreach Isles, Celestial Expanse (2026-10-20)
- **All 8 zones are now playable**, each with its own enemy kit, boss and 3D models (12 new generate_mesh models, so 32 enemy templates in total).
- **New attack mechanics** (`EnemyMoves`):
  - **Knockback**: `Knock` power, pushed by the player's own client via the `Knock` EnemyFX; negative power pulls.
  - **Slowing puddles** (`Pool.Slow`).
  - Shared boss moves recolor via `MoveColor`.
  - Generic `rain` helper.
- **New boss moves:** PrismBeams (8–12 beams sweeping around), CrystalPrison (a ring around you, stay inside, then the centre shatters, get out), ShardStorm, LightningStorm, GaleWave (fanned knockback lines), Dive (leaps and crashes onto you, knockback), GravityWell (pulls you in for 2.6 s, then implodes; sprint away).
- **Enemy kit additions:** `SpinRadius` (melee spins in place; new Spin pose with two full turns), `KnockOnHit`, `Bolts` (ranged calls lightning circles on you), sniper `Shots` (prism split into 3 beams).
- **Zones:**
  - **6, Crystal Caverns** (×243, Epic recommended): Shardling (spin attack), Prism Turret (3 split sniper beams), Geode Golem (3 dashes), **Crystal Queen** (PrismBeams, CrystalPrison, ShardStorm, Slam, Summon).
  - **7, Skyreach Isles** (×729, Legendary): Puffling (knockback bites), Storm Sprite (calls 3 lightning bolts), Sky Ram (knockback charge + slam), **Storm Roc** (Dive, LightningStorm, GaleWave, Slam, Summon).
  - **8, Celestial Expanse** (×2187, Legendary): Starling (phases through space like a burrower), Comet Caster (gravity puddles that slow), Meteor Beast (double charge, slam, void trail), **Void Emperor** final boss (GravityWell, Meteors, Eruption rings, PrismBeams, Dive, Summon).
  - Rewards scale ~×3.6 per zone; first-clear seeds go up to Tempest; the zone 8 boss can drop Eclipse seeds.
- **Tests (automated tour, healed test character):** every kit fired in zones 6, 7 and 8 (spins 43, prism lines 49, knockbacks 43 with a max push of 74, burrows 17, void puddles 27). The Void Emperor was screenshotted mid-fight. No client or server errors.
- **Model facing:** Puffling, Crystal Queen and Storm Roc face +X; the other zone 6–8 models face -Z (recorded in each template's `Facing` attribute).
- **Not yet tested by hand:** balance of every zone with real fruits (all numbers are first guesses; zones 6–8 are very high scale), the gravity well and crystal prison with a real player, and whether knockback feels good.

### Premium HUD pass (2026-10-20, user feedback: UI looked "cheap", buttons cluttered on the left)
- **Cash bar** moved to top center: wide dark glossy pill with gold rim, big shiny gold coin, green amount + "+$X/s", green "+" button (toast "Cash packs coming soon", future Robux hook), drop shadow, shine sweep.
- **Menu split into two columns**: left = Plants / Fruits / Index (your stuff), right = Shop / Upgrades / Base. 84 px candy buttons with white inner rim, drop shadow, periodic shine sweep, hover grow + tilt, captions under the buttons.
- **Real 3D fruit icons spin** on Plants (Sprout), Fruits (Eclipse) and Shop (Ember) via `UIKit.Spin`.
- **Shop is the featured button**: idle bob, live restock countdown (`ShopSync`/`GetShop` EndsAt vs server time), red "NEW" badge on each restock until opened.
- **Windows**: dimmed click-to-close backdrop, slide-up + pop entrance, shine on the title bar.
- New UIKit helpers: `Shine`, `Shadow`, `Spin`.
- **Fix:** `UIKit.FruitIcon` now fits its camera to the model's bounding box. The 5 newest models (Sprout, Ember, Bubble, Volt, Rift) are 6 studs instead of 1, so their icons used to show up as a blank colour everywhere.
- Banners moved down to y=92 so they sit under the cash bar.
- **Tests:** playtest screenshot with no script errors; all icons render and the shop timer counts down. **Not yet tested by hand:** clicking through the windows, the NEW badge on a real restock, and mobile layout.

### Robux store + offers HUD (2026-10-20, user feedback: UI should make you WANT to grind and spend)
- **Config/Monetization.luau**: every pass and product in one place. **All Ids are 0 (placeholders)**, so the store shows the planned price and the server answers "coming soon". To go live: create each pass/product on the Creator Dashboard and paste its Id; the store then shows the live price automatically.
  - Passes: 2x Cash (R$299), 2x Luck (R$399, restricted), VIP (R$249: gold [VIP] chat tag), +2 Plant Slots (R$149), +50% Damage (R$199), +25% Speed (R$99), +12h Offline (R$99).
  - Products: Starter Pack (R$49, one-time, shows "was R$199": $10K + Frost/Volt/Magnet seeds), cash packs R$29/79/199/449 worth 10 min / 30 min / 2 h / 6 h of your current income (minimums $1K/$5K/$25K/$100K), so they stay worth buying late game.
- **All pass perks work**, via `Economy.HasPass(data, key)` and data.Passes: 2x Cash doubles collector payouts and the shown rate; 2x Luck plugs into GardenService's mutation multiplier (only when not PolicyService-restricted); +2 plants in Economy.PlantCap; +50% in CombatService.DamageMultiplier; +25% in SprintController; offline +12 h was already wired.
- **MonetizationService**: checks UserOwnsGamePassAsync on join, PromptGamePassPurchaseFinished grants and saves, ProcessReceipt records each PurchaseId in data.Receipts (no double grants, keeps the newest 100) and force-saves. PolicyService sets the `PaidRandomRestricted` attribute (on a failed check: restricted on live servers, allowed in Studio). Restricted items (cash packs, 2x Luck, Starter Pack) are hidden in the store and refused on the server.
- **Free gift** (no Robux, retention hook): claim every 15 min for 3 min of income (minimum $250). Saved in data.LastGift. HUD button shows a countdown, then "CLAIM!" with a red ! badge.
- **StoreController**: Store window with a rainbow-framed Starter Pack banner (LIMITED ribbon, crossed-out price, 75% OFF, spinning seed fruits), game pass cards (spinning fruit icons, OWNED tick) and cash-pack cards showing the live cash amount.
- **HUD**: rainbow 💎 STORE button at the top of the left column; the cash bar's "+" opens the store; a top-right offer row (Starter, x2 Cash, Free Gift) with rainbow fills, wobbling icons and "ONLY R$..." labels. Owned or restricted offers hide themselves. Menu icons are bigger and pop out of their buttons. New `UIKit.Rainbow` (scrolling hue gradient).
- Bootstrap: MonetizationService (before DataService) plus DevHook commands GrantPass, GrantProduct and ClearPasses. ClientBootstrap: StoreController. Backups updated.
- **Tests:** no errors. Granting 2x Cash + VIP worked (VIP attribute set); a CashS pack paid +$104,400 (= 10 min at the doubled rate); the gift paid $31.3K, then refused with "Next gift in 15:00"; the x2 Cash offer hid and 2 cards showed OWNED. Found and fixed: the rate label didn't refresh on pass changes. Test passes cleared afterwards (the test cash stays in the Studio save).
- **Not yet tested:** real purchase prompts (needs real Ids), the VIP chat tag in a live chat, the luck pass's effect on rolls, and mobile layout.

### UI polish round 2: unique icons, seed shop grid, shop moved (2026-10-20, user feedback)
- **10 new static 3D icons** in `ReplicatedStorage.Assets.Icons`, shown via the new `UIKit.ModelIcon(name, size)` (camera fits the bounding box; `IconYaw` attribute picks the viewing angle). Made with generate_mesh and scanned for scripts (none). House (Base), SeedBag (Shop), Sapling (Plants / +2 Plant Slots), Clover (2x Luck), Crown (VIP), Fist = boxing glove (+50% Damage), WingedBoot (+25% Speed), Moon (+12h Offline), CashStack (2x Cash). **Upgrades** is built from parts (two glossy green up-chevrons in translucent glass shells) because the generator couldn't make clean chevrons.
- **No more spinning icons**: menu buttons and pass cards are static. Only featured packs (the Starter Pack banner) animate. Menu icons are sized to sit inside their buttons. Store/Monetization use `Icon3D` (the `Fruit` field is gone).
- **Pass prices raised**: 2x Cash 399, 2x Luck 499, VIP 349, +2 Plants 249, +50% Damage 299, +25% Speed 149, +12h Offline 149 (Damage/Speed/Offline were x1.5 as asked; the rest a bit higher too). Starter Pack stays R$49.
- **Seed shop redesign**: 860x600 window, 3-column grid of 250x300 tiles. Each tile has a rarity ribbon, stock pill, a big seed picture on a spotlight, "<Name> Seed", income + grow time, and a big price button. A dark NO STOCK / SOLD OUT cover replaces the old greyed card. The fruit itself is no longer shown, so it's a surprise. Seed art comes from `Config/SeedImages.luau` (fruitId -> uploaded image); fruits without one get a rarity-tinted mystery seed drawn with UI.
- **Image uploads work**: serve the PNG from a local http server (scratchpad/img, `python -m http.server 8765`) and call upload_image with the localhost URL. Magnet seed uploaded as rbxassetid://79101899704033 (Image type; it hadn't passed Roblox moderation yet at the end of the session).
- **Seed shop + leaderboards moved to the back of the hub**: shop pivot (371, 41.5, 1160) at the end of the center path, facing -Z toward spawn and plots; Heaviest board at (319, 53.5, 1166) and Likes at (423, 53.5, 1166), both facing -Z like the shop. Moved one tree and shelved one tree + one flower patch (ServerStorage.Shelved). Everything finds them by name, so no code changes were needed.
- **Known quirk:** a ViewportFrame icon disappears while its card is partly scrolled out of a ScrollingFrame (Roblox clipping); fine once scrolled into view.
- **Not yet tested:** Magnet image display after moderation, and mobile layout.

### Icon fit fix + all 15 seed images (2026-10-20, user feedback: icons cut off)
- `UIKit.ModelIcon` now fits each model exactly: it projects the 8 bounding-box corners from the icon's own viewing angle (IconYaw) and backs the camera off until all fit, with a 0.95 margin; depth counts half because rounded meshes don't reach their box corners. No more cut-off crown, glove, sneaker, sapling, moon or house. Menu icon viewports are BUTTON_SIZE-8; pass card icons are 100 px.
- **All 15 seed images** from the "Seed Images" folder (ChatGPT, unnamed; identified by eye, matching the Fruits.List order). White background removed with an edge flood-fill (keeps white details like Breeze's swirls), cropped, 512x512, uploaded, ids in `Config/SeedImages.luau`. They load in the shop (images load lazily when the window shows them).

### Phone layout: compact mode (2026-10-20, user request: check phones before the next big step)
- **How it was checked:** an iPhone 14 landscape (844x390 pt) simulated inside a Studio playtest. Everything outside the phone was masked; the notch (47), top bar (58) and home-bar (21) safe areas, the 0.55 UI scale floor, and Roblox's small-screen jump button (70 px) and thumbstick (90 px) were drawn in. Problems found: offers overlapped the Shop button, the sprint button covered Upgrades/Base, the thumbstick covered Index, small text (~7 px) was unreadable, and the seed shop poked into the top bar.
- **Compact mode** (`UIKit.IsCompact()`: screen under 560 px tall). `UIKit.ScreenScale()` uses Y/560 on phones (~0.70 on an iPhone 14, was 0.55). Left menu = 2x2 grid in the top-left corner; right menu = one row under the offers; offers unchanged. Desktop and tablets keep the side columns.
- **Studio phone test:** set workspace attribute `DebugViewportY` (e.g. 390) in Edit mode before Play (Studio only; remove it afterwards).
- Sprint touch button moved to just left of the jump button (`UDim2.new(1, -112, 1, -18)`).
- **Windows are capped to the screen** in `UIKit.OpenWindow` (design size stored in `window.Size`); the frame shrinks and its list scrolls.
- **Seed shop on phones:** 2-column wide row cards (390x124: seed art left, name/income/stock, price button right); the "same stock in every server" note is hidden for more list room. Mutation odds footer stays (paid-random policy).
- Store pass descriptions shortened (bigger text everywhere). 2x Luck keeps its odds note.
- **Bug fixed:** at startup the camera briefly reports a tiny ViewportSize, which made every device pick the phone layout. `viewportY()` now waits for a real size.
- **Not yet tested:** a real phone or Studio's Device Emulator (real touch controls, other aspect ratios like tablets and small Androids), and the Plants/Fruits/Index windows on phones (they get the size cap but no compact layout of their own).

### Plant redesign: 15 painted plants matching their fruits (2026-10-20, user request)
- **New painted plant meshes** (generate_mesh, 2 parts each, scanned for scripts: none) in `ServerStorage.Assets.PlantModels.<FruitId>`. Each template: parts named `Leaves` (canopy, gets mutation tints) and `Trunk`, 8 studs tall at scale 1, pivot on the soil, attributes `Hang1..3` (model-local fruit points), optional `FloatFruit` and `ManualHangs`. `PlantModels.Build` uses the template when there is one; the old primitive builders are kept as a fallback.
  - Sprout = swirl-leaf storybook oak with a vine-wrapped trunk · Stone = bonsai on a boulder ring · Breeze = cloud willow with wind wisps · Ember = flame-petal tree on a charred lava-cracked trunk (warmed to orange) · Bubble = lilac bubble-cluster coral · Syrup = giant honey sunflower (kept from the original idea) · Frost = snowy icicle pine growing out of ice crystals (kept) · Volt = lightning-bolt trunk with a crackling blue canopy (trunk tinted yellow) · Magnet = red/blue horseshoe trunk; fruits **float** in a column between the arms (`FloatFruit`) · Prism = pastel crystal-shard canopy on a pearl trunk · Echo = speaker-horn flowers, fruits under 3 horns (manual hang points) · Rift = galaxy-speckled violet canopy on tentacle roots · Gravity = canopy with an orbiting planet ring · Tempest = swirl storm cloud with lightning bolts · Eclipse = half sun / half night canopy.
  - Extras per plant (cheap lights/particles): fire sparks, electric sparkles, frost glints, magnet red/blue sparkles, void glow, sun sparkles.
- **Smaller fruit:** `FRUIT_SIZE` 1.6 -> 1.2 at scale 1 (average weight). Heavy rolls still grow via `Weights.VisualScale` (up to 2.1x); a 6x roll still hangs comfortably under the canopy.
- Mutation canopy colours now use `tint()` (SurfaceAppearance.Color), so Golden/Crystal/Corrupted/Celestial recolour painted textures. Template mesh textures are converted to SurfaceAppearance for this.
- **Tools:** `ServerStorage.DevTools.PlantPrep` (Studio-only ModuleScript): turns a fresh generate_mesh plant into a template (keyword -> fruit id, names parts, scales, pivots, raycasts hang points under the canopy with precise collision) and builds a preview row. Usage: `require(game.ServerStorage.DevTools.PlantPrep:Clone())({ "Ember" })`.
- **Regenerated:** Ember (first try had a speck canopy), Rift (box canopy), Tempest (broken cone).
- **Tests:** all 15 previewed with 3 average fruits; heavy-fruit check; playtest in the real garden (Syrup, Ember x2, Frost, Golden Sprout) with no script errors. Brand-new meshes log "Asset content representation is being generated" until Roblox finishes processing them (harmless).
- **Not yet checked:** every plant's growth stages in the garden (they all scale from the same ScaleTo), and the Eclipse plant at its full size (biggest at 4.6 scale, ~32 studs) next to neighbours.

### Hotbar seed art, fruit facing, new Upgrades/Base icons (2026-10-20, user feedback)
- **Hotbar seeds** now show the seed images (`Config/SeedImages`) with a small name under each and the count in the top-right. Fruits stay 3D models elsewhere.
- **Breeze/Tempest model mix-up found:** `ReplicatedStorage.Assets.FruitModels.Breeze` is a second Tempest-style model (vortex + lightning bolts), so every place that shows the Breeze *fruit* model (plants, Index, Fruits window) looks like Tempest. There is no real Breeze model yet. The user needs to make one from `3D gen/Images/Breeze.png` (drop it in as FruitModels.Breeze).
- **Fruit facing:** every imported fruit model shows its decorated front at 90 degrees yaw (checked all 15 from 4 angles). `UIKit.FruitIcon` uses `FRUIT_FRONT_YAW - 15` (slight 3/4 view); fruits hanging on plants use `FRUIT_FRONT_YAW + 180` (+/- a little per slot) because plants are viewed from -Z. Fixes the Eclipse icon facing away.
- **New icons** (generate_mesh, no scripts): Upgrades = straight golden arrow with an emerald (SurfaceAppearance tinted gold); Base = garden plot with a picket fence, a tree, sprouts and a watering can (kept under the icon name "House" so the HUD needs no change). Old chevron and cottage icons moved to ServerStorage.Shelved.
- Test leftovers: 1 each of Breeze/Volt/Tempest/Eclipse seeds were given to the Studio test save (DevHook has no "TakeSeed").

### Inventory rework: backpack + 9-slot hotbar, absorb, battle slots (2026-10-20, user design)
- **One backpack** for seeds (stacks) and every picked fruit (`data.Storage`). Capacity raised: 40 fruits + 1 per zone cleared (up to 8) + Robux bonus, hard cap 100. Fruits are never lost: absorbing a tree fruit or a backpack fruit when you already have one puts the old one back; it's refused if the backpack is full.
- **9-slot hotbar** (HotbarController): backpack button (+ ` key) then slots 1-9. Layout saved in `data.Hotbar["1".."9"] = "S:<fruitId>" | "F:<storageId>"` (SetHotbar remote, server-validated; an item lives on one slot). New items auto-fill empty slots. Seeds show seed art, fruits the 3D model + kg + mutation-coloured name. Selecting a seed = planting mode (unchanged); selecting a fruit shows **Absorb / Sell** above the bar. Roblox's own Backpack CoreGui is disabled.
- **Backpack window**: absorbed fruit (Un-absorb), 3 battle-slot tiles, grid of every item, and a detail bar (To Hotbar / Absorb / ⚔️ Battle / Sell). "To Hotbar": tap an item, then tap a hotbar slot (the hotbar draws above the backdrop while the window is open). Can't open in combat areas (closes on entering one).
- **Absorb** replaces "eat" everywhere (tree button "✨ Absorb", messages). When you absorb a backpack fruit, your old fruit takes the same hotbar and battle slot (`remap`).
- **Absorbed card** (bottom right, FruitsController): spinning model, name, Un-absorb (hidden in combat). On phones it sits above the jump button.
- **Battle slots**: `Economy.BattleSlotCount` = cash slot (`data.BattleSlots`, BuyBattleSlot, $1M = `GameSettings.BattleSlotPrice`) + passes `BattleSlot2` (R$249) and `BattleSlot3` (R$349) in Config/Monetization (Id 0 placeholders). `data.Battle` = storage ids. In combat areas only battle-slot fruits can be absorbed (timed 4 s, damage cancels); un-absorbing is blocked. SetBattle only outside combat.
- Removed: the Fruits menu button and the "My Fruits" window. The FruitsController now only does the absorbed card, the battle column and the absorb progress bar.
- No data migration needed: the old Storage/Power carry over as backpack/absorbed; Hotbar/Battle/BattleSlots are new template fields (Reconcile fills them).
- **Tests (playtest, server data checked):** 9 slots built with seeds + fruits; SetBattle refused before buying; buying the slot charged exactly $1M; absorbing Syrup put the Giant Frost back on the same hotbar slot 4; in Zone 1 absorbing a non-battle fruit was refused, the battle-slot fruit started a 4 s absorb, and un-absorb was refused. No script errors.
- **Not yet tested by hand:** "To Hotbar" placement by tapping, selling from the hotbar action bar, a full backpack, and the phone layout of the backpack window.

### Economy change: income capsules replace plant income + Minecraft-style backpack (2026-10-20, user design)
- **Plants no longer earn passively** (`Economy.PlantCashRate` returns 0; collector pad removed from the plot template, moved to ServerStorage.Shelved.PlotCollector). Main income = selling fruit + enemy/boss kills. Plant labels / tree card / Plants window no longer show $/s.
- **4 income capsules** at the front of every plot (outside the fence at local x = -31, -20, 20, 31; z = -42): gold rim, dark base, neon pad, glass dome, FruitSpot attachment, Info billboard, ProximityPrompt. Capsule N unlocks after beating **Zone N's boss**, then is bought with cash (`GameSettings.CapsulePrices` = 5K / 75K / 1M / 15M, in order). Owned capsules hold one backpack fruit (`data.Capsules["N"]`, `data.CapsulesOwned`) and earn `Economy.CapsuleRate` = fruit $/s x mutation x weight (x 2x Cash pass), paid every 5 s with no collecting. Taking a fruit out returns it to the backpack and it stops earning; placing into a filled capsule swaps.
- `IncomeService` rewritten as the capsule service (CapsuleAction remote: buy / place / swap / take out, server-checked distance). Offline: capsule rate x OfflineIncomeRate x min(time away, offline cap). `Economy.TotalCashRate` = capsule income, so the HUD "+$/s", cash packs and free gift scale with capsules.
- **CapsuleController** (client): E at a capsule uses the fruit selected in the hotbar/backpack (`HotbarController.SelectedFruit()`), else takes the fruit out. Prompts on other players' plots are hidden. Capsule fruits spin.
- **2x Cash** now doubles capsule income and fruit sales (description updated).
- **Backpack is now a Minecraft-style panel** directly above the hotbar (no window/backdrop): it lists only items NOT on the hotbar. Tap an item, then tap where it goes (backpack -> hotbar slot replaces; hotbar -> hotbar swaps; hotbar -> backpack area stores). New items go to the first empty hotbar slot, else the backpack. The panel header shows the absorbed fruit (Un-absorb) and the 3 battle slots (tap a fruit then a battle slot to assign). Fruit actions (Absorb / Battle / Sell) float above the panel.
- Client bootstrap: CapsuleController added (Studio + backup).
- **Tests:** capsule 1 bought for $5K (save had Zone 1 boss beaten), capsule 2 refused (locked); a Giant Frost placed earned +$41.5/s (cash rose 623 over three payouts) and left the backpack/hotbar; capsule billboards and the spinning fruit render; backpack panel opened with ` and moving slot 8 into the backpack worked. Fixed: HUD rate didn't refresh on capsule changes. No script errors.
- **Not yet tested:** take-out/swap by hand, offline capsule earnings after a real absence, capsules on a mirrored (right-column) plot, phone layout of the backpack panel. Balance (capsule prices, fruit sell values now being the main income) is a first guess.

### Real Breeze model, capsule fixes, drag & shift-click inventory (2026-10-20, user feedback)
- **Breeze model:** the user's upload (Workspace.AuxScene, no scripts) is now `FruitModels.Breeze`, scaled to the old size; the Tempest look-alike moved to ServerStorage.Shelved.BreezeOld_TempestCopy. Front shows at the usual 90 degrees.
- **Capsules ordered left to right** as seen from the front of the plot: Capsule1 at local x=+31 ... Capsule4 at x=-31 (template renamed and Index attributes updated).
- **Capsule labels fixed:** the Info billboard now hangs off the dome's top Tip part (StudsOffset 0, 2.6, 0) instead of a rotated cylinder, so it floats above the dome.
- **Capsule cash every second** (`CapsulePayoutSeconds = 1`): the HUD coin/amount pop now fires every second while any capsule holds a fruit.
- **Backpack grid uses the full panel width** (the dead strip on the left is gone).
- **Moving items:** tap-tap (kept), **drag & drop** (a copy of the tile follows the pointer; drop on a hotbar slot, on another slot to swap, or on the backpack area to store; drop on a backpack item to swap), **Shift-click** (hotbar -> backpack when open, backpack -> first empty hotbar slot), **gamepad**: Y on the highlighted slot quick-moves, Select toggles the backpack. Drags start from UserInputService + GetGuiObjectsAtPosition (works for mouse and touch).
- **Tests:** drag from the backpack to slot 8 worked; Shift-click both directions worked; capsule labels show above domes; HUD shows +$41.5/s. No script errors. **Not tested:** a real gamepad (Y / Select) and touch drag on a phone.

### Item names: "Seed"/"Fruit" + "..." truncation (2026-10-20, user request)
- Hotbar/backpack tiles say "Volt Seed" / "Giant Frost Fruit" (mutation included). `fruitTitle` now ends in " Fruit" (also used by the action bar, sell confirm and absorbed card).
- Tile names and the fruit action-bar name use a fixed text size with `TextTruncate.AtEnd`, so long names end in "..." inside the tile instead of shrinking or overflowing. Tested with a 7-word mutation name.

### Fruit moves v2: Ember showcase kit (2026-10-20, user request: unique moves per fruit)
- **Move counts by rarity** (agreed): Common 2, Uncommon 3, Rare 4, Epic 5, Legendary 6, Mythic 7 (7th = self buff, e.g. Eclipse "Solar Eclipse"), Secret 7 + a gimmick. Counts are skills on top of M1. Slots/keys: M1 + Z X C V F G R (gamepad: R2 + X Y B L1 L2 R1 DPad-up). The ability bar is 900 px wide to fit 8.
- **Ember (Uncommon) kit**, the template for the other 14:
  - M1 **Flame Jab**: 3-hit combo (right jab, left jab, two-handed flame palm finisher: x2.2 damage, knockback, burn). Server tracks the combo (`Combo`, `Finisher`, `Abilities.ComboWindow` 1.1 s).
  - Z **Fireball**: fireball grows in the hand (0.18 s windup), thrown in a slight arc with a trail, explodes (Splash 9) with a fire burst, shockwave, sparks, smoke, scorch mark and screen shake. Burns.
  - X **Blazing Dash**: lunges 30 studs (LinearVelocity, stops before walls, can't be tripped), leaves burning ground, hits everything along the path. Burns.
  - C **Inferno Eruption**: charge (fire orb overhead, embers swirl in) -> slam -> 3 waves of flaming pillars + shockwaves spread out to 22 studs, knockback, FOV punch and shake. Burns.
- **New mechanics (any fruit can use):** `Burn = { Dps, Seconds }` damage over time (server ticks every 0.5 s; the `BurnUntil` attribute drives flames, embers and a glow on the enemy), `Splash` projectile explosions, `Dash` kind, multi-wave AoE (`Waves`, `WaveInterval`), M1 combos with finishers, projectile windup (`Delay`).
- **Character animation:** new `ClientModules/Poses` drives the R15 joints procedurally (overrides `Transform` on AnimationConstraints/Motor6Ds right after the animator, blends in/out). Poses: JabR, JabL, PalmThrust, Throw, Dash, Eruption. Played for everyone via AbilityFX (`CombatFX.Play` now takes the caster's character).
- **Tests (training dummies):** each move fired with no errors; the fireball hit for 38 and then burned 3 damage every half second; the combo finisher and eruption set dummies on fire; the dash went through a dummy without tripping. Toned down after the first screenshots: eruption pillars were too thick and bright and flashes washed out the screen.
- **Not done yet:** sounds, custom animations (Animation Editor / Moon Animator) to replace the procedural poses, and the other 14 kits (they still use the placeholder kit).

### All 15 fruit kits (2026-10-20, user loved Ember: "make unique ones for all the rest")
- **Kits** (`Config/Abilities`), skills on top of M1 (all M1s are combos with a finisher):
  - Common (2): **Sprout** Thorn Volley (3-shot fan), Root Snare (root) · **Stone** Boulder Toss (splash + knockback), Earthquake (2 waves, slow) · **Breeze** Wind Blade (piercing beam), Tailwind Dash
  - Uncommon (3): **Ember** (hand-made) · **Bubble** Bubble Barrage (5-shot fan, slow), Foam Geyser, Mega Bubble Burst · **Syrup** Syrup Shot (splash, slow), Sticky Puddle (root), Honey Flood (3 waves, slow)
  - Rare (4): **Frost** Ice Shards, Glacier Spikes (root), Icicle Rain (sky), Absolute Zero (root nova) · **Volt** Thunderbolt (beam), Lightning Step (dash), Storm Call (sky lightning), Overcharge · **Magnet** Iron Spikes (4-fan), Magnetic Pull (pull), Repulse (big knockback), Scrap Storm (sky)
  - Epic (5): **Prism** Prism Beam, Shard Fan (6), Crystal Cage (root), Light Step, Refraction Nova · **Echo** Sound Blast (beam + knockback), Echo Shots, Bass Drop (slow), Resonance (4 sound-ring waves), Sonic Boom (dash) · **Rift** Void Orb (splash + pull), Blink, Portal Rain, Rift Tear (beam), Event Horizon (pull nova)
  - Legendary (6): **Gravity** Gravity Orb, Crushing Field, Singularity (pull), Meteor Call (sky), Gravity Slide, Collapse · **Tempest** Chain Lightning, Gale Shots, Cyclone Dash, Thunderstorm (sky lightning x4 waves), Eye of the Storm (pull), Hurricane
  - Mythic (7): **Eclipse** Sunbeam (burn), Crescent Moons (5-fan, slow), Solar Dash, Moonfall, Starfall, Supernova, **R = Solar Eclipse** buff (x1.5 damage for 12 s, 45 s cooldown, glowing aura)
- **New mechanics:** `Slow = { Factor, Seconds }` (blue tint on the enemy), `Pull` (negative knockback toward the center), projectile `Count`/`Spread` fans, `Pierce` beams, `Kind = "Buff"` (player attributes BuffUntil/BuffMult, applied in `DamageMultiplier`; aura via `CombatFX.WatchBuff`), `Sky` strikes for ground AoEs.
- **Themed effect engine** (CombatFX "T*" styles: TCombo, TBolt, TBeam, TBurst, TNova, TDash, TBuff). Each fruit has a theme (colors, particle texture, signature "bit": leaves, rocks, wind puffs, bubbles, honey, ice shards, sparks + zigzag lightning, magnet orbs, crystals, sound rings, void orbs, gravity rocks, storm clouds, sun orbs) so shared styles look different per fruit. `Ability.Theme` is set automatically per kit.
- **Tests:** all 76 moves (15 fruits) played through CombatFX with 0 errors (ScriptContext watched for async errors). Server: Eclipse buff = x1.5 for 12 s; Sunbeam pierced + burned; Crescent Moons fan hit 3 times and slowed; Magnet and Tempest bars show 5 and 6 moves; Tempest Thunderstorm drew sky lightning.
- **Not yet done:** balance pass (damage numbers are first guesses; Mythic/Legendary tiers + buff hit hard), sounds, unique poses per fruit (all share Ember's pose set), Secret-rarity gimmicks, and hand-tuning the visuals of each fruit like Ember got.

### Boss fruit drops: 8 new fruits (2026-10-21, user request)
- **Fruits.BossList** (in `Fruits.ById`, NOT in `Fruits.List`, so they're never in the shop, garden or seed systems): Bramble (Epic, Z1, 5%), Dune (Epic, Z2, 4%), Venom (Epic, Z3, 3%), Aurora (Legendary, Z4, 2%), Magma (Legendary, Z5, 1.5%), Royal Gem (Mythic, Z6, 1%), Thunderbird (Mythic, Z7, 0.75%), **Cosmic (Secret, Z8, 0.4%)**. Chance per boss kill (`Zones.BossFruit`).
- **Drop** (`ZoneService.rollBossFruit`): goes straight into the backpack even past the cap, rolls weight + mutation, sets the Index (discovered + mutation), server-wide announcement in the rarity color plus a personal notice. Studio: DevHook `GiveBossFruit` (zone id).
- **Kits:** Epic 5 skills, Legendary 6, Mythic 7 (R = buff: Queen's Radiance / Rolling Thunder, x1.5 for 12 s), Secret 7 + gimmick: Cosmic has the shortest cooldowns in the game and **Cosmic Awakening** (R) = x1.75 damage AND every cooldown halved for 15 s (`CooldownMult`, player attribute BuffCdMult, applied on server and client). Venom's damage over time is **poison** (`Burn.Kind = "Poison"` -> green bubbling instead of fire).
- **Themes:** new pieces: thorns, sand, venom droplets, aurora ribbons, magma rocks, gems, feathers (+ lightning), stars. Buff auras now use the buffing fruit's own theme (BuffTheme attribute).
- Index lists the boss fruits after the shop fruits (silhouettes until found); the old "SECRET ???" card is gone. Capsules show a glowing orb for fruits without a model yet; icons use the color swatch fallback.
- **Tests:** all 56 boss-fruit moves played with 0 errors; a Cosmic drop landed in the backpack (13.85 kg) and the Index; absorbed it; Cosmic Awakening = x1.75 damage, x0.5 cooldowns, purple aura.
- **Waiting on the user:** 3D models for the 8 boss fruits (FruitModels.<Id>: Bramble, Dune, Venom, Aurora, Magma, Gem, Thunderbird, Cosmic).

### Fighting styles + combat sounds (2026-10-21, user request)
- **Fighting styles** (`Poses.For(fruitId, role)`): every fruit uses one of 4 styles, so moves look different per fruit:
  - **Brawler** (Ember, Magma, Stone, Gravity, Magnet): jabs, palm thrust, ground slam.
  - **Kicker** (Breeze, Volt, Tempest, Thunderbird): right/left kicks, spin-kick finisher, flying leap dash, stomp.
  - **Mage** (Prism, Gem, Echo, Rift, Cosmic, Aurora, Eclipse): one-hand casts, two-hand blasts, point-down bursts, arms-up sky casts, floating spin novas, glide dash.
  - **Nature** (Sprout, Bramble, Venom, Syrup, Bubble, Frost, Dune): whip sweeps, ground slam.
  - New poses: KickR/L, SpinKick, Leap, Stomp, CastR/L, CastTwo, CastUp, CastDown, Spin, Glide, SweepR/L, GroundSlam. Roles: Combo, Finisher, Bolt, Beam, Burst, Sky, Nova, Push, Dash, Buff (`ability.Pose` is now a role hint). Ember keeps its own poses.
- **Sounds** (`ClientModules/Sounds`): 25 free Creator Store sounds (all checked to load in-game). 3D at the effect, with slight random pitch. Each fruit theme maps events (Swing, Hit, Cast, Impact, Beam, Dash, Big, Buff) to a sound + pitch: fire for Ember/Magma, rock for Stone/Gravity/Dune, wind for Breeze, zaps/thunder for Volt/Tempest/Thunderbird, ice for Frost/Aurora/Prism/Gem, bubbles for Bubble/Syrup/Venom, magic and lasers for Rift/Echo/Cosmic/Eclipse. Swap an id in `IDS` to change a sound everywhere. Preloaded at start.
- **Tests:** all 132 moves (23 fruits + fists) played with 0 errors and 277 sounds started; the Volt kick pose was checked on screen.
- **Notes:** the sound picks were made by name and length without listening (can't hear from here), so the user should listen and swap any that don't fit. Real keyframe animations (Moon Animator) can replace the procedural poses later.

### Hover travel + Syrup impact sound (2026-10-21, user request)
- **Syrup sounds:** Sounds sets can layer a 2nd sound (entries 3/4). Syrup Hit = bubble + punch, Impact = bubble + rock thud, Big = stomp + bubble.
- **Hover travel** (`HoverController`): Q (PC, ignored while placing seeds), right stick click / ButtonR3 (console), 🛸 button (touch, above the sprint button). Raises the character 2.6 studs (`HipHeight`, `GameSettings.HoverHeight`); no vertical control; enemies can still hit you. Speed: **80** in the hub and in zones whose boss you've beaten (`HoverFastSpeed`), **34** in uncleared zones (`HoverSpeed`), applied through SprintController (player attribute HoverWalkSpeed). Toast on start says whether it's fast here.
- Server state: `SetHover` remote -> player attribute `Hovering` (ZoneService). Refused in boss fights and switched off when a boss fight starts; switched off on respawn.
- **Looks** (`CombatFX.Hover`, seen by everyone, themed by the absorbed fruit): Stone rides a floating rock slab (Toph style) · Breeze/Tempest/Thunderbird/Dune a spinning cloud · Ember/Magma fire jets from the feet · Magnet two red/blue magnets · Bubble a glass bubble around you · Volt a lightning board with crackles · Rift/Gravity/Cosmic a dark orb with an orbiting ring · everyone else a themed disc (ice, crystal, leaves, honey, slime, sound, sun...) · no fruit = white wind disc. Trailing bits (or lightning) while moving, gentle bob, light. Hover pose (lean forward, arms back) loops between attacks.
- **Tests:** Q toggled on (hip 2.94 -> 5.54, speed 80 in the hub) and off (restored, speed 16); all 24 looks built with 0 errors; Stone slab and Tempest cloud checked on screen.
- **Later:** a teleport game pass (R$49-99) is planned by the user.

### Hover v2 + passive cleared zones (2026-10-21, user feedback)
- **Hover extras** (`EXTRAS` in `CombatFX.Hover`), layered on top of each ride: **hands** = particle streams + glowing trails + light from both hands (Cosmic stars, Ember/Magma fire, Volt, Bubble, Syrup, Venom, Prism, Eclipse) · **orbit** = theme pieces circling your waist (Stone, Gravity, Magnet, Bubble, Prism, Gem, Sprout, Bramble, Dune, Magma, Cosmic, Eclipse) · **wings** = 3 layered flapping feathers per side (Thunderbird; glowing ribbon wings for Aurora) · **halo** = spinning ring behind you (Gem, Eclipse) · **storm** = mini thundercloud overhead throwing lightning (Tempest) · **pulse** = rings rolling off your back (Breeze, Echo, Rift) · **arcs** = lightning crackling around your body (Volt, Thunderbird, Magnet) · **aura** = particles all over you · **trail** = marks on the ground (scorch: Ember/Magma, ice: Frost/Aurora, puddles: Syrup/Venom, flowers: Sprout/Bramble).
- **Faster hover:** `HoverFastSpeed` 80 -> 110 in the hub and cleared zones (uncleared stays 34).
- **Passive cleared zones:** in a zone whose boss you've beaten (`run.Passive`, also set the moment you beat it), enemies and the boss no longer aggro on proximity; they only fight back once you hit them (the existing HealthChanged wake-up). Locked/uncleared zones are unchanged.
- **Hover vs bosses:** only refused / switched off against a boss you haven't beaten yet; rematches against beaten bosses keep hover (server `run.Passive` + client check).
- **Tests:** all 24 hover looks with 0 errors; Cosmic and Thunderbird checked on screen (fixed: wings first faced front-to-back); in Zone 1 (boss beaten) a nearby enemy stayed idle and the player took no damage, then one punch woke it (Aggro true).

### World + atmosphere pass: bigger zones, backdrops, day/night (2026-10-21, user request)
- **Capsule labels:** empty, buyable and locked capsules show no billboard (the prompt explains them). A filled capsule shows a small label: 150×42, offset 1.8, MaxDistance 45 (`IncomeService.refreshVisuals`).
- **Plant labels:** visible up to 120 studs (was 70), height capped at 13 studs above the root so tall trees like Eclipse don't push the label off-screen, and drawn on top of everything (`GardenController`).
- **Day/night:** `ZoneController.updateSky` runs a 20-minute day, 70% daylight, synced to server time so everyone shares the same sky. Night fill light stays bright enough to fight. Zones keep their fog and tint; Zone 8 has `FixedClock` and stays night. Lighting: realistic skybox, bigger sun and moon, 3000 stars, atmosphere glare, environment lighting at 1, soft shadows, subtle sun rays.
- **Bigger zones (Config/World):** ZoneLength 330→460, PathHalfWidth 62→90, Amplitude 55→75, Wavelength 190→240. Enemy spawn sides scale with the half width (`ZoneService.spawnPoint`).
- **Backdrops:** `WorldGen.BuildBackdrop(id)` (Studio-only tool, `ServerStorage.Tools.WorldGen`) builds scenery outside each zone's walls:
  - Zones 1 and 4: snowy mountain ranges, with forests (zone 1) and pines (zone 4).
  - Zone 2: desert mesas, scaled 2–3.2 (larger ones towered over Zone 1).
  - Zone 3: dead trees and glowing mushrooms.
  - Zone 5: lava-capped ranges plus 3 smoking volcanoes.
  - Zone 6: crystal spires.
  - Zone 7: islets over a cloud sea.
  - Zone 8: planets and asteroids.
  Inside props 30→45 and outside props 45→70 per zone. `WorldGen` now requires a fresh clone of World so config changes apply. The whole world was rebuilt, then hub decor over the shop and leaderboards was removed again.
- **Tests:** playtest with 0 game errors. Zones 1–3 each spawned 6 enemies inside the path, and `ZoneAt` was correct. The clock advances and ambient light follows it. All 32 empty capsule labels are hidden. Zones 1, 2 and 5 checked on screen.

### Upgrades v1: scalable, zone-capped upgrades (2026-10-21, user design brief)
- **User brief:** no rebirth. The world must scale as new zones ship every 1–2 weeks. Balance for casual players first (not zone 8 in 2 hours); grinders get optional extras later (crafting, plant DNA, trading).
- **`Shared/Config/Upgrades.luau`** (all numbers), math in `Shared/Economy` (UpgradeCap / UpgradeCost / UpgradeAffordable / StatMultiplier / MaxHealth / IncomeBoost / LuckMultiplier). Design and table in DEVELOPMENT_PLAN §4.6.
- **Six upgrades:** Strength and Health (x3 per 10 levels, cap +10 per boss), Cash Boost (+5%, cap +5 per boss), Luck (+5% mutation chance, 20 levels), Garden Size (+2 plants, cap +2 per boss, max 16), Speed (+0.5, 20 levels).
- **Server: `UpgradeService`** handles the BuyUpgrade remote (id, levels 1–100): it checks the cap, buys as many levels as you can afford and charges once. It also sets the character's MaxHealth from the Health upgrade on spawn and after buying.
- **Hooks:**
  - CombatService damage uses the new Strength curve (replacing 1.06^L).
  - Kill, boss and capsule cash x Cash Boost (`Economy.CashMultiplier` now includes it).
  - GardenService mutation roll uses `Economy.LuckMultiplier`; `Mutations.MaxChanceMultiplier` 2 → 4 so the 2x Luck pass still matters with maxed Luck.
  - The shop odds line shows your real odds and luck multiplier.
- **Client: `UpgradesController`** opens from the HUD Upgrades button. Each row shows icon, Lv x/cap with a bar, before → after effect, a Buy button with the price, and MAX. At the cap it says which zone boss raises it.
- **Format** suffixes extended to 1e63.
- Bootstrap and ClientBootstrap orders updated in Studio and in `_manual-backups`.
- **Why Health matters now:** player HP was a fixed 100 while enemies hit 3x harder each zone (Zone 3 bosses could one-shot). Par HP now keeps up with zones.
- **Tests:**
  - All 6 upgrades bought, including MAX buys; caps refused with the right message; unknown id refused.
  - Health 20 → 900 HP, kept after respawn.
  - Ember jab at Strength 20 did 101 damage (9 x 1.25 x 9) on a training dummy.
  - Window checked on screen, 0 errors.
- **Dev account note:** test purchases are saved (Strength/Health 20, Cash 10, Luck 3, Garden 4, Speed 1). Harmless; DataStoreName changes before launch.
- **Pacing run + tuning (same day):** a fresh test profile (temporary DataStore `PacingTest_1`, then switched back to `PlayerData_v1`) and a client bot that fights its own zone enemies (M1 + all skills, travel time counted, Sprout = Common fruit, no dodging).
  - **Measured:**
    - Zone 1 at Lv0: ~20 DPS, ~7.5 kills/min, ~2.6 damage taken/s.
    - Zone 2 at Lv10: 36 DPS, 4 kills/min, 12.5 taken/s. Zone 2 is ~1.5x harder than par because Cactlings burrow and spitters kite.
    - Zone 3 at Lv20: ~180 DPS, 7.7 kills/min, ~22 taken/s. Exactly like Zone 1 at Lv0 relative to the 3x scale, so the x3-per-10-levels curve holds.
    - Zone 1 boss: Lv0 and Lv5 lose a face-tank fight (the boss heals when you die). At Lv10 it dies in 20 s with 58% HP left. So beating a zone boss needs most of that zone's 10 levels; dodging players need fewer.
  - **Model:** kill rate x 0.6 for real players, 8 boss kills/hr of the previous zone, capsules, ~60% of the Cash Boost cap, 40% of income spent on Strength/Health. The old costs gave Zone 1 = 2.4 h (too slow a start).
  - **Tuned:** Strength `$70 x 1.185^L`, Health `$56 x 1.185^L` (were $165 / $135 x 1.1623^L). Result: zones 1–3 ~1 h each, Zone 5 ~2 h, Zone 8 ~8 h, ~23 h active to beat Zone 8. Prices now: Str L0 $70, L9 $322, L29 $9.6K, L49 $287K, L79 $46.6M.
  - **Scaling note:** later zones take ~1.5x longer each (cost x5.5 per zone vs cash x3.6). Future zones should pay ~4.5x per zone (kills, boss, new fruits) to keep growth near 1.2x.
  - DevHook: new `SetUpgrade` ({ id, level }) in Bootstrap and its backup.
- **Retuned shorter (user, same day):** 23 h was too long. Kids have short attention spans, there are many similar games, and there's no side content yet, so long zones would mean mindless grinding. New target: **~8 h to reach Zone 8**. Strength `$65 x 1.17^L`, Health `$52 x 1.17^L`. Model per zone (h): 1.0, 0.7, 0.65, 1.0, 1.0, 1.6, 2.0 (reach Zone 8 at ~7.9 h), Zone 8 2.7 (beat it at ~10.6 h). Flatter curve: no zone is much longer than the last.

### Bigger hub, Fruit Town, quests, NPC camps, treasure chests (2026-10-21, user request)
- **Hub expanded** (the spawn area felt cramped):
  - Fence moved from X 190–553, Z ≤1234 to X 130–613, Z ≤1500.
  - Plot anchors moved outward (X 240 → 200 and 503 → 543), so the center lawn is ~70 studs wider. Plots clone onto anchors at runtime, so saved gardens are unaffected.
  - `WorldGen.Hub` / `SidePathX` updated (Studio-only tool) and the hub rebuilt: terrain cleared and refilled, new tree/flower spots, lamps extended.
- **Fruit Town** (behind the seed shop):
  - Cobblestone square with a fountain, 4 market stalls, lamps and 6 houses.
  - Back row: Elder's house, Town Hall, and Smith Brutus's forge (an NPC inside opens Upgrades).
  - Elder Bloom stands on the square; the Quest Board faces the shop.
- **Builders (synced, `ServerScriptService.Modules`):**
  - `Structures`: themed huts with real interiors (9 themes: town, meadow cottage, desert adobe with awning, swamp stilt hut, tundra log cabin with snow roof, basalt forge, crystal shrine, marble sky dome, space observatory with antenna). Also fountain, quest board, lamp, stall, chest, campfire, crates, signpost.
  - `TownGen` (Studio-only): `BuildTown()` and `BuildCamps()`. They drop invisible `NpcSpot` parts (attribute `Npc`) that QuestService stands NPCs on.
- **Zone camps:** one themed hut per zone just inside the entrance (`Quests.CampAt` 0.07, ±62 studs from center), with campfire, crates and a name sign. The NPC stands inside.
- **Quests** (`Config/Quests.luau`, `QuestService`, `QuestController`):
  - **Elder tutorial (7):** plant, absorb, meet Ranger Fern, 8 kills, 5 upgrade levels, beat the Bramble King, fill a capsule. Auto-starts for new players.
  - **Zone chains (4 per zone, generated from Zones config):** 15 kills, open the zone's 3 chests, 5 of the zone's charger, beat the boss. NPCs: Fern, Sahra, Murk, Bjorn, Ignis, Lumi, Gale, Nova. Adding a zone + a `ZONE_NPCS` entry gives it a chain automatically.
  - **Dailies:** 3 a day (UTC) from 8 types (kills, bosses, grow, mutation, chests, plant, upgrades, sell), the same 3 all day per player, plus a bonus for finishing all 3. Rewards scale with your newest zone.
  - **Rewards:** "Kills"/"Bosses" units x that zone's kill/boss cash, so rewards scale with new zones automatically. Plus seeds or a random boss-pool seed.
  - Story quests are accepted and handed in at the NPC (server checks you're within ~22 studs). Dailies are claimed anywhere.
  - **Progress hooks:** ZoneService (kills/bosses), GardenService (plant, grow + mutation), PowerService (absorb, sell), IncomeService (capsule), UpgradeService (levels), ShopService (buy seed), ChestService (chests), NPC prompts (talk).
  - **UI:** new HUD "Quests" button (red ! badge when a reward is waiting), Quests window (dailies with reset timer + bonus, active story quests, NPCs with new jobs), NPC dialog (line + quest card with Accept/Claim; closes when you walk away), left-side tracker (hidden on phones), bobbing ! / ? markers over NPCs.
- **Chests** (`ChestService`): 3 per zone, built at runtime. Each one can be opened once every 15 min per player for 15 kills of zone cash (x Cash Boost) and a 25% seed chance. The client shows it open, with no prompt, while it's on your cooldown.
- **Data:** `Quests = { Active, Done, Daily = { Day, Ids, Progress, Claimed, Bonus } }`, `Chests = { [id] = time }`.
- **Net:** `QuestAction` (Accept/Claim/ClaimDaily/ClaimBonus), `QuestDialog`, `ChestOpened`. Bootstrap/ClientBootstrap orders updated (+ backups).
- **Cash Boost** now also applies to chests and fruit sales (description updated).
- **Tests:**
  - 10 NPCs and 24 chests spawn, 0 errors; the new account got E1 plus 3 dailies.
  - Elder dialog renders. Plant → ? marker → far claim refused → near claim paid $75 → E2 accepted; skipping ahead refused.
  - A chest opened (daily 1/3) and its prompt turned off.
  - Town and camps checked on screen (fixed: mirrored roof gables, swamp ramp tilted the wrong way).
- **Not tested yet:** the full Elder chain past E2, zone chains past accepting, the daily bonus, phone layout of the new windows.

### Map polish: paths, house variety, prop overlaps (2026-10-21, user feedback)
- **The user rearranged the town by hand:** seed shop moved to the back of the square (370, 1416), leaderboards beside it (334/403, 1385), town hall and 3 stalls removed. `TownGen.BuildTown()` now rebuilds the town in this layout (the shop and leaderboards live in `Hub.SeedShop` / `Hub.Leaderboards`).
- **Paths (`TownGen.BuildPaths`):**
  - The plots' dirt road now turns into a cobblestone road of the same width and center (they didn't line up before).
  - Removed the dirt dead end behind the shop; the back road stays.
  - Dirt links from the square to both side roads, plus a walkway from every house door (and the forge) to the nearest road.
  - Filled the grass gap between the hub road and the Zone 1 gate.
- **Training dummies** moved off the center road into the left lawn (x 300/322/344, sign at 280); `World.TrainingArea` center moved to (322, 41, 900).
- **Elder Bloom** moved to (335, 1312) (a stall was standing on her spot); the lone stall moved to (326, 1330). The Quest Board position in config now matches where the user put it (408, 1319).
- **House variety:** `Structures.Hut` takes options (colors/materials, width/depth, 2 stories, front windows, porch, shutters, flower boxes, stone base, picket-fence yard). All 7 town houses are now different (cream with porch, blue 2-story with shutters, wide mint with fence, small peach with porch, lavender 2-story, yellow with fence, and a big stone 2-story Elder's house).
- **Zone props:** removed 50 decor props that clipped into things: 10 in camp huts, 7 in zone gates, 5 on chest spots, and 29 trees/rocks growing into each other (the smaller one was removed). All camp floors sit on the ground (the swamp hut is on stilts on purpose).
- **Tests:** 10 NPCs and 24 chests spawn, Elder at her new spot, 0 errors. Town, junction and front area checked on screen.

### Quest playtest, phone check, Zone 2 softened (2026-10-21)
- **Full quest run** on a fresh test profile (temporary DataStore `QuestTest_1`, switched back to `PlayerData_v1` in Studio and the file afterwards):
  - Elder tutorial E1–E7 all done: plant, absorb, talk to Fern via a real E-press, 8 kills, 5 upgrade levels, Bramble King, buy + fill capsule 1.
  - Ranger Fern's chain 1–4 all done: 15 kills, 3 chests opened with real E-holds, 5 Thornbacks, boss.
  - Dailies (Treasure Seeker, Boss Rush, Market Day) and the daily bonus claimed. Rewards jump to Zone 2 rates once the Zone 1 boss is beaten, as designed.
  - Guards held: no skipping ahead in a chain, hand-ins only at the NPC, no double claims, no early bonus.
  - Fixed: re-claiming a daily or the bonus now says "already claimed" instead of "isn't finished yet".
  - Note: everything earned in this run came to about $26K. That is well above Zone 1's upgrade costs (~$2.6K for Strength + Health 0–10), so quests and dailies noticeably speed up the early game. Fine for now (the user wanted shorter); revisit in the balance pass.
- **Phone layout** (checked in code; Studio's device emulator can't be driven from the tools):
  - The 4th left button fills the compact 2x2 grid exactly.
  - Quests and Upgrades windows clamp to ~820x524 on a 844x390 phone and scroll; the dialog (700x280) fits.
  - The tracker hides on phones; the Quests button badge shows waiting rewards.
- **Zone 2 softened** (Config/Enemies, `BurrowSeconds` support in EnemyService's burrower):
  - Cactling: 70 HP, burrows at most 1.8 s, 4.5 s cooldown (was 100 HP, 3 s, 3 s).
  - Dust Spitter: 60 HP, 6 dmg per shot, 24° spread, 3.4 s cooldown (was 80, 9, 18°, 2.8 s).
  - Sand Scorpion: 500 HP, 15 dmg, 7 s cooldown (was 650, 20, 5.5 s).
  - Bot at Lv10 with Sprout: 6.4 kills/min and 8.3 dmg taken/s (was 3.7 and 12.5). Zone 1 at par is ~7.5 kills/min and ~7.8/s, so Zone 2 is back on the curve.
- **Decision (user): no Luck in the shop.** The shop is ONE global stock across all servers, so personal rerolls would be weird. Possible future idea: a paid personal reroll that keeps the global refresh timer.

### Achievements + Medals, Hall of Fame, cobblestone roads, hub expanded again (2026-10-21, user design)
- **Hub expanded back:** fence MaxZ 1500 → 1660 (`WorldGen.Hub`, Studio-only tool). Old back hills cleared, hub rebuilt, then `TownGen.BuildTown()` + `BuildCamps()`.
- **Roads are all cobblestone; only the plots are dirt.** WorldGen's `strip` now paints Cobblestone and TownGen's connectors/walkways too. Terrain under the Hall and every house is paved so grass blades don't poke through floors. The road gap to the Zone 1 gate is dirt again (the zone path).
- **Hall of Fame** (`Structures.Hall`, at the end of the main road behind the shop, on its own round plaza):
  - Marble columns, gold roof sign, trophies and banners.
  - The big **Achievements board** (prompt) on the back wall.
  - The **Medal Shop** counter with NPC **Curator Goldie**.
  - 4 new varied houses frame it (`HOUSES` in TownGen).
- **Fixed:** every hut NPC (zone camps, Smith Brutus) was facing the back wall; `Structures.Hut`'s NPC spot now faces the doorway. Camps rebuilt.
- **Achievements** (`Config/Achievements.luau`, `AchievementService`, `AchievementsController`):
  - **16 tiered achievements:** Fighter, Boss Slayer, Gardener, Mutation Hunter, Rare Finds, Collector, Treasure Hunter, Adventurer, Dedicated, Tycoon, Training Arc, Fruit Master, plus 4 secrets (Never Give Up, Underdog, Map Master, Written in the Stars).
  - **Plus one "Conqueror" per zone** (auto-extends with new zones). About 1,600 Medals available today.
  - Claimed one tier at a time at the board. Big tiers are announced server-wide.
  - Retroactive: cash earned, fruits grown, the Index, boss kills (from `data.Bosses`) and upgrade levels count from existing saves.
  - **New stats:** Kills and BossKills (were never incremented before), Mutated, Chests, Quests, DailyBonus, Deaths, CommonBoss, plus the `Absorbed` set. Hooks are in ZoneService, GardenService, ChestService, QuestService, PowerService and character death.
- **Medals** (earn-only, never sold for Robux):
  - **Medal Shop:** 2x Cash Potion (40, 30 min, stacks; shows a timer chip), +5 Backpack (150, up to 4x), +6h Offline (200), +2 Plant Slots (400, stacks with the pass), Battle Slot 2 (800, hidden if the pass is owned).
  - **Titles** (25–150, each needs an achievement tier): a gold [Title] over your head, visible to everyone; equip/unequip in the shop.
  - Economy reads `MedalShop` for plant cap, battle slots, offline hours and storage. `IncomeBoost` includes the potion.
- **UI:** Hall of Fame window (claimable first, tier colors, progress, secrets show ???) and Medal Shop window. Toast when something new becomes claimable (and a count on join). A bobbing ! over the board.
- **Data:** `Achievements`, `Medals`, `MedalShop`, `Title`, `PotionUntil`, `Absorbed`, extra `Stats` fields.
- **Net:** `AchievementAction` (Claim/Buy/Title). DevHook `AddMedals` (Studio only). Bootstrap/ClientBootstrap orders updated (+ backups).
- **Tests:**
  - Dev save: 6 achievements claimable straight away (retroactive); claims paid 90 Medals; tiers claim in order.
  - Potion bought: timer chip 28:59, `IncomeBoost` 3 (1.5 Cash Boost x 2).
  - Title bought → [Tycoon] tag shown. Battle Slot 2 bought → 2 battle slots.
  - Guards held: no double buy, not enough Medals, title without its achievement.
  - Board and Curator prompts open their windows (prompts only show when on screen, as normal); 0 errors.
- **Dev save note:** it now has Medal Shop purchases and test Medals. Harmless; DataStoreName changes before launch.
- **Not built (from the pitch):** hover trail colors. Real Roblox badges for big achievements are a later option.

### 26 Blender animations in, no uploads needed (2026-10-21)
- The user's 26 R15 FBX animations (made with ChatGPT/Blender from ANIMATION_PROMPTS.md; source at `Documents/Codex/2026-10-21/lis/outputs/Grow_a_Fruit_R15_26_Animations`) are **converted straight into game data**. No Animation Editor import, no publishing, no asset IDs.
- **Converter:** `tools/fbx2poses.py` (+ `tools/r15_rest.json`, the R15 rest skeleton from Studio). Re-run it for new or changed clips:
  `python -P tools/fbx2poses.py <fbx dir> <animation_manifest.json> tools/r15_rest.json scripts/ClientModules/ClientModules/PoseData.luau`
  - Parses binary FBX, rebuilds each bone's world transform per frame and maps FBX axes/scale onto Roblox by matching the rest skeletons. Rotations pivot at the hips.
  - Writes each joint's Transform (rotation; Root also gets the hip offset) at 60 fps, or 20 fps for clips over 1 s.
  - `--check` prints durations and rest-skeleton fit. The FBX rest skeleton matches R15 to ~0.26 studs.
  - Verified with forward kinematics: guard fists in front of the chest, the jab hand forward, the kick foot at hip height, arms wide for Eruption, fist up for Victory. Joint offsets are ≤0.4 studs.
- **`ClientModules/PoseData.luau`** (generated, ~500 KB, 815 frames). **`Poses`** now plays baked clips with linear sampling, looping (`Loop`) and a start offset (`Poses.Named(character, name, from)`).
  - Baked clips replace the hand-made poses by name (JabR → Brawler_JabR, …, Hover → Hover_Loop). Anything without a clip keeps its old pose.
- **New hooks:**
  - **Absorb:** the full 4 s clip during the absorb channel (stops on cancel); instant absorbs play its last ~1.4 s (`CombatController` PowerFX).
  - **Victory:** on boss defeat (`ZoneController`).
  - **NPCs:** idle in a loop at random offsets and play Talk when spoken to, then idle again (`QuestController`).
- Fixed misplaced comments in Net.luau (BossDefeated / EnemyFX / PowerFX / EatProgress).
- **Tests:**
  - In play, Ember attacks (M1 combo + Fireball → the Throw clip) ran with 0 errors.
  - Elder Bloom idles hands-behind-back, facing forward.
  - 8 frozen test dummies showed recognisable impact poses.
- **Not checked yet:** hand/wrist orientation up close (ChatGPT's previews show slightly odd fist angles); each clip's feel at full speed. The user should eyeball them in play. Single joints can be overridden or clips re-converted.

### Quick fixes: Absorb pose, hover needs a fruit, pond, forge floor (2026-10-21, user feedback)
- **Absorb:** the baked clip (deep knee bend) looked bad. Replaced it with a hand-made 4 s pose in `Poses.Library.Absorb`: straight legs, fruit at the chest, then overhead, pulled in with a shudder, then an arms-up V. Checked frozen on the player's character. Instant absorbs start it at 2.4 s.
- **Hover needs an absorbed fruit:** the client shows a toast, the server refuses `SetHover`, and un-absorbing while hovering drops you out (ZoneService).
- **Spawn pond:** re-dug grid-aligned with a mud bed and rim, so no grass shows under the water. The same code is patched into WorldGen.
- **Forge (rescaled by the user):** paved under its real bounds. `TownGen.BuildPaths` now paves under the Forge/Hall using their current bounding boxes.
- **Open question:** client-side poses on server-owned rigs (NPCs) may only partly apply (seen on test dummies). NPC idle/talk needs a look in play. Player characters work.

### Main HUD redesign: bright & simple (2026-10-21, user reference image)
- **User feedback:** the game still feels lifeless/shallow. Step 1 is a brighter, simpler UI (reference: flat icons, studded top bar). Windows/NPC/quest UIs come next if the main HUD works.
- **HUDController rewrite of the menus:**
  - Left: 2x2 grid of flat icon buttons (big emoji pictures + outlined labels, no tiles) for Store / Index / Quests / Upgrades. Hover bounce.
  - Top center: LEGO-studded teleport bar Shop (restock timer + NEW badge under it) / **Garden** (was Base) / **Hall** (new teleport to the Hall of Fame, `GoToHall`).
  - Cash bar moved to bottom-left (same look); on phones it sits under the top bar because the thumbstick owns the bottom-left.
  - Offers top-right unchanged, except FREE GIFT → **GIFTS** (countdown to the next playtime gift, CLAIM!/badge when ready).
- **Plants button removed.** Trees are sold from the tree view (E on your tree): new red "Sell Tree $X" button with a confirm. PlantsController still exists but nothing opens it; remove it with the window restyle.
- **Playtime Gifts** (`Config/Gifts`, `GiftService`, `GiftsController`):
  - 8 rewards at 2/5/10/15/20/30/45/60 minutes of play this session: cash (in kills of your newest zone, x Cash Boost), a seed, a rare (boss-pool) seed, 2x Cash potions, and a rainbow 60-min MEGA GIFT.
  - Session start and the claimed bitmask are player attributes (reset on rejoin). The server checks the time.
  - Window: 2x4 cards with name, big icon, minutes, and a CLAIM / countdown / CLAIMED button.
  - The old ClaimGift remote is unused now.
- Quest tracker moved to x 226 (it covered the Index button).
- **Tests:** HUD renders, 0 errors. Gift 1 claimed after a 200 s session (+$2.02K at Zone 2 rates). Re-claim refused, gift 2 "not ready", buttons show CLAIMED / countdowns.
- **Not checked:** the phone layout on a real device, and the Sell Tree button in play.

### UI pass 2: windows restyled, achievements board, cleanup (2026-10-21, user feedback)
- **Cash "+"** is smaller (34 px) and sits inside the bar's rim.
- **Every window restyled in the bright style** through `UIKit.Window` / the modal builder (one place, so Quests, NPC dialogs, Shop, Store, Upgrades, Index, Achievements, Medal Shop, Tree, Gifts, Confirm/Alert all changed):
  - A frame in the window's own accent color with a studded header strip (`UIKit.Studs`), a left-aligned outlined title, and a red square close button.
  - A light content panel with an accent-colored edge.
  - The wooden panels are gone (`woodGrain` removed).
- **Hall of Fame building → leaderboard-style board** (user preferred a simple board):
  - `Structures.Signboard` (same posts/frame/roof/dark screen as the hub leaderboards) named `AchievementBoard` on the back plaza; press E → achievements window.
  - Curator Goldie (Medal Shop) stands behind a gold stall (`MedalStall`) beside it.
  - `TownGen.BuildAchievementBoard(town)` rebuilds just these.
  - Top-bar "Hall" is now **Awards** (teleports to the board). QuestService/AchievementsController/GiftService updated.
- **Cleanup:**
  - PlantsController removed (the window was unreachable; trees sell from the tree view).
  - NPC idle checked in play: the Elder's arm moves on the client, so poses do apply to server-owned NPCs.
- **Tests:** play with 0 errors; Quests window in the new style checked on screen; board checked on screen.
- **Left as is:** the old `ClaimGift` remote and LastGift data (unused, harmless); `Structures.Hall` is still in the module (unused).

### Quest tracker: bounty-list style on the right, collapsible (2026-10-22, user reference)
- `QuestController` tracker rebuilt:
  - Right side of the screen, no box: outlined text over a soft dark fade sized to the content.
  - ALL / STORY / DAILY filter tabs with gold-bordered dark buttons.
  - Sections ("Story Quests", "Daily Quests") with an icon, a fading gold divider and a diamond tip.
  - Each quest on a diamond-bullet line "Title: <gold>n</gold>/goal"; finished ones turn green with "→ see NPC" / "→ claim in Quests", and claimed dailies are greyed.
- **Collapse:** an arrow tab on the screen edge slides the tracker off-screen and back (0.3 s). When hidden, the tab shows the number of open quests. Starts collapsed on phones.
- **Tests:** in play, both states checked on screen, 0 errors.

### Tracker tweaks: click a quest to open it, Main Quests (2026-10-22, user feedback)
- **Quests side button removed.** The Quests window now opens by clicking a quest in the tracker. It scrolls to that quest's card (cards are named by quest id) and outlines it in gold for 1.2 s. Lines highlight gold on hover.
- Section headers are text only (icons removed). "Story" → **"Main Quests"** (side quests will go there too); tabs are ALL / MAIN / DAILY. The window header says Main Quests too.
- The red "!" (reward waiting) badge now sits on the tracker's arrow tab.
- **Tests:** in play, clicking Green Thumb opened the window at its card with the gold outline; 0 errors.

### Tracker offset + Zone Teleport game pass (2026-10-22, user request)
- Tracker moved left (`TRACKER_X` -64, fade narrower) so it no longer overlaps the arrow tab.
- **Zone Teleport pass** (`Monetization` key `Teleport`, R$199, **Id = 0 until created on the Creator Dashboard**): teleports you to the entrance of any zone whose boss you've beaten.
  - Server (`GiftService.teleportToZone`, remote `TeleportZone`): checks the pass, that the boss is beaten, and that you're not in a boss fight; lands you at 4% into the zone, facing in.
  - Top-bar **Teleport** button replaces Awards. `TeleportController` window: 8 zone cards (zone color when cleared). GO with the pass; "Pass" opens the Store without it; locked zones say "Beat the boss". A blue bar with an R$ buy button shows until you own the pass.
  - The achievements board is still on the back plaza (walk there; the old GoToHall remote is unused).
- **Tests:** without the pass the server refuses; with the pass (granted via DevHook, then cleared again) Zone 2 is refused (boss not beaten) and Zone 1 works. Window checked on screen; 0 errors.

### NPC outfits, nicer stalls, seed shop dressing (2026-10-22, user request)
- **`Modules/NpcOutfits`:** part-built outfits welded to each NPC rig (`QuestService` calls `NpcOutfits.Dress`).
  - Pieces: hair (short/long/bun), 11 hats (straw, cap, wizard, beanie, fur hat, captain, beret, bandana, hood, headwrap, flower crown), beards, glasses, scarf, belt, bow tie, satchel, aprons/vests/robes/coats/overalls, sleeves in the shirt color, colored shoes.
  - Each NPC has its own look (`NpcOutfits.ById`): e.g. Elder = white bun + flower crown + glasses + green robe; Lumi = purple wizard hat; Bjorn = fur hat + ginger beard + red coat; Gale = captain's hat + blue coat.
  - Name tags moved up (StudsOffset 4) above tall hats.
- **`Structures.Stall` rebuilt:**
  - Two-tone plank counter with a trim strip, produce baskets on the ends (middle left open), a back wall with a jar shelf, a striped sloped canopy with a scalloped edge, a title sign standing on the canopy, and a lantern.
  - A step behind the counter for the vendor. It returns the vendor's spot.
- **`TownGen.BuildStalls(town)`:** Elder Bloom's green **QUESTS** stand (she stands behind it at her old spot) and Curator Goldie's gold **MEDALS** stall. The old empty decor stall was removed.
- **`TownGen.DecorateSeedShop()`** (adds a `Decor` model to the hand-placed Hub.SeedShop):
  - Red/white scalloped valance, two lanterns, seed-sack piles, flower pots, and a jar shelf on the back board.
  - Removed the middle crate, and added a step + spot for the new NPC **Poppy** (Seed Shop: talking to her opens the shop).
- **Fixed Nova's camp:** the user had turned the observatory dome into a half-dome Union (unanchored, loose in Workspace). A later camp rebuild put a new hut on top of it, 25 studs up. Dropped the camp back to the ground, removed the duplicate ball dome, and anchored the union (renamed `NovaDome`, parented to the hut) as its roof.
- **Tests:** in play, all 12 NPCs dressed (9–22 outfit parts each), 0 errors. Elder stand, Medal stall and seed shop + Poppy checked on screen.

### NPCs follow the hand-placed stands + polish sweep (2026-10-22)
- **The user rotated/moved the QUESTS and MEDALS stands:** Elder's and Curator's NpcSpots were snapped onto each stand's vendor step, facing the stand's front (Poppy was already right). Checked in play.
  - `TownGen.BuildStalls` now rebuilds stands where they currently stand (from each model's PrimaryPart), so a rerun won't undo hand placement.
- **NPC name tags** draw on top (AlwaysOnTop, MaxDistance 70): the stall signs sat at the same height and hid them.
- **Stale text fixed:**
  - Offline popup (capsules, already added to your cash; there is no collector).
  - Achievement toast (no Awards button any more).
  - First-quest hint (quests are on the right, Elder at her QUESTS stand).
  - Tree view footer (income comes from capsules).
  - "No main quests" wording.
- **Phones:** announcement banners sit lower (164) so they don't cover the cash bar under the top bar.
- **Cleanup:** removed the unused `Structures.Hall` builder.
- **Checked:** all 8 camp NPCs are inside their huts (camp walls only looked missing in a far-away screenshot because of streaming). Lumi's outfit looked right on screen. 0 errors.
- **Known leftovers (harmless):** GardenController still has dead collector-label code (the collector is deleted on plot assign), plus the unused ClaimGift / GoToHall remotes.

### Quest rework step 1: chat box, Getting Started tutorial, zone-boss quests (2026-10-23, user design doc)
- **The user's new design** (big doc on 2026-10-23: quests, witch, pet keeper/pets, trials, dailies, gardening packs) is saved in memory `roadmap-quests-pets-trials`. Build order: 1) quest rework + tutorial ✅ 2) zone-boss quests ✅ 3) pet tokens + Pet Keeper + eggs/pets 4) witch + her potion dailies 5) trial system + Fire trial 6) Prism trial 7) Cosmic trial.
- **Camp NPCs removed** (user: their quests were all the same and boring). Removed: the 8 zone NPCs and their 4-quest chains, the old E1–E7 tutorial and their NpcSpots. The camp huts stay as scenery, renamed `Camp_ZoneN` with zone-name signs (the swamp hut becomes the witch's). `TownGen.BuildCamps` now builds one hut per zone with no NPC. Old quest ids are dropped from saves by `prepare()`.
- **No quest is handed out automatically.** After loading, Elder Bloom pops up in the chat box ("Follow the arrow and come see me!") and an arrow points to her stand.
- **Getting Started (GS)** from Elder Bloom (`Quests.Tutorial`, 6 steps, short kid-friendly lines):
  1. Go to your garden (server checks distance once a second).
  2. Visit the seed shop (counter prompt or talking to Poppy).
  3. Plant a seed.
  4. Absorb a fruit.
  5. Defeat 3 monsters in Zone 1.
  6. Check the achievements board.

  Then return to her for **$500**. Progress is `Active.GS` (steps done) + `TutorialSub`. The server fires `TutorialStep`; the tracker shows "Getting Started: <step>".
- **Zone-boss quests ZB1–ZB8** from Elder Bloom after GS (generated from Zones, so new zones add themselves): beat that zone's boss; rewards 3 boss kills of cash + a boss-pool seed.
- **Chat box (`DialogueController`)**, used by every NPC:
  - Undertale style with color: black box, thick white border, an inner line in the NPC's shirt color, and a colored name tab.
  - Live 3D portrait of the NPC (outfit included) and Arcade-font text typing out after "*".
  - Click/tap/E/Space/Enter/A skips or advances. Proximity prompts are paused while it's open (E would re-trigger the NPC).
  - NPC lines only (no player replies). Quests are auto-accepted or claimed after the lines; Smith/Curator/Poppy open their windows after talking. The old QuestDialog window is removed.
- **Tutorial arrows (`TutorialController`):**
  - A bouncing gold ▼ with the distance over the current target.
  - A ▶ on the screen edge when the target is off-screen (unscaled ScreenGui; kept clear of the top bar and hotbar).
  - Targets come from Workspace attributes `Target_Elder/Shop/Gate/Achievements` (set by QuestService) and the player attribute `PlotPosition`. Returning players get "Welcome back!" + their current step.
- **Dailies now reset at 12am EST, fixed all year** (`Quests.DayOffset` -5 h, `Quests.NextReset`).
- **Tests:** a fresh save (temporary DataStore `TutorialTest_1`, switched back to `PlayerData_v1`) played the whole tutorial in play: intro popup → arrow → talk (real E) → each step advanced the server state (GS 0→6) → claim at Elder (+$500, GS done) → talked again → ZB1 active. 0 game errors.
- **Fixed during the test:** the fonts can't draw ⬇/➤, so the arrows are ▼/▶; the edge arrow sat on a UI-scaled layer (wrong position).

### Quest rework step 3: pet tokens, Pet Keeper, eggs and pets (2026-10-23, user design doc)
- **Numbers live in `Config/Pets`.**
- **Pet tokens:**
  - Bosses in zone 2+ drop them: 18–30 in zone 2, ×1.6 per zone after (zone 1 drops none).
  - Each drop shows a "🐾 +N pet tokens!" toast, and a token counter sits above the cash bar.
  - `PetService.BossTokens` is called from ZoneService on a boss kill.
- **Pet Keeper Pip** (zone 2 camp hut, cap + overalls + satchel) gives quest **PK1**: collect 50 tokens.
  - The tokens are **not consumed**; claiming PK1 unlocks egg opening.
  - Eggs refuse with "Talk to Pet Keeper Pip in Zone 2 first!" until then.
- **4 egg stands**, beside each camp hut. Prices and classes:

  | Egg | Zone | Price (tokens) | Fighting-pet class |
  |---|---|---|---|
  | Desert | 2 | 25 | Nature |
  | Frost | 4 | 90 | Brawler |
  | Crystal | 6 | 230 | Kicker |
  | Cosmic | 8 | 600 | Mage |

  - Stands are placed with a terrain-only raycast that starts just above the zone floor (zone 6 is a cavern whose ceiling is terrain).
  - The E prompt opens an egg window: 6 pet cards with **odds shown** (45 / 28 / 15 / 8 / 3.5 / 0.5%) and their buffs.
  - **OPEN** plays a rolling strip that slows down and lands on the hatched pet, then shows "Epic! Mirage Fox".
  - Legendary and Mythic hatches are announced to the server.
- **Pets:** 6 per egg (Common → Mythic).
  - Buffs: Cash / Health / Damage / Luck / Heal + Cash. The Mythic gives Damage + Health and **fights alongside you** when your equipped fruit's class matches the egg's class.
  - Later eggs multiply the buffs by ×1 / 1.6 / 2.4 / 3.4.
  - Buffs feed `Economy.PetBonus` → MaxHealth, IncomeBoost, LuckMultiplier and CombatService damage. Heal ticks every 5 s; the fighting pet hits every 1.4 s within 40 studs, but only enemies chasing you.
- **Slots:** 1 by default, the 2nd costs 300 tokens, the 3rd is the `PetSlot3` Robux pass (R$199, Id still 0).
  - The Pets window button switches from tokens to R$ once slot 2 is bought.
  - Duplicates are allowed. Selling refunds 30% of the egg price and asks for confirmation.
  - Hatching auto-equips into a free slot.
- **Visuals:**
  - Cheap part-built placeholder pets (`ClientModules/PetModels`: blob/cat/bird/dragon/bug shapes, zone-themed colors, glow + sparkles on Legendary/Mythic).
  - Pets follow their owner, Pet Simulator style (flyers hover, walkers hop). Everyone sees everyone's pets through the `PetsShown` player attribute.
  - The fighting pet dashes at its target.
- **Pets window** (new HUD side button "Pets"): grid of cards sorted by rarity, Equip / Unequip / Sell, slot button, token count.
- **Tests:** temporary DataStore `PetTest_1`, switched back to `PlayerData_v1`. All in play mode:
  - PK1 accepted; egg refused before the unlock; 3 boss drops (21/28/23) → PK1 at 50 → claimed → 🥚 Pets unlocked.
  - Hatched through the real UI with the roll animation (Sandling ×2, Dune Hopper, Mirage Fox).
  - Unequip, Equip, Sell (+7 tokens), slot 2 refused at 214 tokens then bought at 300+, slot 3 via the granted pass (3/3 equipped).
  - 3 pets followed me; pets persisted after a rejoin.
  - Oasis Dragon + Sprout (Nature): 13 attacks and a Cactling kill, which counted for the Monster Hunter daily and paid out.
  - 0 game errors.
- **Fixed during the test:** float noise in the odds ("28.000000000000004%"); the roll strip ran out right after the winner; the CrystalEgg sat on the cavern ceiling at Y 105.
- **New DevHook command (Studio only):** `GivePet` (value = pet id).

### Quest rework step 4: boss seeds, Witch Hazel, potions (2026-10-23, user design doc)
- **Boss drops are seeds now.** The boss's fruit seed goes into the backpack with an announcement ("got a EPIC Venom Seed from the boss! (3% drop)").
  - Boss seeds plant and grow like any seed; weight, mutation and Index entry roll when it grows.
  - Grow times (rarer = longer): Epic 10 min, Legendary 20, Mythic 40, Secret 60 (`Fruits.luau`, `BOSS_GROW_TIME`). Regrow uses the normal rarity table.
  - The plant uses the generic placeholder tree tinted with the fruit's colors until real plant models exist. Selling a boss plant pays one fruit's worth.
  - Boss seeds show in the backpack/hotbar (`Fruits.BossList` added to the backpack list). They use the fruit icon until seed art exists.
- **Witch Hazel** (new NPC, `Config/Witch`, outfit: pointy hat, purple robe, green trim) stands in the Zone 3 swamp camp hut.
  - Quest **W1 "A Taste of Venom"**: bring her a Venom Seed. While it's active the swamp boss drops Venom at **30%** instead of 3%.
  - Holding a Venom Seed already counts. She takes the seed when you claim; if you planted it, the quest resets ("Don't plant it!").
  - Claiming opens the **Witch's Gift** window: pick **+10% Luck, Damage or Health, forever**, with a "can't change it later" confirm.
  - Bonuses go through `Economy.WitchBonus`, which feeds MaxHealth, LuckMultiplier and CombatService damage.
- **Witch's daily brews:** 2 per day from a pool of 6 (swamp kills, Toad Spitters, swamp boss, grow fruits, 40 kills, 2 chests). Same 12am EST reset.
  - They appear in the tracker ("Witch's Brews") and the Quests window; she gets a "?" marker when one is done.
  - Talking to her pays each finished brew with **one random potion**.
- **Potions** live in the backpack/hotbar (`P:<id>` items, part-built bottle icon):
  - Health +50%, Luck +20%, Strength (damage) +45%, 30 min each.
  - Select one → **Drink**. Drinking another adds 30 min. Running potions show timers under the top bar.
  - Time is stored as seconds left (`PotionTime`) and **only ticks while you're online** (`WitchService`, 1 s tick). Max health refreshes when a Health potion starts or ends.
- **New code:** `Config/Witch`, `WitchService`, `WitchController`; `WitchAction` remote (`ClaimPerk`, `Drink`); `QuestAction "ClaimBrew"`; quest goal kind `BossSeed` (filter `Fruit`). Data: `WitchPerk`, `Potions`, `PotionTime`, `Quests.Witch`. The quests window now says "at the camp in <zone name>".
- **Tests** (temporary DataStore `WitchTest_1`, switched back to `PlayerData_v1`):
  - Talked to her with a real E press → W1 accepted.
  - Forced swamp-boss drop → Venom Seed + "(30% drop)" announcement → quest complete → "see Witch Hazel" in the tracker.
  - Claimed → gift window → picked Health → max HP 72,900 → 80,190 (+10%), seed taken, brews opened.
  - Faked brew progress → claimed 2 potions → drank one from the hotbar (timer shown, Luck bonus +20% on the server).
  - Rejoined: potion time kept (paused offline); a 3 s timer expired and was removed.
  - Planted a Bramble boss seed (10:00) → grew 3 fruits + Index entry.
  - 0 game errors.
- **Fixed during the test:** the rewrite dropped `debugForceFruit`'s declaration, so every boss kill would have errored. Caught on the first forced drop.
- **New DevHook commands (Studio only):** `QuestRecord` ({kind, info, amount}), `SetPotionTime` ({potionId, seconds}).
- **Known gaps:**
  - Potions can only be drunk from the hotbar, which is hidden in fight zones, so drink before heading out.
  - Boss seeds have no seed art or unique plant model yet.
  - The 30% Venom chance only shows in the announcement, not in a UI.

### Quest rework step 5: trial system + Trial of Fire (2026-10-23, user design doc)
- **Trial system** (`Config/Trials`, `TrialService`, `TrialController`); new trials are a config entry plus their keeper NPC/quest.
  - **World portal** against the wall of the trial's zone (stone arch, glowing swirl, braziers, name sign). Hold E to enter; refused until that zone's boss is beaten.
  - Entering builds a **personal instance** far off the map (X 6000+, one slot per player, up to 16).
  - **Start area:** lava-rimmed basalt platform, braziers, boulders, an **exit portal**, and the keeper NPC.
  - **Arena:** a ring with fire pillars and invisible walls 170 studs away. Enemies get `run.Bounds`, so they stay inside the circle.
  - The zone's mood and the trial's banner are set from the `TrialZone`/`TrialName` attributes, and the camera snaps behind you after each teleport.
  - **Flow:** talk to the keeper → quest accepted → talk again → **"I am ready!"** confirm.
    - The server refuses unless the trial's fruit is absorbed ("You need the Ember Fruit absorbed!").
    - Then: teleport into the arena → 3-2-1 countdown → waves. The HUD shows "Wave x/y • N left".
  - **Fail** (knocked out): enemies cleared, you respawn in the start area, "Defeated!" popup. **Win:** records `TrialWin`, sends you back to the start area, "Talk to Ignis for your reward".
  - **Claim:** `data.Trials[id] = true` (the passive, forever), a server announcement, and the trial's achievement (30 Medals). After that the keeper offers replays.
  - The instance is torn down when you use the exit portal (back in front of the world portal), stay away 20 s, or leave the game.
- **Trial of Fire** (Ember Peaks, keeper **Ignis**: orange bandana, apron, glasses):
  - 3 waves of 8 / 12 / 16 **Fire Imps** (new weak melee enemy, Cinderling art, 0.4× zone 5 scale). Ember only.
  - Inside the trial, **every 3rd hit always sends a Fire Wave**: a burning ring, radius 16, knockback, burn.
  - **Passive after winning:** with Ember, every 3rd hit that reaches an enemy has a **25%** chance of a Fire Wave. Server-side in `CombatService.trialPassive`; the visual is `CombatFX.FireWave`.
- **Other changes:**
  - Quest goal kind `TrialWin` (filter `Fruit`); reward field `Trial`.
  - NPC fields `Trial` and `Where`. `QuestService.SpawnNpc` is exported, and `NearNpc` checks every copy of an NPC.
  - The chat-box portrait finds the nearest copy of the NPC (it used to search only the town NPC folder).
  - `EnemyModels` `LOOKS_LIKE` lets an enemy borrow another's art.
  - Remotes: `TrialAction` (`Start`/`Leave`), `TrialState`, `TrialResult`.
- **Tests** (temporary DataStore `TrialTest_1`, switched back to `PlayerData_v1`):
  - Entered with a real E hold → start area + banner. Talked to Ignis → FT1 accepted. "I am ready" without Ember → refused.
  - With Ember: countdown → 3 waves cleared → win popup → claimed (`Trials.Fire = true`).
  - Replay: 3 Fire Waves from 9 hits. Knockout mid-run → start area + "Defeated!". Exit portal → back at the world portal, instance gone.
  - Outside the trial at the training dummies: 5 Fire Waves from 60 hits (expected 5).
  - 0 game errors.
- **Fixed during the test:** Ignis's portrait was blank (the lookup only searched the town NPC folder). The camera faced backwards after teleports.
- **Not checked / to tune:**
  - Wave difficulty only with an over-levelled test character. Fire Imp HP/damage need a real Ember-level run.
  - The arena has no ceiling, so a Blazing Dash can't leave it, but hover is switched off on entry and may need blocking.

### Tutorial fixes + "garden bed" UI revamp (2026-10-24, user review + PDF mockups)
- **Tutorial:**
  - Garden and shop steps teach the top-bar buttons. While you're more than 60 studs away, a bouncing gold ▲ sits under the Garden/Shop button, and no trail is shown.
  - The Shop teleport itself counts as "visit the seed shop" (`ShopService.teleportToShop` records ShopVisit).
  - Elder's lines say "Click the Garden/Shop button at the top!".
  - **One marker only:** a gold "!" over the target. Elder Bloom gets none, since she already wears the quest "!".
  - The floating ▼ arrow and the screen-edge arrow are gone, replaced by a **glowing arrow trail on the ground** (14 chevrons flowing forward) along a PathfindingService route, recomputed every 1.2 s.
- **Font:** FredokaOne everywhere (picked from in-game samples). The chat box no longer uses Arcade, and store pass text no longer uses Gotham.
- **Theme (`UIKit`, applies to every window and popup):** semi-transparent **dirt** body (brown, crumbs and pebbles) under a solid **grass banner** (green gradient, light/dark blade streaks, ragged grass edge hanging over the dirt).
  - The red X sits on the banner's corner. Text on dirt is light; cards are lighter soil.
  - New helpers: `UIKit.Flower`, `UIKit.Tree`, `UIKit.Popup`, `UIKit.DirtTexture`, `UIKit.GrassTexture`, `window.Header`.
  - Windows now draw above the boss bar (DisplayOrder 7).
  - The HUD (side buttons, top bar, hotbar, cash) keeps its bright look, as agreed.
- **Chat box:** dirt box framed by a **vine** with leaves, thorns and 6 small flowers; a grass name tab; the NPC portrait from the shoulders up on the left; FredokaOne text on the right.
- **Pets window:**
  - The banner holds **PETS**, a **name search**, 🐾 **equipped x/y** (+ = extra-slot Robux pass) and 🎒 **storage x/y** (+ = Robux +50).
  - The dirt holds picture tiles in rarity colors, 6 per row: equipped first with a ✔ badge, then rarest first.
  - Clicking a tile opens a popup with buffs and Equip/Sell.
- **Pet storage:** you can own 50 pets to start.
  - +50 per `PetStorage` developer product (repeatable, R$99, Id 0).
  - +25 per upgrade from **Pet Keeper Pip** (8 max, 150/300/450… tokens).
  - Eggs refuse when storage is full.
  - Talking to Pip after his quest opens **Pip's Upgrades** (storage + the 2nd equip slot for tokens). Both actions require being near Pip.
- **Store:**
  - Banner: red basket + STORE, flowers and a tree.
  - Then on the dirt: **Bundles** (full-width packs, one under another; the Starter Pack for now), **Passes**, **Currency** (cash packs, then **pet token packs**), and a **Codes** box.
  - Token packs: Paw Pouch 100 / Sack 300 / Crate 1000 tokens, R$49/129/349, Ids 0. They're restricted like cash packs (hidden from PolicyService-restricted players), since tokens buy random eggs.
  - Codes: `Monetization.Codes` (empty until launch), `RedeemCode` remote, each code once per player (`data.Codes`).
- **Seed shop:** "SEED SHOP" with flowers and a tree on the banner. The Index, Gifts and Achievements cards were moved off cream onto soil colors.
- **Tests** (temporary DataStore `UiTest_1`, switched back to `PlayerData_v1`):
  - Fresh save: vine chat on load → arrow trail to Elder → GS accepted → ▲ under Garden → clicked → step done → ▲ under Shop → clicked → GS=2.
  - Pip quest done → Pip's Upgrades → bought storage (50 → 75).
  - Pets window: 15 pets sorted, search box, equip ✔, popup, sell confirm.
  - Store top to bottom; codes remote returns "doesn't work" (no codes yet).
  - Upgrades, Index, Gifts, Seed Shop and confirm popups checked visually.
  - 0 game errors.
- **Fixed during the test:** the topSlots hook landed in the side-button builder (HUD failed to load); the boss bar drew over windows; the paw emoji was invisible inside confirm text.

### Follow-up tweaks (2026-10-24, user feedback)
- **Tutorial "Defeat 3 monsters":** a gold "!" floats over each of your living Zone 1 monsters (not bosses), and the arrow trail leads to the nearest one.
  - The marks ride their own anchor parts, because billboards don't draw on the invisible logic rigs. They are not AlwaysOnTop (AlwaysOnTop ones didn't render).
  - `Target_Gate` moved to 22% into Zone 1, where the monsters roam.
- **Pets window (locked):** a big 🔒 with "Find Pet Keeper Pip in Zone 2 to unlock pets!" centered over the whole window, instead of a small note in the corner.
- **Training dummies retired:** the 3 dummies were moved 600 studs under the map (models kept, in `Hub.TrainingDummies`). `World.TrainingArea.Radius = 0`, so the hub never switches to battle mode.
- **No fruit card above the move bar:** the absorbed fruit already shows bottom right.
- **Chat hides the bars:** the hotbar and move bar hide while an NPC talks.
- **Trial start areas are safe:** `Trials.InStartArea` keeps the normal hotbar there and allows absorbing/un-absorbing. Only the arena is combat.
- **Trials are enclosed:**
  - Start area: a ring of 26 jagged hot-rock spires with glowing cracks, boulders, a scorched floor, 5 smoking volcanoes with lava streaks, and drifting embers.
  - Arena: a fire colosseum (lava-trimmed podium wall, 3 seat tiers, a tall outer wall with ember-glow arched windows, red flame banners, rim braziers, an iron gate behind your spawn) over a lava sea far below.
- **Tests:** "!" over all 5 Zone 1 monsters; trail to the nearest; start area `CombatArea=false` with the hotbar shown; arena `CombatArea=true`; the locked Pets screen checked. 0 game errors. DataStore back on `PlayerData_v1`.

### Pip + egg tweaks (2026-10-24, user feedback + mockups)
All items from this request are done.
- **Egg stand sign:** stands beside the egg, angled toward the front. The posts sit behind the board (they no longer cross the text).
- **Equipped checkmark:** a small cartoon check badge (`UIKit.Check`: green bubble, chunky white tick) on the tile's top-right corner, clear of the name.
- **Pip's quest PK1 is a hand-in:**
  - The progress shows the tokens you're holding; tokens you already had count the moment you accept.
  - Claiming takes 50 tokens.
  - Progress re-syncs on every quest event (talking to Pip included).
- **Pip's upgrades** (window is now taller):
  - **Open More Eggs:** +1 per upgrade, up to +4, 250/500/750/1000 tokens (`Pets.MultiOpenMax`, `MultiOpenPrice`).
  - **Auto-Open:** 600 tokens (`PetAutoOpen`).
- **Egg window** (matches the mockup):
  - 6 tiles show only the picture and the chance. Pets you've never hatched are **black silhouettes with "?"** (`data.PetIndex`; pets you owned before also count).
  - Then **[-] OPEN n (coin) price [+]**: n is capped at what you can open, and +/- grey out at the limits.
  - Then an **Auto-Open ON/OFF** switch (locked "from Pip" until bought).
- **Server opening:** `OpenEgg(eggId, count)` opens up to `Economy.EggsPerOpen` eggs. It checks tokens × count and storage room, auto-equips into free slots, and returns all pet ids.
- **Rolls:** one strip per egg, **stacked**, each landing a little later than the one above. The result shows the best pet.
  - With Auto-Open on, the next batch starts by itself. It stops when you switch it off (the switch is also on the roll screen), run out of tokens/room, walk away from the egg, or close the egg window.
- **Pet token coin:** `UIKit.TokenCoin` (the cash coin's gold look with two drawn paw prints) is next to the token counter and inside the OPEN button.
- **Tests** (temp DataStore `EggTest_1`, back to `PlayerData_v1`):
  - Accepted PK1 holding 470 → instantly complete → claim left 420.
  - Bought +1 multi and Auto-Open; refused when short on tokens.
  - "+" capped at 2; OPEN 2 = 50.
  - Auto-Open hatched 4 → 10 pets until switched off on the roll screen; it returned to the egg window, which showed the 3 discovered pets and the rest as silhouettes.
  - New check checked. 0 game errors.

### Banner meadow + flowing vines (2026-10-24, user feedback)
- **Store and Seed Shop banners:** the new `UIKit.Meadow(banner, fromX, seed)` replaces the row of 4 evenly spaced flowers. It scatters 22 flowers of mixed sizes, colors and heights plus 3 trees of different sizes across the grass, some flowers in front of the trees.
- **Chat box vines:** rewritten as continuous flowing stems that follow a rounded-rectangle path around the box, drawn with small tangent-aligned segments.
  - A main stem and a thinner twisting second stem, with a gentle wave that swells and settles.
  - Leaves of varied size and spacing alternate sides along the flow, with a pale vein.
  - Also 5 curling tendrils, sparse thorns and 6 flowers on the vine.
  - The solid green outline underneath is now a thin dark edge.
- Checked in Studio (temp DataStore `VineTest_1`, back to `PlayerData_v1`); 0 errors.

### Tweak batch 3 (2026-10-24, user list of 13)
- **Ctrl camera lock** (new `CameraLockController`): Roblox-style shift lock on Ctrl, since Shift is sprint.
  - Mouse locked to the center with a small crosshair; the character turns with the camera; the camera sits over the right shoulder.
  - Lets go while a window or chat is open. Roblox's own shift lock stays off (`EnableMouseLockOption` false).
- **Egg stands:** the signboard is replaced by floating text over the egg ("Desert Egg" / "🐾 25 tokens"), readable from any side.
- **Zone entry:** no more "Recommended: X fruit" toast; only the locked-zone warning.
- **Boss kills:** no reward window. "Boss defeated!", cash, the next-zone note and the storage slot pop up as toasts (like pet tokens).
- **Boss drops:** bosses no longer give shop seeds (`FirstClearSeeds` and `BossSeedDrop` aren't paid on kills), only their own zone seed at its chance. Quest/daily "rare seed" rewards are unchanged.
- **Boss plants:** grow 3 fruits once with no regrow (`slot.Spent`). The plant disappears when the last fruit is picked, eaten or sold (`Fruits.IsBoss`).
- **Zone 6/7 camp domes:** the full sphere poked down into the room. It's now cut into a half-dome sitting on the roof (`Structures.HalfDome`, GeometryService). The placed huts were fixed in Studio. Zone 8 already had a half-dome (NovaDome) and checks clean.
- **Battle slots:**
  - Now a horizontal row right above the absorbed-fruit card (bottom right).
  - In the backpack you can drag a fruit onto a battle slot, drag one out to the backpack to remove it, or drag slot onto slot to swap.
- **Bars hide** (hotbar, move bar, absorbed card, battle row) whenever any window is open or an NPC is talking (`UIKit.HideBars(reason, hidden)`).
- **Sounds** (`Sounds.UI`):
  - Shop door bell when the Store or Seed Shop opens.
  - Cash-register "ka-ching" on buys (seeds, eggs, upgrades, Pip upgrades, medal shop, battle slot).
  - Coin jingle on sells (fruit, hanging fruit, trees, pets).
  - All ids checked to load in-game.
- **Egg window:** the -/+ glyphs are lifted to the middle of their buttons.
- **"[Tycoon]" over your head** is the Medal Shop title "Title: Tycoon" (unlocked by Tycoon tier III = $100M earned, 100 Medals). The dev save has it equipped.
- **Tests** (temp DataStore `Tweak3_1`, back to `PlayerData_v1`):
  - Dune boss plant: 3 fruits sold, then the plant was gone.
  - Egg label checked; chat hid the hotbar.
  - Real mouse drag into Battle 1/2, then out again.
  - Ctrl lock on (LockCenter, offset, crosshair) and off.
  - Store open → all bars hidden, closed → back.
  - 0 game errors.
- **Not checked visually:** the boss-kill toasts (no boss fight this run) and the sounds (the playtest has no audio output for me).

### Ember absorb launch fix + Trial of Prism (2026-10-24)
- **Absorb launch fix:** 5 fruit models (Ember, Volt, Rift, Sprout, Bubble) had a solid part, so the copy that floats over your head while absorbing shoved the character up. `CombatFX.Eat` now makes the copy non-solid, and the source models were fixed in Studio. Ember replay: 0.0 studs of rise.
- **Training dummies sign** (hub) moved under the map too.
- **Trial system extended** (`Config/Trials`):
  - `Mode` "Waves" | "Survive"; `Theme` "Fire" | "Crystal"; `Icon`; an optional trial-only `Move`.
  - `Passive.Kind` "FireWave" | "CrystalGuard". Fire Wave only runs for its own trial.
  - Achievement icon per trial.
- **Trial of Prism** (Crystal Caverns, portal at 45% on the left wall, keeper **Lumi**: purple wizard robe, quest **PT1**). Needs Prism absorbed.
  - **Survive 45 s** against **Prism Golems** (new: slow, 45 base damage = ~2.25× a Geode Golem, 1.7 s red charge telegraph, a 13-stud slam; Geode Golem art). 3 at the start, +1 every 12 s up to 6 alive.
  - HUD shows "Survive! Ns left".
  - **Crystallize** (button + **T**): invulnerable for 3 s, 10 s cooldown, crystal shell visual ("BLOCKED" numbers).
  - **Crystal Guard passive** (after claiming): a hit that would knock you out turns you to crystal for 12 s instead. You can still attack, at 0.7 move speed; 2-minute cooldown. Hooked through `EnemyService.LethalGuard`; enemy hits check the `CrystalUntil` attribute.
  - **Instance theme "Crystal":**
    - Start area: slate floor with a violet rim, crystal clusters instead of braziers, a ring of rock + big leaning crystals, a dark cave roof with hanging crystals, sparkles.
    - Arena: a geode cave (rock rim with a glowing vein, a wall of big crystals leaning in, an outer cave wall, a roof with hanging crystals).
- **Tests** (temp DataStore `PrismTest_1`, back to `PlayerData_v1`):
  - Entered through the portal (E hold) → themed start area, Lumi.
  - PT1 accepted → Start with Prism → golems + telegraphs, 42 s countdown.
  - T → shell + 10 s cooldown.
  - Survived → win → back at start → claimed (+Crystal Guard passive).
  - Low HP in Crystal Caverns: the knockout hit was guarded (12 s crystal, 0.7 speed); the next one after it expired went through.
  - 0 game errors.
- **To tune:** Prism Golem damage/HP at a real Prism-level character; the crystal start area could use bigger, brighter crystals.

### Trial of Cosmos (2026-10-24, roadmap step 7: the last trial)
- **Portal** in Celestial Expanse (45%, right wall); keeper **Nova** (hooded robe, pink trim); quest **CT1**; needs **Cosmic** absorbed. Cosmic drops at 0.4%, so the trial is rare by design.
- **Mode "Obby"** (new): hop across **10 planets** in low gravity to the glowing **star** on the last planet.
  - Planets are spheres with craters and some rings, 6.5–12 studs in radius. Each one sits a little higher, and the gaps grow from about 7 to 11 studs.
  - The HUD shows "Planet x/10 • reach the star!".
  - Falling 40 studs below the lowest planet = fail: back to the start area with a "You fell!" popup.
  - Reaching the last planet = win.
- **While the obby runs:**
  - Client gravity is 60 (normal 196.2) and jumps use JumpPower 50: about 21 studs high and 1.7 s in the air.
  - Fruit moves are blocked (server + client) and the move bar is hidden; hover is refused (`NoMoves` attribute).
  - Everything is restored when it ends.
  - Note: with `JumpHeight`, lower gravity only adds airtime, not height, so the switch to JumpPower was needed.
- **Theme "Cosmic"** (instance in deep space): glowing orbs instead of braziers, floating moons with rings around the platform, 6 giant distant planets (some ringed), 10 nebula clouds, 160 stars, sparkles.
- **Gravitational Force passive** (Cosmic):
  - When an enemy hit leaves you at or below 10% health, every one of your enemies within 40 studs floats up 14 studs for 5 s (frozen), then slams down for 25% of its max health (bosses 10%).
  - 60 s cooldown, with a pink shockwave ring on you.
  - Hooks: `EnemyService.AfterHit` + `EnemyService.Float`.
- **Tests** (temp DataStore `CosmicTest_1`, back to `PlayerData_v1`):
  - Entered with an E hold → space start area.
  - CT1 accepted + Start → planet 1, gravity 60, JumpPower 50.
  - **Cleared all 10 planets with real keyboard input** (W + Space) → win → back at start, gravity reset → claimed (+Gravitational Force).
  - An earlier overshoot fell off → fail → start area + popup.
  - Passive: low HP next to a Sproutling → pulse → it floated and crashed (78 → 58 HP).
  - 0 game errors.
- **All 3 awakening trials are now built** (Fire, Prism, Cosmos). Roadmap steps 1–7 are done.

### Gardening Packs + plant boosters (2026-10-24, design doc)
- **Gardening Pack** (`Config/Packs`, `PackService`, `PackController`): a crate item in the backpack/hotbar (`K:<zoneId>`, drawn crate icon).
  - Each pack belongs to a zone; select it and press **Open**.
  - Contents per zone:
    - The zone's **boss seed at 2× the boss's own drop chance** (Bramble 10%, Dune 8%, Venom 6%, Aurora 4%, Magma 3%, Gem 2%, Thunderbird 1.5%, Cosmic 0.8%).
    - **Fertilizer** 8%, **Watering Can** 22%.
    - The rest split evenly over the zone's 3 seeds (its enemy seed-drop pool).
  - Boss seeds from packs get a server announcement.
  - **Rolling animation:** a dirt strip of possible rewards (seed art / fruit icons / booster icons) slows down and lands on the server's roll. **All odds are listed under the strip.** The hotbar hides during the roll.
- **Where packs come from:**
  - The **daily bonus** (was a random rare seed): a pack of your furthest zone.
  - **Elder Bloom's zone-boss quests ZB1–8** (was a random rare seed): a pack of that zone.
  - Playtime gifts are unchanged.
- **Boosters** (`B:<id>` backpack items, "Use"): take time off every growing plant and every regrowing fruit slot.
  - Watering Can 💧: −2 min. Fertilizer 🌿: −10 min.
  - Refused if nothing is growing.
- Data: `Packs` (by zone), `Boosters`. Remotes: `OpenPack`, `UseBooster`. New DevHook (Studio only): `GivePack` ({zone, count} or {booster = id}).
- **Tests** (temp DataStore `PackTest_1`, back to `PlayerData_v1`):
  - Finished the 3 dailies → daily bonus "+$88K + 1 Gardening Pack" (Frostbite Tundra pack, the frontier) → auto-placed on the hotbar.
  - Selected it → Open → strip rolled with odds → Magnet Seed.
  - Watering Can on a growing Magnet: 30 s → 165 s grown.
  - 20 Swamp packs: Syrup 8, Frost 6, Fertilizer 3, Bubble 2, Watering Can 1.
  - 0 game errors.
- **Notes:**
  - The zone-8 pool includes Gravity (a Legendary shop seed) at 23%, which is generous for endgame. Easy to tune in `Packs.Table`.
  - Robux packs later must keep the odds shown and be hidden from PolicyService-restricted players.

### Buildings pass, bigger zones, low-poly pets (2026-10-25, user feedback)
- **Real windows** (`Structures.HoledWall`):
  - Hut walls are now built from strips around real openings (door, ground-floor windows, 2nd-story windows on the front and sides).
  - Glass is a thin 0.6-transparent pane, so you can see inside. Before, the panes sat inside solid walls.
- **Porches:**
  - Each rail has a newel post holding its inner end, plus balusters.
  - The deck reaches 2 studs below ground.
  - Town paving now covers house + porch + a 3-stud margin (long grass blades leaned over the edge).
- **Hut options:**
  - `Scale` grows the whole hut around its ground CFrame and returns a scaled NPC spot.
  - The floor part is named `Floor`; the hut gets a `Scale` attribute. `PlaceZoneNpcs` uses both now instead of guessing by size.
- **Town:** all 11 houses and the Forge are built at **1.3×** (`TOWN_SCALE`). Paths and paving follow the scale. The two shared crate stacks became pots and hay bales.
- **Zone camps, all unique, built at 1.45×** (`Structures.CampHuts` / `CampLayouts` / `CampDecor`):

  | Zone | Camp | Props |
  |---|---|---|
  | Meadow | farmhouse with porch, flower boxes, shutters | veggie patch, scarecrow, hay bales, campfire ring with log bench |
  | Desert | Pip's wide trading house | pet pen with trough and toy ball, palms, rug with cushions, clay pots |
  | Swamp | witch hut, same design, just bigger | bubbling green cauldron, giant mushrooms (one glows) |
  | Tundra | 2-story lodge on a stone base | firewood stack, snowman, sled, campfire |
  | Ember | forge | anvil, lava trough, weapon rack, 2 braziers |
  | Crystal | dome house | mine cart on rails, glowing gem clusters |
  | Sky | domed temple with porch | marble columns, 3 flags |
  | Celestial | observatory | telescope, glowing star globes |

  - Props scale 1.35×.
  - The shared signpost is replaced by a themed **NameBoard** (posts, cap and glowing finials in theme colors; text on both sides).
  - Camps are paved only in the grassy zones (1 and 7).
- **Bigger zones:**
  - `World.ZoneLength` 460 → **540**, `PathHalfWidth` 90 → **110**.
  - `Quests.CampSide` 62 → 72, `CampAt` 0.07 → 0.1. Zone 1 gets +0.07, because its range includes the lead-in and its gate would sit on the hut.
  - Zone terrain was cleared and regenerated with WorldGen (terrain, props, gates, backdrops, bounds).
  - The hub's two front fence runs were rebuilt for the wider exit. The hub itself is untouched.
  - Runtime things follow automatically: enemies, bosses, chests, egg stands, trial portals, gifts.
  - Ground raycasts for camps, chests and zone teleports now start 40 studs up instead of 120–150, so they don't land on the Crystal Caverns rock arches. The first camp build did land on one, and the stray slab was removed.
- **Low-poly pets** (`PetModels.luau`):
  - New toolkit (box / wedge / triangle / eyes / cheeks / legs) and **12 custom pets**: all of the Desert and Frost eggs.
  - Checked in Studio at scale 1.5: chunky, big shiny eyes, one feature each.
  - The Crystal and Cosmic pets still use the old generic shapes. `CODEX_PET_PROMPT.md` is the prompt for Codex to build them in the same style.
- **Tests** (temp DataStore `PlayerData_test_1025`, back to `PlayerData_v1`):
  - Playtest started with 22 services and 0 errors.
  - Pip and Hazel stand inside their new huts.
  - Egg stands, trial portals and the 24 chests all landed at sensible spots in the bigger zones.
  - Screenshots checked: Elder house (windows, rails, porch), town overview, and camps 1–8.
- **Notes:**
  - SurfaceGui text on name boards sometimes doesn't show in edit-mode screenshots (the GUIs exist). Check in game.
  - Zone seams show a little near the camps of zones 2 and 3 (the neighbouring zone's terrain behind the gate).

### Clipping pass + more detailed pets (2026-10-25, user feedback)
- **`TownGen.ClearScenery()`** (Studio tool; run after BuildCamps/BuildTown or any WorldGen rebuild):
  - Removes generated scenery (WorldGen rocks, bushes, trees, crystals) that would clip into a reserved area, with a 3-stud margin:
    - camp huts, props and name boards
    - town buildings
    - egg stands, trial portals and the 24 chest spots (computed with the same formulas the services use)
  - Also reports overlaps between camp pieces and runtime stands.
  - First run removed 27 props, including the rocks and bushes inside the Meadow camp.
- **Name boards** have per-zone spots (`Structures.CampBoards`), kept away from the egg stands. The Desert board was clipping the Desert Egg.
- Moved Desert props (palms, pots, rug) and Tundra props (sled, snowman, campfire) clear of the hut and egg stand. **0 overlaps reported after the fix.**
- **Pets v2** (`PetModels.luau`), more detail at the same chunky style:
  - New toolkit:
    - `soft()`: blocks with chamfered edges
    - two-highlight `eyes()` and a `:3` `mouth()`
    - `ear()` with an inner color
    - `legs()` with toe caps and toe lines
  - All 12 Desert and Frost pets were rebuilt with bellies, cheek fur, layered feathers, leaf veins, claws, scarf fringe and similar details. They are now 38–82 parts each.
- **PetController followers** now cache part offsets and move with one `workspace:BulkMoveTo` per pet per frame instead of `PivotTo`. This keeps the bigger models cheap.
- **Tests:**
  - Pets built at scales 0.8, 1, 1.3 and 1.5 with no errors; screenshots checked.
  - Playtest (temp DataStore, restored to `PlayerData_v1`): 3 followers tracked the player with all parts together, 0 errors.
- **Waiting on the user:** approval of the pet style. Then rewrite `CODEX_PET_PROMPT.md` for the v2 toolkit.

### Pet faces, egg icons, flicker pass, boss fruits + trees (2026-10-25, user feedback)
- **Pet faces differ per pet.** New face helpers in `PetModels`: `happyEyes` (^ ^), `beadyEyes`, `compoundEyes`, `lidEyes` (iris, round or slit pupil, slanted lid), `owlEyes`, `grin` (with fangs), `smirk`, `openMouth`.

  | Pet | Face |
  |---|---|
  | Sandling, Snowpuff | happy ^ ^ eyes, open mouth |
  | Cactus Cat, Polar Pup | big puppy eyes (kept) |
  | Dune Hopper | bulging beady eyes, no mouth |
  | Mirage Fox | sly half-lidded amber eyes, smirk |
  | Sunbird | beady eyes |
  | Oasis Dragon | bold lidded eyes, toothy grin |
  | Frost Cat | aloof icy slit eyes |
  | Ice Beetle | glowing compound eyes, mandibles |
  | Aurora Owl | owl eyes with an amber iris |
  | Glacier Dragon | fierce slanted slit eyes, fangs |
- **Egg window / pet icons:** pets now face the camera (3/4 view, yaw 25° instead of 200°).
- **Flicker (z-fighting) pass.** I scanned every block part in the camps, town, egg stands, portals, chests and NPCs for coplanar overlapping faces of different color or material. Fixed:
  - Witch cauldron: the pot ball poked through the brew, which sat flush with the rim. Now each layer clears the next.
  - Hut door frame and lintel were flush with the wall opening.
  - Window flower boxes were exactly as wide as the opening.
  - Name-board caps were flush with the post ends.
  - Quest board roof was flush with the header.
  - Stall awning stripes overlapped, counter posts were flush with the counter ends, and the counter trim was within 0.01 of the top.
  - Desert rug cushions.
  - NPC outfits: Pip's cap vs his hair, Curator's vest trim tops, Smith's belt buckle behind his apron.
  - Remaining scan hits are only downward faces resting on floors/ground, which can't be seen.
- **Boss bar** moved below the cash bar: y 70 → 182. It overlapped the top buttons and the cash bar during boss fights.
  - **Bug I caused and fixed:** I put a comment mid-line in that edit (`-- ...` before `, Visible = false }`). That broke `EnemyViewController`'s syntax, so the whole client failed to start: no UI and no powers.
  - The edit went in during a playtest, so that test missed it.
  - Fixed and re-tested: all 22 UIs load, 0 errors.
  - Lesson: never put a comment before code on the same line, and always re-test after edits made while playing.
- **HUD stuck in the phone layout in Studio playtests** (cash bar at the top, absorbed card raised, tokens under the cash bar, phone-style shop grid).
  - Measured the cause: Studio playtests report the viewport as 1×1, then **1791×546 for 0.8–1.5 s** while its panels rearrange, then 1791×801.
  - The one-time phone/desktop check (`UIKit.IsCompact`, < 560 tall) caught the 546 reading.
  - Fixes:
    - The first size read waits until the size has held still (2.5 s in Studio, 0.25 s for real clients, max 6 s).
    - New `UIKit.WatchCompact(apply)` re-applies the layout if it ever flips. Used for the cash bar, absorbed card, left menu, banners and token counter.
    - `UIKit.Shadow` now follows its target's position and size (the cash shadow was left behind).
  - Verified in 3 fresh playtests: everything in the desktop layout (shop grid 250×300), 0 errors.

### Codex prompt v2, bigger inventory, dodge roll, hover speed upgrade + slider (2026-10-25, user request)
- **`CODEX_PET_PROMPT.md` rewritten** for the v2 pet style:
  - the `soft()` toolkit and the detail checklist
  - which face helper fits which personality
  - a no-flicker rule
  - a face suggestion for each of the 12 Crystal/Cosmic pets
  - 35–80 parts per pet
- **Inventory:** `StartingStorage` 40 → **150**, `MaxStorage` 100 → 250, so zone, achievement and Robux slots still add on top. The backpack grid already scrolls.
- **Q key:** **tap = dodge roll**, **hold 2 s = toggle hover**. A "Hold to hover 🛸" bar fills after 0.2 s of holding. The same works on gamepad R3. Touch keeps the 🛸 button and gets a new 💨 dodge button.
- **Dodge roll** (`HoverController` + `ZoneService.onDodge` + `EnemyService.hurtPlayer`):
  - The client dashes 70 studs/s for 0.22 s (≈16 studs) in the direction you're moving, or facing.
  - The server owns the 1.1 s cooldown and grants 0.4 s of invulnerability (`DodgeUntil`). Enemy hits during it show "DODGED".
  - Not allowed in obby trials (`NoMoves`). No roll animation yet; the user will add one.
  - Tunables: `GameSettings.Dodge*`, `HoverHoldSeconds`.
- **Hover Speed upgrade** (Upgrades window): 40 levels, +10 hover speed each in the hub and cleared zones (110 → 510) and +2 in uncleared zones (34 → 114). Cost 400 × 1.2^level.
- **Hover speed panel** (shown while hovering, bottom-right above the absorbed card):
  - A slider plus a number box: pick any speed from 16 up to your max. It applies instantly and saves 0.5 s after you stop changing it (`data.HoverSpeedPick`, 0 = always max).
  - In uncleared zones the speed is still capped at that zone's limit.
  - Shared math lives in `Economy.HoverMaxSpeed` / `Economy.HoverSpeed`. New remotes: `Dodge`, `SetHoverSpeed`.
- **Tests** (temp DataStore, back to `PlayerData_v1`):
  - Tap Q → dash ~16 studs and `DodgeUntil` set.
  - Hold Q 2.2 s → hovering at 310 (level 20).
  - Slider click at 25% → 89, applied and saved.
  - Number box: 200 → 200; 9999 → clamps to 310; "abc" is ignored.
  - The Upgrades window shows the row "Lv 20/40, 310 ➡ 320, $15.3K".
  - 0 errors.
- **Follow-up (same day, user request):**
  - Hold-to-hover is now **1 s** (was 2).
  - The floating hover-speed panel is **gone**. The **Hover Speed row's bar in the Upgrades window is the control**:
    - The light fill shows the levels you own; the solid fill + knob shows the level you hover at.
    - Drag or click the bar, or use **− Lv N +** under it. Shows "= 230 speed".
    - It can't go above the level you've bought.
  - Saved as `data.HoverLevelPick` (−1 = your highest, which is the default). Remote `SetHoverLevel(integer)`.
  - `Economy.HoverLevel` / `HoverSpeedAt` / `HoverSpeed` do the math; uncleared zones still use the slower curve.
  - Tested: clicking at 25% → Lv 10; − → Lv 9 (saved 9); clicking at 90% → clamps to the 20 owned; 0 errors.
  - Note: the user's screenshot of "the blue bar" didn't come through. I read it as this row's bar.
- **Upgrades window title icon:** the blue boxed ⬆️ emoji is now the golden 💪, the same as the HUD Upgrades button. Checked in game.
- **`CODEX_PET_PROMPT.md`:** added a "The game and the vibe" section: the core loop, the 8 zones, the audience, the art direction, and what makes a pet feel collectible.

### HUD cleanup: fun first, fewer Robux pop-ups (2026-10-28, user request)
- **Removed** the top-right STARTER and x2 CASH offer buttons. Both are still sold in the Store; the HUD no longer pushes them. The user wants the game to feel higher quality and prioritize fun.
- **Gifts** moved from its red tile at the top right into the left menu, as a flat 🎁 icon like Store, Index, Pets and Upgrades.
  - Its label shows the countdown to the next playtime gift, "CLAIM!" in green with a red "!" badge when one is ready, and "Gifts" when all are claimed.
- **Quest tracker** moved up: `TRACKER_Y` 205 → 120, and its edge tab moved with it. It now ends around y 570, clear of the battle slots above the absorbed card; before, they overlapped.
- Tested: 23 UIs load, 0 errors; screenshot checked.
- **Pet token counter** raised 10 px (y −90 → −100 from the bottom). Its coin icon touched the top edge of the cash bar. Screenshot checked.

### Trial of Cosmos: harder (2026-10-28, user request; Codex's earlier pass was still too easy)
- **Why it was easy:** gravity 60 with JumpPower 50 meant floaty jumps (about 21 high, 1.7 s in the air). With air control you could steer onto anything. The planets were static and there was no time pressure.
- **New course** (all tunables in `Config/Trials`):
  - **Physics:** gravity **90**, JumpPower 50: about 14 studs high and 1.1 s in the air. Snappier, less forgiving.
  - **18 planets** (was 16). Gaps run from **12 to 22** studs surface to surface, and planets shrink from radius ~6 to ~3.3.
  - **Bot-measured:** walking clears gaps up to about 19 studs, so the late climbing jumps need a **sprint jump**. Downhill ones are still walkable.
  - **Fading planets:** from 35% of the way along, every 3rd planet (here 9, 12, 15) is icy glass and loops solid 2.4 s → blinking 0.9 s → gone 1.2 s, each starting at a different point. The craters and rings are children of the planet and fade with it.
  - **Oxygen timer: 150 s.** The HUD shows "Planet N/18 • Oxygen Xs", turning red at 20 s or less. Running out = "Out of oxygen!" and back to the start. Falling still sends you back to the start too.
  - Nova's offer lines now mention the oxygen, sprinting and the icy fading planets.
- **Studio test hook:** new DevHook command `AcceptQuest` (Bootstrap and the `_manual-backups` copy).
- **Tests** (temp DataStore `PlayerData_test_1028`, back to `PlayerData_v1`). A jump bot (stand ~20° down the slope, run, jump, stop over the target):
  - **Sprint:** all 17 jumps landed. Landing them in order counted a real win ("Trial of Cosmos complete!").
  - **Walk:** misses on 14→15, 15→16 and 17→18.
  - The progress counter advanced 1 → 6 on a sequential run; the oxygen countdown ran; 0 errors.
  - Not tested: actually running out the full 150 s oxygen timer (the code path is simple).
- **Boss fruit models:** the user's 7 imports were moved from Workspace into `ReplicatedStorage.Assets.FruitModels` (anchored, non-colliding): Bramble, Dune, Venom (from Poison.glb), Aurora, Magma, Thunderbird, Cosmic.
- **Royal (Gem) import is gray:**
  - The GLB itself is fine (color/ORM/normal textures embed and decode normally).
  - Made `3D gen/Models/Royal_fixed.glb` with all textures re-encoded as 1024px PNGs.
  - Fallback: uploaded Royal's maps myself, ready to attach as a SurfaceAppearance to a gray import: color `rbxassetid://104898692631292`, normal `rbxassetid://112217844780548`, roughness `rbxassetid://119910333799343`.
  - Until it's in, the Gem tree shows placeholder pink fruit.
- **Boss fruit trees:** all 8 generated with `generate_mesh` (trunk + canopy) and turned into templates by `DevTools.PlantPrep` (keywords added for the boss prompts). Each has living touches in `PlantModels.Extras`.

  | Fruit | Tree | Living touch |
  |---|---|---|
  | Bramble | braided thorn vines, purple flowers and berries | purple sparkles |
  | Dune | palm on a sand dune | dust puffs |
  | Venom | gnarled purple trunk, slime-dripping toxic canopy, mushrooms | green fumes + glow |
  | Aurora | white trunk, pastel ribbon-leaf canopy, snowy base | mint sparkles |
  | Magma | volcanic rock trunk, molten-lava canopy | fire + glow |
  | Gem | golden trunk, gemstone canopy with a crown | pink sparkles |
  | Thunderbird | fanned blue and gold feather canopy | gold sparkles |
  | Cosmic | starry trunk, galaxy canopy with a ringed planet | white sparkles + violet glow |

  - "Aurora" in the prompt failed Roblox moderation twice, so its prompt says "ribbon leaf tree".
- **Tests:**
  - Pets built at 0.8, 1, 1.3 and 1.5 with no errors; screenshots checked.
  - Egg icons rendered in the client and face the camera.
  - The 8 trees previewed with ripe fruit; screenshots checked.
  - Playtest (temp DataStore, restored to `PlayerData_v1`): 22 services, 0 errors.

### Fruit move overhaul: logic done, visuals handed to Codex (2026-10-28, user design session)
- **New move counts:**

  | Rarity | Moves |
  |---|---|
  | Common | 2 (Z X) |
  | Uncommon | 3 (+C) |
  | Rare | 4 (+V) |
  | Epic | 4, with OP numbers and a showpiece V |
  | Legendary | 5 (+F **mini-ultimate**, 40 s cooldown) |
  | Mythic | 5 (bigger F, 45 s cooldown, then an 8 s **Form**: ×1.3 damage, ×0.7 cooldowns) |
  | Secret | 6 (+G **true ultimate**) |

  - The old R key is gone. Z/X stay as each fruit's basic moves; every C/V/F/G is a new unique move.
- **Fire-and-forget rule:**
  - Signature moves lock you at most `Cast.Lock` (usually ≤ 0.5 s, Epic V up to 1 s); the effect plays out in the world.
  - Mini-ults lock you 1.8–2.2 s, you're invulnerable, and a hit can't take more than `BossCap` of a boss's max HP.
- **Ultimate (Cosmic G, Planet Crash):**
  - Needs a full ultimate meter (`UltCharge`, earned by hitting enemies).
  - Freezes your enemies within 90 studs for 4.2 s, 4 s invulnerable cast, impact at 3.6 s, at most 15% of a boss's max HP per hit.
- **Data:** `Config/Abilities` was rewritten.
  - Every skill has a `Tier`. New fields: `Phases`, `Cast`, `Freeze`, `BossCap`, `Form`, `Linger`.
  - New Kinds: `Line`, `Chain`, `Zone`, `Summon`, `Mark`, plus `Buff` extras (Shield, Aura, EndBurst).
  - New statuses: Stun, Float, Silence, Banish, Shatter, Taunt, spreading poison.
  - The full spec is in the file header. The old kits are backed up at `%TEMP%/Abilities_v1_backup.luau`.
- **Server:**
  - **New `CombatMechanics`:** the new kinds and statuses. It fires `MoveFX` events for server-decided visuals.
  - **`CombatService`:**
    - phases
    - cast lock / invulnerability / ultimate gate and meter / freeze / forms
    - boss caps and shatter
    - meter resets when you switch fruits
  - **`EnemyService`:**
    - Stun / Freeze / Lift / Banish / Taunt / Silence primitives, with bosses resisting
    - player invulnerability and shields
- **Client:**
  - **`CombatFX`:**
    - `Register` / `Has` / `Theme` / `Kit` for effect modules
    - a themed **fallback by Kind** for every effect id that isn't built yet
    - phase playback
  - **New `MoveFX`:**
    - placeholder visuals for every server event (zones, summons, chains, marks, lanes, shatter, shield bubble, freeze)
    - enemy status badges and the cast aura
    - placeholder ultimate cinematic: letterbox, tint, FOV, name
    - loads Codex effect modules from `ClientModules/MoveEffects`
  - **`CombatController`:** tier outlines (blue Signature, gold MiniUlt, pink Ultimate), an ultimate meter on G, cast-lock input block.
  - **`SprintController`:** walk speed is 0 while casting.
- **Fix found in testing:** zone, summon and burn ticks no longer use up a Frost Glacier Tomb shatter (only a real hit cashes it in).
- **Handoff:** `MOVES_HANDOFF.md`. It covers:
  - the file map and tier rules
  - the effect API and `MoveFX` event schema
  - status attributes and the ultimate rules
  - every move's timing, numbers and look
  - test steps and an acceptance checklist
- **Tests** (temp DataStore `PlayerData_movetest`, restored to `PlayerData_v1`). Moves were fired from the client remote against Zone 1 enemies and the Bramble King:
  - Cosmic: Z/X/C/V hit and charge the meter. F Constellation marks then blasts. G was rejected under a full meter; when full, it froze the boss, locked the caster 4 s (walk speed 0), showed the cinematic, and the phases dealt 706.
  - Eclipse: F applied Eclipse Form (×1.3 damage, ×0.7 cooldowns).
  - Volt chain + stun. Syrup bees (27 attack ticks). Frost zone + shatter. Magnet pull/crash + 4-hit shield + burst.
  - Rift float. Dune taunt + banish + exploding decoy. Venom hydra. Prism clones + spectrum cannon.
  - Echo silence + concert. Bubble float. Ember phoenix lane. Magma armor aura + shield + lava lane + Volcano Birth.
  - The move bar showed the tier outlines and the meter at 60%.
  - 0 errors across 2 playtests.
  - Not tested: Gravity/Tempest/Aurora/Gem/Thunderbird moves one by one (same code paths as tested ones), multiplayer visuals (AbilityFX/MoveFX go to everyone by design), phone layout of the 7-button bar.
- **Open:** Fruits `Role` texts still describe the old kits (Radiance / Rolling Thunder) and should be refreshed.

### VFX production handoff for Codex (2026-10-28, user's production-handoff brief)
- New `docs/vfx/` with:
  - `README` (index)
  - `01_VFX_PRODUCTION_OVERVIEW`: verified architecture, ownership, art direction, proposed shared VFX library, budgets, tool workflow, production waves A–F, testing protocol
  - `02_MOVE_INVENTORY`: all 115 moves, 46 needing VFX, logic and visual status, wave
  - `03_PILOT_EMBER_PHOENIX_RISE`: implementation-ready brief
  - `04_ASSET_AND_INTEGRATION_MANIFEST`: Codex fills it in
  - `05_CODEX_PROMPT`: ready to paste
- **Pilot = Ember C, Phoenix Rise.** Uncommon, so many players see it. It exercises a custom mesh, a new pose clip, `Register` + `Override("Linger")`, decals, pooling, and has Ember's bespoke M1/Z/X as the style reference.
- **Verified for the docs:**
  - **Rig:** R15 with AnimationConstraints (15), not Motor6Ds.
  - **Assets:** no authored VFX assets exist (0 ParticleEmitters / 0 Animation objects in ReplicatedStorage). Lighting has Bloom, SunRays, Atmosphere and DepthOfField.
  - **Camera FOV conflict:** SprintController also tweens FOV (70/78), so camera FX need one owner. Proposed: VFXCamera; Claude integrates.
  - **Pose converter:** `tools/fbx2poses.py` writes a whole module and the 26 source FBXs aren't in the repo. New clips must go to a new `PoseDataVFX.luau`; Claude wires it into Poses.
  - `Skill_GroundSlam` (impact 0.32 s) works as the pilot's interim pose.
- **Claude to-dos after the pilot:** see "Requests to Claude" in the manifest. Known so far:
  - load `PoseDataVFX`
  - FOV integration
  - reduce-flash / reduce-camera-motion settings toggles

### GitHub repo + onboarding docs (2026-10-29 → 2026-11-03, Windows desktop)
- **Goal:** the owner wants to work from both the Windows desktop and a MacBook. They asked for a GitHub repo holding all the docs and files, and from now on **much more detailed DEVLOG entries and commit messages**, because a session on the other computer starts with no context.
- **Repo:**
  - `https://github.com/TheFruitDev/GrowAFruit` (private), branch `main`. First commit `b83d33c`: 192 files.
  - This PC's Git signs in as `TheFruitDev` through Git Credential Manager (the remote URL includes the username). Another saved account, `BraydenReuter`, has no access to the repo.
- **Files added:**
  - `.gitignore`: OS junk, Blender `.blend1` backups, Python cache, Studio lock files.
  - `.gitattributes`: LF line endings for text on both machines; binaries marked.
  - `SETUP_MAC.md`: a light clone that skips `3D gen/`, `Milestones/` and `Seed Images/` (about 150 MB), plus the per-session pull/push routine.
  - `docs/claude-notes/`: a copy of Claude's memory notes, because memory is per-machine.
  - **`docs/START_HERE.md`:** the onboarding page. Project summary, roles, reading order, **current status**, repo map, code map, tools, testing recipe, gotchas, logging rules.
- **CLAUDE.md:** now says to read START_HERE first, with the detailed-logging rule (DEVLOG + START_HERE status + detailed commit, every session).
- **Pre-push scan:** no keys, tokens, passwords, emails or local file paths in the repo.
- **Seen, not reviewed:** Codex has started the VFX pilot (`ClientModules/VFX/*`, `MoveEffects/Ember.luau`, `PoseDataVFX.luau`, about 550 lines). Its manifest is still empty.
- **Also refreshed** the In-Progress / Known Bugs / Next Steps sections below (they still described October 19–20 plans).
- **Not done:** the MacBook itself isn't set up yet (the owner follows `SETUP_MAC.md`).

### Phoenix Rise approval + Bubble Trap first version (2026-11-03, Windows desktop; Codex)

- **Request:** owner accepted Phoenix Rise's revised ground trail and asked to continue to the next step. Recorded visual approval and selected Bubble C, first in proposed Wave A. No other new move started.
- **Pilot handoff:** filled `docs/vfx/04_ASSET_AND_INTEGRATION_MANIFEST.md` with five shared modules, Phoenix's eleven actual MeshIds, custom pose, source pipeline, measured results and explicit unverified checks. Copied editable Blender/FBX/converter/build sources and reports into `docs/vfx/assets/PhoenixRise/`. Phone Low landscape VFX view checked in iPhone 17 Pro simulator; no physical-device FPS claim.
- **New client files:** `MoveEffects/Bubble.luau` registers BubbleBubbleTrap and the existing Floating status hook. `VFX/VFXBubble.luau` supplies pooled Glass membranes, colored sheen, white crescents and foam pops. `VFX/BubblePose.luau` supplies a quick 0.42-second upper-body two-palm pose with release at data Delay=0.15. `VFXParts.Part` now resets pooled Name and Reflectance, preventing soap properties leaking into fire Parts. No root motion, FOV edits, extra movement lock, new sound assets, gameplay/server/core changes or new remotes.
- **Behavior:** four bubbles follow existing -18/-6/+6/+18-degree fan, range/speed/radius; confirmed Floating drives capture, follows actual lift/descent, then pops into foam. Dead targets also pop. Visible enemy bodies are separate from their invisible logic rigs; use a matching nearby MyEnemies bounding box for shell sizing. Unclaimed Floating retains the old generic badge/tint.
- **Tests:** actual isolated-store server hit/Floating/eight-stud lift (42.7 to 50.7), descent and crash damage; final phone Low run observed prison and foam. Final quality/fan-angle/ten-overlapping-cast/timeout/death/removal/disabled/pool-reset/non-caster-camera checks passed with no Output errors or module warnings; zero owned instances after expiry. Four-miss peak Parts/Beams/emitters/lights: High 28/60/0/1, Medium 20/44/0/0, Low 12/24/0/0. Nine protected source hashes unchanged. Reports and probe source copied into `docs/vfx/assets/BubbleTrap/`.
- **Limits:** Bubble first version is ready for owner review, not approved/integrated. Floating lacks source metadata and authoritative projectile impact events; cosmetic victim/recent-cast prediction is interim. Manifest requests FloatingEffect/FloatingTheme. Physical phone performance, real two-client networking, full angle/Ctrl-lock matrix, actual boss cast and four-live-target maximum remain unverified. Transparent membrane is subtle at night; owner should assess contrast. No HUD/mobile UI audit.
- **End state:** all temporary fixtures removed by Stop; Studio Edit/default viewport, PlayerData_v1 restored and confirmed, unpublished. Only test-store combat, no production grants. No Git commit/push performed by Codex in this task.
- **Next:** owner tests Bubble C and gives art feedback; Claude reviews manifest requests/integration. Do not proceed to Syrup before this review.

### RoAutomation handoff brief + committing Codex's pending work (2026-12-21, Windows desktop; Claude)
- **Request:** the owner is switching to **RoAutomation on the MacBook** and asked for copy-paste text so its plan agent knows everything: the point of the game, every system, and the important decisions and changes.
- **New file `docs/HANDOFF_ROAUTOMATION.md`:** a self-contained brief. Sections:
  - ground rules
  - what the game is
  - core loop and systems (garden, global shop, economy/capsules, inventory, absorb/battle slots, zones with every enemy/boss/boss fruit, movement, upgrades, quests/NPC chat/tutorial, dailies, pets, witch, trials, packs, achievements, gifts, show-off)
  - fruits by rarity and fighting style
  - the combat overhaul
  - economy/pacing decisions with reasons
  - UI/art direction
  - monetization list, paid-random-items policy
  - code architecture table, testing recipe + gotchas
  - VFX pipeline status, open items, first steps
- **Found uncommitted work since the last push** (Codex, 2026-11-03 → 11-08), now committed as-is:
  - **Visual approval:** Phoenix Rise visually approved by the owner; manifest filled (real MeshIds, sources in `docs/vfx/assets/PhoenixRise/`).
  - **Bubble Trap** (`MoveEffects/Bubble.luau`, `VFX/VFXBubble.luau`, `VFX/BubblePose.luau`, brief `docs/vfx/06_WAVE_A_BUBBLE_TRAP_BRIEF.md`): ready for owner review.
  - **Syrup Bee Swarm** (`MoveEffects/Syrup.luau`): ready for owner review (manifest entry 2026-11-08).
  - **Not documented by Codex yet:**
    - a **Bubble X "Foam Geyser"** effect (`BubbleFoamGeyser`, registered in `MoveEffects/Bubble.luau`). Codex changed Bubble X's `Effect` in `Config/Abilities.luau` from `TBurst` to `BubbleFoamGeyser`, a visual-only change.
    - a **dodge-roll visual** (`VFX/VFXDodge.luau`), called from `Controllers/HoverController.luau` for the local roll and for other players via their `DodgeUntil` attribute.
  - **Small core edits by Codex:**
    - `MoveFX.WatchEnemy` now anchors status looks on the root for headless zone rigs and waits for a streamed anchor.
    - `VFXParts` resets pooled Name/Reflectance.
- **Claude hasn't code-reviewed these Codex changes yet.** They're committed so the MacBook has them.
- **Tested:** n/a (docs + commit). `git pull` was up to date. Nothing was run in Studio this session.
- **Next:**
  - owner reviews Bubble Trap, Bee Swarm, Foam Geyser and the dodge roll in Studio
  - answer manifest requests 1–4 (priority: the `FloatingEffect` attribute)
  - review Codex's edits to MoveFX / HoverController / Abilities

## In-Progress
- **Codex VFX:** Phoenix Rise visually approved by owner 2026-11-03. Bubble Trap first version ready for owner review; no other Wave A moves started. Real source/test bundles and filled manifest now under `docs/vfx/`. Claude integration and the explicitly listed release checks remain pending. Review FloatingEffect/FloatingTheme request before broader status-effect production.
- **Later (owner's call):** garden "Steal" feature (with monetization), fruit awakenings via trials, PvP colosseum, crafting/trading (`docs/claude-notes/future-ideas.md`).

## Original plan (historical; all phases 1–8 are built; see DEVELOPMENT_PLAN v2)
1. Foundation: ProfileStore data, Net module, greenhouse base assignment, cash, HUD
2. Greenhouse loop: global 5-min shop, planting, growth, mutation reveal, cash/sec + collect, offline income
3. Powers: pluck & eat / unequip, base combat, first full fruit kit (Sprout)
4. Combat lane: zones 1–3 stages, enemies, bosses, rewards, expansion gates
5. Index, upgrades (Strength/Luck/Speed/Expansion), announcements
6. Remaining 14 fruit kits
7. Quests, login streak, tutorial
8. Monetization (passes, cash packs, PolicyService gating)
9. Polish & testing → launch
10. Post-launch: zones 4+, Secret fruits, trading, condensation (fusing plants)

## Known Bugs / Issues
- Before launch: create the Zone Teleport pass (and all other passes/products) on the Creator Dashboard and paste the real Ids into Config/Monetization (all are still 0).
- ~~Studio API access OFF~~: it's ON now, so Studio playtests save real data. Always test with a temp `DataStoreName`.
- (Unverified since 2026-10-18) User's Studio had an installed plugin **"pickaxe" (asset 3937974636, by RFN_Games, 2019)** that injects a LocalScript into every playtest and errors. Suspicious; recommended uninstall. Place itself verified clean (only our 15 scripts).
- Scripts are now auto-backed-up by Studio **Script Sync** into `scripts/` (Services, Modules, Packages, Shared, Controllers, ClientModules). The two entry scripts (Bootstrap, ClientBootstrap) aren't in synced folders → hand copies in `scripts/_manual-backups/`. Old `src/` deleted.
- Pets: real pet models still to come (placeholders now); `PetSlot3` pass Id is 0.
- Before launch: real Ids for `PetStorage` and `TokensS/M/L` products; add a few `Monetization.Codes`.
- **Studio test data is now real saved data** (API access on): the dev account has stages cleared, extra cash/seeds from testing. Before launch, change `GameSettings.DataStoreName` (e.g. `PlayerData_v1` → `PlayerData_live1`) so everyone starts fresh.
- Sounds: combat and UI sounds exist (`ClientModules/Sounds` IDS + per-fruit sets). No move-specific sounds yet (Codex/VFX waves).
- Fruit move overhaul: Gravity/Tempest/Aurora/Gem/Thunderbird moves not fired one by one yet; Fruits `Role` texts still describe the old kits.
- Royal (Gem) fruit model imports gray. The textures are uploaded (ids in the 2026-10-28 entry) and need attaching as a SurfaceAppearance.
- **Name conflict to confirm with user:** the model matching `Asteroid.png` (purple, rings + orbiting chunks) was set up as **Gravity** (matches the brief's Gravity description). `Gravity.png` (portal swirl + crystals) actually matches the brief's **Rift** description. If the user wants it the other way, rename the model in `ReplicatedStorage.Assets.FruitModels`.
- Ability bar / badge not yet checked on a phone-size screen.
- Luck upgrade affects mutation odds only; shop rare-stock luck (personal bonus restock) is not built yet.
- `Players.MaxPlayers` must be set to 8 in Game Settings when publishing (8 greenhouses per server).

## Design Decisions
| Date | Decision | Why |
|---|---|---|
| 2026-10-18 | Keep the existing "Steal an Egg Map By Liam" geometry for now; redesign later | User preference; walls/floors are usable as a blockout |
| 2026-10-18 | ~~Fruit sources split between shop / events / bosses~~ **Superseded same day:** all 15 fruits are sold in the shop, Grow-a-Garden style (5-min global restock, each fruit has its own in-stock chance; Legendary/Mythic very rare) | User redesign |
| 2026-10-18 | New top rarity **Secret** (above Mythic): only from late-game bosses and random server events; shown as ??? in the index | Long-term chase |
| 2026-10-18 | Use the brief's fruit names and grading (3 Common/3 Uncommon/3 Rare/3 Epic/2 Legendary/1 Mythic Eclipse) | User choice |
| 2026-10-18 | **Greenhouse model:** base = lab/greenhouse with capsule pots (expandable). Seed → bonsai plant in a pot → earns **cash per second** (Steal a Brainrot style). Pluck the fruit → must eat immediately → get its moves. Unequip → fruit returns to its plant. Replaces the brief's Power Library, Mystery Seeds and loose fruit inventory | User redesign |
| 2026-10-18 | Boss drops postponed; the user will design them | User |
| 2026-10-18 | ~~Launch with 3 zones~~ **Revised:** don't rush; publish with **4–5 zones** done | User wants a polished launch |
| 2026-10-18 | Selling a plant loses its power (if it's the equipped one, the power is removed too). The sell menu lists plants at your base. | User |
| 2026-10-18 | A plant earns the same cash/sec whether or not its fruit is eaten (eaten = bare bush) | No power-vs-cash dilemma |
| 2026-10-18 | Offline income: base cap 8 h at reduced rate; the cap increases from zone clears and a game pass | Retention + monetization |
| 2026-10-18 | Cash packs (Robux → Cash) are sold; mostly an early-game boost | Revenue |
| 2026-10-18 | Currency is called **Cash ($)** | User |
| 2026-10-18 | Planned: **plant storage**, so fully grown plants can be stored instead of displayed (details TBD by the user). Data model stores plants by UID separately from pots so this is easy to add later | Future-proofing |
| 2026-10-19 | **Garden v2 replaces greenhouses and capsule pots.** Open plots where you plant anywhere (seed hotbar + placement preview); tycoon-style combined income collected at one collector per plot; plant cap upgradable | Show-off: big plants visible across the map; GaG-style freedom |
| 2026-10-19 | **Fruit lifecycle v2:** trees have **3 fruit slots** that regrow and each roll weight (cosmetic size, sells for more) + mutation. A plant earns from the **best mutation it ever grew**. Plucked fruits go to **storage** (1 slot to start, +2–3 from progression, more for Robux). Storage doubles as the in-battle swap list. Eating from storage swaps your power and the old fruit goes back to storage. Plucked fruits can be **sold** | Fair second chances at mutations; storage protects great rolls and is a strong Robux product |
| 2026-10-19 | Contextual hotbar: seed hotbar in the hub/plots, move bar in battle zones. Swapping fruit = **4 s eat animation, cancelled by damage**; no swaps during boss fights; instant in the hub | Avoid two bars; swapping is a skill choice |
| 2026-10-19 | Planned: server announcements for great rolls, heaviest-fruit leaderboards, inspect plants, "Like" plots; steal = Developer Product giving a **temporary copy** (the victim keeps theirs and gets a small payout) | Show-off + social |
| 2026-10-19 | Fruit names = the brief's names (already in Config.Fruits). Gravity.png = Gravity; the Asteroid model becomes **Rift** | User |
| 2026-10-19 | Finish the starter area (Garden v2 stages 1–4) before zone gameplay | User |
| 2026-10-19 | **Progression is linear through the open world** (walk zone 1 → 8, meadow to space), not portals into private arenas. Portal shelved for possible later use. The copied Steal-an-Egg lane was replaced by an original generated world | User: "a DIRECT copy of steal an egg" isn't acceptable; loves the walk-through-biomes concept |
| 2026-10-18 | Work directly in Studio via MCP; mirror scripts into `src/` as a backup | Most efficient |
| 2026-10-19 | Greenhouse v2: two-floor gallery (12 pots/floor along the walls, center aisle, lift pads, $ collect pad per pot) so collections can be shown off; capsules are unions | User wanted more space to show off plants and the dome seam fixed |
| 2026-10-19 | Mystery seeds dropped for now; every seed is a known fruit, surprise comes from restock luck + mutation | Matches greenhouse model |
| 2026-10-19 | Greenhouses are cloned at runtime from `ServerStorage.Assets.Greenhouse` onto `Workspace.Bases.Anchors` (8 anchors in the spawn plaza). Edit the template to restyle all bases | One source of truth |
| 2026-10-18 | Mutations: rolled once when a plant finishes growing; multiply cash/sec + small combat bonus (+3–10%) | Exciting to find without wrecking balance |
| 2026-10-18 | PvE only for now. PvP arena possibly after MVP — don't hard-code PvE-only assumptions into combat | Scope control |
| 2026-10-18 | Fruit 3D models made by the user from their concept art; we use swappable placeholders, model references centralized in config | Art arriving over the next few days |
| 2026-10-18 | Player data via **ProfileStore** (session-locked) | Prevents duplication across servers / concurrent sessions |
| 2026-10-18 | One equipped fruit power at a time (from brief); multi-fruit needs explicit approval | Brief requirement |
| 2026-10-28 | Move counts by rarity: 2/3/4/4(OP)/5(mini-ult)/5(bigger mini-ult + Form)/6(true ultimate). Moves are fire-and-forget (short cast lock); only Secret fruits get the ultimate meter; ultimates freeze enemies during the cinematic. Trial passives kept as they are | User: 7 moves was overwhelming; moves must stay short, fast and easy to use |
| 2026-10-28 | Gameplay logic built by Claude, animations/effects by Codex through `CombatFX.Register` / `MoveFX.Override` (spec: MOVES_HANDOFF.md) | User split of work |

## Security Log
- **2026-10-18 — Malware removed from map.** The free-model map contained 4 identical hidden `Runtime` Scripts (each with a `ScreenBuilder` LocalScript payload) tucked inside a UICorner, UIGradient, Texture and UIStroke. In Studio playtests they showed a fake **"Roblox Studio — Recovery"** window telling you to paste a command into the Command Bar. The copied command turned on HttpService and `require`d an asset ID fetched from `recovery.rbx-cdn.com` (the window *displayed* recovery.roblox.com to look legit). Running it would have given a stranger code execution with plugin-level access to the place. The user saw the popup but never ran it (HttpEnabled was still false).
  - Removed: all 4 scripts + payloads, Leaderboards folder, Fuse Machine, GroupRewards chest, invisible zone markers (StartArea, GameplayZ, AdminAbuseEggSpawn, Ground), "Safe Zone" SurfaceGui, 1,338 leftover `_lemonadeUniqueId` attributes. Done as one undoable Studio change.
  - Verified after: 0 scripts/remotes/prompts/GUIs left anywhere in the game; map geometry intact.
  - **Rule going forward:** scan every free model for scripts before using it, and never paste "recovery" commands from in-game popups.

## Next Steps
_Updated 2026-11-03. Older steps (API access, zone gameplay, zones 2–8, upgrades, quests, fruit kits) are all done._
1. **Owner:** set up the MacBook with `SETUP_MAC.md` (light clone, sign in as TheFruitDev, point Script Sync at the clone's `scripts/`).
2. **Review Bubble Trap in Studio**, then continue Wave A one move at a time. Phoenix Rise already has owner visual approval.
   - Claude: answer the filled manifest requests; prioritize Floating source metadata and future reduced-flash/motion settings. Direct pose playback works; no FOV change requested.
   - Complete listed physical-phone/network/camera-angle release checks; verify source bundles and produce the remaining Wave A briefs before those moves begin.
3. Fire the untested mini-ults/moves (Gravity, Tempest, Aurora, Gem, Thunderbird) in a temp-DataStore playtest; check the 7-button move bar on a phone screen.
4. Refresh the Fruits `Role` texts for the new kits.
5. Before launch:
   - real pass/product ids in `Config/Monetization`
   - `Players.MaxPlayers = 8`
   - a new `DataStoreName`
   - recheck the paid-random-items policy (odds shown, PolicyService gating)
