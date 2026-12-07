# Stained glass

A glass cartoon is designed in the painting editor (five by five panes) and
set into an empty window frame; by day it glows into the room in its colours
(`code/modules/1713/stained_glass.dm`, docs/stained-glass.md).

- `test_stained_glass.py`: offline contracts: hooks, recipe, research, the
  pane geometry against Fable's generator and the art states. CI suite
  `stained_glass`.
- `probe.dm`: native probe of the drawn window, the glow by day and night,
  the art rule and shattering:

```
python3 tests/ecology_spawning/run_linux.py . tests/stained_glass/probe.dm 300
```

The native probe also installs a casement while plain and stained glazing are
underway. The glazier keeps the held glass or design, then can finish after the
casement comes out. A stained design that cannot leave the hand keeps its frame
and remains held.
