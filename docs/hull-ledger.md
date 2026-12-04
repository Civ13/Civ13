# The hull ledger

Every hull the players built and commissioned on the water keeps one record of
her condition (`code/modules/naval/hull_ledger.dm`, `/datum/hull_ledger` on
`/datum/craft`). It is plain numbers, like a submarine's air ledger: no water
lies on any tile. Airships and turf-built vessels have none.

## Size classes

| Class | Tiles of hull | Seams |
| --- | --- | --- |
| Small craft | up to 12 | never seep |
| Boat | 13 to 40 | seep when built of wood |
| Ship | 41 and up | seep when built of wood |

A plank of steel, iron or aluminium lets nothing through; a tile counts as wood
unless one of those lies on it. The class and the count are surveyed when she is
commissioned, refitted and loaded.

## Bilge water

- She holds 4 bucketfuls a tile and is awash at half of that. Seams and patches
  never fill her past awash; only holes do.
- A wooden boat or ship takes 0.045 bucketfuls a tile a minute under way and
  half that lying still: left alone she is awash in about 45 minutes, and half an
  hour's seepage is two minutes' bailing for one person.
- She only changes while she is awake: under way, or with a living player on
  her deck. A moored or anchored hull with nobody aboard keeps what she has.
- Past a damp bilge (a tenth full) the water weighs on her drives as more tiles
  of hull (`craft.mass()`), so a sail that made half ahead may only make slow.
- The tiller reads the depth: dry, damp, ankle deep, knee deep, awash. The crew
  is told once as each of the last three is reached.

## Bailing

Stand on her deck and use an empty bucket on one of her planks. Each bucketful
takes three seconds; the bailer carries on until the bilge is dry, they move or
they put the bucket away. A step of the hull does not stop them.

## Holes, patches and foundering

- A tile of her hull with no floor left is a hole, whatever her class or
  planking: shot away, blown out, cut out by her crew, or broken by a reef or
  storm strike on a plank already battered to a quarter of its health
  (`hazard_damage`). Walls aboard do not count. The ledger hears of it from
  `/obj/covers/Destroy()`.
- Each open hole lets in 25 bucketfuls a minute while she is awake, up to the
  brim. One bailer manages 20.
- Three quarters full she lists: slow ahead at best (`craft.max_speed()`).
- A patch: from her deck beside the hole, hammer in the other hand, use wood (2
  pieces, 6 seconds) on the open water of the hole. It lays
  `/obj/covers/repairedfloor/ship/patch`, which weeps 1 bucketful a minute.
- A holed hull cannot be refitted, or the survey would drop the tile.
- Full over mostly deep water she founders. Every 30 seconds the crew is warned;
  after four she loses buoyancy unless the water is back under 98%. Her helm,
  crew, hull, fittings and actual cargo stay together.
- Full over mostly shallow water she is grounded: no speed, no turn. She floats
  again when no hole is open and she is bailed below awash.

## Storm damage, sinking and refloating

Heavy moving storm bands ship water into commissioned hulls on deep salt
water. Turn bow-on to reduce the intake; a dangerous beam heading on an
unstable hull for three consecutive ledger samples can make her roll and lose
buoyancy. Reef or furl to reduce the sail penalty. A roll throws unsecured
crew across the exposed main deck, and over the lee rail if the path reaches
clear open water. Fixed obstructions stop the slide. Buckled crew, those
under cover and those on another deck stay with the ship. The angled wash
shows the roll without rotating the tile map or changing hatch positions.

A hull that loses buoyancy is stopped and cannot cross, refit or recommission.
It uses existing linked sea levels, moving its complete supported footprint,
crew, fittings and cargo together. A hold can descend with her when its entire
floor fits in a second linked sea level below the new main deck. The same hold
floors and their contents move, and the area they left returns to its prior
terrain. A blocked or missing destination means no change of level; the hull
and loot stay where they were. Grapples, boats in cradles and unsupported
geometry still block vertical movement. No seabed is excavated and no new
z-level is allocated for an individual ship. Gaia currently generates one
sea layer, so ships with holds there stay waterlogged where they lost buoyancy.

