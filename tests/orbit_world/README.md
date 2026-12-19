# Orbit world

```
python3 tests/orbit_world/run.py --byond-bin <pinned bin> --output <empty directory>
```

Builds the full game source without maps or startup, adds `probe.dm` and runs
it headless on a vacuum world with the orbit map settings, as one level cut
into lots (the fixture uses lots of 8, then grows the level to 4 x 4 lots of
32 for the station sections and 4 x 4 lots of 64 for a station plan).

It checks, in order:

- **Lots** (`orbit_world.dm`): the registry made at the arrival lot's corner,
  the arrival lot owned and never released, claims taking the free lot
  nearest the arrival lot or one asked for, the station quota, a turf's lot
  and place in it, lot neighbours, the sparse save kind with no lighting on
  vacuum, the durable profile and release.
- **The chart and the pool** (`orbit_chart.dm`, `craft/plane_pool.dm`): one
  station token per station party at the chart square over its first lot,
  kept in the registry and put back by a new chart, nothing charted for
  capsules or the lanes; the site cap, the pause, slots of a lot in level
  coordinates and emptying a lot (refused for a homed bunk or a character).
- **Orbital flight and EVA** (`orbital_flight.dm`, `orbit_eva.dm`): rockets,
  the capsule in the free lot nearest the arrival lot, deorbit refusals and
  spending, handholds, push-off and drift across lot lines, catching hold,
  the map's edge, and the tether.
