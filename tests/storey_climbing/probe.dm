// Full-source probe: how climbs between storeys are drawn (storey_climbing.dm, hand_climbs.dm). The world has no client, so a climb
// somebody would see is made here by hand, and the ones the game starts are over at once.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 25
	turf = /turf/floor/plating/storey_climbing_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_climbing_probe/New()
	map = src

/turf/floor/plating/storey_climbing_probe

/mob/living/human/storey_climbing_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_climbing_probe_checks = 0

/proc/storey_climbing_probe_assert(ok, label)
	storey_climbing_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_climbing_probe_timers()
	set waitfor = FALSE
	while (TRUE)
		sleep(world.tick_lag)
		timer_subsystem().fire(FALSE)

/// Checks that the way of climb C runs on in time, never jumps up or down by more than most pixels a tick, and ends where the body is.
/proc/storey_climbing_probe_way(datum/storey_climb/C, label, most)
	var/before = -1
	for (var/list/point as anything in C.path)
		storey_climbing_probe_assert(point[1] > before, "[label]_moments_in_order")
		before = point[1]
	var/list/first = C.path[1]
	var/list/last = C.path[C.path.len]
	storey_climbing_probe_assert(first[1] == 0 && last[1] <= C.time + 0.01, "[label]_within_its_time")
	storey_climbing_probe_assert(!last[2] && !last[3] && !last[4], "[label]_ends_where_the_body_is")
	var/gone = world.time - C.started
	var/list/was = C.at(-gone)
	for (var/t = world.tick_lag, t <= C.time, t += world.tick_lag)
		var/list/now = C.at(t - gone)
		storey_climbing_probe_assert(abs(now[3] - was[3]) <= most, "[label]_rises_evenly")
		was = now

/// Checks that climb C fades the body out before it turns and in after that.
/proc/storey_climbing_probe_fade(datum/storey_climb/C, label)
	var/list/keys = C.fade_keys()
	var/list/first = keys[1]
	var/list/last = keys[keys.len]
	storey_climbing_probe_assert(first[2] == 1 && last[2] == 1 && !last[3], "[label]_seen_at_both_ends")
	var/unseen = FALSE
	var/before = 0
	for (var/list/key as anything in keys)
		storey_climbing_probe_assert(key[1] >= before, "[label]_fade_in_order")
		before = key[1]
		if (!key[2] && abs(key[1] - C.turn) < 0.01)
			unseen = TRUE
	storey_climbing_probe_assert(unseen && last[1] <= C.time + 0.01, "[label]_unseen_as_it_turns")

