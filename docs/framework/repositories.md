# Repositories and cache backends

`core/core/datums/repository.dm` is the framework layer for finding objects by id.
Use a repository instead of a `for (... in world)` scan or a new global list.

| Piece | What it does |
| --- | --- |
| `repository(kind, type)` | The one repository for `kind`, made on first use (no global initialiser cost) |
| `get(id)` | The object this world holds under `id`, or null. Never loads |
| `fetch(id)` | `get(id)`, then `load(id)` for an object the cache does not hold, kept once found |
| `add`, `remove`, `has`, `count`, `ids`, `all`, `where(field, value)` | Keep and list entries |
| `on_add(id, D)`, `on_remove(id, D)` | Hooks for a kind that reacts to entries coming and going |
| `/datum/cache_backend/weak` | Default backend: weak references, so the cache never keeps an object alive |
| `/datum/cache_backend/memory` | Values in a list, with optional time to live and least-recently-used size cap |
| `atom_repository()` | World objects by persistent id, over the lazy reference registry (`core/core/datums/lazy_ref.dm`) |

A new kind overrides `id_field` or `id_of()`, and `load()` when its objects can
live somewhere other than this world's memory (a save, an unloaded area, or
another region through the transfer agent). A new storage overrides the
backend procs (`get`, `set_value`, `remove`, `keys`, `clear`, `sweep`) and is
returned from the repository's `make_backend()`.

Planned next steps, in order: repositories for characters, accounts and
factions in place of the busiest world scans; a backend over the region
transfer agent so `fetch` and lazy references reach objects on another region;
then on-demand loading through the existing `/datum/unloaded_store` hooks.

Tests: `tests/repositories/run.py` (native probe with two negative controls).
