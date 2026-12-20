# Sink refill park

A sink, well or puddle refills on a 6 s loop only while it is below
`max_volume`. Once full (or on the mains) it parks (`refill_parked`), and any
code that takes water out calls `sink_wake()` to restart the loop.

- `python3 -B -m unittest discover -s tests/sink_refill_park`
- `python3 tests/ecology_spawning/run_linux.py . tests/sink_refill_park/probe.dm 120`
