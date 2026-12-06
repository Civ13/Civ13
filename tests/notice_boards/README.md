# Notice boards

Native probe for the town notice board and Val's newcomer visit (see `docs/notice-boards.md`).

```
source <byond>/bin/byondsetup
python3 -B tests/notice_boards/test_sources.py
python3 -B tests/notice_boards/run.py --byond-bin <byond>/bin --output <empty folder>
```

The fixture has no connected client, so the newcomer is a `/mob/living/human/town_newcomer` whose `recruitment_account()` returns its owner key. Everything else runs through the game's own procs.
