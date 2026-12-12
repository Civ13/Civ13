# Rock storeys

Rock storeys are the rock under a land, dug storey by storey with no z-level
(`code/modules/multiz/storey_rock.dm`). They are phase 1 of the plan to replace
the cave levels with underground storeys. Until the later phases are built and
the caves are migrated, the cave z-levels and their tunnels stay as they are.

## Depth

| Storeys | What is there | Ores as on |
| --- | --- | --- |
| -1, -2 | Earth: cellars, dug with a shovel (`storey_cellars.dm`) | - |
| -3 to -8 | Rock | underground depth 1 |
| -9 to -16 | Rock | depth 2 |
| -17 to -24 | Rock | depth 3 |
| -25 and deeper | Rock | depth 4 |

The deepest storey is the last one `storey_hide_level` can draw (33 down).
`ROCK_STOREY_TOP` (`code/__defines/turfs.dm`) is the first rock storey.

## Rock only where it is needed

Undug rock has no object. A rock face (`/obj/structure/rock_face`) is made on an
undug tile beside a dug one, on that storey, when the dug tile opens. What the
face holds is rolled then from the land's underground seed for its tile and
storey (`rock_face_vein_at`), against the same chances a pickaxe finds in cave
rock (`mining_proc`), with era gates, continent rates and the depth's ore
factors. The same rock always holds the same vein, and a dug tile never fills
in again. A face at the map's edge is bedrock.

A face is a fitting of its storey (`storey_fittings.dm`): drawn and solid only
there and never opaque. Someone on a rock storey sees their gallery and its
faces; every tile past them is blanked for them alone
(`loft_walls_hidden_turfs`).

## Digging

- **Steps into the rock:** from a cellar floor at -2, or any gallery floor, use
  a pickaxe in hand and pick Cut. The steps go toward the way you face and open
  the rock one storey down. A shovel's cellar steps stop at the rock.
- **Breaking a face:** hit it with a pickaxe. It gives stone, its ore if it has
  a vein (which counts as mining field work), becomes gallery floor, and new
  faces appear past it.
- Rock is dug under anything except water or lava on the surface tile, a tunnel
  shaft to the levels below, a ship, or the map's edge.

## Deep shaft

In the deepest rock, storey -25 and deeper (depth band 4), a miner can sink the
head of a deep shaft (`code/modules/persistence/mine_heads.dm`) when the land's
group runs mines (`shard_group.mines`). Use a pickaxe in hand on a gallery
floor there and pick **Mine head** instead of **Cut steps**; a shovel's Dig >
Tunnel offers it too while the land still has cave levels.

- **Site:** a gallery floor with no tunnel down, no standing water and nothing
  built on that storey, at least 30 tiles from any other deep head (spacing
  goes by depth, so a pit head on the ground over it does not count).
- **Cost:** 10 wood planks in hand and a minute's dig, as on a cave level.
- **The head** is a fitting of its storey: drawn and reached only there, and it
  keeps its storey through a save.
- **The mine:** the head counts as depth 4, so the shaft's floors are depths 5
  to 8, the same mine world a deep shaft dug on a cave level leads to. The
  coordinator's records are unchanged (`x`, `y`, `depth`).
- **Coming back:** a miner coming up the shaft, a drift dug from it, or a trip
  down that was turned back comes out on the gallery by the head, on the same
  storey. With no gallery floor free near it, they come out on the ground over
  it. If the head is gone, the mine's record (its place and depth 4) finds the
  nearest gallery of band 4 there.
- No pit mine is dug from a cellar or gallery; pits stay on the open ground.

The old deep shaft from the land's lowest cave level keeps working until the
levels are migrated.

Test: `python3 tests/storey_mine_shaft/run.py --byond-bin <BYOND bin>`.

## Cost

Rock floors never move, so they are filed by 16x16 map cell
(`rock_floor_cells`) rather than on the world's list of loft pieces. One
marker datum stands for all of them on that list, so checks that ask whether
the world has storeys still see them. Route planning looks them up by cell
(`rock_floor_near`).

## Dark and light

A rock storey shares its tiles' lighting with the land over it. Someone on one
gets their own dark instead (`code/modules/multiz/storey_rock_sight.dm`): a
black picture on every tile of their view, only for their client, drawn over
the land's roofs.

- Rock (not dug, not a face, not their own tile) is solid black.
- The gallery and its faces are lit only by lights on that storey: a lamp on
  its floor, a fitting built there, a torch carried by someone there. A light
  does not shine through rock, and nothing on the land or in a cellar lights
  the rock. With no light a gallery is near black; one's own tile stays just
  visible.
- Roofs over the gallery and the weather are hidden from them, and come back
  when they climb out.
- A lamp in the rock lights at its full range (a lamp in a cellar or
  crawlspace is still cut down, as before).

## Ground temperature

Weather never reaches a storey under the ground, and the earth holds its
temperature (`code/modules/1713/cool_cellars.dm`, `get_temp` in weather.dm):

- Storey -1 sits near the land's average annual air temperature and still
  feels 15% of the surface's swing.
- Storeys -2 to -5 (about 3 to 15 m) hold the land's average annual air
  temperature (`climate_annual_mean`), day and night, in every season.
