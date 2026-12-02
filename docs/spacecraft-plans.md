# Spacecraft plans

A ship's draught (design sheet) can carry a spacecraft plan: the habitat
modules of a ship on up to four decks (`SPACECRAFT_MAX_DECKS`), each deck a
5 x 5 grid of module slots (`SPACECRAFT_PLAN_SIDE`), north to the top, deck 1
the lowest. Code: `code/modules/space/spacecraft_plan.dm`,
`spacecraft_plan_checks.dm` and the window `spacecraft_designer.dm`. Ships
themselves are in `spacecraft.dm` ([craft core](craft-core.md)).

## Pieces

| Key | Piece | Kit |
| --- | --- | --- |
| H | Bridge: the module the orbital helm stands in | habitat module kit + orbital helm |
| Q | Quarters (two bunks) | habitat module kit |
| G | Greenhouse | greenhouse module kit |
| W | Workshop | workshop module kit |
| S | Storage | storage module kit |
| N | Node (deck hatch) | node module kit |
| A | Airlock | airlock module kit |

Side-by-side modules on a deck dock. A node over or under a node on the next
deck is a shaft that joins the two decks.

## Checks (kind `spacecraft_plan`)

- Error: no bridge, or more than one.
- Error: more than 5 modules on a deck or 12 in all (she would be a station).
- Error: a module not joined to the bridge, beside another or through a shaft.
- Warning: no airlock.
- Notes: no quarters past the bridge, no greenhouse, a node with no node over
  or under it.

- Warning: reaching full speed and stopping again would take more than her
  tank holds. Otherwise a note says how many such passages a tank gives.

## Figures

The designer's "In flight" lines and the plan's summary come from
`/datum/spacecraft_plan/proc/figures()` (`spacecraft_figures.dm`): the tiles
of hull her main engine pushes (docked modules share a wall), the seconds of
full burn that bring her to full speed, her tank, what a 25 square passage
costs in propellant and time, what reaching full speed and stopping costs,
the minutes of full burn in a tank and how far the tank takes her on her
thrusters. Every ship has the same engine and tank, so a bigger hull is
slower to start and stop and burns more for the same passage.

No figure is reckoned twice: the plan calls the procs the built ship uses
(`spacecraft_footprint()`, `spacecraft_full_accel()`, `spacecraft_step_burn()`
and the thruster procs in `spacecraft.dm`; `chart_passage_seconds()` and
`chart_passage_burn_seconds()` in `craft/chart.dm`, which the helm's own
estimate reads).

## Design code

```
C13CRAFT/1/<name>/<deck,col,row,piece>;...
```

## Building and drawing

- **Build to plan:** hold the plan at an orbital helm that stands in a module
  while she lies off a station or the arrival beacon (not in the lanes). The
  helm's module is the bridge. Every planned module not yet built unfolds
  from module kits in hand, on her floors or in crates aboard; nothing is
  built unless every kit is there and every slot is clear. Decks above or
  below go on the planes linked there or on berth planes lent for them
  (`spacecraft_berth_decks()`). An existing module in a planned slot must be
  the planned kind.
- **Draw her plan:** blank paper used on the helm draws the ship she is.

## Tests

`python3 tests/ecology_spawning/run_linux.py . tests/orbit_world/spacecraft_plan_probe.dm 300`
checks the examples and codes, every check, building the freighter example to
plan from a crate of kits (its lower deck on a lent berth plane), refusing
without kits, "already built", drawing the plan back from the helm, and a
one-deck cutter. It also compares the plan's figures with the built ship: her
tiles of hull, her engine's push, a measured burn to full speed and back to
rest, the helm's passage estimate and a tile on her thrusters.
