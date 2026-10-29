# Grow a Fruit for Power — Development Plan (v2)

_v1 written 2026-10-18; **v2 same day** after the user redesigned the fruit model (greenhouse + capsule pots + cash per second). Every number is a **starting test value** that will live in one config folder and get tuned through playtesting._

---

## 1. Game Vision Summary

**Pitch:** *Grow a Garden × Steal a Brainrot × fruit powers.* Your base is a **lab/greenhouse full of capsule pots**. You buy seeds from a shop that restocks every 5 minutes and grow them into bonsai-sized fruit plants. Every plant earns **cash per second**. Pluck a plant's fruit and you must **eat it immediately**, which gives you that fruit's moves. **Unequip** it and the fruit pops back onto its plant. Use the powers to fight through linear zones and bosses, earn more, expand the greenhouse, and chase the rarest fruits.

**Audience:** mainstream Roblox players, roughly 9–16, who play Grow a Garden, Steal a Brainrot, and Blox Fruits.

**Hooks (strongest first):**
1. **The restock moment.** Every 5 minutes the shop rolls new stock, the same in every server. A Legendary or Mythic in stock is rare and gets announced, so everyone rushes the shop. This is the Grow a Garden hype loop.
2. **Numbers going up.** Cash per second is visible on every pot, and a better plant means a visibly faster stream of money (the Steal a Brainrot loop).
3. **The grow-and-reveal.** A seed grows into a bonsai, and on completion it rolls a mutation (Golden! Celestial!), with server-wide announcements.
4. **Powers you can feel.** The fruit you eat changes how you fight, and you can swap at any time.
5. **A base worth showing.** A greenhouse full of rare, glowing capsule plants that other players can walk through and see.

---

## 2. Confirmed Design (from the user, 2026-10-18)

| Topic | Decision |
|---|---|
| Names | Use the brief's fruit names (Sprout, Stone, Breeze, Ember, Bubble, Syrup, Frost, Volt, Magnet, Prism, Echo, Rift, Gravity, Tempest, Eclipse). May change later. |
| Rarity tiers | Common → Uncommon → Rare → Epic → Legendary → Mythic → **Secret** (new, highest) |
| Grading | Keep the brief's grading: 3 Common, 3 Uncommon, 3 Rare, 3 Epic, 2 Legendary (Gravity, Tempest), 1 Mythic (Eclipse) |
| Shop | **All 15 fruits can appear in the shop.** Restocks every 5 min, Grow-a-Garden style: each fruit has its own chance to be in stock and its own quantity. Legendary/Mythic are very rarely in stock. |
| Secret fruits | Not in the shop. Only from **late-game bosses and random server events**. None designed yet. |
| Boss drops | Postponed; the user will design them later. |
| Base | A lab/greenhouse with **capsule pots**. More pots through base expansion. |
| Plants | Bonsai-sized plants, one per pot. Each produces **cash per second** (Steal a Brainrot style). |
| Equip | **Pluck → must eat immediately** (no carrying fruit around) → you get its moves. **Unequip → fruit goes back onto its plant.** One equipped at a time. Custom eating animation later (the user is making it). |
| Fruit art | The user is making the models. We use swappable placeholders. |
| PvE | PvE only for now. A PvP arena may come after the MVP. |
| Persistence | ProfileStore |
| Launch scope | 3 combat zones at publish, more zones as updates |
| Workflow | Build directly in Studio via MCP (the fastest path for me); scripts are mirrored into `src/` in this folder as a backup |

### Impact on the original brief (noting it for the record)
- The **"permanent Power Library"** from the brief is replaced: **your powers are the plants you own.** The fruit index still remembers every discovery permanently.
- The brief's **Mystery Seeds** and loose-fruit inventory are dropped. Seeds are always a known fruit; the surprise comes from **restock luck** and **mutation rolls**.
- Duplicates of a fruit are extra plants (more cash per second). Condensation will likely become "fuse duplicate plants" (designed later).

---

## 3. Game System Architecture

### 3.1 Principles
- **Server-authoritative:** cash, items, RNG, damage, cooldowns, rewards. Clients send *intent* only.
- One ModuleScript service per responsibility, started by a single Bootstrap script.
- All tunable numbers live in `ReplicatedStorage/Shared/Config`. UI reads the same tables, so the odds shown are always the real odds.
- Data flow: a service changes the profile → replicate the diff to the owner → client controllers update the UI.

### 3.2 Server services

