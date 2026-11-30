// Sea predators on the seabed (sea_predators.dm): hunter shark packs, the
// deep ray and abyssal hunter ramming boats, and the bone crab.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 30
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sea_predators_probe
	sea_layer_surface_z = 2
/obj/map_metadata/sea_predators_probe/New()
	return
/mob/living/sea_predators_probe/New()
	return
// A sealed diver (the fixture cannot build a full human).
/mob/living/sea_predators_probe/diver/can_walk_seabed()
	return TRUE
var/sea_predators_failures = 0
var/sea_predators_runtime_error = FALSE
/proc/sea_predators_check(condition, label)
	if (!condition)
		sea_predators_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sea_predators_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sea_predators_tick(mob/living/simple_animal/sea/A, n = 1)
	for (var/i = 1, i <= n, i++)
		A.handle_ai()
		sleep(A.swim_interval + 2)

/proc/sea_predators_zone(x1, x2, zone)
	for (var/x = x1, x <= x2, x++)
		for (var/y = 2, y <= 29, y++)
			var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = locate(x, y, 1)
			if (istype(S))
				S.depth_zone = zone

// A submerged boat stand-in: a submarine axis with hull frames over a row of cells.
/proc/sea_predators_boat(x1, x2, y)
	var/obj/structure/vehicleparts/axis/ship/submarine/S = new(locate(x1, y, 1))
	S.submerged = TRUE
	for (var/x = x1, x <= x2, x++)
		var/obj/structure/vehicleparts/frame/ship/F = new(locate(x, y, 1))
		F.axis = S
	return S

