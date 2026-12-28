# Mechanical power

`code/modules/1713/mechanical_power.dm`, sprites
`icons/obj/mechanical_power.dmi` (drawn by
`tests/sprites/create_mechanical_power.py`), suite `tests/mechanical_power`.

## The drive

A prime mover (`/obj/structure/workshop_machine/mover`) drives the fastened
workshop machines and hoists within one tile of it, and through transmission
parts (below) the machines beside those parts. There is no network object, no
process and no list of movers: a machine calls `driven_time(base)` when it
starts a step, which asks `mechanical_drive_factor(src)`. That walks
`mechanical_drive_load(src)` from what stands around the machine at that moment
(bounded at 64 movers and parts) and returns
`1 - (1 - best) * min(1, strength / draw)`: the best share among the turning
movers joined to it, closing on hand time when the machines on that drive draw
more than the movers' summed strength. Movers update their own icon when asked
or examined.

Strength (`current_capacity()`): treadwheel 1, horse gin 2, mill wheel 3 (4 on
a mill race), windmill 1/2/3 in light/moderate/strong wind. Draw
(`/obj/structure/var/drive_draw`, set in `transmission.dm`): 1 for the
potter's wheel, mason's saw, cement mixer, shear legs and cranes, wire bench,
drill press, hand pump and hydraulic monitor; 2 for the trip hammer, rolling
mill, stone crusher, water stamp mill and blast furnace. A caller that draws
nothing itself (a lift turf) counts as 1. Players see strength and draw as
power, half a kilowatt a unit (`MECHANICAL_KW_PER_STRENGTH`).

## Torque

Figures shared across files live in `code/__defines/mechanical_power.dm`.
Every turning mover also gives the drive torque (`current_torque()`, Nm;
`drive_torque`, or 800 Nm a unit of strength when unset), and every driven
structure needs a minimum torque before it turns at all
(`drive_min_torque()`: `drive_torque_min`, or 400 Nm a unit of draw when
unset). `mechanical_drive_load()` sums the turning movers' torque, caps it at
the weakest transmission part's `max_torque` (the run slips past that), then
walks the drive outwards from the movers (`mechanical_drive_order()`): each
driven structure in reach takes its minimum torque while enough is left, and
one that cannot get it stalls, draws no power and gets a factor of 1. The
result is a list indexed by the `DRIVE_LOAD_*` defines. Movers, shaft parts
and every driven structure (through `/obj/examine`) show the drive's torque,
power, slipping and stalls (`mechanical_drive_report()`).

| Mover | Torque |
| --- | --- |
| Treadwheel | 600 |
| Counterweight drum | 500 |
| Horse gin | 1,600 |
| Mill wheel | 2,000 x `water_head()` (0.75 low water to 1.5 flood), +800 on a mill race; strength scales the same way |
| Windmill | 500 / 1,000 / 1,800 in light, moderate, strong or gale; a brake by hand or a lever's cord; sails wear twice as fast turning in a gale |
| Stationary steam engine | 6,000 |

| Driven structure | Minimum torque |
| --- | --- |
| Potter's wheel, cam drum | 100 |
| Hand pump | 150 |
| Mason's saw, wire bench | 200 |
| Drill press, bellows, Archimedes screw | 300 |
| Shear legs and cranes, lift turfs | 400 |
| Cement mixer, hydraulic monitor, hopper machines | 500 |
| Blast furnace | 600 |
| Trip hammer, water stamp mill | 900 |
| Threshing machine | 1,000 |
| Stone crusher | 1,200 |
| Rolling mill | 1,500 |

Shaft ratings (`max_torque`): wooden line shaft, clutch and gear box 2,500;
rope drive 4,000; iron line shaft 12,000; steel line shaft 40,000.

## Engine torque and the belt pulley

Every `/obj/structure/engine` has a torque curve (`engines.dm`):
`rated_rpm` (crankshaft speed at full power), `peak_torque_rpm` (0 for
engines strongest from a standstill) and `torque_rise`. `engine_torque(rpm)`
gives 9549 x kW / `rated_rpm` at rated speed, that times `torque_rise` at the
peak, eases to 70% of peak toward a standstill below the peak, and falls to
nothing a quarter past rated speed. External engines use their warmed-up
power (`engine_rated_power()`). Examining an engine shows its peak torque,
full-power torque and what it gives a line shaft.

