# Chainsaw wear

Run with the pinned BYOND compiler and DreamDaemon in an isolated test environment:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/chainsaw_wear/probe.dm
```

The headless probe exercises the production item wear path. Fresh saws and saws
with legacy component fields must not leave hatchet heads when they break. An
ordinary hatchet still returns its usable head when its handle fails.
