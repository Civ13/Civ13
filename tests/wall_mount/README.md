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
  toward the wall (less where its picture leaves less clear margin, so it
  never draws over the wall), stays usable from beside it and keeps its fixed state in
  the saved fields;
- a wrench cannot unfasten it while it is on the wall; only one piece goes on
  each wall side of a tile;
- taken down it blocks the tile again and a wrench works again; a loose piece
  is fastened down when it goes on an east wall; a full-width desk does not
  move at all;
- sinks, kitchen sinks, toilets, urinals and showers offer "Fix to Wall";
  wells, puddles, latrines, outhouses and tubs do not, nor do they show the
  inherited action;
- a fixture built beside a wall turns its back to it and sits flush by the
  gap its own picture leaves (sink 14 px on side walls, kitchen sink 12,
  toilet 1 on a south wall, measured with its lid raised); a urinal refuses a south wall (it has no
  north-facing picture);
- a fixture placed with its back to a wall and no offset of its own settles
  against it; a mapped offset is left alone; one with no wall stays centred;
- a wall outlet turns to the wall and draws on the wall tile (11 px on side
  walls, 13 px north and south), and recentres with no wall;
- no runtime errors.

`test_wall_mount.py` measures the pictures in `icons/obj/watercloset.dmi` and
`icons/obj/power_distribution.dmi` and fails when an offset no longer matches.

The probe runs on `git archive HEAD`, so commit first. It needs the pinned
compiler (`bash scripts/cloud_byond_setup.sh`).
