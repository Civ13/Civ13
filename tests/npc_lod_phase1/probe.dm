// Which animals are put away while nobody is near, the wildlife count that keeps
// them, and a world played only from Discord (npc_lod.dm, ecology_spawning.dm,
// agent_discord_play.dm).
// Run with the pinned BYOND: python3 tests/ecology_spawning/run_linux.py . tests/npc_lod_phase1/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/fold_probe/New()
	return
/mob/living/simple_animal/crab/fold_probe
	var/acted = 0
/mob/living/simple_animal/crab/fold_probe/do_behaviour()
	acted++
/mob/living/human/fold_player/New()
	return
var/fold_failures = 0
var/fold_runtime_error = FALSE
/proc/fold_check(condition, label)
	if (!condition)
		fold_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fold_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/fold_probe
		fold_checks()
		fold_people_checks()
	catch(var/exception/e)
		fold_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fold_failures, "runtime_error" = fold_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/// Makes an animal that is well, idle and carries nothing, so only what it is decides.
/proc/fold_animal(path)
	var/mob/living/simple_animal/A = new path(locate(20, 20, 1))
	A.health = A.maxHealth
	A.simplehunger = 1000
	return A

/proc/fold_checks()
	for (var/path in list(/mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/bull, /mob/living/simple_animal/goat/female, /mob/living/simple_animal/sheep/female, /mob/living/simple_animal/pig_gilt, /mob/living/simple_animal/pig_boar, /mob/living/simple_animal/chicken, /mob/living/simple_animal/rooster, /mob/living/simple_animal/chick, /mob/living/simple_animal/horse, /mob/living/simple_animal/camel, /mob/living/simple_animal/civilian))
		var/mob/living/simple_animal/A = fold_animal(path)
		fold_check(!npc_lod_fold_actor(A) && !QDELETED(A), "[path] stays in the world")
		if (!QDELETED(A))
			qdel(A)
	var/mob/living/simple_animal/deer/female/fawn = fold_animal(/mob/living/simple_animal/deer/female)
	fawn.babydeer = TRUE
	fold_check(!npc_lod_fold_actor(fawn) && !QDELETED(fawn), "a fawn stays young instead of coming back grown")
	var/mob/living/simple_animal/pigeon/homing = fold_animal(/mob/living/simple_animal/pigeon)
	homing.pigeon_home_id = "loft"
	fold_check(!npc_lod_fold_actor(homing) && !QDELETED(homing), "a homing pigeon keeps its loft")
	var/mob/living/simple_animal/deer/male/friend = fold_animal(/mob/living/simple_animal/deer/male)
	friend.friends += "someone"
	fold_check(!npc_lod_fold_actor(friend) && !QDELETED(friend), "a befriended animal stays")

	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/male), 6, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 6, 2, 3)
	E.species = list(deer)
	var/before = E.census()[deer]
	var/mob/living/simple_animal/deer/male/stag = fold_animal(/mob/living/simple_animal/deer/male)
	fold_check(E.census()[deer] == before + 1, "a wild stag is counted")
	var/datum/npc_actor/actor = npc_lod_fold_actor(stag)
	fold_check(actor && QDELETED(stag), "a plain wild stag is still put away")
	fold_check(E.census()[deer] == before + 1, "and still counted, so no other is spawned in its place")
	var/mob/living/simple_animal/back = npc_lod_materialize_actor(actor)
	fold_check(istype(back, /mob/living/simple_animal/deer/male) && E.census()[deer] == before + 1, "it comes back once")

/proc/fold_people_checks()
	var/mob/living/simple_animal/crab/fold_probe/crab = fold_animal(/mob/living/simple_animal/crab/fold_probe)
	crab.stop_automated_movement = TRUE
	crab.stance = HOSTILE_STANCE_ALERT
	var/mob/living/human/fold_player/H = new(locate(10, 10, 1))
	fold_check(!people_playing() && !(H in people_mobs()), "a body nobody plays is not a player")
	ecology_refresh_observers()
	crab.handle_ai()
	fold_check(!crab.acted, "animals rest in a world nobody plays")
	agent_characters[H] = new /datum/agent_character/discord
	fold_check(people_playing() == 1 && (H in people_mobs()), "someone playing from Discord counts as a player")
	ecology_refresh_observers()
	crab.handle_ai()
	fold_check(crab.acted == 1, "animals act for someone playing from Discord")
	fold_check(ecology_visible_to_players(locate(12, 12, 1), 7), "and none appears where they can see it")
	var/datum/flooding_controller/F = new
	fold_check(F.air_may_tick(), "and the air aboard keeps moving")
	agent_characters -= H
