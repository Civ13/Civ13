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
	storey_lifts_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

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

	// The ride is drawn: drifting while wound, gliding in and settling back to where each stood.
	P.storey_glide_depart(list(P, ann), 1, 10)
	storey_lifts_probe_assert(isnull(P.storey_glide_bases) && !P.pixel_z && !ann.pixel_z, "unwatched_ride_not_drawn")
	ann.pixel_z = 3
	P.storey_glide_start(list(P, P.storey_car_floor(1), ann, ann), 1, 10)
	storey_lifts_probe_assert(P.storey_glide_bases.len == 3 && P.pixel_z == 10 && ann.pixel_z == 13, "ride_drifts_the_way_it_goes")
	var/obj/item/weapon/hammer/stepped_off = new(locate(13, 11, 1))
	P.storey_glide_bases[stepped_off] = 0
	stepped_off.pixel_z = 10
	P.storey_glide_settle(-1, list(P, ann))
	storey_lifts_probe_assert(isnull(P.storey_glide_bases) && !P.pixel_z && ann.pixel_z == 3 && !stepped_off.pixel_z, "ride_settles_where_each_stood")
	P.storey_glide_start(list(P), -1, 10)
	P.storey_glide_settle(0)
	storey_lifts_probe_assert(!P.pixel_z && isnull(P.storey_glide_bases), "stopped_ride_eases_back")
	P.storey_glide_settle(1, list(P))
	storey_lifts_probe_assert(!P.pixel_z, "settle_without_a_ride_does_nothing")
	ann.pixel_z = 0
	qdel(stepped_off)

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
