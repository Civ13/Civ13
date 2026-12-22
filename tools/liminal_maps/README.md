# Finite authored-room topology tool

This is the first independent source slice of the
[Liminal Facility design](../../docs/liminal/README.md). It assembles a small
finite chapter from original room families, checks physical sockets, zones,
footprint clearance and abstract objective/lock/exit reachability, then writes a
reproducible JSON bundle. It is not a registered or playable Civ13 game mode.

**Rooms:** the rooms and their furniture are in [rooms.py](rooms.py), with pictures in
[ROOMS.md](../../docs/liminal/ROOMS.md). A successful
topology check verifies the stated graph, clearance and progression rules. The
`export` command below turns a verified chapter into a static Civ13 map; the
finite game mode that gives it doors, objectives and an exit is separate work.

Run from a complete repository checkout with Python **3.11+**. Only the standard
library is used; no pip installation, engine, assets or native save is required:

```sh
python3 -m tools.liminal_maps preset --seed liminal-0 --out data/liminal/config.json
python3 -m tools.liminal_maps generate --config data/liminal/config.json --out data/liminal/chapter
python3 -m tools.liminal_maps validate data/liminal/chapter/plan.json
python3 -m tools.liminal_maps verify data/liminal/chapter
```

On Windows use a verified full Python executable, for example:

```powershell
$Python = 'C:\Path\To\Python\python.exe'
& $Python --version
& $Python -m tools.liminal_maps preset --seed liminal-0 --out data/liminal/config.json
& $Python -m tools.liminal_maps generate --config data/liminal/config.json --out data/liminal/chapter
& $Python -m tools.liminal_maps verify data/liminal/chapter
```

Every destination must be new, including an incomplete earlier output. Existing
files/directories, symlink/reparse output components and native saves are refused.
JSON inputs have a 2 MiB cap and reject duplicate keys/nonfinite values. Exit0
means the requested offline operation passed; bounded rejection returns1 and
writes rejection.json with every candidate outcome. Input/output errors return2.
There is no silent retry/repair, world read or player-change overwrite.

## What the small recipe implements

The recipe is arrival -> three main-floor rooms -> stairs -> two lower-floor rooms ->
service -> exit, with a side room on every main-floor room, one of which holds the marker.with an optional authored discovery alcove. Discovery grants FOUND_MARKER;
service requires it and grants SERVICE_DONE; the final door edge and exit require
service. These are monotone symbolic flags. Native interaction, locks, threat
AI, extraction timing and player inventory are not evaluated by the tool.

W/B cells are wall/solid-prop intentions; F is clear floor and
V is sealed void. Physical socket apertures must mate with matching facing/type/
width; unused sockets seal. The stored blueprint must reconstruct exactly from
the authored masks and links. The actor's full square footprint, not only a room
graph, must reach the required objectives/rooms/exit.

Config controls are documented in
[ROOM-GENERATION.md](../../docs/liminal/ROOM-GENERATION.md). Use example-config.json
or preset, then edit the new file. Bounds and invariants are validated before
candidate work. max_rooms is a resource cap, not a target room count. Full config,
including budgets, is part of the seed frame; replay requires the exact config.
The default recipe has twelve rooms and no general maze or return loop.
Only rotation0 and HUMAN_DOOR sockets are implemented.
Unsupported portal/service/hatch types reject explicitly.

`generate --reverse` reverses room/link raster construction and retains the same
canonical document/manifest. Outputs are plan.json, manifest.json, proof.json and
complete.json. Keep them together. Completion hashes plus semantic revalidation
bind config, catalog and versions; an edited/tampered bundle rejects.

The bundle also includes level-template.json and escape-scenario.json. Immutable
template identity excludes escape gate predicates and mutable/scenario state;
it is not a live or inhabited-level instance ID. No instance is created or reset.
The separate escape specification defaults to scenario year **1990**; use
`generate --scenario-year 1991` for another initial-policy year 1990-1993.
Changing the year changes the scenario identity without resetting geometry.
It records PENDING period equipment/prop/recipe/research allowlists, not actual
native filtering. Native readiness remains false. The powered-gateway scenario
is owned separately and can consume the template contract without inheriting
escape objectives, power logic or a mutable instance reset.

The default topology hash is pinned in `tests/liminal_maps/test_topology.py`.

## Static DMM export

`export` turns a verified chapter bundle into a static map that uses existing
the Civ13 types listed in `ASSETS` (rooms.py) and `FLOORS`/`WALLS` (native.py):

```sh
python3 -m tools.liminal_maps export data/liminal/chapter --out data/liminal/map
python3 -m tools.liminal_maps verify-export data/liminal/map --chapter data/liminal/chapter
```

The new folder holds `map.dmm`, `sidecar.json` (rooms, links, aperture tiles,
spawn, objectives and exit in native x,y), `export-manifest.json` (plan, layout,
catalog and exporter pins), `parse-back.json`, and `complete.json`, written last.
The exporter reads the map back and refuses to finish unless it equals the
intended layout. It also refuses a dense object on a walkable tile, furniture inside a
wall, content on void, and an existing destination. The tests compare each asset's
`solid` flag with that type's density in code. Wall joints and carpet wear are written
into the map, so map editors and static renders show them too.

Doors are open apertures, and the objectives, flags and exit exist only in the
sidecar. Nothing is registered as a game mode or map choice.
`tests/liminal_maps/native_compile.py` compiles Civ13
with the exported default chapter as the selected map (local evidence, about a
minute, needs the pinned compiler; the real `civ13.dme` is not changed). It does
not boot the world, so in-game appearance and collision are still unverified.

## Escape round (slice 4)

```sh
python3 -m tools.liminal_maps export data/liminal/chapter --out data/liminal/escape --mode escape
python3 -m tools.liminal_maps verify-export data/liminal/escape --chapter data/liminal/chapter
```

