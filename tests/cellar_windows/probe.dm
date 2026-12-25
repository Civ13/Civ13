// Full-source probe: cellar windows (storey_cellar_windows.dm): build rules,
// the window well on the ground outside, and the ground seen through the
// window from the cellar, cut short by walls up on the ground.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/cellar_windows_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/cellar_windows_probe/New()
	map = src

/turf/floor/plating/cellar_windows_probe
	is_diggable = TRUE

/mob/living/human/cellar_windows_probe/human_subtile_authority(client/owner)
	return TRUE

var/cellar_windows_probe_checks = 0

/proc/cellar_windows_probe_assert(ok, label)
	cellar_windows_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/cellar_windows_probe_actor(tx, ty, char_name)
	var/mob/living/human/cellar_windows_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/cellar_windows_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/cellar_windows_probe
	cellar_windows_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	// A cellar two tiles long under (10..11, 10), steps down from (9, 10).
	var/turf/A = locate(9, 10, 1)
	var/turf/B = locate(10, 10, 1)
	var/turf/C = locate(11, 10, 1)
	storey_cellar_steps_make(A, EAST, 0)
	storey_cellar_lay(C, -1)
	var/obj/structure/loft_stairs/cellar/S1 = locate() in A
	var/mob/living/human/cellar_windows_probe/ann = cellar_windows_probe_actor(9, 10, "Ann")
	ann.dir = EAST
	cellar_windows_probe_assert(ann.loft_climb(S1) && ann.loft_floor == loft_at(B, -1), "ann_down_in_the_cellar")
	cellar_windows_probe_assert(ann.loft_step(EAST) && ann.loc == C, "ann_at_the_far_end")

	// Building rules.
	var/mob/living/human/cellar_windows_probe/bob = cellar_windows_probe_actor(15, 15, "Bob")
	bob.dir = NORTH
	cellar_windows_probe_assert(findtext(tile_build_refusal(get_turf(bob), /obj/structure/cellar_window, bob), "dig one first"), "not_on_the_ground")
	ann.dir = WEST
	cellar_windows_probe_assert(findtext(tile_build_refusal(C, /obj/structure/cellar_window, ann), "not more of the cellar"), "not_into_the_cellar")
	ann.dir = NORTH
	cellar_windows_probe_assert(isnull(tile_build_refusal(C, /obj/structure/cellar_window, ann)), "north_wall_may_have_one")
	cellar_windows_probe_assert(isnull(storey_build_refusal(ann, /obj/structure/cellar_window)), "fitting_of_the_cellar")

	// Before the window: the ground outside is earth to her.
	var/list/hidden = ann.loft_walls_hidden_turfs(7, 7)
	var/turf/out1 = locate(11, 11, 1)
	var/turf/out3 = locate(11, 13, 1)
	var/turf/out3_side = locate(13, 13, 1)
	cellar_windows_probe_assert((out1 in hidden) && (out3 in hidden), "earth_before_the_window")

	// Built as the stack does it: facing the builder's way, a fitting of the cellar.
	var/obj/structure/cellar_window/W = new(C)
	W.set_dir(ann.dir)
	storey_fitting_settle(W, ann)
	cellar_windows_probe_assert(W.storey_fitting == -1 && W.invisibility == storey_hide_level(-1), "window_in_the_cellar")
	cellar_windows_probe_assert(W.well && W.well.loc == out1 && W.well.dir == SOUTH && !W.well.invisibility, "well_on_the_ground_outside")
	cellar_windows_probe_assert(findtext(tile_build_refusal(C, /obj/structure/cellar_window, ann), "already"), "one_window_per_wall")
	cellar_windows_probe_assert(W in cellar_windows, "window_listed")

	// Through it, the ground outside: a wedge widening away from the well.
	hidden = ann.loft_walls_hidden_turfs(7, 7)
	cellar_windows_probe_assert(!(out1 in hidden) && !(out3 in hidden) && !(out3_side in hidden), "ground_seen_through_it")
	var/turf/wide = locate(13, 11, 1)
	var/turf/along = locate(12, 10, 1)
	var/turf/behind = locate(11, 9, 1)
	cellar_windows_probe_assert((wide in hidden) && (along in hidden), "outside_the_wedge_still_earth")
	cellar_windows_probe_assert((behind in hidden), "behind_her_still_earth")

	// From the other end of the cellar too.
	ann.dir = WEST
	cellar_windows_probe_assert(ann.loft_step(WEST) && ann.loc == B, "ann_back_along")
	hidden = ann.loft_walls_hidden_turfs(7, 7)
	cellar_windows_probe_assert(!(out3 in hidden), "seen_from_across_the_cellar")

	// A wall up on the ground cuts the view short; the wall itself is seen.
	var/turf/wall_at = locate(11, 12, 1)
	wall_at.opacity = TRUE
	hidden = ann.loft_walls_hidden_turfs(7, 7)
	cellar_windows_probe_assert(!(wall_at in hidden) && (out3 in hidden), "wall_outside_blocks_the_view")
	wall_at.opacity = FALSE

	// Deeper cellars don't reach the ground.
	var/obj/structure/loft/cellar/deep = storey_cellar_lay(locate(20, 20, 1), -2)
	var/mob/living/human/cellar_windows_probe/carl = cellar_windows_probe_actor(20, 20, "Carl")
	carl.loft_board(deep)
	carl.dir = NORTH
	cellar_windows_probe_assert(findtext(tile_build_refusal(get_turf(carl), /obj/structure/cellar_window, carl), "one storey down"), "only_from_storey_minus_one")

	// Taken down: the well goes and the earth closes in again.
	var/obj/effect/cellar_window_well/old_well = W.well
	qdel(W)
	cellar_windows_probe_assert(QDELETED(old_well) && !(W in cellar_windows), "well_goes_with_it")
	hidden = ann.loft_walls_hidden_turfs(7, 7)
	cellar_windows_probe_assert((out1 in hidden) && (out3 in hidden), "earth_again")

/world/New()
	OpenPort("none")
	spawn(1)
		var/error = null
		try
			cellar_windows_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = cellar_windows_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
		del(world)
