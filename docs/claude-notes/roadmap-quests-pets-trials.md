---
name: roadmap-quests-pets-trials
description: "The user's 2026-10-23 design doc + answers: discovered quests, Elder tutorial + zone boss quests, witch, pet keeper/pets/eggs, trials (fire/cosmic/prism awakenings), dailies, gardening packs, boss seeds"
metadata:
  node_type: memory
  type: project
  originSessionId: 813e76be-00b6-4436-9eca-05b1a244313a
  modified: 2026-10-23T06:38:03.750Z
---

Agreed with the user on 2026-10-23 for [[project-grow-a-fruit]]. Build order: 1) quest rework + tutorial (DONE) 2) zone boss quests (DONE) 3) pet tokens + Pet Keeper + eggs/pets (DONE 2026-10-23; numbers in Config/Pets: eggs 25/90/230/600 tokens, slot 2 = 300 tokens) 4) witch + potion dailies + boss seeds (DONE 2026-10-23: Witch Hazel, W1 Venom quest, perk window, 2 brews/day, potions tick only online) 5) trial system + Fire trial (DONE 2026-10-23: Config/Trials, TrialService instances at X 6000+, keeper Ignis, Fire Imps 8/12/16) 6) Prism trial (DONE 2026-10-24: survive 45s vs Prism Golems, Crystallize T move, Crystal Guard passive, keeper Lumi, Theme "Crystal") 7) Cosmic trial (DONE 2026-10-24: "Trial of Cosmos", 10-planet low-gravity obby, keeper Nova, Gravitational Force passive). All 7 steps done; gardening packs DONE 2026-10-24 (Config/Packs: boss seed 2x, Watering Can/Fertilizer boosters, from daily bonus + ZB quests); daily rewards already scale with the frontier zone.

- **Quests:** never auto-given; players discover them by talking to NPCs. Only exception: Elder Bloom's intro popup that leads to "Getting Started". After that, Elder gives one "beat the zone N boss" quest per zone. Old camp NPCs were removed (user found them boring/identical).
- **NPC chat UI:** Undertale-style but colorful: portrait + NPC lines only (no player responses), short text (players are kids), the same box for ALL NPCs.
- **Dailies:** reset 12am EST, FIXED (no daylight saving). Rewards must still scale (cash scaled to progress; finishing all = a gardening pack whose seed matches the furthest zone).
- **Gardening packs:** rolling-animation packs; contain the zone boss's seed at 2x the boss's normal drop odds, plus placeholder plant boosters (watering can, fertilizer... TBD). Earned from dailies/quests for now; Robux versions later (then: show odds + PolicyService).
- **Boss drops give SEEDS, not fruits.** Boss fruits must be plantable and grow like others (rarer = longer); placeholder plants are OK.
- **Witch** (new NPC in the swamp hut, replaces Old Murk): beat the Zone 3 boss and bring her a Venom fruit. While her quest is active, Venom drops at 30%. Reward: choose a permanent +10% luck OR damage OR health. Then she unlocks witch dailies that reward a random potion stored in the inventory: +50% health / +20% luck / +45% strength, each 30 min.
- **Pet Keeper** (Zone 2): collect 50 pet tokens (= pet coins; not consumed) -> he teaches egg opening + pets. Tokens drop from bosses of zone 2+ (zone 2 about 18–30, scaling up per zone; zone 1 drops none). Eggs cost tokens (I pick the prices). Eggs in zones 2/4/6/8, 6 pets each by rarity (heal, damage, health, luck, money buffs...). The rarest pet per egg fights alongside you if your absorbed fruit's class matches: Z2 Nature, Z4 Brawler, Z6 Kicker, Z8 Mage. 1 pet slot by default, 2nd for tokens, 3rd for Robux. Pets follow you (Pet Sim 99 style), duplicates OK, sell from the pet UI, they scale/theme by zone. Cheap part-built placeholder models for now.
- **Trials:** a portal in a fixed spot against the walls of the zone (with atmospheric decor), usable after beating that zone's boss. Personal (solo) instance themed to the zone. Two areas: a safe start (decor + a themed NPC; accept the quest anytime, "I am ready" needs the right fruit equipped) and the trial area. A special trial-only move/gimmick. Fail = back to the start (exit portal there). Win = back to the start, claim from the NPC; the passive then applies to every fruit of that type you ever absorb. One achievement per trial.
  - Fire (Zone 5, Ember only): 3 waves of many weak melee enemies; in the trial every 3rd hit releases a fire wave. Passive "Fire Wave": every 3rd hit, 25% chance of a burning wave.
  - Prism (Zone 6): slow, huge-damage enemies with clear telegraphs; trial move "Crystallization" = 3 s invulnerability; survive 45 s. Passive: a fatal hit -> 12 s invulnerable (can attack, slower), 2-minute cooldown.
  - Cosmic (Zone 8, intentionally very rare since Cosmic drops at 0.4%): low-gravity planet-jumping obby. Passive "Gravitational Force": at <=10% HP, attackers float 5 s then fall and take damage; 60 s cooldown.

**Why:** the user wants depth and many optional activities without overwhelming casual players ([[future-ideas]], [[design-decisions]]).
**How to apply:** follow this order and these numbers; ask before changing them.