| Engine | Rated rpm | Peak torque at | Rise |
| --- | --- | --- | --- |
| Steam (and traction, 2.2) | 150 | standstill | 2.0 |
| Aeolipile | 1,500 | standstill | 1.2 |
| Stirling | 300 | standstill | 1.6 |
| Hot bulb | 500 | 300 | 1.3 |
| Four-stroke gasoline | 5,000 | 3,000 | 1.15 |
| Efficient gasoline | 5,500 | 3,500 | 1.25 |
| Two-stroke | 6,500 | 5,000 | 1.05 |
| Six-stroke | 5,000 | 3,000 | 1.2 |
| Gasoline-ethanol | 5,000 | 3,000 | 1.1 |
| Wankel | 7,000 | 4,500 | 1.05 |
| Turbine | 6,000 | standstill | 1.5 |
| Diesel (biodiesel 1.3) | 2,200 | 1,400 | 1.35 |
| Hesselman | 2,400 | 1,600 | 1.25 |
| Rover electric drive | 3,000 | standstill | 1.8 |

The belt pulley (`transmission.dm`, a mover; 6 iron, shaft, bearing, belt;
Machined Tools) fastened next to a running engine (any engine whose
`belt_power_available()` is above 0, so a parked traction engine too) gives
the drive `engine_shaft_torque()`: peak torque geared from rated speed down to
`LINE_SHAFT_RPM` (120), times `BELT_EFFICIENCY` (0.9), and strength from the
engine's output times 0.9. A real step bills the engine for the pulley's share
of the draw for a minute (`shaft_draw`, added to `process_power_output()`), so
a combustion engine burns fuel for the work. The steel line shaft (3 steel,
bearing; Factories) carries 40,000 Nm and an all-steel run turns 24 lengths.

## Vehicle pull

A land vehicle's engine pulls `vehicle_pull_power()`: output x 2 x
`torque_rise` / 1.15, so a four-stroke gasoline engine pulls what it always did,
a diesel about 17% more, a steam engine on a car frame 74% more and a
two-stroke or Wankel about 9% less. `axis/engine_pull_power()` is used by the
stall check, the build sheet and the design check; aircraft override it with
plain output x 2 (a propeller pulls by power), ships and traction engines keep
their own factors (20 and `TRACTION_PULL_FACTOR`).

## Shaft and cable

`code/modules/1713/shaft_electric.dm`, sprites in `icons/obj/transmission.dmi`.

- **Dynamo** (`/obj/structure/civ_generator/dynamo`; 12 iron, shaft, 2
  bearings, belt, 4 copper; Electricity, crafting 105, from map age 5). A
  civ_generator cabled and switched on like the others, and a driven machine
  only while switched on: its `field` (alt-click: 1, 2, 4, 10, 20 or 50 units,
  0.5 to 25 kW) is its `drive_draw`, and it needs 100 Nm a unit. When the grid
  settles its output it asks the drive at most once a minute (a real step, so
  it wears the drive and bills belt-pulley engines) and gives the cable 80% of
  the power it got: field x 0.5 kW x min(1, strength / draw) x 0.8.
- **Electric motor** (`/obj/structure/workshop_machine/mover/electric_motor`;
  10 iron, shaft, 2 bearings, 4 copper; Electricity, crafting 105). A mover:
  cable it, fasten it and switch it on. Each time the drive asks, it reserves
  its rating (alt-click: 1, 2, 5, 10 or 20 kW) with `draw_cable_power()`; while
  the grid can spare it, it gives strength at 90% of its rating and
  9549 x kW x 2 x 0.9 / 120 Nm (a 5 kW motor 716 Nm).
- **Windmill pump** (`flood_pumps.dm`): a driven machine (draw 1, 300 Nm); in
  a calm or braked, a drive beside it lifts as a moderate wind would.
- **Printing press** (`production.dm`, `book_printing.dm`): a driven machine
  (draw 1, 200 Nm); `machine_work_time()` scales the work of any anchored
  structure with a draw by its drive's share, so each print speeds up.

## Factory belts on shaft power

