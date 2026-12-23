# Vehicle maintenance

Plan: component-level maintenance for every vehicle (approved by the maintainer
2026-12-05), built in seven parts. This page records what is built.

## Part 1: part condition (`modular_vehicles/vehicle_wear.dm`)

Parts lose condition only for a reason a driver would expect. Nothing wears
while a vehicle stands still and nothing breaks at random.

| Part | Wears with | Effect | Mend by hand |
| --- | --- | --- | --- |
| Wheels and tracks (`condition`, 0-100) | Each tile driven: firm ground 0.0003, rough ground (grass, dirt, rock, snow) and sand 2x, mud and standing water 3x; about 30 hours of road driving for a set | Under 60 worn: step delay x1.05; under 25 failing: x1.15; 0: gives out (the old `broken` flag) and the vehicle stops | Welding tool on the wheel or its frame, 20 s, back to 100 |
| Fuel tank on a frame (`holes`, 0-3) | Shots on that frame: 10% a hit, 50% for a shell | Each hole lets out 0.5 units for each tile driven, never while parked | One cloth, rubber or plastic per hole, 4 s |
| Walls and glass (wall health) | Hits only (unchanged) | Breach at 0 (unchanged) | Steel with a welding tool in the other hand (walls) or a glass sheet (windows, windshields): 30 a piece, up to what the wall held new |

