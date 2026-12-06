# Wall-mounted furniture

`python3 tests/wall_mount/run.py --byond-bin <BYOND bin>` compiles the
committed game sources with normal startup disabled and, on a 16x16 world,
checks `code/game/objects/structures/wall_mount.dm`:

- rock, wall turfs and finished built walls count as walls; open floor and an
  unfinished wall do not;
- the assembly benches, joiner's bench, bookcase, filing cabinet, repair
  bench, research bench, writing desk and parts cabinet offer "Fix to Wall";
  a closet does not;
- a free-standing bench blocks its tile; the wall beside it is found, sides
  with no wall are refused, and nothing changes without a hammer in hand;
- fixed to the wall it stops blocking the tile, is pushed back 10 pixels
  toward the wall, stays usable from beside it and keeps its fixed state in
  the saved fields;
- a wrench cannot unfasten it while it is on the wall; only one piece goes on
  each wall side of a tile;
- taken down it blocks the tile again and a wrench works again; a loose piece
  is fastened down when it goes on an east wall and shifts sideways;
- no runtime errors.

The probe runs on `git archive HEAD`, so commit first. It needs the pinned
compiler (`bash scripts/cloud_byond_setup.sh`).
