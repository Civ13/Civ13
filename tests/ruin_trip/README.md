# Local two-world Buried Ruin test

`native_ruin.py` is developer evidence, not a CI suite. It finds a ruin map,
digs its stair, sends two explorers down into the ruin and brings them back up
between two full worlds on this machine, the way the live region group does,
without touching any server:

```
python3 tests/ruin_trip/native_ruin.py --byond-bin ~/byond-516.1689/byond/bin \
    --rust-g librust_g.so --output /fresh/dir
```

- It builds `gaia`, the mainland on `maps/nomads/nomads_gaia.dmm`, with
  `ruin_trip.dm` appended to a temporary copy of `civ13.dme`, and runs a
  coordinator with a `far1` expedition slot and the group options `mines` and
  `ruins` on.
- A stand-in for the host's slot service forms the wanted ruin the way
  `expedition_slots.py` does (`mine_records.next_generation`, `build_ruin`,
  `config/mine.json`), compiles and starts `far1`, and when the ruin is done
  stops it, moves its spill into the store at the stair (`fill_store`) and
  marks it explored (`spend_ruin`).
- On the land: a Survey map is issued, its X put on a cleared site, the map
  read close by, the stair dug there, the ruin asked for and both explorers
  sent down through `depart()`.
- In the ruin: both arrive at the stair up, the deadline starts with them,
  the supply cache and the vault each give exactly their lot and nothing more
  when opened again, then the deadline is run out: both are hurried up and
  the ruin gathers its spill.
- Back on the land: both explorers come up at the stair, the store fills,
  the coordinator says the ruin is explored, taking everything out gives the
  loot back, and the emptied stair crumbles.

Each side writes `result-<role>.json`; the runner writes `summary.json` and
fails on a failed or missing check or a runtime error. Linux needs the i686
`librust_g.so` of rust-g 7.1.0. Not covered: real player clients, fights with
the guardians, the Expedition and Deep Reliquary tiers in game (the generator
tests cover their maps), and maps found while mining.
