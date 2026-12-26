// Full-source probe: what each viewer sees of the other storeys
// (storey_sight_filter.dm), things on other storeys never stopping a
// free-moving walker, and building down in a cellar.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_sight_filter_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_sight_filter_probe/New()
	map = src

/turf/floor/plating/storey_sight_filter_probe
	is_diggable = TRUE

/mob/living/human/storey_sight_filter_probe/human_subtile_authority(client/owner)
	return TRUE

/obj/structure/storey_sight_filter_probe_crate
	name = "probe crate"
	density = TRUE
	anchored = TRUE

var/storey_sight_filter_probe_checks = 0

/proc/storey_sight_filter_probe_assert(ok, label)
	storey_sight_filter_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_sight_filter_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_sight_filter_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_sight_filter_probe_run()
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
	map = new /obj/map_metadata/storey_sight_filter_probe
	storey_sight_filter_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	var/turf/A = locate(10, 10, 1)
	var/turf/B = locate(11, 10, 1)
	var/turf/C = locate(12, 10, 1)

	// A cellar east of A, with a crate on the ground over it and a chest down in it.
	var/obj/structure/loft_stairs/cellar/steps = storey_cellar_steps_make(A, EAST, 0)
	var/obj/structure/loft/cellar/cellar = loft_at(B, -1)
	storey_cellar_lay(C, -1)
	var/obj/structure/storey_sight_filter_probe_crate/ground_crate = new(B)
	var/obj/structure/storey_sight_filter_probe_crate/cellar_crate = new(C)
	cellar_crate.storey_fitting_put(-1)
	var/obj/item/stack/material/wood/ground_wood = new(C)
	var/mob/living/human/storey_sight_filter_probe/ann = storey_sight_filter_probe_actor(10, 10, "Ann")
	ann.dir = EAST
	storey_sight_filter_probe_assert(ann.loft_climb(steps) && ann.loft_floor == cellar, "ann_down_the_steps")

	// From the cellar: the ground over it is out of sight, the cellar and its steps are not.
	var/list/hidden = storey_view_hidden(ann, B, -1, TRUE, 5, storey_hide_level(-1))
	storey_sight_filter_probe_assert(hidden[ground_crate] && hidden[ground_wood], "cellar_hides_the_ground")
	storey_sight_filter_probe_assert(!hidden[cellar_crate] && !hidden[cellar] && !hidden[steps] && !hidden[ann], "cellar_sees_itself_and_its_steps")
	// The right-click menu check (agent control context_menu): the cellar's chest is listed, the ground's wood is not.
	var/list/menu = storey_context_menu_rows(ann, C)
	var/list/shown_refs = list()
	for (var/list/row in menu["menu"])
		shown_refs += row["ref"]
	var/list/out_why = list()
	for (var/list/row in menu["left_out"])
		out_why[row["ref"]] = row["why"]
	storey_sight_filter_probe_assert(("\ref[cellar_crate]" in shown_refs) && ("\ref[C]" in shown_refs), "menu_lists_the_cellar_chest")
	storey_sight_filter_probe_assert(out_why["\ref[ground_wood]"] == "on another storey" && menu["storey"] == -1, "menu_leaves_out_the_ground_wood")
	// The agent view render leaves out the same things (agent_view.dm): from the cellar, the cellar's chest shows and the ground's crate doesn't.
	var/list/dump = agent_view_dump(ann, 3)
	var/crates = 0
	for (var/list/cell in dump["cells"])
		for (var/list/thing in cell[5])
			if (thing[4] == "[/obj/structure/storey_sight_filter_probe_crate]")
				crates++
	storey_sight_filter_probe_assert(crates == 1, "agent_view_leaves_out_other_storeys")

	// A loft over D, and a crate on the ground under it and beside it.
	var/turf/D = locate(20, 20, 1)
	var/turf/E = locate(22, 20, 1)
	var/obj/structure/loft/loft = new(D)
	var/obj/structure/storey_sight_filter_probe_crate/under_loft = new(D)
	var/obj/structure/storey_sight_filter_probe_crate/past_edge = new(E)
	var/obj/item/stack/material/wood/loft_wood = new(D)
	loft_wood.loft_item_put_up(1)
	hidden = storey_view_hidden(null, D, 1, FALSE, 5, storey_hide_level(1))
	storey_sight_filter_probe_assert(hidden[under_loft] && !hidden[past_edge], "loft_hides_only_the_ground_under_its_floor")
	storey_sight_filter_probe_assert(!hidden[loft] && !hidden[loft_wood], "loft_sees_itself")
	storey_sight_filter_probe_assert(hidden[cellar_crate] || get_dist(D, C) > 5, "loft_far_from_cellar")
	// From storey 2: a storey-1 roof past the edge of their floor shows, with what is on it; the ground under it doesn't.
	var/turf/F = locate(26, 24, 1)
	var/turf/G = locate(27, 24, 1)
	var/obj/structure/loft/high = new(F)
	high.storey = 2
	high.hide_level = storey_hide_level(2)
	high.invisibility = high.hide_level
	var/obj/structure/loft/low = new(G)
	var/obj/item/stack/material/wood/roof_wood = new(G)
	roof_wood.loft_item_put_up(1)
	var/obj/structure/storey_sight_filter_probe_crate/under_roof = new(G)
	hidden = storey_view_hidden(null, F, 2, FALSE, 3, storey_hide_level(2))
	storey_sight_filter_probe_assert(!hidden[low] && !hidden[roof_wood] && !hidden[high], "storey_two_sees_the_lower_roof")
	storey_sight_filter_probe_assert(hidden[under_roof], "storey_two_doesnt_see_under_the_lower_roof")
	// A truss hung out over the edge of storey 1 shows from the ground under it too; the one on its floor doesn't.
	var/obj/structure/concert/truss/hung = new(G)
	hung.pixel_y = 12
	hung.storey_fitting_put(1)
	var/obj/structure/concert/truss/inside = new(G)
	inside.storey_fitting_put(1)
	storey_sight_filter_probe_assert(!hung.invisibility && inside.invisibility == storey_hide_level(1), "only_the_hung_truss_is_drawn_for_the_ground")
	hidden = storey_view_hidden(null, F, 2, FALSE, 3, storey_hide_level(2))
	storey_sight_filter_probe_assert(!hidden[hung] && !hidden[inside], "storey_two_sees_both_trusses")
	hidden = storey_view_hidden(null, G, 0, FALSE, 3, 60)
	storey_sight_filter_probe_assert(!hidden[hung] && hidden[inside], "ground_sees_the_hung_truss")
	hidden = storey_view_hidden(null, G, -1, TRUE, 3, storey_hide_level(1))
	storey_sight_filter_probe_assert(hidden[hung], "cellar_does_not_see_the_hung_truss")
	hung.storey_fitting_put(2)
	storey_sight_filter_probe_assert(hung.invisibility == storey_hide_level(2), "a_floor_under_it_hides_the_truss")
	for (var/atom/movable/gone in list(hung, inside, roof_wood, under_roof, low, high))
		qdel(gone)
	// A ladder from the ground straight up through the loft floor: the loft sees a picture of it over the boards.
	var/obj/structure/loft_stairs/upper_ladder/lad = new(D)
	lad.from_storey = 0
	lad.storey = 1
	var/list/far = storey_view_far_ladders(D, 1, 5)
	storey_sight_filter_probe_assert((lad in far), "loft_shows_the_ladder_up_through_its_floor")
	storey_sight_filter_probe_assert(!length(storey_view_far_ladders(D, 0, 5)), "ground_needs_no_ladder_picture")
	storey_sight_filter_probe_assert(!(steps in storey_view_far_ladders(B, -1, 5)), "walk_down_steps_need_no_picture")

	// From the ground, and for a ghost watching the ground: every storey hidden, the ground not.
	hidden = storey_view_hidden(null, B, 0, FALSE, 15, 60)
	storey_sight_filter_probe_assert(hidden[cellar_crate] && hidden[cellar] && hidden[loft_wood] && hidden[loft], "ghost_on_the_ground_sees_no_storey")
	storey_sight_filter_probe_assert(!hidden[ground_crate] && !hidden[under_loft] && !hidden[steps], "ghost_sees_the_ground")
	var/mob/observer/ghost/watcher = new(locate(5, 5, 1))
	watcher.following = ann
	storey_sight_filter_probe_assert(watcher.ghost_watched_storey() == -1, "ghost_follows_into_the_cellar")
	watcher.following = null
	watcher.storey_view_picked = 1
	storey_sight_filter_probe_assert(watcher.ghost_watched_storey() == 1, "ghost_picks_a_storey")
	watcher.ghost_storey_step(-1)
	watcher.ghost_storey_step(-1)
	storey_sight_filter_probe_assert(watcher.ghost_watched_storey() == -1, "ghost_steps_down_storeys")
	watcher.following = ann
	watcher.ghost_storey_step(1)
	storey_sight_filter_probe_assert(!watcher.following && watcher.ghost_watched_storey() == 0, "ghost_step_lets_go_and_goes_up")
	// The up and down arrows, keys and Move verbs: a storey with floors nearby first, else a level.
	watcher.stop_following()
	watcher.forceMove(B)
	storey_sight_filter_probe_assert(watcher.ghost_updown(DOWN) && watcher.storey_view_picked == -1, "ghost_arrow_down_into_the_cellar")
	storey_sight_filter_probe_assert(!watcher.ghost_updown(DOWN) && watcher.storey_view_picked == -1 && watcher.z == 1, "ghost_arrow_down_stops_past_the_last_storey")
	storey_sight_filter_probe_assert(watcher.ghost_updown(UP) && watcher.storey_view_picked == 0, "ghost_arrow_up_to_the_ground")
	watcher.forceMove(D)
	storey_sight_filter_probe_assert(watcher.ghost_updown(UP) && watcher.storey_view_picked == 1, "ghost_arrow_up_onto_the_loft")
	storey_sight_filter_probe_assert(!watcher.ghost_updown(UP) && watcher.storey_view_picked == 1, "ghost_arrow_up_stops_with_no_floor_above")
	watcher.moveup()
	storey_sight_filter_probe_assert(watcher.storey_view_picked == 1, "ghost_move_verb_uses_the_same_flow")
	watcher.movedown()
	storey_sight_filter_probe_assert(watcher.storey_view_picked == 0, "ghost_move_verb_steps_down_a_storey")

	// No unseen walls: things on another storey never bump a walker.
	// A native pixel step (as free movement makes) into the cellar crate's tile from beside it.
	var/obj/structure/storey_sight_filter_probe_crate/slider = new(locate(12, 11, 1))
	slider.anchored = FALSE
	storey_sight_filter_probe_assert(slider.Move(locate(12, 11, 1), SOUTH, 0, -8) && slider.loc == C, "pixel_step_over_the_cellar_crate")
	// The same step toward the ground crate is refused.
	slider.forceMove(locate(11, 11, 1))
	slider.step_y = 0
	slider.Move(locate(11, 11, 1), SOUTH, 0, -8)
	storey_sight_filter_probe_assert(slider.loc != B, "pixel_step_stopped_by_the_ground_crate")
	// Nor does a rock face deep under the ground.
	var/obj/structure/rock_face/face = new(locate(20, 12, 1))
	face.storey_fitting_put(-3)
	slider.forceMove(locate(20, 13, 1))
	slider.step_y = 0
	storey_sight_filter_probe_assert(slider.Move(locate(20, 13, 1), SOUTH, 0, -8) && slider.loc == face.loc, "pixel_step_over_a_rock_face_below")

	// Building down in the cellar: items, a floor over the earth, a dividing wall.
	storey_sight_filter_probe_assert(isnull(storey_build_refusal(ann, /obj/item/weapon/material/kitchen/utensil/spoon)), "items_made_in_the_cellar")
	storey_sight_filter_probe_assert(storey_floor_finish_target(ann, /obj/covers/wood) == cellar, "floor_laid_over_the_cellar")
	storey_sight_filter_probe_assert(isnull(storey_build_refusal(ann, /obj/structure/loft/wall/built)), "cellar_wall_allowed_by_storey")
	storey_sight_filter_probe_assert(isnull(storey_land_build_refusal(B, /obj/structure/loft/wall/built, ann)), "cellar_wall_allowed_on_the_tile")
	var/obj/structure/loft/wall/built/wall = new(C)
	storey_piece_settle(wall, ann)
	storey_sight_filter_probe_assert(wall.storey == -1 && wall.invisibility == storey_hide_level(-1), "cellar_wall_on_the_cellar_storey")
	storey_sight_filter_probe_assert(!loft_walkable(C, ann, -1), "cellar_wall_stops_the_cellar_walker")
	storey_sight_filter_probe_assert(findtext(storey_build_refusal(ann, /obj/structure/wild/bush), "can't be built down here"), "plain_refusal_underground")

	storey_sight_filter_probe_camera()
	storey_sight_filter_probe_line_of_sight()
	storey_sight_filter_probe_doorway()
	storey_sight_filter_probe_remote()
	storey_sight_filter_probe_other_eyes()

