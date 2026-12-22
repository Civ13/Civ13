# Power grid service

## Charging and distribution

Machines and grid batteries use the same reciprocal cable links, including
paired risers and pole spans. An active source may charge a connected battery
across those links, but batteries still cannot charge one another. The charge
budget is shared across storage on the grid and still leaves room for connected
machine demand after existing wire losses. Battery discharge policy is unchanged.

When eligible areas overlap, a machine selects the nearest unobstructed wired
distribution point. Equal distances resolve by map coordinates, then existing
registration order at the same coordinates. Manual wiring takes precedence.
Moving a machine or changing a nearby barrier rechecks eligible points; no
map-wide power scan runs every tick.

## Shortages and priorities

At a connected power meter, **Requested** is currently served load plus
recently refused requests; **Served** is the power currently reserved by loads;
**Shed** shows the portion not served. Idle machines do not count as refused.
The meter displays up to six recently refused loads and plots the last minute.
A connected meter sounds one alarm after five consecutive seconds of observed
shortage and rearms after recovery. It never damages a hub for spare capacity.

Right-click the meter and choose **Toggle nearby machine power priority**.
Select a machine you can reach and that belongs to the meter's grid. A priority
load can reclaim ordinary reservations if it can actually fit; a request too
large for the entire grid leaves ordinary loads alone. If supply drops, ordinary
loads are removed first. Machines retry through their usual update path when
capacity returns. Priority selections reset on restart; normal wiring and
machine configuration do not change. There is no random shutdown lottery.

## Verification

The focused power fixtures cover charging across a riser or overhead span,
foreign and out-of-reach load exclusions, nearest-point ownership, direct
wiring, barriers and movement, failed demand expiry, sustained shortage alarms,
and preemption versus an oversized request. Run only through the authorized
isolated runner. The normal repository checks and pinned compiler can be used
without launching a world.

## Current

Every grid carries direct current (DC) or alternating current (AC), decided by
its live sources (`machinery/power_current.dm`). Dynamos, cells, lead-acid
storage, solar panels, small wind chargers, waterwheel generators, fuel cells
and radioisotope generators give DC. Alternators, steam and hydro turbines,
utility wind turbines and reactor plants give AC. An engine cabled straight to
a grid drives a dynamo unless its generator is swapped to an alternator (a
right-click verb while it is stopped). Lithium-ion banks, interconnectors and
vehicle shore inlets follow their grid. When every other source on a grid of AC
machinery stops, a lithium-ion bank keeps it at AC; on its own cable it gives DC.

The kind with the most live output wins; ties go to AC. Sources of the other
kind stay connected but idle, are not billed for fuel, and the cable, meter
and their own examine say so. DC storage on an AC grid neither discharges nor
charges.

Consumers run on either kind unless they set `power_current_need`. Electrolysis
(electroplating bath, electrolysis tank, chlor-alkali cell) needs DC. A load of
the wrong kind is refused and loses any reservation when the grid changes kind;
this is not counted as a shortage.

A converter (`machinery/power_conversion.dm`) joins two grids of different
kinds: its output is the cable on its own tile, its input the cable on the tile
behind it, and it cuts the direct link between the two. Once a second it asks
the input grid's spare generation, or discharging storage, for what the output
grid wants beyond its other sources plus a small standing offer, and publishes
that times its efficiency. The motor-generator set (85%, 50 kW) runs either
way (Alt-click to swap); the rotary converter (90%, 200 kW) turns AC into DC.

Fixture: `tests/power_current/` (README has the command).

## Voltage

Cable has a voltage tier (`machinery/power_voltage.dm`): ordinary cable is low
voltage (LV), medium-voltage (MV) cable has its own coil, and high voltage (HV)
comes with transmission. Cables of different tiers never join, end to end or
over an overhead wire. Machines draw only from LV cable, or from MV cable
through a distribution transformer, which steps it down for the machines in
its reach; outlets and poles on MV cable feed nothing.

Converters settle after every other source, and a chain of them in order from
its input end, so power passes down solar, inverter and transformer within the
same second. The distribution panel (`power_point/outlet/panel`, map-placed) is
a wall outlet with its own step-down gear: it serves machines within five tiles
and in sight straight from medium voltage.

Every traversal walks the whole grid, so a long line is dear. Machines that ask
again within a second of the last traversal are answered from its totals, both
when they are served and when the grid has no room for them.