/proc/storey_climbing_probe_run()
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
	populate_material_list()
	map = new /obj/map_metadata/storey_climbing_probe
	map.storeys_replace_levels = TRUE
	storey_climbing_probe_timers()

	// A house of brick walls round a floor, with a roof over all of it, and stairs up to that from the south.
	for (var/turf/T in block(locate(8, 11, 1), locate(12, 14, 1)))
		if (T.x == 8 || T.x == 12 || T.y == 11 || T.y == 14)
			new /obj/covers/brick_wall(T)
		else
			new /obj/covers/wood(T)
		new /obj/structure/loft/built(T)
	var/obj/structure/loft_stairs/S = new(locate(9, 10, 1))
	S.set_dir(NORTH)
	var/turf/foot = locate(11, 10, 1)
	var/turf/roof = locate(11, 11, 1)
	var/mob/living/human/storey_climbing_probe/ann = new(foot)
	ann.canmove = TRUE
	ann.stat = CONSCIOUS
	ann.lastarea = get_area(ann)
	ann.name = "Ann"
	ann.real_name = "Ann"

	// Nobody sees it: up the wall and down again, over at once.
	storey_climbing_probe_assert(!storey_climb_watched(foot) && !ann.hand_climb(NORTH, TRUE, 30), "no_climb_is_drawn_for_nobody")
	storey_climbing_probe_assert(ann.storey_wall_climb(NORTH), "up_the_wall")
	storey_climbing_probe_assert(ann.loc == roof && ann.loft_floor && storey_of(ann) == 1, "on_the_roof")
	storey_climbing_probe_assert(!ann.storey_climb_now() && !ann.storey_climb_due && ann.layer == LOFT_WALKER_LAYER, "no_climb_drawn")
	sleep(LOFT_STAIRS_GLIDE + 1)
	storey_climbing_probe_assert(ann.invisibility == storey_hide_level(1), "out_of_sight_from_below")
	storey_climbing_probe_assert(storey_edge_descent_destination(ann, SOUTH) == foot, "a_way_down_over_the_edge")
	var/list/why = list()
	storey_climbing_probe_assert(!storey_edge_descent_destination(ann, NORTH, why) && why.len && why[1], "no_way_down_where_the_roof_goes_on")
	storey_climbing_probe_assert(ann.climb_down_any_edge(), "down_over_the_edge")
	storey_climbing_probe_assert(ann.loc == foot && ann.storey_wall_climb(NORTH), "up_again")
	ann.a_intent = I_HELP
	storey_climbing_probe_assert(!ann.grab_climb_down_edge(foot), "a_plain_click_on_the_ground_below_does_nothing")
	ann.a_intent = I_GRAB
	storey_climbing_probe_assert(!ann.grab_climb_down_edge(locate(12, 11, 1)) && ann.loft_floor, "nor_a_grab_at_more_roof")
	storey_climbing_probe_assert(loft_reach_refused(ann, foot), "a_grab_at_the_open_air_climbs_down")
	storey_climbing_probe_assert(ann.loc == foot && !ann.loft_floor && ann.layer != LOFT_WALKER_LAYER && !ann.invisibility, "on_the_ground_at_once")

	// Stairs and a ladder on a wall.
	for (var/up in list(TRUE, FALSE))
		var/datum/storey_climb/C = new(S, up ? S.loc : S.top_turf(), up ? S.top_turf() : S.loc, up)
		C.begin(0, up ? -32 : 32)
		var/label = "stairs_[up ? "up" : "down"]"
		storey_climbing_probe_assert(C.time == STOREY_STAIRS_TIME && C.from_storey == !up && C.to_storey == !!up, "[label]_its_storeys")
		storey_climbing_probe_way(C, label, TILT_STOREY / C.time)
		storey_climbing_probe_fade(C, label)
		// It goes on from the end of the last step.
		var/turn = C.turn
		C.lead(0, up ? -8 : 8, 1)
		storey_climbing_probe_assert(abs(C.turn - turn - 1) < 0.01, "[label]_waits_for_the_step")
		storey_climbing_probe_way(C, "[label]_after_a_step", TILT_STOREY / C.time)
		// The steps a picture is run through end with the way, and none of them goes back in time.
		var/total = 0
		for (var/step in C.steps_left(TRUE))
			storey_climbing_probe_assert(step > 0, "[label]_steps_in_order")
			total += step
		storey_climbing_probe_assert(abs(total - C.time) <= world.tick_lag + 0.01, "[label]_steps_to_the_end")
		storey_climbing_probe_assert(C.order_storey(0) == (up ? -TILT_LEVEL : TILT_LEVEL) && !C.order_storey(C.time), "[label]_ordered_by_the_storey_it_is_on")
	var/list/steps = free_view_steps(list(4.45, 2.45, 3.5, 2.45, 0))
	storey_climbing_probe_assert(steps.len == 3 && abs(steps[1] - 2.45) < 0.01 && abs(steps[2] - 1.05) < 0.01 && abs(steps[3] - 0.95) < 0.01, "moments_put_in_order")

	// What is pulled along goes the same way, also straight up a ladder on its own tile.
	var/turf/top = S.top_turf()
	var/datum/storey_climb/pulls = new(S, S.loc, top, TRUE)
	pulls.begin(0, -32)
	var/obj/structure/closet/crate/load = new(top)
	pulls.bring(load, S.loc, 0)
	storey_climbing_probe_assert(load.storey_climb_now() && load.storey_climb != pulls && !load.pixel_x && !load.pixel_y && load.alpha == 255, "a_load_comes_along")
	storey_climbing_probe_way(load.storey_climb, "load", TILT_STOREY / pulls.time)
	load.storey_climb = null
	pulls.bring(load, top, 0)
	storey_climbing_probe_assert(load.storey_climb_now(), "a_load_goes_straight_up")
	load.storey_climb = null
	pulls.from_storey = pulls.to_storey
	pulls.bring(load, top, 0)
	storey_climbing_probe_assert(!load.storey_climb, "a_load_that_stays_does_not")
	qdel(load)

	// By hand, up over the edge and down from it: the second part goes on where the first got to.
	for (var/up in list(TRUE, FALSE))
		var/label = "by_hand_[up ? "up" : "down"]"
		var/datum/storey_climb/by_hand/C = new
		C.direction = up ? NORTH : SOUTH
		C.height = TILT_STOREY
		C.stairs_first = up
		C.start = up ? foot : roof
		C.from_storey = up ? 0 : 1
		C.to_storey = C.from_storey
		C.wait(30)
		storey_climbing_probe_assert(length(C.fade_keys()) && C.fade_keys()[1][2] == 1, "[label]_seen_while_they_wait")
		var/list/end = C.at(30)
		storey_climbing_probe_assert(up ? end[3] > 0 && end[3] < TILT_STOREY && end[2] > 0 : end[3] < 0 && end[3] > -TILT_STOREY && end[2] < 0, "[label]_part_of_the_way")
		// Someone who gives up goes back to where they stand.
		sleep(10)
		var/datum/storey_climb/by_hand/back = C.way_back(TRUE)
		var/list/now = C.at()
		var/list/from = back.at()
		storey_climbing_probe_assert(abs(now[2] - from[2]) < 0.01 && abs(now[3] - from[3]) < 0.01, "[label]_back_from_where_they_got_to")
		storey_climbing_probe_way(back, "[label]_back", TILT_STOREY)
		C.started = world.time - 30
		now = C.at()
		var/datum/storey_climb/by_hand/D = C.next_part(up)
		D.begin(0, up ? -32 : 32)
		from = D.at()
		// Seen from the tile and the storey it now is on.
		storey_climbing_probe_assert(abs(from[2] - (now[2] + (up ? -32 : 32))) < 0.01 && abs(from[3] - (now[3] - (up ? TILT_STOREY : -TILT_STOREY))) < 0.01, "[label]_goes_on_from_there")
		storey_climbing_probe_way(D, "[label]_on", TILT_STOREY / 4)
		storey_climbing_probe_fade(D, "[label]_on")

	// The body keeps the look of the storey it left until it turns, and is on the other one from the start.
	var/datum/storey_climb/by_hand/first = new
	first.direction = NORTH
	first.height = TILT_STOREY
	first.stairs_first = TRUE
	first.start = foot
	first.wait(30)
	first.started = world.time - 30
	ann.storey_climb = first
	storey_climbing_probe_assert(ann.loft_board(loft_at(roof, 1), null, first.next_part(1)), "boards_in_a_climb")
	storey_climbing_probe_assert(storey_of(ann) == 1 && ann.storey_climb_now() && ann.storey_climb_due && !ann.invisibility, "still_looks_like_the_ground")
	var/datum/storey_climb/C = ann.storey_climb
	sleep(C.turn + 1)
	storey_climbing_probe_assert(!ann.storey_climb_due && ann.layer == LOFT_WALKER_LAYER && ann.invisibility == storey_hide_level(1), "looks_like_the_roof_after_the_turn")
	sleep(C.time - C.turn + 1)
	storey_climbing_probe_assert(!ann.storey_climb_now() && !ann.storey_climb_left(), "the_climb_is_over")

	// Asking to climb again while at it leaves the climb in hand alone.
	storey_climbing_probe_assert(ann.climb_down_any_edge() && ann.loc == foot, "down_once_more")
	first = new
	ann.storey_climb = first
	ann.may_do_after = FALSE
	storey_climbing_probe_assert(!ann.storey_wall_climb(NORTH) && ann.storey_climb == first && ann.loc == foot, "one_climb_at_a_time")
	ann.may_do_after = TRUE
	ann.storey_climb = null

	// Whoever stands on a vehicle is ordered with others up there.
	storey_climbing_probe_assert(creature_depth_band(VEHICLE_DECK_LAYER) == VEHICLE_DECK_LAYER && creature_depth_band(LOFT_WALKER_LAYER) == LOFT_WALKER_LAYER && creature_depth_band(MOB_LAYER) == MOB_LAYER, "three_heights_of_people")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_climbing_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	world.log << "[storey_climbing_probe_checks] checks"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	del(world)