Divers can enter a submerged built hull with normal dive equipment and depth
limits. To leave a hold through an open cargo hatch, stand directly below
it and click the floor. The opening and its landing must stay clear while
you climb. A roof alone is not a seal. An intact, roofed steel compartment
enclosed by watertight bulkheads and closed watertight doors can keep a finite
supply of trapped air. Standard cargo hatches and ladder holes are not
pressure seals. Opening a pocket to the sea or flooding it vents the air. Shutting the door underwater or reloading a save does not
refill it. Existing submarine air, hatches and ballast remain separate.

Use patches and pumps to seal the hull and reduce its bilge below 40 percent
to rise. Bucket bailing can't discharge into the surrounding sea from
underwater. A flooded engine may need to be dried and serviced with a wrench,
even after refloating. Powered cranes can recover a detached engine through
one open sea column where they can already reach a safe landing.

The tiller continues to save the same hull, its current placement, the bilge,
its disabled state and any remaining trapped air. Old records without air
state do not gain a fresh underwater supply when loaded.

## Breaches below the waterline

`hull_breach.dm`: a floor of her hold that goes (`/obj/covers/Destroy()` with
`hold_origin` set) leaves a `/obj/covers/steelplating/hold/breach` with the
same `hold_origin`, so the tile stays part of her hold and sails with it. Each
breach is a hole: `hull_hold_breach()` adds one at once, and `survey()` adds
`hold_breaches()` to the holes it counts on her deck. A breach takes no more
blast damage. Two steel used on it with a welding tool in the other hand
(`hull_breach_weld()`, 5 seconds) lays a whole hold floor again and takes the
hole off (`hull_breach_shut()`). Floors that go while she is decommissioned,
crossing or sinking leave no breach.

## Watertight compartments

`code/modules/naval/hull_compartments.dm`. A built hull keeps one bilge until
her builders part her with watertight bulkheads (draught piece `WB`,
`/obj/structure/hull_bulkhead`, 8 steel) and watertight doors (`WT`, a steel
fire door with seals, 20 steel). A bulkhead, or a watertight door that is
shut, on a tile of her main deck or of her hold below it divides her; the
tiles that join each other round it are one compartment with its own water.
A dividing tile holds water with the first compartment beside it, so every
tile is in one and the compartments' brims add up to hers. An open
watertight door joins the compartments on either side and their water evens
out by depth; shut, it parts them again and each side keeps what it had.

- A hole floods the compartment it opens into, up to that compartment's brim;
  a hole the ledger cannot place (a count read back before her floors) and
  water from her seams, her patches and her load come in along her length.
- Pumps and bailers lift the water of the compartment they stand in, and a
  sump pump's float switch reads that compartment.
- She founders when she is full, as before, or when compartments holding
  more than half her tiles are flooded (98% of their brim). Her crew hears
  when a compartment floods and when it is pumped below awash; the tiller
  names each compartment from the bow.
- Compartments are her tiles by their place in her offsets, which a step or
  a turn never reorders. The ledger's `water` stays their sum, so weight,
  depth and the awash film work as before, and a write of `water` outright
  (hauled out, drained in dock) is shared out again by what each held. Her
  record saves each compartment's water by the first of her tiles in it.
- The ship draught check warns when the bulkheads do not part her or one
  compartment holds more than half of her, and notes a ship with none.

A hull with no bulkhead behaves exactly as she always did.

## Seams and caulking

`code/modules/naval/hull_caulking.dm`. The ledger carries `seams`, the wear of
her caulking from 0 (tight) to 1 (open). A hull starts sound at one third,
where she seeps at the plain rate; the rate is times `0.5 + 1.5 * seams`, so
tight seams seep half and open seams twice. Only time under way wears them:
four hours take her from tight to open. Her crew is told when they work loose
(0.6) and when they are open (0.9), and the tiller names their state.

- Tarred oakum (`/obj/item/stack/tarred_oakum`): rope used on an open container
  holding pitch from a tar kiln. One coil and ten units make three twists.
- Caulking: oakum used on one of her planks from her own deck, a chisel or a
  hammer in the other hand, while she lies still and is not awash. One twist
  takes four seconds and tightens three tiles of hull.
- On deep water caulking stops at sound (one third). Lying mostly over shallow
  water, or lying wholly in a berth such as a boathouse slip (docs/berths.md),
  she is caulked down to tight. Scraping and copper need the same.
