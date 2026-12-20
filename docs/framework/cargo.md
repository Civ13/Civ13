# Station cargo

`code/modules/station_cargo/station_cargo.dm` gives a round map one station
budget and an uncrewed freighter.

- `station_cargo()` returns the office (made on first use): `budget`,
  `requests`, `approved`, `pads`, `displays` and a short `log`.
- Packs come from `station_cargo_pack_table()` (id, name, category, cost,
  contents as type = count, where a stack's count is its amount) and are built
  once by `station_cargo_packs()`.
- `request(pack_id, by, reason)` adds a request; `approve(request, by)` pays
  for it and calls the freighter; `deny(request, by)` drops it. Each returns a
  refusal or null.
- `call_freighter()` sets one timer (5 minutes) unless the freighter is already
  coming. Nothing else ticks. `freighter_arrives()` sells what is loose on the
  pads, then leaves a crate per approved order on the pads in turn.
- `cargo_sale_value(atom)` prices what the freighter takes: 50 for a crate, 2
  per building sheet, plus `/obj/map_metadata/proc/cargo_sale_bonus(atom)`,
  which a station goal uses for its goods, and what is inside.
- Structures: `/obj/structure/cargo_pad`, `/obj/structure/cargo_console`
  (anyone asks; badge access "cargo" approves and calls the freighter) and
  `/obj/structure/budget_display` (the budget as maptext). Sprites:
  `icons/obj/structures/station_cargo.dmi` from
  `tests/sprites/create_station_cargo.py`.
