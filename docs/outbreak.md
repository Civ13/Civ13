# Outbreak

A persistent survival mode after an outbreak: one shared county of towns, villages, farms and woods, 16,320 x 16,320
tiles on one z level. Everybody plays in the same world, and it goes on over restarts. It is being built in parts; what
is here now is the county, its towns, the dead, and the saving of the world and its people. The map is not in the vote or the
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
(`survivors.dm`). When somebody built on the spot, they stand beside it. `person_record()` and `wake()` keep more with it.

## The dead

Nearly all of the dead are a number (`the_dead.dm`). `dead_in()` gives what each 32 x 32 square starts with from the seed:
about 90,000 in the county, most in the middle of towns, and now and then a horde in the fields. `moved` keeps the
difference for the squares where something happened, and is all that is saved.

Within 28 tiles of a person they stand for real (`walker.dm`), at most 45 around one person and 300 in all. They appear
where nobody can see and are a number again once nobody is within 44 tiles.

- **Senses.** They see about 10 tiles by day and a third of that in the dark. Crouching, crawling and staying behind
  them help. They hear steps, doors, voices and guns: `outbreak_noise(source, reach)` is what new noises call, and
  `playsound()` calls it for everything loud. A noise that carries past 28 tiles also draws the ones that are only a number
  a square nearer.
- **What is in their way.** They take an open way when there is one. Otherwise they climb over low things and beat on
  doors, windows, fences and barricades until those give (`walker_attack.dm`).
- **Attacks.** A scratch, a cut or a bite. More of them, and those behind a person, do worse, and three or more can drag
  someone down. Shoving (disarm) knocks one over, stamping (harm) on one that lies finishes it, and a blow from behind
  before it noticed does far more.
- **Infection** (`infection.dm`). A bite always infects, a cut one time in four, a scratch one in fourteen. It shows only as
  feeling worse, kills in about three game days and has no cure. Whoever dies with it gets up within the minute with
  everything they carried, and is remembered one by one.
- **Bodies** (`body.dm`) stay on the ground and can be searched, burned (pour fuel over them, then light it) or buried in
  a grave. Four or more old ones within five tiles make people ill unless they wear a gas mask.

The host changes speed, strength, toughness, memory, sight, hearing, what infects, how long it takes and how many there
are with Admin > Outbreak Settings (`settings.dm`). The world's record keeps them.

Measured on a Linux cloud machine with 20 people in a town: 60 on their feet took 6% of a tick, 200 took 19%.

## Buildings, loot and homes

`buildings.dm` adds shops, a church, a fire station and storage units to what `code/modules/zombie_city` plans, and
decides what happened to each building: about a third are locked, some have an alarm, and in every town survivors held a
few houses, boarded them up and died there with what they had gathered.

- **Loot** (`loot.dm`). `outbreak_loot_table(name)` is a list of type to weight. A container's table follows what it is
  and the building around it (`outbreak_loot_for()`); it fills when somebody first opens it (`docs/streamed-ground.md`).
- **Which building.** `building_at(x, y)` on the ground source returns the planned building over a tile with its marks,
  worked out from the seed, so nothing about it has to be saved.
- **Locks.** Outer doors get an ordinary fitted lock. Its key number comes from the seed too, and `key_near()` puts a
  fitting key in the pockets of some of the bodies nearby.
- **Alarms** (`homes.dm`). `outbreak_breach(atom)` is called when a door opens or a window breaks. An alarm rings once in
  the life of the world, for 75 seconds, and is heard 55 tiles away. A claimed safehouse has none.
- **Boards** (`code/game/objects/structures/boards.dm`) work on every map. The dead have to break them first.
- **Glass** stays in a broken window's frame and cuts whoever climbs through, until a tool knocks it out.
- **Town maps** (`town_maps.dm`) are printed from the plan of the county when somebody first looks at one. Some have a
  survivor house marked on them.

## The world

`outbreak()` returns the running world, or null on any other map. `days()` is how many game days it has run, two real
hours each, counted on the real clock. Systems keep their state in `map_saves/outbreak/world.json`: each has a
`record()` and a `read()` that `world_record.dm` calls. A file is written as `.new` first; a damaged one is set aside
as `.bad`. A restart writes the ground, the people and the world, and says so when it could not.

## Tests

    python3 tests/outbreak/run.py --byond-bin ~/byond-516.1693/byond/bin --output /fresh/dir

`county` checks the towns, roads and starting places and that untouched ground writes nothing; `people` checks leaving,
returning, death and the world's record; `dead` checks what the dead do; `home` checks buildings, loot, locks, boards, alarms, maps and bodies. `--part crowd` measures them. `--width 2880 --height 2880` is quicker and needs less memory. `--part county
--params draw=1` also writes the middle town as letters.