| Service | Responsibility |
|---|---|
| **DataService** | ProfileStore sessions, schema versions and migrations, replicating data to the client, kick-on-failed-load |
| **NetService** (shared) | Remote creation, argument type checks, per-player rate limits |
| **BaseService** | Assigns a physical greenhouse to each player, builds pots from saved data, ownership, visitor rules, release on leave |
| **GreenhouseService** | Planting seeds into pots, growth from server timestamps, mutation roll on completion, removing/selling plants |
| **IncomeService** | Cash per second: accumulates per pot, collect action, offline earnings, multipliers |
| **ShopService** | Global deterministic 5-min restock (same in all servers), per-player quantities, purchases, rare-stock announcements |
| **PowerService** | Pluck-and-eat (equip), unequip (fruit returns to plant), equipped-power state |
| **IndexService** | Discoveries, mutation collection, milestones |
| **RNG** (module) | Weighted rolls, luck math, odds tables shared with the UI |
| **CombatService** + **AbilityRegistry** | Basic combat, ability validation, cooldowns, damage formula, hit checks; one data-driven module per fruit kit |
| **EnemyService / StageService / BossService** | Enemy AI and pooling, stage objectives and rewards, boss phases |
| **WorldEventService** | Random server events (Secret fruit spawns, luck events) |
| **UpgradeService** | Strength, Luck, Speed, base expansion, multipliers |
| **QuestService** | Login streak, daily quests, achievements |
| **AnnouncementService** | Server-wide rare stock, mutation, and drop announcements |
| **MonetizationService** | Game passes, developer products (receipts recorded in the profile), PolicyService checks |
| _Later:_ TradingService, CondensationService | |

**Client controllers:** Data, UI, HUD, Shop, Greenhouse (pot visuals, growth, the floating cash-per-second counter), Index, Combat, Input (keyboard/mouse, touch, gamepad), VFX, Sound, Notifications.

### 3.3 Key flows
- **Buy seed:** client asks "buy fruitId" → ShopService checks the item is in the current stock window, the player's remaining quantity for that window, and their cash → takes the cash and adds the seed. Prices and stock are never taken from the client.
- **Plant:** "plant fruitId in pot n" → checks the pot is owned, unlocked and empty, and that the player owns the seed → saves `{Fruit, PlantedAt}`.
- **Growth complete:** worked out from timestamps (no per-plant loop). On first completion the server **rolls the mutation once and saves it**, so it can't be rerolled by rejoining. Then the reveal plays and rare results are announced.
- **Income:** each pot's cash is calculated as `rate × elapsed` from a saved timestamp, not ticked every second. Players collect by stepping on the pot's collect pad (Steal a Brainrot style), or with one Collect All button (VIP perk idea).
- **Pluck & eat:** ProximityPrompt on a grown plant → server checks ownership, that the plant is grown and has its fruit → marks the plant `Plucked`, sets `Equipped = potId`, returns any previously equipped fruit to its plant → client plays the eat animation. **There is never a fruit item that could be dropped, carried, or duplicated.**
- **Unequip:** server clears `Equipped` and restores the fruit on the plant.
- **Ability:** client animates immediately and sends `(abilityId, aim)` → server checks the equipped power, cooldown, range and line of sight, runs its own hit query, applies damage, and broadcasts the effect.

### 3.4 Data schema (draft)
```lua
{
  DataVersion = 1,
  Cash = 0,
  Upgrades = { Strength = 0, Luck = 0, Speed = 0, Pots = 0 },
  Seeds = { Sprout = 1 },                         -- stackable seed counts
  Plants = {                                      -- every plant the player owns, by UID
    a1b2 = { Fruit="Stone", Mut="Golden", PlantedAt=1760000000, Grown=true,
             Plucked=false, IncomeSince=1760000500 },
  },
  Pots = { [1] = "a1b2" },                        -- pot number -> plant UID (no entry = empty)
                                                  -- plants with no pot = in storage (later)
  Equipped = "a1b2",                              -- UID of the plant whose fruit is eaten, or nil
  Index = { Discovered = { Stone = 1760000000 }, Mutations = { Stone = { Golden = true } } },
  Stages = { Highest = 0 },
  Quests = {}, Streak = { Day = 0, Last = 0 },
  LastOnline = 0, Passes = {}, Receipts = {},
  Stats = { Grown = 0, Kills = 0, BossKills = 0, CashEarned = 0 },
}
```
Each plant has a UID now so that trading can safely move plants later.

---

## 4. Suggested Balancing (initial test values)

### 4.1 Fruits: income, price, growth, shop stock

