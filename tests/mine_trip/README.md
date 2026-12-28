# Local two-world mine test

`native_mine.py` is developer evidence, not a CI suite. It digs a pit mine,
sends two miners down and brings them back up between two full worlds on this
machine, the way the live region group does, without touching any server:

```
python3 tests/mine_trip/native_mine.py --byond-bin ~/byond-516.1694/byond/bin \
    --rust-g librust_g.so --output /fresh/dir
```

- It builds `gaia`, the mainland on `maps/nomads/nomads_gaia.dmm`, with
  `mine_trip.dm` appended to a temporary copy of `civ13.dme`, and runs a
  coordinator with a `far1` expedition slot and the group option `mines` on.
- A stand-in for the host's slot service answers the mine wish the way
  `expedition_slots.py` does: `mine_records.next_generation`, `build_mine`,
  compile `far1` on the built map with `config/mine.json`, start it and mark
  the slot started. When `far1` finishes it is stopped, its spill is read and
  `fill_store` moves it into the entrance store, and the slot is freed.
- On the land, the test clears a site, builds a pit head, asks the
  coordinator for the mine and sends both miners down through `depart()`.
- In the mine, both arrive at the way up. One leaves 10 coal and 5 planks on
  the floor and climbs up; the other is treated as asleep for 30 minutes and
  is carried up. The last one up having called the collapse, the world
  gathers its spill and reports itself empty.
- Back on the land, both miners must be at the head, the store must hold
  what was left, taking everything out must give back 10 coal and 5 planks,
  and the pit's head must be gone (a deep shaft must ask to be opened again).

With `--flavor deep` the land opens a gallery at storey -25 instead and sinks
a deep shaft from it (docs/rock-storeys.md, "Deep shaft"). The dig names that
storey, the mine formed is a deep shaft, both miners must come back up onto
the gallery on the same storey, and the store gives its things back there.

Each side writes `result-<role>.json`; the runner writes `summary.json` and
fails on a failed or missing check or a runtime error. Linux needs the i686
`librust_g.so` of rust-g 7.1.0. The whole run takes a little over 2 minutes.
Not covered: real player clients, guests, carts, the 6-hour timed collapse,
a deep shaft dug from a cave level, and drifts.
