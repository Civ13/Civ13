# Side view

`code/modules/1713/side_view.dm` draws a small inset of the land and buildings round the player as if
seen from the side. It is a client preference (`SIDE_VIEW`, off by default), with a **Side View** verb,
buttons on the inset and a pop-out window (`side_view_window` in `interface/skin.dmf`). While it is off
there is no datum, no timer and nothing on the client's screen.

## The picture

- 15 tiles across and 8 rows deep, starting at the player's own row and going back the way it looks.
- Ground is drawn at its height from the height file: 40 pixels a storey, `STOREY_HEIGHT_LEVELS` levels
  to a storey. Boxes are sheared between neighbouring tiles, so slopes are smooth. Ground under a floor
  or a wall stays level.
- A building (tiles joined under a roof or upper storeys) stands level, at the ground height of its outer doors, or
  at its average ground height without one. Its walls reach down to the slope below. Heights are kept 30 seconds.
- Every row closes in on one vanishing point, in the middle and 60 pixels above the player's own ground. Row n
  is drawn at 1 / (1 + 0.05 n) of full size, and a veil of sky deepens with each row. Boxes are fitted to
  whole pixels after that, so neighbours still meet.
- Walls, doors and windows stand one storey tall, with loft pieces and the roof stacked above. Ladders and
  stairs come from `icons/mob/screen/side_view.dmi`; other things keep the picture they have on the map.
- A copy with clothes or held things sits on its map layer inside a holder: on the high row layer its clothes would
  be drawn behind it.
- Down in a cellar only that storey is drawn, cut out of the earth. From above, a way down is a dark hatch.

## The 2.5D view

`code/modules/1713/tilted_view.dm` (`/datum/side_view/tilted`) is the same view with the camera raised; the tilt button
switches between them. Tiles stay 32 pixels wide and each row stands 20 pixels higher than the one in front, with no
perspective, so roofs, walls and tiles line up. It draws 3 rows in front of the player and 10 behind.

- Floors, roofs and the tops of walls get flat faces. Walls in front of the player are cut to 8 pixels, and trees there
  are faint. The player's own building is open above their storey.
- Out of sight, land is plain dark ground at its height. A building partly in sight keeps its whole roof.
- The village scene took 12 to 15 ms for a full picture and about 2 ms for a repeat.

## What it may show

Only tiles in the player's `view()`, less those behind loft walls (`loft_walls_hidden_turfs()`) or behind
a hill (`los_terrain_for()`). People and items must also pass the player's line of sight snapshot, and
everything must be on a storey the player already sees. Floors, walls and roofs of other storeys are drawn
for any tile in sight.

Out of sight, the player's own row shows bare earth at its height, and the rooms of the building they are in show as
plain dark boxes. People on tiles too dark to make out are left out, and the sky darkens with the daylight.

## Cost

The ground and buildings (`draw_shell()`) are worked out again when the player moves, turns the picture or
sees other tiles, and every five seconds. People and things (`draw_things()`) are copied once a second. In
the headless scene of a hill and a three storey house a full picture took 3 to 9 ms and a repeat 1 to 3 ms;
a village of three houses with 21 people, animals and things in sight took 9 to 13 ms.
A player away from the keyboard for two minutes gets no new pictures.

## Tests

    python3 tests/side_view/test_sources.py
    python3 tests/side_view/run.py --byond-bin <pinned bin>
    python3 tests/sprites/create_side_view.py --check

`run.py` exports HEAD, so commit first. How Dream Seeker draws the inset is not covered there.