- **Stations** (`orbit_station.dm`, `orbit_project.dm`, `station_plan.dm`):
  hardware, the launch office, the 1969, 2013 and 2026 starters founded in a
  lot (the 2026 second deck a storey over the hub, with risers and both
  hatches open), a cluttered free lot passed over for the next, pods and
  docking, decks as storeys (a deck module only over a module of the deck
  toward the main one, no airlocks on decks, folding refused while something
  rests on a module), upkeep, attitude, the sky and its edge images, the map
  turn prototype, wear, sectors as the next lot (modules across the line into
  the station's own lot, not into a lot nobody holds), reusable launch,
  networks, freight, satellites and GPS, rocket berths and station visits,
  the lab, refinery, artillery, defences, asteroids in a station's lot, and a
  station founded from a plan.

## Spacecraft

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/spacecraft_probe.dm 300
```

`spacecraft_probe.dm` runs on a 192 x 192 vacuum level of 64-tile lots and checks
spacecraft (`code/modules/space/spacecraft.dm`, `code/modules/craft/turf_body.dm`):
a helm in open space steers nothing, a helm in a module makes one ship of it
and the module docked to it, a second helm aboard is refused, a dry tank
keeps her where she is, thrusters move walls, floors, hatch, core, air, cargo
and crew a tile at a time for a unit of propellant each and stop short of
something in the way, a course takes her into a slot of the lanes' lot and leaves
nothing behind, the lanes are not charted as a station, her token crosses the
chart burning propellant, a station that does not welcome her party leaves
her holding off, a welcoming docking port lets her in clear of the station's
hull and frees her slot, the ship and token are made again from the helm, the
arrival beacon takes anyone, and six modules are refused as a station.

## Multi-deck spacecraft

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/multideck_ship_probe.dm 300
```

`multideck_ship_probe.dm` runs on a 192 x 192 vacuum level of 64-tile lots
and checks multi-deck spacecraft: a node in her hull is not a fault, a node
kit on her open deck hatch builds a deck a storey over her node without
spending the station's lots, a module on that deck must stand over one of
hers, the deck and the module on it join her (2 decks, 4 modules, her hull
still the 45 tiles of her main deck), her decks share air through the shaft,
thrusters move both decks with crew and cargo and stop at a rock, the lanes
take both decks and leave the station empty, a one-deck ship still shares
the lanes, she arrives with her decks one over the other and frees her slot,
a restart finds her decks again, at most three decks grow above, five decks
or six modules on one deck are refused and four decks fly.

## Spacecraft plans

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/spacecraft_plan_probe.dm 300
```

`spacecraft_plan_probe.dm` checks spacecraft plans
(`code/modules/space/spacecraft_plan.dm`, `spacecraft_plan_checks.dm`): the
ready-made plans have no errors and read back from their codes, a node over a
node joins two decks, bunks, steel and kits are counted, malformed codes are
refused, each check fires (no bridge, two bridges, a loose deck, a node with
no node over it, six modules on a deck, no airlock as a warning), the
freighter is refused with no kits and built to plan from a crate of kits with
its lower deck a storey under her, a built ship says so, the helm draws
her plan back, and a one-deck cutter is built around a lone bridge. The
plan's flight figures (`spacecraft_figures.dm`) are compared with the built
freighter: tiles of hull against her mass, her engine's push, a measured burn
to full speed and back to rest, the helm's estimate for a 25 square passage
and the propellant a thruster tile takes; a twelve-module plan reaches full
speed and stops twice on a tank.

## Encounter sites

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/sites_probe.dm 300
```

`sites_probe.dm` runs on a 192 x 192 vacuum level of 64-tile lots and checks encounter
sites (`code/modules/space/orbit_sites.dm`): a fresh chart has five derelicts,
three asteroid fields and two large asteroids clear of the beacon and holding no lot, the
beacon answers from anywhere while a site is found only within sensor range
and then stays charted, a site is built in a lot of its own when a ship
reaches it, a derelict is one to three dead modules, breached and airless,
with salvage in crates, the ship lies clear of it, a site stays while a ship
or a person is there and is taken away at the second look with nobody there,
a picked-over derelict leaves the chart and another turns up, a field has
asteroids with ore that keep their place and stays on the chart, a large
asteroid is laid out beside the ship with ore veins that a pickaxe works
out, is a handhold with no air, goes back to vacuum when taken away and is
the same rock when built again, an orbit missing a large asteroid gets one, the site
cap and the pause refuse a load and leave the ship holding off in the lanes,
and the sites are saved as one text and read back with what is built where.

It also checks station plans (`code/modules/space/station_plan.dm`): every
ready-made plan can be launched and survives its design code, bad codes are
refused, a plan the size of the starter costs what the starter does and a
bigger one pays 60 steel a module, two command modules, a loose module, a
blocked keel and a missing keel airlock are refused, every part is
described, the station designer's page takes one block of data, has a
picture of every module, opens on the sheet's plan and answers with the
plan's own figures and its keel slots on the grid, the office asks for the plan's materials and sends the plan up
with the crew, the first arrival founds every module of the plan sealed with
its keel, power and life support on the grid, and the plan drawn at its
console matches the one it was built from.

It also checks rocket berths (`code/modules/space/orbit_docking.dm`): the
starter station's docking airlock port has a free berth beyond its outer
hatch, free berths are advertised and survive the trip while forged entries
are dropped, a closed port is offered only to its owners and an open one to
anyone, docking flights are well formed, a capsule docks at the berth in the
station's own lot with its deck against the hatch (the hatch counts as
sealed), a taken berth is not advertised and a second rocket flies its own
capsule, bars from inside and outside block only their side, and a spent
capsule frees the berth. Station plans need a docking airlock with a clear
berth.

## Showcase render

```
CIV13_PROBE_RENDER_DIR=/tmp/frames python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/showcase_probe.dm 300
python3 tests/sprites/build_orbit_showcase.py /tmp/frames /tmp/showcase /tmp/orbit-showcase.mp4
```

`showcase_probe.dm` is evidence, not a test: it builds a scene on a vacuum
plane, steps the real drift and attitude code and writes one PNG a frame,
drawing each atom from its own appearance with its pixel offset between tiles
and its heading. `build_orbit_showcase.py` lays the frames out with captions
and an attitude dial, adds the sky and sprite sheets as stills, and writes an
MP4 with ffmpeg. The sky and compass are per-client screen objects, so they
are not in the rendered frames.

## Free heading and drift

```
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <pinned bin> -Probe tests/orbit_world/drift_probe.dm
```

`drift_probe.dm` runs on a 40 x 40 vacuum world and checks the free heading
and drift core (`code/modules/space/orbit_drift.dm`, `docs/orbit-drift.md`):
headings wrap to 0-359 and take the short way round, a heading within 5
degrees of a cardinal counts as square, a heading turns the sprite, a push at
any angle coasts by pixels across tile crossings without slowing, the top
speed holds, a brake takes speed straight off the motion, a dense wall stops
the drift flush and tells the drifter while it can still slide along the
wall, an RCS turn stops by itself on the asked heading (both ways round past
north), a free spin keeps turning within the top spin, a save squares the
body on its tile and keeps the drift, a timed drift keeps stepping while it
moves and stops at rest, and deleting the body drops its drift.