`code/modules/1713/factory_shaft.dm`, sprites in `icons/obj/transmission.dmi`,
probe `tests/factory_automation/shaft_probe.dm`. Belts, arms and routing
belts are the factory automation ones (`factory_belts.dm`,
`factory_routing.dm`, `factory_arms.dm`); these parts run them off a shaft
instead of a cable. The hooks they use are `factory_drive.belt_slots()`,
`factory_arm.arm_power()` and `arm_swing_time()`, the belt vars
`belt_slot_speed` and `takes_any_side`, and the assembly var `lay_backwards`.

- **Shaft belt drive** (`/obj/structure/factory_drive/shaft`; 10 wood, gear,
  shaft, 2 bearings; Watermills). It is a driven machine beside a shaft or
  mover, and it runs the belts within 5 tiles. It needs 200 Nm plus 40 Nm
  for each item on its belts, counting up to 4 a belt and 50 in all. Its draw
  is 1 unit plus 1 for every 8 items. It looks at the shaft every 5 seconds.
  While its belts carry cargo it takes a real step at most once a minute,
  which wears the drive and its own parts and bills belt-pulley engines.
  Short of power (strength below draw) its belts move
  `round(min(base, 4) x share)` slots a step, where 4 slots cross a tile. When
  it stalls, its belts stop.
- **Geared feeder arm** (`/obj/structure/factory_arm/geared`; 6 iron, gear,
  shaft, spring; Machined Tools). A feeder arm that draws 1 unit and needs
  300 Nm. It swings every 3 seconds at full power, and slower down to a
  quarter speed as its share falls.
- **Canvas belt** (`/obj/item/factory_belt_assembly/canvas`; 3 wood, bearing,
  2 rope; Watermills). It moves 2 slots a step, a tile every two seconds.
- **Bucket elevator** (`/obj/item/factory_belt_assembly/bucket_elevator`;
  10 wood, belt, 2 bearings; Watermills). A dense belt that is fed from any
  side, including head-on. It is laid with its hopper toward whoever lays it,
  and moves 2 slots a step. It hands the item at its exit to the tile above
  (`GetAbove`): onto a belt there, into a machine or crate that accepts it,
  or onto the floor when nothing dense stands there. It never lifts into
  open space.
- **Shaft gauge** (`/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge`;
  4 iron, bearing, spring; Machined Tools). A length of iron line shaft. Tap
  it or examine it to set the needle (`shaft_gauge_0` to `_4` by torque used
  over torque given, or `shaft_gauge_stall` when any machine stalls) and read
  the drive report.

## Transmission

`code/modules/1713/transmission.dm`, sprites `icons/obj/transmission.dmi`
(drawn by `tests/sprites/create_transmission.py`). Parts join when they stand
within one tile of each other, diagonals included.

| Part | Cost | Research | What it does |
| --- | --- | --- | --- |
| Wooden line shaft | 4 wood, bearing | Watermills | carries drive; a run with any wooden length turns at most 8 lengths |
| Shaft clutch | 5 wood, gear, bearing | Watermills | a length that carries only while thrown in; by hand or as a cord actuator (`mechanisms.dm`) |
| Gear box | 8 wood, 2 gears, shaft | Watermills | also joins the gear box directly above or below |
| Iron line shaft | 3 iron, bearing | Machined Tools | an all-iron run turns up to 16 lengths |
| Rope drive wheel | 4 iron, bearing, 2 rope | Machined Tools | rope on it ties it to a free wheel within 7 tiles on the level; drive passes between them |

## Hopper machines

`code/modules/1713/hopper_machines.dm`, sprites `icons/obj/hopper_machines.dmi`
(drawn by `tests/sprites/create_hopper_machines.py`). A hopper machine
(`/obj/structure/workshop_machine/hopper`, draw 2) holds up to 20 feed as
saved counts (`hopper`, kind -> count) and joins `processing_objects` while it
has feed. It asks the drive only when a step is due (`next_step`): a step takes
`60 s * share * 2` (a minute at half hand time), and an undriven or blocked
machine looks again after a minute. It stops at 20 products on its tile.
Taking it apart gives the feed back.

| Machine | Cost | Research | Feed | Step |
| --- | --- | --- | --- | --- |
| Millstones | 12 stone, gear, shaft | Watermills | wheat, oats, barley, rice (single items or from a sack) | 2 grain to flour or rice |
| Sash saw | 10 wood, gear, shaft, 2 iron | Watermills | plain log stacks | 1 log to 2 planks and a bark |

