# Antarctic frontier: meteorite field and polar research station

Status: **built.** Code: `code/modules/1713/antarctic_meteorites.dm`,
`antarctic_meteorite_working.dm`, `antarctic_polar_station.dm`,
`antarctic_programme.dm` and `code/modules/space/long_stays.dm`; probe `tests/antarctic_frontier/probe.dm`. Written 2026-11-29 against master
`9ee35a43`. Val asked (2026-11-29) why players would ever go to Antarctica,
the hardest land to reach, and liked two draws: a meteorite field and a polar
research station. Val added that a research project done there should unlock
the space tech that comes after 2026. This document does not authorize merging,
deployment, live-server work or feature activation.

## Why Antarctica needs a draw

- **Hardest land to reach.** In `tools/world_links/world_links.json` its only
  link is its north edge into the Southern Ocean. From Gaia that is two ocean
  crossings (Atlantic, then Southern), and every other land needs at least two.
  Ocean edges take only a seaworthy ship (mast or engine, two crew) or a plane
  ([world links](world-links.md)).
- **Nothing unique there.** Its one home resource is coal
  (`code/modules/provinces/continent_resources.dm`), which Europe also has at
  the same 2x rate and which is reachable on foot. Its wildlife and plant caps
  are the lowest of any Earth land (`nomads_earth.dm`: 200 and 100).
- **What it does offer.** No rivals, and a cold, sealed, isolated setting that
  real space agencies use as a stand-in for other worlds.

The plan gives Antarctica two things found nowhere else: **meteorites on blue
ice**, useful from the Stone Age on, and **the polar research programme**, the
only route to the space tech after 2026. Both follow the scarcity rule: the
reward is a resource or knowledge you can only get there, never an NPC trade.

## Ground rules

- **Scarcity only.** No NPC buyers, sellers or bounties. Meteorites and their
  metals reach other lands only when players carry or ship them.
- **Location, not faction.** Nothing is gated on a faction. Province control
  ([provinces](provinces.md)) decides who can recruit near the fields, as it
  does for every other rich province.
- **Knowledge still travels by book.** The programme is researched only at an
  Antarctic station. Once it is written into a book, that book can be copied,
  printed, carried or stolen like any other ([land eras](land-eras.md)). The
  trip is hard once per group of players, not once per player.
- **Art.** Every new sprite (blue ice, meteorites, the station's structures,
  the ice-core drill and cores) is drawn by Fable 5.2 or newer, following
  `civ13-art-and-ui`. Reuse existing art where it fits (the weather station,
  hut walls, lab benches).
- **Map changes ship with renders.** Blue-ice fields change the Antarctica map,
  so that PR follows `civ13-map-renders`.

## Part 1: the meteorite field

### Blue ice

Real meteorites are found mostly in Antarctica: ice flowing against mountain
ranges is scoured down to old blue ice, and the stones carried inside it are
left lying on the surface, dark against the ice.

- New turf `/turf/floor/blue_ice` (walkable, slippery like other ice, no
  snow, not diggable), placed only by the Antarctica generator
  (`tests/earth_maps/generate.py`, `blue_ice` in `antarctica.py`) in four
  fields beside the ranges: 1,578 tiles in all.
- The fields lie in ordinary provinces ([provinces](provinces.md)), so the
  side that holds one holds the ice beside its seat.
- Blue ice exists on no other map. A test fails if another map places it.

### Meteorites surface slowly

- At each change of the time of day (`apply_time_of_day_effects`), the map
  makes one try for every 500 tiles of blue ice, each a 25% chance of a
  meteorite on a free blue-ice tile, until 6 per 500 tiles lie on the ice
  (18 on Antarctica). Blue-ice turfs and meteorites keep lazy registers.
- Meteorites are ordinary saved objects, one type per kind. A blizzard drifts
  snow over the ones lying on the ice (they look like a snow drift) until the
  wind or a clear sky shows them again, so a search party picks its weather.
- No meteorites anywhere else. The existing barren-world strikes
  (`space/surface_hazards.dm`) stay a hazard and drop nothing.

### Kinds (placeholder weights)

| Kind | Weight | What it gives |
| --- | --- | --- |
| Stony meteorite | 66 | A naturalist's find, a little nickel-iron grit, a display piece |
| Iron meteorite | 22 | Meteoric iron, nickel, cobalt, and iridium from age 8 |
| Stony-iron (pallasite) | 7 | Meteoric iron plus olivine gems (cut like other gems) |
| Lunar meteorite | 3 | A rare find; analysed as a Moon survey sample |
| Martian meteorite | 2 | A rare find; analysed as a Mars survey sample and for the programme |

