# Genetics: crop strains, livestock lines and genetic engineering

Status: **plan, not built.** Written 2026-12-01 against master `3f17ada1`.
Val asked (2026-12-01) for a plan for "things like GMOs and genetics". This
document does not authorize merging, deployment, live-server work or feature
activation; each phase below is its own PR once Val approves building.

## Goal

Give farming and herding a long arc that runs through every era: Stone Age
farmers keep the seed of their best plants, 18th-century stockmen keep herd
books, Mendel's crosses make breeding a deliberate craft, hybrid seed and the
atomic garden arrive in the 20th century, and a modern gene lab can move one
trait from one living thing into another. The result is a player-made asset,
a **strain** or a **line**, that is worth guarding, trading and carrying to
other lands.

## What master already has (read before building)

| Area | Where | What it does today |
| --- | --- | --- |
| Crops | `code/game/objects/farming.dm` | Seeds are plain stacks (`/obj/item/stack/farming/seeds/<crop>`). A plant has no traits; yield is `stack_amount` or 1, times 1-3 on fed soil, plus the farming skill bonus (`harvest_skill_amount`). Each plant runs its own `spawn(600)` growth chain. Harvest removes the plant. |
| Research effects | `code/modules/research_tree/node_effects.dm` | Advanced Agriculture adds to the harvest bonus; **Crop Breeding** (era 8, book-only) adds a flat 25% more crop and seed; **Soil Science** returns nutrition after harvest. |
| Green Revolution | `code/modules/1713/green_revolution.dm` (#8204) | Pesticide protects a crop from mouse-nest pests for its life; herbicide kills wild growth and **never a sown crop**; synthetic fertilizer; sprayer; crop-duster hopper. |
| Hydroponics | `code/modules/1713/hydroponics.dm` | The tray stores a crop id, never a plant object. |
| Pests | `code/modules/ecology/mouse_nests.dm` | Mice eat ripe crops. There is no crop disease. |
| Horses | `code/modules/1713/horse_breeding.dm` | The only heredity in the game: speed and stamina (20-80); a foal gets the parents' mean plus or minus 5. |
| Livestock | `friendly/farm_animals.dm`, `birds.dm`, `domestication.dm` | Cattle, pigs, goats, sheep breed when a male stands within 1 tile, capped by local crowding; chickens and turkeys hatch eggs. No traits pass on. Wild/tame states exist. |
| Fish pens | `code/modules/1713/fish_pen.dm` | Stocked fish breed when fed; no traits. |
| Lab gear | `forensics.dm` (optical microscope), `stomach_samples.dm` (powered centrifuge), `Chemistry-Machinery.dm` (lab distillery, laboratory dispenser) | Reusable for a gene lab. |
| Diet | `docs/balanced-diet.md` | Four nutrient groups including vitamins. |

Era tiers, as the Crafting Atlas names them: 0 Stone, 1 Bronze, 2 Middle
Ages, 3 Imperial (1713), 4 Industrial (1873), 5 Early Modern (1903), 6 WW2
(1943), 7 Cold War (1969), 8 Modern (2013), 9 Digital (2026).

## Ground rules

- **Players only.** No NPC seed company, stud farm or lab buyer. Improved seed
  and breeding stock reach other players only by being grown, carried, traded
  or stolen. Lands differ, so trade has a reason.
- **No new loops.** Traits are read when something already happens: sowing, a
  growth step the plant already takes, harvest, a birth, milking, shearing,
  butchering. No per-plant or per-animal processing is added, and no scan runs
  unless a plant is already infected (blight, phase 3).
- **No eager globals.** Traits live on the seed stack, plant, tray or animal.
  There is no global strain registry; any lookup table is a proc or a
  `LAZYINITLIST` (skill `civ13-global-init-limit`).
- **Old saves unchanged.** Every new field defaults to "landrace / no traits",
  which reproduces today's behaviour exactly, and the saver omits defaults.
- **Knowledge travels by book.** New research nodes are researched and copied
  like every other node ([land eras](land-eras.md)); nothing is faction-gated.
- **Animals on demand.** Wild land and sea animals stay spawn-on-demand. Traits
  only matter for tame, player-kept animals, which already persist.
- **Art by Fable 5.2.** Every new sprite or UI window is drawn by Fable 5.2 or
  newer and goes through `civ13-art-and-ui`; reuse existing art first.
- **Human genetics stays narrow.** Blood typing already exists. The only human
  addition offered is DNA fingerprinting for investigators (phase 6, optional).
  No human genetic modification, no eugenics, no heritable player traits.

## The model

### Crop strains

A seed stack and the plant grown from it may carry a **strain**: a player name
and four traits, each 0 to 5. A seed with no strain is a **landrace** with all
traits 0 and behaves exactly as today.

| Trait | Effect per point | Read at |
| --- | --- | --- |
| Yield | +8% crop at harvest (+40% at 5), applied before the skill bonus | harvest |
| Vigour | 10% chance per growth step to skip the poor-soil roll (grows as if fed) | growth step |
| Hardiness | less water use (-8% per point) and, at 4+, one extra season the crop will grow in | growth step |
| Resistance | 15% per point that mice pass the ripe crop by; blight resistance (phase 3) | pest bite, blight roll |

Built as plain saved vars on the seed stack, crop and hydroponics tray:
`strain_name`, `strain_named` and `gene_yield`, `gene_vigour`,
`gene_hardiness`, `gene_resistance` (`code/modules/1713/crop_genetics.dm`).
Engineered traits (phase 6) add their own flags.

**Stacks.** Two seed stacks merge only when crop type, strain name and every
trait match. Built on the existing `stack_compatible()` hook (which `merge()`
and `transfer_to()` already check); a split stack copies the strain to the new
half.

**Reading a strain.** Examine follows the crop-diagnostics skill steps: below
1.3 farming you see only the name; at 1.6 a word per trait ("poor", "good",
"excellent"); at 2.2 the numbers. After Mendelian Genetics (phase 3) anyone can
read numbers with a breeder's notebook.

**Naming.** A pen on a seed stack names its strain once (like a book title).
Renaming an already named strain is refused, so a famous strain keeps its name
as it travels.

**Era caps.** Each method can only raise a trait so far:

| Method | Era | Cap per trait |
| --- | --- | --- |
| Seed selection | 0 | 2 |
| Selection with Advanced Agriculture | 4 | 3 |
| Mendelian crosses | 4 | 4 |
| Hybrid seed (F1 only) | 6 | 5 for one generation |
| Mutation breeding | 7 | 5 (random) |
| Genetic engineering / gene editing | 8 / 9 | 5 plus engineered traits |

### Livestock lines

Tame cattle, pigs, goats, sheep, chickens and turkeys gain two traits, 20-80
like the horse's (new animals 35-65): **Productivity** (milk volume, wool per
shearing, eggs per lay, meat at butchering) and **Constitution** (health, and
how far crowding cuts breeding). A newborn gets the mean of its parents plus or
minus 5, exactly the horse rule; the horse code becomes the shared helper. The
sire is the male that triggered the pregnancy, so the dam records his values
when she conceives (no lookup later). Wild-born animals roll fresh values, so a
herd built over generations is genuinely the keeper's work.