// Watching through a camera shows the storey of who or what is watched, and looking up stops at the next storey.
/mob/living/human/storey_sight_filter_probe/var/atom/movable/probe_watching = null
/mob/living/human/storey_sight_filter_probe/storey_remote_eye()
	return probe_watching

/proc/storey_sight_filter_probe_remote()
	var/turf/up = locate(20, 28, 1)
	var/obj/structure/loft/floor = new(up)
	var/mob/living/human/storey_sight_filter_probe/desk = storey_sight_filter_probe_actor(5, 28, "Desk")
	var/mob/living/human/storey_sight_filter_probe/scout = storey_sight_filter_probe_actor(20, 28, "Scout")
	var/mob/living/human/storey_sight_filter_probe/street = storey_sight_filter_probe_actor(20, 28, "Street")
	scout.loft_floor = floor
	scout.invisibility = floor.hide_level
	desk.update_sight()
	storey_sight_filter_probe_assert(desk.see_invisible < floor.hide_level && !desk.storey_sight_basis(), "ground_desk_sees_the_ground")
	desk.probe_watching = scout
	desk.update_sight()
	storey_sight_filter_probe_assert(desk.see_invisible >= floor.hide_level, "ground_desk_sees_the_storey_of_who_it_watches")
	var/list/basis = desk.storey_sight_basis()
	storey_sight_filter_probe_assert(basis && basis[1] == 1 && !basis[2], "ground_desk_filters_for_the_watched_storey")
	storey_sight_filter_probe_assert(storey_view_hidden(desk, up, basis[1], basis[2], 3, desk.see_invisible)[street], "street_under_the_watched_floor_hidden")
	// From upstairs, someone watched in the street is not under the upper floors.
	scout.probe_watching = street
	scout.update_sight()
	storey_sight_filter_probe_assert(scout.see_invisible < floor.hide_level && !scout.storey_sight_basis(), "upstairs_desk_sees_the_street_it_watches")
	scout.probe_watching = null
	scout.update_sight()
	storey_sight_filter_probe_assert(scout.see_invisible >= floor.hide_level && scout.storey_sight_basis(), "own_storey_back_after_watching")
	// What counts as watched from elsewhere.
	storey_sight_filter_probe_assert(storey_remote_eye_of(desk, scout) == scout && !storey_remote_eye_of(desk, desk) && !storey_remote_eye_of(desk, up) && !storey_remote_eye_of(desk, floor), "only_people_and_cameras_are_watched")
	var/obj/structure/security_camera/camera = new(up)
	camera.storey_fitting = 1
	storey_sight_filter_probe_assert(storey_remote_eye_of(desk, camera) == camera && storey_eye_see_level(camera) == storey_hide_level(1) && !storey_eye_earth_bound(camera), "camera_upstairs_shows_its_storey")
	// The squad camera's picture of someone upstairs: them and their floor, not the street.
	scout.color = "#010203"
	floor.color = "#040506"
	street.color = "#070809"
	var/list/shown = list()
	for (var/mutable_appearance/M in squad_camera_picture(scout))
		if (M.color)
			shown["[M.color]"] = M.invisibility
	storey_sight_filter_probe_assert(shown["#010203"] == 0 && shown["#040506"] == 0 && !("#070809" in shown), "squad_camera_shows_the_wearers_storey")
	shown = list()
	for (var/mutable_appearance/M in squad_camera_picture(street))
		if (M.color)
			shown["[M.color]"] = TRUE
	storey_sight_filter_probe_assert(("#070809" in shown) && !("#010203" in shown) && !("#040506" in shown), "squad_camera_on_the_ground_shows_the_ground")
	var/list/why = list()
	storey_sight_filter_probe_assert(!street.look_up_target(why) && why[1] == "A floor above you blocks the view.", "upper_storey_blocks_looking_up")
	why = list()
	scout.look_up_target(why)
	storey_sight_filter_probe_assert(why.len && why[1] != "A floor above you blocks the view.", "own_floor_does_not_block_looking_up")
	qdel(camera)
	// A running belt on the ground leaves whoever is on the floor over it alone.
	var/obj/item/stack/rods/rods = new(up)
	var/obj/machinery/conveyor/belt = new(up, EAST, 1)
	belt.process()
	sleep(3)
	storey_sight_filter_probe_assert(rods.loc == locate(21, 28, 1), "belt_carries_what_lies_on_it")
	storey_sight_filter_probe_assert(scout.loc == up && scout.loft_floor == floor, "belt_leaves_the_floor_above_alone")
	qdel(belt)

