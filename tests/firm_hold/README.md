# Moving furniture with a firm hold

Run the native probe with the pinned BYOND version.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/firm_hold/probe.dm 180
```

It checks that a plain pull leaves an anvil, a chair, a loom and other standing furniture where it is, that a pull
with grab intent and an empty hand moves it, that Set in Place and a wrench fasten it again, and that both states are
saved. Bolted things, pipes, vehicle seats, an occupied chair and an anvil somebody works at are the refused cases.
It also breaks up a stone anvil with a wooden hammer.