- `note_wall_full()` (from the frame's `update_icon()`) records each wall
  type's health the first time the frame draws it, in `wall_full`. A breach
  welded shut keeps its record. Vehicles saved damaged before this part
  count their current health as full.
- Hooks: `movementloop()` (axis.dm) calls `wear_running_gear()`;
  `get_speed()` (vehicles.dm) multiplies by `running_gear_delay_factor()`;
  the frame's `bullet_act()`, `attackby()` and `examine()` call `parts_hit()`,
  `parts_attackby()` and `condition_examine()`. The welding repairs in
  `frame.dm` and `movement.dm` now go through `weld_mend()`.
- Probe: `tests/vehicle_wear/probe.dm`.

## Part 2: doors, glass and panels (`modular_vehicles/vehicle_body_parts.dm`)

Plain walls (`c_wall`, `c_thin`), doors (`c_door`, `c_windoweddoor`) and glass
(windows, windshields) on a land vehicle are bolt-on parts. Armour, `sub_`,
`boat_` and a model's own `*_frame` hull sections are not.

- **Off:** a wrench on a frame with an axis; pick the side; 4 s (mechanic
  trade time). A locked vehicle (`has_door_lock()` and not unlocked) unbolts
  only from inside (`door_inside()`). The part comes away as an item that
  keeps the wall list (type, health) and `full`, what it held new.
- **On:** hold the part with a wrench in the other hand and use it on a frame
  with an open outer side (no wall, not facing another frame of the same
  vehicle); 4 s. A bare frame from a vehicle sheet gets its body this way.
- **Benefits follow the wall:** a door gives cover, keeps weather out and is
  the only thing the vehicle's lock works on (`opening_walls()`); with no door
  on a side there is no lock and no cover there. Glass stops light shots and
  lets you see out; a panel is cover with no view.
- **Crafting** (steel or glass, Automobiles): car body panel 2 steel, car door
  3 steel, car window 2 glass, windshield 3 glass, glazed car door 3 glass.
- **Art:** `icons/obj/vehicles/vehicle_maintenance.dmi` by Fable 5.2 from
  `tests/sprites/create_vehicle_maintenance.py`: the five loose parts, a car
  battery, headlight, screw and hydraulic jacks, and overlays for a holed
  tank (`fuel_leak`), worn wheels and tracks (`wheel_worn`, `track_worn`,
  four directions, drawn on the wheel below 60) and a jacked corner.
- Probe: `tests/vehicle_body_parts/probe.dm`.

## Part 3: battery, hand crank, headlights and jacks

`code/modules/1713/machinery/modular_vehicles/vehicle_electrics.dm`; probe `tests/vehicle_electrics/probe.dm`.

Cars and heavy vehicles (not planes, and not rovers, whose electric drive runs off its own pack):

- **Battery.** Every vehicle comes with a full one (`axis.battery_charge`, 0-100, -1 when taken out). A start draws 10; each tile driven with the engine running puts back 0.4, less 0.05 per lit headlight. With no battery or under 10 charge the engine starts by hand crank: the user must stand next to the engine (or start it there with an empty hand), crank for 3 s, and it catches 65% of the time. A wrench on the engine's frame takes the battery out with its charge; hold a battery with a wrench in the other hand to fit one. Recipe: car battery (3 steel, Electricity).
- **Headlights.** Bolt onto a frame on the front row (no frame of the same vehicle ahead of it). They light while the engine runs and the battery holds charge, and only hits smash them (20% per hit on that frame). A smashed one is cleared with a wrench as broken glass. Recipe: headlight (1 glass, Automobiles). The design check for lamps counts headlights.
- **Jacks.** Use a screw jack (8 s, Automobiles) or hydraulic jack (3 s, Assembly Line) on a frame with a wheel or track. A jacked vehicle cannot drive. A wrench on a jacked frame takes the wheel or track off (6 s) or lowers the jack. Putting a wheel on an empty corner (drag it onto the frame) needs no jack, and an engine still goes into an empty bay by dragging it there.
- **Wrench menu.** With several jobs on one frame, the wrench asks which: take off the wheel, lower the jack, unbolt or clear the headlight, take out the battery, or unbolt a door, window or panel (part 2). A locked vehicle is worked on only from inside.

Hooks: `turn_on()` asks `vehicle_starter()` after the fuel checks; engine `update_icon()` calls `refresh_vehicle_lights()`; `do_vehicle_check()` stops on `jacked_frame()`; `wear_running_gear()` calls `charge_battery_tile()`; `parts_hit()`, `parts_attackby()` and `condition_examine()` call the `electrics_` procs; the frame's `update_icon()` calls `add_electrics_overlays()` (states `headlight_on`, `headlight_off`, `headlight_smashed`, 4 dirs, and `jacked`).

## Part 4: the Inspect vehicle window

`code/modules/1713/machinery/modular_vehicles/vehicle_inspection.dm`; probe `tests/vehicle_inspection/probe.dm`.

The "Inspect vehicle" verb on any frame of a car or heavy vehicle opens a shared panel (`axis.inspect_sections()`), interactive within one tile of any frame:

- **Condition:** ready to drive or not, and what it still needs (`drive_needs()`); a sheet line while a car workshop is still placing the vehicle's sheet pieces (`sheet_press()`, `car_workshop.sheet_pieces_left()`, read-only); "Fix and fit everything I can" and "Stop".
- **Engine, fuel and seat; Wheels and tracks; Battery and lights; Body: front, left side, right side, rear:** each part with its condition and buttons: Fit on an empty slot, Mend when worn, Replace, Remove, Patch, Repair, Lower jack.
- A button queues a job on the character (`/datum/vehicle_jobs`). Each job checks what it needs, walks there by the click route (Ctrl+click routing), takes tools and spares from the hands, worn bags, then the vehicle's floor and crates, and calls the same proc a hand uses (`mend_wall_by()`, `fit_body_by()`, `unbolt_body_by()`, `jack_by()`, `fit_electric_by()`, `wrench_job_by()`, `weld_mend()`, `patch_hole()`, engine `attackby()`, `machine_install_part()`, the drag procs for wheels, engine and seat). Replace a wheel is jack, unbolt, fit the best loose spare within two tiles, lower. A job it cannot do says what is missing and the queue moves on. Stop, being knocked out or walking more than six tiles from the vehicle ends the queue.
- "Everything I can" queues only the jobs the character has the things for now.

## Part 4b: wheel upgrades

`code/modules/1713/machinery/modular_vehicles/vehicle_wheel_upgrades.dm`; probe `tests/vehicle_wheel_upgrades/probe.dm`.

Each wheel or track holds one upgrade (`movement.upgrade`):

| Upgrade | Fits | Benefit | Cost | Recipe |
| --- | --- | --- | --- | --- |
| Snow chains | wheel, by hand, no jack | snow cover slows the wheel 1.1x instead of 1.6x | 1.08x speed and 2x wear on a made road | 2 steel, Automobiles |
| Mud tyre | wheel, jacked corner, wrench | mud, sand and flooded ground 1.2x instead of 1.6x | 1.04x on a made road | 3 rubber, Automobiles |
| Run-flat tyre | wheel, jacked corner, wrench | the first give-out (wear or blast) leaves it at condition 15 instead of broken; the insert is spent | none | 4 rubber, Synthetics |
| Track grousers | track, wrench | half track wear on rough, muddy and snowy ground | none | 3 steel, Automobiles |

A made road is firm ground that is neither rough nor soft (`vehicle_made_road()`). `terrain_speed_factor()` (halftracks.dm) now averages each wheel's `upgrade_ground_factor()`; with no upgrades it gives the same figure as before. `wear_tile()` multiplies by `upgrade_wear_factor()`, `give_out()` asks `upgrade_limp()` first, and `add_wear_overlay()` draws `chains_on`, `mud_on` or `grousers_on`. The wrench picker and the Inspect window's wheel rows (Upgrade / Remove upgrade) take them on and off; the window jacks and lowers the corner itself when the tyre needs it.

Art by Fable 5.2 in `vehicle_maintenance.dmi`: items `snow_chains`, `mud_tyre`, `runflat_tyre`, `grousers`; overlays (4 dirs) `chains_on`, `mud_on`, `grousers_on`.

## Part 4c: car to tank conversions

`code/modules/1713/machinery/modular_vehicles/vehicle_conversions.dm`; probe `tests/vehicle_conversions/probe.dm`.

- **Axis swap** (`swap_axis()`, Inspect window "Axis and turret", 20 s with a wrench): a hand-built car or heavy vehicle that is stopped, engine off, nobody seated (`take_apart_refusal()`) and with at least one corner on a jack changes onto a loose axis of the other kind within two tiles. It is taken apart and assembled round the new axis in the same facing (`assemble()`), keeping name, paint, battery charge, sheet tag and key; the old axis is left where the new one stood. If the new axis will not assemble, the vehicle goes back on its old one. Everything a heavy axis does (2500 weight, crushing, hatch exits, ramming) then follows from its type.
- **Armour plates** (`/obj/item/vehicle_body_part/armour_plate`, 8 steel, Mechanized War): bolt onto open outer sides of a heavy vehicle like body panels, as the stock `c_armoredwall`. The frame records them in `plated`; only those come off again. Mended with steel and a welder like other walls. On a heavy vehicle the Inspect window fits plates first.
- **Turret** (`fit_turret()`, 10 s): a loose built tank turret within two tiles goes on the middle frame, with any loose tank cannon, emplaced machine gun and gunner's, loader's and commander's seats within reach, then `fit_parts()` fits them.
- Art by Fable 5.2: `armour_plate` item state; the fitted plate draws the existing armoured wall.

## Part 5: planes and helicopters (`aircraft/aircraft_maintenance.dm`)

- **Airframe sections:** the airframe damage pool is split into fuselage,
  wings (with nacelles) and tail (`section_damage`); `airframe_damage` stays
  the total, so the hull fails at 150 as before. A group is torn through at 75.
  Worn wings (under 60) lengthen the takeoff roll by a quarter and cap the
  climb at 18; failing wings (under 25) add half and keep her below cruise;
  torn-through wings refuse a takeoff. A weld on a section mends its own group
  first, then the worst. Hits land on the struck section's group; a warhead
  on a random group; a rough landing on the fuselage.
- **Landing gear:** each landing wears the gear: 0.5 on a runway, 1.5 on a
  field, 4 on a rough landing. Worn gear buckles on a rough landing; failing
  gear buckles on any landing off a runway. A welding tool mends it.
- **Propellers and rotors:** each set wears 0.0007 a second of flight (about
  40 hours) and a hit on its section may chip 25. Worn blades fly 10% slower
  and climb a level a tile less; failing ones 25% slower. Broken blades stop a
  plane's engine and bring a helicopter down, and refuse a takeoff. A spare
  propeller (6 wood, Powered Flight) or rotor blades (8 aluminium,
  Rotorcraft) and a wrench swap them on the ground with the engine stopped;
  worn blades taken off come back as a used spare.
- **Canopy:** hits on the cockpit crack the canopy (30%), and a cracked one
  shatters at the next. Whole, it keeps ground fire off the pilot; open, a hit
  on the cockpit can wound them. One glass sheet mends a crack, two refit it.
- **Window:** the Inspect vehicle window covers aircraft ("Ready to fly"),
  with Airframe and Blades and canopy sections and only walled body sides. In
  flight it shows condition only.
- **Art (Fable 5.2):** `vehicle_maintenance.dmi` gained `propeller`,
  `rotor_blades` and `canopy_cracked`; worn and torn skin is
  `airframe_damage.dmi` (`tests/sprites/create_airframe_damage.py`), four of
  each, cut to the section's own sprite; the broken propellers are in
  `lightplane.dmi` with the turning ones
  (`tests/sprites/create_aircraft_skins.py`); `huey_rotor.dmi` and
  `r4_rotor.dmi` gained `rotor_broken` (`scripts/draw_huey.py`,
  `tests/sprites/create_r4_helicopter.py`).
- **Drawing fixes:** headlights, the fuel drip and the jacked corner draw at
  `VEHICLE_EDGE_OVERLAY_LAYER` (11.15), above the roof, so they show from
  outside; wheel upgrade and worn-track overlays are inset to the wheel or
  track sprite.
- Probe: `tests/aircraft_maintenance/probe.dm`.

## Part 5b: gun mounts on jeeps and trucks (`modular_vehicles/vehicle_conversions.dm`)

- Two mounts a car axis takes in place of a tank turret, the way the premade
  technical carries its gun (6 steel each, Automobiles). A heavy vehicle
  takes either.
  - Roof gun mount (`/obj/structure/turret/built/gun_mount`): a hatch ring
    over a sunroof cut in the middle frame. The roof stays on, the frame gets
    `sunroof` (so the gunner can also climb out onto the roof), and the mount
    is centred on the hull.
  - Rear gun mount (`/gun_mount/rear`): a pintle clamped to the back. It goes
    on the rear frame nearest the centre line, centred across the vehicle and
    pushed 14 px back over the tailgate. The whole back row loses its roof
    and becomes an open bed, like a technical's.
- Fitting (Inspect window "Gun mount: Fit", or the turret job) brings a loose
  emplaced machine gun (not a tank cannon) and a gunner's seat from beside
  the car.
- Drawing: the gun at layer 11.3 over the roof, its ring or clamp
  (`sunroof_ring_<heading>`, `gun_mount_rear_<heading>`, one state per
  vehicle heading) at 11.05. At a roof mount the seated gunner is raised to
  11.25 through the turret hook `gunner_seat_changed()` (put back when they
  get up); at a rear mount they stay down in the bed.
- The fitted gun draws as `mounted_<family>` from `vehicle_maintenance.dmi`
  (a pintle-mounted gun, no tripod, 4 dirs by aim): heavy (12.7 mm),
  water (water-cooled), medium, autocannon or gatling (`gun_mount_family()`).
  A roof gunner draws over the gun while it aims north (11.35), so the breech
  does not cover their head.
- A roof gunner shows only from the waist up above the hatch: their
  `water_mask_state()` and `get_water_mask_icon()` use the hard-edged
  `gunner_hatch_mask` (rows 20-31 opaque) from `gun_hatch_mask_state()`.
- The gunner stands inside the vehicle at every gun heading: the turret hook
  `place_gunner_seat()` puts the seat 4 px behind a roof gun (in the hatch)
  or 12 px forward of a rear gun (in the bed), along the vehicle.
- Probe: `tests/vehicle_conversions/probe.dm` (the jeep section).

## Part 6: airships (`naval/air_maintenance.dm`)

- Deck: each `airship_deck` tile has `deck_condition` (0-100). Shots from the
  ground that thud into the deck wear it 15-30 (`air_deck_shot()`), branches
  10 (`air_deck_torn()`). Under 60 it shows `air_deck_worn`; at 0 it is holed
  (`air_deck_holed`): shots from below hit the crew on that tile twice as
  often (`air_deck_crew_hit_chance()`), and `lift_off_refusal()` refuses with
  a holed deck. A bundle of the tile's own planks or frame mends 50 in 3 s,
  on the ground or while she holds position.
- Airscrews: an engine on an airship's deck has `airscrew_condition`. It
  wears 0.0007 a second under way (`craft_hop_wear()` from the engine drive's
  `burn()`, about forty hours to nothing) and a shot hitting its tile chips 25
  one time in four. Push (`craft_push_factor()`): 1, 0.8 under 60, 0.5 under
  25, 0 at nothing. A propeller (`/obj/item/aircraft_blades`) swaps it in 8 s
  with a wrench in the other hand, the engine stopped and the ship held in
  place; the old airscrew is set down if it is not shattered.
- Gas cells keep their rules (cloth patches holes; a wrench takes a cell
  down).
- Window: "Inspect airship" on the helm. Condition (ready to lift off or
  airworthy, still needs, lift), Gas cells (Patch), Engines and airscrews
  (Swap airscrew, Repair), Deck (Mend). Jobs run through
  `/datum/vehicle_jobs/airship`, which walks to the part, takes the tools
  and spares from the hands, bags or her deck and calls the part's own
  `attackby()`.
- Crossing regions: the voyage record carries an optional `wear` list of
  `(dx, dy, deck condition, airscrew condition or null)`.
- Probe: `tests/airship_maintenance/probe.dm`.

## Part 7a: single-object vehicles (`craft/vehicle_upkeep.dm`)

- "Inspect vehicle" on any `/obj/structure/vehicle` opens a Condition and
  Parts window. Each kind answers `upkeep_rows()`, `upkeep_kinds()`,
  `upkeep_needs()`, `upkeep_job(kind, Q)` and `upkeep_job_label(kind)`.
  Jobs run through `/datum/vehicle_jobs/single`, which takes the tool or
  spare from the hands, bags or the vehicle's tile and calls the vehicle's
  own `attackby()`.
- Hooks: base `attackby()` asks `upkeep_attackby()` first; base `do_move()`,
  the bicycle's and the carriage's call `upkeep_step(start)` after a step;
  the motorcycle's `do_vehicle_check()` and the carriage's `do_move()` ask
  `upkeep_move_refusal()`; the bicycle and carriage multiply their step by
  `upkeep_pace_factor()`.
- Bicycle: `wheel_condition` 0.01 a tile (x3 off floors and roads, x2 on a
  bent frame), `chain_condition` 0.008 a tile; worn wheels x1.15 pace,
  failing x1.35; a chain under 25 slips one step in ten. Shots bend
  `frame_condition`. Wrench trues the wheels (+50), oil (2 units of any
  axle oil) restores the chain, hammer straightens the frame (+50). The
  pedal airship also shows its gas bag (cloth patches it).
- Motorcycle: `wheel_condition` as a bicycle's; at 0 it will not move.
  Shots dent the frame (health) and may set `tank_leak` (0.5 units of fuel
  a tile). Wrench, welder, hammer (+1/4 health).
- Carriage: `wheel_condition` 0.008 (x3 rough), `axle_condition` 0.005 (x2
  rough), `harness_condition` 0.006 a tile; worn wheels slow it; any at 0
  stops it. Wood mends wheels, hammer the axle, leather or rope the harness.
- Rafts, canoes and boats: shown (hull, lashings, soak, bilge, sail, fuel,
  motor) with buttons that call their existing upkeep.
- Region crossings carry `upkeep_record()` (bicycle record element 4,
  motorbike `upkeep`, wagon extra `upkeep`).
- Probe: `tests/vehicle_upkeep/probe.dm`.

## Part 7b: trains (`1713/train_inspection.dm`)

- "Inspect train" on any car opens one window for the whole train: a
  Condition section and one section per car, front first. An engine stands
  for its own body sections (`inspect_cars()`).
- Nothing new wears. The rows and jobs come from `train_servicing.dm`:
  `service_needs()` (job kinds) and `service_rows()` (label, value, tone,
  job). Axle boxes and brake shoes on every car; mileage on an engine; fire
  clinker and boiler scale on a steam engine.
- Jobs (`/datum/vehicle_jobs/train`): oil (an open vessel of axle oil),
  bearing (a wrench), shoes (brake shoes, handbrake off), overhaul (a wrench
  and 10 iron or steel or 5 Inconel, in an engine shed bay), fire (a fire rake,
  over an ash pit: the worker is walked onto the firebox door tile) and
  washout (fire dropped, boiler cool, beside a water crane or tower). Each
  calls the car's own `service_use()` or `wash_out_by()`, so the timings and
  messages are the existing ones.
- Shed, ash pit and water tower rules stay: they are a real reason (lifting
  gear, a pit, a hose), not a workshop requirement.
- Probe: `tests/train_inspection/probe.dm`.

## Part 7c: ships (`naval/hull_inspection.dm`)

- "Inspect ship" on the tiller of a commissioned hull opens a Condition,
  Hull and Sails window. Rows come from the hull ledger: each open hole,
  the bilge, seams, deck, bottom fouling and every mast worked from her deck
  (`duty_masts()`). "Shipshape" is Yes when `duties()` is empty.
- Nothing new wears. `hull_duties.dm` gains `caulk_due()`, `swab_due()`,
  `scrape_due()`, `splice_due()` and `hull_swab_ready()`; `hull_rigging.dm`
  gains `sail_mend_cloth_ok()`, so the thresholds stay with the ledger.
- Jobs (`/datum/vehicle_jobs/ship`) call the existing procs: patch
  (`hull_patch()`, wood and a hammer, from a deck tile beside the hole),
  bail (`hull_bail()`, an empty bucket, from a wet plank), caulk
  (`hull_caulk()`, tarred oakum and a chisel or hammer, lying still), swab
  (`hull_swab()`, a mop or bucket with water), mend sail and splice (the
  mast's own `attackby()` with cloth or rope). Scraping her bottom and
  trimming sails taken aback are shown, not queued: they need her laid in
  the shallows or a hand on the mast.
- `reach_tile()` moved to the base `/datum/vehicle_jobs` for jobs that need
  the worker on a given tile (firebox door, deck plank).
- Probe: `tests/naval_carrier/inspect_ship_probe.dm`.

## Part 8a: spacecraft (`space/spacecraft_upkeep.dm`)

- "Inspect spacecraft" on the orbital helm opens Condition, Propulsion, one
  section per module and Solar wings.
- Thrusters (new, `thruster_condition` on the helm, saved): wear 0.2 per
  unit of propellant burnt, on the chart (`craft_drive/spacecraft/burn()`)
  and on her thrusters (`thrust_one()`), about a quarter for a full tank.
  Below 50% a push costs more, up to 1.5x at 0. Wear never strands her.
  A welder with 2 steel sheets in the other hand, used on the helm, refits
  them by 50 points, only while she lies off a station or site.
- Breaches already exist (debris and meteors) and are sealed from inside
  with a habitat sealant; the job walks the worker to a floor tile beside
  the hole. Hatches take damage from hits (door health); a welder with a
  steel sheet in the other hand welds 300 health back.
- Scrubber sorbent and solar wing wear (orbit_wear.dm) are shown, with
  "Fit cartridge" and "Replace cells" jobs calling their own `attackby()`.
- Probe: `tests/orbit_world/spacecraft_upkeep_probe.dm`.

## Part 8b: landers and rockets (`space/lander_upkeep.dm`)

- Landed landers gain `leg_condition` and `bell_condition` (saved). Each
  landing wears legs 10 and bell 15; a rough landing (the flight's existing
  `rough` flag) wears them 80 and 60. Below 25 either keeps the lander from
  lifting off (`deorbit_refusal()` asks `upkeep_lift_refusal()`). Mend where
  it stands: two steel sheets and a wrench brace the legs (+40), two steel
  sheets and a welder reline the bell (+40), an engine overhaul kit makes the
  bell like new. Nothing wears while it sits.
- "Inspect lander" shows legs, bell, ascent propellant, power and oxygen and
  queues the mends (`/datum/vehicle_jobs/lander`).
- "Inspect rocket parts" on a launch stand lists the rocket sections within
  two tiles with condition, flights and inspection, and queues the existing
  repair (steel, overhaul kit, cloth via `rocket_chute_cloth_ok()`) and
  inspection (a wrench) from `rocket_reuse.dm` (`/datum/vehicle_jobs/rocket`).
  "Fix everything I can" repairs before it inspects.
- Probe: `tests/lander_upkeep/probe.dm`. The orbit world probe's two cargo
  rocket failures are pre-existing on master.

## Hitting people, alarms and siphoning

- **Bodies** (`vehicle_hits.dm`): `hit_body()` works out the force from the gear and the weight (`hit_force()`, 1 for a car in first gear) and `mob/living/vehicle_blow()` turns it into a stagger, a knock-down or being run over. `clear_way()` then moves the body, or a loose item, beside the vehicle's lane, because whatever is on a frame's tile rides along. Cars, tanks and ships call it, also when they turn over somebody; motorcycles and carriages share the stagger and the knock-down. Nothing that is hit is deleted.
- **Car alarm** (`vehicle_theft.dm`): `break_in()` is called wherever glass gets broken by hand. `ring_alarm()` repeats on a timer until the time is up, the engine runs or the battery is flat.
- **Siphoning** (`vehicle_theft.dm`): the verb **Siphon Fuel**, and in an Outbreak world also a click with an open vessel. Both call `vehicle_siphon()`.
