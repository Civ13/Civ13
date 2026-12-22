# Sparse level baselines

Native probe for [docs/sparse-baselines.md](../../docs/sparse-baselines.md). It
builds the game without its maps and startup, and runs small worlds (20x12, two
levels) in fresh DreamDaemon processes:

- **ground and building, fixture, orbit:** a save of an older build
  (`old-saves/`) loads with the same things in it, and so does a scene saved by
  this build. Each loads in a new process whose world has none of it.
- **generated:** an untouched level writes no cell; a changed one writes three
  and is rebuilt from its seed; another seed is refused.
- **authored:** an untouched map writes no cell; six changed cells come back
  exactly; with a later version of the map the six stay as players left them
  and the rest is as shipped now; a server where something changed since it
  started refuses the save.

```
source <byond>/bin/byondsetup
python3 tests/sparse_baselines/run.py --byond-bin <byond>/bin
```

Negative controls (`--negative-control NAME`): `contents-ignored`,
`kept-cells-cleared`, `seed-unchecked`.

`--against REF` also builds revision REF and compares the files both builds
write for the four older kinds byte for byte. `--write-old-saves` keeps REF's
files in `old-saves/`.