- Small craft and plated hulls have no seams: nothing wears and nothing can be
  caulked. `seams` is saved with the rest of the ledger.

## Bilge pumps

`code/modules/naval/hull_pumps.dm`. The cellar pumps of
`code/modules/1713/flood_pumps.dm` pump the bilge of the hull whose deck they
stand on (`hull_ledger_at()`, either deck). Ashore they are unchanged.

| Pump | Aboard a hull |
| --- | --- |
| Hand bilge and cellar pump | worked by hand: two bucketfuls a three-second stroke, until dry |
| Steam bilge and mine pump | 80 bucketfuls a minute while on and fuelled |
| Sump pump | 40 a minute on cable power or battery, only while there is water |

`step_ledger()` calls `pump_bilge()` after the water comes in, so powered pumps
run, and burn fuel or battery, only while the hull is awake. Their own
`cellar_minute()` runs only on a flood cellar level and never aboard. The
tiller counts the pumps on her deck.

Use a cable coil on a fitted sump to lay its lead or connect it to the single
matching cable already beneath it. Feed it from the vessel's grid. Fit paired
risers where the circuit changes decks. A grid still connected to shore wiring
or a neighboring hull cannot run or charge a bilge sump. The float switch then
uses the sump's battery until the circuit is isolated or the battery runs out.
Examine the pump to see which compartment it serves and whether it is running.

The bilge ledger belongs to commissioned surface hulls and their converted
built-hull submarines. Frame-built modular ships and submarines can wire a sump
as an electrical load, including through a compatible shore inlet while
parked. They use separate watercraft systems and have no built-hull bilge for
that pump to drain. A wired sump still requires removal of its lead before the
built hull can use regional travel. Local movement and world saves keep the
fitted circuit aboard.

## Load and ballast

`code/modules/naval/hull_load.dm`. Everything on the deck of a boat or ship has
a weight in tiles of hull (`/atom/movable/proc/hull_load()`): a person 0.2, a
dense structure 0.5, a crate 0.5 plus its contents, a cannon 1.5, an engine 1,
a mast 0.5, a wall built aboard 0.3, an item 0.02 (0.1 if large), a stack 0.02
a piece. `fit_drives()` adds it up in the deck walk it already makes before
every hop; a hull lying still is counted in her ledger step and when the tiller
is read.

- Burden: half a tile of weight a tile of hull, carried for nothing.
- Deep laden, past her burden: each tile over it is one more tile in `mass()`.
- Overladen, past twice her burden: under way she ships a bucketful a minute
  for each tile over that mark, up to awash.
- Crank: a ship (41 tiles and up) wants a twentieth of her tiles in weight for
  each rigged mast. Short of it, under sail in wind 3 or more she ships ten
  bucketfuls a minute, up to awash.

Small craft are left out. Nothing here is saved.

## Anchors, mooring and drift

`code/modules/naval/hull_anchors.dm`. A boat or ship needs something to lie to
when her anchor is called down at the helm:

- anchors built on her deck (`/obj/structure/hull_anchor`): a killick holds 40
  tiles of hull, an iron anchor 100; together they must cover her tiles;
- or a mooring post (`/obj/structure/berth/quay`) or bollard within two tiles
  of her bounding box.

The helm order is never refused, so arrivals that call `set_anchor(TRUE)` still
stop her; the crew is told when nothing holds. `held()` is false with the
anchor up or nothing to hold, and `step_drift()` then moves an awake, crewed
hull one tile a ledger step: with `river_current_direction()` at her origin if
there is a current, otherwise downwind in wind 2 or more. An empty hull never
drifts. Small craft and grounded hulls are always held.

A hull whose saved record has no `"old_anchor"` key was afloat before anchors
were things and keeps one that holds all of her (`old_anchor`, saved). Hulls
commissioned from now on save `"old_anchor": 0`.

## Rigging and sail handling

`code/modules/naval/hull_rigging.dm`. A mast standing free on a built hull has
`canvas` (furled 0, reefed 1, full 2, the default) and `torn`. Clicking a
rigged mast offers set, reef and furl, four seconds each; `hull_wait()` lets
the work survive a step of the hull.

