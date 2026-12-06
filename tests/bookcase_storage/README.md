# Bookcase storage

Run the isolated native check from the repository root:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/bookcase_storage/probe.dm 150
```

It uses the production bookcase click handler to check that a book which
cannot be put away stays in hand and does not change shelf fullness. After
the restriction is removed it stores that same book without dropping the
other held item. It verifies shelf state, inventory and preserved book details,
not the client picker or a full save round trip.