// A ghost seeing as the living do still sees the storey it watches, a spirit's borrowed eyes show the storey it
// watches, and a curtain or a judas hatch upstairs works without blinding the ground.
/proc/storey_sight_filter_probe_other_eyes()
	var/turf/up = locate(8, 28, 1)
	var/obj/structure/loft/floor = new(up)
	var/mob/observer/ghost/G = new(up)
	G.updateghostsight()
	storey_sight_filter_probe_assert(G.see_invisible == SEE_INVISIBLE_LIVING, "ghost_sees_as_the_living_on_the_ground")
	G.ghost_storey_step(1)
	storey_sight_filter_probe_assert(G.see_invisible == floor.hide_level, "ghost_sees_the_storey_it_steps_up_to")
	G.updateghostsight()
	storey_sight_filter_probe_assert(G.see_invisible == floor.hide_level, "ghost_still_sees_its_storey_after_a_sight_update")
	var/mob/living/human/storey_sight_filter_probe/medium = storey_sight_filter_probe_actor(6, 28, "Medium")
	medium.probe_watching = G
	medium.update_sight()
	var/list/basis = medium.storey_sight_basis()
	storey_sight_filter_probe_assert(medium.see_invisible >= floor.hide_level && basis && basis[1] == 1, "borrowed_eyes_see_the_spirits_storey")
	G.ghost_storey_step(-1)
	storey_sight_filter_probe_assert(G.see_invisible == SEE_INVISIBLE_LIVING, "ghost_sight_back_on_the_ground")
	medium.update_sight()
	storey_sight_filter_probe_assert(medium.see_invisible < floor.hide_level && !medium.storey_sight_basis(), "borrowed_eyes_back_on_the_ground")
	// A periscope watches a surface tile, from a deck of a higher level.
	medium.probe_watching = null
	medium.loft_floor = floor
	medium.update_sight()
	storey_sight_filter_probe_assert(medium.see_invisible >= floor.hide_level, "crew_sees_its_deck")
	medium.probe_watching = up
	medium.storey_remote_sight_update()
	storey_sight_filter_probe_assert(medium.see_invisible < floor.hide_level && !medium.storey_sight_basis(), "periscope_sees_the_surface")
	medium.probe_watching = null
	medium.storey_remote_sight_update()
	storey_sight_filter_probe_assert(medium.see_invisible >= floor.hide_level, "crew_sees_its_deck_again")
	// Upstairs.
	var/obj/structure/curtain/drape = new(up)
	drape.storey_fitting_put(1)
	storey_sight_filter_probe_assert(!drape.opacity && drape.icon_state == "closed", "shut_curtain_upstairs_lets_the_ground_see")
	drape.attack_hand(medium)
	storey_sight_filter_probe_assert(!drape.opacity && drape.icon_state == "open", "curtain_upstairs_opens_at_the_first_click")
	drape.attack_hand(medium)
	storey_sight_filter_probe_assert(!drape.opacity && drape.icon_state == "closed", "curtain_upstairs_shuts_without_blinding_the_ground")
	drape.storey_fitting_put(0)
	drape.attack_hand(medium)
	storey_sight_filter_probe_assert(!drape.opacity && drape.icon_state == "open", "curtain_on_the_ground_opens")
	drape.attack_hand(medium)
	storey_sight_filter_probe_assert(drape.opacity && drape.icon_state == "closed", "curtain_on_the_ground_shuts")
	qdel(drape)
	var/obj/structure/simple_door/key_door/anyone/wood/door = new(up)
	door.storey_fitting_put(1)
	door.set_judas_open(TRUE)
	door.set_judas_open(FALSE)
	storey_sight_filter_probe_assert(!door.opacity, "judas_hatch_upstairs_never_blinds_the_ground")
	qdel(door)