- Below -5 the rock warms by half a degree per storey (-33 is 14 degrees warmer).
- A fire or heater in the room still warms it, and food keeps as in a cellar.
- A ship's bilge is below its deck, not under the ground, so it is not counted.
- Cave z-levels keep the old fixed cellar temperature until they are migrated.

## Natural caverns

Some rock is hollow (`code/modules/multiz/storey_rock_caverns.dm`). Each tile
of each rock storey is a cavern tile or not by the land's seed
(`rock_cavern_cell`: noise above 0.8 with a ragged edge), so the same rock
always holds the same caverns and nothing exists until it is reached.

- When digging opens a tile beside a cavern tile, the cavern opens whole
  (`rock_cavern_open`, a flood fill): cave floors are laid and rock faces close
  it in. One break-in opens at most 200 tiles; the rest of a bigger cavern waits
  behind faces and opens when someone breaks through again. The miner is told
  "The rock gives way into a natural cavern!".
- Some cavern tiles hold an underground pool (a puddle-type water source that
  fills containers, refills 25 units a minute, and should be boiled).
- In the deepest rock (depth 4, storey -25 and down) some hold molten rock:
  dense, unbreakable, and it lights the cavern.
- A map can turn caverns off with `rock_caverns = FALSE` on its metadata.

## Flooded passages

`storey_rock_floods.dm`. Part of some caverns is under water: the cavern tiles
where the seeded flood noise (`rock_flood_cell`, `rockflood[storey]`) is above
0.62. Before anyone breaks in, a rock face beside unopened flooded rock or
standing water says on examine that water weeps from its cracks.

- When the cavern opens, each flooded tile gets standing water
  (`/obj/structure/cave_floodwater`, a storey fitting) instead of a pool. All
  tiles opened in one break-in are one passage (`passage` id) and stand at one
  level, seeded from 0.6 to 1 of the ceiling (400 units fill a tile).
- The water is bounded: it never spreads into the galleries and never refills.
  `storey_water_share` reads it, so wading and choking work as on any storey.
- No one swings a pick while standing knee-deep or deeper, so the faces round
  a flooded passage stay shut until it is drained.
- Draining: once a minute (`rock_flood_minute`, a timer that runs only while a
  passage exists) every cellar pump fitted on a rock storey with passage water
  within its reach lifts water out, split across the passages it reaches: a
  hand pump 300 units while its lever is worked, a steam pump 1200 while it has
  fuel (burning a minute of it), a sump pump 600 on power or battery. A bucket
  bails a container's worth at a time. The level falls evenly across the
  passage; tiles below 1 unit are dry and removed.

## Gas in the rock

`storey_rock_gas.dm`. Some rock holds natural gas (`rock_gas_cell`): seeded
pockets (noise `rockgas[storey]` above 0.86 in depth band 1, 0.8 deeper) and
a gas cap in the rock two or three storeys over a live land oil field's
reservoir (about a third of it, by jitter).

- Sign: examining a face over a pocket says gas hisses from its cracks.
- Breaking any face calls `rock_gas_release`: a pocket always lets firedamp
  out over the open gallery within 2 tiles; other rock lets damp out like the
  cave levels (3% firedamp, 8% at a coal seam, 2% blackdamp, from the Early
  Modern age). A mine fan fitted on that storey within reach stops it.
- Damps (`mine_damp.dm`) now carry a `storey`: they only choke, sense flames,
  show to safety lamps and canaries, and are swept by fans on their own storey.
- Firedamp set off on a rock storey does not explode the tile: `rock_gas_blast`
  burns (up to 36) and knocks down everyone within 3 tiles on that storey.

## Tapping gas

`natural_gas_wells.dm`. Gas pockets are tapped from the land with the oil
derrick or rotary rig (`oil_drilling.dm`).

- `bore_aim`: with no oil field within the rig's reach, the bore aims for the
  shallowest pocket under it (`rock_gas_depth_at(T, reach)`, storeys -3 down).
- `finish_bore` calls `strike_gas` when no oil was reached. It leaves a
  `gas_wellhead`, or says the cuttings smell of gas when a pocket lies deeper
  than the rig reaches (down to 33), or gives no strike when a gas wellhead
  within 8 tiles already drains the pocket.
