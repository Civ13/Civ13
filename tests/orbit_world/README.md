# Orbit world

```
python3 tests/orbit_world/run.py --byond-bin <pinned bin> --output <empty directory>
```

Builds the full game source without maps or startup, adds `probe.dm` and runs
it headless on an 8 x 8 x 5 vacuum world with the orbit map settings. It
checks the plane registry (made on plane 1, arrival plane owned and never
released), claims taking the lowest free plane, links both ways and refusing
a side already taken, `multiz_level_above/below` following deck links, a
seam moving an item to one tile inside the linked neighbour and leaving it at
an unlinked edge, ladders pairing across linked decks, the sparse save kind
(`orbit` for every plane but the first, with a vacuum baseline), the durable
profile, and release cutting every link.

It also checks orbital flight (`code/modules/space/orbital_flight.dm`): orbit
opens in 1969, a launch pad may lead to it and a trail never does, a trail never leaves its world (no trail from Earth to the Moon or Mars, an old one sends nobody, a Moon trail joins only Moon lands), a player sets a pad for the Moon with no admin, the
two-stage rocket (3 seats, 10 cargo, 600 propellant) flies only to orbit and
refuses a full orbit while a lander cannot reach it, the Orbital Flight node
gates the rocket, orbit payloads are well formed, a refused flight builds
nothing, the first arrival claims the lowest free plane and builds the capsule
in its middle and the rest of the crew join it, the 3 x 3 deck is breathable
inside and vacuum outside, a home bunk held by someone not aboard keeps the
capsule from deorbiting, a spent capsule turns its deck back to vacuum,
removes its bunk and releases an empty plane but keeps one with something
left on it, a full orbit puts the capsule on the arrival plane clear of the
edges, and the deorbit hatch carries a flight home and catches no arrivals.

It also checks EVA (`code/modules/space/orbit_eva.dm`): a truss is a handhold
and open space is not, both EVA recipes are gated on Orbital Flight, stepping
off a handhold drifts and refuses steering, a drift crosses a linked edge and
catches hold near a truss, an unlinked edge stops a drifter who then cannot
push off, a still floater away from the edges pushes off again, and the safety
tether clips to a truss, is not saved, pulls a drifter back at its reach, lets
the wearer haul toward the clip but not push away, and unclips.

It also checks the station hardware (`code/modules/space/orbit_station.dm`):
the orbital day turns at sunset and sunrise and repairs a bad count, orbit is
-100 C with no dust storms, the solar wing and any panel follow the orbital
day, the fuel cell needs both hydrogen and oxygen, sunlight and working
machines warm a module and radiators add none, an unpowered radiator idles,
the orbital workshop unfolds sealed with two bunks, a table and a crate,
debris breaches it to vacuum and the breach can be patched, and all four
recipes are gated on Orbital Flight.

It also checks starter stations (`code/modules/space/orbit_project.dm`): the
launch complex office needs an approved orbit pad and 1969, allows one project
per party, completes on delivery, refuses a full orbit until the party has
boarded, and is where members land coming home; the first arrival founds the
station on a free plane with three sealed modules (the workshop hub in the
middle, quarters docked east with two bunks, the airlock south), the heater,
scrubber and radiator on the hub's grid with its doorways clear, a porch
truss outside the outer hatch, two generating solar wings on a truss cross
boom, a fuelled fuel cell and the thruster at the aft end of a keel whose
every tile is a hold point, the console, crate and return hatch in the
workshop and stowed supplies; later members board at the hatch, which flies
home; the console names the owner and recovers a drifter lost at an unlinked
edge; and a full orbit founds nothing. The world grows to 28 x 28 for the
station layout.

Last, it checks Moon gear (`code/modules/space/lander.dm`): a lander keeps a
150-unit ascent reserve and a rocket none, only a full tank is a sortie, the
`sortie` payload flag is 1 and only rides a landing flight, a landed lander
without the reserve cannot lift off and one with it can, a spent lander turns
its deck back to regolith, and the lunar kit flies in the hold, is gated on
Crewed Flight and unpacks two suits and four tanks.

Then module pods (`code/modules/space/orbit_pods.dm`): a kit released as a pod
lands three tiles ahead and answers to the party; footprints refuse hulls,
plane edges and other pods; outsiders cannot steer, dock or fold; each step
costs propellant; a ram stops and damages the pod; one burn at a time; a hard
dock unfolds a furnished, sealed module with a shared hatch; folding refuses
an open hatch, someone else inside, cables or a homed bunk; a fold keeps the
furniture and air, seals the neighbour's wall and opens the site; the folded
pod docks again without new furniture; and the console steers member pods
only.

Last come decks (`code/modules/space/orbit_decks.dm`): a node's deck hatch,
an open hatch to nothing as a breach, outsiders refused, a deck built above
on a station plane and linked in the registry, the hatches pairing, no air
through a shut hatch and shared air through an open shaft, one deck each way,
no deck without a free plane, node fold refusals, the console reporting every
deck, and cable risers pairing across the deck link.

