# Save record and memory extraction on the engine

`test_snapshot_custody.py` checks the source offline and runs in CI. `run.py` runs
the real thing on Linux in about three minutes: a save, a process killed while it
loads that save, the next start, a changed file with and without `enforce`, and a
journal that cannot be read. It also copies a crate out of memory before the save and after
the crash, and compares the two. Its docstring lists the cases.
