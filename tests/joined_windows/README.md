# Joined windows

Full-tile windows for the plank, brick and stone brick wall families
(`code/game/objects/structures/window_joined.dm`, sheet
`icons/obj/windows_joined.dmi` from `tests/sprites/create_joined_windows.py`).

- Offline: `python3 -m pytest -q tests/joined_windows/test_sources.py`
- Native probe (pinned BYOND, `bash scripts/cloud_byond_setup.sh` once):
  `python3 tests/joined_windows/run.py --byond-bin <dir with DreamMaker and DreamDaemon>`.
  It archives `HEAD`, so commit first. It checks wall and window joins in
  both run directions, glazing, breaking, removing a wall, corner refusal and
  an item put on a sill.
- Regenerate the sheet: `python3 tests/sprites/create_joined_windows.py`
  (`--check` verifies it, `--preview out.png` draws sample runs).