**Rarity colors:** Common `#A0A7B0` · Uncommon `#4CC95E` · Rare `#3D8BFF` · Epic `#A259FF` · Legendary `#FFC21A` · Mythic `#FF3D7F` · **Secret** black-to-white animated rainbow gradient.

Prices are set so each tier pays for itself more slowly than the one before. That keeps upgrading worthwhile without making cheap plants useless.

| Fruit | Rarity | Cash/sec | Seed price | Pays back in | Grow time | In-stock chance per restock | Qty when stocked |
|---|---|---|---|---|---|---|---|
| Sprout | Common | 1 | $25 | 25 s | 20 s | 100% | 3–6 |
| Stone | Common | 2 | $70 | 35 s | 30 s | 85% | 2–5 |
| Breeze | Common | 2 | $70 | 35 s | 30 s | 85% | 2–5 |
| Ember | Uncommon | 6 | $600 | 1.7 min | 1.5 min | 55% | 1–3 |
| Bubble | Uncommon | 7 | $750 | 1.8 min | 1.5 min | 50% | 1–3 |
| Syrup | Uncommon | 8 | $900 | 1.9 min | 1.5 min | 45% | 1–3 |
| Frost | Rare | 30 | $7,500 | 4.2 min | 4 min | 25% | 1–2 |
| Volt | Rare | 35 | $9,500 | 4.5 min | 4 min | 20% | 1–2 |
| Magnet | Rare | 40 | $11,500 | 4.8 min | 4 min | 16% | 1–2 |
| Prism | Epic | 150 | $90k | 10 min | 8 min | 9% | 1 |
| Echo | Epic | 180 | $115k | 10.6 min | 8 min | 6.5% | 1 |
| Rift | Epic | 220 | $150k | 11.4 min | 8 min | 4.5% | 1 |
| Gravity | Legendary | 1,000 | $1.5M | 25 min | 15 min | 2% | 1 |
| Tempest | Legendary | 1,400 | $2.3M | 27 min | 15 min | 1.2% | 1 |
| Eclipse | Mythic | 6,000 | $18M | 50 min | 30 min | **0.4% (≈ once every 21 hours)** | 1 |
| _Secret (later)_ | Secret | ~30,000+ | not sold | — | — | bosses / events only | — |

- **Restock is global and deterministic:** the stock is generated from a seed based on the current 5-minute window, so every server shows the same stock and the same countdown with no cross-server messaging. That makes an Eclipse restock a **game-wide event**, with a banner in every server.
- **Quantities are per player**, so everyone can buy what's shown. No race between players.
- **Selling a plant** refunds 50% of the seed price × the mutation multiplier, which frees the pot.

### 4.2 Mutations (rolled once, when a seed finishes growing)

| Mutation | Chance | Cash/sec × | Combat bonus when eaten | Visual (applied by code to any model) |
|---|---|---|---|---|
| Giant | 4% | ×1.5 | +3% dmg | plant ×1.4 scale |
| Glowing | 2% | ×2 | +3% dmg | light + soft particles |
| Golden | 1.5% | ×3 | +5% dmg | gold recolor + sparkle |
| Crystal | 0.75% | ×4 | +6% dmg | glassy neon facets |
| Corrupted | 0.4% | ×5 | +8% dmg | dark recolor + purple wisps |
| Celestial | 0.08% | ×10 | +10% dmg | stars + orbiting trail |

