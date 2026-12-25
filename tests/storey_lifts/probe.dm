// Full-source probe: lifts through storeys (storey_lifts.dm) and crane storey
// reach (storey_hoists.dm). A lift rides a shaft left open through two loft
// storeys, brings its car floor and rider along, stops only at landings, comes
// back to the ground, raises a rooftop over its shaft and is called from a
// landing. Cranes haul up from storeys within their height and offer the
// clear landing spots nearest first.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/storey_lifts_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_lifts_probe/New()
	map = src

/turf/floor/plating/storey_lifts_probe

/mob/living/human/storey_lifts_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_lifts_probe_checks = 0

/proc/storey_lifts_probe_assert(ok, label)
	storey_lifts_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_lifts_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_lifts_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_lifts_probe_has(list/choices, turf/T, s)
	for (var/label in choices)
		var/list/v = choices[label]
		if (islist(v) && v[1] == T && v[2] == s)
			return label
	return null

/proc/storey_lifts_probe_run()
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
	map = new /obj/map_metadata/storey_lifts_probe
	building_collapse_running = TRUE
	building_compiled_maxz = 1
	storey_lifts_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// A block 10-14 x 10-12 with loft floors on storeys 1 and 2, the shaft at 12,11 left open.
	var/turf/shaft = locate(12, 11, 1)
	for (var/x = 10 to 14)
		for (var/y = 10 to 12)
			var/turf/T = locate(x, y, 1)
			if (T == shaft)
				continue
			storey_migration_piece(T, /obj/structure/loft, 1)
			storey_migration_piece(T, /obj/structure/loft, 2)
	var/obj/structure/lift_platform/P = new(shaft)
	var/list/stops = P.storey_stops()
	storey_lifts_probe_assert(stops.len == 2 && stops[1] == 1 && stops[2] == 2, "stops_at_both_landings")
	storey_lifts_probe_assert(!loft_walkable(shaft, null, 1), "open_shaft_is_an_edge")

	// Ann and a hammer ride from the ground up to storey 2.
	var/mob/living/human/storey_lifts_probe/ann = storey_lifts_probe_actor(12, 11, "Ann")
	var/obj/item/weapon/hammer/hammer = new(shaft)
	var/list/carried = P.riders()
	storey_lifts_probe_assert((ann in carried) && (hammer in carried), "riders_on_the_ground")
	storey_lifts_probe_assert(isnull(P.storey_load_refusal(carried)), "load_accepted")
	storey_lifts_probe_assert(P.storey_lift_arrive(2, carried), "rode_to_storey_two")
	var/obj/structure/loft/lift_car/car2 = P.storey_car_floor(2)
	storey_lifts_probe_assert(car2 && storey_of(P) == 2 && P.invisibility == storey_hide_level(2), "car_floor_at_two")
	storey_lifts_probe_assert(storey_of(ann) == 2 && ann.loft_floor == car2, "ann_on_storey_two")
	storey_lifts_probe_assert(storey_of(hammer) == 2, "hammer_on_storey_two")
	storey_lifts_probe_assert(!loft_walkable(shaft, null, 1), "storey_one_still_an_edge")
	storey_lifts_probe_assert(loft_walkable(locate(13, 11, 1), ann, 2), "landing_beside_the_car")
	stops = P.storey_stops()
	storey_lifts_probe_assert(stops.len == 2 && stops[1] == 0 && stops[2] == 1, "stops_from_storey_two")

	// Down to storey 1: the car floor moves, nothing is left at storey 2.
	storey_lifts_probe_assert(P.storey_lift_arrive(1, P.riders()), "rode_to_storey_one")
	storey_lifts_probe_assert(QDELETED(car2) && !P.storey_car_floor(2) && P.storey_car_floor(1), "car_floor_moved_down")
	storey_lifts_probe_assert(storey_of(ann) == 1 && storey_of(hammer) == 1 && storey_of(P) == 1, "all_on_storey_one")
	storey_lifts_probe_assert(!loft_walkable(shaft, null, 2), "storey_two_an_edge_again")

	// Called from a landing on storey 2: a hand-wound lift only rings.
	var/obj/structure/lift_call/bell = new(locate(13, 11, 1))
	bell.storey_fitting_put(2)
	storey_lifts_probe_assert(bell.find_platform() == P, "bell_finds_the_lift")
	storey_lifts_probe_assert(bell.storey_call(ann, P) && storey_of(P) == 1, "hand_wound_lift_only_rings")
	var/obj/structure/lift_call/far = new(locate(20, 20, 1))
	storey_lifts_probe_assert(!far.find_platform(), "no_lift_beside_a_far_bell")

	// How far a car is: it gets up speed, keeps it and slows down, with no jump anywhere.
	for (var/time in list(8, 21, 60, 180))
		storey_lifts_probe_assert(!lift_ride_share(0, time) && lift_ride_share(time, time) == 1, "share_ends_[time]")
		var/before = 0
		var/fastest = 0
		var/first = lift_ride_share(time / 80, time)
		for (var/k = 1 to 80)
			var/now = lift_ride_share(time * k / 80, time)
			storey_lifts_probe_assert(now > before, "share_goes_on_[time]_[k]")
			fastest = max(fastest, now - before)
			before = now
		storey_lifts_probe_assert(first < fastest / 2 && abs(lift_ride_share(time / 2, time) - 0.5) < 0.001, "share_is_gentle_[time]")
		storey_lifts_probe_assert(lift_ride_last(time) == min(time / 2, 10), "last_part_[time]")

		for (var/share in list(0.01, 0.2, 0.5, 0.8, 0.99))
			storey_lifts_probe_assert(abs(lift_ride_share(lift_ride_when(share, time), time) - share) < 0.001, "share_and_moment_[time]_[share]")

	// The ride is drawn: up to storey 2 in 60 deciseconds, with Ann, who stands 3 pixels up, and a hammer that is taken off.
	var/obj/structure/loft/lift_car/car1 = P.storey_car_floor(1)
	P.storey_glide_depart(list(P, ann), 2, 60)
	storey_lifts_probe_assert(isnull(P.storey_glide_bases) && !P.pixel_z && !ann.pixel_z && !P.storey_climb, "unwatched_ride_not_drawn")
	ann.pixel_z = 3
	var/obj/item/weapon/hammer/stepped_off = new(shaft)
	stepped_off.loft_item_put_up(1)
	P.storey_glide_start(list(P, car1, ann, ann, stepped_off), 2, 60)
	storey_lifts_probe_assert(P.storey_glide_bases.len == 4 && P.pixel_z == 10 && ann.pixel_z == 13 && car1.pixel_z == 10, "ride_drifts_the_way_it_goes")
	var/datum/storey_climb/lift/ride = lift_ride_of(ann)
	storey_lifts_probe_assert(ride && ride.stands_on() == 1 && ride.other_storey() == 2 && !ride.view_left(), "ride_begins_where_it_stands")
	var/last = 0
	var/drifted = 0
	for (var/when = 1 to 50)
		var/list/now = ride.at(when)
		storey_lifts_probe_assert(!now[1] && !now[2] && now[3] > last && now[4] > drifted && now[5] == 10, "ride_rises_[when]")
		last = now[3]
		drifted = now[4]
	storey_lifts_probe_assert(abs(last - 64 * lift_ride_share(50, 60)) < 0.01 && abs(drifted - 10) < 0.01, "ride_rises_to_where_the_car_is_moved")
	storey_lifts_probe_assert(ride.at(55)[3] == last && ride.view_left(55) == last && ride.steps_left().len == 3, "ride_waits_there")
	var/passed = 0
	for (var/step_time in ride.steps_left())
		passed += step_time
	storey_lifts_probe_assert(abs(passed - 50) < 0.01, "ride_steps_end_with_it")
	storey_lifts_probe_assert(ride.opaque() == 1, "ride_is_seen_at_the_start")
	// 49 deciseconds on, just before the car is moved.
	for (var/atom/movable/A in P.storey_glide_bases)
		A.storey_climb.started -= 49
	storey_lifts_probe_assert(ride.opaque() > 0.35 && ride.opaque() < 0.45, "ride_fades_before_it_is_moved")
	var/was_up = ride.at()[3]
	var/list/rides = list()
	for (var/atom/movable/A in list(P, ann))
		rides[A] = lift_ride_of(A)
	storey_lifts_probe_assert(P.storey_lift_arrive(2, list(ann)) && storey_of(ann) == 2, "rode_on_to_two")
	ann.invisibility = 0
	ann.storey_lift_hides()
	storey_lifts_probe_assert(ann.invisibility == storey_hide_level(2), "gone_from_below_with_the_car")
	storey_lifts_probe_assert(!ann.storey_climb, "being_put_on_a_floor_ends_the_first_part")
	P.storey_glide_settle(list(P, P.storey_car_floor(2), ann), rides, 1, 60)
	storey_lifts_probe_assert(isnull(P.storey_glide_bases) && !P.pixel_z && ann.pixel_z == 3 && !stepped_off.pixel_z, "ride_settles_where_each_stood")
	ride = lift_ride_of(ann)
	storey_lifts_probe_assert(ride && ride.stands_on() == 2 && ride.other_storey() == 1 && abs(ride.at()[3] + 64 - was_up) < 0.01, "ride_goes_on_from_where_it_was")
	storey_lifts_probe_assert(ride.time == 10 && !ride.at(10)[3] && !ride.at(10)[4] && ride.at()[4] == -8 && !ride.opaque(), "ride_ends_on_the_new_storey")
	storey_lifts_probe_assert(ride.at(3)[3] > ride.at()[3], "ride_rises_to_its_end")
	var/datum/storey_climb/lift/car_ride = lift_ride_of(P.storey_car_floor(2))
	storey_lifts_probe_assert(car_ride && car_ride.at()[3] == -64, "a_part_not_in_the_ride_starts_from_the_storey_it_left")
	var/datum/storey_climb/lift/left = lift_ride_of(stepped_off)
	storey_lifts_probe_assert(left && abs(left.at()[3] - was_up) < 0.01 && left.time == 5 && !left.at(5)[3] && isnull(left.other_storey()), "what_is_left_behind_comes_back")

	// It gives up on its way down, and a passenger gets off.
	storey_lifts_probe_assert(P.storey_lift_arrive(1, list(ann)), "back_to_one")
	ann.storey_climb = null
	P.storey_climb = null
	P.storey_glide_start(list(P, ann), 0, 21)
	for (var/atom/movable/A in list(P, ann))
		A.storey_climb.started -= 5
	was_up = lift_ride_of(P).at()[3]
	storey_lifts_probe_assert(was_up < 0 && P.pixel_z == -10, "ride_goes_down")
	ann.forceMove(locate(13, 11, 1))
	ride = lift_ride_of(ann)
	storey_lifts_probe_assert(ride && ride.time == 3 && ride.at()[3] == was_up && !ride.at(3)[3] && ann.pixel_z == 3 && !(ann in P.storey_glide_bases), "whoever_steps_off_is_let_down")
	ann.straight_slide = list(-32, 0, world.time, 4)
	storey_lifts_probe_assert(ride.at()[1] == -32 && ride.at(2)[1] == -16 && !ride.at(4)[1] && ride.steps_left().len == 2, "and_drawn_in_their_step")
	ann.straight_slide = null
	P.storey_glide_back()
	storey_lifts_probe_assert(!P.pixel_z && isnull(P.storey_glide_bases) && lift_ride_of(P).at()[3] == was_up && !lift_ride_of(P).at(5)[3], "stopped_ride_eases_back")
	P.storey_climb = null
	P.storey_glide_settle(list(P), list(), 0, 21)
	storey_lifts_probe_assert(!P.pixel_z && !P.storey_climb, "settle_without_a_ride_does_nothing")
	storey_lifts_probe_assert(!P.in_motion(), "at_rest")
	P.storey_rests_at = world.time + 5
	storey_lifts_probe_assert(P.in_motion() && !P.storey_travel(ann, 2) && storey_of(P) == 1, "no_new_ride_until_it_rests")
	P.storey_rests_at = 0
	ann.pixel_z = 0
	ann.storey_climb = null

	// A long ride: whoever is on it is shown each storey they pass, and drawn over its floor once they are past it.
	ride = lift_ride_leave(ann, 0, 3, 90, 80, 10)
	var/list/seen = list()
	var/shown = 0
	for (var/when = 0 to 80)
		ride.started = world.time - when
		var/up = ride.at()[3]
		var/now = ride.seen_from()
		storey_lifts_probe_assert(now == min(3, round((up + 10) / 64)) && now >= shown, "shown_the_storey_they_pass_[when]")
		shown = now
		seen |= now
		if (abs(up - 64) > 2 && abs(up - 128) > 2)
			storey_lifts_probe_assert(abs(ride.order_storey(when) - round(up / 64) * TILT_LEVEL) < 0.0001, "drawn_over_the_floors_it_is_past_[when]")
	storey_lifts_probe_assert(seen.len == 3, "shown_every_storey_on_the_way_up")
	ride.started = world.time
	storey_lifts_probe_assert(ride.steps_left(TRUE).len == ride.steps_left().len + 2, "its_pictures_end_on_their_own_layers")
	ride = lift_ride_leave(ann, 3, 0, 90, 80, -10)
	ride.started = world.time
	storey_lifts_probe_assert(ride.seen_from() == 3, "still_shown_where_they_are")
	seen = list()
	for (var/when = 0 to 80)
		ride.started = world.time - when
		seen |= ride.seen_from()
		storey_lifts_probe_assert(!ride.order_storey(when), "order_on_the_way_down_[when]")
	storey_lifts_probe_assert(seen.len == 4 && seen[1] == 3 && seen[4] == 0, "shown_every_storey_on_the_way_down")
	ann.storey_climb = null
	qdel(stepped_off)
	ann.loft_leave(null, "moved")
	ann.forceMove(shaft)
	storey_lifts_probe_assert(ann.loft_board(P.storey_car_floor(1)) && storey_of(ann) == 1, "ann_back_aboard")

	// Back to the ground.
	storey_lifts_probe_assert(P.storey_lift_arrive(0, P.riders()), "rode_to_the_ground")
	storey_lifts_probe_assert(!P.storey_car_floor(1) && !ann.loft_floor && storey_of(ann) == 0 && storey_of(hammer) == 0 && !P.storey_fitting, "back_on_the_ground")

	// A floor over the shaft is its top; a dense thing in the way blocks it.
	var/obj/structure/loft/lid = storey_migration_piece(shaft, /obj/structure/loft, 2)
	stops = P.storey_stops()
	storey_lifts_probe_assert(stops.len == 1 && stops[1] == 1, "floor_over_the_shaft_is_its_top")
	qdel(lid)
	var/obj/structure/closet/crate/box = new(shaft)
	box.density = TRUE
	box.storey_fitting_put(1)
	stops = P.storey_stops()
	storey_lifts_probe_assert(!stops.len, "something_solid_up_the_shaft")
	qdel(box)

	// Animals and seated people don't ride between storeys.
	var/mob/living/simple_animal/pigeon/kit = new(shaft)
	storey_lifts_probe_assert(findtext(P.storey_load_refusal(P.riders()) || "", "won't ride"), "animals_stay_down")
	qdel(kit)

	// Taken down up in its shaft, the car floor goes and its rider falls.
	storey_lifts_probe_assert(P.storey_lift_arrive(2, P.riders()), "up_again")
	var/obj/structure/loft/lift_car/car = P.storey_car_floor(2)
	qdel(P)
	storey_lifts_probe_assert(QDELETED(car) && !ann.loft_floor && storey_of(ann) == 0, "car_floor_goes_with_the_lift")

	// Where storeys replace the levels, a rooftop over the shaft goes up to the rooftops beside it.
	map.storeys_replace_levels = TRUE
	for (var/x = 10 to 14)
		for (var/y = 10 to 12)
			var/turf/T = locate(x, y, 1)
			new /obj/roof/wood(T)
			storey_roof_top_lay(T)
	storey_lifts_probe_assert(storey_roof_top_at(shaft).storey == 1 && storey_roof_top_at(locate(13, 11, 1)).storey == 3, "rooftops_laid")
	var/obj/structure/lift_platform/iron/Q = new(shaft)
	stops = Q.storey_stops()
	storey_lifts_probe_assert(storey_roof_top_at(shaft).storey == 3, "shaft_rooftop_raised")
	storey_lifts_probe_assert(stops.len == 2 && stops[1] == 1 && stops[2] == 2, "roofed_shaft_stops")
	storey_lifts_probe_assert(!(locate(/obj/structure/lift_platform) in locate(12, 11, 2)) && !Q.shaft_levels().Find(2), "no_retired_level_stop")
	map.storeys_replace_levels = FALSE

	// Cranes: storey height by kind, hauling up from storeys below within it.
	var/obj/structure/workshop_machine/shear_legs/legs = new(locate(20, 10, 1))
	var/obj/structure/workshop_machine/shear_legs/crane/wheel = new(locate(21, 10, 1))
	var/obj/structure/workshop_machine/shear_legs/crane/steam/tower/tower = new(locate(22, 10, 1))
	storey_lifts_probe_assert(legs.storey_levels == 1 && wheel.storey_levels == 2 && tower.storey_levels == 6, "storey_heights")
	tower.mast_sections = 9
	tower.after_load()
	storey_lifts_probe_assert(tower.mast_sections == 4 && tower.storey_levels == 10, "mast_sections_capped")
	for (var/obj/structure/workshop_machine/shear_legs/S in list(legs, wheel))
		S.anchored = TRUE
		S.storey_fitting_put(2)
	var/obj/item/weapon/hammer/ground_load = new(locate(21, 12, 1))
	var/found_wheel = FALSE
	var/list/loads = wheel.storey_loads_below()
	for (var/n in loads)
		if (loads[n] == ground_load)
			found_wheel = TRUE
	storey_lifts_probe_assert(found_wheel, "two_storey_crane_hauls_from_the_ground")
	loads = legs.storey_loads_below()
	for (var/n in loads)
		storey_lifts_probe_assert(loads[n] != ground_load, "shear_legs_reach_one_storey")
	var/list/spots = wheel.storey_landing_spots(0, ground_load, 2)
	storey_lifts_probe_assert(spots.len > 1 && spots.len <= 24 && get_dist(spots[spots[1]], wheel) <= get_dist(spots[spots[spots.len]], wheel), "spots_nearest_first")
	storey_lifts_probe_assert(storey_hoist_spot_label(locate(23, 8, 1), locate(21, 10, 1)) == "2 south, 2 east", "spot_label")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_lifts_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_lifts_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
