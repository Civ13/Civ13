# Vehicle sheets

A ship's draught (`/obj/item/ship_draught`) can carry a land vehicle or a plane
instead of a ship or a submarine: kind `CAR` in `draught_kinds`
(`code/modules/naval/draught_kinds.dm`), datum `/datum/vehicle_draught` in
`code/modules/craft/vehicle_draught.dm`.

## The sheet

- Axis: `car` (light axis, 800), `heavy` (heavy axis, 2500) or `plane`
  (airframe controls, 800; a twin's wings bear 1400 at 4 long and 100 more
  for each section past that, `aircraft_twin_wing_load()`).
- Size: land vehicles 2 to 5 tiles each way (`VEHICLE_DRAUGHT_MIN`/`MAX`);
  planes 3 wide and 3 to 6 long, or 5 wide (a twin) and 4 to 6 long
  (`AIRCRAFT_MAX_LENGTH`), as the airframe assembly allows
  (`aircraft_airframe_size_ok()` in `aircraft_assembly.dm`). A twin longer
  than 4 repeats its fuselage row, as the hangar's airliner does.
- Engine: one of the engine maker's kinds (`vehicle_draught_engines`) and a
  size in cc within its limits. Its power is `initial(maxpower) * cc / 1000`.
- Tiles `"col,row"` (column 1 the vehicle's left, row 1 its front): a frame
  (`s` steel, `w` wood, `a` airframe section), a mover under it (`W` wheel, `K`
  track) and one part on it (`E` engine, `Y M T X` fuel tanks, `D` driver's or
  pilot's seat, `G L C` crew seats, `U` turret with tank cannon and gunner's
  seat, `H` cargo hold; on a plane also `R` aircraft rocket pod and `P` crop
  duster hopper, "hung" stores drawn on a wing section, and `F` flare
  dispenser and `J` ejection seat, "fitted" inside the airframe).
- Weight is reckoned the way `frame/total_weight()` weighs an assembled
  vehicle (`modular_vehicles/vehicle_weights.dm`): 5, plus the axis, plus 10
  and each object's `vehicle_carried_weight()` on each frame, plus 40 for each
  seated crewman. Most objects weigh `w_class * 2`; an engine weighs 10 per
  1000 cc (`engine_vehicle_weight()`), a fuel tank adds 0.1 per unit of fuel in
  it (`liquid_vehicle_weight()`), a cargo hold or crate adds what is packed in
  it, a turret adds its fitted guns and a plane's section the stores hung under
  or fitted inside it. The sheet reckons its tanks full ("fuelled"). Fitted
  wheels lie inside their frames and weigh nothing. Only what is filed on a
  frame's tile counts, so a vehicle moving by pixels is not weighed twice
  mid-step. `tests/vehicle_papers/weights_probe.dm` checks every part, every
  ready-made sheet and every workshop, hangar and premade model.

Design code: `C13CAR/1/<name>/<axis>/<engine>/<cc>/<width>/<length>/<col,row,frame,mover,part>;...`
with `-` for none (`DESIGN_CODE_CAR_MAX`).

## Figures

`code/modules/craft/vehicle_figures.dm`: `figures(pilot)` returns rows of
label, value and hint that the window's Figures panel lists and
`summary_text()` prints, for a full tank, a seated crew and no cargo beyond
the allowance.

- Fuel tank: the units the engine's tank holds (`fuel_capacity()`). An engine
  draws from one tank, so several are reckoned on the smallest.
- Starting: `engine_start_fuel()`, the units the tank must hold for a start.
- Land vehicles: fuel economy in units a 100 km (`tile_burn()`, the built
  vehicle's `drive_fuel_per_tile()`; see [vehicle fuel](vehicle-fuel.md)),
  what the idling engine sips an hour (`engine_fuel_per_second()` at
  `ENGINE_IDLE_POWER_SHARE`), how long a full tank lasts driving in top gear
  (`drive_seconds()`) and idling, top speed from the axis's top gear (the
  speed ladder, or `"gears"` in `vehicle_draught_axes` for the heavy axis)
  and the range that gives.
- Planes: burn a minute in low flight and at cruise (`aircraft_flight_burn()`
  on `aircraft_airframe_thrift()` at the flight pace, plus
  `aircraft_running_burn()`), flight time on a full tank
  (`aircraft_endurance_seconds()`, the same proc behind the pilot's endurance
  message at liftoff), takeoff roll on a runway and on open ground
  (`aircraft_airframe_extra_roll()`), speed (`aircraft_flight_interval()`)
  and range at cruise. A pilot with Aviation & Rocketry sees the lower burn
  their training gives.
- Cargo: 20 items for each hold.

Every figure calls the proc the built vehicle uses; the probes build the
vehicle and compare.

## Checks

Kind `vehicle_sheet` (`vehicle_draught_checks.dm`, framework in
[design-checks.md](design-checks.md)): errors for an unfilled rectangle, no
engine, no fuel tank, no driver's seat, a bare corner, a weight the axis or
engine cannot move, a turret on a plane, a store or fitting on a land
vehicle, a hung store off the wings (`wing_cell()`, which asks
`aircraft_section_type()`); warnings for a second flare dispenser or ejection
seat; warnings for extra engines, tanks or
seats, wheels off the corners, a pilot out of the wing row, tracks on a plane,
a crew that would stall it, a turret on wood, a plane with under 90 seconds of
low flight on a full tank, an engine whose start needs over half the tank
(an error when it needs more than the tank holds); notes for fuel, how long a
full tank lasts, mixed wheels and tracks, a turret with no loader and cargo
capacity. The part book covers every
axis, frame, mover, part and engine key plus the eraser.

## Building and drawing

- Using a vehicle sheet on a loose axis of the sheet's kind clips its code to
  the axis (`vehicle_sheet_code`, saved). The axis's survey report then
  compares the frames laid around it with the sheet in each facing whose
  rectangle matches and lists what the best one still lacks; "Assemble it"
  offers that facing first. "Unclip the sheet" removes it.
- "Draw its lines" at an assembled land vehicle's or plane's axis, with a
  blank sheet of paper in hand, draws it on a new sheet
  (`vehicle_draught_survey()`).

## In a workshop

`code/modules/craft/vehicle_sheet_works.dm`: using a vehicle sheet on a press
asks whether to build it now from the press's stock (below) or piece by piece
in the bay, as a slipway builds a ship ([piece-projects.md](piece-projects.md),
"From a sheet"). The automobile workshop takes `car` and
`heavy` sheets and the aircraft hangar `plane` sheets (`sheet_axes()`); the
shipyard office, submarine pen, rover bay and private workshop take none (the
submarine pen takes submarine sheets, piece by piece).

- The press refuses a sheet whose `vehicle_sheet` checks report an error, one
  of another axis (naming the right press), one it lacks research for
  (Mechanized Warfare for a turret or tracks, Aviation & Rocketry for a
  twin's wings, and the hand recipe's research for each store or fitting:
  Missiles for a rocket pod or flare dispenser, Crop Breeding for a hopper,
  Aviation & Rocketry for an ejection seat), a piece-by-piece project in the bay, a bay that is not
  clear, or stock it lacks (`sheet_refusal()`).
- Cost (`sheet_costs()`): the sheet's `costs()`, with the corner wheels taken
  from the wheel stock in place of their steel, no cost for movers off the
  corners (they are not made), and 10 cable. A sheet press holds up to 1000
  steel (`stock_cap()`); every press holds at least enough for its dearest
  model.
- It needs the `max(width, length)` square northeast of the press clear and
  builds the vehicle front to the north, its front left corner on the
  square's north-west tile, then assembles it as a hand builder would
  (`assemble()`), with empty tanks and a key. It draws 20 power for the
  usual assembly time.
- Once a plane stands, `fit_sheet_stores()` puts each store and fitting where
  a hand would by using it on the section: a rocket pod (empty) or hopper
  under the wing it is drawn on, the flare dispenser inside its section and
  the ejection seat inside the pilot's. Assembling by hand from a clipped
  sheet leaves them to be fitted by hand, and the survey does not ask for
  them. "Draw its lines" draws a hung store and a flare dispenser back; an
  ejection seat shares the pilot's section, which draws as his seat.

The aircraft hangar also builds the UH-1 helicopter (`"Helicopter"`, Rotorcraft,
a 7x7 square) from `aircraft_huey_layout`.

Test: `tests/vehicle_papers/sheet_works_probe.dm`.

## Breaking a vehicle down

`code/modules/craft/vehicle_breakdown.dm`: every press offers "Break down the
<name> for parts" for each vehicle lying wholly in the square northeast of it
(`breakdown_bay_side()`: the larger of its biggest model and
`VEHICLE_DRAUGHT_MAX`; `AIR_DRAUGHT_MAX` at the airship yard, which also takes
airships by their helm). A Yes/No dialog (default No) says what goes back
and how long it takes.

- Cost (`breakdown_cost()`): a press model by `costs(name)`, any other land
  vehicle or plane by `sheet_costs()` of its survey, an airship by her sheet's
  `costs()`. A vehicle that cannot be surveyed is refused.
- Back: that cost times the average condition of its parts
  (`breakup_part_condition()` in `naval/berth_breakup.dm`), rounded down, into
  the press's stock.
- Parts (`vehicle_breakdown_axis_part()`): the axis's components and the
  anchored vehicle parts, engines, seats, turrets, tanks, holds, boots and
  lamps on its frames; for an airship, her deck, gas cells, helm, engine,
  tanks and bomb hatches. Loose things, boot and hold contents and bodies are
  set down by the press. Other anchored things on the tiles (cables) stay.
- Who: a keyed vehicle needs its key in hand; an airship registered to a
  party needs a member or her captain; otherwise a Discord-verified player.
  It must be stopped, engine off, nobody alive aboard.
- Time: half the press's assembly time (`trade_time()`, mechanic).

Tests: `tests/vehicle_papers/sheet_works_probe.dm` (car),
`tests/airship_sheets/probe.dm` (airship).

## The window

`code/modules/craft/vehicle_designer.dm`: "Draw a vehicle on the sheet", "Draw
a tank on the sheet" or "Draw a plane on the sheet" on a blank draught (the
same window, opened on the light axis, the heavy axis or the airframe
controls with that kind's ready-made sheet), or "Draw on the sheet" on a
vehicle sheet. The page is
`vehicle_designer_page()` with its data at `@@DATA@@` (contract in the file
header); every change is sent as a code and answered with `carStats`,
`carFigures`, `carChecks` and `carStatus`.

Tests: `tests/vehicle_papers/sheet_probe.dm`, `tests/aircraft/engine_start.dm` (the kit plane's sheet against the pilot's liftoff figure), `tests/vehicle_papers/sheet_works_probe.dm`, `tests/ship_draught/test_design_checks.py`.

## Assembly line bays and prefab kits

The assembly line bay (`/obj/structure/assembly_line_bay`) and the four prefab kits (`/obj/item/prefab_subassembly_kit/{powerpack,body_kit,precast_wall_panel,turret_ring}`, `code/modules/assembly/assembly_industrial.dm`) are craftable from `config/crafting/material_recipes_global.txt` (steel; Automobiles, and Mechanized Warfare for the turret ring, mapped in `research_node.dm`). Players load stacks and prefab kits into the bay, choose a `C13ASM/2` preset or paste a `C13ASM/2` code, and run or inspect the line from its menu or `ASSEMBLY_LINE` display. Taking the bay apart refunds hopper stock onto the floor. Fitting kits directly onto existing in-world vehicles is not wired up yet. See [assembly-core-civ13.md](assembly-core-civ13.md).

