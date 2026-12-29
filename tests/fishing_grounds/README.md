# Fishing grounds

Code: `code/modules/1713/fishing_grounds.dm`. Design: `docs/fishing-grounds.md`.

```sh
python3 -m unittest discover -s tests/fishing_grounds -p 'test_*.py' -v
python3 tests/ecology_spawning/run_linux.py . tests/fishing_grounds/probe.dm
```

`test_source.py` is offline: the include, the absence of any fishing spot object
in code, maps and the land generator, and the order of checks in the cast.

`probe.dm` runs the production file natively in a 64x64 fixture (and the longline
and salt fish of `code/modules/naval/ship_fishing.dm`): water kinds and
capacities, one ground per 16x16 stretch and kind, takes, the reading a player
gets, regrowth at half stock, near full and from empty (with and without fish
in neighbouring grounds), the catch tables and the tool profiles, and breaking ice: tool times, the
water a broken tile opens to, refreezing, thickening and thawing through a
marker whose air the probe sets, and small boats at thick and rotten ice; and ice that forms and melts: the
front freezing from the shore and melting from its edges, deep and sea ice,
salt, kept-open channels, cracking under a load and the batched sweep.

`ice_front_perf_probe.dm` measures the sweep's tick cost on a 100,000-tile
water sheet in a thaw, in hard frost and while melting (run it with a 900 s
timeout); it is a measurement, not a CI job. It moves a
ground's clock back instead of waiting.

This replaces `tests/fishing_stock`, which pinned the removed fishing spot
object and the 8x8 open-sea stock.

Run the focused shore-haul probe with the pinned DreamDaemon:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/fishing_grounds/longline_haul_probe.dm 180
```

It sets a longline from dry shore and hauls it through the buoy interaction. A
depleted fishing ground should give the depletion warning. A freshly set line
over stocked water can come up bare without that warning.

`window_probe.dm` plays the rules of the fishing window
(`code/modules/1713/fishing_window.dm`) without a client: which fish show, what
a cast, a strike, a landing and a snapped line do to the bait and the stock, an
ice hole, an underground pool, walking off, and the plain cast for a person
without a window. The page has its own tests in
`tgui/src/interfaces/Fishing/`.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/fishing_grounds/window_probe.dm
```
