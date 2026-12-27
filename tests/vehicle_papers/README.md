# Vehicle papers

`probe.dm` is a native probe for `code/modules/craft/vehicle_papers.dm`: a
premade car as a craft with an axis body, its papers read in a vehicle's
words, registering, the lock on the steering wheel for strangers, forced
controls, crew roles, the lock on its turret guns, saving the papers and the name on the axis, the list
of a party's vehicles, giving a vehicle up and a destroyed vehicle.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/probe.dm 300

It expects `"failures": 0`. No client connects, so the menus, the timed
forcing of the controls and the right-click verb are not exercised; the
probe calls `papers_action()`, `papers_allow()` and `papers_steer()`
directly.

## Vehicle assembly (`assembly_probe.dm`)

A native probe for `code/modules/craft/vehicle_assembly.dm`: the survey's
refusals (no frame under the axis, a single row, an L, too long), a 2 by 3
bed assembled facing north with its parts fitted in one step, a second bed
laid against it staying its own vehicle, driving and turning left and right,
the same for beds facing east, south and west, an engine fitted after
assembly, and taking a vehicle apart and assembling it again. It then
builds a boat of ship frames: refused on dry land, a car axis not taking ship
frames, a hull with a wheel and a mast assembled facing east, moved, turned,
taken apart and assembled again. Last it builds a tank with a built turret
(`code/modules/craft/vehicle_turret.dm`): what an empty turret needs, the
cannon and seats on its tile taken in at assembly, a seat fitted later, one
emplaced machine gun fitted beside the cannon (a second one riding along loose
on the frames), the turret riding along, the styles by age, and everything set down again when
the tank is taken apart, and a turret armed with only a machine gun.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/assembly_probe.dm 300

It expects `"failures": 0`. No client connects, so the axis menu is not
exercised; the probe calls `assemble()`, `fit_parts()`, `take_apart()`,
`do_move()` and `do_matrix()` directly.

## Vehicle sheets (`sheet_probe.dm`)

A native probe for `code/modules/craft/vehicle_draught.dm` and
`vehicle_draught_checks.dm`: the four ready-made sheets pass their checks and
read back from their design codes, bad codes are refused (tiles not filling
the size, an engine too big, an unknown part, a 2 wide plane, an airframe
section on a car axis), each `vehicle_sheet` check fires (no frame, no
engine, a bare corner, a wheel off the corners, a tiny engine, no tank, no
seat, two seats, a pilot out of the wing row, a turret on a plane), every
key has a part description, a field car laid out by hand around an axis with
the sheet clipped to it is compared tile by tile (a missing seat and tank
named, everything laid out front to the north), a heavy axis refuses the
light axis's sheet, and the assembled car is drawn back onto a sheet tile for
tile. Last it compares the sheet's figures (`vehicle_figures.dm`) with the
built car: tank, burn, starting fuel, running time and top gear, the heavy
axis's top gear, a truck's cargo, a sheet with no tank, a great engine on a
small tank, and a plane's flight time, pace and takeoff roll.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/sheet_probe.dm 300

## Sheets built in a workshop (`sheet_works_probe.dm`)

A native probe for `code/modules/craft/vehicle_sheet_works.dm`: the
automobile workshop takes light and heavy axis sheets and the hangar plane
sheets, each sending the other kind to the right press; a sheet costs its
parts with the corner wheels from the wheel stock and 10 cable; an empty
press names what it lacks, a sheet that fails its checks and a loose item in
the bay are refused; the field car is assembled front to the north from its
front left corner with its engine, an empty tank, four wheels and a key, the
stock is spent and the car draws back onto its sheet tile for tile; a tank
sheet needs Mechanized Warfare and is built with its turret; the hangar
builds the light plane sheet and the helicopter (Rocketry, 7x7, empty tank,
key); a sheet press holds 1000 steel and the shipyard office the carrier's
400.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/sheet_works_probe.dm 300

## Sheets built piece by piece (`sheet_projects_probe.dm`)

A native probe for `code/modules/craft/vehicle_sheet_projects.dm`: the
automobile workshop lays the field car sheet down as a jig over every tile,
costing what the one-go build does; nothing else starts meanwhile; each paid
piece is set in the bay (the first steel frame in the back row), the axis
stands with the sheet clipped and what the press set down assembles into the
car; abandoning stacks only the part payment. The submarine pen offers the
Scout and the Explorer piece by piece, takes a submarine sheet over open sea
(and refuses a car sheet, as the workshop refuses a submarine one), floats
her fifteen sections, stands her controls in the stern and what it set down
assembles into a Scout with her diesel, tank and helm.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/sheet_projects_probe.dm 300

## Tank crew instruments (`tank_crew_probe.dm`)

A native probe for `code/modules/1713/machinery/modular_vehicles/tank_crew_hud.dm`,
`code/_onclick/hud/hud_tanks.dm` and the turret fixes in
`code/modules/1713/siege/turret.dm`: a hand-assembled tank with a built turret,
a cannon, a machine gun and all three turret seats. Which seat is which
station (a pilot's seat is none); the driver's fuel, engine, hull and track
readings and tiles; a battered and a breached wall and a broken track on the
diagram and in the notes; the gun's bearing against the hull; the aim range
held between 5 tiles and the selected weapon's reach; the breech tile and
button (a stranger is refused, the round comes out at the gunner's feet); a
trigger with no weapon let go; the loader's rounds in racks; the commander's
crew lamps; panels swapped and taken down when seats change or a crewman is
knocked out. HUDs are built without a client, and the fixture runs no timer
subsystem, so the batched redraw is called directly.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/tank_crew_probe.dm 300

It expects `"failures": 0` (43 checks).

## Vehicle weights (`weights_probe.dm`)

A native probe for `code/modules/1713/machinery/modular_vehicles/vehicle_weights.dm`
and the sheet's weights (`code/modules/craft/vehicle_draught.dm`): an engine
weighs by its size and a tank by its fuel; every part a sheet draws weighs on a
frame (or inside a plane's section) what the sheet says; each ready-made sheet,
built and filled, weighs what its sheet says and moves with every seat filled;
and every model the automobile workshop and the hangar build, and every premade
vehicle, still moves fuelled with every seat taken.

    python3 tests/ecology_spawning/run_linux.py . tests/vehicle_papers/weights_probe.dm 600

It expects `"failures": 0`.

## Balance (`balance_probe.dm`)

A native probe for `code/modules/craft/design_balance.dm`: bare frames
balance in the middle and the note marks that tile, a car with its engine,
tank and seat down one side is warned it can tip, a hull with cannon down
one side lists to port, torpedo tubes down column 1 list a submarine to
starboard, and an airship with her weight at the bow and her gas cells aft
hangs bow-down. Every ready-made vehicle sheet, ship, submarine and airship
draws no balance warning.

    pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <byond>/bin -Probe tests/vehicle_papers/balance_probe.dm

## Phase 0 GC & Phase 2 1:1 bulk-vs-modular parity (`parity_probe.dm`, `test_parity.py`)

`test_parity.py` checks the offline source contracts (`vehicle_parity` CI suite).
`parity_probe.dm` is the native probe verifying Phase 0 GC/bug fixes (`frame/Destroy`,
`axis/Destroy`, wall table inversion, heavy roof hatch icons, carried cargo dir)
and Phase 2 1:1 parity across hand-built, sheet-built, workshop, works,
autoassembler, hangar, submarine and extraction codec-roundtripped vehicles:

    pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <byond>/bin -Probe tests/vehicle_papers/parity_probe.dm

It expects `"failures": 0` and `"runtime_error": 0`.
