// Full-source probe: hoists and trapdoors between storeys (storey_hoists.dm,
// storey_trapdoors.dm). Shear legs raise a load through open air onto a
// rooftop, refuse under a roof, lower from a storey to the ground and haul up
// from the storey below; no level choice where storeys replace the levels. A
// trapdoor laid over loft stairs shuts them, is in reach from the stairs
// under it, and has UP and DOWN sides by storey.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/storey_hoists_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_hoists_probe/New()
	map = src

/turf/floor/plating/storey_hoists_probe

/mob/living/human/storey_hoists_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_hoists_probe_checks = 0

/proc/storey_hoists_probe_assert(ok, label)
	storey_hoists_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_hoists_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_hoists_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_hoists_probe_has(list/choices, turf/T, s)
	for (var/label in choices)
		var/list/v = choices[label]
		if (islist(v) && v[1] == T && v[2] == s)
			return label
	return null

/proc/storey_hoists_probe_run()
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
	map = new /obj/map_metadata/storey_hoists_probe
	building_collapse_running = TRUE
	building_compiled_maxz = 1
	storey_hoists_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A roofed block 10-13 x 10-12 with rooftops on storey 1.
	for (var/x = 10 to 13)
		for (var/y = 10 to 12)
			new /obj/roof/wood(locate(x, y, 1))
			storey_roof_top_lay(locate(x, y, 1))
	storey_hoists_probe_assert(storey_roof_top_at(locate(10, 10, 1)), "rooftops_laid")

	// Raising an anvil from the ground onto the rooftop.
	var/obj/structure/workshop_machine/shear_legs/legs = new(locate(9, 11, 1))
	legs.anchored = TRUE
	var/obj/structure/anvil/A = new(locate(8, 11, 1))
	var/list/choices = legs.haul_choices(A)
	var/list/up = choices["Raise it onto the storey above"]
	storey_hoists_probe_assert(up && up[2] == 1 && get_dist(up[1], legs) == 1 && storey_roof_top_at(up[1]), "raise_onto_the_rooftop")
	storey_hoists_probe_assert(legs.storey_route_valid(A, locate(10, 11, 1), 1), "route_valid")
	A.persistence_set_loc(locate(10, 11, 1))
	storey_load_set(A, 1)
	storey_hoists_probe_assert(storey_of(A) == 1 && A.invisibility == storey_hide_level(1), "anvil_up_on_the_roof")
	storey_hoists_probe_assert(!legs.storey_route_valid(A, locate(10, 12, 1), 1), "already_up_there")

	// Under a roof there is no open air to raise through.
	var/obj/structure/anvil/B = new(locate(10, 10, 1))
	choices = legs.haul_choices(B)
	storey_hoists_probe_assert(!choices["Raise it onto the storey above"], "no_raise_through_a_roof")
	storey_hoists_probe_assert(!legs.storey_route_valid(B, locate(11, 11, 1), 1), "route_refused_under_roof")

	// No level above where storeys replace the upper levels.
	storey_hoists_probe_assert(legs.storey_level_allowed(2), "level_two_allowed_by_default")
	map.storeys_replace_levels = TRUE
	storey_hoists_probe_assert(!legs.storey_level_allowed(2), "level_two_retired")
	map.storeys_replace_levels = FALSE

	// Legs up on the rooftop: lower to the ground, haul up from the ground.
	var/obj/structure/workshop_machine/shear_legs/high = new(locate(13, 11, 1))
	high.anchored = TRUE
	high.storey_fitting_put(1)
	var/obj/item/weapon/hammer/hammer = new(locate(13, 12, 1))
	hammer.loft_item_put_up(1)
	choices = high.haul_choices(hammer)
	var/list/down = null
	for (var/l in choices)
		if (findtext(l, "ground"))
			down = choices[l]
	storey_hoists_probe_assert(down && down[2] == 0 && down[1] && !(locate(/obj/roof) in down[1]), "lower_to_open_ground")
	storey_hoists_probe_assert(!length(choices) || !storey_hoists_probe_has(choices, locate(9, 9, 1), 2), "no_raise_without_floor")
	var/obj/item/weapon/hammer/below = new(locate(14, 11, 1))
	var/list/loads = high.storey_loads_below()
	var/found = FALSE
	for (var/n in loads)
		if (loads[n] == below)
			found = TRUE
		storey_hoists_probe_assert(loads[n] != A, "roof_load_not_below")
	storey_hoists_probe_assert(found, "ground_load_below_the_legs")
	storey_hoists_probe_assert(high.storey_landing(1, below) && storey_of(high) == 1, "landing_on_the_roof")
	var/obj/item/weapon/hammer/indoors = new(locate(12, 11, 1))
	loads = high.storey_loads_below()
	for (var/n in loads)
		storey_hoists_probe_assert(loads[n] != indoors, "nothing_from_under_the_roof")
	storey_load_set(hammer, 0)
	storey_hoists_probe_assert(storey_of(hammer) == 0 && !hammer.loft_item, "hammer_back_on_the_ground")
	storey_load_set(A, 0)
	storey_hoists_probe_assert(!A.storey_fitting && A.invisibility == initial(A.invisibility), "anvil_back_on_the_ground")

	// A trapdoor over loft stairs.
	var/obj/structure/loft_stairs/built/S = new(locate(20, 10, 1))
	S.dir = EAST
	S.from_storey = 0
	S.storey = 1
	var/obj/structure/loft/built/F = new(locate(21, 10, 1))
	F.storey = 1
	F.hide_level = storey_hide_level(1)
	var/obj/structure/loft/built/F2 = new(locate(21, 11, 1))
	F2.storey = 1
	F2.hide_level = storey_hide_level(1)
	var/mob/living/human/storey_hoists_probe/ann = storey_hoists_probe_actor(21, 11, "Ann")
	var/mob/living/human/storey_hoists_probe/bob = storey_hoists_probe_actor(20, 10, "Bob")
	var/mob/living/human/storey_hoists_probe/carl = storey_hoists_probe_actor(20, 11, "Carl")
	storey_hoists_probe_assert(findtext(storey_trapdoor_fit_refusal(locate(20, 10, 1), bob) || "", "storey above"), "laid_from_above")
	storey_hoists_probe_assert(ann.loft_board(F2) && storey_of(ann) == 1, "ann_up")
	storey_hoists_probe_assert(isnull(storey_trapdoor_fit_refusal(locate(20, 10, 1), ann)), "ann_may_lay_it")
	storey_hoists_probe_assert(isnull(bob.loft_climb_refusal(S)), "stairs_open_before")
	var/obj/structure/simple_door/key_door/anyone/trapdoor/TD = storey_trapdoor_lay(locate(20, 10, 1), /obj/structure/simple_door/key_door/anyone/trapdoor, 1)
	storey_hoists_probe_assert(storey_trapdoor_of(S) == TD && TD.storey_fitting == 1, "trapdoor_over_the_stairs")
	storey_hoists_probe_assert(findtext(storey_trapdoor_fit_refusal(locate(20, 10, 1), ann) || "", "already"), "one_trapdoor")
	storey_hoists_probe_assert(!TD.state && findtext(bob.loft_climb_refusal(S) || "", "shut trapdoor"), "shut_stops_the_climb")
	storey_hoists_probe_assert(!storey_out_of_reach(TD, bob) && !storey_out_of_reach(bob, TD), "reached_from_the_stairs")
	storey_hoists_probe_assert(storey_out_of_reach(TD, carl), "not_from_beside_the_stairs")
	storey_hoists_probe_assert(!storey_out_of_reach(TD, ann), "reached_from_above")
	storey_hoists_probe_assert(TD.door_side_of(ann) == UP && TD.door_side_of(bob) == DOWN && !TD.door_side_of(carl), "sides_by_storey")
	storey_hoists_probe_assert(!trapdoor_stood_on(TD), "bob_under_it_not_on_it")
	TD.state = TRUE
	storey_hoists_probe_assert(isnull(bob.loft_climb_refusal(S)), "open_lets_them_climb")
	storey_hoists_probe_assert(isnull(storey_trapdoor_lid_refusal(S, FALSE)), "open_way_down")
	TD.state = FALSE
	storey_hoists_probe_assert(findtext(storey_trapdoor_lid_refusal(S, FALSE) || "", "shut"), "shut_way_down")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_hoists_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_hoists_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