Sources settle in passes (`grid_settle_begin()` / `grid_settle_end()` in
`cables.dm`): the generators, then the converters, then the shore inlets, and
the batteries on their own beat. A grid that several of them ask to rebuild is
walked once, when the pass ends. A converter's change of output is the
exception: its output grid is walked at once, because the next converter there
works from the new total. Output stays up for a second past its own second, so
the first source to settle does not find the others expired and shed the load.
`tests/station_crew/power_load_probe.py` counts the walks on the station map.

A step-up transformer is a converter (98%, 500 kW) whose two sides carry AC at
different tiers: LV in, MV out as built; Alt-click while it is off to step
down. Direct current cannot be transformed.

Every cable tile loses a share of the supply in proportion to the grid's load
(resistive loss): 0.2% per LV copper tile at full load, a hundredth of that on
MV and a hundredth again on HV, on top of the flat loss of non-copper metals.
A DC grid loses seven tenths of that (`POWER_DC_LINE_LOSS_FACTOR`: no reactive
or skin loss). An idle grid loses nothing.

Choosing AC or DC: AC steps up through transformers, so it reaches MV and HV
and goes furthest for the least loss; it also carries a frequency that sags
under overload and must be matched when grids are joined. DC loses less on any
one line, takes plain batteries, cells and solar straight onto the grid, has
no frequency to keep, and runs electrolysis; before power electronics it stays
on LV. HVDC (`power_electronics.dm`) is the late answer for the longest runs. The cable and the meter show the grid's tier and
line loss. Concrete poles carry overhead wires up to twelve tiles; a wire is
held to the shorter reach of its two poles.

## Ratings and protection

Every cable is rated for the power it carries (`machinery/power_protection.dm`):
500 kW on LV, 10 MW on MV and 500 MW on HV, scaled by the metal's
conductivity against copper (iron cable carries 85 kW). A grid is rated by its
weakest cable, which the cable and the meter show along with the loading.

When the grid's reserved demand passes the rating and nothing protects it,
the weakest cable crackles and sparks; if the overload is still there five
seconds later the cable burns through, and a quarter of the time it starts a
fire. A fuse box, circuit breaker or isolator switch secured on a cable can
open that cable, which then joins neither side. A fuse (10-500 kW) blows when
the grid draws past its rating and is rewired with a cable coil. A breaker
(50 kW-250 MW) trips the same way and is closed by hand. An isolator never
trips; it opens and closes by hand to split a grid or make a section dead.
When several devices on one grid are passed, only the lowest-set one opens.

## Transmission

High-voltage (HV) cable (`machinery/power_transmission.dm`, High Voltage
Transmission node) loses a hundredth of MV's share per tile and is rated
500 MW. It joins only HV cable, laid on the ground as a buried run or strung
overhead between transmission pylons. A pylon stands on HV cable, strings
lines from HV cable coil to another pylon up to 30 tiles away, carries no
other tier and feeds no machines; wooden and concrete poles never carry HV.
Pole hooks: `carries_tier()`, `span_coil_type()` and `span_rise()`.

A substation transformer (99%, 5 MW) steps HV down to MV for a town; Alt-click
while it is off steps a station's MV up onto the line. The mercury-arc
rectifier (95%, 2 MW, one way only) turns a large AC supply into DC.

## Frequency

An AC grid has a frequency (`machinery/power_frequency.dm`), shown on the
cable and the meter: 50 Hz less up to 0.5 Hz of governor droop at full load,
plus a drift of a few hundredths of a hertz that differs from grid to grid.
DC grids have none.

When supply falls short (an engine stops, a line is cut), the spinning
machines on the grid (engines and `civ_generator`s with `spinning`, which
transformers, rectifiers, shore ports and interconnectors are not) carry a
shortfall up to a tenth of their output for five seconds while the frequency
sags. Running loads keep their share and new loads are refused. When the time
runs out, or at once for a larger shortfall, under-frequency shedding drops
ordinary loads, then priority loads, as before.

A breaker or isolator that would join two live AC grids must be closed in
step. A synchroscope secured on its tile shows both frequencies and how far
apart the grids are; it reads in step within 20 degrees and 0.2 Hz. Closing
out of step trips the device at once and wears the engines on both grids.

## Power electronics

The Power Electronics node (`machinery/power_electronics.dm`; Electronic
Computing + High Voltage Transmission) adds static converters, none of them
spinning, so they add no ride-through to an AC grid: the solid-state rectifier
(AC to DC, 97%, 1 MW), the inverter (DC to AC, 95%, 500 kW) and the HVDC
converter station (AC HV to DC HV, 98.5%, 50 MW; Alt-click while off to
receive). Two stations and a DC line between them join AC grids that are not
in step. Subsea HVDC cable is a high-voltage subsea cable for such a line
across water.