- The sail drive is not `ready()` when furled; `push()` is times 0.6 reefed and
  times 0.3 torn.
- `step_rigging()` runs in the ledger step for boats and ships under way: in
  wind 3 and up a full sail has 15 chances in 100 a half minute to tear, and in
  wind 4 a reefed one has 5. It reads her drives; there is no deck walk.
- Two pieces of cloth used on the mast mend a torn sail in six seconds.
- The tiller lists how her sails are carried once any is not plainly full.

Masts fitted to a modular ship's frame are untouched.

## Fouling, scraping and copper

`code/modules/naval/hull_fouling.dm`. Boats and ships only; small craft never
foul.

- `fouling` runs from 0, clean, to 1, foul, and grows in `step_fouling()` in
  the ledger step, so only while she is awake (crewed or under way) and not
  sat on the bottom. A bare bottom takes 86400 seconds of use.
- `foul_weight()` is nothing while she is clean (under a tenth) and then
  `fouling x tiles x 0.4`, rounded; `craft.mass()` adds it with the water and
  the load, so her drives push it.
- Names: clean, slimed (0.1), weedy (0.4), foul (0.75). The crew is told at
  weedy and at foul; the tiller always says.
- Scraping (`hull_scrape()`): a shovel or a knife used, without harm intent,
  on a plank of a hull that is at least slimed. She must lie still and not
  over deep water. Each go of four seconds cleans three tiles.
- Copper (`hull_sheathe()`): copper sheets on a plank of a wooden hull, under
  the same conditions, with a clean bottom and a hammer in the other hand.
  One sheet covers two tiles; `coppered` runs 0 to 1 and a full sheathing
  stops nine tenths of the growth.
- `fouling` and `coppered` are saved with the ledger.

## Stations and the watch

`code/modules/naval/hull_watch.dm`. Nothing forces a crew to man a station; the
helm is told who is where, and a hand in the bow earns the crew a warning.

- "Muster the watch" at the tiller prints `muster_text()`: everyone alive
  aboard and their station from `station_of()` - at the helm (within a tile of
  the tiller she is steered from), at an oar (buckled to a rowing bench), in
  the bow keeping the lookout, at a mast, a pump or the anchor (within a tile),
  or on deck. It needs no helm access.
- The bow is her two foremost rows along her heading (`in_bow()`), on either
  deck. `lookout()` is anyone alive, awake and on their feet there who is not
  at the helm or an oar. Small craft keep no lookout.
- `step_watch()` runs last in the ledger step. Under way with a lookout,
  `sight_ahead()` plans her box up to twelve tiles along her heading and
  returns the first distance that fails with the reason, coordinates cut off.
  The crew is told when it is first sighted, when it is four tiles off or
  less, and again if what is sighted is farther than before (a new course).
  `sighted` is not saved.

## One-object craft: rafts, canoes, outriggers, inflatables

These are single objects with no ledger (`code/modules/naval/small_craft_leaks.dm`).
A sound one never leaks. Below half her `health` she ships a bucketful on some
of her moves: a 30 in 100 chance just under half, rising to nearly every move
for a hulk. Ten bucketfuls swamp her and she will not move until she is bailed;
nothing is deleted and nobody is thrown out.

- Damage comes from a weapon of force 10 or more swung with harm intent, and
  from a shot that hits her (a quarter of its damage). It stops at 1 health.
- An empty bucket used on her bails three bucketfuls every three seconds.
- Wood or planks used on her (cloth on an inflatable) give back a quarter of
  her strength a piece, five seconds each.
- There is no timer: water comes in only on a move. It is not saved.

The hooks chain on `do_move`, `do_vehicle_check`, `attackby`, `bullet_act` and
`examine` of `/obj/structure/vehicle/raft` and `/obj/structure/vehicle/boat`, so
the pinned `transports.dm` is untouched.

## Cost and saves

One looping timer (`hull_ledgers_tick`, every 30 seconds) steps the ledgers that
are awake. Players are matched to hulls from the client list with one keyed
lookup a hull, so empty hulls cost no deck walk. Nothing runs during a world
save. The tiller saves the ledger inside its `hull_state` record. Disabled hulls also save their remaining
compartment air budget. No clock timestamps are saved.

## A deck awash

