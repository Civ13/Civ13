# Outbreak

A persistent survival mode after an outbreak: one shared county of towns, villages, farms and woods, 19,968 x 16,128
tiles on one z level (Project Zomboid's full map size). Everybody plays in the same world, and it goes on over
restarts. The map is not in the vote: it runs on a [server of its own](#a-server-of-its-own).

The code is in `code/modules/outbreak/`, its settings in `code/__defines/outbreak.dm`, its map marker in
`maps/outbreak/outbreak.dmm`, its probe in `tests/outbreak/`. The ground is [streamed](streamed-ground.md): it exists
only around players.

## The county

Everything comes from the world's seed (`county.dm`). The map is cut into 26 x 21 cells of 768 x 768 tiles. Each has a
crossroads that two-lane roads join to its neighbours', and is one of:

| Kind | What stands there |
| --- | --- |
| town | 380 to 520 tiles across: streets, a centre of shops, a hospital, a police station, a hardware store and a garage, homes around it, works on one side |
| village | 130 to 220 tiles across, homes and a few shops |
| country | woods, fields, lakes, and farms, lone houses and petrol stations along the roads |

The middle cell is always a town. `cell_at()` gives a cell's plan and `place_name(x, y)` its name.

A block between streets is planned as a whole by `/datum/zombie_city_generator/block` (`block_plan.dm`), a child of the
[zombie city](zombie-city-generator.md)'s generator, the first time one of its squares loads, and kept for the last 160
blocks. Rooms always get the furniture they are for (`room_needs()`), homes have a lawn, a drive and a back door, and
seats never face a wall up close. A town square takes about 7 ms on Windows (9.5 ms on Linux) to work out.

Cupboards are stocked from the zombie city's loot tables by the kind of building when someone first opens or examines
them, and fill again as streamed ground does. Loot lying loose is the same each time the ground loads until somebody
takes it.

## Farms and wild animals

`livestock.dm` keeps the animals and `animal_signs.dm` what they leave behind.

- **Farms** have a fenced pen with cattle, sheep, pigs, goats or hens and hay (`pen()`). They are made once with their ground.
- **Wild animals** come from the ecology spawner every map uses; `wild_here()` and `wild_site()` say which live in woods,
  fields and at the edge of towns. The spawner looks around people only, never over the whole map.
- **Fright.** Shots, engines and the dead upset animals (`note_noise()`, `startle()`). An upset one runs, gives no milk or
  wool and won't go into a trailer until it calms down or somebody pets it.
- **Tracks and droppings** lie where animals went, point their way and say how old they are. Hunting skill tells more.
- **Foraging** is the [search mode](foraging.md#search-mode) of all maps. Streets and yards have rubbish (`forage_rubbish()`).
- **Fishing** is the [fishing](../code/modules/1713/fishing_grounds.dm) of all maps. Here a fish that bites
  while you sit and wait fights on the line (`fishing_line.dm`, map var `fish_fights`), and shots and engines keep fish down for two minutes (`fish_noise.dm`).
- **Weeds and slugs** (`garden_pests.dm`) come up in gardens: weeds eat what the soil feeds the crop, slugs come when it
  is wet or dark and eat it. An empty hand clears both, salt kills slugs and pesticide keeps them off.
- **Tents** stand at camps in the woods. Under one a sleeper is dry and harder to notice.

Car trailers and animal trailers (`1713/car_trailers.dm`) are for every map; here some stand on farms and in scrapyards.
So are planter boxes for roofs and yards (`planter_box.dm`), mannequins (`mannequin.dm`, dressed in clothes shops) and the
kitchen timer, loud alarm and motion alarm (`alarm_devices.dm`), whose noise the dead come to.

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

- **Looks** (`looks.dm`). There are 48 people the dead once were: build, hair, beard, skin, shoes and what they lost.
  `outfit_for(place, n)` dresses number `n` for the kind of place it stands in, always the same way, so the pieces their
  limbs are cut from stay few. A body keeps the face and clothes of who fell, and whoever turns keeps their own.
- **Movement** (`walker_limbs.dm`). While a player watches, they are drawn in the same pieces as people
  (`core/docs/limbs.md`): `/obj/effect/limb_rig/person/walker` has their walks (shamble, stalk, run, drag), blows, falls and
  meals. A new movement is a line in `limb_dead_moves()`, played with `limb_act()`. Unwatched ones, and all of them once
  most of the round's cuts are used up, are plain pictures. `limb_bodies.dm` holds what any mob with a `limb_rig_type` needs.
- **Hordes** (`hordes.dm`). `roam()` moves numbers a square on every 40 seconds, half the time to where people have been, and sends
  those who stand about near a person off together: one heading, one pace, everybody in their place. A crowded square
  brings several out side by side, still going the way it drifted.

- **Floors** (`walker_storeys.dm`). Through a window they also see people on another storey (`outbreak_sees_who()`): the line of
  sight runs from their eyes to a head up there (`los_between_storeys()`, `code/modules/visibility/los_storeys.dm`), so
  somebody one tile inside shows from about four tiles off the house, somebody further in only from further away, and nobody
  who lies down or has drawn the curtain. They hear on which storey a noise was. Then they
  take the nearest stairs (`change_floor()`), find a way across the upper floor (`floor_way()`), and pull down whoever
  holds the top of the stairs. In a building with an upper floor some stand up there from the start.
  Down to somebody in the street they also go out of a broken window (`leave_by_window()`), when that is shorter than the
  stairs, and hit the ground hard.
- **Senses.** They see about 10 tiles by day and a third of that in the dark. Crouching, crawling and staying behind
  them help. They hear steps, doors, voices and guns: `outbreak_noise(source, reach)` is what new noises call, and
  `playsound()` calls it for everything loud. A noise that carries past 28 tiles also draws the ones that are only a number
  a square nearer.
- **What is in their way.** They take an open way when there is one. Otherwise they climb over low things and beat on
  doors, windows, fences and barricades until those give (`walker_attack.dm`). A broken window slows each of them: it takes
  a moment to get up into the frame, and they fall in headlong and have to get up (`tread()`). Crawlers drag themselves through.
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

Measured on Windows x64 (`dd.exe` 516.1694) at full 19,968 x 16,128 with 20 people in a town: 60 on their feet took
3.6% of a tick (max 19%), 200 took 10.0% (earlier Linux cloud machine: 6% and 19%).

## Buildings, loot and homes

`buildings.dm` adds shops, a church, a fire station and storage units to what `code/modules/zombie_city` plans, and
decides what happened to each building: about a third are locked, some have an alarm, and in every town survivors held a
few houses, boarded them up and died there with what they had gathered.

- **Upper floors** (`upper_floors.dm`). Hospitals, police stations, most flats and offices and about a third of houses
  have one (`upper_chance()`). It is planned after the ground floor with a generator of its own, over the same inner walls,
  so the ground floor comes out as in older worlds. `find_flight()` puts the stairs where they shut nothing off. Railings
  stand round the stairwell, on the tiles beside it, but not where one steps off the stairs. In the
  world it is storey 1 (`code/modules/multiz/loft_storeys.dm`): loft pieces and fittings on the same tiles, written down with them. A world begun
  before there were any (no `floors` in `map.json`) decides once for each building: one that somebody changed or claimed
  keeps its one floor (`has_upstairs()`, kept in `floors.json`).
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
  A shard falls on the floor beside the window (`drop_shard()`). In the 2.5D view whoever is in the frame is drawn up in the opening
  (`code/modules/free_view/sills.dm`).
  The dead see through a whole pane, and the panes of a shut door, and break them (`in_the_way()`).
- **Out of an upstairs window** (`code/modules/multiz/window_drop.dm`), on every map: who stands in a frame without glass and
  moves outwards is told how far down it is, and drops when they move there again. It hurts the legs, more with each storey.
  Climb Down takes longer and doesn't hurt. Jump Down goes off any open edge at once.
- **Curtains** (`code/game/objects/structures/curtains.dm`) hang over windows, empty frames and doors with panes, on every map:
  `pane_kind()` says what has panes, and a curtain made in front of one goes on it (`curtain_spot()`). A drawn one hides who is
  behind it (`hides()`), but not while its door stands open.
- **Town maps** (`town_maps.dm`) are printed from the plan of the county when somebody first looks at one. Some have a
  survivor house marked on them.

## Survivors

What makes one survivor different from the next is a `/datum/outbreak_survivor` on the human (`H.survivor`, null on every
other map). It is written down with the person.

- **Who they were** (`occupations.dm`, `survivor_sheet.dm`). Someone new picks an occupation and traits against points in
  the lobby. Both are tables: `outbreak_occupations()` and `outbreak_traits()`. Some trades start where they worked. Some
  traits come and go with how somebody lives (`outbreak_change_traits()`).
- **Skills.** `outbreak_level(skill)` is 0 to 10. Most are the game's own `stats`, 15 points a level from 100. Quiet
  movement, weapon care, carpentry, mechanics, electrical work and tailoring are this mode's own: call
  `outbreak_practise(skill, amount)` where somebody uses one.
- **Condition** (`condition.dm`). Panic, stress, boredom, tiredness, sore arms, load and the cold, worked out once a second
  in `outbreak_feel()`. They act through `outbreak_skill_share()` (skills), `outbreak_drag()` (pace) and
  `outbreak_mood_parts()` (mood), and stand in words at the left edge of the map.
- **Sleep** takes about five minutes in a bed. Panic, noise, dreams and an open door cut it short.
- **Books and television** (`skill_books.dm`). A volume does not teach; it makes practice at its two levels teach 2 to 4
  times as much. Recipe books give one node of the research tree to that person only (`outbreak_teach()`). The stations go
  silent after 9 days, and tapes go on working.
- **Clothes** (`mending.dm`). Each layer over a part of the body stops some nails and half as many teeth, up to 85% and
  60%. Hits tear holes. A sewing kit closes them and adds patches; paper tied round a limb adds 25%.
- **Cloth** (`torn_clothes.dm`). The secondary action key tears held clothes into cloth here, not rags: half of what
  `outbreak_seams()` says is in them. What one of the dead still wears is torn up on the body, by clicking it again once its
  pockets are empty. Bandages and curtains are the game's own cloth recipes.
- **Salvage** (`workshop.dm`). Wrecks, junk and appliances come apart with ordinary tools into iron, steel, springs,
  leather, wire and electronics. `outbreak_salvage()` says what gives what. It is how weapons and armour are made here: the
  gun, armour and toolsmith benches are the game's own, and some shops have one. A workshop has the benches, tools and
  materials of one trade: metal, joinery, pottery, glass or weaving (`workshop_trade()` in `buildings.dm`).
- `outbreak_work_on()` is the one hook in `resolve_attackby()` for sewing and salvage.
- **Rules** (`settings.dm`, `settings_presets.dm`). The host sets them under Admin > Outbreak Settings, one by one or from
  one of six presets. Players read them on the "World rules" page of the survivor sheet.
- **Fights over a safehouse** (`home_wars.dm`) are off unless the host turns them on. The keeper of one safehouse declares
  the fight on the Safehouse display inside the other. After 30 minutes' notice the people of both may hurt each other
  around the place for an hour, and holding it for five minutes ends the claim on it.
- **Music** (`music.dm`) follows how much trouble each player is in. Its three pieces come from
  `tools/create_outbreak_music.py`. The host can turn it off for everyone, and a player for themselves in the preferences.

## Cars

`cars.dm` places cars, trucks and vans: on drives, in car parks, along the streets and on the highway verges (`block_plan.dm`
`park()`, `county.dm` `leave_cars()`). Nearly all of them stand as `/obj/structure/outbreak_car`, one light object a tile with
the picture of the car it stands for. The first touch, or a vehicle about to drive into it, makes it the real vehicle
(`outbreak_wake_cars()`), always the same one for its place: kind, paint, plate, fuel, battery, wear, key and alarm come from
the seed. A real vehicle is written down whole with the square its axis stands on ([streamed ground](streamed-ground.md)).

- **Keys** (`driving.dm`). A car needs the key with its door code. It lies in the house the car belongs to, in the car, or on
  one of the dead. Without it, Burglars and people who know some electrics and mechanics can join the wires.
- **Noise.** Engines, horns and alarms call `outbreak_noise()`. A faster gear is heard further.
- **Hitting the dead** hurts the car too (`outbreak_hit()`): glass, lamps, tyres and the plates in front. A crowd stops a car in
  first gear.
- **In a car** the dead can't reach you until they have broken the glass or beaten in a door (`beat_car()`).
- **Engine and exhaust** (`car_trade.dm`). Both wear as the car is driven. A poor engine starts badly; a rusted or missing
  exhaust makes the car heard further off. Welding mends the exhaust, and a machine part the engine. Work on the engine
  needs the repair manual for that sort of car, a mechanic, or mechanics 6.
- **Petrol pumps** (`petrol_pumps.dm`) stand on the forecourts of garages and filling stations. They need power, from the mains
  or a generator close by, and hold 60 to 600 litres. Nobody has to pay.

## The decline

What the days do to the county. Nearly all of it is worked out from the seed and `days()`, so little is saved.

- **Mains** (`utilities.dm`). Water stops on a day from 1 to 30 and power on a day from 14 to 30. `outbreak_powered(A)` is
  what makes lamps, fridges, stoves and televisions work without a cable, and is asked in `draw_cable_power()`; it is FALSE
  on every other map. Taps then have what is in their pipes. A loaded house has a lamp in each room, one in eight left on.
- **Generators** (`generators.dm`). The game's petrol generator feeds everything electric within 20 tiles and 3 storeys
  here, once somebody who knows how starts it. It is heard 22 tiles away, its fumes kill indoors, it wears, and
  electronics mend it. It stops when its ground unloads, so it has to stand in or by a claimed safehouse to go on.
- **The dead** (`decline.dm`). They are half as many again after 28 days (`dead_growth()`), and a tenth of the killed are
  replaced each day where nobody goes. Neither happens on the squares of a claimed safehouse.
- **Grass, crops and looters.** Grass and bushes come up on new ground until day 60 (`overgrow()`). By day 45 others have
  been through nearly half of the buildings (`gone_through()`): the lock is off and most cupboards are empty. Some back gardens and
  the fields of farms have crops, and the dead trample them.
- **Fire.** The dead burn when fire touches them, walk on while they do, and set light to people and to each other. Rain
  and water put them out.
- **Rot.** Skin and clothes darken over 120 days (`rot()`), and a body left lying is bones after 30.
- **Events** (`events.dm`). Once, about day 5 to 9, a helicopter circles over whoever is out of doors for four minutes, and
  the dead for 100 tiles follow it. It flies over roofs and trees in the Tilted View, and lower where it picks people up. Every hour or three something is heard far off. An emergency station on 2182 kHz
  gives the time, the weather and warnings until day 45.
- **Storms** (`storms.dm`) are 220 to 380 tiles from the middle to the edge and aimed at somebody, since the game's own would miss everyone on
  a map this size. Rain and fog shorten what the dead see and hear, and lightning draws them.

The host sets when the mains stop, how the dead grow and return, and whether events happen (Admin > Outbreak Settings).

## Seasons

The year goes by the days of this world (`seasons.dm`), 12 game days a season from spring, and keeps off the calendar the other
maps share: `season_now()`, asked every second in `work_season()`. A change looks only at loaded ground
(`season_world_candidates()`); ground made later comes out right for its season (`outbreak_season_tree()`).

## Scenarios

`/obj/map_metadata/nomads/outbreak/scenario` ("Outbreak: One Bad Day", `maps/outbreak/outbreak_scenario.dmm`) is the same
county at 2880 x 2880, played as a round of 25 to 60 minutes. It is in no vote list: the host picks the map by name. The vote before
the round then chooses the scenario (`round_types()`). Everybody starts together and has one life, people may join for the
first 10 minutes, and the files in `map_saves/ground_scenario/` and `map_saves/outbreak_scenario/` are thrown away when the next
round starts.

A scenario is a `/datum/outbreak_scenario` in `scenarios.dm`; `scenario_round.dm` runs it. Give it `words`, `minutes`, `day`,
`season_from`, `hour` and `least` (players), and override what differs: `settings()`, `find_base()`, `equip()`, `second()`, `done()`,
`won()` and `goal_words()`. With `pickup` set, a flare burns 130 to 190 tiles from the start, a helicopter hovers there for the
last two minutes, and at the end it takes up whoever is within 6 tiles. The goal and the time left stand at the top of the words on
the left edge of the map.

### The rope

`rope_rescue.dm` takes people up. `finish()` starts an `/datum/outbreak_rescue`, and `conclude()` says how it went and ends the
round only 3 seconds after the helicopter has left. It keeps still over a tile beside the flare (`hold_over()`), and for each
person a rope comes down, they walk to it, take hold and are wound in with it, in about 3 seconds each. Whoever can't walk there
has the rope come to them. A player is walked there as if they had clicked the place (`walk_player()`), since whole tile steps throw
their view about. Everybody else takes tile steps that the server draws: `human_tile_slide_claim()` has to be called two ticks before
the first one, or they jump back a tile at it, and the last slide ends a little after the last step. Whoever dies before they are inside is not saved; the dead leave alone who is on the rope. Inside, people
are in an `/obj/effect/outbreak_cabin` where the rope was, so their view stays and they see the helicopter go.

The helicopter draws its own steps (`glide_to()`): each slide starts where the last one has got to. In a tilted view the picture's
matrix has to run along with the slide, or the picture is thrown back at every step: `straight_glide()` in `free_view/straight.dm`
does that for anything that isn't a mob and slides for longer than a tick. It also tells the view that the picture is up to date,
since one made anew at a step ends the slide, and the helicopter bounces. To check a film of it, compare its body with its shadow,
picture by picture: how far apart they are changes only as it goes up or down.

For a film, `outbreak_rope_rescue(T, people, looks, holds)` does the same with named people in that order, anywhere in the county.
In `looks` a person may have something to look back at before they go up, and in `holds` how many deciseconds they stay on the
ground with the rope in their hands. Fill both with `looks[person] = thing`: `list(person = thing)` takes the variable's name for the
key. It sends for a helicopter unless one is there; to have it wait over the place, call `outbreak().send_copter(person)` and
`hold_over(T)` on `outbreak().copter` first. `gone` is TRUE once it leaves. The rope's pictures come from
`tests/sprites/create_outbreak_rope.py`, whose times must stay the same as those in the code.

## The view

The mode is made to be played in 2.5D: everybody starts in the [Tilted View](tilted-view.md) (`tilted_view` on the map), turned 45
degrees (`tilted_bearing`), and can turn it off with **OOC > Tilted View**. What a building is built of inside and out comes from its kind (`outbreak_wall_looks()` in
`homes.dm`).

## The world

`outbreak()` returns the running world, or null on any other map. `days()` is how many game days it has run, two real
hours each, counted on the real clock. Systems keep their state in `map_saves/outbreak/world.json`: each has a
`record()` and a `read()` that `world_record.dm` calls. A file is written as `.new` first; a damaged one is set aside
as `.bad`. A restart writes the ground, the people and the world, and says so when it could not.

## A server of its own

`shard_group.py add-outbreak [--port N] [--apply]` sets it up beside a main world, the way `add-station` does for the
[persistent station](persistent-station.md#hosting): a group file `outbreak.json` with one region of the kind
`OUTBREAK`, its folder beside the main group's root, the first free port from 1921, stopped until somebody starts it.

- The group has `persistent: false`: no world save, no checkpoints, no daily maintenance. `check_group()` refuses an
  `OUTBREAK` region in any other kind of group, or beside other regions.
- The world starts its round by itself, without a countdown, and never sleeps.
- Before the host ends it, it sends `write_records` (`nomads_lifecycle.dm`). The world warns its players, writes the
  ground, the people and its own state (`write_own_records()`), and reports `own_records` as "written", "failed" or
  "called off" in its status. The host ends the process only on "written"; otherwise the stop fails and the world stays
  up. Then it copies `map_saves` to its backups.
- An update restarts it in place: once the county is empty, or after its countdown with players in it when the build has
  run for `occupied_update_minutes`. There is no standby world: two worlds must never write the same records.
- An empty Outbreak world keeps its physical z-level at `32 x 32` and hibernates the ephemeral weather grids, so it
  uses ~409 to 429 MB of memory (`world.cpu ~ 1`) instead of 2.5 GB (`world.cpu ~ 10`). As survivors play, the Sparse
  Bubble Atlas (`core/core_sparse_atlas.dme`, `SPARSE_ATLAS_MODE_VIRTUAL`) packs disconnected player groups and online
  safehouses into adaptive `10 x 10`-square (`320 x 320`-tile) micro-slots (promoting to multi-slot spans and compacting
  back to `1 x 1` on demand) separated by `64`-tile void gutters, re-centering wandering bubbles in place and merging
  approaching players off-screen. Even with players at all four opposite corners of the `19,968 x 16,128` county at once,
  the physical z-level stays at `1,024 x 1,024` (`~428 MB` PrivateMB, leaving `~3.57 GB` of free 32-bit address space) and
  shrinks back down to `32 x 32` once everyone leaves. It runs on both Windows and Linux, and can optionally pair with the
  64-bit Sapphire sidecar in `tools/outbreak_world/` (Protocol Rev 5) to keep compressed square records, virtual dead
  counts, batched `ground_hash` / `draw_country` kernels, and Project Zomboid-layout SPK packs outside BYOND's 32-bit heap.

A map that writes its own records in the same way answers `keeps_own_records()` and `write_own_records()`
(`code/modules/persistence/own_records.dm`).

## The first lessons

`lessons.dm` adds three steps to the [player tutorial](player-tutorial.md#lessons-of-a-map): get into a house, put down
one of the dead that comes alone, and make a noise and see what it brings. Scenarios have none.

## Measured (`19,968 x 16,128`, BYOND 516.1694)

Full county (26 x 21 cells of 768 x 768 tiles = 322,043,904 tiles), 2026-12-26 (Windows x64 `dd.exe` 516.1694,
`--workers 1`; see [Streamed ground](streamed-ground.md#measured) for `weigh`/`soak`/`travel`/`sidecar` and startup
details):

| Probe (`19,968 x 16,128`) | Before | After | Checks |
| --- | --- | --- | --- |
| `county` (Win) | 8.9 ms/sq plan (max 36.8), 50.9 ms load / 78.6 ms unload (max 206) | 7.2 ms/sq plan (max 29), 40.4 ms load / 64.6 ms unload (max 160) | 1,667 PASS |
| `county` (Linux WSL2) | — | 9.5 ms/sq plan, 48.2 ms load / 83.0 ms unload | 1,667 PASS |
| `home` (Win) | 49.6 ms load / 66.0 ms unload (max 200) | 32.4 ms load / 63.6 ms unload (max 165) | 489 PASS |
| `crowd` (Win) | 68.8 ms load; 60 dead 3.8% (max 29%), 200 dead 11.0% | 46.7 ms load; 60 dead 3.6% (max 19%), 200 dead 10.0% | 3 PASS |
| `dead` (Win) | 30.5 ms load / 34.7 ms unload | 29.0 ms load / 42.6 ms unload (25/25 PASS pure-DM & with 64-bit sidecar) | 25 PASS |
| `cars` (Win) | 32.5 ms load / 30.9 ms unload (max 278) | 38.3 ms load / 36.1 ms unload (max 266) | 148 PASS |
| Startup (`outbreak.dmm` `19,968 x 16,128`, Win) | 63.94 s DM boot (2,485 MB Private) | ~1.5 s DM boot (408 MB Private at `32 x 32` idle grid) | PASS |

## Tests

    python3 tests/outbreak/run.py --byond-bin ~/byond-516.1694/byond/bin --output /fresh/dir

`county` checks the towns, roads and starting places and that untouched ground writes nothing; `people` checks leaving,
returning, death and the world's record; `rope` checks the helicopter's rope; `dead` checks what the dead do; `limbs` checks their looks, movements and hordes; `home` checks buildings, loot, locks, boards, alarms, maps and bodies; `lessons` checks the tutorial's lessons, `survivors` checks trades, condition, sleep, books, clothes and salvage; `ways_out` checks that furniture shuts off no part of a building (`open_ways()`); `upstairs` checks upper floors on paper, `floors` in the world, with the dead on the stairs, and `old_county` a world from before them; `pumps` checks petrol pumps; `making` checks that common crafts are open to anybody; `decline` checks power, water, generators, growth, fire, weather and events; `cars` checks the county's cars, keys, driving, alarms and that they come back; `hits` checks what a vehicle does to who it hits; `country` checks farms, wild animals, tracks and foraging; `camping` checks trailers and tents; `yard` checks alarms, planter boxes, weeds and slugs, a fish on the line, mannequins and bodies that age; `rules` checks engines, exhausts, manuals, presets, music and fights over a safehouse; `seasons` checks the year; `scenarios` checks all eight scenarios and `one_day` plays one as a round on its own map (run it alone); `highway` drives along the longest stretch of highway and measures the speed. `look`, `look_copter`, `look_cars`, `look_boarding` (people getting in, all four headings), `look_doors`, `look_floors`, `look_walls`, `look_country`, `look_yard`, `look_scenarios` and `look_trades` are for a real client: they wait for a player and turn the tilted view. `--part crowd` measures them. `--width 2880 --height 2880` is quicker and needs less memory. `--part county
--params draw=1` also writes the middle town as letters.