About 8.7% of plants mutate. A Luck/mutation upgrade can raise this up to ×2 (that's the cap). One mutation per plant for now.

### 4.3 Greenhouse expansion
- Start with **4 pots**, expandable to **24** in 10 steps of 2.
- Cost: `$500 × 3^(step−1)` → $500, $1.5k, $4.5k, $13.5k, $40k, $120k, $365k, $1.1M, $3.3M, $9.8M.
- **Combat gate (ties fighting to farming):** expansions 4+ need Zone 1 cleared, 7+ need Zone 2, and 9+ need Zone 3. A player can't max their greenhouse without fighting.
- Each expansion visibly builds new capsule pots (and a new greenhouse wing at the bigger steps).

### 4.4 Offline income
Plants keep earning while you're offline at **50% rate, capped at 8 hours**; the cap rises with zone clears (+2 h per zone) and a game pass (+12 h). A "While you were away: +$X" popup on join gives players a reason to come back.

### 4.5 Combat and stages
- **Player damage** = `AbilityBase × RarityTier × StrengthMult × (1 + MutationBonus)`
  - RarityTier: Common 1.0, Uncommon 1.25, Rare 1.55, Epic 1.9, Legendary 2.3, Mythic 2.7, Secret 3.2. The spread is deliberately small, so skill still matters.
  - StrengthMult = `1.06^level`
- **Enemy HP**, zone z and stage s: `100 × 3^(z−1) × 1.2^(s−1)`. Elites ×4, bosses ×15 plus mechanics. Difficulty also comes from new enemy behaviors, hazards, and boss phases.
- **Stage rewards:** a cash burst equal to `90 seconds × the player's current total cash/sec`, with a minimum by stage. That keeps combat rewarding at every stage of progression. First clear ×3, bosses ×4, plus seeds and Luck boosts (temporary, free) as drops.
- **The map's long lane works as the combat route.** It runs from spawn through 9 themed prop zones. Zones 1–3 are the launch zones; the rest are reserved for updates.

### 4.6 Player upgrades (rebuilt 2026-10-21; config: `Shared/Config/Upgrades.luau`)

**Scaling rules (the world must keep growing for weekly/biweekly zone releases):**
- Every zone multiplies enemy HP/damage by **3** and pays about **3.6x** more per kill.
- **Strength and Health give exactly 3x per 10 levels**, so "par" for zone z is level 10 x (z - 1) with a Common fruit. Rarity and mutations put you *ahead* of par (a Secret fruit is about one zone ahead); they never replace upgrades.
- **Zone-capped:** max level = Cap.Base + Cap.PerBoss x bosses beaten, so every new zone extends the caps automatically.
- **Costs** = Base x Growth^level (Strength/Health: 10 levels cost ~4.8x more each zone). Tuned on 2026-10-21 from a bot pacing run (DEVLOG). **New zones should pay ~4.5x per zone** so each new zone takes only ~1.2x longer than the last.
- **No rebirth** (user decision): it would fight the collection side and raise questions about what players keep.
- Big numbers: `Format` suffixes run to 1e63 (Vg). Humanoid health is a float32 (max ~3e38), which is reached around zone 70; revisit before then.

| Upgrade | Effect / level | Cap | Cost |
|---|---|---|---|
| Strength | x3 damage per 10 levels | 10 + 10 per boss | `$65 x 1.17^L` |
| Health | x3 max HP per 10 levels (base 100) | 10 + 10 per boss | `$52 x 1.17^L` |
| Cash Boost | +5% capsule, kill and boss cash | 5 + 5 per boss | `$300 x 1.35^L` |
| Luck | +5% mutation chance (up to x2) | 20 | `$1,000 x 1.55^L` |
| Garden Size | +2 plants | 2 + 2 per boss (max 16) | `$2,000 x 1.6^L` |
| Speed | +0.5 walk/sprint | 20 | `$150 x 1.3^L` |

**Luck:** Luck upgrade x 2x Luck pass, capped at x4 (`Mutations.MaxChanceMultiplier`). The pass only counts for players allowed paid random items. The shop shows each player's real odds and their luck multiplier. **Luck does NOT affect the shop** (user decision 2026-10-21): the stock is one global stock shared by every server, so personal rerolls don't fit. Possible later: a personal reroll that keeps the global refresh timer.

**Pacing (bot-measured, user target):** ~8 h of active play to REACH Zone 8 (zones 1–5 ~40–60 min each, zones 6–7 ~1.5–2 h), ~10.5 h to beat it. Keep zones short until there is side content (quests, crafting, DNA, trading). Casual players are the baseline: capsules and offline income keep them moving between sessions. Optional grinder content (crafting, plant DNA/combos, trading of limited plants) comes later and must not be needed to progress. **Catch-up idea for when zone 9+ ships:** a cash boost for players who are several zones behind the newest zone.

### 4.7 Pacing targets
- **First 3 minutes:** free Sprout seed → plant → watch it grow (20 s) → collect cash → pluck and eat → first stage.
- **Session 1 (~30 min):** 4–6 pots of Commons/Uncommons, a first Rare, zone 1 cleared.
- **Week 1:** zone 3 cleared, mostly Rares and Epics, possibly a Legendary.
- **Eclipse:** a multi-week goal (it's rare to see in stock *and* expensive).

---

## 5. Core Gameplay Loop

```
 ┌──────────────── Greenhouse ────────────────┐
 │ shop restock (5 min) → buy seed → plant    │
 │ → grow → MUTATION reveal → cash/sec        │
 │ → collect → buy better seeds / expand      │
 └───────┬─────────────────────────▲──────────┘
   pluck & eat a fruit        cash bursts, boosts,
   (equip its moves)          expansion unlocks
 ┌───────▼─────────────────────────┴──────────┐
 │ Combat lane: zone stages → boss → next zone│
 └────────────────────────────────────────────┘
```
- **Check-in loop (every 5 min):** check the restock, buy, plant, collect.
- **Session loop:** push stages with your best fruit, unlock expansions.
- **Long loop:** fill the index (all 15 + mutations), Legendary/Mythic plants, Secret fruits from late-game bosses and events.

---

## 6. Development Priorities

**Launch (MVP):** data and bases · shop with global restock · pots, growth, mutations, cash/sec, collect, offline income · pluck/eat/unequip · index · base combat + **all 15 fruit kits** · **4–5 zones** with bosses (launch scope revised) · Strength/Luck/Speed + greenhouse expansion · login streak + daily quests · announcements · tutorial · mobile controls · game passes and cash packs (see §8).

**Updates after launch:** zones 6+ · Secret fruits (late bosses and server events) · trading (plants) · condensation (fusing duplicate plants) · greenhouse themes · base visiting UI · achievements and titles · limited-time mutations and events.

**Optional:** PvP arena, co-op raids, rebirth.

---

## 7. Studio Project Structure (Phase 1)

```
ReplicatedStorage
└─ Shared
   ├─ Config       (Folder of ModuleScripts: Fruits, Rarities, Mutations, Shop, Economy, Upgrades, GameSettings)
   ├─ Net          (ModuleScript) remote definitions + validators
   ├─ Util         (Folder) Signal, Format, Tables
   └─ Remotes      (Folder, created at runtime)
ServerScriptService
├─ Bootstrap       (Script) starts services in order
├─ Services        (Folder) DataService, BaseService, CashService, ...
└─ Packages        (Folder) ProfileStore (vendored)
ServerStorage
└─ Assets          (Folder) GreenhouseTemplate, CapsulePot, PlaceholderFruits
StarterPlayer/StarterPlayerScripts
├─ ClientBootstrap (LocalScript)
└─ Controllers     (Folder) DataController, HUDController, ...
Workspace
├─ Map             (cleaned map)
└─ Bases           (Folder) 8 base anchor points; greenhouses are built here at runtime
```

---

## 8. Potential Problems and Monetization Rules

**Roblox paid-random-items policy (checked 2026-10-18):** random outcomes bought with Robux directly *or indirectly* (including cash that can be bought with Robux) require all outcomes and odds to be shown before purchase. "Probability modifier" items like **luck boosts** must state their numbers. Players flagged by `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` must not access paid random mechanics, and in Brazil this applies to all under-18 players.

**Our approach:**
- **Cash packs (Robux → cash) are allowed.** But since seeds roll a random mutation, buying seeds with purchased cash counts as an indirect paid random item. So the shop always shows the mutation odds (we're doing that anyway), and **cash packs are hidden for restricted players.**
- **2× Luck pass:** shows exact numbers before purchase, the shop and index show updated odds, and it's hidden and inactive for restricted players.
- **No "restock the shop with Robux" product.** It would be a paid random roll (random stock); if we ever add it, it needs full odds and gating.
- **Game passes at launch:** VIP (cosmetics + Collect All button), 2× Luck, +50% Strength, +25% Speed, +2 Pots, 2× Cash. **Developer products:** cash packs, instant-grow, temporary server luck boost (also a probability modifier, so it shows its numbers).

**Security:** every remote gets a type check, rate limit, and ownership check. Prices, stock, and cash amounts come from the server only. Combat is checked server-side. Any free model gets scanned for scripts (the original map shipped with malware).

**Persistence:** ProfileStore session locking. A failed load kicks the player and never overwrites their data. Receipts are recorded in the profile. Plant UIDs exist for future trading. Force-save after Legendary+ events and purchases.

**Performance:** income is calculated from timestamps (no per-second loops), plant growth visuals run on the client, ≤12 enemies per arena, client-side VFX with a Low VFX setting, StreamingEnabled on.

**Multiplayer:** 8 bases per server, MaxPlayers = 8. Server time sync via `workspace:GetServerTimeNow()` for the restock countdown.

---

## 9. Decisions (answered 2026-10-18)
1. Selling a plant **loses its power**; if it's the equipped plant, the power is removed. The sell menu lists plants at your base.
2. A plant **keeps earning the same cash/sec while its fruit is eaten** (the plant is a bare bush until you unequip).
3. **Offline income** at a reduced rate with an **8-hour base cap**, raised by zone clears and a game pass.
4. **Cash packs** are sold (mostly an early-game boost).
5. Currency name: **Cash ($)**.
6. **Launch scope revised: publish with 4–5 zones**, not 3.
7. Planned later: **plant storage** (store grown plants instead of displaying them). Plants are saved by UID separately from pots so storage drops in cleanly.

## 10. First Milestone: Phase 1 "Foundation"

**Build:**
1. Folder skeleton + Config modules (15 fruits with rarity, cash/sec, price, grow time, stock chance; mutations; rarities).
2. ProfileStore + DataService (load, kick on failure, autosave, release, replicate to the client, version 1).
3. Net module (remotes, validation, rate limits).
4. BaseService: 8 placeholder greenhouses (glass walls, 4 capsule pots + locked pot slots up to 24, owner sign with name and avatar), assigned on join, released on leave, player spawns at their base.
5. CashService (server-only add/spend with reason), starting data ($0 + 1 free Sprout seed).
6. HUD: cash counter (animated), "My Base" button, placeholder menu buttons, mobile-safe layout.

**Done when (I'll test these in Studio playtests):**
- [ ] Join → own greenhouse within 2 s, owner sign shows the player, spawn at the base.
- [ ] Server test grant +$50 → HUD updates; rejoin → still $50.
- [ ] 2-player test: different bases, neither can claim the other's.
- [ ] Leave → base cleared and reusable.
- [ ] Simulated load failure → kicked, data not overwritten.
- [ ] Junk or spammed remote calls → rejected, no errors.
- [ ] Clean output log on join, leave, and shutdown.

**Phase 2 next:** shop + restock, planting, growth, mutation reveal, cash/sec + collect, offline income.
**Phase 3:** pluck/eat/unequip, base combat, first full fruit kit (Sprout).

Note: DataStore testing in Studio needs **Game Settings → Security → Enable Studio Access to API Services**.

---

## 11. Animation & VFX Strategy (proposed 2026-10-18)

**Core idea: what makes a move look cool is mostly VFX, sound, and camera, not the body animation.** A player remembers the black-hole singularity, the screen shake, and the bass drop, not the arm pose. So:

1. **Shared animation library (~15 animations, made once):** punch combo (3 hits), palm thrust, two-hand blast, overhead slam, ground stomp, spin attack, leap/dive, dash, charge-up, channel beam (held), summon (arms raise), throw, block/shield, eat-fruit, victory. Every fruit reuses these, and a "cast" plays the shared animation **plus fruit-specific VFX, sound, hitbox shape, and camera effects**. Built with Roblox's video-to-animation (record yourself, upload a clip under 15 s, clean it up) or the Animation Editor / Moon Animator.
2. **The rarity ladder is the hook.** Spectacle grows with rarity, so players always want the next tier:

   | Rarity | Animations | VFX / presentation |
   |---|---|---|
   | Common | shared only | clean particles, simple projectiles |
   | Uncommon | shared | + trails, impact decals, sound layers |
   | Rare | shared + 1 custom | + mesh VFX (rings, shards), light camera shake |
   | Epic | 2 custom | + screen effects (color correction flashes), terrain effects |
   | Legendary | 3 custom + **custom idle/walk aura while equipped** | + big-area effects, lighting shifts |
   | Mythic | fully custom kit + **mini-cutscene ultimate** (camera cut, sky change: Eclipse turns day to night) | the "OOOO" moment |
   | Secret | same tier as Mythic or above, plus a unique transformation | |

3. **Division of work:**
   - **Me:** the ability framework, all VFX (particles, beams, mesh effects, tweens, camera shake, color correction, lighting), hitboxes, sounds wiring, and rough draft animations generated in Studio by code. I can create KeyframeSequences directly through MCP and preview them; they're good enough as placeholders and simple poses.
   - **The user:** records reference clips for Roblox's **Animation Capture (video → R15 keyframes)** and does final polish for the custom animations. Optionally **commission** the Legendary/Mythic custom animations from a Roblox animator (Talent Hub / Discord), which costs relatively little per animation and saves the most time.
   - **Avoid:** Blender + AI keyframing (slow, needs rig round-trips, poor results for combat timing) and uploading random free-model animation packs (malware/licensing risk).
4. **Order:** build the framework + shared library first, then 3 fruits end-to-end (one Common, one Rare, Eclipse) to lock the look before mass-producing the rest.
