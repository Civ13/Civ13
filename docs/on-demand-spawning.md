# On-demand populations

Code: `code/modules/ecology/on_demand_spawning.dm`. First user: seabed sea life
(`code/modules/1713/machinery/modular_vehicles/ships/sea_life.dm`).

Some animals cost too much to keep as a standing population. An on-demand
population exists only around **visitors**, the players who could meet it.
Each ecology cycle (`ecology_spawning.dm`, every 60 s) calls
`on_demand_cycle_all()`, and each population:

1. removes its living animals (every living mob of `mob_root`) that no visitor
   is within `keep_range` of and no player can see (`view_margin`); animals
   being pulled or played are kept;
2. around each visitor, counts its animals within `local_range` and tops up to
   `local_share`, at most one herd (`herd_min`-`herd_max`) of each kind, placed
   in a ring `ring_min`-`ring_max` tiles out and out of sight, never past the
   kind's ceiling (`kind_ceiling()`), the population's `cap()` or the
   per-cycle `budget`.

Nothing it spawns is saved (`spawned()` clears `should_save`; give the mob type
`should_save = FALSE` too, so old saves drop them).

## Adding a scenario

Subclass `/datum/on_demand_population`, set `name`, `mob_root` and any ranges,
and override:

| Proc | Returns |
| --- | --- |
| `ready()` | TRUE when it can run on this map |
| `level()` | the z-level it lives on, or 0 for any |
| `visitor_at(M)` | the turf where living client mob M counts as a visitor, or null |
| `kinds()` | a list of `/datum/on_demand_kind` (or a subtype): `name`, `path`, `herd_min`, `herd_max`, `max_target` |
| `cap()` | most animals alive at once on the map |
| `kind_ceiling(K)` | most of one kind alive at once (default `max_target`) |
| `site_ok(T, K)` | TRUE when K may stand at T |
| `spawned(A, K)` | hook on each new animal (call `..()`) |

Every concrete subtype (one with `mob_root` set) runs automatically; there is
nothing to register. `on_demand_population(path)` returns the running
instance, and a test can call `cycle(list_of_turfs)` on it to stand in for
visitors (see `tests/submarine/sea_life_probe.dm`).
