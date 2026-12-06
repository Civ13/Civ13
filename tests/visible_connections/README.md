# Visible connection renders

`render.dm` draws a block of real game atoms (turfs, objects, their underlays
and overlays with pixel offsets and layers) into a PNG from inside a headless
probe. It is included by `tests/aqueducts/probe.dm`,
`tests/cable_risers/probe.dm` and `tests/factory_automation/pipes_probe.dm`,
and writes only when `CIV13_PROBE_RENDER_DIR` names a directory:

```
CIV13_PROBE_RENDER_DIR=/tmp/renders python3 tests/ecology_spawning/run_linux.py . tests/aqueducts/probe.dm
```

Without the variable the probes run as before and write nothing.
