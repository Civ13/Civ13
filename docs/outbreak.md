# Outbreak

A persistent survival mode after an outbreak: one shared county of towns, villages, farms and woods, 16,320 x 16,320
tiles on one z level. Everybody plays in the same world, and it goes on over restarts. It is being built in parts; what
is here now is the county, its towns and the saving of the world and its people. The map is not in the vote or the
launcher.

The code is in `code/modules/outbreak/`, its settings in `code/__defines/outbreak.dm`, its map marker in
`maps/outbreak/outbreak.dmm`, its probe in `tests/outbreak/`. The ground is [streamed](streamed-ground.md): it exists
only around players.

## The county

Everything comes from the world's seed (`county.dm`). The map is cut into cells of 960 x 960 tiles. Each has a
crossroads that two-lane roads join to its neighbours', and is one of:

| Kind | What stands there |
| --- | --- |
| town | 340 to 580 tiles across: streets, a centre of shops, a hospital, a police station, a hardware store and a garage, homes around it, works on one side |
| village | 140 to 250 tiles across, homes and a few shops |
| country | woods, fields, lakes, and farms, lone houses and petrol stations along the roads |

The middle cell is always a town. `cell_at()` gives a cell's plan and `place_name(x, y)` its name.

A block between streets is planned as a whole by `/datum/zombie_city_generator/block` (`block_plan.dm`), a child of the
[zombie city](zombie-city-generator.md)'s generator, the first time one of its squares loads, and kept for the last 160
blocks. Rooms always get the furniture they are for (`room_needs()`), homes have a lawn, a drive and a back door, and
seats never face a wall up close. A town square takes about 15 ms to work out.

Cupboards are stocked from the zombie city's loot tables by the kind of building, and fill again as streamed ground
does. Loot lying loose is the same each time the ground loads until somebody takes it.

## People

A survivor's first character starts in a house in one of the three towns nearest the middle. After that Join puts
them back where they left. Someone who logs out stands there for a minute and then leaves the world; what they had goes
with them. They are written down every 4 minutes too. Death ends the character, and the next Join makes a new one.

A character is a [travel record](region-admin-send.md) with a place, in `map_saves/outbreak/people/<ckey>.json`
(`survivors.dm`). When somebody built on the spot, they stand beside it. `person_written()` and `person_read()` let a system keep
more with it.

## The world

`outbreak()` returns the running world, or null on any other map. `days()` is how many game days it has run, two real
hours each, counted on the real clock. Systems keep their state in `map_saves/outbreak/world.json` through the hooks
`world_written()` and `world_read()` (`world_record.dm`). A file is written as `.new` first; a damaged one is set aside
as `.bad`. A restart writes the ground, the people and the world, and says so when it could not.

## Tests

    python3 tests/outbreak/run.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir

`county` checks the towns, roads and starting places and that untouched ground writes nothing; `people` checks leaving,
returning, death and the world's record. `--width 2880 --height 2880` is quicker and needs less memory. `--part county
--params draw=1` also writes the middle town as letters.