// A viewer's line of sight without a client (nobody is connected here).
/datum/los_context/storey_sight_filter_probe/New(mob/M)
	owner = null
	body = M

/datum/los_context/storey_sight_filter_probe/policy_key(tile_anchored = FALSE)
	return "[revision]|probe"

/datum/los_context/storey_sight_filter_probe/viewport_radii()
	return list(7, 7)

// What the ground's walls and shut doors hide from someone upstairs, over them.
/proc/storey_sight_filter_probe_line_of_sight()
	for (var/tx = 20 to 26)
		new /obj/structure/loft(locate(tx, 25, 1))
	var/mob/living/human/storey_sight_filter_probe/ann = storey_sight_filter_probe_actor(20, 25, "Ann")
	var/mob/living/human/storey_sight_filter_probe/bea = storey_sight_filter_probe_actor(25, 25, "Bea")
	var/mob/living/human/storey_sight_filter_probe/cal = storey_sight_filter_probe_actor(26, 25, "Cal")
	ann.loft_floor = loft_at(locate(20, 25, 1), 1)
	bea.loft_floor = loft_at(locate(25, 25, 1), 1)
	var/obj/structure/partition = new /obj/structure/curtain(locate(23, 25, 1))
	partition.set_opacity(TRUE)
	var/datum/los_context/storey_sight_filter_probe/C = new(ann)
	var/list/across = list(bea, get_turf(cal))
	var/datum/los_snapshot/S = C.capture(TRUE)
	storey_sight_filter_probe_assert(S.see_over, "BYOND's own view is not lifted past a shut curtain on the ground")
	for (var/atom/A in across)
		storey_sight_filter_probe_assert(C.decision_snapshot(A, S, "visual") != LOS_DENY, "a shut curtain on the ground hides [A] from upstairs")
	partition.forceMove(ann.loc)
	S = C.capture(TRUE)
	for (var/atom/A in across)
		storey_sight_filter_probe_assert(C.decision_snapshot(A, S, "visual") != LOS_DENY, "a shut curtain under their feet hides [A] from upstairs")
	// On the ground the same curtain still hides what is behind it.
	partition.forceMove(locate(23, 25, 1))
	ann.loft_floor = null
	S = C.capture(TRUE)
	storey_sight_filter_probe_assert(!S.see_over, "the ground's own view is lifted past a shut curtain")
	storey_sight_filter_probe_assert(C.decision_snapshot(cal, S, "visual") == LOS_DENY, "a shut curtain no longer hides the ground behind it")
	// Out past the edge of the floor it stands in the way again.
	ann.loft_floor = loft_at(locate(20, 25, 1), 1)
	qdel(loft_at(locate(23, 25, 1), 1))
	S = C.capture(TRUE)
	storey_sight_filter_probe_assert(C.decision_snapshot(cal, S, "visual") == LOS_DENY, "a curtain that no floor covers no longer hides what is behind it")
	qdel(partition)

