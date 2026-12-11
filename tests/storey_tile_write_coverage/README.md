# Direct turf-write coverage
Run `python3 tests/storey_tile_write_coverage/test_coverage.py`. The CI policy
suite runs it even when a change does not touch the multiz module.

A BYOND turf is the backing ground tile; a constructed storey's floor sits on
that turf but is not a replacement for it. The inventory catches new or changed
direct `ChangeTurf` calls anywhere under `code/`, including inherited calls.
It strips comments and strings and counts duplicates. File, enclosing path,
and call line shape identify a record; moving a line within a proc does not
change its record.

For a new write, determine whether it modifies physical ground, map generation,
a native z-level, or a built storey through an explicit mapping. Use a
storey-aware object or operation instead of `ChangeTurf` for floor finishes,
unless the actual backing terrain must change. Record the call's classification,
the guard or invariant that makes it safe, and the appropriate test in `why`.
Remove records for deleted writes. `legacy-unreviewed` is an audit backlog,
not an approval or a class to use for new code.

This is a change detector, not a DM parser or a behavioral guarantee. It does
not infer the target of dynamic calls, map indices, range, or generic object
placement. Extend coverage by action family. Confirm user-visible writes in
native tests using the same physical tile on two different storeys, an ordinary
single-storey map, and real connectors where appropriate.
