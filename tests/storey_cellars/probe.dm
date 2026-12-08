// Full-source probe: cellars dug under the ground (storey_cellars.dm) and the
// tunnel rules: steps down, widening, deeper storeys, sight in the earth, the
// spoil heaped on the cellar floor, tunnels only from the lowest storey, no
// cellar through a tunnel, a tunnel mouth opening in the cellar, and climbing
// a tunnel ladder into and out of a cellar.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_cellars_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_cellars_probe/New()
	map = src

/turf/floor/plating/storey_cellars_probe
	is_diggable = TRUE

/mob/living/human/storey_cellars_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_cellars_probe_checks = 0

/proc/storey_cellars_probe_assert(ok, label)
	storey_cellars_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_cellars_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_cellars_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_cellars_probe_run()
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
	map = new /obj/map_metadata/storey_cellars_probe
	storey_cellars_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	var/turf/A = locate(10, 10, 1)
	var/turf/B = locate(11, 10, 1)
	var/turf/C = locate(12, 10, 1)
	storey_cellars_probe_assert(A:is_diggable, "probe_ground_diggable")

	// Steps down from the ground.
	var/mob/living/human/storey_cellars_probe/ann = storey_cellars_probe_actor(10, 10, "Ann")
	ann.dir = EAST
	storey_cellars_probe_assert(isnull(storey_cellar_steps_refusal(ann)), "steps_may_be_dug")
	storey_cellars_probe_assert(findtext(storey_cellar_widen_refusal(ann), "steps down first"), "widen_only_from_inside")
	var/obj/structure/loft_stairs/cellar/S1 = storey_cellar_steps_make(A, EAST, 0)
	var/obj/structure/loft/cellar/C1 = loft_at(B, -1)
	storey_cellars_probe_assert(C1 && C1.storey == -1 && C1.invisibility == storey_hide_level(-1) && C1.earth_bound, "cellar_hollowed_ahead")
	storey_cellars_probe_assert(S1.from_storey == 0 && S1.storey == -1 && S1.top_turf() == B && !S1.storey_fitting, "steps_from_the_ground")
	storey_cellars_probe_assert(findtext(storey_cellar_steps_refusal(ann), "already"), "one_flight_here")
	var/n = 0
	for (var/obj/item/weapon/barrier/pile in A)
		if (!pile.loft_item)
			n++
	storey_cellars_probe_assert(n == 2, "ground_spoil_on_the_ground")
	storey_cellars_probe_assert(ann.loft_climb(S1) && ann.loft_floor == C1 && ann.loc == B, "ann_down_the_steps")
	ann.loft_hide_from_below()
	storey_cellars_probe_assert(ann.invisibility == storey_hide_level(-1) && atom_height(ann) == -3, "ann_below_ground")

	// Tunnels only from the lowest storey.
	var/mob/living/human/storey_cellars_probe/bob = storey_cellars_probe_actor(11, 11, "Bob")
	storey_cellars_probe_assert(findtext(storey_tunnel_refusal(bob, B), "cellar floor"), "no_tunnel_from_over_the_cellar")
	storey_cellars_probe_assert(isnull(storey_tunnel_refusal(ann, B)), "tunnel_from_the_cellar_floor")
	storey_cellars_probe_assert(isnull(storey_tunnel_refusal(bob, locate(11, 11, 1))), "tunnel_from_plain_ground")
	storey_cellars_probe_assert(storey_lowest_at(B) == -1 && storey_lowest_at(A) == 0, "lowest_storeys")

	// Widening, and the earth all round.
	storey_cellars_probe_assert(isnull(storey_cellar_widen_refusal(ann)), "may_widen")
	storey_cellar_lay(C, -1)
	storey_cellars_probe_assert(findtext(storey_cellar_widen_refusal(ann), "already"), "already_dug")
	storey_cellars_probe_assert(ann.loft_step(EAST) && ann.loc == C, "walk_the_cellar")
	storey_cellars_probe_assert(!ann.loft_step(NORTH) && ann.loc == C, "earth_stops_her")
	var/list/hidden = ann.loft_walls_hidden_turfs(3, 3)
	var/turf/beside = locate(12, 11, 1)
	storey_cellars_probe_assert((beside in hidden) && !(B in hidden) && !(C in hidden) && (A in hidden), "earth_hides_the_world")
	excavation_spoil(C, 1, -1)
	var/obj/item/weapon/barrier/cellar_pile = locate() in C
	storey_cellars_probe_assert(cellar_pile && cellar_pile.loft_item && storey_of(cellar_pile) == -1, "cellar_spoil_on_the_cellar_floor")
	storey_cellars_probe_assert(in_range(ann, cellar_pile) && !in_range(bob, cellar_pile), "spoil_reached_from_the_cellar")

	// A tunnel mouth dug in the cellar opens in it.
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/mouth = new(C)
	storey_tunnel_mouth_settle(mouth)
	storey_cellars_probe_assert(mouth.storey_fitting == -1 && mouth.invisibility == storey_hide_level(-1), "mouth_in_the_cellar")
	storey_cellars_probe_assert(mouth.Adjacent(ann) && !mouth.Adjacent(bob), "only_the_cellar_reaches_it")
	ann.dir = SOUTH
	storey_cellars_probe_assert(findtext(storey_cellar_steps_refusal(ann), "Fill it in"), "no_deeper_through_a_tunnel")
	storey_cellars_probe_assert(findtext(storey_cellar_dig_refusal(C, -2), "tunnel"), "no_storey_through_a_tunnel")
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/plain = new(locate(13, 10, 1))
	storey_tunnel_mouth_settle(plain)
	storey_cellars_probe_assert(!plain.storey_fitting, "plain_mouth_on_the_ground")
	ann.dir = EAST
	storey_cellars_probe_assert(findtext(storey_cellar_widen_refusal(ann), "tunnel"), "cellar_stops_at_a_tunnel")

	// Climbing the tunnel ladder: off the cellar going down, into it coming up.
	var/turf/far = locate(20, 20, 1)
	ann.forceMove(far)
	storey_ladder_arrived(ann, far)
	storey_cellars_probe_assert(!ann.loft_floor && ann.invisibility == initial(ann.invisibility), "down_the_tunnel_off_the_cellar")
	ann.forceMove(C)
	storey_ladder_arrived(ann, C)
	storey_cellars_probe_assert(ann.loft_floor == loft_at(C, -1) && ann.loc == C, "up_the_tunnel_into_the_cellar")
	var/mob/living/human/storey_cellars_probe/carl = storey_cellars_probe_actor(13, 11, "Carl")
	carl.forceMove(locate(13, 10, 1))
	storey_ladder_arrived(carl, locate(13, 10, 1))
	storey_cellars_probe_assert(!carl.loft_floor, "plain_mouth_comes_up_on_the_ground")

	// Deeper: steps from the cellar floor to a second storey down.
	ann.loft_step(WEST)
	storey_cellars_probe_assert(ann.loc == B && storey_of(ann) == -1, "ann_back_at_the_foot")
	ann.dir = SOUTH
	storey_cellars_probe_assert(isnull(storey_cellar_steps_refusal(ann)), "deeper_steps_may_be_dug")
	var/obj/structure/loft_stairs/cellar/S2 = storey_cellar_steps_make(B, SOUTH, -1)
	var/obj/structure/loft/cellar/C2 = loft_at(locate(11, 9, 1), -2)
	storey_cellars_probe_assert(C2 && C2.invisibility == storey_hide_level(-2), "second_cellar_storey")
	storey_cellars_probe_assert(S2.storey_fitting == -1 && S2.invisibility == storey_hide_level(-1), "deeper_steps_on_the_cellar_floor")
	storey_cellars_probe_assert(ann.loft_climb(S2) && ann.loft_floor == C2, "down_to_storey_minus_two")
	storey_cellars_probe_assert(ann.loft_step(NORTH) && ann.loft_floor == C1, "back_up_to_the_cellar")
	storey_cellars_probe_assert(ann.loft_step(WEST) && !ann.loft_floor && ann.loc == A, "out_up_the_steps")

	// How deep: only as far as storeys can be drawn apart.
	var/deepest = -1
	while (storey_hide_level(deepest - 1))
		deepest--
	storey_cellars_probe_assert(deepest <= -3, "many_storeys_down")
	storey_cellars_probe_assert(findtext(storey_cellar_dig_refusal(locate(5, 5, 1), deepest - 1), "deeper"), "bottom_of_the_drawable_storeys")
	storey_cellars_probe_assert(isnull(storey_cellar_dig_refusal(locate(5, 5, 1), deepest)), "deepest_drawable_may_be_dug")

	// Never from a loft, and no tunnel from up there either.
	var/obj/structure/loft/high = new(locate(6, 6, 1))
	carl.forceMove(locate(6, 6, 1))
	carl.loft_board(high)
	storey_cellars_probe_assert(findtext(storey_cellar_steps_refusal(carl), "not from up here"), "no_cellar_from_a_loft")
	storey_cellars_probe_assert(findtext(storey_tunnel_refusal(carl, locate(6, 6, 1)), "not from up here"), "no_tunnel_from_a_loft")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_cellars_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_cellars_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
