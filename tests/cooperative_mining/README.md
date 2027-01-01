# Cooperative Mining Tests

- `test_cooperative_mining.py`: Offline CI contract and discrete-tick rate integration suite verifying cooperative work-rate pooling, progressbar synchronization, mid-swing joining, lead departure handoff, lazy session cleanup, and wiring across all seven pickaxe mining targets.
- `probe.dm` / `run.py`: Full-source native BYOND `516.1694` (`DreamDaemon ... none -trusted -invisible`) probe exercising solo vs. 2-miner and 3-miner underground wall speedups, mid-swing joining, lead departure handoff, self-stacking refusal, deep gallery rock faces (including shared steel pickaxe tier on deep uranium veins), mountain seams, quarry clusters (including a blocked output, which credits nobody), helper practice by share of the work, and helpers who leave or drop the pick just before the finish. The offline suite models the rates in Python; only the probe runs the game code.

Run offline unit tests:

```bash
python3 -m unittest tests/cooperative_mining/test_cooperative_mining.py
```

Run native DreamDaemon probe:

```bash
python3 tests/cooperative_mining/run.py
```
