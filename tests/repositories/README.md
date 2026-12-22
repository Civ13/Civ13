# Repositories and cache backends

`python3 tests/repositories/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 4x4
world. It checks `core/core/datums/repository.dm`:

- the memory backend keeps values, expires them after their time to live and,
  when capped, drops the least recently used entry;
- the weak backend never keeps an object alive: a deleted object drops out;
- `repository(kind)` makes one repository per kind; `add`, `get`, `has`,
  `where`, `all` and `remove` keep and list entries and call `on_add` and
  `on_remove`; `get` never loads, `fetch` loads a missing entry once through
  `load()` and keeps it;
- the atom repository gives objects persistent ids, finds any object a lazy
  reference names, and treats an object kept by the unloaded-object store as
  existing but not held here.

`--negative-control no-load-cache` stops `fetch` keeping what it loaded and
must fail on the fetch check. `--negative-control no-registry-fallback` stops
the atom repository asking the lazy reference registry and must fail on the
lazy reference check.