## Phases

### Phase 1 - Seed selection (era 0)

- Strain vars on seeds, plants and hydroponics trays; the merge hook; save/load.
- Sowing copies the seed's strain to the plant; harvest gives seed of the same
  strain.
- **Selection:** when a crop is harvested from fed soil (`plant_nutrition >= 80`)
  and watered, the harvester may "keep the best seed": a chance, scaled by
  farming skill, that the saved seed gains +1 in a random trait up to the era
  cap. Starved crops can lose a point (inbreeding drift). The first improved
  harvest of a landrace asks for a strain name (default "<player>'s <crop>").
- Yield, Vigour, Hardiness (water only) and Resistance (mice) wired as above.
- Examine readings by skill. Naming with a pen.
- Tests: offline source test for the merge rule and genes parsing; native probe
  for sow -> harvest inheritance, merge refusal, cap and save round trip.
- No new art: seeds keep their sprites; the strain name goes in the item name.

### Phase 2 - Landraces of the lands (era 0)

- Foraged and wild-grown seeds on each Earth land carry that land's landrace:
  a named strain with one trait at 1 (for example Asian rice with Hardiness,
  Andean potato with Hardiness, Mediterranean olive with Yield). The table is a
  proc keyed on `map.ID`, not a global list.
- This makes crossing between lands worth a trip, and gives sea trade a cargo.
- **Seed library:** the existing fired clay storage jar
  (`stone_age_storage.dm`) already holds seed, so no new jar is added. A
  faction seed vault can follow later if Val wants it.

