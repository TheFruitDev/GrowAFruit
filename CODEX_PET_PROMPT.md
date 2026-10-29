# Prompt for Codex: build the remaining 12 pets (v2 style)

Copy everything below the line into Codex. It needs the repo open, especially
`scripts/ClientModules/ClientModules/PetModels.luau` and `scripts/Shared/Shared/Config/Pets.luau`.

---

You are adding 12 pet models to a Roblox game ("Grow a Fruit for Power"). Pets are built from Parts in Luau, not meshes.

## The game and the vibe

**The game:**
- Players grow magical fruit trees in a garden, pick the fruit, and **absorb** a fruit to gain its power: fire, frost, crystal, cosmic and so on.
- They use those powers to fight their way down one long, winding path through 8 themed zones, each with a boss: Verdant Meadows, Sunscorch Desert, Murkmire Swamp, Frostbite Tundra, Ember Peaks, Crystal Caverns, Skyreach Isles, Celestial Expanse.
- Bosses drop pet tokens. Players spend them at egg stands in the zones and get **pets that follow them around** and give small buffs (cash, damage, health, luck).
- The players are mostly kids and teens, so it should read well on phones as well as PCs.

**The vibe:**
- Bright, warm, friendly cartoon, in the spirit of popular Roblox simulators: chunky toy-like shapes, saturated but soft colors, big readable silhouettes.
- The UI is a "garden bed" look (dirt-brown panels with grass trim, round FredokaOne font), and the world is cozy and storybook-like.
- Pets should feel like **collectible little characters**:
  - Common ones are simple and sweet.
  - Rarer ones are cooler, more detailed and a bit magical.
  - Each pet should feel like it belongs to its egg's zone (Crystal = purple gem caves, Cosmic = stars, planets and nebulae).
- Never creepy, gory or realistic. Even "fierce" pets (dragons, hawks) are charming: confident, not scary.
- A good pet makes a player think "I want that one" at a glance, from 20 studs away and as a 100-pixel icon in the egg window.

## File and what's already there

Edit **`scripts/ClientModules/ClientModules/PetModels.luau`** and read the whole file first.

It already has a toolkit and **12 finished pets** in `BUILDERS`:
- Desert Egg: Sandling, CactusCat, DuneHopper, MirageFox, Sunbird, OasisDragon
- Frost Egg: Snowpuff, FrostCat, IceBeetle, PolarPup, AuroraOwl, GlacierDragon

These 12 are your style reference. Match them closely in size, proportions, detail level, part count and code style. Study at least CactusCat, MirageFox, DuneHopper, AuroraOwl and GlacierDragon before you start.

**Toolkit, all inside the file:**

| Helper | What it is |
|---|---|
| `part` | the raw part |
| `box` | a plain block |
| `soft(m, size, cf, color, bevel?, material?)` | a block with chamfered edges, made of 3 overlapping boxes. **Use it for every main body part** (body, head, snout, tail segments). |
| `wedge` | a wedge |
| `triangle(m, w, h, t, at, color, material?)` | an upright triangle standing on `at` |
| `ear(m, w, h, t, at, color, inner)` | a triangle ear with an inner color |
| `legs(m, s, y, xs, zs, size, color, toe?)` | legs with a toe cap and toe lines |
| `cheeks` | rosy cheeks |
| `tint` / `shade` | lighter / darker versions of a color |

**Faces.** Pick the face that fits the pet's personality, and don't give every pet the same face:

| Helper | Use for |
|---|---|
| `eyes` | big puppy eyes with two highlights; only the cutest, sweetest pets |
| `happyEyes` | closed ^ ^ eyes: giggly, content blobs |
| `beadyEyes` | small glossy round eyes: bugs, birds, critters |
| `compoundEyes(m, at, spread, size, color)` | glowing faceted eyes: insects, magical bugs |
| `lidEyes(m, at, spread, size, iris, lid, slant, slit?)` | colored iris and a fur-colored upper lid. `slant > 0` = fierce (dragons, hawks); `slant < 0` = sly or aloof (foxes, cats); `slit = true` = cat or dragon pupils |
| `owlEyes(m, at, spread, size, iris)` | owls |
| `mouth` | a tiny ":3" |
| `openMouth` | happy, with a tongue |
| `smirk` | sly |
| `grin(m, at, width, fangs?)` | confident or fierce; fangs for dragons |
| none | bugs can have mandibles instead of a mouth |

## Your task

Add `BUILDERS` entries for the **12 Crystal Egg and Cosmic Egg pets** below.
- Put them in two new sections, `-- CRYSTAL EGG ---` and `-- COSMIC EGG ---`, after the Frost section and before the generic fallback.
- Signature: `BUILDERS.<PetId> = function(m, s, c, a) ... return body end`.
- `c` is the pet's main color and `a` its accent (both from Config/Pets). Never hard-code those two; extra detail colors via `hex()` are fine.
- Start each builder with a one-line comment describing the pet, like the existing ones.

## Style rules (must follow)