Each find is a heavy item (iron ones need two hands or a cart), named by kind
and weight, with its fall noted in the description ("fell long ago" for
nearly all of them).

### What meteorites are good for

- **Stone to Bronze Ages: meteoric iron.** Iron meteorites can be cold-hammered
  on an anvil into a small number of meteoric iron bars without smelting, as
  people did long before the Iron Age. Meteoric iron bars work as iron, so an
  early group that reaches Antarctica by sea gets iron tools ages ahead: 3 to
  6 bars from an iron meteorite, 2 to 3 from a stony-iron one (plus 1 to 3
  peridots).
- **Industrial ages: nickel and cobalt.** Iron meteorites also yield nickel and
  cobalt ore (`alloy_steels.dm`) without the mining roll: 2 to 4 nickel from
  age 4, 1 to 2 cobalt from age 5.
- **Age 8 on: iridium.** A reaction bench dissolves an iron or stony-iron
  meteorite for its iridium (always from iron, half the time from stony-iron),
  4 to 8 nickel ore and 2 to 4 cobalt ore, instead of the bars. Iridium is
  new and found only in meteorites. Its first use is the programme's
  iridium-lined thrust chamber (part 3); other uses stay optional upgrades.
  Code: `code/modules/1713/antarctic_meteorite_working.dm`.
- **Research.** Every kind is a natural-science find
  (`naturalist_finds.dm`). A lunar or Martian meteorite analysed at a mission
  console counts as a survey sample for Planetary Survey, and the Martian one
  is one of the programme's field experiments (part 3).
- **Gems.** Pallasite olivine is a gem only meteorites give, for jewellery
  and trade between players.

## Part 2: the polar research station

### Building one

Code: `code/modules/1713/antarctic_polar_station.dm`.

- **Station.** The polar research station (20 iron, Steam Power) can only be
  built on Antarctica; the build check refuses it anywhere else. It works
  while it stands indoors, a weather station (`weather_instruments.dm`) is
  within 3 tiles, and someone conscious is within 7 tiles. Examining it says
  why it is idle.
- **Ice-core drill.** 25 iron, Electricity, built only on snow or blue ice on
  Antarctica. Turning the winch (30 s) brings up one ice-core item from the
  next 100 m, to 3,000 m where it meets the rock. Each core keeps its depth.

### What the station produces

- **Polar logs.** At each change of the time of day a working station writes
  a polar log on its tile (at most 6 lying there). A log is a natural-science
  record that a research bench uses like a naturalist's notes; one written in
  the southern winter (the polar night) counts double.
- **Ice cores** are natural-science finds.
- **Aurora.** On Antarctica, outdoors on a clear night, the aurora is a
  natural-science sky find.
- **Winter-over.** Someone present for 3 of a station's logs in one winter has
  done a winter-over.

### New field activities (`field_work.dm`)

| Activity | One unit is |
| --- | --- |
| `winter_over` | Present for 3 of a working station's logs in one winter |
| `ice_core` | 100 m of ice core drilled below 1,000 m |
| `meteorite_analysis` | A Martian or lunar meteorite analysed at a mission console |

Like other field work, these counts do not travel between regions.

## Part 3: the polar research programme

### The node

- **Polar Analogue Programme** (`polar_programme`), Industrial branch, era
  tier 9 (Digital Age, 2026), prerequisites Life Support and Local Resources.
  RESEARCH_MODE_ANALYSIS, cost about 650 (a little above Orbital Flight).
- **Big science.** It needs a second scholar in natural science (the usual
  `big_science_nodes` rule, with the usual solo penalty).
- **Only at the station.** The bench must be within reach of a staffed polar
  station on Antarctica. Unlike other big science, there is **no reduced-speed
  fallback without the facility**: elsewhere the bench refuses the subject with
  "This can only be studied at a staffed polar station in Antarctica." This is
  the one deliberate exception to "a solo achiever can still finish", because
  the location is the point.
- **Field experiments** (shares of the node, once per book): one winter-over
  (0.3), five deep ice cores (0.2), one Martian meteorite analysed (0.2).
- It is not an era capstone and does not change the land's era.

As built: era 9 with a tier-7 bench (like the other space subjects), cost
650, prerequisites Life Support and Local Resources. A bench working on it
makes no progress unless a working polar station is within 3 tiles
(`research_facility_required`), and the research window says so.

### What it unlocks: space tech after 2026

The 2026 Digital Age is the last age (`code/__defines/maps.dm`). Mars and the
current space nodes (Sealed Habitats through Local Resources) already open in
2026 and stay as they are. The programme is the gate to a new branch of space
subjects that come after them, all at era tier 9:

| Subject | Prerequisites | What it adds |
| --- | --- | --- |
| Nuclear Thermal Propulsion | Polar Analogue Programme, Nuclear Power | A new rocket section for the planner ([rocket plans](rocket-plans.md)): high efficiency upper stage with an iridium-lined thrust chamber, shortening Mars legs and raising payloads |
| Closed-loop Habitats | Polar Analogue Programme | Habitat modules that recycle air and water with no resupply, for long stays on the barren world ([space settlement roadmap](space-settlement-roadmap.md), phase 6) |
| Long-duration Crews | Polar Analogue Programme | Crew health over long missions: lower cold, isolation and radiation wear for people who did a winter-over |

Nuclear Thermal Propulsion is built: prerequisites the programme and Nuclear
Power, cost 620. It adds the nuclear thermal engine, piece `N` in the rocket
planner: 6 t dry, 330 kN, exhaust speed 8.5 (a vacuum engine is 3.9), no
liftoff thrust, from 2026, costing 40 steel, 10 copper, 20 electronics and 2
iridium at the rocket works. The works refuse a sheet with one unless the
builder knows the subject. Closed-loop Habitats and Long-duration Crews are built too
(`code/modules/space/long_stays.dm`), each era 9 with a tier-7 bench, cost
600, prerequisite the programme:

- **Closed-loop Habitats** unlocks three life support machines made from
  electronics, like the Life Support ones, that need less resupply. The
  Sabatier reactor (30 electronics, 25 power) scrubs CO2 like the oxygen
  reclaimer but returns 90% of it as oxygen instead of half. The swing-bed
  scrubber (25 electronics, 10 power) scrubs like the CO2 scrubber, and its
  sorbent never wears out in orbit, so it takes no cartridges. The
  closed-loop water processor (25 electronics, 10 power) reclaims 0.04 units
  of water per occupant per second into a 400-unit tank, twice the plain
  recycler, and feeds electrolysers and pipes the same way.
- **Long-duration Crews** has no machines. Someone who knows it and has kept
  a polar station through a winter (the `winter_over` field work) takes half
  the dose of a solar flare on open ground, their pressure suit heater
  battery lasts twice as long, and an unheated suit keeps them 10 C warmer
  (40 C above the outside instead of 30). On worlds without book research,
  where field work is not counted, knowing the subject is enough. The plan
  also named isolation wear, but the game has no isolation wear to lower, so
  none was added; a new hardship would need its own decision.

## Phased PRs

1. **Blue ice and meteorites.** Turf, generator fields, rich provinces,
   surfacing step, five kinds, finds, map renders, Fable art (blue ice and
   meteorite sprites). Antarctica needs a fresh world on its next update
   (map change); its live population is the host's call.
2. **Working meteorites.** Cold-hammered meteoric iron, nickel and cobalt yield,
   iridium (new material) and its small uses, pallasite gems, meteorite
   analysis as survey samples.
3. **Polar station.** Station core, staffing, ice-core drill and cores, polar
   logs, aurora find, field activities, facility. Fable art for the core, drill
   and cores.
4. **Polar Analogue Programme and Nuclear Thermal Propulsion.** The node, its
   location gate and experiments, and the first post-2026 subject in the rocket
   planner.
5. **Player guides.** Wiki pages for Antarctica (meteorites, station), the
   Resource Extraction ores table, the Rockets guide, Help re-pin, public
   roadmap.

Each PR carries focused tests: blue ice only on Antarctica, surfacing rate and
caps, kind weights, the station's map refusal, the node's location gate, and
the planner section.

## Open questions (with recommendations)

1. **A new age after 2026, or new subjects in the Digital Age?** Recommended:
   new subjects in the Digital Age. A tenth age touches every age gate and
   "8 means available to the end" rule; the subjects above need none of that.
2. **Should Greenland share the polar station?** Recommended: no. Antarctica is
   the hard trip; Greenland is next to Gaia and already has zinc, lead and gold.
   Greenland may record the aurora.
3. **Meteorite rate.** Recommended: start at the placeholders and watch how
   many lie unclaimed after the first week.
4. **Should iridium be needed for anything outside the new branch?**
   Recommended: no. Its other uses stay optional upgrades so no older recipe
   comes to depend on Antarctica.

## Related

[World links](world-links.md), [provinces](provinces.md),
[land eras](land-eras.md), [rocket plans](rocket-plans.md),
[space settlement roadmap](space-settlement-roadmap.md),
[weather instruments](weather-instruments.md),
[Earth continents](earth-continents.md).
