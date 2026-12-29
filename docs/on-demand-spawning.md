# On-demand populations

Code: `code/modules/ecology/on_demand_spawning.dm`. Users: land wildlife
(`land_wildlife.dm`), surface sea life (`naval/sea_surface_life.dm`), whales
(`naval/whaling.dm`) and cave fauna (`multiz/storey_cave_fauna.dm`).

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
| `owns(A)` | TRUE when the population counts, keeps or removes A (default: any `mob_root`) |
| `keep_anyway(A)` | TRUE to keep an unwatched animal this cycle (default: being pulled) |
| `mob_kind_key(A)` / `kind_key(K)` | the key an animal and a kind count under (default: the type path) |
| `kinds_near(V)` | the kinds worth trying around visitor turf V (default: `kinds()`) |
| `make_animal(K, T, index)` | makes herd member `index` of K at T (default: `new K.path(T)`) |

Every concrete subtype (one with `mob_root` set) runs automatically; there is
nothing to register. `on_demand_population(path)` returns the running
instance, and a test can call `cycle(list_of_turfs)` on it to stand in for
visitors (see `tests/whaling/probe.dm`).

## Land wildlife

Code: `code/modules/ecology/land_wildlife.dm`; probe
`tests/ecology_spawning/on_demand_probe.dm`.

On maps with `ecology_on_demand` (every Nomads map), the ecology spawner no
longer tops up a standing map-wide population. `/datum/on_demand_population/land_wildlife`
uses the ecology species table instead: kinds whose biome is at the visitor or
at the edge of the ring, each capped at the species' habitat-sized target and
the map's `ecology_wildlife_cap`. Visitors are living players and Ada
characters out of practice rooms. Sites follow the usual
habitat rules, stay out of busy (settled) heatmap cells and away from crowds.
Herds start 18-30 tiles from a visitor, and additional members can scatter up to
three tiles farther. The visitor's share of 12 counts animals within 33 tiles.
Animals are removed past 48 tiles.

Owned animals never vanish. Its `mob_root` is every simple animal, so `owns()`
narrows it to animals marked `on_demand_transient`: the ones it spawned, wild
young born beside them, and, once per world start, plainly wild animals
already standing in the open (an ecology species with no friend, name, lead,
rider, buckle, taming trust or homing loft, a domestic kind still wild).
Any of those stakes (`someones_animal()`) later clears the mark for good.

World saves keep only animals somebody has a stake in (`save_skips_wildlife`).
Living temporary animals are left out, and so is every other wild one
(`untamed_wildlife()`), also in the short records of animals put away while
nobody is near (`npc_lod_v1`). Still saved: carcasses, which rot as usual;
animals inside something; kinds this land doesn't bring back
(`wildlife_returns()`); and chickens, turkeys and camels that aren't temporary
(`animal_kept_untamed()`), since they have no taming to tell a kept one by.
Those three are not adopted at world start either.

Hunting memory: each temporary animal people kill marks its 32x32 block;
new animals are refused there with 20% per remembered kill (at most 90%),
and one kill is forgotten each half hour. Trap lines (`stone_age_traps.dm`)
roll their catches when someone looks, so on wildlife ground they count one
unseen animal unless the block holds three or more remembered kills.

## Surface sea life

`/datum/on_demand_population/sea_surface` (`code/modules/naval/sea_surface_life.dm`)
keeps dolphins and sharks on the open sea around players aboard a ship under
way (not dived) or swimming in open salt water: four around each, placed 10 to
16 tiles out, gone once nobody is within 30, at most 24 on the map. They stay
on open sea and never pass under a hull. Probe: `sea_hazard_checks()` in
`tests/naval_carrier/bilge_probe.dm`.
