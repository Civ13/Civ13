# Sheet music

Songs written down from an instrument's song panel, read back into any
instrument, copied by hand and kept in songbooks; a song played to its end
lifts the listeners' mood (`code/modules/1713/sheet_music.dm`,
docs/sheet-music.md).

- `test_sheet_music.py`: offline contracts: the song panel links and topic
  branches, the performance hook, recipe, research and art. CI suite
  `sheet_music`.
- `probe.dm`: native probe of blank paper, sheet contents, chord counting,
  the performance threshold, the songbook, and restarting playback:

```
python3 tests/ecology_spawning/run_linux.py . tests/sheet_music/probe.dm 300
```
