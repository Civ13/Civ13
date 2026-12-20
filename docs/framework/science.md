# Station science

`code/modules/station_science/station_science.dm` keeps science small: the
station earns research points, and tiers of points open better crates at the
order console.

- `station_science()` returns the office (made on first use): `points`, a short
  `log`, and `tier()` against `station_science_tiers()` (100 and 300 points).
- `credit(amount, why)` adds points and announces a new tier at every research
  analyser.
- Points come from `station_science_batch(lab, goods)` (10 per microgravity lab
  batch, called from `finish_batch` in `space/orbit_lab.dm`) and from
  `/obj/structure/research_analyser`, which takes apart what
  `station_science_value(item)` prices: circuits, electronics, gems and
  protein crystals.
- The microgravity lab now also works in a sealed station room
  (`compartment_at`) on a map with open space (`open_space_eva()`).
- Cargo packs take a sixth column, the tier they need
  (`station_cargo_pack_table()`); `request()` refuses a locked pack and the
  console marks it.
