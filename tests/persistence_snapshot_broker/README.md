# Snapshot broker

Offline source checks, run by the `persistence_snapshot_broker` suite in `scripts/ci_baseline.py`:

    python3 -m unittest discover -s tests/persistence_snapshot_broker

The journal, its selections and the `restore_policy` adapter on the pinned engine:

    python3 tests/ecology_spawning/run_linux.py . tests/persistence_snapshot_broker/probe.dm 60

The probe calls the adapter's procs in the order `gameticker.loadmap()` does. It loads no save.
Real saves, loads and the journal on disk are tested in `tests/snapshot_custody/`.