- The gas wellhead is gas works: each pipe step it fills its store with
  `methane` (natural gas) from a saved `reserve` (20000-40000 units plus 1000
  per storey of depth, from the land's seed). Flow is 3 units at full
  pressure, falling with the reserve to 1. Gasbags, hoses and pipes take it,
  since `methane` is now one of the `stored_gases`.
- A cable-tool derrick's strike blows out for a minute, losing 2000 units, and
  burns the tiles round the bore if a flame is within 2 tiles. A rotary rig's
  casing holds it.
- Gas lamps burn natural gas as well as town gas (`gas_lamp_fuel`), and a
  helium separator works beside a gas wellhead with gas left.

## Strata beds

`storey_rock_strata.dm`. Under every 48-tile patch of land the seed lays a
column of beds (`rock_strata_column`, cached), indexed by storeys down:

- sedimentary beds from storey -3: clay (only in the top three rock storeys),
  sandstone, limestone and shale, 2-6 storeys each, never the same bed twice
  in a row; marble may follow limestone in the three storeys above the
  basement;
- a crystalline basement from 12-28 storeys down: granite, or basalt where the
  patch lies over hot ground (`geothermal_heat_at` >= 2).

A face's bed (`rock_strata_at`) names and tints it, scales its mining time
(clay 0.6 to granite 1.5), sets the stone it breaks into (clay, sandstone,
marble or quarried stone) and scales its vein weights before the roll
(`rock_strata_vein_factors`: shale coal x3, limestone lead and zinc x1.5,
granite metals x1.5 and no coal, rock salt only in sedimentary beds, obsidian
only in basalt). The seismic survey report logs the beds under the user
(`rock_strata_log`); the prospector's report names the first bed.

## Props and roof falls

`storey_rock_props.dm`. Clay, shale and sandstone beds need propping; the
hard beds (limestone, marble, granite, basalt) stand unpropped.

- `rock_gallery_held(T, storey)`: held when the bed is hard, a mine support or
  stone pillar fitted on that storey stands within 2 tiles, or at least 5 of
  the 8 tiles round it are still undug (a tunnel).
- `rock_face_mine` rolls `rock_roof_fall` on every unheld tile it opens (not
  on a cavern break-in or on fallen rock): clay 40%, shale 25%, sandstone
  15%. A fall hurts and knocks down everyone within a tile on that storey
  (9-21 brute, Weaken 12) and, unless someone stands on the tile, fills it
  back in (`rock_storey_fill`) with a `rubble` face: "fallen rock", no vein,
  breaks in 0.3 of the time. The stone and ore broken out land at the miner's
  feet.
- Soft-bed faces warn on examine (`rock_roof_warning`).

## Subsidence of the land above

`storey_rock_subsidence.dm`. A wide unpropped working in a soft bed close
under the surface (storeys -3 to -5) lets the land over it settle.

- A gallery tile is a wide working when its bed is soft, no mine support or
  stone pillar on that storey stands within 2 tiles, and at least 7 of the 9
  tiles round it (itself included) are dug: a hall, not a tunnel or a
  two-wide drift (`rock_subsidence_wide`).
- Each time a face breaks and the roof holds (no roof fall, no cavern
  break-in, not fallen rock), `rock_subsidence_roll` takes the widest such
  tile round it (`rock_subsidence_spot`) and moves the land over it one stage
  with a chance of 30% at storey -3, 20% at -4 and 10% at -5
  (`rock_subsidence_chance`). Miners there are told grit sifts down.
- The first stage cracks the ground (`/obj/structure/land_subsidence`, stage
  1): a warning only. The next sinks it into a shallow hollow (stage 2).
- Where something is built on the land (a built wall, a wall or floor cover, a
  roof, or a house storey; `rock_subsidence_building`) the building takes the
  settling instead: covers lose 40% of their strength, a built wall takes 40%
  of its material's integrity, and roofs and storeys round it are checked
  again (`rock_subsidence_strike`). A part that breaks lets what it held come
  down through the collapse queue (`building_collapse.dm`).
- Only buildings collapse: the ground never opens into the workings, a
  natural rock wall takes nothing, and the gallery stays as dug.
- Examining the mark says whether wide workings under it are still unpropped
  (`rock_subsidence_active`). Once they are held, a shovel levels it in 5
  seconds. The mark is saved; its look follows its stage after a load.

Test: `python3 tests/storey_subsidence/run.py --byond-bin <BYOND bin>`.

## Cave life

`storey_cave_life.dm`. `rock_cavern_lay` calls `cave_life_lay` on each dry
cavern floor tile (not pools, lava or flooded tiles). By the land's seed
(`rock_cavern_jitter`), 3% get a guano heap and 4% a clump of cave mushrooms,
both storey fittings.

- Guano heap: a shovel (5 s) digs 3-5 bat guano (a dung stack, fertilizer 40)
  and 1-2 saltpeter ore; it holds 3 digs.
- Cave mushrooms: picked by hand for one bunch of mushrooms; 2 pickings.
- Underground pools: a rod or net (not a trawl) fishes for 10 s, a 60% bite
  for a raw blind cave fish; 3 fish a pool.
- Each comes back one unit an hour (`cave_life_regrown`), worked out on use.
  The stamps are var/tmp, so a restart refills them.

## Cave animals

`storey_cave_fauna.dm`. Bats (`/mob/living/simple_animal/blackbat/cave`) roost
in every cavern; cave bears (`.../bear/boar/brown/cave`) den in some caverns of
depth band 1 (storey -3 to -8), the same caverns every time (seeded by cell
and storey). They follow the on-demand rule for costly animals:

- Each ecology cycle `/datum/on_demand_population/cave_fauna` tops up to 5
  animals around each player standing on a cavern floor, on a free cavern
  floor of that player's storey 3 to 14 tiles away, at most 60 on the map.
- An animal with no living player on its storey within 32 tiles is removed.
- They are boarded onto the cavern floor (`npc_loft_board`) and hidden from
  the surface at once, never saved (`should_save = FALSE`, `cave_fauna` tmp),
  and not counted as surface wildlife (`ecology_wild_animal`).

Every simple animal can now walk storeys (`storey_npcs.dm`): it takes stairs
and steps but not ladders or hatches, its wandering stays on its floor, it
follows a target up or down the stairs, and it only picks targets on its own
storey. Sub-tile movement is off while it is on a storey.

## Benchmark against cave levels (phase 3)

`python3 tests/storey_benchmark/run.py --byond-bin <BYOND bin>` (Linux,
developer evidence, not CI) digs seeded galleries and chambers on a Gaia-sized
map (500 x 350), most of them shallow, plus one base dug 18 storeys deep under
one place, and measures at 10k, 50k and 150k dug tiles. Then it adds one cave
z-level with its lighting. Receipt of 2026-12-10: `receipt-2026-12-10.json`.

| | 10k tiles | 50k | 150k | One cave level |
| --- | --- | --- | --- | --- |
| Memory (live objects) | ~10 MB | ~38 MB | ~104 MB | up to 101 MB (13 level + 88 lighting) |
| Objects (floors + faces) | 17k | 87k | 257k | 176k lighting corners |
| Save estimate | ~12 MB | ~59 MB | ~176 MB | not measured |
| Digging time, all so far | 5.6 s | 28 s | 89 s | 20 s to build (4.5 + 15.4) |
| Sight refresh, torch + lamp | 7.4 ms | 8.9 ms | 10.4 ms | none in DM |
| Route check / loft_at | 0.006 / 0.011 ms | 0.018 / 0.011 | 0.020 / 0.011 | - |

- Tile counts include the deep base (1,458 tiles). Memory is the RSS rise from
  before any digging, spread over every object made, with the faces dug away
  (the probe runs no collector) taken out.
- The cave level is lit as startup lights it (corners, overlays, then the
  corners go active). The probe's level is open floor everywhere, so this is
  the most a level costs: unformed rock gets no corners. Live Gaia has four
  levels under the surface since the upper levels were dropped (maxz 5); a
  land that has not dug deeper has fewer, as deeper levels are made the first
  time someone digs into them.
- The save estimate writes the fields `get_saved_vars` picks to a native
  savefile (about 640 bytes a floor, 760 a face): not the save format.
- Sight refresh is blanks (1.5 ms) + lights in reach (4.3 ms) + dark (4.6 ms)
  at 150k. It runs on every step someone takes on a rock storey and partly
  every second standing still. `rock_sight_lights` walks `range(16)`, which
  holds every storey's floors and faces, so it grows with digging.
- Gate result (first run): memory, routes and per-tile loops pass; sight did
  not, at about 40 ms of server time a second for a person walking in the rock.

### Phase 3b: faster sight

`code/modules/multiz/storey_rock_index.dm` keeps, per turf, a bit per rock
storey for dug and one for a face (`rock_dug`, `rock_face_here`; view loops
read the bits straight off the turf with `rock_index_hi` / `rock_index_mask`),
files light sources by 16-tile cell as the lighting system checks them
(`rock_light_file`), and keeps a sight epoch per cell (`rock_sight_bump`), so a
dig redraws only the people near it instead of everyone on any storey. Receipt:
`receipt-2026-12-10-3b.json`.

| Per step in the rock, 150k tiles | Before | After |
| --- | --- | --- |
| Blanks (`loft_walls_hidden_turfs`) | 1.5 ms | 0.14 ms |
| Lights in reach (a carried torch and a floor lamp, both found) | 4.3 ms | 0.034 ms |
| Dark, torch + lamp | 4.6 ms | 1.8 ms |
| Total | 10.4 ms | ~2.0 ms, flat from 10k to 150k |

What is left is the straight-line check from the viewer and each light to each
open tile. A person walking four steps a second now costs about 8 ms of server
time a second (under 1% of a core), and the cost no longer grows with digging.
Memory and the save are unchanged by 3b.

### Rock faces left out of the save

A rock face is rolled from the seed, so the save leaves it out
(`should_save = FALSE`). After the world loads, `restore_rock_faces_after_load`
(`code/modules/persistence/functions.dm`) calls `rock_faces_restore_all`, which
runs `rock_faces_around` round every dug rock floor and every cellar dug into a
rock storey, with caverns held shut as 5a's migration does. It runs after
`load_map_metadata`, because the veins depend on the era (`map.ordinal_age`)
and the levels load before it comes back.

- Kept in the save: fallen rock (`rubble`, set by `rock_storey_fill`) and any
  face whose vein or bedrock is not what the seed rolls now
  (`rock_face_kept`). A face has no damage or mining progress of its own: a
  pick takes it in one go, so there is nothing else to keep.
- Older saves hold every face. They still load: each face comes back once, and
  after the load the ones the seed makes again stop being saved
  (`rock_faces_loaded`), so the next save is small.
- A face that was rolled in one era but never dug rolls again in the next: a
  wall that held no ore in the stone age can show iron after the bronze age
  starts. Rock holds what the land rolls when it is made; this is the same
  rule as a newly dug tile.
- Size, from the save probe's 91-face fixture: about 1.34 KB a face less. A
  vein face's ore-streak overlay used to carry the whole `icons/obj/mining.dmi`
  (45 KB) into the save, so `overlays` is no longer saved for a face either
  (`rock_face_look` draws it again). That fixture's old-style save was 1.9 MB.

Test: `python3 tests/storey_rock_save/run.py --byond-bin <BYOND bin>` saves a
dug world, wipes it and loads it with the era set back, then does the same
with an old-style save that holds every face.

## Ocean depths

`code/modules/multiz/storey_sea_columns.dm` (phase 2b, slice 1). Under deep
water every storey from -1 down to the tile's seabed storey is open water; the
seabed storey is the bottom and the rock storeys go on below it. Nothing is
laid: `sea_seabed_storey(T)` works the bottom out when first asked and keeps it
on the turf (`sea_seabed_cache`, runtime only).

- Deep salt water goes by 4-way distance to the nearest tile that is not deep
  water (ice counts as water, so freezing never moves the bottom), on the same
  rings as the sea layer's zones (`SEA_ZONE_*_MAX`): shelf -2 to -4,
  open water -5 to -12, the deep -13 to -24, the abyss -25 to -33 (bottoming out
  48 tiles from land). The land's seeded noise moves the bottom up to 2 storeys
  either way for banks, seamounts and trenches; never shallower than -2.
- Deep lakes and rivers go down 1 to 3 storeys.
- `sea_storey_is_water(T, storey)` and `sea_zone_for_storey(seabed)` answer for
  the later slices (divers, submarines, seabed works).
- Rock under deep water can now be dug below its bottom; the water storeys
  refuse ("Breaking through would let it in"), and a face holding the water back
  weeps on examine. Rock under shallow water still refuses. A storey with a
  gallery dug in it is never water, and a miner in a gallery under deep water is
  dry (`handle_drowning` skips swimming on earth-bound floors).

### Divers on the water storeys

`code/modules/multiz/storey_sea_diving.dm` (slice 2), on maps without a sea
layer (`sea_storey_diving_on`: `map.storey_diving` and no open sea layer;
Gaia's closes when it migrates, below).

- Dive (verb or HUD down) from deep water takes a swimmer one storey down at a
  time; Swim Up (HUD up) one storey up; Surface all the way.
- The water is a storey floor (`/obj/structure/loft/sea_water`, `seabed` at the
  bottom) laid only under a diver and on the tile they swim to
  (`sea_storey_piece`, hooked in `loft_step`), taken up 30 s after it is empty,
  never saved (`should_save = FALSE`). Sight through the water is `peek_sight`:
  5 tiles to -2, 3 to -6, 2 deeper. Rock sight stays for earth-bound floors only.
- Breath, scuba, diving bells and sealed suits reuse the sea-layer code
  (`free_diving`, `swim_to_surface`, `handle_drowning`); the zone is the diver's
  own storey (`sea_zone_for_storey`), so free divers reach -4 (shelf) or -12
  with skill 200, scuba or a bell, and only sealed suits go deeper, wearing past
  their rating. Nothing to breathe and the water's cold come from the deep-water
  turf's `outside_air_breathable` / `outside_ambient_c` for a diver on it.
- Things let go of under the water sink to the bottom storey.

### Submarines on the water storeys

`code/modules/naval/hull_sea_storeys.dm` (slice 3a), on the same maps. A
commissioned hull built to dive (`hull_diving.dm`: diving station, ballast,
sealed compartments) dives down the water storeys and stays on her level.

- `dive()` takes her to periscope depth (`dive_storey` -1) from deep water clear
  of shallows and ice. The diving station's keys (`dive_controls`) are then
  Deeper, Rise and Surface; she goes no deeper than her rating, and her lowest
  deck keeps off the bottom of every tile under her.
- Everything on her decks is marked aboard (`aloft_in`, the carrier code of
  `aircraft_surface_flight.dm`) and stands on `SEA_DIVED_STOREY`, apart from
  swimmers, divers and surface ships. It is drawn at her storey's hide level,
  so the surface does not see her and her crew see each other.
- She makes way on her motors under ice; ice, canal and ice-breaking checks are
  skipped. A swimmer or ship over her path, or a diver at her depth, is in her
  way, and nobody swims onto the water over her deck (`sea_dived_blocks` in deep
  water's `CanPass`). Her crew walk her decks; the step off is refused.
- `hull_depth_underwater` / `hull_depth_zone` count her deck, so breathing,
  compartment air, wet engines and cold use her storey's zone.
- Flooded past 80% she settles onto the shallowest bottom under her; pumped
  below 40% she holds her trim again. Ice over her stops her surfacing.
- She saves `dive_storey` with her ledger; what is on her decks goes back aboard
  after load.

- The personal submersible (`code/modules/naval/submersible_storeys.dm`,
  slice 3b) dives a storey down as a fitting of that storey (`storey_fitting`,
  saved): Deeper and Rise a storey at a time (verbs and DIVE keys), Surface
  where the water over it is open or holed through the ice. Its rating and the
  bottom stop it; a dived submarine's hull on its storey is in its way. Its
  crew see its storey (`sea_container_see_level`). It docks in a dived
  submarine's bay at her storey, rides aboard her and launches back onto her
  storey; its sonar runs along its storey (`sonar_clear_run`).

- Frame-built Scout and Explorer submarines
  (`code/modules/1713/machinery/modular_vehicles/ships/submarine_storeys.dm`,
  slice 3b) dive to periscope depth on their level (`dive_storey`, saved).
  The ballast station adds Deeper and Rise. Her frames and everything on them
  are marked aboard her (the axis is now an aloft carrier), hidden at her
  storey, and her crew walk her frames (`aloft_step`). Under way she moves apart
  (`moves_apart`): nothing on the tiles under her is hit, crushed or carried, and
  ice is nothing to her. Her sonar, depth zone and hull air read her storey.
  Her lock-out hatch (slice 3c) opens onto open water beside her at her
  storey: a sealed diver locks out into it and back in from it, and her crew
  can make a free ascent from shelf or open-water depth where the water over
  the hatch is open (`storey_lockout_exit`, `storey_lock_out`,
  `storey_lock_in`, `storey_escape_refusal` in `submarine_storeys.dm`).
  A sealed diver also locks out through a torpedo tube into the water ahead
  of her bow at her storey, and back in (`tube_storey_exit`,
  `tube_storey_lock_out`, `tube_storey_lock_in` in `torpedo_storeys.dm`).

- Torpedoes and anti-submarine gear (`code/modules/naval/torpedo_storeys.dm`,
  slice 3c). A torpedo fired from a frame-built submarine dived deeper than
  periscope depth runs at her storey (`run_storey`, hidden there). It strikes
  only a hull lying at that storey (`torpedo_craft_on`), and its burst stays
  under the water. One fired from periscope depth or the surface runs just
  under the surface and passes over a submarine deeper than periscope depth.
  A depth charge can go over the side above a dived submarine. It bursts down
  the water column against every frame-built boat or built hull dived within
  reach on its level (`depth_charge_storey_burst`), and nothing on the surface
  is caught in it. A hydrophone hears submarines dived on its own level
  (`hydrophone_storey_lines`).

- The moon pool (`code/modules/naval/hull_moon_pool.dm`, draught part `MP`,
  steel 30, Sealed Habitats) is an open well in a built hull's lowest deck. As
  on real ships it is open to the sea, so it works only while she is afloat and
  not dived, and a hull fitted with one cannot dive (`moon_pool_refusal`, from
  `dive_refusal`); a dived submarine uses a submersible bay. On the surface it
  opens onto the water storey under her lowest deck (`pool_storey`): a personal
  submersible docks up into it from that storey and launches down out of it,
  someone aboard drops through it into the water, and a diver under it climbs
  back in. On the sea layer it works as a submersible bay while she is afloat.

Probe: `tests/naval_carrier/sea_storey_dive_probe.dm`.

### Seabed lines on the water storeys

Slice 4a (`code/modules/multiz/storey_sea_works.dm`) puts the works that the
sea layer keeps one level down on the bottom storey of each tile
(`sea_seabed_storey`):

- What lies in the water storeys under a ship is not her cargo
  (`storey_in_open_water`, from `craft_cargo`): divers, the water pieces,
  things on the bottom and cable laid there stay put as she sails over them.
  Only what stands on her own decks rides along.
- Bare cable in the water shorts out (`cable_shorted`, used by `conducts`, the
  cable's examine text and the landing station's survey). A diver lays cable
  only on the bottom (`sea_storey_cable_refusal`). Cables on the bottom of
  neighbouring tiles meet even where the bottom drops a storey between them
  (`seabed_storeys_meet`, from `same_wiring_domain` and
  `cable_loose_end_toward`).
- A subsea cable laid on the surface of deep water feeds the subsea cable on
  the bottom of the same tile (`feed_tile`, `sea_storey_feed_pair`).
- The cable drum pays its run out onto the bottom storey under her
  (`seabed_below`, `lay_storey`, `seabed_cell`). A dropped anchor or a dragged
  trawl snags only cable lying on the bottom (`subsea_seabed_under`,
  `subsea_cable_snag`).
- Anything that sinks in deep water comes to rest on the bottom of its tile
  instead of being lost (`sea_storey_sinks_to_bottom`, from `check_sinking`):
  items as storey items, structures and machines as fittings of the bottom
  storey. Cargo washed off a foundering ship sinks there too
  (`release_cargo`, `sea_cargo_sink`).
- A ship that founders on the surface over deep water goes down the water
  storeys with everything aboard and lies on the bottom as a wreck
  (`sea_storey_founder`, from `step_hull_depth`), the way a flooded submarine
  settles. Patched and pumped out, a wreck with no ballast to trim on lifts a
  storey at a time and breaks the surface where the water over her is open
  (`sea_wreck_rise`). A submarine still holds her trim and blows her tanks.
- A marker buoy over deep water marks the bottom below it. A diver in a
  sealed suit beside it climbs down its line to the bottom of its own tile
  (`line_down_storeys`).

### Habitat modules on the water storeys

Slice 4b-1 (`code/modules/multiz/storey_sea_habitats.dm`). A diver in the
water on a land with no sea layer uses a habitat module kit where they swim
(`habitat_storey_kit_here`, from the kit's `attack_self`). The module unfolds
on that storey as storey pieces, not turf changes
(`habitat_storey_unfold`): habitat floor pieces (`/obj/structure/loft/habitat`)
on the 3x3 floor, hull wall pieces (`/obj/structure/loft/wall/habitat`) on the
ring, and the core, hatches and furniture as fittings of that storey. Every
tile must be open water at that storey, clear of other pieces and of anyone
but the diver (`habitat_storey_refusal`). The water pieces there go, and none
is laid where a module piece stands. A kit unfolded near a module on the same
storey snaps to dock to it (`habitat_storey_site`), with a hatch in the shared
wall.

The core keeps its ledger as on the sea layer. Its ring, hatches, breathers,
machines and pumps are the pieces and fittings of its storey (`ring_hull_at`,
`hatch_at`, `on_module` in `habitat_modules.dm`), and it docks only to a
module on the same storey. A missing hull piece is a breach and lets the sea
in. People on its floor breathe its air and feel its warmth
(`habitat_storey_core_under`, from deep water's `outside_air_breathable`),
nobody swims or drowns there (`handle_drowning`), and a flooded module slows
them on its floor. A moon pool module lets a sealed diver out into the water
beside it at its storey, and a diver beside its hull comes back up through
the pool. Founding from the seabed works office is slice 4b-2.

Slice 4b-3 docks craft to a module. A submarine dived on the water storeys
docks where a watertight door on the edge of her main deck stands against a
module's hatch, with her main deck on the module's storey
(`hull_dock_module_storey`, reached from `hull_dock_module` in
`naval/hull_docking.dm`). The collar is sealed as on the sea layer: her
compartment and the module's open hatch hold. Her crew step through while
the door and the hatch are both open (`habitat_storey_dock_cross`, from
`sea_dived_step` and `loft_step`). Lower decks don't dock. A module is in
her way (`habitat_storey_in_way` in `sea_dived_tile_refusal`). A personal
submersible at a moon pool module's storey docks in its pool and stays on
that storey (`sea_storey_bay_storey`). It launches back out into the water
there. A submersible on the surface is refused, and so is one docking in a
dived submarine's bay.

Probes: `tests/naval_carrier/sea_storey_habitat_probe.dm`; hull docking in
`tests/naval_carrier/sea_storey_dive_probe.dm`.

A hull lying on the bottom (foundered, or a submarine settled there) is open
to divers at her main deck's storey. A sealed diver in the water beside her
climbs aboard over any edge of her deck that nothing dense stands on, such
as an open door or a smashed bulkhead, and anyone aboard swims out the same
way (`sea_wreck_cross` in `storey_sea_works.dm`, from `loft_step` and
`sea_dived_step`). A swimmer without a sealed suit cannot climb aboard.

An offshore platform stands where the bottom storey under it lies in the
shelf band (`offshore_on_shelf`), so its piles and drill reach that bottom;
the survey kit also reads the depth there (`sea_depth_text`). Maps with
`storey_diving` off keep the distance-from-shore test.

Data cable (`code/modules/multiz/storey_data_lan.dm`) laid on a storey,
below deck, in a seabed base or on the bottom is a fitting of that storey
and joins only the data cable of its own storey (`civ_data_lan_next`, from
`civ_data_lan_component`). Terminals, computers, modems, routers and dishes
plug into the cable of the storey they stand on (`civ_data_lan_under`,
`computer_lan_network_at(T, storey)`), and a terminal up on a storey adds the
storey to its address. A habitat floor is dry floor for land data cable
(`civ_data_lan_dry_at`). Sealed data cable goes under the water only on the
bottom, where a diver lays it (`civ_data_lan_lay_storey`), and bottom pieces
of neighbouring tiles meet across a step. The data riser joins the sealed
cable on the surface of deep water to the sealed cable on the bottom of the
same tile once a screwdriver opens the feedthrough on both
(`data_storey_riser_partner`).

Gaia's sea layer keeps working beside this until its migration (below).

## Original lower-world roadmap

Migration of existing caves and the sea layer (Gaia first, with every build
and sleeping character carried over).

Test: `python3 tests/storey_rock/run.py --byond-bin <BYOND bin>`.

## Moving the caves (migration slice 5a)

`storey_cave_migration.dm` moves what stands on the cave levels onto rock
storeys of the surface, on a stopped copy of a region (`-params
migrate_caves=1`, or `dry` to report without saving; report in
`cave_migration.json`). Each underground level goes to the top storey of its
rock band: depth 1 to storey -3, 2 to -9, 3 to -17, 4 to -25
(`cave_migration_storey`).

- Every open cave cell becomes a gallery floor of that storey on the surface
  tile over it. A floor laid on it keeps its look; cave water becomes an
  underground pool, lava molten rock.
- Built walls become storey walls, structures and machines fittings; items lie
  on the floor, people and bodies wake on it, animals walk it.
- A ladder, stairs or tunnel between the surface and a cave, or between two
  caves, becomes a shaft on its tile: a floor on every storey between (cellar
  floors in the earth, gallery floors in the rock) and a shaft ladder from each
  storey to the next, taken with the up and down buttons.
- Rock faces close in every gallery and shaft. Caverns stay shut until someone
  breaks in. Undug rock is not moved: the seed makes it again.
- A cell that can't move (under a wall of the land above, in the water column
  of a sea or lake, too deep) is counted under `stuck`; people, items and
  fixed things (beds, kilns, anvils, mine supports, crates) on it go to the
  nearest moved cell of its level within 15 tiles, or up to clear ground.
  A fixed thing with neither stays and is named under `left_behind`, so the
  drop refuses until someone moves it. A person whose gallery a carried
  fitting has just filled goes up to clear ground instead (`people_up`).
  Cables join up where they land, as after the sea move.
  Vehicles stay and are named. Gaia's sea layer is skipped (slice 5b, below).
- Each item is put up on its storey before it lands, so a pile never folds into
  a pile of another storey on the same tile. Anything a cell's own move drops
  on it (planks from a floor taken up) follows to its gallery (`dropped_moved`).
- A pile restored from a save keeps its saved amount: it does not merge on
  creation, which used to fold it into any same-type pile on its tile at one
  unit, whatever the storey.

The levels stay until the underground level drop removes them (slice 5c, below).

Test: `python3 tests/storey_cave_migration/run.py --byond-bin <BYOND bin>`.

## Moving the sea layer (migration slice 5b)

`code/modules/multiz/storey_sea_migration.dm` moves what Gaia keeps on its
sea layer (z1) onto the water storeys of the surface over it, once, on a
restored world. Start the server with `-params migrate_sea=dry` to rehearse
or `-params migrate_sea=1` to move and save; either writes
`sea_migration.json` in the game folder and shuts the world down.

- Dived hulls come up to the surface, then dive again onto the storeys
  (`sea_storey_dive`); a wreck founders onto the bottom. Frame submarines
  surface and dive again with `change_depth`.
- Each seabed base moves whole to one storey: the deepest bottom storey over
  any of its tiles, so the base keeps a flat floor. Habitat floor and walls
  are laid there; the core keeps its air and machines, fittings and people
  stand on the new floors.
- Wrecks, plunder, subsea and data cable, cable drums, diving bells and
  submersibles go to the bottom storey of their tile (a submersible to the
  deepest storey with room); cable is linked again afterwards. Divers go
  into the water on the bottom near where they were. Bodies go ashore,
  because storey water does not keep bodies. Sea life is dropped.
- When everything is placed the layer is closed: the closed-sea marker
  (`/turf/wall/rockwall/bedrock/sea_layer_closed`) goes in its corner, so
  `sea_layer_z()` reads 0 and `sea_storey_diving_on()` holds, and the moved
  cells are filled with rock.
- The run refuses, names what it cannot place in `cannot_place`, and saves
  nothing when anything is left, for example a raft or vehicle part on a
  sea cell, or a base over tiles with no water. A hull or submarine that
  surfaced but cannot dive again stays afloat and is listed under `afloat`.

Test: `python3 tests/storey_sea_migration/run.py --byond-bin <BYOND bin>`.

## Dropping the underground levels (migration slice 5c)

`code/modules/multiz/storey_underground_drop.dm` removes a land's cave levels
once 5a (and on Gaia 5b) emptied them, on a stopped copy of a region
(`-params drop_underground_levels=1`, or `dry` to report without saving;
report in `underground_level_drop.json`). The host runs it with
`shard_group.py drop-underground-levels --region ID [--dry]`
(`drop-underground-levels.bat`), after `migrate-caves` and, on Gaia,
`migrate-sea`; backups go to `data\shard-host\level-drop\<time>`.

- It refuses and changes nothing while the sea layer is open, while any cave
  level holds a person, body, animal, item, structure, machine or vehicle,
  or while an open cave cell has no gallery on its storey. The report names
  what is left and where (`left_on_caves`). A roof, a decal, or a floor or
  wall laid on a cell the cave migration could not move (under a wall or
  water on the land above) goes with the level and is counted in
  `discarded`.
- Every cave level added over the compiled map (the deeper caves, the dug
  cave of a single-level map) is removed: the levels above move down over it
  and `world.maxz` drops, as in the upper level drop
  (`storey_level_drop_apply`). Saved fields that held a removed level or one
  of its tiles point at the surface.
- A cave compiled into the map (z 1 under a z 2 surface on Gaia, Desert,
  Jungle, Barren and the Moon) stays allocated, because the saved surface has
  to stay on the level its map file puts it. Its cells go back to unformed
  rock, which has no lighting and costs almost nothing in the save, and it
  leaves the ladder column (`multiz_column`) and the underground levels, so
  nothing reaches it. On Gaia that also leaves `sea_layer_z()` at 0 whatever
  `sea_layer_surface_z` says, and the closed-sea marker, being bedrock, stays.
- A saved marker on the surface corner (`/obj/caves_retired_marker`) sets
  `underground_caves_retired` whenever it is built, at the drop or on a
  restore: `underground_levels()` is empty, digging down finds only bedrock,
  and no cave level is made at boot (`dug_underground_boot_try`) or by a
  tunnel (`underground_create`). Rock storeys are the underground from then
  on. A second run reports `already_retired`.

Cutting the compiled cave out of the map files (byond-devtools `resize` and
shifting every z reference down by one) waits for phase 6: a save made before
it could not load on the new map, so it needs its own boot-time conversion.

Tests: `python3 tests/storey_underground_drop/run.py --byond-bin <BYOND bin>`;
on a real map, `python3 -B tests/storey_migration/underground_drop.py
--byond-bin <BYOND bin> --map maps/nomads/nomads_desert.dmm --output <dir>`
(seed, a refused drop before the migration, `migrate_caves=1`, a dry drop,
the drop, the outside validator and a restore that checks nothing comes
back).