## Counterweight drum, cam drum and steam engine

`code/modules/1713/contraptions.dm`, sprites `icons/obj/contraptions.dmi`
(drawn by `tests/sprites/create_contraptions.py`).

| Part | Cost | Research | Share / strength | Notes |
| --- | --- | --- | --- | --- |
| Counterweight drum (mover) | 10 wood, gear, shaft, 2 rope | Watermills | 0.6 / 1 | crank (help intent, 10 s) stores 5 minutes of fall, up to 15; other intents or a cord brake and release it (`set_released`); the fall is worked out from `released_at` when asked |
| Cam drum (`/obj/structure/mechanism`) | 6 wood, gear, shaft | Watermills | draw 1 | click to set running; on the object loop, pulls its next cord every `20 s * share` while driven, rechecks every 10 s otherwise |
| Stationary steam engine (mover) | 6 iron, machine frame, gear, shaft, 2 bearings | Steam Power | 0.35 / 6 | fuel in minutes (`steam_hammer_fuel_rates`, up to 60), burned lazily by `burn()` when asked |

A run that is too long binds: only the movers right beside the machine still
drive it, and the parts' examine says why.

Driven today: potter's wheel, mason's saw, cement mixer, shear legs and the
treadwheel crane. A step never takes less than half a second.

| Mover | Cost | Research | Turns when | Step time |
| --- | --- | --- | --- | --- |
| Treadwheel | 12 wood, shaft, 2 bearings | Stone Masonry | a standing, unrestrained person is on its tile | 65% |
| Horse gin | 10 wood, gear, shaft, bearing | Resource Processing | a living horse or head of cattle is within one tile | 50% |
| Mill wheel | 14 wood, gear, shaft, 2 bearings | Watermills | a tile within one of it has a river current (not still water or ice) | 40% |
| Windmill | 16 wood, gear, shaft, 2 bearings | Watermills | it stands in an outside area and `map.windspeedvar` is at least 1 | 70% light, 50% moderate, 40% strong or gale |

The parts are the standard `/obj/item/machine_part` items in any material,
paid as whole items through `config/craft_needs.json`. They are consumed by
the recipe; movers keep no part slots or wear (the alternate-materials work
owns that design).

Movers are workshop machines: wrench to fasten, hammer on harm intent to
dismantle, and too heavy for a ladder. The treadwheel is not dense so that a
person can stand in it.

## Trip hammer

`/obj/structure/workshop_machine/trip_hammer`: 10 wood plus 6 iron and a
shaft, Watermills. It does nothing by hand. `/obj/structure/anvil` asks
`forge_time(base)` at both forging waits in `blacksmithing.dm`: when a
fastened trip hammer within one tile has a turning prime mover next to it
(`striking()`), the job takes half the time, never less than a second. The
hammer plays its striking loop once when a job starts. Costs, recipes and
research checks at the anvil are unchanged.

## Rolling mill

`code/modules/1713/rolling_mill.dm`: 6 iron and a machine frame plus 2 gear sets, 2 shafts and
2 bearings, Railways and Steam Locomotion. It works only while fastened next
to a turning prime mover (`rolling()`), and the wait goes through
`driven_time()`, so a faster mover rolls faster. Stock used on it is rolled
into a product of `rolling_mill_products`, for someone who
may craft that product:

| Stock | Product | By hand |
| --- | --- | --- |
| 1 iron | 2 pairs of rails, 5 s | 1 pair, 5 s |
| 1 steel | 3 pairs of rails, 5 s | - |
| 10 steel | 1 hull armour plate, 20 s | 15 steel |
| 4 iron or steel | 1 metal beam, 10 s | - |
| 1 iron or steel | 2 metal sheets, 4 s | - |
| 1 steel | 3 steel pipes, 5 s | 1 pipe |

It keeps rolling until the stack runs out or the worker steps away; metal is
taken only after each wait succeeds. Suite `tests/rolling_mill`.

