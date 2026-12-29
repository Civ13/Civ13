// On-demand land wildlife (code/modules/ecology/land_wildlife.dm): animals
// appear around visitors, leave when nobody is near, owned animals stay, and
// hunting leaves a mark.
/world
	hub = ""
	hub_password = ""
	maxx = 160
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/land_od_probe/New()
	return
// The probe never needs AI or life ticks from spawned animals.
/mob/living/simple_animal/deer/land_od_probe/New()
	register_living_mob(src)
var/land_od_failures = 0
var/land_od_runtime_error = FALSE
/proc/land_od_check(condition, label)
	if (!condition)
		land_od_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	land_od_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/land_od_probe
		land_od_checks()
	catch(var/exception/e)
		land_od_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = land_od_failures, "runtime_error" = land_od_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/land_od_deer()
	. = list()
	for (var/mob/living/simple_animal/deer/land_od_probe/D in living_mob_list)
		if (D.stat != DEAD && !QDELETED(D))
			. += D

/proc/land_od_temporary(turf/visitor = null, radius = 0)
	. = list()
	for (var/mob/living/simple_animal/deer/land_od_probe/D in land_od_deer())
		if (D.on_demand_transient && (!visitor || get_dist(D, visitor) <= radius))
			. += D

/proc/land_od_checks()
	var/area/A = get_area(locate(1, 1, 1))
	A.location = AREA_OUTSIDE
	A.climate = "temperate"
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	map.ecology_wildlife = TRUE
	map.ecology_on_demand = TRUE
	map.ecology_wildlife_cap = 450
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/land_od_probe), 6, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 6, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	// A deer already standing in the open (as after a load), and two that are not plain wildlife.
	var/mob/living/simple_animal/deer/land_od_probe/legacy = new(locate(155, 55, 1))
	var/mob/living/simple_animal/deer/land_od_probe/named = new(locate(6, 5, 1))
	named.name = "Bambi"
	var/mob/living/simple_animal/deer/land_od_probe/legacy_friend = new(locate(7, 5, 1))
	legacy_friend.friends += "someone"

	var/datum/on_demand_population/land_wildlife/P = new
	land_od_check(P.ready(), "land wildlife runs on an on-demand map once the index is built")
	map.ecology_on_demand = FALSE
	land_od_check(!P.ready(), "maps without ecology_on_demand keep their standing population")
	map.ecology_on_demand = TRUE

	var/turf/V = locate(30, 30, 1)
	var/placed = P.cycle(list(V))
	land_od_check(P.adopted && legacy.on_demand_transient && !named.on_demand_transient && !legacy_friend.on_demand_transient, "plain wild animals are adopted once; named and befriended ones are not")
	land_od_check(QDELETED(legacy), "an adopted deer far from every visitor is removed")
	land_od_check(!QDELETED(named) && !QDELETED(legacy_friend), "animals with a stake in them are never removed")
	land_od_check(placed > 0, "the first cycle places deer near the visitor")
	// Herd offsets can land on occupied turf or off the map. Later cycles fill the gap.
	for (var/i = 1, i < 8 && placed < deer.herd_min, i++)
		placed += P.cycle(list(V))
	var/list/temporary = land_od_temporary()
	land_od_check(placed >= 2 && placed <= 3 && temporary.len == placed, "a herd appears around the visitor ([placed])")
	var/ring_ok = TRUE
	for (var/mob/living/simple_animal/deer/land_od_probe/D in temporary)
		var/d = get_dist(D, V)
		ring_ok = ring_ok && d >= P.ring_min - P.herd_range && d <= P.ring_max + P.herd_range
	land_od_check(ring_ok, "new animals stand in the ring around the visitor")
	P.cycle(list(V))
	land_od_check(land_od_temporary().len <= deer.herd_max, "one herd of a kind per visitor at a time")

	// A second visitor far away gets its own herd; the species ceiling still holds.
	var/turf/V2 = locate(140, 30, 1)
	var/list/visitors = list(V, V2)
	var/list/near_second = list()
	for (var/i = 1, i <= 8 && near_second.len < deer.herd_min, i++)
		P.cycle(visitors)
		near_second = land_od_temporary(V2, P.keep_range)
	land_od_check(near_second.len >= deer.herd_min, "a second visitor gets animals of their own ([near_second.len])")
	land_od_check(land_od_temporary().len <= deer.target, "the species ceiling caps the total")

	// Leaving: the first visitor goes; their animals go, the second's stay.
	var/list/near_first = land_od_temporary(V, P.keep_range)
	var/mob/living/simple_animal/deer/land_od_probe/claimed = near_first[1]
	claimed.friends += "tamer"
	var/mob/living/simple_animal/deer/land_od_probe/carcass = near_first[2]
	carcass.stat = DEAD
	P.cycle(list(V2))
	land_od_check(!QDELETED(claimed) && !claimed.on_demand_transient, "a befriended temporary animal becomes permanent and stays")
	land_od_check(!QDELETED(carcass), "carcasses are left to rot")
	var/gone = TRUE
	for (var/mob/living/simple_animal/deer/land_od_probe/D in land_od_temporary())
		gone = gone && get_dist(D, V) > P.keep_range
	land_od_check(gone, "unwatched temporary animals leave")
	land_od_check(land_od_temporary().len >= 2, "animals near the remaining visitor stay")
	P.cycle(list())
	land_od_check(!land_od_temporary().len, "with nobody about, no temporary animals remain")

	// A herd centred at the outer edge can scatter a member farther from the visitor.
	var/outer_offset = P.ring_max + P.herd_range
	var/mob/living/simple_animal/deer/land_od_probe/outer_deer
	for (var/offset in list(P.ring_max - 1, P.ring_max, outer_offset))
		outer_deer = new(locate(V.x + offset, V.y, V.z))
		outer_deer.on_demand_transient = TRUE
	placed = P.cycle(list(V))
	land_od_check(!placed && land_od_temporary().len == deer.herd_max, "the full herd at the spawn boundary needs no replacements ([placed] added)")

	outer_deer.forceMove(locate(V.x + outer_offset + 1, V.y, V.z))
	placed = 0
	for (var/i = 1, i <= 8 && !placed, i++)
		placed += P.cycle(list(V))
	land_od_check(placed == 1, "a deer beyond the spawn boundary leaves room for one replacement ([placed] added)")
	P.cycle(list())

	// Taming trust, a lead and a pull all count as a stake.
	var/mob/living/simple_animal/deer/land_od_probe/fed = new(locate(100, 50, 1))
	fed.on_demand_transient = TRUE
	fed.tame_trust = 1
	var/mob/living/simple_animal/deer/land_od_probe/led = new(locate(101, 50, 1))
	led.on_demand_transient = TRUE
	led.following_mob = claimed
	P.cycle(list())
	land_od_check(!QDELETED(fed) && !fed.on_demand_transient && !QDELETED(led) && !led.on_demand_transient, "taming trust or a lead keeps an animal for good")

	// Young born beside a temporary parent are temporary too.
	var/mob/living/simple_animal/deer/land_od_probe/mother = new(locate(60, 10, 1))
	mother.on_demand_transient = TRUE
	var/mob/living/simple_animal/deer/land_od_probe/fawn = new(locate(60, 10, 1))
	fawn.on_demand_inherit_transient()
	land_od_check(fawn.on_demand_transient, "young of a temporary animal are temporary")
	var/mob/living/simple_animal/deer/land_od_probe/stray = new(locate(61, 10, 1))
	stray.on_demand_inherit_transient()
	land_od_check(!stray.on_demand_transient, "an animal born alone is not")

	// Hunting memory.
	var/turf/H = locate(40, 40, 1)
	land_od_check(land_wildlife_hunt_refusal(H) == 0, "unhunted ground refuses nothing")
	land_od_check(land_wildlife_unseen_game(H) == 1, "a trap on wildlife ground counts one unseen animal")
	mother.loc = H
	land_od_check(!land_wildlife_record_kill(mother, "predators"), "kills by predators leave no mark")
	land_od_check(!land_wildlife_record_kill(stray, "people"), "a permanent animal's death leaves no mark")
	for (var/i = 1, i <= 5, i++)
		land_wildlife_record_kill(mother, "people")
	land_od_check(land_wildlife_hunt_kills(H) == 5 && land_wildlife_hunt_refusal(H) == 90, "hunting marks the area, up to a 90% refusal")
	land_od_check(land_wildlife_unseen_game(H) == 0, "traps in a hunted-out area count no unseen game")
	land_od_check(land_wildlife_hunt_kills(locate(100, 10, 1)) == 0, "the mark stays in its own part of the map")
	var/list/entry = land_wildlife_hunted[land_wildlife_hunt_key(H)]
	entry[2] -= 61 MINUTES
	land_od_check(land_wildlife_hunt_kills(H) == 3, "the mark fades by one kill each half hour")
	entry[2] -= 10 HOURS
	land_od_check(land_wildlife_hunt_kills(H) == 0 && !(land_wildlife_hunt_key(H) in land_wildlife_hunted), "a fully faded mark is forgotten")

	land_od_save_checks(E)