The escape export places the map metadata, a `JoinLateLiminal` start landmark at
each spawn, the route marker and service panel at the objective anchors, a sealed
egress gate on the far side of each SERVICE_DONE link and the extraction area over
the exit room. Static exports are unchanged. The sidecar lists the gate tiles.

In game (`code/game/objects/map_metadata/liminal_facility.dm` and
`code/modules/1713/liminal/liminal_round.dm`) one round datum owns all state:
PLANNED, VALIDATED, READY, EXPLORING, TASKS_DONE, EXTRACTING, then ESCAPED or
FAILED. The first Facility Surveyor to spawn starts the clock; others join in
the first 2 minutes, up to 12, and later arrivals cannot complete the escape. The marker
grants FOUND_MARKER, the panel then grants SERVICE_DONE and opens the gate; both
are shared and idempotent. Half of the connected living participants, conscious, holding the exit room for 20
seconds of elapsed `world.time` escape; the round fails after 15 minutes or when
no participant is alive. Hold, deadline and team size are bounded tunables.

That is the Team Escape. With five or more players on, the vote at the start (`round_types()`)
also offers Scattered: up to 24 people join in the first 5 minutes, each on an open tile far
from everyone else, and whoever reaches the open exit gets out at once. It ends when nobody
is left inside alive or at the deadline, and is lost only if nobody got out.
Someone who died in it is offered a creature nobody plays (`playable_creatures.dm`): it keeps
the pace, strikes and senses of the server's own, and people it could not notice are hidden
from its player.

The 1990 policy is enforced, not just labelled: the round only becomes READY if
every object on the map is on its prop allowlist, the kit is issued only from its
equipment allowlist (overalls, lace-up shoes, a flashlight), research is off and
the `liminal` recipe list is empty, so material crafting offers only utensils.
The Lights Out constructor and timer are not reused. The PvE map vote
(`code/processes/mapswap.dm`) offers the three ready-made maps; any other export runs
only when it is compiled as the selected map
(`native_compile.py --mode escape` checks that build).

`python3 -m tools.liminal_maps ready` writes the three ready-made maps in `maps/liminal`
(seeds in `ready_maps.py`; no main-floor room is on two of them, and most lights are out on
the Car Park, whose creature sees people only in the light), and `ready --check`
compares them with the generator. Run it after any change to the rooms or the exporter.
Each file is named after its map ID, as `scripts/mapswap.py` looks maps up.
`tests/liminal_mode/round_probe.py` boots each one and plays the round headless, from the
first steps to the escape.

`tests/liminal_mode/probe.dm` runs the round, policy, objects and metadata in the
shared resource-extraction fixture.

## Threat, light and sound (slice 5)

The escape export also places, from the room archetypes:

- **Lights.** Ceiling panels (`lamp_big/alwayson/backrooms`, unpowered, range 5) on a
  5 x 4 tile grid; a panel that would be inside a wall moves to the open tile beside
  it. Rooms marked `patchy` have about one dead panel in three, and `dim` rooms have a
  single panel. Panels hang over whatever is below them. The sidecar lists the working
  ones under `lights`.
- **Threat site.** One `LiminalThreat` landmark in the HUB, TRANSITION
  or LOWER room farthest (in link hops, never through a flag-gated link) from the spawns
  that holds no spawn, objective or exit, at least 12 tiles from every spawn. The sidecar records it as `threat`;
  a plan with no such room gets no site and no threat.

In game the facility area is indoors (half of the night light reaches the floor),
has BYOND's carpeted-hallway reverb and no looping ambience, and the round keeps a
single `Night` time of day, so the panels and the issued flashlights carry the
light. After a 30 s arrival grace the round places one listener (`listener.dm`, an
echofiend with its own body and art) at the
site, but only while no living human (participant, late explorer or someone in a
locker) is within 7 tiles of it or has an unblocked line to it within a screen
(opacity only, so darkness does not hide it); a dead one never
comes back. There is one for every four players, up to six, and in a Scattered round one more for
every death; those after the first appear at least 30 s apart on open tiles nobody can see. A world
that already holds threats (after a restore) counts them. The echofiend hunts by sound: footsteps
and other sounds within 15 tiles send it to investigate, and the stealth intent
makes no footsteps. Its own growls no longer cancel an investigation (a fix to the
shared monster). `threat_enabled = FALSE` on the map metadata turns it off.

Native boot of an earlier exported escape map (rooms 0.2.0, pinned 516.1688, Linux, agent control,
no client): the threat appeared at the site 30 s after the first Surveyor joined;
measured floor light was about 0.3-0.5 near lights and 0.07 in an unlit corridor;
a walking Surveyor 13 tiles away drew it through two room apertures in about 4 s,
one in stealth went unnoticed 3 tiles away; the sealed egress gate stopped it and
the opened gate let it through; no runtime errors. Simple-animal attacks only run
while a client is connected, so damage, pacing against real players, what a
client sees and hears, and group play are still unverified (slice 6).

## Native boundary and contributions

The Nomads terrain exporter is not reused as an indoor palette.

No external assets are copied. Source/RNG/IO provenance is in SOURCE-PROVENANCE.json.
Original code and room data use the repository license. Third-party art ports,
including individual CC-BY-SA files, need separate provenance/compatibility
review; no blanket repository license assumption is made.

Run the explicit offline tests:

```sh
python3 -I -B tests/liminal_maps/run.py --report data/liminal-tests.json
```

Add a focused negative control for each new contract, preserve old hash vectors
or bump content/algorithm/profile versions. Never mix native engine launchers or wildcard native-test discovery
into this bounded offline test runner. Passing tests do not prove native
appearance, collision, lighting/audio, threats, timers, group play or survival.
