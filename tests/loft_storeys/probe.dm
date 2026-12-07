// Full-source probe: loft storeys prototype (loft_storeys.dm), a second
// storey on the same level. Up and down the stairs, walking the loft, walls
// and edges, who sees whom, reach between storeys, things put down up there,
// the loft going away under someone, and the real-level stairs camera ease.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/loft_storeys_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/loft_storeys_probe/New()
	map = src

/turf/floor/plating/loft_storeys_probe

/mob/living/human/loft_storeys_probe/human_subtile_authority(client/owner)
	return TRUE

var/loft_storeys_probe_checks = 0

/proc/loft_storeys_probe_assert(ok, label)
	loft_storeys_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/loft_storeys_probe_actor(tx, ty, char_name)
	var/mob/living/human/loft_storeys_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/loft_storeys_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/loft_storeys_probe
	loft_storeys_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// Stairs at 10,10 climbing north; loft floor 8..12 x 11..13, a wall at 12,12.
	var/obj/structure/loft_stairs/S = new(locate(10, 10, 1))
	S.dir = NORTH
	for (var/x = 8 to 12)
		for (var/y = 11 to 13)
			new /obj/structure/loft(locate(x, y, 1))
	new /obj/structure/loft/wall(locate(12, 12, 1))
	loft_storeys_probe_assert(world.maxz == 1, "no_level_added")
	loft_storeys_probe_assert(S.top_turf() == locate(10, 11, 1) && loft_walkable(S.top_turf()), "stairs_lead_to_the_loft")
	loft_storeys_probe_assert(!loft_walkable(locate(12, 12, 1)) && loft_at(locate(12, 12, 1)), "wall_not_walkable")
	loft_storeys_probe_assert(!loft_walkable(locate(10, 15, 1)), "no_loft_no_floor")

	var/mob/living/human/loft_storeys_probe/ann = loft_storeys_probe_actor(10, 10, "Ann")
	var/mob/living/human/loft_storeys_probe/bob = loft_storeys_probe_actor(10, 12, "Bob")
	loft_storeys_probe_assert(bob.see_invisible < 30, "ground_sight")
	var/obj/structure/loft/L = loft_at(locate(10, 12, 1))
	loft_storeys_probe_assert(L.invisibility > bob.see_invisible, "loft_hidden_from_the_room_below")

	// Up.
	loft_storeys_probe_assert(isnull(ann.loft_climb_refusal(S)), "may_climb")
	loft_storeys_probe_assert(ann.loft_climb(S), "climbed")
	loft_storeys_probe_assert(ann.loc == locate(10, 11, 1) && ann.z == 1 && ann.loft_floor, "on_the_loft_same_level")
	loft_storeys_probe_assert(ann.see_invisible >= L.invisibility, "sees_the_loft")
	loft_storeys_probe_assert(ann.invisibility <= bob.see_invisible, "seen_going_up_the_stairs")
	ann.loft_moved_at -= 10
	ann.loft_check()
	loft_storeys_probe_assert(ann.invisibility > bob.see_invisible, "hidden_from_the_room_below")
	loft_storeys_probe_assert(ann.layer > L.layer && L.layer > bob.layer, "drawn_over_the_room_below")
	loft_storeys_probe_assert(findtext(ann.loft_climb_refusal(S), "already"), "one_storey_at_a_time")
	ann.update_sight()
	loft_storeys_probe_assert(ann.see_invisible >= L.invisibility, "sight_survives_update")

	// Reach and melee between storeys: Bob stands under the loft.
	loft_storeys_probe_assert(loft_reach_blocked(ann, bob) && loft_reach_blocked(bob, ann), "no_reach_between_storeys")
	loft_storeys_probe_assert(tree_melee_blocked(ann, bob) && tree_melee_blocked(bob, ann), "no_melee_between_storeys")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, L) && loft_reach_blocked(bob, L), "loft_floor_reach")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, S) && !loft_reach_blocked(bob, S), "stairs_reachable_from_both")
	loft_storeys_probe_assert(loft_reach_blocked(ann, get_turf(bob)), "no_reaching_the_floor_below")

	// Walking the loft: across, into the wall, off the edge.
	loft_storeys_probe_assert(ann.loft_step(EAST) && ann.loc == locate(11, 11, 1) && ann.loft_floor == loft_at(ann.loc), "walk_across")
	loft_storeys_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 12, 1), "walk_north")
	loft_storeys_probe_assert(!ann.loft_step(EAST) && ann.loc == locate(11, 12, 1), "wall_blocks")
	loft_storeys_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1), "walk_north_again")
	loft_storeys_probe_assert(!ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1) && ann.loft_floor, "edge_stops")

	// Two on the loft meet; then one stands in the way.
	var/mob/living/human/loft_storeys_probe/cy = loft_storeys_probe_actor(10, 10, "Cy")
	loft_storeys_probe_assert(cy.loft_climb(S), "second_climber")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, cy) && !tree_melee_blocked(ann, cy), "same_storey_reach")
	loft_storeys_probe_assert(ann.loft_step(WEST) && ann.loft_step(SOUTH) && ann.loc == locate(10, 12, 1), "back_to_the_middle")
	loft_storeys_probe_assert(!cy.loft_step(NORTH) && cy.loc == locate(10, 11, 1), "people_block_on_the_loft")
	loft_storeys_probe_assert(bob.loc == locate(10, 12, 1) && !bob.loft_floor, "room_below_unaffected")

	// Put something down up there.
	var/obj/item/weapon/paper/P = new(ann)
	ann.put_in_active_hand(P)
	ann.drop_from_inventory(P)
	loft_storeys_probe_assert(P.loc == ann.loc && P.loft_item && is_on_loft(P), "dropped_on_the_loft")
	loft_storeys_probe_assert(P.invisibility > bob.see_invisible && loft_reach_blocked(bob, P) && !loft_reach_blocked(ann, P), "loft_item_only_upstairs")
	ann.put_in_active_hand(P)
	loft_storeys_probe_assert(!P.loft_item && !P.invisibility, "picked_up_normal_again")
	ann.drop_from_inventory(P)

	// Down the stairs from the top step.
	loft_storeys_probe_assert(cy.loft_step(SOUTH) && cy.loc == locate(10, 10, 1) && !cy.loft_floor, "down_the_stairs")
	loft_storeys_probe_assert(cy.invisibility == initial(cy.invisibility) && cy.layer < L.layer, "back_on_the_ground")
	cy.update_sight()
	loft_storeys_probe_assert(cy.see_invisible < L.invisibility, "loft_hidden_again")

	// The loft floor goes from under someone: they drop to the room below.
	qdel(loft_at(locate(10, 12, 1)))
	ann.loft_check()
	loft_storeys_probe_assert(!ann.loft_floor && ann.loc == locate(10, 12, 1) && !ann.invisibility, "falls_when_the_floor_goes")

	// A person moved off the loft some other way stops being up there.
	var/mob/living/human/loft_storeys_probe/di = loft_storeys_probe_actor(10, 10, "Di")
	loft_storeys_probe_assert(di.loft_climb(S), "third_climber")
	di.forceMove(locate(20, 20, 1))
	di.loft_check()
	loft_storeys_probe_assert(!di.loft_floor && !di.invisibility, "moved_off_quietly")

	// Stairs with no loft at the top.
	var/obj/structure/loft_stairs/nowhere = new(locate(20, 5, 1))
	nowhere.dir = NORTH
	var/mob/living/human/loft_storeys_probe/ed = loft_storeys_probe_actor(20, 5, "Ed")
	loft_storeys_probe_assert(findtext(ed.loft_climb_refusal(nowhere), "nothing") && !ed.loft_climb(nowhere), "stairs_to_nowhere")

/world/New()
	OpenPort("none")
	var/error = null
	try
		loft_storeys_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = loft_storeys_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
