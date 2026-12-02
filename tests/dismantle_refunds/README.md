# Clothing salvage

With the current pinned Linux BYOND, run the isolated secondary-action probe:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/dismantle_refunds/clothing_rags_probe.dm
```

It tears a suit through the real action timer, verifies the rag stack replaces
it in the same hand without affecting ground rags, and exercises off-hand and
floor fallbacks and cancellation on changing hands. No live server is used.