It also checks satellites in orbit (`orbit_satellites.dm`): a satellite flies
as freight with no cargo while an unknown kind or an empty hold is refused,
it arrives in the arrival lot facing the world and pointing, the same
flight arriving twice builds one, the orbit world advertises it, a knock sets
it spinning off pointing, an RCS correction burns propellant, brakes the
drift and turns it back while an empty tank cannot, a navigation satellite
turns back on gyroscopes with no propellant but keeps drifting, peer
advertisements are cleaned, and a ground station stops serving a satellite
the orbit world reports off pointing.

`orbit_attitude_checks()` in the main probe checks station attitude
(`orbit_attitude.dm`): with the hold off a station keeps turning, past 15
degrees or 10 deg/min it is badly off and docking is refused, fixed wings
lose sun with the error while tracking arrays keep it to 45 degrees, a
reboost climbs less, empty jets do nothing while fuelled jets kill the spin
and turn back for propellant, an unpowered gyroscope does nothing while a
spun-up one damps and turns back for free, the gear idles with the hold off,
knocks change the spin, and the steward reports it by voice, refuses to
switch the hold by voice and warns when it is badly off.

`orbit_sky_checks()` in the main probe checks the turning sky
(`orbit_sky.dm`): the sky stands square in open space and beside a pod, turns
by a station's attitude error in its lot (either way round) and by a pod's
heading once clamped on, a drifting pod shows its drift direction while a
crawl shows none, the sky is enlarged in whole steps to cover the view, the
stars turn against the heading, the sun is carried round the middle of the
view, the limb is never turned, a compass hand points at its heading, a
rider's sky has the compass with needle and drift arrow, nothing is sent
while nothing changes, a long turn ends on the new heading, the sun goes in
the world's shadow, a wider view lays the sky out again, letting go squares
the sky and drops the compass, a station brings the compass back without a
drift, and a player who turned it off or is off the orbit world has no sky.
For coverage it checks that the stars, the limb and the body under it reach
every edge of the 21x15 and 15x15 views at 0, 45 and 90 degrees and of five
views at every heading (which the limb's sprite alone does not for 35x25),
that the body is an underlay of the limb one sprite down, and that the edge
images which carry vacuum past the map's edge are one a side of every edge
turf (three at a corner), black on the vacuum's plane with no mouse, made
once, and cover every tile within 17 of the map from the nearest edge turf;
that each has a cell on the light-only plane beside it (which is black
wherever nothing covers it) of the same reach, holding the daylight a
lighting overlay has over unlit open ground with full alpha; and that the
cells take another daylight at the next check and not before.
It needs no client, so the screen itself (the vacuum mask and the plane
masters) is not exercised.

For switching the map turn off it checks that a label left at the pointer
in the grown view lies two tiles past the 21x15 view, that tile numbers move
by the added tiles and back and are kept inside the view while edge words,
the middle and other maps are not touched, that after the HUD is put back
nothing on a stand-in screen (swept HUD tiles, the sky, a label, a crosshair
and a storage strip written at the far corner) lies past the 21x15 or the
15x15 view, and that a turn deleted directly leaves nothing in hand.

`orbit_map_turn_checks()` checks the map turn prototype
(`orbit_map_turn.dm`, off unless a debug verb switches it on): the map turns
against a pod's heading the short way and stays square aboard a station, its
planes turn the same way as the stars, a screen point gives the right tile at
headings 0, 45, 90, 180, 270 and a negative one, every tile is found again
from where it is drawn, the edges and corners of the view fall on or past the
sent tiles, a shifted camera shifts the tile, a click is told apart as read
on the turned picture, a square one, either or neither, the three click modes
move or leave it accordingly, a moved click goes to the top thing on the tile
or a pod's hull and to nothing in an empty corner, and every world plane gets
a master with the turn while the sky's plane, the HUD and the backdrop do
not. For the grown view it checks that a view grows to a square of its
diagonal with the same tiles added on both sides, that every edge of what
the player sees is then a sent tile at every turn (with the pod half a tile
off its tile), that the map control's zoom is read from the size the map is
drawn at, that screen objects naming an edge of the view move in by the
added tiles once (an item taking its slot's place is not moved twice) while
the middle and pointer tile numbers stay, and that they are put back. For
the pod it checks that the turn brings the pod's drawn place to the middle,
fading in over the first degrees, or leaves it where it is drawn with no
fade, the grown view then covering every edge (which a single spare tile did
not), that the rider's upright pod is an override image on a plane no master
turns that ignores the pod's own turn and follows its icon state, that the
rider's own image stands in for the mob on the same plane over the pod, on
the pod's middle whatever the mob's own offsets, facing north with no
transform, takes the mob's look again only when it changed and goes when the
pod's image does or it is switched off, that the
view is kept for a whole ride, that clicks are worked out about it, that
a drift alone redraws at once whatever time a turn would take, and that a
turn in hand keeps its aim. It needs no client, so the view, the zoom, the
HUD on a real screen and what Dream Seeker itself does with a click on a
turned plane are not exercised.

The main orbit probe (`probe.dm`) checks pods on the drift: a push starts a
drift and costs a unit per 16 px/s, docking waits for the pod to stop and to
be square, a brake stops it and costs too, a turn costs a unit per 45 degrees
and ends on the asked heading; magboots are needed to clamp onto a pod's hull,
forward pushes, back brakes and right turns it, the rider drifts with the pod
and letting go frees them, the pod's hull is a handhold, and magboots refuse
a step off every handhold but walk along the hull, while without the
mag-pulse such a step is allowed (and pushes off).

## Docking view

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/docking_view_probe.dm 300
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <pinned bin> -Probe tests/orbit_world/docking_view_probe.dm
```

`docking_view_probe.dm` runs on a 192 x 192 vacuum level of 64-tile lots and checks the
docking view (`code/modules/space/docking_view.dm`, `docs/docking-view.md`):
the range and closing-speed sums and the error to a square heading; the free
docking sites a pod is offered, nearest first, and its reading against the
picked one in metres; drift read in metres a second with a warning when it
closes faster than its frame can take; every lamp lit exactly when
`dock_refusal()` allows the hard dock; the scope's picture and the bodies sent
beside it; each order the window sends a pod, at the pod's own cost and with
the pod's own party refusals; a spacecraft's outer hatches, the ports near her
with the tile her hatch must stand on, her thrusters fired a tile at a time
from the window, and her run in until she lies hatch to hatch with every lamp
lit and the port still knowing its way out.

It also writes `reading_*.json` beside `result.json`: real readings the
window's page can be opened with in a browser to picture it.

## Orbit instrument panel

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/orbit_panel_probe.dm 300
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <pinned bin> -Probe tests/orbit_world/orbit_panel_probe.dm
python3 tests/sprites/create_orbit_panel_hud.py --check
```

`orbit_panel_probe.dm` checks the HUD panel of the orbital helm and of a
module pod (`code/_onclick/hud/hud_orbit.dm`): no panel in open space or with
one's back to the helm; the helm's ten tiles with the propellant needle, the
range to the nearest port, the thruster and docking lamps and the notes; the
thrust buttons firing her thrusters a tile at a time and the panel following
her until she lies hatch to hatch; warnings for worn thrusters and a low
tank; tiles that nobody else, and nobody who has stepped away, can press; the
pod's ten tiles with its compass showing nose and drift, and its push, turn
and brake buttons costing one key press each; and the panel coming down on
letting go. `tests/orbit_world/test_orbit_panel_hud.py` checks the sprite
sheet against its generator and that every state the code names is drawn.

## Hard docking probe

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/spacecraft_docking_probe.dm 300
pwsh -NoProfile -File tests/resource_extraction/run.ps1 -ByondBin <pinned bin> -Probe tests/orbit_world/spacecraft_docking_probe.dm
```

`spacecraft_docking_probe.dm` checks a spacecraft hard docking to a station's
docking port (`code/modules/space/spacecraft_docking.dm`): the latch and its
refusals, the sealed collar and shared air, the ship held fast while latched,
undocking only with both hatches shut, the station's own release and the
port's bars with a hull alongside.
