// Headless probe of round faults found while filming. Test-only: native_probe.py
// appends it to a temporary copy of civ13.dme with the Wild West Battle Royale map.
// Every check runs, so one run on old code shows all of its faults.
var/global/datum/round_faults_probe/round_faults_probe = new

/mob/living/human/round_faults_actor
/mob/living/human/round_faults_actor/ssd_check()
	return FALSE

// The probe closes the zones itself.
/obj/map_metadata/battleroyale/four
	zone_auto_close = FALSE

/datum/round_faults_probe
	var/list/checks = list()
	var/list/failures = list()
	var/watching = FALSE
	var/longest_gap = 0

/datum/round_faults_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		drive()

/// Records check name, passed when problem is empty.
/datum/round_faults_probe/proc/report(name, problem, list/details)
	if (problem)
		failures += "[name]: [problem]"
	else
		checks += list(list("check" = name, "details" = details))
	world.log << "[problem ? "FAIL" : "PASS"] [name] [problem] [json_encode(details)]"

/// Records the longest real time between two ticks while watching, in tenths of a second.
/datum/round_faults_probe/proc/watch_ticks()
	set waitfor = FALSE
	watching = TRUE
	longest_gap = 0
	var/last = world.timeofday
	while (watching)
		sleep(world.tick_lag)
		longest_gap = max(longest_gap, world.timeofday - last)
		last = world.timeofday

/datum/round_faults_probe/proc/drain_light()
	var/until = world.time + 600
	while ((lighting_update_overlays.len || lighting_update_lights.len) && world.time < until)
		sleep(5)
	sleep(10)

/datum/round_faults_probe/proc/check_zone()
	var/list/border = list()
	for (var/turf/T in get_area_turfs(/area/caribbean/no_mans_land/battleroyale/three/border))
		border |= T
	drain_light()
	watch_ticks()
	sleep(10)
	var/idle_gap = longest_gap
	longest_gap = 0
	var/started = world.timeofday
	map.close_area("three")
	var/took = world.timeofday - started
	sleep(20)
	watching = FALSE
	var/open = 0
	for (var/turf/T in border)
		if (!istype(T, /turf/wall/indestructable/black))
			open++
	var/list/details = list("border" = border.len, "took_ds" = took, "longest_tick_ds" = longest_gap, "idle_tick_ds" = idle_gap)
	report("zone closing", (!border.len || open || !("three" in map.closed_areas)) ? "[open] of [border.len] border tiles stay open" : longest_gap > 5 ? "the server stood still for [longest_gap] tenths" : null, details)
	drain_light()
	// What the tiles show must already be what a full refresh gives.
	var/stale = 0
	var/seen = 0
	for (var/turf/B in border)
		for (var/turf/T in range(3, B))
			var/atom/movable/lighting_overlay/L = T.lighting_overlay
			if (!L)
				continue
			seen++
			var/before = json_encode(L.color)
			var/lit = L.luminosity
			L.update_overlay()
			if (before != json_encode(L.color) || lit != L.luminosity)
				stale++
	report("zone light", (stale || !seen) ? "[stale] of [seen] tiles show old light" : null, list("tiles" = seen))

