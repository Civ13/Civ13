# Free view

A view each player can turn to any angle (`code/modules/free_view/`).

```bash
python3 tests/ecology_spawning/run_linux.py . tests/free_view/probe.dm 200
```

The probe has no client, so it checks the parts that need none: what lies and what stands, the angles and matrices, the
depth order and the held movement keys. How a turned view is drawn is seen in a real Dream Seeker only.
