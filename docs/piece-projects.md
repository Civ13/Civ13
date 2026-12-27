# Piece-by-piece projects

Code: `code/modules/1713/piece_projects.dm` (plans) with
`code/modules/naval/slipway.dm` (ships) and
`code/modules/1713/machinery/modular_vehicles/vehicle_projects.dm` (cars and
planes). Tests: `tests/naval_carrier/slipway_probe.dm` and
`tests/vehicle_projects/probe.dm`.

## Plans

A `/datum/piece_plan` is a list of stages. Each stage has a number of pieces,
a material cost per piece, the part of the vehicle it builds and a name for
one piece. `next_piece()`, `still_needed()`, `stage_progress()` and
`progress_text()` take the number of pieces done and what has been paid
towards the next piece; `piece_pay()` takes what a held stack can pay. A
holder keeps only three plain vars (the plan's name, pieces done and paid),
so a half-built project saves without any save code.

Ship designs (`/datum/slipway_design`) are piece plans with the berth looks;
see [slipway.md](slipway.md).

## Cars and planes

The automobile workshop and the aircraft hangar (`piece_projects` TRUE; the
shipyard, rover bay and extraction workshop keep only the one-go assembly,
and the submarine pen builds piece by piece only from sheets, below) offer "Start a MODEL piece by piece" for every model. The
plan is made from the press's own `costs(model)`, so it costs exactly what a
one-go assembly does:

| Stage | Pieces | Cost per piece |
| --- | --- | --- |
| Chassis / Airframe | 2 | a fifth of the steel |
| Wheels / Landing gear | 4 | 1 wheel |
| Engine | 1 | the rest of the steel, all the cable |
| Bodywork / Skin | 2 | a fifth of the steel |
| Windows / Canopy | 1 | all the glass |
| Seats | 1 | all the cloth |

The automobile workshop also builds works vehicles
(`code/modules/craft/vehicle_works.dm`, `works_vehicle_specs`): a cargo
truck, a double-decker bus, scout, field and armoured cars, a tankette, a tracked carrier and
light, medium, heavy and main battle tanks.
They are projects only (`one_go(model)` is FALSE, so the one-go menu and
`assemble_for()` leave them out). Each spec names an existing body layout,
its square, its cost, the steel that is turret and gun, and the research it
needs beyond the press's own (none for the truck, scout car and field car,
Modern Armor for the main battle tank, Mechanized Warfare for the rest,
checked when the project starts). Tracked models have a Tracks stage in
place of Wheels (4 pieces, 1 craftable tank track each) and no windows;
tanks end with a Turret stage of 70 steel. A tank's turret is the craftable
`/obj/structure/turret/built` with the craftable tank cannon and a gunner's
and a loader's seat, fitted by `works_fit()`, and every works vehicle is
`hand_built`, so its owners can restyle the turret, refit it or take it apart
from the axis menu (craft-core.md "Vehicle assembly"). `workshop_layout_part()` leaves
out a map layout's free extras for every press model: tanks are empty, shell
racks are empty, and loose guns, ammunition, supply crates, hull gunner
seats and radios are not made.

The bus is the one "oversize" spec: it needs a 5x5 bay when its project
starts, but `largest_model_size()` leaves it out, so a press can still be set
up where only the usual 4x4 bay fits. Its upper deck is the raised roof deck
of `vehicle_decks.dm`, reached by the `/obj/structure/vehicle_stairs` inside
it (`carparts/bus.dm`).

| Model | Square | Steel | Glass | Cloth | Cable | Running gear |
| --- | --- | --- | --- | --- | --- | --- |
| Scout car | 3 | 50 | 4 | 4 | 10 | 4 wheels |
| Field car | 3 | 90 | 6 | 4 | 10 | 4 wheels |
| Cargo truck | 4 | 80 | 8 | 6 | 10 | 4 wheels |
| Double-decker bus | 5 | 110 | 14 | 10 | 12 | 4 wheels |
| Armoured car | 3 | 120 | 0 | 4 | 10 | 4 wheels |
| Tankette | 3 | 140 | 0 | 4 | 10 | 4 tracks |
| Tracked carrier | 4 | 180 | 0 | 6 | 12 | 4 tracks |
| Light tank | 4 | 220 | 0 | 4 | 12 | 4 tracks |
| Medium tank | 4 | 300 | 0 | 6 | 14 | 4 tracks |
| Heavy tank | 4 | 380 | 0 | 6 | 14 | 4 tracks |
| Main battle tank | 4 | 460 | 0 | 6 | 16 | 4 tracks |

