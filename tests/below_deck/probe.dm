// Full-source probe: below-deck cabins (code/modules/naval/below_deck.dm), a
// loft storey (multiz/loft_storeys.dm) laid under the deck of a built hull in
// shallow water, where no real hold can be. Building rules, going below and
// back, nobody on deck sees the crew below, light from a lamp, sailing and
// turning with everything below, flooding from her bilge, and what a sea
// crossing packs. Renders the deck and the cabin when CIV13_PROBE_RENDER_DIR
// is set (tests/vehicle_decks/render.dm).
/world
	hub = ""
	visibility = 0
	maxx = 40
	maxy = 40
	maxz = 1
	fps = 20
	turf = /turf/floor/beach/water/shallowsaltwater
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/below_deck_probe/New()
	map = src

/mob/living/human/below_deck_probe/human_subtile_authority(client/owner)
	return TRUE

// Probe bodies have no organs: count the breath lost instead.
/mob/living/human/below_deck_probe/var/probe_oxy = 0
/mob/living/human/below_deck_probe/adjustOxyLoss(amount)
	probe_oxy += amount
	return TRUE

var/below_deck_probe_checks = 0

/proc/below_deck_probe_assert(ok, label)
	below_deck_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/below_deck_probe_actor(tx, ty, char_name)
	var/mob/living/human/below_deck_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/below_deck_probe_dress(mob/living/human/H)
	H.h_style = "Short Hair"
	H.equip_to_slot_or_del(new /obj/item/clothing/under/medieval(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/medieval(H), slot_shoes)
	H.update_hair(0)
	H.regenerate_icons()

// Ship planks over the water, the way a player lays them.
/proc/below_deck_probe_hull(x1, y1, x2, y2)
	for (var/x = x1 to x2)
		for (var/y = y1 to y2)
			var/obj/covers/repairedfloor/ship/C = new(locate(x, y, 1))
			C.updateturf()

/proc/below_deck_probe_count(turf/T, path)
	. = 0
	for (var/atom/movable/A in T)
		if (istype(A, path))
			.++

// The blanks a client below deck would be shown, as below_deck_sight makes them.
/proc/below_deck_probe_blinds(mob/living/human/H)
	. = list()
	var/list/offsets = below_deck_blind_offsets(H.loc, 8, 8)
	for (var/key in offsets)
		var/list/off = offsets[key]
		var/turf/T = locate(H.x + off[1], H.y + off[2], H.z)
		if (!T)
			continue
		var/image/I = image('icons/effects/effects.dmi', T, "white", 25, SOUTH)
		I.color = "#000000"
		. += I

/proc/below_deck_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.global_listen_count = list()
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	map = new /obj/map_metadata/below_deck_probe
	hull_ledger_timer_off = TRUE
	below_deck_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A 4 by 7 hull in the shallows, bow north, tiller at her stern corner.
	below_deck_probe_hull(10, 10, 13, 16)
	var/obj/structure/hull_tiller/tiller = new(locate(10, 10, 1))
	var/why = tiller.commission("Otter", NORTH)
	below_deck_probe_assert(isnull(why) && tiller.craft && tiller.craft.ledger, "hull_commissioned ([why])")
	var/datum/craft_body/built/B = tiller.craft.body
	below_deck_probe_assert(!B.lower_z(), "no_level_below_for_a_real_hold")

	// ---- Building rules ----
	var/turf/hatch_at = locate(11, 11, 1)
	below_deck_probe_assert(findtext(below_deck_build_refusal(locate(20, 20, 1), /obj/structure/loft_stairs/below_deck), "commissioned hull"), "companionway_needs_a_hull")
	below_deck_probe_assert(isnull(tile_build_refusal(hatch_at, /obj/structure/loft_stairs/below_deck)), "companionway_on_her_deck")
	below_deck_probe_assert(findtext(tile_build_refusal(locate(11, 13, 1), /obj/structure/loft/below_deck), "where a companionway leads"), "planking_needs_a_way_down")
	var/obj/structure/loft_stairs/below_deck/S = new(hatch_at)
	S.set_dir(NORTH)
	below_deck_probe_assert(findtext(tile_build_refusal(hatch_at, /obj/structure/loft_stairs/below_deck), "already a companionway"), "one_companionway_a_tile")
	below_deck_probe_assert(findtext(tile_build_refusal(hatch_at, /obj/structure/loft/below_deck), "not under the hatch"), "no_planking_under_the_hatch")
	below_deck_probe_assert(isnull(tile_build_refusal(locate(11, 12, 1), /obj/structure/loft/below_deck)), "planking_at_the_ladder_foot")
	// The cabin: x 11-12, y 12-15, laid outwards from the foot of the ladder.
	var/list/planks = list()
	for (var/y = 12 to 15)
		for (var/x = 11 to 12)
			var/turf/T = locate(x, y, 1)
			below_deck_probe_assert(isnull(tile_build_refusal(T, /obj/structure/loft/below_deck)), "planking_grows_from_planking [x],[y]")
			planks += new /obj/structure/loft/below_deck(T)
	below_deck_probe_assert(findtext(tile_build_refusal(locate(11, 12, 1), /obj/structure/loft/below_deck), "already planked"), "one_plank_a_tile")
	var/obj/structure/loft/below_deck/foot = planks[1]
	below_deck_probe_assert(foot.dark && foot.dark.loc == foot.loc && foot.dark.invisibility == storey_hide_level(-1) && !foot.ghost, "planking_has_a_dark_shade_and_no_picture_on_deck")
	below_deck_probe_assert(foot.invisibility == storey_hide_level(-1), "planking_hidden_from_the_deck")
	below_deck_probe_assert(foot.persistence_runtime_var("dark") && foot.persistence_runtime_var("ghost"), "shade_never_saved")
	below_deck_probe_assert(world.maxz == 1, "no_level_added")

	// ---- Going below ----
	var/mob/living/human/below_deck_probe/ann = below_deck_probe_actor(11, 11, "Ann")
	var/mob/living/human/below_deck_probe/bob = below_deck_probe_actor(12, 13, "Bob")
	below_deck_probe_dress(ann)
	below_deck_probe_dress(bob)
	below_deck_probe_assert(ann.loft_climb(S) && ann.loft_floor == foot && ann.loc == foot.loc, "down_the_companionway")
	below_deck_probe_assert(findtext(storey_build_refusal(ann, /obj/covers/wood), "below deck") && isnull(storey_build_refusal(bob, /obj/covers/wood)), "no_building_from_below_deck")
	below_deck_probe_assert(isnull(storey_build_refusal(ann, /obj/structure/bed)) && isnull(storey_build_refusal(ann, /obj/structure/table/wood)) && isnull(storey_build_refusal(ann, /obj/structure/closet/crate)) && storey_build_refusal(ann, /obj/structure/closet/deck_locker), "furniture_may_be_built_below_deck")
	below_deck_probe_assert(S.view && S.view.loc == S.loc && S.view.dir == S.dir && S.view.invisibility == storey_hide_level(-1), "the_hatch_seen_from_below")
	below_deck_probe_assert(!ann.loft_tread && ann.loft_label && findtext(ann.loft_label.maptext, "Below deck"), "no_figure_on_deck_and_a_below_deck_label")
	ann.loft_hide_from_below()
	below_deck_probe_assert(ann.invisibility == storey_hide_level(-1), "hidden_from_the_deck")
	below_deck_probe_assert(loft_reach_blocked(bob, ann) && loft_reach_blocked(ann, bob), "no_reach_between_deck_and_below")
	below_deck_probe_assert(!loft_reach_blocked(bob, S) && !loft_reach_blocked(ann, S), "companionway_reached_from_both")
	ann.loft_check()
	below_deck_probe_assert(ann.loft_floor && !ann.loft_tread, "check_keeps_no_figure")
	below_deck_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1), "walk_below_deck")
	below_deck_probe_assert(!ann.loft_step(WEST) && ann.loc == locate(11, 13, 1), "frames_close_in_at_the_edge")

	// ---- Light ----
	below_deck_light_around(ann)
	var/obj/structure/loft/below_deck/aft = locate() in locate(12, 15, 1)
	below_deck_probe_assert(foot.dark.alpha > 0 && aft.dark.alpha > 0, "dark_below_without_a_lamp")
	ann.dir = SOUTH
	bob.dir = SOUTH
	vd_render_block(9, 9, 14, 17, 1, "below-deck-from-the-deck")
	vd_render_block(9, 9, 14, 17, 1, "below-deck-from-below-dark", below_deck_probe_blinds(ann), storey_hide_level(-1))
	below_deck_probe_assert(ann.loft_step(SOUTH) && ann.loc == foot.loc, "back_to_the_ladder_foot")
	var/obj/item/lamp = new /obj/item/weapon/reagent_containers/glass/bucket(ann)
	lamp.light_range = 3
	below_deck_light_around(ann)
	below_deck_probe_assert(foot.dark.alpha == 0 && aft.dark.alpha > 0, "a_lamp_lights_two_tiles_round")
	// Sight: only the cabin and up through the companionway.
	var/list/blind = below_deck_blind_offsets(ann.loc, 3, 5)
	below_deck_probe_assert(!blind["0,0"] && !blind["0,-1"] && !blind["1,3"] && blind["-1,0"] && blind["2,0"] && blind["0,4"] && blind["0,-2"], "below_deck_sees_only_the_cabin_and_the_hatch")
	below_deck_probe_assert(blind.len == 7 * 11 - 8 - 1, "every_other_tile_blanked ([blind.len])")
	ann.dir = SOUTH
	vd_render_block(9, 9, 14, 17, 1, "below-deck-from-below-with-a-lamp", below_deck_probe_blinds(ann), storey_hide_level(-1))
	lamp.light_range = 0
	qdel(lamp)
	below_deck_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1), "and_on_again")
	// Something put down below stays below.
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(ann.loc)
	pail.loft_item_settle(ann)
	below_deck_probe_assert(pail.loft_item && is_on_loft(pail) && loft_reach_blocked(bob, pail), "stowed_below")

	// ---- Furniture below deck (storey_fittings.dm) ----
	var/obj/structure/bed/bunk = new(locate(12, 12, 1))
	storey_fitting_settle(bunk, ann)
	below_deck_probe_assert(bunk.storey_fitting == -1 && storey_of(bunk) == -1 && bunk.invisibility == storey_hide_level(-1), "a_bunk_built_below_is_below")
	below_deck_probe_assert(loft_reach_blocked(bob, bunk) && !loft_reach_blocked(ann, bunk), "only_the_crew_below_reach_the_bunk")
	var/obj/structure/table/wood/board = new(locate(12, 14, 1))
	board.density = TRUE
	storey_fitting_settle(board, ann)
	below_deck_probe_assert(board.density && !loft_walkable(board.loc, ann) && loft_walkable(locate(11, 14, 1), ann) && storey_apart(board, bob) && !storey_apart(board, ann), "a_table_below_stops_the_crew_below_only")
	below_deck_probe_assert(board.loc.Enter(bob), "the_deck_crew_walk_over_the_table_below")
	var/obj/item/weapon/reagent_containers/glass/bucket/mug = new(board.loc)
	mug.loft_item_settle(ann)
	below_deck_probe_assert(mug.loft_item && storey_of(mug) == -1, "put_on_the_table_below_stays_below")
	var/obj/structure/closet/crate/chest = new(locate(11, 15, 1))
	storey_fitting_settle(chest, ann)
	below_deck_probe_assert(storey_of(chest) == -1 && chest.density && chest.loc.Enter(bob), "a_chest_below_is_below")
	var/obj/item/weapon/reagent_containers/glass/bucket/deck_pail = new(chest.loc)
	var/obj/item/weapon/reagent_containers/glass/bucket/below_pail = new(chest.loc)
	below_pail.loft_item_put_up()
	chest.open()
	chest.close()
	below_deck_probe_assert(below_pail.loc == chest && deck_pail.loc == chest.loc && chest.density, "a_chest_below_takes_in_only_what_lies_below ([below_pail.loc] [deck_pail.loc] [chest.density] [chest.opened] [chest.store_items] [chest.keep_items])")
	chest.open()
	below_deck_probe_assert(below_pail.loc == chest.loc && below_pail.loft_item && storey_of(below_pail) == -1, "and_lets_it_out_below")
	chest.close()
	var/obj/structure/closet/crate/deck_chest = new(locate(13, 13, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/stray = new(deck_chest.loc)
	stray.loft_item_put_up()
	deck_chest.open()
	deck_chest.close()
	below_deck_probe_assert(stray.loc != deck_chest, "a_deck_chest_leaves_what_lies_on_another_storey")
	qdel(stray)
	board.storey_fitting_loaded()
	below_deck_probe_assert(board.density && board.invisibility == storey_hide_level(-1), "a_fitting_takes_its_look_back_on_load")
	// Any structure can be a fitting: a door below shuts the crew below in, never the deck.
	below_deck_probe_assert(!storey_build_refusal(ann, /obj/structure/simple_door) && !storey_build_refusal(ann, /obj/structure/engine/internal/diesel) && storey_build_refusal(ann, /obj/structure/vehicleparts/movement/sail) && storey_build_refusal(ann, /obj/structure/loft_stairs), "structures_but_not_masts_or_stairs_build_below")
	var/obj/structure/simple_door/hatchdoor = new(locate(12, 15, 1))
	storey_fitting_settle(hatchdoor, ann)
	hatchdoor.density = TRUE
	hatchdoor.set_opacity(TRUE)
	hatchdoor.storey_fitting_loaded()
	below_deck_probe_assert(!hatchdoor.opacity && !loft_walkable(hatchdoor.loc, ann) && hatchdoor.loc.Enter(bob), "a_shut_door_below_stops_only_the_crew_below")
	hatchdoor.density = FALSE
	below_deck_probe_assert(loft_walkable(hatchdoor.loc, ann), "open_it_lets_them_by")
	qdel(hatchdoor)
	for (var/obj/structure/loft/below_deck/F in planks)
		F.set_lit(TRUE)
	chest.open()
	vd_render_block(9, 9, 14, 17, 1, "below-deck-furniture-from-below", below_deck_probe_blinds(ann), storey_hide_level(-1))
	vd_render_block(9, 9, 14, 17, 1, "below-deck-furniture-from-the-deck")
	chest.close()

	// ---- Sailing and turning ----
	var/turf/O = B.origin()
	below_deck_probe_assert(B.move_to(O.x, O.y + 1, NORTH), "she steps north ([B.last_refusal])")
	below_deck_probe_assert(ann.loc == locate(11, 14, 1) && get_turf(ann.loft_floor) == ann.loc && pail.loc == ann.loc && foot.loc == locate(11, 13, 1) && foot.dark.loc == foot.loc && S.loc == locate(11, 12, 1), "everything_below_sails_with_her")
	below_deck_probe_assert(!below_deck_at(locate(11, 12, 1)) && below_deck_at(locate(11, 16, 1)), "no_plank_left_behind")
	ann.loft_check()
	below_deck_probe_assert(ann.loft_floor && ann.loft_floor.loc == ann.loc, "still_below_after_the_step")
	O = B.origin()
	below_deck_probe_assert(B.move_to(O.x, O.y, EAST), "she comes about ([B.last_refusal])")
	ann.loft_check()
	below_deck_probe_assert(ann.loft_floor && get_turf(ann.loft_floor) == ann.loc && pail.loc == ann.loc && foot.dark.loc == foot.loc, "turned_with_her")
	below_deck_probe_assert(S.top_turf() == foot.loc, "ladder_still_leads_below ([S.dir])")
	below_deck_probe_assert(S.view.loc == S.loc && S.view.dir == S.dir, "hatch_view_turned_with_her")
	var/plank_count = 0
	for (var/obj/structure/loft/below_deck/F in world)
		plank_count++
	below_deck_probe_assert(plank_count == 8, "eight_planks_after_the_turn ([plank_count])")

	// ---- Flooding ----
	var/datum/hull_ledger/L = tiller.craft.ledger
	L.water = L.capacity() * 0.1
	foot.storey_tick(ann)
	below_deck_probe_assert(ann.loft_floor && !isnull(ann.below_deck_warned_at), "knee_deep_warns_in_a_cabin_that_is_her_bilge")
	L.water = L.capacity() * 0.3
	var/turf/ladder = get_turf(S)
	ann.loft_check()
	below_deck_probe_assert(!ann.loft_floor && ann.loc == ladder && ann.probe_oxy >= 10 && ann.invisibility == initial(ann.invisibility), "full_drives_her_up_the_ladder")
	ann.loft_check()
	below_deck_probe_assert(findtext(ann.loft_climb_refusal(S), "full of water"), "nobody_goes_down_until_bailed")
	L.water = 0
	below_deck_probe_assert(isnull(ann.loft_climb_refusal(S)) && ann.loft_climb(S), "bailed_she_goes_down_again")

	// ---- Crossing the sea ----
	var/list/T_entries = sea_crossing_pack_tile(get_turf(pail), tiller, list("crew" = list(), "refused" = list(), "blocking" = list(), "claimed" = list(), "items" = 0, "cargo" = 0))
	var/found_d = FALSE
	var/found_j = FALSE
	for (var/list/E in T_entries)
		if (E[1] == "d")
			found_d = TRUE
		if (E[1] == "y" && E[2] == -1)
			found_j = TRUE
	below_deck_probe_assert(found_d && found_j, "crossing_packs_planking_and_stowed_things")
	var/list/chest_entries = sea_crossing_pack_tile(get_turf(chest), tiller, list("crew" = list(), "refused" = list(), "blocking" = list(), "claimed" = list(), "items" = 0, "cargo" = 0))
	var/obj/structure/closet/remade_chest = null
	for (var/list/E in chest_entries)
		if (E[1] == "k")
			remade_chest = sea_crossing_make_entry(E, locate(31, 31, 1), FALSE, FALSE)
	below_deck_probe_assert(istype(remade_chest) && remade_chest.storey_fitting == -1 && remade_chest.invisibility == storey_hide_level(-1) && remade_chest.contents.len == 1, "a_chest_below_crosses_and_stays_below")
	var/list/packed = sea_crossing_pack(tiller)
	below_deck_probe_assert(islist(packed) && sea_crossing_record_ok(packed["record"]), "crossing_record_valid ([istext(packed) ? packed : "ok"])")
	var/turf/far = locate(30, 30, 1)
	var/obj/structure/loft/below_deck/remade = null
	var/obj/item/restowed = null
	var/atom/movable/last_remade = null
	for (var/list/E in T_entries)
		if (E[1] == "d" && ispath(text2path(E[2]), /obj/structure/loft/below_deck))
			remade = sea_crossing_make_entry(E, far, FALSE, FALSE)
			last_remade = remade
		else if (E[1] == "i")
			last_remade = sea_crossing_make_entry(E, far, FALSE, FALSE)
		else if (E[1] == "y" && istype(last_remade, /obj/item))
			restowed = last_remade
			restowed.loft_item_put_up(E[2])
	below_deck_probe_assert(istype(remade) && remade.dark && istype(restowed) && restowed.loft_item && restowed.invisibility == storey_hide_level(-1), "arrival_lays_the_cabin_and_its_stowage")

	// ---- Taking it up ----
	ann.loft_leave(get_turf(S))
	var/obj/structure/loft/below_deck/gone = planks[8]
	var/obj/effect/below_deck_dark/gone_dark = gone.dark
	qdel(gone)
	below_deck_probe_assert(QDELETED(gone_dark), "shade_goes_with_its_plank")

	// ---- A hold: the storey under her deck, with deck hatches and a cargo hatch ----
	below_deck_probe_hull(2, 25, 5, 31)
	var/obj/structure/hull_tiller/tiller2 = new(locate(2, 25, 1))
	why = tiller2.commission("Heron", NORTH)
	below_deck_probe_assert(isnull(why), "second_hull_commissioned ([why])")
	var/turf/hold_hatch_at = locate(3, 27, 1)
	below_deck_probe_assert(isnull(below_deck_build_refusal(hold_hatch_at, /obj/structure/loft_stairs/below_deck/hatch)), "a_deck_hatch_goes_in_her_deck")
	var/obj/structure/loft_stairs/below_deck/hatch/drop = below_deck_hatch_fit(hold_hatch_at)
	below_deck_probe_assert(istype(drop) && drop.top_turf() == hold_hatch_at && drop.storey == -1, "a_deck_hatch_leads_straight_down")
	below_deck_probe_assert(isnull(below_deck_build_refusal(hold_hatch_at, /obj/structure/loft/below_deck/hold)), "the_hold_floor_goes_under_the_hatch")
	var/obj/structure/loft/below_deck/hold/hold_floor = below_deck_hold_lay(hold_hatch_at)
	below_deck_probe_assert(istype(hold_floor) && hold_floor.storey == -1 && hold_floor.invisibility == storey_hide_level(-1) && !hold_floor.wooden, "a_steel_hold_floor_under_her_deck")
	below_deck_probe_assert(isnull(below_deck_build_refusal(locate(4, 27, 1), /obj/structure/loft/below_deck/hold)), "the_hold_grows_from_its_floor")
	below_deck_hold_lay(locate(4, 27, 1))
	below_deck_hold_lay(locate(3, 28, 1))
	below_deck_probe_assert(isnull(below_deck_build_refusal(locate(4, 27, 1), /obj/structure/cargo_hatch)), "a_cargo_hatch_over_the_hold")
	var/obj/structure/cargo_hatch/cargo = new(locate(4, 27, 1))
	var/mob/living/human/below_deck_probe/cy = below_deck_probe_actor(4, 27, "Cy")
	var/mob/living/human/below_deck_probe/dee = below_deck_probe_actor(5, 28, "Dee")
	below_deck_probe_assert(!cy.loft_climb(cargo) && !cy.loft_floor, "a_battened_hatch_stops_her")
	cargo.attack_hand(cy)
	below_deck_probe_assert(cargo.open, "knocking_out_the_battens_opens_it")
	cargo.attack_hand(cy)
	below_deck_probe_assert(cy.loft_floor && cy.loft_floor.storey == -1 && cy.loc == cargo.loc, "down_through_the_cargo_hatch")
	cy.loft_hide_from_below()
	below_deck_probe_assert(cy.invisibility == storey_hide_level(-1) && loft_reach_blocked(dee, cy), "in_the_hold_out_of_sight_and_reach")
	below_deck_probe_assert(cy.loft_step(WEST) && cy.loc == hold_hatch_at, "across_the_hold")
	var/obj/structure/closet/crate/box = new(locate(5, 27, 1))
	below_deck_probe_assert(cargo.lower(box) && box.loc == cargo.loc && box.storey_fitting == -1 && box.invisibility == storey_hide_level(-1), "a_crate_lowered_into_the_hold")
	below_deck_probe_assert(box.loc.Enter(dee) && !loft_walkable(box.loc, cy, -1), "the_crate_below_stops_the_hold_crew_only")
	var/obj/item/weapon/reagent_containers/glass/bucket/sack = new(locate(5, 27, 1))
	below_deck_probe_assert(cargo.lower(sack) && storey_of(sack) == -1, "and_loose_things")
	drop.attack_hand(cy)
	below_deck_probe_assert(!cy.loft_floor && cy.loc == hold_hatch_at, "up_the_deck_hatch")
	// Something set up in the hold is a fitting of it.
	var/obj/structure/engine/internal/diesel/motor = new(locate(3, 28, 1))
	motor.storey_fitting_put(-1)
	below_deck_probe_assert(storey_of(motor) == -1 && motor.loc.Enter(dee) && loft_reach_blocked(dee, motor), "an_engine_in_the_hold")
	var/list/hold_entries = sea_crossing_pack_tile(motor.loc, tiller2, list("crew" = list(), "refused" = list(), "blocking" = list(), "claimed" = list(), "items" = 0, "cargo" = 0))
	var/found_engine_storey = FALSE
	var/saw_engine = FALSE
	for (var/list/E in hold_entries)
		if (E[1] == "e")
			saw_engine = TRUE
		else if (saw_engine && E[1] == "y" && E[2] == -1)
			found_engine_storey = TRUE
			break
		else
			saw_engine = FALSE
	below_deck_probe_assert(found_engine_storey, "her_crossing_keeps_the_engine_in_the_hold")
	// A bulkhead across her hold parts her compartments.
	var/turf/bulkhead_at = locate(4, 28, 1)
	below_deck_probe_assert(!hull_divides(bulkhead_at), "no_bulkhead_no_parting")
	var/obj/structure/loft/below_deck/bulkhead/hold_wall = new(bulkhead_at)
	below_deck_probe_assert(hull_divides(bulkhead_at), "a_hold_bulkhead_parts_her")
	qdel(hold_wall)
	below_deck_probe_assert(!hull_divides(bulkhead_at), "and_parts_her_no_more_once_gone")

	// ---- The bilge: her lowest storey, where her water shows first ----
	var/turf/bilge_at = locate(3, 26, 1)
	below_deck_probe_assert(findtext(tile_build_refusal(bilge_at, /obj/structure/loft/below_deck/bilge), "under a hold floor"), "bilge_boards_need_a_hold_over_them")
	below_deck_hold_lay(bilge_at)
	below_deck_probe_assert(isnull(tile_build_refusal(bilge_at, /obj/structure/loft/below_deck/bilge)), "bilge_boards_go_under_the_hold ([tile_build_refusal(bilge_at, /obj/structure/loft/below_deck/bilge)])")
	var/obj/structure/loft/below_deck/bilge/bilge = new(bilge_at)
	new /obj/structure/loft/below_deck/bilge(hold_hatch_at)
	below_deck_probe_assert(bilge.storey == -2 && bilge.invisibility == storey_hide_level(-2) && bilge.dark && bilge.dark.invisibility == storey_hide_level(-2) && below_deck_at(bilge_at) != bilge && hull_bilge_at(bilge_at) == bilge, "the_bilge_is_its_own_storey_under_the_hold")
	below_deck_probe_assert(hull_bilge_storey(bilge_at) == -2 && hull_bilge_storey(locate(4, 27, 1)) == -1 && hull_bilge_storey(locate(20, 20, 1)) == 0, "the_lowest_storey_is_her_bilge")
	var/obj/structure/loft/below_deck/bilge/deeper = new(hold_hatch_at)
	below_deck_probe_assert(deeper.storey == -3 && deeper.invisibility == storey_hide_level(-3) && hull_bilge_storey(hold_hatch_at) == -3 && hull_bilge_at(hold_hatch_at) == deeper, "bilge_boards_go_under_the_lowest_storey_as_deep_as_wanted")
	qdel(deeper)
	below_deck_probe_assert(storey_fitting_type(/obj/structure/loft_stairs/below_deck/hatch/bilge) && isnull(tile_build_refusal(bilge_at, /obj/structure/loft_stairs/below_deck/hatch/bilge)), "a_bilge_hatch_goes_in_the_hold_floor")
	var/obj/structure/loft_stairs/below_deck/hatch/bilge/bilge_hatch = new(bilge_at)
	bilge_hatch.storey_fitting_put(-1)
	below_deck_probe_assert(bilge_hatch.invisibility == storey_hide_level(-1) && bilge_hatch.view && bilge_hatch.view.invisibility == storey_hide_level(-2) && bilge_hatch.top_turf() == bilge_at, "the_hatch_is_seen_in_the_hold_and_from_the_bilge")
	drop.attack_hand(cy)
	below_deck_probe_assert(cy.loft_floor && cy.loft_floor.storey == -1 && cy.loft_step(SOUTH) && cy.loc == bilge_at, "into_the_hold_to_the_bilge_hatch")
	bilge_hatch.attack_hand(cy)
	below_deck_probe_assert(cy.loft_floor == bilge && cy.loc == bilge_at, "down_into_the_bilge")
	cy.loft_hide_from_below()
	below_deck_probe_assert(cy.invisibility == storey_hide_level(-2) && cy.loft_step(NORTH) && cy.loc == hold_hatch_at && storey_of(cy) == -2, "crawling_along_the_bilge")
	below_deck_probe_assert(cy.loft_step(SOUTH) && cy.loc == bilge_at, "and_back")
	var/datum/hull_ledger/bilge_ledger = tiller2.craft.ledger
	bilge_ledger.bays_dirty = TRUE
	bilge_ledger.water = bilge_ledger.capacity() * 0.1
	cy.below_deck_warned_at = null
	below_deck_probe_assert(!below_deck_flood_tick(cy) && !isnull(cy.below_deck_warned_at) && cy.loft_floor == bilge, "water_shows_in_the_bilge_first")
	below_deck_probe_assert(below_deck_flood_share(bilge_at, -1) == 0 && below_deck_flood_share(bilge_at, -2) > 0.3, "while_the_hold_over_it_is_still_dry ([below_deck_flood_share(bilge_at, -1)])")
	below_deck_probe_assert(below_deck_flood_share(locate(4, 27, 1), -1) > 0.3, "a_hold_with_nothing_under_it_is_her_bilge_there")
	bilge_ledger.water = bilge_ledger.capacity() * 0.3
	below_deck_probe_assert(below_deck_flood_tick(cy) && cy.loft_floor && cy.loft_floor.storey == -1 && cy.loc == bilge_at, "a_full_bilge_drives_her_crew_up_into_the_hold ([cy.loft_floor ? cy.loft_floor.storey : "none"] [cy.x],[cy.y] [below_deck_flood_share(bilge_at, -2)] [below_deck_nearest_companionway(bilge_at, null, -2)])")
	below_deck_probe_assert(!cy.loft_climb(bilge_hatch), "nobody_goes_down_into_a_full_bilge")
	bilge_ledger.water = 0
	var/obj/structure/cellar_pump/bilge_pump = new(bilge_at)
	bilge_pump.storey_fitting_put(-2)
	var/obj/structure/cellar_pump/hold_pump = new(bilge_at)
	hold_pump.storey_fitting_put(-1)
	var/obj/structure/cellar_pump/bottom_pump = new(locate(4, 27, 1))
	bottom_pump.storey_fitting_put(-1)
	below_deck_probe_assert(hull_bilge_pump_lift(bilge_pump, 8) == 10 && hull_bilge_pump_lift(hold_pump, 8) == 8 && hull_bilge_pump_lift(bottom_pump, 8) == 10, "a_pump_on_her_lowest_storey_lifts_more")
	qdel(bottom_pump)
	qdel(bilge_pump)
	qdel(hold_pump)
	below_deck_probe_assert(cy.loft_climb(bilge_hatch) && cy.loft_floor == bilge, "back_down_once_she_is_dry")
	// A hole in her bottom, patched from the bilge.
	var/obj/item/stack/material/wood/patch_wood = new(bilge_at, 5)
	below_deck_probe_assert(findtext(hull_bilge_patch_refusal(cy, patch_wood, bilge), "no hole"), "no_leak_nothing_to_patch")
	for (var/obj/covers/plank in hold_hatch_at)
		if (hull_floor_plank(plank, hold_hatch_at))
			qdel(plank)
	var/obj/structure/loft/below_deck/bilge/leaky = hull_bilge_at(hold_hatch_at)
	var/holes_before = bilge_ledger.holes
	below_deck_probe_assert(bilge_ledger.hole_at(hold_hatch_at) && holes_before >= 1, "her_bottom_holed_over_the_bilge ([holes_before])")
	below_deck_probe_assert(findtext(hull_bilge_patch_refusal(cy, patch_wood, leaky), "hammer"), "a_leak_beside_her_in_the_bilge_needs_only_a_hammer ([hull_bilge_patch_refusal(cy, patch_wood, leaky)])")
	below_deck_probe_assert(findtext(hull_bilge_patch_refusal(dee, patch_wood, leaky), "in the bilge"), "not_from_her_deck")
	below_deck_probe_assert(istype(hull_patch_lay(tiller2.craft, patch_wood, hold_hatch_at), /obj/covers/repairedfloor/ship/patch) && bilge_ledger.holes == holes_before - 1, "the_leak_patched")
	// The bilge and its hatch cross with her.
	var/list/bilge_entries = sea_crossing_pack_tile(bilge_at, tiller2, list("crew" = list(), "refused" = list(), "blocking" = list(), "claimed" = list(), "items" = 0, "cargo" = 0))
	var/packed_bilge = FALSE
	var/packed_bilge_hatch = FALSE
	for (var/list/E in bilge_entries)
		if (E[1] == "d" && text2path(E[2]) == /obj/structure/loft/below_deck/bilge)
			packed_bilge = TRUE
		if (E[1] == "d" && text2path(E[2]) == /obj/structure/loft_stairs/below_deck/hatch/bilge)
			packed_bilge_hatch = TRUE
	below_deck_probe_assert(packed_bilge && packed_bilge_hatch, "her_crossing_packs_the_bilge_and_its_hatch")
	bilge_hatch.attack_hand(cy)
	below_deck_probe_assert(cy.loft_floor && cy.loft_floor.storey == -1, "up_out_of_the_bilge")
	drop.attack_hand(cy)

	// ---- Power and drive between storeys: only risers and gear boxes join them ----
	var/turf/wire_p = locate(14, 20, 1)
	var/turf/wire_q = locate(14, 21, 1)
	var/obj/structure/cable/deck_wire = new(wire_p)
	deck_wire.set_cable_shape(NORTH, SOUTH)
	var/obj/structure/cable/low_wire = new(wire_q)
	low_wire.set_cable_shape(NORTH, SOUTH)
	low_wire.storey_fitting_put(-1)
	below_deck_probe_assert(!deck_wire.link_end_neighbors() && !(low_wire in deck_wire.connections), "cables_on_different_storeys_do_not_touch")
	below_deck_probe_assert(!cable_endpoints_available(wire_q, NORTH, SOUTH, null, -1) && cable_endpoints_available(wire_q, NORTH, SOUTH, null, 0), "each_storey_has_its_own_cable_ends")
	var/obj/structure/cable/up_wire = new(wire_q)
	up_wire.set_cable_shape(NORTH, SOUTH)
	below_deck_probe_assert(deck_wire.link_end_neighbors() == 1 && (up_wire in deck_wire.connections), "cables_on_one_storey_join")
	var/obj/item/connector/plain_joint = new(wire_q)
	plain_joint.anchored = TRUE
	plain_joint.connect_cables()
	below_deck_probe_assert((up_wire in plain_joint.turflist) && !(low_wire in plain_joint.turflist), "a_connector_joins_its_own_storey_only")
	qdel(plain_joint)
	var/obj/item/connector/riser/deck_riser = new(wire_q)
	deck_riser.anchored = TRUE
	var/obj/item/connector/riser/low_riser = new(wire_q)
	low_riser.loft_item_put_up(-1)
	low_riser.anchored = TRUE
	below_deck_probe_assert(storey_of(low_riser) == -1 && (deck_riser in low_riser.riser_partners()) && (low_riser in deck_riser.riser_partners()), "risers_pair_across_one_storey")
	deck_riser.connect_cables()
	low_riser.connect_cables()
	below_deck_probe_assert(up_wire.riser_links && (low_wire in up_wire.riser_links) && (up_wire in low_wire.riser_links), "a_riser_pair_joins_the_storeys_cables")
	var/list/grid_pending = list(deck_wire)
	var/list/grid_seen = list()
	grid_seen[deck_wire] = TRUE
	var/grid_i = 1
	while (grid_i <= grid_pending.len)
		var/obj/structure/cable/grid_c = grid_pending[grid_i++]
		grid_c.enqueue_grid_neighbors(grid_pending, grid_seen)
	below_deck_probe_assert(grid_seen[low_wire], "one_grid_from_the_deck_down_through_the_risers")
	qdel(low_riser)
	below_deck_probe_assert(!low_wire.riser_links || !(up_wire in low_wire.riser_links), "taking_a_riser_away_parts_them")
	var/obj/structure/workshop_machine/transmission/gear_box/deck_gears = new(wire_p)
	var/obj/structure/workshop_machine/transmission/gear_box/low_gears = new(wire_p)
	low_gears.storey_fitting_put(-1)
	var/obj/structure/workshop_machine/transmission/gear_box/deep_gears = new(wire_p)
	deep_gears.storey_fitting_put(-3)
	below_deck_probe_assert((low_gears in deck_gears.linked_parts()) && (deck_gears in low_gears.linked_parts()) && !(deep_gears in deck_gears.linked_parts()), "gear_boxes_carry_drive_one_storey_up_or_down")
	for (var/atom/movable/wiring in list(deck_wire, low_wire, up_wire, deck_riser, deck_gears, low_gears, deep_gears))
		qdel(wiring)

	// ---- Decks above: a roof over her deck floors her upper deck, on her own tiles ----
	var/turf/up1 = locate(3, 30, 1)
	below_deck_probe_assert(hull_storey_roof_level(up1) == 1 && hull_storey_roof_level(locate(20, 20, 1)) == 0, "a_roof_on_a_hull_floors_her_next_storey")
	below_deck_probe_assert(findtext(building_roof_error(up1), "pillar") || findtext(building_roof_error(up1), "support") || findtext(building_roof_error(up1), "wall") || isnull(building_roof_error(up1)), "her_roofs_still_need_holding_up ([building_roof_error(up1)])")
	for (var/turf/T in list(up1, locate(4, 30, 1), locate(4, 31, 1)))
		hull_storey_roof_build(T, 1, /obj/roof/wood)
	below_deck_probe_assert(locate(/obj/roof) in up1, "the_roof_shelters_her_deck")
	var/obj/structure/loft/upper_deck/updeck = loft_at(up1, 1)
	below_deck_probe_assert(istype(updeck) && updeck.storey == 1 && updeck.invisibility == storey_hide_level(1) && world.maxz == 1, "her_upper_deck_is_storey_one_with_no_level_added")
	below_deck_probe_assert(findtext(hull_storey_roof_refusal(up1, 1), "decked over"), "one_upper_deck_a_tile")
	below_deck_probe_assert(isnull(tile_build_refusal(locate(3, 29, 1), /obj/structure/loft_stairs/deck_ladder)), "a_deck_ladder_on_her_deck")
	var/obj/structure/loft_stairs/deck_ladder/deck_ladder_up = hull_storey_ladder_fit(locate(3, 29, 1), 1)
	below_deck_probe_assert(istype(deck_ladder_up) && deck_ladder_up.top_turf() == up1, "it_faces_the_upper_deck")
	var/mob/living/human/below_deck_probe/eve = below_deck_probe_actor(3, 29, "Eve")
	below_deck_probe_assert(eve.loft_climb(deck_ladder_up) && eve.loft_floor == updeck && eve.loc == up1, "up_the_ladder_onto_her_upper_deck")
	eve.loft_hide_from_below()
	below_deck_probe_assert(eve.invisibility == storey_hide_level(1) && loft_reach_blocked(dee, eve), "up_there_out_of_reach_of_the_deck")
	below_deck_probe_assert(eve.loft_step(EAST) && eve.loc == locate(4, 30, 1), "along_her_upper_deck")
	// A second deck, built from the upper deck, with a deck_ladder_up up from it.
	below_deck_probe_assert(hull_storey_roof_level(locate(4, 31, 1), eve) == 2 && isnull(hull_storey_roof_refusal(locate(4, 31, 1), 2)), "a_roof_built_from_the_upper_deck_floors_a_second_deck")
	hull_storey_roof_build(locate(4, 31, 1), 2, /obj/roof/wood)
	var/obj/structure/loft/upper_deck/second/topdeck = loft_at(locate(4, 31, 1), 2)
	below_deck_probe_assert(istype(topdeck) && topdeck.invisibility == storey_hide_level(2) && loft_at(locate(4, 31, 1), 1), "two_decks_over_one_tile")
	below_deck_probe_assert(findtext(hull_storey_roof_refusal(locate(4, 31, 1), 3), "second deck"), "no_third_deck")
	var/obj/structure/loft_stairs/deck_ladder/upper/upladder = hull_storey_ladder_fit(locate(4, 30, 1), 2)
	below_deck_probe_assert(istype(upladder) && upladder.from_storey == 1 && upladder.storey_fitting == 1 && upladder.invisibility == storey_hide_level(1) && upladder.top_turf() == locate(4, 31, 1), "a_ladder_on_the_upper_deck_up_to_the_second")
	below_deck_probe_assert(!dee.loft_climb(upladder), "not_from_her_main_deck")
	below_deck_probe_assert(eve.loft_climb(upladder) && eve.loft_floor == topdeck && eve.invisibility == storey_hide_level(2), "up_to_the_second_deck")
	below_deck_probe_assert(eve.updown_loft_stairs(DOWN) == upladder && !eve.updown_loft_stairs(UP), "the_down_button_finds_the_ladder")
	upladder.attack_hand(eve)
	below_deck_probe_assert(eve.loft_floor && eve.loft_floor.storey == 1 && eve.loc == locate(4, 30, 1) && eve.invisibility == storey_hide_level(1), "back_down_to_the_upper_deck")
	below_deck_probe_assert(eve.loft_step(WEST) && eve.loft_step(SOUTH) && !eve.loft_floor && eve.loc == locate(3, 29, 1), "and_down_the_ladder_to_her_deck")
	// Her storeys cross with her.
	var/list/deck_entries = sea_crossing_pack_tile(locate(4, 31, 1), tiller2, list("crew" = list(), "refused" = list(), "blocking" = list(), "claimed" = list(), "items" = 0, "cargo" = 0))
	var/upper_d = 0
	for (var/list/E in deck_entries)
		if (E[1] == "d" && ispath(text2path(E[2]), /obj/structure/loft/upper_deck))
			upper_d++
	below_deck_probe_assert(upper_d == 2, "her_crossing_packs_both_decks_above ([upper_d])")
	// She sails with her decks above.
	var/datum/craft_body/built/B2 = tiller2.craft.body
	var/turf/O2 = B2.origin()
	below_deck_probe_assert(B2.move_to(O2.x, O2.y + 1, NORTH), "she_steps_with_her_decks_above ([B2.last_refusal])")
	below_deck_probe_assert(loft_at(locate(4, 32, 1), 2) && loft_at(locate(3, 31, 1), 1) && cargo.loc == locate(4, 28, 1) && box.loc == cargo.loc, "every_storey_sailed_with_her")

/world/New()
	OpenPort("none")
	var/error = null
	try
		below_deck_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = below_deck_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
