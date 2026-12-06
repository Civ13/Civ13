# Bell save and restore

Run the full-source probe with the pinned BYOND toolchain in an isolated
workspace:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/bell_stand/probe.dm 150
```

The probe rings a handbell, an ordinary bell stand, and a church bell through
their actual interactions, then saves each while ringing. It checks that the
process-local cooldown stays out of the save, a legacy cooldown is ignored,
stands reload with the quiet sprite, and the restored bells can ring again.
