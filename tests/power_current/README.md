# AC/DC current and voltage tiers on the cable grid

```
bash scripts/cloud_byond_setup.sh   # once per container
python3 tests/ecology_spawning/run_linux.py . tests/power_current/probe.dm 300
```

Builds the full game without maps or startup, adds `probe.dm` and runs it
headless. Checked: a run with a dynamo engine and a larger alternator engine
carries AC, only the AC engine supplies, the DC engine is reported idle and is
not billed; an either-kind lamp runs, a DC-only load is refused without
counting as a shortage; swapping the engine to a dynamo makes the grid DC and
the DC load runs; swapping back drops its reservation at once. A rotary
converter between an AC run and a DC run cuts the link between its cables,
finds its input behind it, offers a standing output, follows a DC load's
demand, bills the feeding engine for output over efficiency, and stops with a
reason when its input carries the wrong kind. A reversed motor-generator set
turns DC into AC. A lead-acid bank idles and does not charge on an AC grid; a
lithium-ion bank adds to it.

Voltage tiers: MV cable never joins LV cable end to end; a step-up transformer
puts an AC grid's power onto an MV run; a machine beside MV cable cannot draw;
a distribution transformer on the MV run feeds a house in reach and the MV
grid carries its demand; an outlet on MV feeds nothing; the transformer
refuses DC and names a wrong output tier. A loaded 30-tile LV line loses a
few percent and an idle one nothing; MV loses a hundredth per tile. Concrete
poles span twelve tiles, eight with a wooden pole.

Ratings and protection: copper LV cable is rated 500 kW, iron 85 kW, MV
10 MW. A 40 kW lamp blows a 25 kW fuse, the fuse cuts its cable and the load
side goes dead, and a rewired 50 kW fuse carries the lamp. A closed isolator
never trips and an open one splits the grid. A breaker holds at 40 kW under a
50 kW setting and trips at 80 kW. An unprotected 150 kW load on iron cable
starts the overload timer, burns nothing at once and burns out one cable once
the overload is held.

Transmission: HV cable never joins MV and is rated 500 MW; two pylons 30
tiles apart string one line that makes one grid and carries the station's
supply; pylons string only HV coil, wooden poles cannot carry HV, pylons
carry nothing else and feed no machines. A substation puts an HV station's
power onto an AC MV run, and a mercury-arc rectifier runs a DC load from an
AC grid and works only one way.

Frequency: an AC grid at 60% load runs just under 50 Hz and counts its engine
as spinning; a DC grid has no frequency and a transformer is not spinning. A
small shortfall sags the frequency below droop and the load rides through
(and may redraw) until shedding drops it five seconds later and the sag
clears; a large shortfall sheds at once. Across an open breaker between two
live AC grids a synchroscope reads two sides, shows in step and allows the
close for matched grids, and shows the needle turning and trips the breaker
for grids half a turn apart; closing it joins the grids.

Power electronics: an inverter runs an AC lamp from a DC engine and gives the
grid no spinning mass; a solid-state rectifier puts out DC. An HVDC link,
with a subsea HVDC tile in its line, carries a sending station's DC to a
receiving station that feeds a far AC grid. A grid control panel on the line
reads DC and HV, lists its isolator and both stations (one feeding, one
drawing), opens and closes the isolator remotely, still lists it while open,
and refuses a switch on another grid.

Wall mounting and pole heights: a fuse box goes on the wall beside it but not
a side with no wall, hangs 24 pixels over the wall tile while secured on its
cable and staying on its own tile, holds against a wrench and sits back on
its tile when taken down. Wooden, concrete and pylon poles stand up to 2, 3
and 4 storeys; a two-storey pole hangs its wires a storey up; tops a storey
apart join and two storeys apart do not; heights are capped by kind; raising
a wired pole two storeys drops the wire from both poles.

Wireless power: a charging pad secured on a powered cable finds a flat cell
and a laptop battery, starts charging, charges both, shows lit and draws 5 kW,
then stops and drops its draw once both are full. A microwave transmitter
beams to a rectenna 20 tiles away at 70%, the rectenna feeds DC into its grid
and a lamp runs on it, the transmitter shows beaming and its grid pays;
someone in the beam stops it and is burnt; a wall blocks it; a rectenna
turned away finds nothing.

Not covered: a connected client using the verbs, the once-a-second scheduler
(the probe calls `settle_generation` itself) and save/load.