Stacks are paid by hitting the press or any part of the vehicle in the bay;
wheels and tank tracks are dragged onto either. A piece takes 3 seconds of work and needs no
power. Anyone may work on it; the project needs the press's research.

The bay shows `/obj/structure/vehicle_project_part` objects, one per cell of
the vehicle (never saved, rebuilt by `update_project_frames()` after every
piece and in `after_load()`): an assembly jig, then the bare chassis or
airframe floor, then the finished body seen from outside, with the wheels,
engine and tank, seats and plates as they are fitted. Each stage covers the
vehicle from the back row to the front. The cells and parts come from the
same layout the press assembles (`project_layout()`: the premade car's
`tocreate` or the light plane's layout).

A model whose cost names `wood` or `aluminium` (the hangar's planes) pays its
frame and skin stages in that material, a quarter of it per piece, and its
engine in steel (`vehicle_project_hull()`); every other model pays all three in
steel. The trainer and light plane have wooden airframes; the cabin, cargo and
twin-engine planes have aluminium ones (docs/aluminium.md).

When the last piece is fitted the press offers "Roll out". Roll-out clears
the jig, draws 20 power like an ordinary assembly, credits the plan's
materials to the stock and runs `complete_assembly()`, so the car gets its
keys and the plane its empty tank exactly as in one go. If the assembly
fails the materials are taken back off the stock and the jig returns.
Abandoning takes the project apart and stacks every material spent on it,
fitted pieces and what was paid towards the next one, by the holder
(`spent()`, `piece_refund()`), as at the slipway. A slipway building a ship's
draught gives back only what was paid towards the next piece, since her built
floors and fittings stay standing on the berth.

## From a sheet

`code/modules/craft/vehicle_sheet_projects.dm`: the presses build their sheets
the way the slipway builds a ship's draught (`naval/slipway_draught.dm`), each
piece a real thing set in the bay as soon as it is paid.

- Using a vehicle sheet on the automobile workshop or the aircraft hangar asks
  "Now, from the stock" (the one-go build in vehicle-sheets.md) or "Piece by
  piece". A submarine sheet on the submarine pen is always laid down piece by
  piece, and the pen's menu offers "Lay down the Scout / Explorer piece by
  piece" from their example sheets (`sheet_project_examples()`).
- `sheet_project_refusal()` asks what a one-go build asks (the right press,
  the sheet's checks, the research) and the bay square clear, open deep sea at
  the pen. Nothing else can start while a sheet is laid down.
- The plan (`/datum/piece_plan/sheet`, `order` holds each piece's place):
  a car or plane takes its frames kind by kind from the back row to the front,
  then its axis with the sheet clipped (where a one-go build puts it), its
  corner wheels (dragged on, as the wheel stock is for one go) or tracks, the
  engine and 10 cable of wiring, every other part kind by kind and its stores
  last. A submarine takes her hull sections stern to bow (6 steel), her
  controls with the sheet clipped and her stern tank (56 steel), a marine
  diesel (20 steel, 10 cable) and her fittings. The car's plan costs exactly
  what the one-go sheet build does.
- A jig (`vehicle_project_part`, never saved) marks each cell whose frame or
  section is not in yet. Stacks are paid at the press or at the jig, and
  wheels dragged onto either, through the same `project_add()` as model
  projects.
- "Roll out" ("Launch" at the pen) draws 20 power for the usual assembly time
  and calls the axis's own `assemble(NORTH)`, as a hand builder does; a plane's
  stores are then put inside her. If a piece went missing the assembly says
  what is wrong and the project stays, so it can be fitted by hand.
- "Abandon" stacks what was paid towards the next piece; the pieces built
  stay in the bay, as at the slipway.
- The press saves `sheet_project` (the design code) with `project_done` and
  `project_paid`; the pieces save as ordinary objects.

## Houses

A house plan compiles to the same kind of plan: `plan.staged_piece_plan()`
(`assembly_cross_domain.dm`) returns a `/datum/piece_plan` whose stages are the
floors, the walls and pieces, the roofs and the furnishings, with the costs of
the house part tables. `piece_pay()`, `stage_progress()` and `spent()` work on it
as on any other plan; nothing builds a house from it in the world yet.
Test: `tests/vehicle_papers/sheet_projects_probe.dm`.