Then upkeep (`code/modules/space/orbit_upkeep.dm`): the starter station's
fuelled thruster, decay with play and through the hazard clock, no heat in
low orbit, drag and skim heating, the floor and ceiling, thruster refusals
for no propellant, outsiders and the ceiling, a reboost and its cost, and the
console's altitude line.

Then the 2013 layout on a 32 x 32 world: five sealed modules with the node
hub in the middle (its deck hatch and doorways clear, life support in its
corners) and the workshop, greenhouse, quarters and airlock on its four
sides, the return hatch, bench, crate and console in the workshop, two
tracking arrays generating 35 PU, the radioisotope generator on the keel
grid and steady in the shade, the fuel cell and thruster aft, six reboost
burns, a node kit in the crate, recipe gates, and no isotope power before
2013.

Then wear (`code/modules/space/orbit_wear.dm`): a scrubber using up its
sorbent and stopping when empty, a cartridge refilling it, two spare
cartridges in the starter crate, solar wings wearing only in sunlight down to
half output, a glass repair, and the cartridge recipe gate.

Then sectors (`code/modules/space/orbit_sectors.dm`): the nearest edge and
reach, the 2026 gate, outsiders, claiming and linking a sector both ways,
one sector per side, the seam into it, edge couplers pairing and joining
cables across the seam, plain risers ignoring couplers, seam margins for
modules and pods, a full pool, and the recipe gates.

Then reusable launch (`code/modules/space/orbit_reusable.dm`): the 2026
gate, eight seats and the `seats` flight field and its bounds, the booster
landing back worn and empty, a worn booster refusing to fly, steel
refurbishment, the recipe gate, and an eight-seat capsule in orbit.

Then the 2026 starter station: two decks linked up, the upper deck's three
sealed modules, open and joined deck hatches with the lower hub still
sealed, the riser joining the upper cables to the lower spine, and a sector
beacon in the crate.

Then the wider network (`code/modules/space/orbit_network.dm`): a station
pad offering the Moon and home but never orbit, a lander flying from orbit
to the Moon, the Moon flying up to orbit, and the transceiver's own dish.

Last, methalox (`code/modules/space/methalox.dm`) and the cargo freighter
(`code/modules/space/orbit_freight.dm`): the methane and methalox
reactions, the booster taking methalox and wearing half as much, one fuel
per tank, a lander refusing methalox, the plant's CO2 (none in open orbit,
a module's air, too little for a batch, a batch scrubbing it), the 2013
gate, the recipe gates, freight payloads and their bounds, a crate landing
beside the party's station hatch with its cargo, a refused flight coming
back where it left, and journal replays of a departure and a return.
A stand-in agent (`/datum/transfer_bridge/probe_agent`) then answers the
real bridge's requests: a freighter launches from a station pad through a
fast escrow, the bridge's poll routes the pending freight transfer to a
fast import, the crate lands beside the party's hatch with its cargo, and a
recorded import is not taken twice. The agent side of the same flight
(fast freight, pending kinds, replay after a crash, random faults) is in
`tests/transfer_storage/test_journal.py`.

Then satellites (`code/modules/space/satellites.dm`): launches from a Gaia pad
pointed at orbit, the payload, fuel and era refusals, the ground station's
weather report, one satellite of a kind, the comms link standing in for a
relay's antenna, GPS fixes and bearings, a ground station being required,
and a survey orbiter mapping the whole Moon for a mission console. Raids:
the first launch claims a station, GPS serves only its owners, others cannot
launch to it, a raider cuts a satellite's link, only the owners reacquire it,
and then a raider takes the station over. A spy satellite's imagery shows
other parties' stations, launch pads, vehicles and people outdoors by
16-tile square, leaves out the owner's own people and sees nothing indoors.

Then station visits (`code/modules/space/orbit_docking.dm`): ports belonging
to their plane's station, the 2013 gate, who may dock, guests, ferrying
across and home, boarding raids only while the owners are aboard, parcels
for the owners and refused for strangers, and an open port.

Then zero-g manufacturing (`code/modules/space/orbit_lab.dm`): the lab's
refusals (outside a module, uncabled, breached), loading and refusing
feedstock, one batch per thirty steps for each programme, and no work while
nobody is online.

Then the orbital refinery (`code/modules/space/orbit_refinery.dm`): the same
refusals, iron and gold ore loaded by hand and by belt, ice and coal
refused, iron smelted two lumps to a steel sheet, gold one to one, belts
taking its metal, and a lone lump of iron waiting for another.

Then orbital artillery (`code/modules/space/orbit_artillery.dm`): the battery
refusing off a station, uncabled, without shells, for a stranger and on a
sleeping or closed world; spotter and imagery salvos, their shells and
cooldowns and the strike they send; then the target side: no mark, a fresh
and a faded mark, imagery needing the party's own spy satellite and an
outdoor spot, a strike arriving through the inbox with its warning, the
salvo landing at the end within a tile, and a garbled strike burning up.

