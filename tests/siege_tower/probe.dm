// Full-source probe: multi-storey siege towers (code/modules/1713/siege/siege_tower.dm).
// Decks per storey, the ladder up its back and the ladders inside, the drop
// bridge onto a wall walk at the deck level with it, rolling with its crew,
// building it up a storey, and the old leap over a wall with no wall walk.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/siege_tower_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/siege_tower_probe/New()
	map = src

// The probe has no round ticker: the sides may cross from the start.
/obj/map_metadata/siege_tower_probe/faction1_can_cross_blocks()
	return TRUE

/turf/floor/plating/siege_tower_probe

/mob/living/human/siege_tower_probe/human_subtile_authority(client/owner)
	return TRUE

var/siege_tower_probe_checks = 0

/proc/siege_tower_probe_assert(ok, label)
	siege_tower_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/siege_tower_probe_actor(tx, ty, char_name)
	var/mob/living/human/siege_tower_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/siege_tower_probe_has_overlay(obj/O, state)
	for (var/image/I in O.overlays)
		if (I.icon_state == state)
			return TRUE
	// Overlays are stored as appearances: compare by state through a copy.
	for (var/A in O.overlays)
		var/image/copy = new
		copy.appearance = A
		if (copy.icon_state == state)
			return TRUE
	return FALSE