/datum/round_faults_probe/proc/check_guns()
	var/list/wrong = list()
	var/count = 0
	for (var/path in subtypesof(/obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = path
		var/ammo = initial(G.ammo_type)
		if (!ispath(ammo)) // none, or a list of the rounds it takes
			continue
		count++
		if (!ispath(ammo, /obj/item/ammo_casing))
			wrong += "[path] = [ammo]"
			continue
		var/obj/item/ammo_casing/C = ammo
		// Magazine guns and the build-your-own gun are not loaded round by round.
		if ((initial(G.load_method) & SINGLE_CASING) && initial(G.caliber) != "caliber" && initial(C.caliber) != initial(G.caliber))
			wrong += "[path] ([initial(G.caliber)]) = [ammo] ([initial(C.caliber)])"
	report("gun rounds", (wrong.len || !count) ? jointext(wrong, "; ") : null, list("guns" = count))

/datum/round_faults_probe/proc/check_revolvers(turf/T)
	var/list/problems = list()
	var/mob/living/human/round_faults_actor/H = new(T)
	for (var/path in list(/obj/item/weapon/gun/projectile/revolver/frontier, /obj/item/weapon/gun/projectile/revolver/graysonfito12))
		var/obj/item/weapon/gun/projectile/revolver/G = new path(H)
		var/obj/item/projectile/P = G.consume_next_projectile()
		if (G.loaded.len != 6 && !G.chambered)
			problems += "[path] holds [G.loaded.len]"
		if (!istype(P))
			problems += "[path] has nothing to fire"
		qdel(G)
	qdel(H)
	report("revolvers", jointext(problems, "; "), null)

/datum/round_faults_probe/proc/check_jobs(turf/T)
	var/list/problems = list()
	whitelist_list = list("someone")
	for (var/path in list(/datum/job/civilian/prisoner, /datum/job/civilian/abashiri/prisoner, /datum/job/civilian/businessman/mckellen, /datum/job/japanese/ija_ww2infantry))
		var/mob/living/human/round_faults_actor/H = new(T)
		var/datum/job/J = new path
		H.original_job = J
		try
			J.equip(H)
			if (!H.w_uniform)
				problems += "[path] has no clothes"
		catch (var/exception/e)
			problems += "[path]: [e.name] [e.file]:[e.line]"
		qdel(H)
	report("clientless jobs", jointext(problems, "; "), null)

/// A clientless player in boots walks over the ball and on: it stays with them.
/datum/round_faults_probe/proc/check_football(turf/T)
	var/area/caribbean/barracks/pitch/pitch = new
	for (var/turf/P in range(5, T))
		pitch.contents += P
	var/mob/living/human/round_faults_actor/H = new(T)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/football(H), slot_shoes)
	var/obj/item/football/FB = new(get_step(T, EAST))
	var/list/problems = list()
	for (var/way in list(EAST, EAST, NORTH, NORTHWEST, WEST))
		step(H, way)
		if (H.football != FB || FB.loc != H.loc)
			problems += "after a step [dir2text(way)] the ball is at [FB.x],[FB.y] and its player at [H.x],[H.y]"
		else if (FB.dir != H.dir)
			problems += "the ball faces [FB.dir], its player [H.dir]"
		sleep(5)
	if (H.loc == T)
		problems += "the player never moved"
	report("football", jointext(problems, "; "), null)

/datum/round_faults_probe/proc/play()
	var/until = world.time + 6000
	while (!(ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME))
		if (world.time > until)
			throw EXCEPTION("the ticker never became ready")
		sleep(5)
	ticker.admin_started = TRUE
	ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
	until = world.time + 3000
	while (ticker.current_state != GAME_STATE_PLAYING)
		if (world.time > until)
			throw EXCEPTION("the round did not start")
		sleep(5)
	check_zone()
	check_guns()
	// Open ground with nothing on it, away from the closed zone.
	var/turf/clear
	for (var/turf/T in get_area_turfs(/area/caribbean/no_mans_land/battleroyale/four))
		var/blocked = FALSE
		for (var/turf/N in range(4, T))
			if (N.density || !istype(N, /turf/floor) || istype(N, /turf/floor/beach))
				blocked = TRUE
				break
			for (var/atom/movable/A in N)
				if (A.density)
					blocked = TRUE
					break
		if (!blocked)
			clear = T
			break
	if (!clear)
		throw EXCEPTION("no clear ground")
	check_revolvers(clear)
	check_jobs(clear)
	check_football(clear)

/datum/round_faults_probe/proc/drive()
	try
		play()
	catch (var/exception/e)
		failures += "[e.name] [e.file]:[e.line]"
	var/out = file("result.json")
	out << json_encode(list("passed" = !failures.len, "failure" = failures, "checks" = checks))
	del(world)
