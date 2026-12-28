// Native probe for loose water and lava (code/modules/1713/liquids).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/loose_liquids/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 24
	maxz = 1
	turf = /turf/floor/plating/cobblestone
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/liquid_probe
	nomads = TRUE
	rock_caverns = FALSE
/obj/map_metadata/liquid_probe/New()
	return
/mob/living/human/lq_fixture/New()
	return
/mob/living/human/lq_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/lq_fixture/update_icons()
	return
/mob/living/human/lq_fixture/regenerate_icons()
	return
/mob/living/human/lq_fixture/emote()
	return
/mob/living/human/lq_fixture/apply_damage(damage = 0)
	probe_burnt += damage
/mob/living/human/lq_fixture/var/probe_burnt = 0

// Rows 1-12 are flat at 1. Rows 13-24: a mountain, 10 as far as column 7, falling one level every two columns eastward.
/datum/terrain_heights/liquid_probe/at(x, y, z)
	if (y < 13)
		return 1
	return min(10, max(1, 10 - (x - 7) / 2))

var/lq_failures = 0
var/lq_runtime_error = FALSE
var/lq_turn = 0
/proc/lq_check(condition, label)
	if (!condition)
		lq_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	lq_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/liquid_probe
		map.terrain_height_file = "probe"
		map.terrain_heights_cache = new /datum/terrain_heights/liquid_probe
		lq_checks()
	catch(var/exception/e)
		lq_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lq_failures, "runtime_error" = lq_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Runs turns as the liquids process does, without its rounds of soaking and cooling.
/proc/lq_run(turns)
	for (var/i in 1 to turns)
		lq_turn++
		for (var/obj/structure/S in liquids_active ? liquids_active.Copy() : list())
			if (QDELETED(S))
				liquid_rest(S)
			else
				S.liquid_turn(lq_turn)

/proc/lq_total(kind, storey = 0)
	. = 0
	for (var/obj/structure/loose_liquid/L in loose_liquids)
		if (L.kind == kind && L.storey_fitting == storey)
			. += L.depth

/proc/lq_depth(x, y, storey = 0)
	var/obj/structure/loose_liquid/L = liquid_at(locate(x, y, 1), storey)
	return L ? L.depth : 0

/proc/lq_clear()
	for (var/obj/structure/loose_liquid/L in loose_liquids ? loose_liquids.Copy() : list())
		qdel(L)

/obj/covers/lq_wall
	density = TRUE
	flammable = FALSE
/obj/covers/lq_wall/New()
	return
/obj/covers/lq_wall/wood
	flammable = TRUE