A grid control panel secured on a cable opens the shared display (kind
"grid", page GRID): the grid's current, tier, frequency, supply, demand,
rating, loss and warnings, every fuse, breaker and isolator on or bordering
the grid (open ones with a synchroscope reading), and every converter feeding
or drawing from it. Its toggle order opens or closes a breaker or isolator,
closing through the same in-step check as a hand. Devices and converters are
found through `power_protection_devices()` and `power_converters()`.

## Wall mounting and pole heights

Fuse boxes, circuit breakers and isolator switches can be fixed to a wall
beside their cable with a hammer ("Fix to Wall", `wall_mount.dm`). They hang
24 pixels over the wall tile but stay on the room's tile, so the wall hides
them from outside; a wrench cannot unfasten them until they are taken down.
`wall_mount_pixels()` lets a type choose its own offset.

Poles have a height in storeys (`pole_height`, "Set Pole Height" while
unfastened): wooden up to 2, concrete up to 3, pylons up to 4. Wires hang at
the top storey (`span_storey()`: the storey the pole stands on plus its height
less one) and join poles whose tops are within a storey of each other;
changing the height takes down wires that no longer reach.

## Wireless power

`machinery/power_wireless.dm`. No broadcast power. An inductive charging pad
(Consumer Electronics) secured on a cable charges what lies on its own tile -
power cells, laptop batteries inside anything there, and the battery of an
electric rover whose frame is over it - drawing 5 kW at 90% while anything
needs charge. It starts when an item is laid on it or it is clicked, and stops
and drops its draw once everything is full or the power fails.

A microwave power transmitter (Orbital Flight) on one grid and a rectenna on
another, facing each other on one level within 60 tiles with a clear line of
sight (`computer_microwave_clear`, dishes one level above the ground), act as
a converter: AC in, DC out, 500 kW, 85% next to each other falling to 40% at
full range. Walls, rock and hills block the beam. A living thing standing in
the beam stops it, and is burnt if the beam was on.

## Switches

Switches on cable runs (`machinery/power_switches.dm`) are protection devices
that never trip: while off, the cable on their tile carries nothing and
everything beyond goes dead. They secure on a cable with a wrench or fix to a
wall like a fuse box (flush states when the feed is hidden), and the grid
control panel lists and works them. The line switch (copper 2, Electricity)
works by hand. The time switch (brass 4, Electricity) is on during the times of
day set on its dial (Alt-click; Evening, Night and Dark Night as built). The
daylight switch (copper 3, Consumer Electronics) is on from Evening until Early
Morning. Automatic switches act from `apply_time_of_day_effects()` when the time
of day changes and when secured; switching one by hand holds it until the next
change.

## Power strips and adapters

A power strip (`machinery/power_strips.dm`) is a power point with no cable of
its own: secured within reach of another power point (outlet, pole,
distribution transformer; never another strip), it takes that point's cable
and serves machines within 1 tile. Its switch releases them. A secured strip
claims the machines beside it in `power_point/can_serve()`
(`power_strip_claims()`), so switched off they stay off rather than falling
back to the outlet. `in_service()` only re-checks the remembered feed;
`find_feed()` searches on secure, switch-on and load.

A plug-in adapter sets `power_adapter` on an appliance whose
`power_current_need` is one kind: `runs_on_current()` then accepts either, and
`cable_power_need()` reserves 1.1 times its need while the grid carries the
other kind. Appliances that run on either kind take no adapter, so nothing
already built changes.

## Portable generators

`machinery/portable_generators.dm` adds three carried generators: a hand-crank
dynamo (DC, 1 kW while cranked, min age 5, `electricity`), a petrol generator
(AC, 5 kW, 10 L tank burning 1 L an hour, min age 6, `combustion`) and a
folding solar kit (DC, 3 kW peak, solar `rated_output()`, min age 8,
`automation`). Each is crafted as an `/obj/item/portable_generator` and gated
like the generator it sets down into (`civ_generation_built_type()`).

Used in hand, the item becomes its `civ_generator` on the tile in front. It
joins the cable there (`restored_port_cable()`) or lays its own one-tile lead
(`portable_lead`, removed on pack-up), and opens built-in sockets: a hidden
`power_point/portable_socket` with reach 1 on the same cable, so machines
beside it run with no extra wiring and a power strip can plug into it. The
socket's `owner` is runtime-only; the generator relinks after a load and an
orphaned socket deletes itself. Dragging the generator onto yourself packs it
up, carrying fuel back into the item.
