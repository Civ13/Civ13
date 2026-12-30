// Native away work probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_work.dm and character_away.dm: a bed
// sleeper gets up by day, hauls, eats, and is back asleep in bed at night.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/away_probe/New()
	map = src
/obj/map_metadata/away_probe/uses_durable_metadata()
	return TRUE
var/away_p_failures = 0
var/away_p_runtime_error = FALSE
/proc/away_p_check(condition, label)
	if (!condition)
		away_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	away_p_runtime_error = TRUE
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
		new /obj/map_metadata/away_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		if (!all_species.len)
			makeDatumRefLists()
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		away_p_checks()
	catch(var/exception/e)
		away_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = away_p_failures, "runtime_error" = away_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/away_p_member(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	human_mob_list |= H
	return H

/// Puts H to sleep in a bed of their own, as Sleep does.
/proc/away_p_bed(mob/living/human/H)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = H.persistence_owner_ckey
	H.apply_saved_bed_sleep(B, H.persistence_owner_ckey)
	return B

/// Lets every worker think for up to time, until done() style condition list is met: H asleep, or load put down.
/proc/away_p_run(mob/living/human/H, time, obj/item/until_at, turf/goal)
	var/deadline = world.time + time
	while (world.time < deadline)
		H.away_worker?.think()
		sleep(5)
		if (until_at && !QDELETED(until_at) && until_at.loc == goal)
			return
		if (!H.away_worker)
			return

/proc/away_p_checks()
	var/mob/living/human/L = away_p_member("Ada Reeve", "adareeve", 28, 28)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/list/row = map.add_faction_stockpile("Eagles", "Wood", "wood", 12, 10, 1, 2, 2)
	map.add_faction_stockpile("Eagles", "Larder", "food", 12, 14, 1, 2, 2)

	// A one-tile hut round the bed: the only way out is a shut door.
	var/mob/living/human/W = away_p_member("Bo Tanner", "botanner", 6, 10)
	var/obj/structure/bed/B = away_p_bed(W)
	for (var/turf/T in range(1, B))
		if (T != B.loc && !(T.x == 7 && T.y == 10))
			T.ChangeTurf(/turf/wall, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/wood/D = new(locate(7, 10, 1))
	var/obj/item/stack/material/wood/first = new(locate(14, 8, 1))
	first.amount = 4

	away_p_check(!away_work_start(W) && W.inducedSSD, "a sleeper who never chose to work stays asleep")
	away_p_check(character_away_choose("botanner", 1, TRUE) && character_away_works("botanner", 1), "Works is kept in the shared records")
	away_p_check(!character_away_choose("botanner", 1, TRUE), "the same choice again records nothing")
	character_away_choose("adareeve", 1, FALSE, TRUE)
	away_p_check(!map.faction_away_works("Eagles") && !away_work_start(W), "nobody works while the leader has members rest")
	character_away_choose("adareeve", 1, TRUE, TRUE)
	character_away_choose("botanner", 1, FALSE, TRUE)
	away_p_check(map.faction_away_works("Eagles"), "a member's own faction setting changes nothing")
	time_of_day = "Night"
	away_p_check(!away_work_start(W), "nobody gets up at night")
	time_of_day = "Morning"
	W.last_played_realtime = world.realtime
	away_p_check(!away_work_start(W), "nobody gets up right after their player leaves")
	W.last_played_realtime = 0
	W.nutrition = 0
	W.calories = CALORIE_START
	away_p_check(away_fit(W, 0.5), "an empty stomach with healthy calories stays fit for away work")
	W.nutrition = W.max_nutrition
	W.calories = CALORIE_HEALTHY * 0.4
	away_p_check(!away_work_start(W), "a hungry sleeper stays in bed")
	W.calories = CALORIE_START
	D.door_lock = new
	D.door_lock.locked = TRUE
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	away_p_check(worker && !W.inducedSSD && !W.ssd_check() && W.away_up, "a member who chose Works gets up by day and does not pass out")
	away_p_check(!worker?.route_step_safe(D.loc), "a worker leaves a locked door alone")
	D.door_lock = null
	W.stat = CONSCIOUS

	away_p_run(W, 40 SECONDS, first, locate(12, 10, 1))
	away_p_check(faction_stockpile_contains(row, get_turf(first)) && isturf(first.loc), "the worker carries loose logs into the wood stockpile")
	sleep(20)
	away_p_check(D.density && !D.state, "the door is shut behind them")

	// Goods beside someone who is playing are left alone.
	var/obj/item/stack/material/wood/watched = new(locate(20, 12, 1))
	var/mob/living/human/P = away_p_member("Cy Potter", "cypotter", 21, 12)
	var/datum/agent_character/C = new
	C.body = P
	agent_characters[P] = C
	worker.haul_load = null
	away_p_check(!worker.find_job(), "goods beside a player are left alone")
	agent_characters -= P
	away_p_check(worker.find_job() && worker.haul_load == watched, "they are fetched once the player has gone")
	qdel(watched)

	// Hungry at work: a meal from the larder.
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/F = new(locate(12, 14, 1))
	W.nutrition = 0
	W.calories = CALORIE_START
	worker.think()
	sleep(5)
	away_p_check(!QDELETED(F) && F.bitecount == 0, "an empty stomach with healthy calories does not eat from the food stockpile")
	W.calories = CALORIE_HEALTHY - 1
	W.nutrition = W.max_nutrition * 0.45
	for (var/i in 1 to 40)
		worker.think()
		sleep(5)
		if (QDELETED(F) || F.bitecount)
			break
	away_p_check(QDELETED(F) || F.bitecount > 0, "a hungry worker eats from the food stockpile")
	qdel(F)
	W.nutrition = W.max_nutrition
	W.calories = CALORIE_START

	// An animal hunting them: run, never strike.
	var/mob/living/simple_animal/hostile/wolf/wolf = new(get_step(W, EAST))
	wolf.behaviour = "hunt"
	wolf.target_mob = W
	var/turf/stood = get_turf(W)
	var/wolf_health = wolf.health
	for (var/i in 1 to 4)
		worker.think()
		sleep(5)
	away_p_check(get_turf(W) != stood && wolf.health == wolf_health && W.away_worker, "a worker runs from a hunting animal and keeps working after")
	qdel(wolf)

	time_of_day = "Night"
	away_p_run(W, 60 SECONDS)
	away_p_check(W.inducedSSD && W.loc == B.loc && !W.away_worker && !W.away_up, "at night the worker is back asleep in their own bed")
	away_p_check(W.character_lobby_assigned_bed("botanner") == B && character_rest_resting("botanner", 1), "the gateway sees them resting in their bed")

	// The player comes back while they are up.
	time_of_day = "Morning"
	var/obj/item/stack/material/wood/second = new(locate(14, 8, 1))
	worker = away_work_start(W)
	directory["botanner"] = W
	worker?.think()
	away_p_check(worker && !W.away_worker && W.ssd_check(), "work ends when the player is back in the game")
	directory -= "botanner"
	qdel(second)

	// A restart caught them out of bed.
	W.forceMove(locate(9, 10, 1))
	time_of_day = "Night"
	worker = away_work_start(W)
	away_p_check(!!worker, "a worker left out of bed is up again to go home")
	away_p_run(W, 40 SECONDS)
	away_p_check(W.inducedSSD && W.loc == B.loc, "and goes back to bed")