// An open door in a wall that is seen from the side stays in sight, as it was while shut.
/proc/storey_sight_filter_probe_doorway()
	var/list/made = list()
	for (var/tx = 4 to 16)
		if (tx == 7)
			continue
		var/obj/structure/curtain/wall = new(locate(tx, 6, 1))
		wall.set_opacity(TRUE)
		made += wall
	var/turf/way = locate(7, 6, 1)
	var/obj/structure/simple_door/key_door/anyone/wood/door = new(way)
	var/mob/living/human/storey_sight_filter_probe/eve = storey_sight_filter_probe_actor(10, 3, "Eve")
	var/mob/living/human/storey_sight_filter_probe/fay = storey_sight_filter_probe_actor(7, 6, "Fay")
	var/datum/los_context/storey_sight_filter_probe/C = new(eve)
	var/datum/los_snapshot/S = C.capture(TRUE)
	storey_sight_filter_probe_assert(C.decision_snapshot(door, S, "visual") != LOS_DENY, "a shut door is not seen along its wall")
	storey_sight_filter_probe_assert(C.decision_snapshot(way, S, "visual") == LOS_DENY, "the ground under a shut door is seen")
	door.density = FALSE
	door.set_opacity(FALSE)
	S = C.capture(TRUE)
	storey_sight_filter_probe_assert(C.decision_snapshot(fay, S, "visual") == LOS_DENY, "someone in a doorway is seen along its wall")
	storey_sight_filter_probe_assert(C.decision_snapshot(way, S, "visual") != LOS_DENY, "an open doorway is black along its wall")
	storey_sight_filter_probe_assert(C.decision_snapshot(door, S, "visual") != LOS_DENY, "an open door is not seen along its wall")
	storey_sight_filter_probe_assert(C.decision_snapshot(fay, S, "visual") == LOS_DENY, "an open door in sight shows who stands in it")
	storey_sight_filter_probe_assert(C.decision_snapshot(locate(7, 7, 1), S, "visual") == LOS_DENY, "the room behind an open door is seen along its wall")
	for (var/atom/movable/A in made + list(door, eve, fay))
		qdel(A)