/// Makes an animal that is no temporary one, as after a load.
/proc/land_od_standing(path)
	var/mob/living/simple_animal/A = new path(locate(120, 20, 1))
	A.health = A.maxHealth
	A.simplehunger = 1000
	return A

// Which animals a world save leaves out (visited_areas.dm).
/proc/land_od_save_checks(datum/ecology_spawner/E)
	map_storage = new
	E.species = list(
		new /datum/ecology_species("deer", list(/mob/living/simple_animal/deer/male), 6, list("temperate"), ECO_GRASS, 0, 6, 2, 3),
		new /datum/ecology_species("wolf", list(/mob/living/simple_animal/hostile/wolf, /mob/living/simple_animal/hostile/wolf/female), 6, list("temperate"), ECO_GRASS, 0, 6, 2, 3),
		new /datum/ecology_species("black bear", list(/mob/living/simple_animal/hostile/bear/boar/black), 6, list("temperate"), ECO_GRASS, 0, 6, 1, 1),
		new /datum/ecology_species("goat", list(/mob/living/simple_animal/goat), 6, list("temperate"), ECO_GRASS, 0, 6, 1, 1),
		new /datum/ecology_species("junglefowl", list(/mob/living/simple_animal/chicken), 6, list("temperate"), ECO_GRASS, 0, 6, 1, 1),
		new /datum/ecology_species("pigeon", list(/mob/living/simple_animal/pigeon), 6, list("temperate"), ECO_GRASS, 0, 6, 1, 1),
		new /datum/ecology_species("lion", list(/mob/living/simple_animal/hostile/sabertooth/lion), 0, list("savanna"), ECO_GRASS, 0, 6, 1, 1))
	mark_visited_around(locate(120, 20, 1))

	for (var/path in list(/mob/living/simple_animal/deer/male, /mob/living/simple_animal/hostile/wolf, /mob/living/simple_animal/hostile/wolf/female, /mob/living/simple_animal/hostile/bear/boar/black, /mob/living/simple_animal/pigeon, /mob/living/simple_animal/mouse/gray))
		var/mob/living/simple_animal/A = land_od_standing(path)
		land_od_check(!A.on_demand_transient && map_storage.save_skips_wildlife(A), "[path] is not saved, even where players have been")
		A.name = "Bambi"
		land_od_check(!map_storage.save_skips_wildlife(A), "[path] with a name of its own is saved")
		A.name = initial(A.name)
		A.pulledby = A
		land_od_check(!map_storage.save_skips_wildlife(A), "[path] somebody is pulling is saved")
		A.pulledby = null
		A.stat = DEAD
		land_od_check(!map_storage.save_skips_wildlife(A), "the carcass of [path] is saved")
		qdel(A)
	var/mob/living/simple_animal/hostile/wolf/cub = land_od_standing(/mob/living/simple_animal/hostile/wolf)
	cub.cub = TRUE
	cub.apply_cub_appearance()
	land_od_check(cub.name != initial(cub.name) && map_storage.save_skips_wildlife(cub) && land_wildlife_adoptable(cub), "a wolf cub is as wild as its mother ([cub.name])")
	cub.finish_cub_growth()
	land_od_check(map_storage.save_skips_wildlife(cub), "and so is the grown wolf ([cub.name])")
	var/mob/living/simple_animal/hostile/bear/bear_cub = land_od_standing(/mob/living/simple_animal/hostile/bear/boar/black)
	bear_cub.cub = TRUE
	bear_cub.apply_cub_appearance()
	land_od_check(map_storage.save_skips_wildlife(bear_cub), "a bear cub is not saved ([bear_cub.name])")

	var/mob/living/simple_animal/goat/goat = land_od_standing(/mob/living/simple_animal/goat)
	land_od_check(!map_storage.save_skips_wildlife(goat), "a tame goat is saved")
	goat.make_wild()
	land_od_check(map_storage.save_skips_wildlife(goat), "a wild goat is not")
	goat.tame_trust = 1
	goat.tame_fed = trap_minutes_text(trap_now_minutes())
	land_od_check(!map_storage.save_skips_wildlife(goat), "a goat being tamed is saved")
	goat.tame_fed = trap_minutes_text(trap_now_minutes() - 3000)
	land_od_check(!map_storage.save_skips_wildlife(goat) && !land_wildlife_adoptable(goat), "and so is one whose trust has faded since")

	var/mob/living/simple_animal/pigeon/homing = land_od_standing(/mob/living/simple_animal/pigeon)
	homing.pigeon_home_id = "loft"
	land_od_check(!map_storage.save_skips_wildlife(homing), "a homing pigeon is saved")
	var/mob/living/simple_animal/chicken/hen = land_od_standing(/mob/living/simple_animal/chicken)
	land_od_check(!map_storage.save_skips_wildlife(hen) && !land_wildlife_adoptable(hen), "a hen is saved and never taken away, since nothing tells a kept one from a wild one")
	hen.on_demand_transient = TRUE
	land_od_check(map_storage.save_skips_wildlife(hen), "a temporary hen is not")
	land_od_check(!map_storage.save_skips_wildlife(land_od_standing(/mob/living/simple_animal/hostile/sabertooth/lion)), "a kind this land doesn't bring back is saved")
	land_od_check(!map_storage.save_skips_wildlife(land_od_standing(/mob/living/simple_animal/civilian)), "a person is saved")
	E.enabled = FALSE
	land_od_check(!map_storage.save_skips_wildlife(land_od_standing(/mob/living/simple_animal/deer/male)), "wild animals are saved where nothing brings them back")
	E.enabled = TRUE

	// Animals put away while nobody is near (npc_lod.dm).
	var/mob/living/simple_animal/deer/male/named = land_od_standing(/mob/living/simple_animal/deer/male)
	named.name = "Bambi"
	var/datum/npc_actor/kept = npc_lod_fold_actor(named)
	var/datum/npc_actor/wild = npc_lod_fold_actor(land_od_standing(/mob/living/simple_animal/hostile/wolf))
	land_od_check(kept && wild, "a named deer and a wolf are put away")
	var/list/record = npc_lod_capture_record()
	var/list/actors = record["actors"]
	land_od_check(actors.len == 1 && actors[1]["name"] == "Bambi", "only the named one goes into the save")
	var/mob/living/simple_animal/back = npc_lod_materialize_actor(wild)
	land_od_check(back?.on_demand_temporary(), "a wolf that comes back is temporary")
	qdel(back) // the next one would take after it
	wild = npc_lod_fold_actor(land_od_standing(/mob/living/simple_animal/hostile/wolf))
	var/let_go = npc_lod_drop_wildlife()
	land_od_check(let_go == 1 && npc_lod_actors.len == 1 && !npc_lod_actors["[wild.actor_id]"], "wild ones from an older save are let go ([let_go]), the named one stays ([npc_lod_actors.len])")
	npc_lod_materialize_actor(kept)
	land_od_check(!npc_lod_capture_record(), "nothing is written when nobody's animal is put away")
