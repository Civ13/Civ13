# Radio bands

Native probe for `code/modules/1713/radio_bands.dm`: a set's frequency (kHz)
decides its band. Longwave reaches the whole land and gets through rock;
mediumwave reaches the whole land but not deep underground; shortwave has a
ground wave, a skip zone and a sky wave; VHF and UHF need line of sight, with
walls eating VHF range faster. Deep underground (storey -2 or lower, or a cave)
every band above longwave reaches only sets within 15 tiles.

```
python3 tests/ecology_spawning/run_linux.py . tests/radio_bands/probe.dm 240
```