/proc/lq_checks()
	// ---- water on flat stone ----
	liquid_give(locate(6, 6, 1), 0, LIQUID_WATER, 7)
	liquid_give(locate(7, 6, 1), 0, LIQUID_WATER, 7)
	lq_run(30)
	lq_check(lq_total(LIQUID_WATER) == 14, "none of the water is lost or made as it spreads ([lq_total(LIQUID_WATER)])")
	lq_check(length(loose_liquids) >= 9 && lq_depth(6, 6) <= 2, "it evens out over the floor ([length(loose_liquids)] tiles, [lq_depth(6, 6)] deep)")
	lq_check(!length(liquids_active), "it comes to rest ([length(liquids_active)] still moving)")
	lq_clear()
	lq_check(!length(loose_liquids) && !length(liquids_active), "nothing is left listed once it is gone")

	// ---- a basin, walls and a gap ----
	for (var/turf/T in block(locate(4, 4, 1), locate(8, 8, 1)))
		if (T.x == 4 || T.x == 8 || T.y == 4 || T.y == 8)
			new /obj/covers/lq_wall(T)
	for (var/turf/T in block(locate(5, 5, 1), locate(7, 7, 1)))
		liquid_give(T, 0, LIQUID_WATER, 6)
	lq_run(20)
	lq_check(lq_total(LIQUID_WATER) == 54 && length(loose_liquids) == 9, "walls hold it in")
	lq_check(flood_depth_at(locate(6, 6, 1)) == 6 / LIQUID_PER_LEVEL && flood_band_at(locate(6, 6, 1)) == FLOOD_BAND_DEEP, "the depth counts for wading ([flood_depth_at(locate(6, 6, 1))])")
	lq_check(standing_water_delay(locate(6, 6, 1)) == 6 && !river_flood_depth_at(locate(6, 6, 1)), "it slows a walker, and is not taken for the river")
	lq_check(liquid_hazard_at(locate(6, 6, 1)) && !liquid_hazard_at(locate(2, 2, 1)), "nobody walks into deep water on purpose")
	qdel(locate(/obj/covers/lq_wall) in locate(8, 6, 1))
	for (var/obj/structure/loose_liquid/L in loose_liquids)
		liquid_wake(L)
	lq_run(60)
	lq_check(lq_total(LIQUID_WATER) == 54 && lq_depth(9, 6) >= 1 && lq_depth(6, 6) < 6, "a gap lets it out ([lq_depth(9, 6)] outside, [lq_depth(6, 6)] left)")
	lq_clear()
	for (var/obj/covers/lq_wall/W in block(locate(4, 4, 1), locate(8, 8, 1)))
		qdel(W)

	// ---- downhill ----
	liquid_give(locate(10, 18, 1), 0, LIQUID_WATER, 7)
	lq_run(60)
	var/lowest = 40
	for (var/obj/structure/loose_liquid/L in loose_liquids)
		lowest = min(lowest, L.x)
	lq_check(lq_total(LIQUID_WATER) == 7 && lowest >= 10 && lq_depth(10, 18) <= 1, "water runs down the slope and never up it (highest at column [lowest])")
	lq_clear()

	// ---- soil and stone ----
	var/turf/soil = locate(12, 3, 1)
	soil.ChangeTurf(/turf/floor/dirt)
	liquid_give(soil, 0, LIQUID_WATER, 1)
	var/obj/structure/loose_liquid/film = liquid_at(soil)
	lq_check(film.soaks_away(), "soil drinks it")
	for (var/i in 1 to 60)
		if (!QDELETED(film))
			film.liquid_round()
	lq_check(!liquid_at(soil) && istype(locate(12, 3, 1), /turf/floor/dirt), "and it is gone in time")

	// ---- lava ----
	liquid_give(locate(8, 18, 1), 0, LIQUID_LAVA, 7)
	liquid_give(locate(8, 18, 1), 0, LIQUID_LAVA, 7)
	lq_run(8)
	liquid_give(locate(8, 18, 1), 0, LIQUID_LAVA, 7)
	lq_run(400)
	var/lava_left = lq_total(LIQUID_LAVA)
	lq_check(lq_depth(8, 18) >= 1 && lq_depth(9, 18) >= 1 && lava_left > 7, "lava runs down and leaves a skin behind it ([lava_left] units on [length(loose_liquids)] tiles)")
	var/obj/structure/loose_liquid/hot = liquid_at(locate(8, 18, 1))
	var/obj/structure/loose_liquid/cold = liquid_at(locate(9, 18, 1))
	lq_check(hot.icon_state && hot.icon_state != "" && (hot.icon_state in icon_states(hot.icon)) && cold.run < hot.run, "it is drawn, and stiffens as it goes ([hot.icon_state], [hot.run] then [cold.run])")
	var/mob/living/human/lq_fixture/H = new(locate(8, 18, 1))
	hot.touch_things()
	lq_check(H.probe_burnt > 0, "it burns whoever stands in it ([H.probe_burnt])")
	lq_check(liquid_hazard_at(locate(8, 18, 1)) && liquid_lava_at(locate(8, 18, 1)), "and is a hazard for routes")
	H.loc = locate(1, 1, 1)
	hot.harden()
	lq_check(!liquid_at(locate(8, 18, 1)) && istype(locate(8, 18, 1), /turf/floor/plating), "over a laid floor it cools to nothing")
	var/turf/open = locate(9, 18, 1)
	open.ChangeTurf(/turf/floor/dirt)
	cold.harden()
	lq_check(istype(locate(9, 18, 1), /turf/floor/dirt/dry_lava), "on open ground it hardens to cooled lava")
	lq_clear()

	// ---- lava, wood and water ----
	liquid_give(locate(20, 6, 1), 0, LIQUID_LAVA, 5)
	var/obj/structure/loose_liquid/pool = liquid_at(locate(20, 6, 1))
	var/obj/covers/lq_wall/wood/plank = new(locate(21, 6, 1))
	var/obj/covers/lq_wall/stone = new(locate(19, 6, 1))
	for (var/i in 1 to 80)
		pool.touch_things()
	lq_check(QDELETED(plank) && !QDELETED(stone), "a wooden wall beside it burns, a stone one stands")
	qdel(stone)
	liquid_give(locate(20, 6, 1), 0, LIQUID_WATER, 3)
	lq_check(lq_depth(20, 6) == 2 && pool.kind == LIQUID_LAVA, "water hardens as much lava as it meets ([lq_depth(20, 6)] left)")
	liquid_give(locate(20, 6, 1), 0, LIQUID_WATER, 7)
	lq_check(!liquid_at(locate(20, 6, 1)), "and all of it when there is enough")
	lq_clear()

	// ---- a trench dug to a crater ----
	var/turf/crater = locate(24, 6, 1)
	crater.ChangeTurf(/turf/floor/lava/permanent)
	for (var/x in 25 to 29)
		var/turf/T = locate(x, 6, 1)
		T.ChangeTurf(/turf/floor/trench)
	lq_run(20)
	lq_check(!length(loose_liquids), "a trench that was there before stays dry")
	liquid_ground_changed(locate(25, 6, 1))
	lq_check(liquid_feed_at(locate(25, 6, 1)), "digging beside the crater lets its lava in")
	lq_run(200)
	lq_check(lq_depth(25, 6) == LIQUID_FULL && lq_depth(29, 6) == LIQUID_FULL && length(loose_liquids) == 5, "it fills the trench to the end and not the ground beside it ([lq_depth(29, 6)] deep at the end, [length(loose_liquids)] tiles)")
	crater = locate(24, 6, 1)
	crater.ChangeTurf(/turf/floor/dirt)
	liquid_wake(liquid_feed_at(locate(25, 6, 1)))
	lq_run(8)
	lq_check(!liquid_feed_at(locate(25, 6, 1)), "without the crater nothing runs in any more")
	lq_clear()

	// ---- a sluice gate in a canal ----
	var/turf/lake = locate(24, 9, 1)
	lake.ChangeTurf(/turf/floor/beach/water/deep)
	for (var/x in 25 to 28)
		var/turf/T = locate(x, 9, 1)
		T.ChangeTurf(/turf/floor/trench)
	var/obj/structure/sluice_gate/gate = new(locate(26, 9, 1))
	sleep(20)
	lq_check(is_open_water(locate(25, 9, 1)) && !is_open_water(locate(26, 9, 1)) && !is_open_water(locate(28, 9, 1)), "a shut sluice gate stops a canal")
	gate.set_open(TRUE)
	sleep(20)
	lq_check(is_open_water(locate(26, 9, 1)) && is_open_water(locate(28, 9, 1)), "opened, it lets the water run on")

	// ---- down the steps ----
	var/turf/head = locate(30, 3, 1)
	for (var/x in 31 to 34)
		storey_cellar_lay(locate(x, 3, 1), -1)
	var/obj/structure/loft_stairs/cellar/steps = new(head)
	steps.dir = EAST
	steps.from_storey = 0
	steps.storey = -1
	liquid_ways = null
	liquid_give(head, 0, LIQUID_WATER, 7)
	lq_run(30)
	lq_check(!lq_depth(30, 3) && lq_total(LIQUID_WATER, -1) == 7 && storey_of(liquid_at(locate(31, 3, 1), -1)) == -1, "water at the head of cellar steps runs down them ([lq_total(LIQUID_WATER, -1)] below)")
	lq_check(storey_water_share(locate(31, 3, 1), -1) > 0 && !flood_depth_at(locate(31, 3, 1)), "it stands in the cellar and not on the ground over it")
	var/obj/structure/loft_stairs/cellar/S = steps
	head.ChangeTurf(/turf/floor/trench/flooded)
	liquid_ground_changed(locate(30, 3, 1))
	lq_run(60)
	lq_check(!QDELETED(S) && lq_total(LIQUID_WATER, -1) == 28 && storey_water_share(locate(34, 3, 1), -1) == 1, "a canal led onto the steps fills the cellar to the ceiling ([lq_total(LIQUID_WATER, -1)])")
	head = locate(30, 3, 1)
	head.ChangeTurf(/turf/floor/dirt)
	lq_run(4)
	var/obj/structure/cellar_pump/steam/pump = new(locate(32, 3, 1))
	pump.storey_fitting_put(-1)
	pump.fuel = 5
	pump.on = TRUE
	var/before = lq_total(LIQUID_WATER, -1)
	liquid_pumps_minute()
	lq_check(lq_total(LIQUID_WATER, -1) == before - 21 && pump.fuel == 4, "a steam pump lifts it out ([before] to [lq_total(LIQUID_WATER, -1)])")
	lq_clear()

	// ---- caverns ----
	for (var/x in 5 to 7)
		rock_storey_open(locate(x, 10, 1), -31)
		rock_flood_lay(locate(x, 10, 1), -31, "probe", 1)
	rock_storey_open(locate(8, 10, 1), -31)
	lq_run(20)
	lq_check(!length(loose_liquids) && rock_flood_share(locate(7, 10, 1), -31) == 1, "a passage opened before this keeps its water")
	for (var/obj/structure/cave_floodwater/W in rock_flood_tiles("probe"))
		W.runs_out = TRUE
	rock_storey_open(locate(9, 10, 1), -31)
	rock_storey_open(locate(8, 11, 1), -31)
	liquid_ground_changed(locate(8, 10, 1), -31)
	lq_run(80)
	var/passage_left = rock_flood_share(locate(6, 10, 1), -31) * LIQUID_FULL
	lq_check(lq_depth(8, 10, -31) >= 2 && passage_left < 5 && passage_left >= 2, "a new one runs into the gallery until both stand level ([passage_left] and [lq_depth(8, 10, -31)])")
	var/sum = passage_left * 3 + lq_total(LIQUID_WATER, -31)
	lq_check(abs(sum - 21) < 0.5, "and none of it is made on the way ([sum] of 21)")
	lq_clear()
	rock_flood_take("probe", 100000)
	var/obj/structure/cave_lava/rock = new(locate(8, 10, 1))
	rock.storey_fitting_put(-31)
	liquid_ground_changed(locate(8, 11, 1), -31)
	lq_run(80)
	lq_check(!length(loose_liquids), "an old pool of molten rock stays where it is")
	rock.molten_fill()
	liquid_ground_changed(locate(8, 11, 1), -31)
	lq_run(400)
	lq_check(lq_total(LIQUID_LAVA, -31) == 12 && !rock.molten_units && rock.density, "a new one lets a bounded amount out ([lq_total(LIQUID_LAVA, -31)])")
	lq_clear()

	// ---- an eruption ----
	for (var/turf/T in block(locate(5, 17, 1), locate(7, 19, 1)))
		T.ChangeTurf(/turf/floor/lava/permanent)
	var/list/pool_tiles = crater_pool(locate(6, 18, 1))
	lq_check(pool_tiles.len == 9 && crater_turfs().len == 9, "the crater is one pool ([pool_tiles.len])")
	for (var/y in 16 to 20)
		new /obj/covers/lq_wall(locate(4, y, 1))
	lq_check(!craters_erupt(), "craters keep still in ordinary rounds")
	map.persistence = TRUE
	lq_check(craters_erupt(), "and erupt on persistent lands")
	var/obj/structure/crater_vent/vent = crater_erupt(locate(6, 18, 1))
	lq_check(vent && vent.x == 8, "the lava comes over the lowest side of the rim ([vent ? vent.x : "none"])")
	lq_run(1500)
	var/far = 0
	var/up = 0
	for (var/obj/structure/loose_liquid/L in loose_liquids)
		far = max(far, L.x)
		if (L.x < 4)
			up++
	lq_check(QDELETED(vent), "it stops by itself")
	lq_check(lq_total(LIQUID_LAVA) > 200 && lq_total(LIQUID_LAVA) <= 400 && length(loose_liquids) <= 400, "its lava is bounded ([lq_total(LIQUID_LAVA)] units on [length(loose_liquids)] tiles)")
	lq_check(far >= 14 && !up, "it runs down the slope and not over the summit (to column [far])")
	lq_check(istype(locate(6, 18, 1), /turf/floor/lava/permanent), "the crater keeps its lava")

	// ---- what a save keeps ----
	liquid_give(locate(8, 11, 1), -31, LIQUID_LAVA, 3, 9)
	var/obj/structure/loose_liquid/kept = liquid_at(locate(8, 11, 1), -31)
	var/list/saved = kept.get_saved_vars()
	lq_check(("depth" in saved) && ("kind" in saved) && ("run" in saved) && ("storey_fitting" in saved), "a save keeps kind, depth, run and storey")
	loose_liquids -= kept
	liquid_rest(kept)
	kept.after_load()
	lq_check(loose_liquids[kept] && liquids_active[kept], "loaded, it is listed and runs on")