/proc/siege_tower_probe_run()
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
	map = new /obj/map_metadata/siege_tower_probe
	siege_tower_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A castle wall along x = 12 with a wall walk on storey 2 on top of it.
	for (var/y = 8 to 14)
		new /obj/structure/barricade(locate(12, y, 1))
		var/obj/structure/loft/walk = new
		walk.storey = 2
		walk.hide_level = storey_hide_level(2)
		walk.invisibility = walk.hide_level
		walk.forceMove(locate(12, y, 1))

	// A three-storey tower at 11,10 facing the wall.
	var/obj/structure/siege_engine/tower/T = new(locate(11, 10, 1))
	T.set_dir(EAST)
	T.siege_rotated()
	siege_tower_probe_assert(T.storeys == 3 && T.top_deck() == 2, "built_three_storeys_tall")
	siege_tower_probe_assert(length(T.decks) == 2 && T.deck_at(1) && T.deck_at(2) && !T.deck_at(3), "a_deck_on_each_storey_above_the_ground")
	var/obj/structure/loft/siege_tower_deck/D1 = T.deck_at(1)
	var/obj/structure/loft/siege_tower_deck/D2 = T.deck_at(2)
	siege_tower_probe_assert(D1.loc == T.loc && D2.loc == T.loc && D1.tower == T, "decks_on_the_towers_tile")
	siege_tower_probe_assert(D2.hide_level == storey_hide_level(2) && D2.invisibility == D2.hide_level && !D2.should_save, "decks_on_their_storeys_unsaved")
	siege_tower_probe_assert(length(T.ladders) == 1, "one_ladder_inside_for_two_decks")
	var/obj/structure/loft_stairs/upper_ladder/siege_tower/inner = T.ladders[1]
	siege_tower_probe_assert(inner.from_storey == 1 && inner.storey == 2 && inner.top_turf() == T.loc && inner.storey_fitting == 1, "inner_ladder_deck_one_to_two")
	var/obj/structure/loft_stairs/siege_tower_back/back = T.back_ladder
	siege_tower_probe_assert(back && back.loc == locate(10, 10, 1) && back.top_turf() == T.loc && back.from_storey == 0 && back.storey == 1, "ladder_up_its_back")
	siege_tower_probe_assert(T.persistence_runtime_var("decks") && T.persistence_runtime_var("back_ladder") && D1.persistence_runtime_var("tower"), "deck_links_not_saved")
	siege_tower_probe_assert(T.icon_state == "siege_tower_base" && length(T.overlays) == 3, "sprite_stacks_two_storeys_and_a_cap")
	siege_tower_probe_assert(siege_tower_probe_has_overlay(T, "siege_tower_top") && !siege_tower_probe_has_overlay(T, "siege_tower_drop"), "bridge_shown_up")
	siege_tower_probe_assert(T.wall_walk_storey() == 2 && T.wall_walk_at(2) && !T.wall_walk_at(1), "finds_the_wall_walk_on_storey_two")

	// Up the back ladder and the ladder inside.
	var/mob/living/human/siege_tower_probe/ann = siege_tower_probe_actor(10, 10, "Ann")
	siege_tower_probe_assert(ann.updown_loft_stairs(UP) == back, "up_button_finds_the_back_ladder")
	siege_tower_probe_assert(ann.loft_climb(back), "climbs_the_back_ladder")
	siege_tower_probe_assert(ann.loft_floor == D1 && ann.loc == T.loc, "on_the_first_deck")
	siege_tower_probe_assert(!ann.loft_step(EAST) && ann.loft_floor == D1, "bridge_up_no_step_off_the_first_deck")
	siege_tower_probe_assert(!ann.loft_step(NORTH) && ann.loc == T.loc, "breastwork_on_every_side")
	siege_tower_probe_assert(ann.updown_loft_stairs(UP) == inner, "up_button_finds_the_inner_ladder")
	siege_tower_probe_assert(ann.updown_loft_press(UP) && ann.loft_floor == D2, "up_to_the_second_deck")
	ann.loft_moved_at -= 10
	siege_tower_probe_assert(!ann.loft_step(EAST) && ann.loft_floor == D2, "bridge_up_no_step_onto_the_wall")

	// The bridge comes down from the deck level with the wall walk.
	var/list/at = list()
	siege_tower_probe_assert(isnull(T.bridge_refusal(ann, at)) && at[1] == 2, "bridge_goes_down_from_deck_two")
	T.set_bridge(TRUE, at[1])
	siege_tower_probe_assert(T.bridge && T.bridge_storey == 2, "bridge_down_on_storey_two")
	siege_tower_probe_assert(siege_tower_probe_has_overlay(T, "siege_tower_drop") && siege_tower_probe_has_overlay(T, "siege_tower_top_open"), "bridge_drawn_down_from_the_top")
	siege_tower_probe_assert(siege_tower_edge_rule(T.loc, locate(12, 10, 1), 2) == -1 && siege_tower_edge_rule(T.loc, locate(12, 10, 1), 1) == 1, "bridge_only_on_its_own_storey")
	siege_tower_probe_assert(ann.loft_step(EAST) && ann.loc == locate(12, 10, 1) && ann.loft_floor && ann.loft_floor.storey == 2, "across_the_bridge_onto_the_wall_walk")
	ann.loft_moved_at -= 10
	siege_tower_probe_assert(ann.loft_step(WEST) && ann.loft_floor == D2, "back_across_onto_the_deck")
	// A parapet on the wall walk's edge: the bridge lies over it.
	var/obj/structure/railing/parapet = new(locate(12, 10, 1))
	parapet.dir = WEST
	parapet.flags |= ON_BORDER
	parapet.density = TRUE
	parapet.storey_fitting_put(2)
	siege_tower_probe_assert(!storey_fitting_edge_blocks(T.loc, locate(12, 10, 1), 2), "bridge_over_the_parapet")
	T.set_bridge(FALSE)
	siege_tower_probe_assert(storey_fitting_edge_blocks(T.loc, locate(12, 10, 1), 2), "bridge_up_blocks_again")
	qdel(parapet)
	siege_tower_probe_assert(!storey_fitting_edge_blocks(locate(5, 5, 1), locate(5, 6, 1), 1), "no_tower_no_rule")

	// Rolling with the crew aboard.
	ann.updown_loft_press(DOWN)
	siege_tower_probe_assert(ann.loft_floor == D1, "down_the_inner_ladder")
	var/obj/item/stack/material/wood/dropped = new(T.loc)
	dropped.loft_item = TRUE
	dropped.invisibility = D1.hide_level
	T.set_bridge(TRUE, 2)
	siege_tower_probe_assert(T.Move(locate(11, 11, 1), NORTH), "rolls_with_its_crew")
	siege_tower_probe_assert(!T.bridge, "rolling_raises_the_bridge")
	siege_tower_probe_assert(D1.loc == T.loc && D2.loc == T.loc && inner.loc == T.loc, "decks_and_ladders_roll_along")
	siege_tower_probe_assert(ann.loc == T.loc && ann.loft_floor == D1, "crew_rolls_along_on_their_deck")
	ann.loft_check()
	siege_tower_probe_assert(ann.loft_floor == D1, "crew_stays_up_after_the_roll")
	siege_tower_probe_assert(dropped.loc == T.loc, "things_on_the_deck_roll_along")
	siege_tower_probe_assert(back.loc == get_step(T, turn(T.dir, 180)) && back.dir == T.dir, "back_ladder_follows")
	// Something on a storey in the way, or a roof.
	var/obj/structure/loft/beam = new(locate(11, 13, 1))
	siege_tower_probe_assert(T.Move(locate(11, 12, 1), NORTH), "rolls_on")
	siege_tower_probe_assert(T.tower_roll_refusal(locate(11, 13, 1)) && !T.Move(locate(11, 13, 1), NORTH) && T.loc == locate(11, 12, 1), "storey_in_the_way_stops_it")
	qdel(beam)
	T.set_dir(SOUTH)
	T.siege_rotated()
	siege_tower_probe_assert(back.loc == locate(11, 13, 1), "turning_moves_the_back_ladder")
	T.set_dir(EAST)
	T.siege_rotated()
	siege_tower_probe_assert(T.Move(locate(11, 11, 1), SOUTH) && T.Move(locate(11, 10, 1), SOUTH) && ann.loc == T.loc, "rolled_back_to_the_wall")
	// Pushing it turns it the way it rolled: face it at the wall again.
	T.set_dir(EAST)
	T.siege_rotated()

	// Down the back ladder.
	siege_tower_probe_assert(ann.updown_loft_stairs(DOWN) == back, "down_button_finds_the_back_ladder")
	ann.loft_moved_at -= 10
	siege_tower_probe_assert(ann.loft_step(WEST) && !ann.loft_floor && ann.loc == locate(10, 10, 1), "down_the_back_ladder")

	// Building it up a storey: a wall walk higher than the top deck first.
	for (var/y = 8 to 14)
		var/obj/structure/loft/high = new
		high.storey = 3
		high.hide_level = storey_hide_level(3)
		high.invisibility = high.hide_level
		high.forceMove(locate(12, y, 1))
	siege_tower_probe_assert(T.wall_walk_storey() == 3 && findtext(T.bridge_refusal(ann, list()), "higher"), "wall_walk_out_of_reach_until_built_up")
	siege_tower_probe_assert(isnull(T.storey_refusal()), "may_build_up")
	ann.loft_climb(back)
	siege_tower_probe_assert(findtext(T.storey_refusal(), "come down"), "not_with_the_crew_aboard")
	ann.loft_moved_at -= 10
	ann.loft_step(WEST)
	siege_tower_probe_assert(T.tower_raise() && T.storeys == 4 && T.deck_at(3) && length(T.ladders) == 2, "built_up_a_storey_with_a_ladder")
	var/obj/structure/loft_stairs/upper_ladder/siege_tower/inner2 = T.ladders[2]
	siege_tower_probe_assert(inner2.from_storey == 2 && inner2.storey == 3, "new_ladder_from_the_old_top")
	siege_tower_probe_assert(length(T.overlays) == 4, "sprite_one_storey_taller")
	at = list()
	siege_tower_probe_assert(isnull(T.bridge_refusal(ann, at)) && at[1] == 3, "bridge_now_from_deck_three")
	T.storeys = T.max_storeys
	siege_tower_probe_assert(findtext(T.storey_refusal(), "higher"), "no_higher_than_its_max")
	T.storeys = 4
	var/obj/item/stack/material/wood/few = new(locate(10, 10, 1))
	few.amount = 5
	siege_tower_probe_assert(!T.add_storey(few, ann) && T.storeys == 4, "needs_enough_wood")

	// Knocked down with someone aboard: they fall.
	ann.loft_climb(back)
	siege_tower_probe_assert(ann.loft_floor == T.deck_at(1), "aboard_again")
	var/obj/structure/loft/siege_tower_deck/doomed = T.deck_at(1)
	qdel(T)
	siege_tower_probe_assert(QDELETED(doomed) && QDELETED(back) && !ann.loft_floor, "tower_gone_crew_falls")

	// A plain wall with no wall walk: the old leap over it.
	var/obj/structure/barricade/W = new(locate(20, 3, 1))
	var/obj/structure/siege_engine/tower/P = new(locate(19, 3, 1))
	P.set_dir(EAST)
	P.siege_rotated()
	at = list()
	siege_tower_probe_assert(P.wall() == W && isnull(P.bridge_refusal(null, at)) && at[1] == 0, "plain_wall_bridge_drops_over_it")
	P.set_bridge(TRUE, 0)
	var/mob/living/human/siege_tower_probe/bob = siege_tower_probe_actor(18, 3, "Bob")
	siege_tower_probe_assert(P.cross(bob, TRUE) && bob.loc == locate(21, 3, 1), "leaps_down_beyond_the_wall")
	siege_tower_probe_assert(siege_tower_probe_has_overlay(P, "siege_tower_drop"), "old_bridge_drawn_from_the_top")

/world/New()
	OpenPort("none")
	var/error = null
	try
		siege_tower_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = siege_tower_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