1. **Look:** chunky, cute (or cool), toy-like, readable when tiny, like popular Roblox simulator pets. Low poly but **detailed up close**.
   - Use `soft()` blocks for main shapes and wedges/triangles for ears, spikes, beaks, horns and feathers.
   - Use `SmoothPlastic`. Ball parts only for small round bits (noses, orbs, petals, puffs).
2. **Detail checklist.** Every pet should have most of these:
   - a face that matches its personality (see the Faces table)
   - a belly or chest patch in a tint of the main color
   - inner ear colors
   - toe caps and toe lines on legs (via `legs()` with `toe`)
   - claws on dragons
   - layered feathers on birds (2–3 stacked wedges)
   - segmented tails
   - small extras like stripes, spots, speckles or seams
   - **one standout feature** (listed below) that tells the pet apart at a glance
3. **Part count:** about 35–80 parts (each `soft()` is 3 parts). Rarer pets, later in each list, can be the most detailed.
4. **Size and orientation:**
   - Pets are about 2–3 studs long at scale 1, and **every size and offset is multiplied by `s`**.
   - Front is −Z and up is +Y. The origin is the middle of the body.
   - Return the main body part. `Build()` makes it the PrimaryPart and names it "Body".
5. **Materials:**
   - `Neon` only for small glowing bits (crystal tips, star points, eye highlights).
   - `Glass` only for small pieces, with Transparency around 0.2.
   - Don't add particles or lights: `Build()` adds the Legendary/Mythic glow and sparkles.
6. **No flicker (z-fighting):**
   - Never let two parts of different colors share a face plane: same size on an axis at the same position, so their faces sit flush.
   - Make detail pieces slightly thicker or offset them by 0.02–0.05 × s so they sit just in front of the surface.
7. **Variety:** don't copy-paste. Two pets on the same base (e.g. both cats) must differ in silhouette (ears, tail, pose, proportions) and in face.
8. **Code:**
   - Keep `--!strict`; reuse the toolkit.
   - If you truly need a new helper, add it to the toolkit section with a one-line comment.
   - Don't change existing helpers, the 12 existing pets, or any other file.

## The 12 pets

Id = the BUILDERS key. Colors are main / accent.

**Crystal Egg** (zone 6, purple crystal caves):

| Id | Base | Colors | Standout feature | Face |
|---|---|---|---|---|
| Shardling | blob | D8C2FF / B66BFF | a cluster of 3 crystal shards growing from its back, tips in Neon | happyEyes + openMouth |
| GemCat | cat | B66BFF / FF8AD8 | a faceted gem on its forehead; diamond-shaped (45°-rotated block) tail tip | eyes (cute) + mouth + cheeks |
| PrismMoth | bug | 9FF3FF / B66BFF | 4 thin wings angled up, each a different pastel rainbow tint, fuzzy collar | compoundEyes, feathery antennae, no mouth |
| GeodeFox | cat | 8C5CFF / FFC21A | a grey rocky back shell cracked open to show accent-colored crystals inside; big fox tail in steps | lidEyes sly (slant −0.12) + smirk |
| CrystalHawk | bird | C9A6FF / 9FF3FF | wings of 2–3 stacked crystal slabs; pointed crest | lidEyes fierce (slant 0.3), hooked beak |
| AmethystDragon | dragon | 8C5CFF / FF8AD8 | crystal spikes along the spine (triangles, biggest in the middle); small wings; claws | lidEyes fierce + slit + grin with fangs |

**Cosmic Egg** (zone 8, space and stars):

| Id | Base | Colors | Standout feature | Face |
|---|---|---|---|---|
| Stardust | blob | 4A3A80 / FFE066 | a tilted thin orbit ring around it carrying 2 tiny star blocks; speckled star dots on the body | happyEyes + openMouth |
| CometCat | cat | 2E2A40 / FF8AD8 | a long tail ending in a glowing comet head with a fading 3-block trail | lidEyes aloof + slit (slant −0.08) |
| MoonMite | bug | C9CED6 / 8C5CFF | a crescent-moon back shell built from blocks and wedges, with crater dots | beadyEyes, mandibles |
| NebulaFox | cat | 6B3FA0 / 3FC8E8 | swirly two-tone fur bands (alternating main/accent stripes); star-tipped ears | lidEyes sly + smirk |
| StarPhoenix | bird | FF8AD8 / FFE066 | a fan of 5 tail feathers in a sunburst shape; small flame crest | beadyEyes + cheeks |
| VoidDragon | dragon | 1E1430 / FF8AD8 | dark body with glowing accent eye rims and belly line; small horns; a mini black-hole orb (dark ball with a Neon ring) floating above its head | lidEyes fierce + slit + grin with fangs |

## Checks before you finish

- `PetModels.HasCustom(id)` returns true for all 24 pet ids in `Config/Pets.luau` (ids are the names with spaces removed).
- Every builder runs without errors at `s` = 0.8, 1, 1.3 and 1.5, and returns a body part that's a child of `m`.
- Pets face −Z: the face is on the −Z side.
- No two different-colored parts sit flush on a shared face.
- No other file and none of the existing 12 pets changed.
