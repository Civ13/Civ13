# Locket storage regression

Run the headless fixture with the repository's pinned BYOND compiler:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/locket_storage/probe.dm 180
```

The fixture uses real locket and inventory interactions. It checks that putting
paper inside moves only that paper, leaves a locket held in the opposite hand
alone, and releases the same note when reopened. It also checks that stuck or
unheld paper stays put and that a second note cannot replace the first.
