# Medieval visor rendering

`python3 tests/medieval_visor/test_toggle.py` checks the redraw contract for
the three sallets and the hounskull bascinet.

With the pinned BYOND toolchain, run the production verb and renderer in the
isolated Linux fixture.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/medieval_visor/probe.dm 180
```

The probe checks the worn head and hair layers immediately after the visor
closes or opens. It does not connect a graphical client.
