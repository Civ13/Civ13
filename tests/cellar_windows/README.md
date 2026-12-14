# Cellar windows

Windows set high in a cellar's earth wall that look out at the ground outside
(`code/modules/multiz/storey_cellar_windows.dm`, sheet
`icons/obj/cellar_window.dmi` from `tests/sprites/create_cellar_window.py`).

- Offline: `python3 -m pytest -q tests/cellar_windows/test_sources.py`
- Native probe (pinned BYOND, `bash scripts/cloud_byond_setup.sh` once):
  `python3 tests/cellar_windows/run.py --byond-bin <dir with DreamMaker and DreamDaemon>`.
  It archives `HEAD`, so commit first. It checks the build rules, the window
  well, the wedge of ground seen through the window, a wall outside cutting
  the view short and the earth closing in when the window is taken down.
