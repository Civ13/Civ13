# Motorcycle riding checks

Run the source checks with `python3 -B tests/motorcycle_riding/test_sources.py`.

Run the isolated rider-overlay regression with the repository's pinned BYOND:

```sh
python3 -B tests/ecology_spawning/run_linux.py . tests/motorcycle_riding/crash_overlay_probe.dm 180
```

The regression calls the motorcycle's vehicle check with a dense obstacle at
speed 3 and with a rider moved off the motorcycle's tile. It checks the two
rider covers before and after each exit and verifies that the color overlay
on the frame stays in place. It inspects BYOND's overlay list without a client.
