# Away workers in a whole world

`run.py` boots the real Gaia map twice with the game's own away-work process
running, and nothing in `probe.dm` moves a worker itself:

1. `work`: sleeping members get a stockpile and loose wood near their beds and are
   set to work for up to 12 minutes. The world is then saved.
2. `resume`: a new daemon restores that save. The workers must come back, with
   their stockpiles, and be asleep in their own beds after nightfall.

```bash
python3 tests/npc_live_world/run.py                      # the bare map, one made-up member
python3 tests/npc_live_world/run.py --save <copy>        # a COPY of Gaia's map_saves folder
```

A save takes about 5 minutes to restore and 2.5 to write, so allow 35 minutes for
both stages. The output directory holds a copy of the save: keep it outside the
repository and delete it afterwards. Results name characters by number only.
Members who are ill, hurt or held elsewhere are counted under
`sleepers_refused` and not used.