/proc/sea_predators_checks()
	// Surface (z2): deep ocean. Below (z1): sea at x 2-39, y 2-29 walled by rock.
	// Zones are set by hand: open water x 2-13, the deep x 14-26, the abyss x 27-39.
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 2).ChangeTurf(/turf/floor/beach/water/deep/saltwater)
			var/turf/B = locate(x, y, 1)
			if (x >= 2 && x <= 39 && y >= 2 && y <= 29)
				B.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
			else
				B.ChangeTurf(/turf/wall/rockwall)
	sea_predators_zone(2, 13, SEA_ZONE_OPEN)
	sea_predators_zone(14, 26, SEA_ZONE_DEEP)
	sea_predators_zone(27, 39, SEA_ZONE_ABYSS)
	seabed_zones_ready = TRUE

	// ---- Hunter sharks ----
	var/mob/living/simple_animal/sea/predator/hunter_shark/S1 = new(locate(5, 15, 1))
	var/mob/living/simple_animal/sea/predator/hunter_shark/S2 = new(locate(5, 17, 1))
	sea_predators_check(!initial(S1.should_save) && S1.can_walk_seabed(), "a hunter shark lives in the sea and is never saved")
	var/mob/living/sea_predators_probe/diver/A = new(locate(9, 15, 1))
	var/mob/living/sea_predators_probe/diver/B = new(locate(10, 16, 1))
	sea_predators_check(!sea_diver_alone(A) && !sea_diver_alone(B), "two divers side by side cover each other")
	for (var/i = 1, i <= 8, i++)
		sea_predators_tick(S1)
		sea_predators_tick(S2)
	sea_predators_check(!A.getBruteLoss() && !B.getBruteLoss() && S1.prey, "the pack circles two divers together without biting ([get_dist(S1, A)] tiles off)")
	qdel(B)
	sea_predators_check(sea_diver_alone(A), "a diver left on their own is alone")
	for (var/i = 1, i <= 10 && !A.getBruteLoss(), i++)
		sea_predators_tick(S1)
		S1.bite_next = 0
	sea_predators_check(A.getBruteLoss() > 0, "the shark closes in on a lone diver and bites ([A.getBruteLoss()] damage)")
	qdel(A)
	S1.prey = null
	S2.forceMove(locate(5, 3, 1))
	var/turf/ping = locate(12, 25, 1)
	var/d0 = get_dist(S1, ping)
	sea_noise(ping, 30)
	sea_predators_tick(S1, 3)
	sea_predators_check(get_dist(S1, ping) < d0, "a sonar ping draws a shark in to look ([d0] -> [get_dist(S1, ping)])")
	for (var/list/N in sea_noises)
		N[5] = world.time - 7 SECONDS
	sea_predators_check(!S1.sea_can_enter(locate(30, 15, 1)) || sea_zone_of(get_turf(S1)) > SEA_ZONE_DEEP, "a hunter shark keeps out of the abyss")
	S1.lastattacker = null
	S1.adjustBruteLoss(80)
	S1.sea_alarm(locate(6, 15, 1))
	sea_predators_check(S1.flee_from && !S1.prey, "a badly hurt shark bolts")
	qdel(S1)
	qdel(S2)

	// ---- Deep ray ----
	var/mob/living/simple_animal/sea/predator/great/deep_ray/R = new(locate(20, 15, 1))
	sea_predators_check(R.light_range > 0 && R.pixel_x == -16, "a deep ray glows and its large art is centred on its tile")
	var/mob/living/sea_predators_probe/diver/dark = new(locate(24, 15, 1))
	sea_predators_tick(R)
	sea_predators_check(!R.prey, "a diver without a lamp away from its home does not draw it")
	dark.light_range = 3
	sea_predators_tick(R)
	sea_predators_check(R.prey == dark, "a diver with a lit lamp does")
	qdel(dark)
	R.prey = null
	R.forceMove(locate(20, 15, 1))
	R.home = get_turf(R)
	var/obj/structure/vehicleparts/axis/ship/submarine/boat = sea_predators_boat(20, 22, 20)
	sea_predators_check(sea_hull_at(locate(21, 20, 1)) == boat && !sea_hull_at(locate(21, 19, 1)), "a submerged boat's hull is something to hit")
	boat.floodlights = FALSE
	sea_predators_tick(R, 2)
	sea_predators_check(!R.target_hull, "a dark, quiet boat goes unnoticed")
	boat.floodlights = TRUE
	sea_predators_check(sea_hull_lit(boat), "floodlights light the boat")
	for (var/i = 1, i <= 12 && !boat.hull_leaks, i++)
		sea_predators_tick(R)
	sea_predators_check(boat.hull_leaks == 1, "the ray follows her lights and rams her, springing a leak ([boat.hull_leaks])")
	for (var/i = 1, i <= 4, i++)
		R.ram_next = 0
		sea_predators_tick(R)
	sea_predators_check(boat.hull_leaks == 2 && !R.target_hull && R.rest_until > world.time, "after two rams it leaves her be ([boat.hull_leaks] leaks)")
	for (var/i = 1, i <= 3, i++)
		R.ram_next = 0
		sea_predators_tick(R)
	sea_predators_check(boat.hull_leaks == 2, "and does not ram again while it rests")
	R.rest_until = 0
	R.home = get_turf(R)
	sea_predators_tick(R)
	sea_predators_check(R.target_hull == boat, "later her lights draw it back")
	boat.floodlights = FALSE
	sea_predators_tick(R)
	sea_predators_check(!R.target_hull, "once she goes dark and quiet it loses interest")
	R.rest_until = 0
	var/far = locate(20, 2, 1)
	R.forceMove(far)
	R.home = locate(20, 28, 1)
	sea_predators_tick(R, 2)
	sea_predators_check(get_dist(R, R.home) < get_dist(far, R.home), "it swims back into its territory")
	qdel(R)

	// ---- Abyssal hunter ----
	var/mob/living/simple_animal/sea/predator/great/abyssal_hunter/H = new(locate(33, 15, 1))
	sea_predators_check(H.zone_min == SEA_ZONE_ABYSS && !H.sea_can_enter(locate(26, 15, 1)) && H.sea_can_enter(locate(32, 15, 1)), "the abyssal hunter keeps to the abyss")
	var/mob/living/sea_predators_probe/diver/victim = new(locate(37, 15, 1))
	for (var/i = 1, i <= 8 && !victim.getBruteLoss(), i++)
		sea_predators_tick(H)
		H.bite_next = 0
	sea_predators_check(victim.getBruteLoss() >= 20, "it hunts any diver it sees ([victim.getBruteLoss()] damage)")
	qdel(victim)
	H.prey = null
	var/obj/structure/vehicleparts/axis/ship/submarine/boat2 = sea_predators_boat(30, 32, 24)
	boat2.floodlights = TRUE
	for (var/i = 1, i <= 12 && !boat2.hull_leaks, i++)
		sea_predators_tick(H)
	sea_predators_check(boat2.hull_leaks == 1, "and rams a lit boat ([boat2.hull_leaks])")
	qdel(H)

	// ---- Bone crab ----
	var/mob/living/simple_animal/sea/predator/bone_crab/C = new(locate(18, 8, 1))
	var/mob/living/simple_animal/sea/kelp_turtle/carcass = new(locate(20, 8, 1))
	carcass.death()
	for (var/i = 1, i <= 10 && !QDELETED(carcass), i++)
		sea_predators_tick(C)
		if (C.eat_until)
			C.eat_until = world.time
	sea_predators_check(QDELETED(carcass), "a bone crab picks a dead sea animal clean")
	var/mob/living/sea_predators_probe/diver/still = new(get_step(C, NORTH))
	for (var/i = 1, i <= 6 && !still.getBruteLoss(), i++)
		sea_predators_tick(C)
		C.bite_next = 0
	sea_predators_check(still.getBruteLoss() > 0, "it nips a diver who keeps still beside it ([still.getBruteLoss()])")
	var/mob/living/sea_predators_probe/diver/moving = new(get_step(C, SOUTH))
	still.forceMove(locate(5, 5, 1))
	var/nipped = FALSE
	for (var/i = 1, i <= 4, i++)
		sea_predators_tick(C)
		C.bite_next = 0
		if (moving.getBruteLoss())
			nipped = TRUE
		moving.forceMove(get_step(C, pick(SOUTH, EAST, WEST)))
	sea_predators_check(!nipped, "but leaves a diver who keeps moving alone")
	qdel(C)

	// ---- Art ----
	var/list/small = icon_states('icons/mob/sea_predators.dmi')
	var/list/large = icon_states('icons/mob/sea_predators_large.dmi')
	var/art = TRUE
	for (var/s in list("hunter_shark", "hunter_shark_dead", "bone_crab", "bone_crab_dead"))
		if (!(s in small))
			art = FALSE
	for (var/s in list("deep_ray", "deep_ray_dead", "abyssal_hunter", "abyssal_hunter_dead"))
		if (!(s in large))
			art = FALSE
	sea_predators_check(art, "every predator has its art")

	// ---- Spawning ----
	sea_life_table = sea_life_species()
	var/kinds = 0
	for (var/datum/on_demand_kind/sea/K in sea_life_table)
		if (ispath(K.path, /mob/living/simple_animal/sea/predator))
			kinds++
	sea_predators_check(kinds == 4, "the four predators join the sea's on-demand animals")
	seabed_zone_counts = list(19745, 19987, 12352, 4004)
	var/list/targets = list()
	for (var/datum/on_demand_kind/sea/SP in sea_life_table)
		targets += "[SP.name] [sea_species_target(SP)]"
	world.log << "Gaia-sized targets: [jointext(targets, ", ")]"
	var/datum/on_demand_population/sea_life/P = on_demand_population(/datum/on_demand_population/sea_life)
	var/rare_seen = 0
	var/common_seen = 0
	for (var/i = 1, i <= 200, i++)
		for (var/datum/on_demand_kind/sea/K in P.kinds_near(locate(20, 15, 1)))
			if (K.path == /mob/living/simple_animal/sea/predator/great/abyssal_hunter)
				rare_seen++
			if (K.path == /mob/living/simple_animal/sea/shoal)
				common_seen++
	sea_predators_check(common_seen == 200 && rare_seen > 0 && rare_seen < 60, "rare kinds are only tried now and then ([rare_seen]/200)")

/proc/sea_predators_run()
	try
		sea_predators_checks()
	catch(var/exception/e)
		sea_predators_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sea_predators_failures, "runtime_error" = sea_predators_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/sea_predators_probe
		sea_predators_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		sea_predators_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		sea_predators_run()