`code/modules/naval/hull_awash.dm`. While `depth()` is awash or worse,
`show_awash()` lays one shared overlay (`icons/effects/hull_awash.dmi`, state
`awash`, cut from the sea sprite by `scripts/draw_hull_awash.py`) on the floor plank of each of
her lower deck tiles and remembers the planks in `awash_planks`. It runs when
`add_water()` or `remove_water()` crosses the mark and again in every ledger
step, which clears and lays it afresh. Nothing is saved; a hull asleep at
awash is drawn the next time she steps.

## Crossings and voyages

A hull that leaves for a land across the sea or sets out on a voyage is packed
into a record (`code/modules/naval/ship_crossing.dm`). The record carries
`"ledger"`, the same list the tiller saves, and each mast entry carries how
its sail is set and whether it is torn; `sea_crossing_build()` reads both back
after she is commissioned. A record without them, from a ship already at sea
when this was added, builds as before: dry, sound and under full sail.

## Tests

    python3 tests/ecology_spawning/run_linux.py . tests/naval_carrier/bilge_probe.dm 300

## The ship's work

Code: `code/modules/naval/hull_duties.dm` (life-at-sea phase 1). Small craft are
left out.

- **Deck care.** `deck_dry` (0 wet, 1 parched, saved in the ledger) rises over
  an hour while she is awake and falls to 0 in rain or with her deck awash. Seam
  wear is multiplied by `deck_seam_factor()`, 1 to 2. A mop or bucket holding 5
  units of water used on a deck plank swabs 12 tiles' worth (5 s).
- **Rigging chafe.** A mast's `chafe` (0 to 1, saved on the mast and in sea
  crossing records) rises over two hours of sail set under way, twice as fast
  in wind 3+. From 0.6 the sail pushes 85%, at 1 (parted) 50%. A length of rope
  used on the mast splices it (6 s).
- **The ship's work** at the tiller lists her jobs worst first: holes, bilge,
  torn sails, chafed rigging, seams, a dry deck, a weedy bottom.
- Finishing a job (bailing, caulking, mending, splicing, swabbing) lifts mood
  by 2, at most once in 30 minutes (`hull_duty_done()`).

Probe: `duties_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Weighing anchor and trimming sail

Code: `code/modules/naval/hull_capstan.dm` (life-at-sea phase 1b). Small craft
are left out.

- **Weighing anchor.** "Weigh anchor" at the tiller takes `holding() * 2`
  deciseconds for the one giving the order (a killick 8 s, an iron anchor
  20 s). Each other person standing beside a capstan (`/obj/structure/hull_capstan`,
  10 soft wood, vehicle parts, wagons and ships research) on her deck when the
  order is given adds a pair of hands: the time is divided by `1 + hands`. The
  helmsman must stay beside the tiller. With no anchor holding (a mooring only)
  or when grounded it is instant.
- **Sails taken aback.** When she comes about (`/datum/craft/on_turn` with a
  non-zero angle), every set sail is marked `aback` and pushes half until a hand
  uses "Trim the sail" at its mast (2 s). Setting, reefing or furling a sail
  trims it too. `aback` is not saved; the ship's work lists sails aback.

Probe: `capstan_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Living aboard: sea legs, seasickness and scurvy

Code: `code/modules/naval/life_aboard.dm` (life-at-sea phase 3a).

- **Sea legs** (`sea_legs`, 0 to 100) grow by a point a minute for everyone
  aboard a built hull while she is under way (`step_aboard`, from
  `step_ledger`), and fade a point every 20 minutes ashore, worked out from
  `sea_legs_at` (world.realtime) the next time they are read.
- **Seasickness:** under way in wind 3 or more, someone with fewer than 50 sea
  legs rolls each step: (50 - legs) x 0.4% per half minute. Sick, they lose 3
  mood and vomit, at most once in 5 minutes.
- **Scurvy** (`scurvy`, life ticks) builds a point a tick where diet penalties
  are on and the vitamins reserve is depleted (below 13.3), and falls 4 a tick
  once vitamins are adequate (40). At 3600 stamina recovers at 0.75
  (`diet_recovery_factor`), at 7200 at 0.5. Check Diet says so.
- Both travel between regions in the `sea` entry of the travel `condition`.

