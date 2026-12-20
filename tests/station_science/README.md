# Station science

`python3 tests/station_science/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 6x6 world
with one sealed room. It checks `code/modules/station_science/station_science.dm`:

- the station starts at research tier 0 and a tier 1 crate is locked;
- the research analyser takes electronics apart for points and refuses ordinary
  things;
- the microgravity lab accepts a sealed station room instead of a habitat module;
- lab batches raise the tier, which opens tier 1 crates while tier 2 stays locked.

`--negative-control no-tiers` stops tiers rising and must fail on the tier check.
`--negative-control no-analysis` stops the analyser crediting points and must
fail on the analyser check.
