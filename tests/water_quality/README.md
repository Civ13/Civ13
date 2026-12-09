# Water quality checks

Run `python3 -B tests/water_quality/test_water_quality.py` for the offline checks.

Run `python3 tests/ecology_spawning/run_linux.py . tests/water_quality/drink_source_probe.dm 180`
on the pinned BYOND compiler for the isolated game check. It uses the normal
five-second drink action, including sources that are drained or dry up while
the character waits.