Probe: `aboard_checks()` in `tests/naval_carrier/bilge_probe.dm`; travel in
`tests/travel_condition/probe.dm`.

## Life rings and the sea still

Code: `code/modules/naval/life_ring.dm` (life-at-sea phase 3b).

- **Life ring** (4 cloth, Wagons & Ships): held in either hand, it floats its
  holder in deep open water the way a lifejacket does (`holds_life_ring`, in
  the floating check of `human_helpers.dm`). Thrown, it lies flat on the water
  where it lands and can be picked up by a swimmer.
- **Sea still** (10 copper, Wagons & Ships): salt water poured into its pan
  (100 units) boils off at a unit a step into a 100-unit fresh tank while a lit
  brazier, stove or oven stands within a tile. An empty open container used on
  it draws the fresh water; once the pan boils dry it scrapes out the salt.

Probe: `life_ring_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Weather and life at sea: lightning, the sea state, flotsam, dolphins and sharks

Code: `code/modules/naval/sea_hazards.dm` and `sea_surface_life.dm`
(life-at-sea phase 4).

- **Lightning seeks masts.** A storm's bolt that would land within 6 tiles of
  a ship's mast standing under the open sky strikes the mast instead
  (`sea_mast_catching`, from `weather_lightning_step`). A lightning rod in
  reach still takes it first, so one on her deck guards her. The strike burns
  through a sail that is set (torn, mended with cloth), burns whoever is aloft
  (25) and brings them down, and burns and knocks down anyone beside the mast
  (10).
- **Sea state.** Under way on the open sea her tiller reads it out
  (`weather_sea_state`: calm, choppy, rough or raging).
- **Flotsam.** A ship under way with a player aboard has a 3% chance a step
  of passing floating wreckage 10 to 14 tiles off, out of sight (at most 12
  afloat on the map; `map.sea_flotsam_afloat`). It floats, is never saved, and
  sinks after 15 minutes once nobody is watching. Anyone beside it hauls it in
  (3 s) for 2 to 5 planks, and sometimes rope, cloth or a cask.
- **Dolphins and sharks** are an on-demand population
  (docs/on-demand-spawning.md). Dolphins close in on a ship under way and ride
  alongside, lifting the mood of those aboard who see them (3, at most once in
  30 minutes). Sharks circle; a swimmer within 6 tiles (12 when bleeding)
  draws one in and it bites (15) every 5 seconds. Nobody on a deck is bitten.
  Seabirds over fish are the existing fish signs.

Probe: `sea_hazard_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Floating homes: moorings, houseboats and platforms

Code: `code/modules/naval/floating_homes.dm` (life-at-sea phase 5).

- **Mooring tackle** (10 rope, Wagons & Ships) is used on open deep water from
  a deck, a pier or the shore (the water's `attackby` in
  `fishing_grounds.dm`), like a longline. It lays a yellow **mooring buoy**
  owned by whoever laid it (`owner_ckey`, `owner_name`); only they can haul it
  up again.
- A mooring buoy within two tiles of a hull holds her when her anchor is
  called down, as a mooring post or bollard does (`mooring()` in
  `hull_anchors.dm`), whatever her size. `mooring_buoy()` names the buoy she
  lies to; nothing about it is stored.
- **Houseboats.** A bed aboard a built hull is a start bed (`valid_start_bed`,
  used by `region_home_bed_spawn` and the Nomads start) only while she lies to
  a mooring of the bed's owner. A sleeper's return to their bed
  (`valid_character_bed`) is unchanged.
- **Floating platforms.** A boat or ship (not a small craft) with no fitted
  drives lying to a mooring buoy is a floating platform: the tiller says so and
  her seams let nothing in (`seep_rate()` is 0).
- **Power and data** use the existing rules, untested here: subsea cable on
  open surface water joins the seabed cable below (`subsea_cable.dm`), and
  wiring that runs onto a hull's deck parts if she sails.

