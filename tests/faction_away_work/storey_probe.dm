// Away workers off the ground, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. A worker who sleeps in a loft behind a shut door gets up,
// comes down, carries goods to a cellar and to a stockpile a town's length away,
// eats from the cellar and is back asleep in the loft at night. A body under
// disconnect protection goes up to its own bed too.
/world
	hub = ""
	hub_password = ""
	maxx = 90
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
var/away_s_failures = 0
var/away_s_runtime_error = FALSE
/proc/away_s_check(condition, label)
	if (!condition)
		away_s_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	away_s_runtime_error = TRUE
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
		for (var/turf/T in block(locate(1, 1, 1), locate(90, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		away_s_checks()
	catch(var/exception/e)
		away_s_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = away_s_failures, "runtime_error" = away_s_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/away_s_member(name, account, x, y)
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
/proc/away_s_bed(mob/living/human/H)
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = H.persistence_owner_ckey
	H.apply_saved_bed_sleep(B, H.persistence_owner_ckey)
	return B

/// Lets every worker think for up to time, until done() style condition list is met: H asleep, or load put down.
/proc/away_s_run(mob/living/human/H, time, obj/item/until_at, turf/goal)
	var/deadline = world.time + time
	while (world.time < deadline)
		H.away_worker?.think()
		sleep(5)
		if (until_at && !QDELETED(until_at) && until_at.loc == goal)
			return
		if (!H.away_worker)
			return

/// Puts A on storey of its tile, as building it there does.
/proc/away_s_fit(obj/A, storey)
	A.storey_fitting_put(storey)
	return A

/proc/away_s_checks()
	var/mob/living/human/L = away_s_member("Ada Reeve", "adareeve", 28, 28)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	character_away_choose("botanner", 1, TRUE)

	// A loft over (8,10)-(13,12): stairs at (8,9), and a wall across it with a door at (10,11).
	for (var/x in 8 to 13)
		for (var/y in 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	new /obj/structure/loft/wall(locate(10, 10, 1))
	new /obj/structure/loft/wall(locate(10, 12, 1))
	var/obj/structure/loft_stairs/up = new(locate(8, 9, 1))
	up.dir = NORTH
	var/obj/structure/simple_door/key_door/anyone/wood/D = new(locate(10, 11, 1))
	away_s_fit(D, 1)
	// A cellar over (18,18)-(20,19) with a hatch down to it.
	for (var/x in 18 to 20)
		for (var/y in 18 to 19)
			new /obj/structure/loft/cellar(locate(x, y, 1))
	var/obj/structure/loft_stairs/cellar/down = new(locate(18, 17, 1))
	down.dir = NORTH

	var/list/cellar = map.add_faction_stockpile("Eagles", "Cellar", "food", 19, 18, 1, 2, 2, -1)
	var/list/loft = map.add_faction_stockpile("Eagles", "Loft", "cloth and hides", 8, 11, 1, 1, 2, 1)
	var/list/far = map.add_faction_stockpile("Eagles", "Yard", "wood", 66, 12, 1, 2, 2)
	map.add_faction_stockpile("Eagles", "Shed", "tools", 14, 14, 1, 1, 1)
	away_s_check(islist(cellar) && islist(loft) && islist(far), "stockpiles are marked out on three storeys")

	var/mob/living/human/W = away_s_member("Bo Tanner", "botanner", 12, 11)
	W.loft_board(loft_at(locate(12, 11, 1), 1))
	var/obj/structure/bed/B = new(locate(12, 11, 1))
	away_s_fit(B, 1)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = "botanner"
	W.apply_saved_bed_sleep(B, "botanner")
	away_s_check(W.inducedSSD && storey_of(W) == 1, "they sleep in the loft")

	var/obj/item/stack/material/cloth/cloth = new(locate(15, 12, 1))
	cloth.amount = 3
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	W.stat = CONSCIOUS
	away_s_check(worker && !W.inducedSSD && storey_of(W) == 1, "a loft sleeper gets up for work, still in the loft")
	away_s_run(W, 90 SECONDS, cloth, locate(8, 11, 1))
	if (cloth.loc != locate(8, 11, 1))
		away_s_run(W, 10 SECONDS, cloth, locate(8, 12, 1))
	away_s_check(faction_stockpile_contains(loft, get_turf(cloth), storey_of(cloth)) && isturf(cloth.loc), "goods from the ground go up to the loft stockpile")
	sleep(20)
	away_s_check(D.density && !D.state, "the loft door is shut behind them")
	away_s_check(!(cloth in map.faction_haul_goods("Eagles", 1)), "goods in the loft stockpile are stored")

	// Food lying in view of the shed goes down to the cellar, and a meal comes out of it.
	var/obj/item/weapon/reagent_containers/food/snacks/cookie/F = new(locate(16, 14, 1))
	for (var/i in 1 to 160)
		W.away_worker?.think()
		sleep(5)
		if (isturf(F.loc) && storey_of(F) == -1)
			break
	away_s_check(isturf(F.loc) && faction_stockpile_contains(cellar, get_turf(F), storey_of(F)), "food is carried down to the cellar")
	W.nutrition = W.max_nutrition * 0.45
	for (var/i in 1 to 80)
		W.away_worker?.think()
		sleep(5)
		if (QDELETED(F) || F.bitecount)
			break
	away_s_check(QDELETED(F) || F.bitecount > 0, "a hungry worker eats from the cellar")
	if (!QDELETED(F))
		qdel(F)
	W.nutrition = W.max_nutrition

	// Goods by the shed whose stockpile is 50 tiles off, farther than one planned route and over a shallow stream.
	for (var/turf/S in block(locate(40, 1, 1), locate(41, 30, 1)))
		S.ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
	var/obj/item/stack/material/wood/log = new(locate(16, 13, 1))
	for (var/i in 1 to 400)
		W.away_worker?.think()
		sleep(5)
		if (isturf(log.loc) && log.x >= 66)
			break
	away_s_check(isturf(log.loc) && faction_stockpile_contains(far, get_turf(log)), "logs are carried through a stream and a town's length to their stockpile")
	var/list/wet = map.add_faction_stockpile("Eagles", "Stream", "wood", 40, 20, 1, 2, 2)
	away_s_check(islist(wet) && !length(worker.store_tiles(wet, log)), "nothing is stored in the water")
	away_s_check(!worker.within_leash(locate(80, 12, 1)), "nobody goes beyond their leash")

	time_of_day = "Night"
	away_s_run(W, 180 SECONDS)
	away_s_check(W.inducedSSD && W.loc == B.loc && storey_of(W) == 1 && !W.away_worker && !W.away_up, "at night they are back asleep in the loft")

	// Disconnect protection: the body on the ground knows its own bed upstairs.
	var/mob/living/human/P = away_s_member("Cy Potter", "cypotter", 5, 5)
	var/obj/structure/bed/PB = new(locate(9, 12, 1))
	away_s_fit(PB, 1)
	PB.anchored = TRUE
	PB.persistence_bed_owner_ckey = "cypotter"
	var/datum/agent_character/disconnect/lease = new
	lease.body = P
	lease.owner = "cypotter"
	lease.account = "cypotter"
	lease.controller = new
	away_s_check(lease.visible_assigned_bed() == PB, "a body left behind knows its own bed upstairs")
	var/list/storeys = list()
	var/list/stairs = list()
	var/list/path = lease.plan_short_route(PB.loc, 1, storeys, stairs)
	away_s_check(islist(path) && storeys[storeys.len] == 1 && (up in stairs), "and has a way up the stairs to it")
	// A gap in a fence with somebody lying in it, and another one farther along.
	for (var/y in 1 to 30)
		var/turf/S = locate(30, y, 1)
		if (y != 5 && y != 9)
			S.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
	var/mob/living/human/sleeper = away_s_member("Di Weaver", "diweaver", 30, 5)
	P.forceMove(locate(28, 5, 1))
	path = lease.plan_short_route(locate(33, 5, 1))
	away_s_check(islist(path) && path.Find(locate(30, 9, 1)), "they go around somebody lying in the way")
	sleeper.forceMove(locate(30, 9, 1))
	path = lease.plan_short_route(locate(33, 5, 1))
	away_s_check(islist(path) && path.Find(locate(30, 5, 1)), "and straight on when nobody does")
	var/turf/deep = locate(32, 5, 1)
	deep.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	away_s_check(!lease.route_step_safe(deep) && lease.route_step_safe(locate(40, 5, 1)), "shallow water is waded, deep water never")
	lease.bed_looked = FALSE
	lease.own_bed = null
	P.forceMove(locate(60, 5, 1))
	away_s_check(!lease.visible_assigned_bed(), "a bed far away is not walked to")
