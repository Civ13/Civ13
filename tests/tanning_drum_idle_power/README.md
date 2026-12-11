# Tanning drum tests

Run the idle power source checks with `python3 tests/tanning_drum_idle_power/test_tanning_drum_idle_power.py`.

Run the headless loading probe with the pinned BYOND build.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/tanning_drum_idle_power/hand_load_probe.dm 180
```

The probe uses ordinary left-clicks with six held materials and checks the hopper counts, capacity limit and untouched liquid tank. Separate open-bucket checks cover extracting tannin, washing a hide and tanning a dried hide.