Beams and sheets (`rolled_metal.dm`) are materials with their own recipe rows.
Every such row has a hand row in iron or steel for the same product with the
same gates, and takes 0.6 to 0.75 of its metal: `rolled_units` on the material
is the bars in one piece. `crafted_refund_stack()` values rolled rows by it and
gives back the bars of the hand row, never more than was rolled in. Rolled pipe
lays `/obj/structure/fluid_pipe/rolled`, which comes up as one pipe, because the
hand-made pipe gives its whole bar back. Behaviour: `tests/sand_casting/probe.dm`.

## Machine shop

`code/modules/1713/machine_shop.dm` adds three more machines that stand next
to an anvil. `forge_time(base, category)` asks every fastened
`/obj/structure/workshop_machine` within one tile for `forge_factor(category)`
and takes the best machine of each `forge_role`; the shares multiply, and no
job takes less than a second. Each machine used plays its working loop once
(`forge_used()`). Nothing ticks.

| Machine | Role | Built from | Research | Works when | Share left |
| --- | --- | --- | --- | --- | --- |
| Trip hammer | hammer | 10 wood, 6 iron, shaft | Watermills | a prime mover turns next to it | 0.5 |
| Steam hammer | hammer | 6 iron, machine frame, shaft, spring | Steam Power | it has fuel; one job burns one | 0.35 |
| Drill press | fitting | 2 iron, machine frame, gear set, shaft, drive belt | Machined Tools | a prime mover turns next to it | 0.6 for guns, gun parts and machine parts |
| Hydraulic press | fitting | 6 iron, machine frame, shaft, 2 bearings | Factories | always (hand pumped) | 0.6 for helmets, armour and shields |

Steam hammer fuel is counted in jobs (`steam_hammer_fuel_rates`): coal 4,
charcoal 3, wood, planks or bamboo 1 a unit, up to 60. The drill press list is
`drill_press_categories`; the press matches `hydraulic_press_words` against
the anvil recipe category. A milling machine is not built: the engine lathe
already cuts every precise part.

## Wire drawing bench

`code/modules/1713/wire_bench.dm`: 8 wood plus 4 iron and a shaft,
Electricity. Copper, iron, aluminium, silver or gold used on the fastened
bench is drawn into the standard coil for that metal (`wire_bench_coils`,
coil types owned by `materials/wire_materials.dm`): one unit makes a 25 m
coil in 2.5 seconds, where the hand recipe makes 10 m in 3.5. The wait goes
through `driven_time()`, so a prime mover next to the bench speeds it. Each
unit is taken only after its own wait succeeds.

## Fulling stocks, bark stamps, hopper gates and belts

Two more hopper machines (`hopper_machines.dm`, Watermills, draw 2):

| Machine | Cost | Feed | Product per unit |
| --- | --- | --- | --- |
| Fulling stocks | 10 wood, shaft | wool pile (2 a step) | 1 wool cloth |
| Bark stamps | 8 wood, shaft, 2 iron | bark (2 a step) | 2 tanbark (`/obj/item/stack/bark/crushed`, each soaks out 10 tannin like whole bark) |

Every hopper machine:

- has a gate (`gate_shut`, saved) that a cord works. A lever thrown over opens it and thrown back shuts it, and a pull cord toggles it. A shut gate makes the step treat the drive as absent.
- takes feed from factory belts and arms (`factory_accepts`/`factory_insert`), and offers its products to arms (`factory_offer`, any item of `product_types()` on its tile).
- moves each new product onto a fastened belt beside it that points away from it (`outgoing_belt()`), so the output pile never forms.

The flood-defence sluice gate (`flood_defences.dm`) is a cord actuator too: thrown over draws it up, thrown back lowers it.

## Driven bellows, driven Archimedes screw and power loom

- **Bellows** (`clay_lime_fire.dm`, draw 1): `bellows_blowing()` on a furnace is also TRUE while a fastened bellows within a tile is driven (`driven()`), so every bloomery, blast furnace or kiln firing started beside driven bellows takes the bellows blast with nobody pumping. Nothing ticks; the drive is asked when a firing starts.
- **Archimedes screw** (`flood_defences.dm`, draw 1): on the object loop. With water in its hollow and a drive, it lifts one load every `work_time * share * 2`. Otherwise it looks again in 30 s, checking the hollow before the drive search.
- **Power loom** (hopper machine, 12 iron, gear, shaft, bearing, Textile Mills): weaves 4 a step, with a hopper of 40. Cotton and retted fibre become cloth, and silk thread becomes silk.
