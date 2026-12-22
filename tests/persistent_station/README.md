# The persistent station on her real map

Native probe for [docs/persistent-station.md](../../docs/persistent-station.md).
It builds the game with `maps/EFT/station_extended.dmm` and runs three fresh
DreamDaemon processes, each on the save the one before it left:

- **write:** an untouched station's first save writes none of her cells; then
  walls are built and taken down on three decks, a chair is moved, a toolbox
  goes into a locker, a battery and the reactor change, a post is given, the
  budget is spent, a room loses air, and she is saved again.
- **read:** that save is loaded: every change is back and nothing else differs,
  and saving her again writes the same cells. Then a crew member leaves on the
  shuttle and she is saved with the shuttle away.
- **away:** that save is loaded: the shuttle is still out with the time she had
  left, flies in and brings the crew member back. She is saved once more while
  somebody drifts about outside.

```
source <byond>/bin/byondsetup
python3 tests/persistent_station/run.py --byond-bin <byond>/bin [--savestream-bin <folder>]
```

It prints the size, cells and time of each save and load. `--why` only saves the
untouched station and prints, for each cell that was written, what it says now
that it did not say when the shipped map was recorded: run it when a change to
the game makes an untouched station write cells. `--output` keeps the evidence.

Negative controls: `batteries-run-on`, `budget-forgotten`,
`shuttle-forgets-time`,
`count-too-early`. No client connects, so joining and leaving by a real
player are not part of it (`tests/station_characters` covers the character
record).