Then station defences (`code/modules/space/orbit_defences.dm`): armour
plates soaking strikes, a turret shooting them down, the hull holed once the
plates are gone, and turrets slowing a forced docking.

Then asteroid mining (`code/modules/space/orbit_asteroids.dm`): an
asteroid arriving with ore, drifting, held by a tether, mined out until it
crumbles, and an untethered one drifting on.

Last, freight routes (`code/modules/space/orbit_freight_routes.dm`): a
dispatcher idle until set up, loading the freighter at its pad from a crate,
waiting for propellant and for a sleeping world, a paused route, and a launch
with nobody at the pad flown for the route's party.

Not covered: a real save and restore of an orbit world, connected clients,
seams crossed by players, the drift loop itself (it needs clients; the probe
drives each step, and each pod step), and a full launch and deorbit through the transfer
agent (the travel path is the existing crewed-flight one).

It also checks the orbit chart (`code/modules/space/orbit_chart.dm`): a
steered chart with the arrival beacon in the middle, one station token per
party that owns a plane, named for the party and kept at a spot saved in the
registry, stations lying apart, a chart made again finding the same spots, a
new party charting a new station, a party with no plane left losing its token,
and an orbital helm outside a habitat module steering nothing.

It also checks the plane pool (`code/modules/craft/plane_pool.dm`): one pool
over the registry's planes, a site taking one plane, the cap sites share, the
pause switch kept in the registry and leaving station claims alone, slots of a
shared plane claimed lowest first and kept in the registry, and a plane that
is not emptied while a bunk is kept as home or a character is on it, then
emptied, released and its slots forgotten.

## Spacecraft

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/spacecraft_probe.dm 300
```

`spacecraft_probe.dm` runs on a 64 x 64 x 6 vacuum world and checks
spacecraft (`code/modules/space/spacecraft.dm`, `code/modules/craft/turf_body.dm`):
a helm in open space steers nothing, a helm in a module makes one ship of it
and the module docked to it, a second helm aboard is refused, a dry tank
keeps her where she is, thrusters move walls, floors, hatch, core, air, cargo
and crew a tile at a time for a unit of propellant each and stop short of
something in the way, a course takes her into a slot of the lanes and leaves
nothing behind, the lanes are not charted as a station, her token crosses the
chart burning propellant, a station that does not welcome her party leaves
her holding off, a welcoming docking port lets her in clear of the station's
hull and frees her slot, the ship and token are made again from the helm, the
arrival beacon takes anyone, and six modules are refused as a station.

## Multi-deck spacecraft

```
python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/multideck_ship_probe.dm 300
```

`multideck_ship_probe.dm` runs on a 64 x 64 x 12 vacuum world and checks
multi-deck spacecraft (multi-deck vehicles plan, Phase 6): a node in her hull
is not a fault, a node kit on her open deck hatch builds a deck on a berth
plane lent above the station without spending the station's planes, the deck
and a module docked to it join her (2 decks, 4 modules, 90 tiles), she is
found from either deck, berth planes are not charted, her decks share air
through the shaft, thrusters move both decks with crew and cargo and stop at
a rock beside the upper deck, the lanes stack two planes for her and her
upper deck holds the same slot above, the station and berth plane are left
empty and the berth plane is given back, a one-deck ship still shares the
lanes, arriving at a station with no deck above lends her a berth plane and
frees both slots, a station cannot grow a deck onto a plane lent to a ship,
a restart finds her decks again, five decks or six modules on one deck are
refused and four decks fly.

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
its lower deck on a lent berth plane, a built ship says so, the helm draws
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

`sites_probe.dm` runs on a 64 x 64 x 8 vacuum world and checks encounter
sites (`code/modules/space/orbit_sites.dm`): a fresh chart has five derelicts
and three asteroid fields clear of the beacon and holding no plane, the
beacon answers from anywhere while a site is found only within sensor range
and then stays charted, a site is built on a plane of its own when a ship
reaches it, a derelict is one to three dead modules, breached and airless,
with salvage in crates, the ship lies clear of it, a site stays while a ship
or a person is there and is taken away at the second look with nobody there,
a picked-over derelict leaves the chart and another turns up, a field has
asteroids with ore that keep their place and stays on the chart, the site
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
anyone, docking flights are well formed, a capsule docks at the berth on the
station's own plane with its deck against the hatch (the hatch counts as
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
it arrives on the arrival plane facing the world and pointing, the same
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
by a station's attitude error on its plane (either way round) and by a pod's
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
images which carry vacuum past a plane's edge are one a side of every edge
turf (three at a corner), black on the vacuum's plane with no mouse, made
once, and cover every tile within 17 of the plane from the nearest edge turf;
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

`docking_view_probe.dm` runs on a 64 x 64 x 6 vacuum world and checks the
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