Probe: `floating_home_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Plunder and wrecks

Code: `code/modules/naval/plunder.dm` (pirate-age sailing, phase 1).

- **Floating cargo.** When `sink()` takes a hull's buoyancy on the sea-layer
  surface level, `release_cargo()` frees part of her loose cargo (unanchored
  crates, large crates, barrels and items on her deck and in her hold): a
  quarter of it, at least one piece and at most six. Each piece floats in a
  `/obj/structure/flotsam/cargo` on open sea within four tiles. It is saved,
  and anyone beside it hauls it in for what it holds. Left unhauled and
  unwatched for 30 minutes it sinks: its contents go to the seabed straight
  below (`subsea_seabed_under`), or are lost where there is none.
- **The wreck.** Everything else stays aboard and goes down with her
  (`step_hull_depth()`), to be dived.
- **Ship's strongbox** (8 iron, furniture): a chest that stands bolted down. A
  wrench bolts it, and unbolts it only while it is open. It takes a fitted lock,
  and picking, cutting or forcing that lock takes four times as long
  (`lock_hardness`, read by `lock_time_factor()` in `fitted_locks.dm`). It is
  anchored, so it never breaks loose as flotsam.

Probe: `plunder_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Prizes and colours

Code: `code/modules/naval/prizes.dm` (pirate-age sailing, phase 2).

- **Colours.** At the tiller her crew choose **Hoist colours**: their own
  party's colours, a plain ensign, the black flag, or none. Any crew may fly
  any of them. `craft.colours` is saved in the tiller's `hull_state`. Other
  ships read them in the hail list (`hail_candidates`), the tiller status
  shows them, and her lookout calls each ship in sight and her colours once,
  and again when they change (`step_colours()`, after `step_watch()`).
  Running dark hides them with her name.
