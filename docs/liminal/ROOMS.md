# The Backrooms rooms

24 rooms, drawn as text in [`rooms.py`](../../tools/liminal_maps/rooms.py), furniture
included. A generated map takes twelve of them: an arrival room, three main-floor
rooms with a side room each, the stairs, two lower-floor rooms, a service room and
an exit. The two pictures are renders of two booted worlds, with every main-floor
room and most of the others.

![Main floor](rooms/main-floor.png)

![Lower floor](rooms/lower-floor.png)

| Room | Where | Tiles | |
| --- | --- | --- | --- |
| wrong_corner | Arrival, one a map | 13 x 13 | Where you come through: bare yellow rooms, a camera left running. |
| front_desk | Arrival, one a map | 13 x 13 | A reception with nobody at it. The waiting chairs face away from the desk. |
| partition_maze | Main floor, three a map | 21 x 15 | Level 0: papered walls that make no rooms, and one chair facing a corner. |
| missing_column | Main floor, three a map | 21 x 15 | An even grid of columns with one missing. Three chairs face the gap. |
| cubicle_farm | Main floor, three a map | 23 x 15 | Ten cubicles, every one the same, terminals still on. |
| waiting_room | Main floor, three a map | 19 x 15 | Two dozen seats facing a blank wall. Both clocks are right. |
| hotel_hall | Main floor, three a map | 23 x 15 | Four hotel rooms with the same furniture in the same places. |
| birthday_room | Main floor, three a map | 19 x 15 | A party laid out for thirty. The cakes are fresh. |
| records_stacks | Main floor, three a map | 21 x 15 | Shelves of empty binders with one desk at the end. |
| model_homes | Main floor, three a map | 23 x 15 | The same living room, six times. |
| room_in_a_room | Main floor, three a map | 21 x 15 | A corridor round a corridor round a sitting room with one telephone. |
| canteen | Main floor, three a map | 19 x 15 | A works canteen. The fridge is running. |
| supply_closet | Side room off each main-floor room | 9 x 9 | Shelving, crates and a mop bucket. |
| phone_room | Side room off each main-floor room | 7 x 7 | One telephone on one table. |
| washroom | Side room off each main-floor room | 11 x 10 | A washroom for a building that has no plumbing. |
| childs_bedroom | Side room off each main-floor room | 9 x 9 | The window looks out on wallpaper. |
| long_stairs | The way down | 11 x 27 | Two flights down, from paper to bare block. |
| pool_hall | Lower floor | 21 x 15 | Warm, clear, ankle-deep water in square basins. |
| pipe_gallery | Lower floor | 21 x 13 | Pipes that come out of the floor and go back in. |
| car_park | Lower floor | 23 x 15 | A car park with no ramp. |
| boiler_room | Service panel | 17 x 13 | Two pairs of boilers, all cold. |
| switch_room | Service panel | 15 x 11 | Switchgear for a building this size, and one desk. |
| lift_lobby | Way out | 11 x 11 | Two lifts, both on their way up. |
| fire_exit | Way out | 13 x 9 | Double fire doors under two lit signs. |

## The lower floor

Every main-floor room also exists as `<name>_below`, made from the same drawing by
`below()`: stained paper, damp carpet, and furniture that has gone into the
building. The first room at the bottom of the stairs is always one the players have
already walked through.

No sprites are drawn for this. `/obj/structure/swallowed` takes the picture of the
ordinary piece (`prop`), turns it (`turned`), pushes it `depth` pixels into the floor
or a wall (`into`) and keeps what is left. Pieces stay as solid as they are upstairs,
and extra copies only go on wall tiles, so the room below is as walkable as the one
above. Which piece goes where depends only on the room and the tile.

## Adding or changing a room

Add a `room()` call: rows from north to south with the walls included, a character
for each piece (`PALETTE`, or the room's own `legend`), the doorways and the anchors.
Doorways are drawn as wall; the generator opens the three tiles in the middle of that
side. Then:

1. Raise `VERSION`, and run `python3 -m tools.liminal_maps preset --out <new file>.json`
   to refresh `tools/liminal_maps/example-config.json`.
2. A new kind of furniture goes in `ASSETS` with its density, and in the prop list in
   `code/modules/1713/liminal/liminal_round.dm`.
3. Run `python3 -I -B tests/liminal_maps/run.py --report data/liminal-tests.json`. It
   refuses blocked doorways, cut-off floor, unknown types and a wrong density, and
   prints the new pinned hashes.
4. Look at it: export a map and render it with byond-devtools' `ingame` command.

The wallpaper, carpet, tiles, stairs and ceiling lights are drawn by
`tests/sprites/create_backrooms.py` (`--check` compares the committed sheets).