### Phase 3 - Mendel, crosses and blight (era 4)

- New Agriculture node **Mendelian Genetics** (era 4, after Advanced
  Agriculture). Gives the **breeder's notebook** (paper-based; reads exact
  traits and keeps a strain's lineage) and the **pollinating brush**.
- **Crossing:** use the brush on a flowering (stage 4-6) plant, then on another
  plant of the same crop and a different strain. The second plant's seed is a
  cross: each trait comes from one parent at random (Mendelian), with a small
  chance of +1 on a trait both parents share. The player names the cross.
- **Blight** (needs Val's OK, see questions): a growing crop with Resistance 0-1
  has a tiny chance per growth step of blight. A blighted plant stops growing
  and, on its own next steps, spreads to adjacent plants **of the same strain**
  only; different strains block it. Monoculture is the risk, diversity is the
  cure. Cost: one roll on a step the plant already takes; neighbour checks only
  while infected.
- **Bordeaux mixture** (copper sulphate and lime, 1885): a fungicide jug that
  cures and protects against blight, through the existing farm-chemical spray
  path (`farm_chemical_treat_turf`) and the knapsack sprayer.
- **Herd books** for livestock arrive here too (see phase 4).

### Phase 4 - Livestock lines and herd books (eras 3-6)

- Productivity and Constitution on tame farm animals, inherited at birth,
  wired into milking, shearing, laying, butchering and the crowding check.
- Examine gives a rough read to a skilled herder (as horses do today).
- New node **Stock Breeding** (era 3, 1760s Bakewell): the **herd book**, which
  reads exact values and keeps an animal's sire and dam.
- New node **Artificial Insemination** (era 6, 1940s): collect a **semen
  straw** from a tame male, keep it in a **cold flask** packed with ice (or a
  cool cellar, `cool_cellars.dm`), and use it on a tame female anywhere, including in another
  land. Straws spoil if warm. This lets a famous bull's line travel by ship or
  train without moving the bull.
- Fish pens: stocked fish carry a Growth trait from phase 5 on only.

### Phase 5 - Hybrid seed and the atomic garden (eras 6-7)

- New node **Hybrid Seed** (era 6, 1930s maize): crossing two strains each kept
  pure for three harvests (`strain_purity`) makes **F1 hybrid seed**, when the
  farmer brushing the pollen knows the node: every trait +1 over the better
  parent, up to 5. Seed saved from an F1 crop segregates: each trait falls by 1
  or 2 and the strain is renamed F2. Farmers who
  want the hybrid every year must get fresh seed from whoever keeps the parent
  lines. This is the player seed company, with no NPC involved.
- New node **Mutation Breeding** (era 7, 1950s, after Hybrid Seed and Nuclear
  Power): sow seeds on irradiated ground (plants already take a turf's
  radiation in `New()`) or leave a seed pile beside a radioactive source, such
  as uranium ore out of its lead crate, until it has soaked up a dose (built
  without a separate irradiation box: seed takes radiation like other atoms,
  capped below the dose that burns a crop). When a farmer who knows the node
  harvests the crop, every trait shifts randomly by -2 to +2 and 15% of
  harvests set no seed. Irradiated seed never merges with plain seed.
  Cheap, risky and unpredictable on purpose.
- The existing **Crop Breeding** node keeps its flat 25% bonus unchanged.

### Phase 6 - Genetic engineering and gene editing (eras 8-9)

Built in `code/modules/1713/gene_lab.dm`, with the trait bits in
`code/__defines/crop_genetics.dm` and art in `icons/obj/genetics.dmi`
(`tests/sprites/create_genetics_lab.py`).

- New node **Genetic Engineering** (era 8, after Crop Breeding and Modern
  Medicine). A cabled **gene lab bench** (8 power while it runs) holds up to
  five empty **gene cartridges** (gold). Using a donor on it reads one gene into
  one cartridge (15 seconds at the bench; one donor used):

| Trait | Donor | Effect |
| --- | --- | --- |
| Pest toxin (Bt) | compost (soil bacteria) | mice and blight never take the crop |
| Herbicide tolerance | compost (soil bacteria) | survives broad-spectrum herbicide |
| Drought tolerance | agave or peyote seed | loses water as if bred to hardiness 5 |
| Cold tolerance | seed of a crop that grows in the tundra | one more, colder biome (temperate, then taiga, then tundra) and frost-hardy |
| Vitamin enrichment | carrot or pumpkin seed | each harvest's produce also counts as vegetables in the balanced diet |
| Fast-growing fish | a fresh raw fish | a stocked fish pen breeds two fish a cycle instead of one |

- The **gene gun** fires a loaded cartridge into one seed of a pile (the seed
  is named for its gene, e.g. "common potato Bt") or a fish cartridge into a
  stocked fish pen. The aim is 50% plus up to 40% by farming skill; a miss
  spends the cartridge, never the seed. Traits are bits of `gene_flags`, one
  more field the strain model already copies, compares and saves.
- **Broad-spectrum herbicide** (glyphosate: phosphorus, ammonia and acetic
  acid; jug and sprayer like the #8204 herbicide) kills the wild growth on a
  tile and every sown crop there, except crops with herbicide tolerance.
- **Gene flow:** a crop's own saved seed keeps its genes; the pollinating
  brush carries the pollen parent's genes, each passing to the cross half the
  time. Nothing spreads by wind.
- New node **Gene Editing** (era 9, CRISPR): a seed pile used on the bench (help
  intent) raises one chosen trait of one seed by 1, up to 5, with no donor or
  cartridge.
- **DNA fingerprinting**: the existing DNA analyzer (`forensics.dm`, until now
  map-only) is craftable with Genetic Engineering; it reads used swabs, so a
  blood swab can be matched against a suspect's mouth swab.
- Not built: faction licences for engineered crops (only if asked), and
  engineered livestock eggs.

### Phase 7 - Guides, atlas and roadmap

- Wiki: a Genetics and breeding guide, Farming and Livestock rows, the Crafting
  Atlas entries for new items, Help re-pin if a pinned guide changes.
- Roadmap entry for genetics under farming.
- Each building phase also updates its own wiki rows after merge, per the
  merge rules; this phase is the final pass.

## Performance budget

- Growth step: at most one extra `prob()` and one text-parse cached as numbers
  on the plant at `New()` (genes are parsed once, not every step).
- Harvest, birth, milking, shearing: a few arithmetic operations.
- Blight neighbour checks only on infected plants; infection is rare by design.
- Save size: two short text vars per seed stack and plant, omitted when
  landrace; two numbers per tame animal, omitted at defaults.

## Testing

- Offline source tests: genes text parse and serialise, merge rule, era caps,
  landrace table coverage for every Earth land.
- Native probes on the pinned compiler: sow/harvest inheritance, selection cap,
  cross outcome distribution, F1 segregation, blight spread blocked by a
  different strain, foal-style livestock inheritance, save round trip of seeds,
  plants, trays and animals.
- Atlas regeneration and `agent_preflight.py all --write` per phase.

## Open questions for Val

1. **Blight:** add crop blight (phase 3), so monocultures carry a real risk? It
   is the only part of the plan that can make farming harder than today.
   Recommended: yes, with a very low base chance.
2. **Cold tolerance:** may an engineered crop grow in one biome it cannot grow
   in today (for example wheat in the tundra)? Recommended: yes, one biome
   only, never jungle crops in the tundra.
3. **DNA fingerprinting** for investigators (phase 6): include or leave out?
   Recommended: include, it is small and fits forensics.
4. **Faction GMO rules:** reuse the substance-law record so a faction can ban
   engineered crops? Recommended: later, only if players ask.