// How far storeys are hidden, what a login forgets, and steps up on a loft (sweep of 2026-12-21).
/proc/storey_sight_filter_probe_camera()
	// The hidden box reaches past the screen as far as a scope looks.
	var/list/still = loft_sight_half("15x15")
	var/list/scoped = loft_sight_half("15x15", 8 * world.icon_size, -40)
	storey_sight_filter_probe_assert(still[1] == 8 && still[2] == 8, "hidden_box_covers_the_screen")
	storey_sight_filter_probe_assert(scoped[1] == 16 && scoped[2] == 10, "hidden_box_reaches_as_far_as_a_scope")

	// A loft of 5 by 2 tiles, with a wall two tiles east of Dot.
	for (var/tx = 3 to 7)
		for (var/ty = 25 to 26)
			new /obj/structure/loft(locate(tx, ty, 1))
	var/turf/start = locate(3, 25, 1)
	var/mob/living/human/storey_sight_filter_probe/dot = storey_sight_filter_probe_actor(3, 25, "Dot")
	dot.loft_floor = loft_at(start, 1)
	dot.m_intent = "walk"
	var/obj/structure/loft/wall/wall = new(locate(5, 25, 1))
	var/turf/far = locate(14, 25, 1)
	storey_sight_filter_probe_assert(!(far in dot.loft_walls_hidden_turfs(still[1], still[2])) && (far in dot.loft_walls_hidden_turfs(scoped[1], scoped[2])), "scope_does_not_see_through_the_loft_wall")

	// A login emptied the client's images: the body forgets all it had sent.
	dot.loft_wall_blanks = list()
	dot.loft_wall_blanks[far] = image(null, far)
	dot.loft_wall_key = "stale"
	dot.loft_under_blanks = list()
	dot.loft_under_blanks[wall] = image(null, wall)
	dot.loft_under_key = "stale"
	dot.storey_ladder_images = list()
	dot.rock_dark_images = list()
	dot.rock_dark_images[far] = image(null, far)
	dot.rock_dark_key = "stale"
	dot.dug_water_images = list()
	dot.dug_water_key = "stale"
	dot.below_deck_blinds = list()
	dot.roofs_client = "stale"
	dot.login_images_lost()
	storey_sight_filter_probe_assert(!dot.loft_wall_blanks && !dot.loft_wall_key && !dot.loft_under_blanks && !dot.loft_under_key && !dot.storey_ladder_images, "login_forgets_storey_blanks")
	storey_sight_filter_probe_assert(!dot.rock_dark_images && !dot.rock_dark_key && !dot.dug_water_images && !dot.dug_water_key && !dot.below_deck_blinds && !dot.roofs_client, "login_forgets_cave_dark_water_and_roofs")

	// A step's time: longer on a diagonal, and with the body's pace and what it drags.
	var/base = dot.loft_step_delay(TRUE, NORTH)
	storey_sight_filter_probe_assert(abs(dot.loft_step_delay(TRUE, NORTHEAST) - base * ROOT2_FAST) < 0.001, "diagonal_loft_step_takes_longer")
	dot.movement_speed_multiplier = 2
	storey_sight_filter_probe_assert(abs(dot.loft_step_delay(TRUE, NORTH) - base / 2) < 0.001, "loft_step_keeps_the_bodys_pace")
	dot.movement_speed_multiplier = 1
	var/mob/living/human/storey_sight_filter_probe/load = storey_sight_filter_probe_actor(4, 26, "Load")
	dot.pulling = load
	storey_sight_filter_probe_assert(abs(dot.loft_step_delay(TRUE, NORTH) - base - 1.25) < 0.001, "dragging_slows_a_loft_step")
	dot.pulling = null
	qdel(load)

	// Two walls corner to corner shut the diagonal; one alone does not.
	var/obj/structure/loft/wall/north = new(locate(3, 26, 1))
	storey_sight_filter_probe_assert(!loft_corner_shut(start, NORTHEAST, 1), "one_wall_leaves_the_corner_open")
	var/obj/structure/loft/wall/east = new(locate(4, 25, 1))
	storey_sight_filter_probe_assert(loft_corner_shut(start, NORTHEAST, 1) && !loft_corner_shut(start, NORTHEAST, 2) && !loft_corner_shut(start, NORTH, 1), "two_walls_shut_the_corner")
	storey_sight_filter_probe_assert(!dot.loft_step(NORTHEAST) && dot.loc == start, "no_squeezing_between_two_loft_walls")
	qdel(east)
	storey_sight_filter_probe_assert(dot.loft_step(NORTHEAST) && dot.loc == locate(4, 26, 1), "past_one_wall")
	qdel(north)
	qdel(wall)

	// Strapped to a seat at the top of the stairs, a click does not take you down them.
	var/obj/structure/loft_stairs/stairs = new(locate(4, 27, 1))
	stairs.set_dir(SOUTH)
	storey_sight_filter_probe_assert(stairs.top_turf() == dot.loc, "dot_at_the_top")
	var/obj/structure/bed/chair/seat = new(dot.loc)
	dot.buckled = seat
	stairs.attack_hand(dot)
	storey_sight_filter_probe_assert(dot.loft_floor && dot.loc == seat.loc, "strapped_in_stays_up")
	dot.buckled = null
	stairs.attack_hand(dot)
	storey_sight_filter_probe_assert(!dot.loft_floor && dot.loc == stairs.loc, "free_goes_down")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_sight_filter_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_sight_filter_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
