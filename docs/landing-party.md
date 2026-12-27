# The landing party prototype

One crew of two to six comes down on Mars in one lander and prints a room to live in. The map is `maps/landing_party/landing_party.dmm`
("Sol Zero"). It is in no vote list: a host starts it by name. Everything is Civ13's own design.

| Part | Where |
| --- | --- |
| The lander on its way down, how it flies, the touchdown | `code/modules/landing_party/descent.dm` |
| What the crew see | `code/modules/landing_party/descent_view.dm` |
| Panels, buttons and calls | `code/modules/landing_party/descent_stations.dm` |
| The map, the role, joining | `code/modules/landing_party/party_map.dm` |
| The Loom, its pieces, the room and its air | `code/modules/landing_party/loom*.dm`, [compartments](framework/compartments.md) |
| The landed Kettle | `code/modules/space/lander_kettle.dm`. Its dome shows in the Tilted View alone, to whoever is neither inside nor right behind it (`tilt_cut()`) |
| The rock of the ridges | `/turf/floor/dirt/underground/rust` in `code/modules/space/barren_world.dm` |

## The way down

`/obj/structure/descent_craft` holds the crew and starts 600 metres up, sinking at 22 m/s and drifting some way. `keep_going()` runs it
every tick: it reads the pilot's keys, moves the lander on with `fly()` and brings every screen up to date.

- The pilot sets a sink rate (Q slower, R faster, or the buttons) and the engine holds it. The movement keys lean the lander, which
  pushes it sideways until it is leaned back.
- Holding a height burns 3.71 units of fuel a second, Mars's pull. A careful landing takes under a minute and about half the fuel.
- Near the edge of the map the guidance pushes back.

`descent_grade()` judges the landing by the sink rate, the drift, the lean, the ground and the legs:

| Grade | What happens |
| --- | --- |
| Soft, firm | The Kettle stands whole. The cargo is at the hatch. |
| Hard | A leg buckles, the crew are bruised, the cargo lies up to 5 tiles away. |
| Crash | Three hull panels are open, the legs are broken, the crew are hurt, the cargo lies up to 9 tiles away with a patch kit for each hole. |

No landing kills anyone. After the touchdown `set_down()` puts a real `/obj/structure/landed_lander/kettle` on the nearest open ground,
lets the crew out on its deck and deletes the craft.

## Who does what

The pilot sees the ground and how the lander moves over it. How high they are, what is left in the tanks and how good the ground is are
on the callers' three pages. A caller also marks the place to land, by a click on the ground or on the chart, and works the legs.
Each call shows large on every screen. Someone alone has both panels. When the pilot passes out or leaves, someone else can take over.

## What the crew see

The scene is drawn on each client's screen on `DESCENT_PLANE`, over the map. The ground is one picture of the whole map
(`tests/sprites/create_descent_ground.py`), scaled for the height and squashed as the Tilted View squashes it. It fades between 40 and
30 metres up, and the real map lies under it at the same scale. The craft follows the ground below 90 metres, so that part of the map
is already there. Dust covers the moment in which the real Kettle takes the place of the drawn one.

After a change to the map, draw both pictures again: `python3 tests/sprites/create_descent_ground.py`. The chart and
`descent_ground()` must agree; the probe checks that.

## The map

`python3 -m tools.procedural_maps body --body landing --seed landing-1 --out <new folder>` makes the map and its height file.
It is Mars's ground with more level places to land on.

## Checks

- `python3 tests/ecology_spawning/run_linux.py . tests/landing_party/probe.dm 400`: flight, grades, chart, crew, joining, touchdown.
- `python3 tests/ecology_spawning/run_linux.py . tests/loom/probe.dm 400`: the Loom, its pieces and the room.
- `python3 tests/sprites/create_descent_ground.py --check`, `create_descent_gear.py --check` and `create_loom.py --check`.

## Not built yet

- Saving the expedition. The world starts afresh with each round, and the air of a printed room is not saved.
- More than one lander, and crews that compete.