- **Striking the colours.** Her crew choose **Strike her colours**: she stops
  and refuses every sailing order, her guns do not fire
  (`craft_guns_refusal()` in the cannon's `discharge()`), and her crew cannot
  cut or cast off grappling lines (`struck_grapple_refusal()`). Her crew and
  every ship in sight hear it. **Hoist her colours again** works once no lines
  hold her. `struck` is not saved.
- **Prizes.** A stranger at the tiller of a registered ship chooses **Take
  her as a prize** (after forcing the tiller as usual). She must have struck
  (10 seconds), or none of her crew may stand free aboard (awake and not
  restrained) for the 2 minutes they hold the tiller. Only while one of her
  owners is in the world (`owners_online()`). The papers are rewritten to the
  taker's party with the taker as captain; her old crew list is cleared.

Probe: `prize_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Treasure

Code: `code/modules/naval/treasure.dm` (pirate-age sailing, phase 4).

- A **treasure map** (`/obj/item/sea_treasure_map`) marks a spot on one islet
  or sea mark of the ocean it came from (`ocean_sites.dm`): its site id and
  the X's offset from the site's middle are saved on the map. Read, it gives
  the site's distance and bearing from the landing rock in the middle of the
  ocean and the X's offset from the site's middle; in other waters it shows
  nothing.
- **Where maps come from:** the first salvage crate of a raised wreck site
  (25%), a corked bottle among hauled-in flotsam (4%), and a dug cache (15%).
  An ocean gives out at most 4 a day (`map.sea_treasure_issued`, not saved).
- **Digging:** use the map in hand within 2 tiles of the X on dry ground with
  a shovel in the other hand; 10 seconds later a buried chest comes up. A map
  is dug once. Nothing exists in the world until then.
- **What is in it** (`sea_treasure_loot()`, by the epoch the map was found
  in): copper and silver before 1013, silver and gold to 1873, gold after;
  40% rough gems. Never money.
- Ocean upkeep now fills an abandoned ship with water before she founders, so
  she stays down instead of floating straight up again.

Probe: the treasure checks in `tests/naval_carrier/ocean_sites_probe.dm`.
## A name at sea: piracy, letters of marque and bounties

Code: `code/modules/naval/sea_names.dm` (pirate-age sailing, phase 3).

- **Piracy** (`sea_piracy_act()`): throwing grappling lines on a registered
  ship of another party (`grapple_menu`), or taking one as a prize
  (`take_prize`), without a letter of marque that covers her. It adds to
  `piracy` on the character (travels in the region travel condition's `sea`
  entry with `piracy_last`) and on the ship it was done from (saved in the
  tiller's `hull_state`). Her papers and other ships' hail lists then say she
  is known for piracy.
- **Letters of marque**: the Faction Papers verb, for anyone with the papers
  power, issues one on a blank sheet to someone beside them, for 1 to 30
  days. It covers ships of every party but the issuing faction's own, and
  only for its holder's account. It is a carried item, so it travels.
- **Bounty board** (4 wood, furniture, Wagons & Ships): post a bounty with
  money in the active hand, on a pirate or a registered ship by name (the
  ship's owner party is noted). It pays the claimant exactly what was put up
  when the pirate stands beside the board in cuffs, or the ship lies within
  12 tiles of it with her papers made out to the claimant's party (not the
  party she had when the bounty was posted). The poster may withdraw an
  unclaimed bounty. Bounties are saved on the board as JSON (`bounty_state`).

Probe: `sea_name_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Crew life: articles, the duty tally, shanties, swinging across

Code: `code/modules/naval/crew_life.dm` (pirate-age sailing, phase 5).

- **Duty tally** (`sea_tally_add()`): every `hull_duty_done()` job counts 1
  point, each pump stroke 0.2, and each ledger step standing lookout 1
  (`tally_lookout()`), for the ship the sailor stands on, double while she is
  grappled, struck or warned of a storm (`tally_hot()`). Kept on the
  character as `sea_tally` (ship name -> points, at most 10 ships); it
  travels in the region travel condition's `sea` entry. "The duty tally" at
  the tiller lists it for everyone aboard.
- **Articles** (on the register, saved in `register_state()`): shares for a
  captain (2), an officer (helmsman, engineer, gunner: 1.5) and a hand (1),
  and the tally's weight (50%). Set under **Set the articles** in her papers.
  **The captain's say** holds back or adds up to one share to a listed
  sailor. Both are written in the papers' log (last 6 lines), which her crew
  read in the papers.
- **Sharing out**: her captain or an owner chooses **Share out the haul** at
  the tiller. All money on the tiles of open crates and chests within a tile
  of the tiller is split among her crew aboard: each draws
  `(1 - w) * rank share + w * tally share`; what does not divide goes to
  whoever shares it out. Their tallies for her are spent and the split is
  logged.
- **Shanties**: an instrument note played aboard (`instrument_play_note()`)
  makes her hull_wait jobs (capstan, sail handling, trimming, mending) and
  pump strokes take 80% as long for 10 seconds.
- **Swinging across**: while lines hold her, the mast menu offers **Swing
  across on a line** to the nearest boardable deck tile of the other ship
  within 4 tiles of the mast (1 second).

Probe: `crew_life_checks()` in `tests/naval_carrier/bilge_probe.dm`.

## Sea events: the admin kit

Pirate-age sailing phase 6, `code/modules/naval/sea_events.dm`. The **Sea
Events** verb (Fun, `R_FUN`) starts each one; nothing is saved, so a restart
ends any event.

- **Treasure race**: one treasure map to the same X (`sea_treasure_issue()`
  with a fixed site, outside the daily count) goes to a sailor aboard every
  crewed ship afloat: her captain, else one of her crew, else anyone aboard
  with a player. The first dig spends every other map of the race
  (`sea_treasure_race_won()`, tracked in the map metadata's tmp
  `sea_treasure_race_maps`).
- **Stock a strongroom**: fills the closet or crate where the admin stands,
  or a new ship's strongbox, with 1 to 5 lots of `sea_treasure_loot()` for
  the current epoch.
- **Rogue whale**: a great bull whale (the whale art and on-demand rules of
  `whaling.dm`) rises 8 to 14 tiles from the chosen ship and rams her every
  12 seconds (`hazard_damage(40)` on one plank) until she is gone, it is
  killed, or 20 minutes pass and it sounds. It never flees.
- **Ghost ship**: a hull is set on another ship (`ghost_set()`). Every 5
  seconds she weighs anchor, steers toward her quarry at her best speed,
  then lies broadside at slow ahead within 8 tiles, and every loaded gun
  aboard (not tank guns) whose facing covers a tile of her quarry within
  24 tiles and its own range fires once. Guns do not reload themselves. She
  stops when called off, when either ship is gone, or after 5 minutes
  without her quarry on her level.
- **Word to every ship**: a message to everyone aboard every ship afloat.

Probe: `sea_event_checks()` in `tests/naval_carrier/bilge_probe.dm`.
