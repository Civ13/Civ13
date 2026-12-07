# Concurrent rail-car servicing

The isolated BYOND probe uses the normal train interaction with two mechanics
working on the same car. The first job performs the repair; the second keeps
its oil or replacement shoes. A set of shoes that cannot be released is not
consumed.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/train_servicing/concurrent_probe.dm
```
