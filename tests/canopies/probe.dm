// Full-source native DreamDaemon probe for canopies (code/modules/1713/canopies.dm)
// and ship roof / upper-deck removal parity (code/modules/naval/hull_storeys.dm).

/world
	hub = ""
	visibility = 0
	maxx = 44
	maxy = 44
	maxz = 1
	fps = 20
	turf = /turf/floor/beach/water/shallowsaltwater
	area = /area/caribbean

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/canopy_probe
	storeys_replace_levels = TRUE

/obj/map_metadata/canopy_probe/New()
	map = src

/mob/living/human/canopy_probe/human_subtile_authority(client/owner)
	return TRUE

var/canopy_probe_checks = 0

/proc/canopy_probe_assert(ok, label)
	canopy_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/canopy_probe_actor(tx, ty, char_name)
	var/mob/living/human/canopy_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/canopy_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	if (!GLOB)
		GLOB = new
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
	map = new /obj/map_metadata/canopy_probe
	hull_ledger_timer_off = TRUE
	weather = WEATHER_WET
	canopy_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// ------------------------------------------------------------
	// 1. Commissioned ship hull: canopies on main, upper and second decks
	//    + zero deck-limit / zero storey impact + ship roof removal parity
	// ------------------------------------------------------------
	for (var/x = 6, x <= 10, x++)
		for (var/y = 6, y <= 10, y++)
			var/obj/covers/repairedfloor/ship/C = new(locate(x, y, 1))
			C.updateturf()
	// Rail the 5x5 hull's outer edges so she commissions cleanly (> 12 tiles).
	for (var/x = 6, x <= 10, x++)
		for (var/y = 6, y <= 10, y++)
			var/turf/T = locate(x, y, 1)
			if (y == 10)
				var/obj/structure/railing/built/gunwale/Gn = new(T)
				Gn.set_dir(NORTH)
			if (y == 6)
				var/obj/structure/railing/built/gunwale/Gs = new(T)
				Gs.set_dir(SOUTH)
			if (x == 10)
				var/obj/structure/railing/built/gunwale/Ge = new(T)
				Ge.set_dir(EAST)
			if (x == 6)
				var/obj/structure/railing/built/gunwale/Gw = new(T)
				Gw.set_dir(WEST)

	var/turf/helm_turf = locate(8, 7, 1)
	var/obj/structure/hull_tiller/tiller = new(helm_turf)
	var/comm_err = tiller.commission("Canopy Schooner", NORTH)
	canopy_probe_assert(isnull(comm_err), "commission_ship ([comm_err])")
	var/datum/craft_body/built/B = tiller.body()
	canopy_probe_assert(istype(B) && B.tile_count() == 25 && B.upper_tile_count() == 0, "ship_25_hull_0_upper")

	// Verify ship roof removal fix (Traildoggy bug): building a roof adds 1 upper deck,
	// and deleting /obj/roof drops /obj/structure/loft/upper_deck (and any second deck above it).
	var/turf/roof_test = locate(7, 8, 1)
	new /obj/structure/roof_support(locate(6, 8, 1))
	var/obj/roof/built_roof = hull_storey_roof_build(roof_test, 1, /obj/roof/wood)
	hull_storey_roof_build(roof_test, 2, /obj/roof/wood)
	canopy_probe_assert(B.upper_tile_count() == 1 && B.top_tile_count() == 1, "roof_added_upper_and_second_deck")
	tiller.craft.fit_drives()
	var/weight_with_roof = tiller.craft.structure_weight
	qdel(built_roof)
	tiller.craft.fit_drives()
	canopy_probe_assert(B.upper_tile_count() == 0 && B.top_tile_count() == 0 && !loft_at(roof_test, 1) && !loft_at(roof_test, 2), "removing_ship_roof_drops_upper_and_second_decks")
	canopy_probe_assert(tiller.craft.structure_weight < weight_with_roof, "removing_ship_roof_lowers_structure_weight")

	// Also verify dismantling /obj/structure/loft/upper_deck from above removes /obj/roof below.
	var/obj/roof/built_roof2 = hull_storey_roof_build(roof_test, 1, /obj/roof/wood)
	var/obj/structure/loft/upper_deck/ud2 = loft_at(roof_test, 1)
	canopy_probe_assert(built_roof2 && ud2, "second_roof_pair_created")
	ud2.dismantle_gives_back()
	canopy_probe_assert(B.upper_tile_count() == 0 && !(locate(/obj/roof) in roof_test), "dismantling_upper_deck_removes_paired_roof")

	// Now build a real upper deck + second deck on (9,8) and (9,9) to test canopies on all 3 ship decks.
	new /obj/structure/roof_support(locate(10, 9, 1))
	hull_storey_roof_build(locate(9, 8, 1), 1, /obj/roof/wood)
	hull_storey_roof_build(locate(9, 9, 1), 1, /obj/roof/wood)
	hull_storey_roof_build(locate(9, 9, 1), 2, /obj/roof/wood)
	canopy_probe_assert(B.upper_tile_count() == 2 && B.top_tile_count() == 1, "baseline_upper_2_second_1")

	var/mob/living/human/sailor = canopy_probe_actor(8, 7, "Sailor")
	canopy_probe_assert(!under_canopy(helm_turf, sailor) && !hull_helm_sheltered(helm_turf, sailor), "unsheltered_helm_before_canopy")

	// Pitch two adjacent ship canopies on the main deck (8,7) and (8,8).
	var/obj/structure/canopy/ship/c_helm = new(helm_turf)
	var/obj/structure/canopy/ship/c_fore = new(locate(8, 8, 1))
	c_helm.refresh_neighbors()
	canopy_probe_assert(c_helm.neighbor_mask() == NORTH && c_fore.neighbor_mask() == SOUTH, "ship_canopy_neighbor_join")

	// Pitch a tarred ship canopy on the upper deck (9,8, storey 1) and a nylon canopy on the second deck (9,9, storey 2).
	var/obj/structure/canopy/ship/tarred/c_upper = new(locate(9, 8, 1))
	c_upper.storey_fitting_put(1)
	var/obj/structure/canopy/ship/nylon/c_second = new(locate(9, 9, 1))
	c_second.storey_fitting_put(2)

	// Neither main-deck nor upper/second-deck canopies add a storey or count toward deck tile limits!
	canopy_probe_assert(world.maxz == 1 && B.upper_tile_count() == 2 && B.top_tile_count() == 1 && B.storey_count() == 2, "ship_canopies_add_zero_storeys_and_zero_deck_tiles")
	canopy_probe_assert(!loft_at(helm_turf, 1) && !loft_at(locate(8, 8, 1), 1), "no_loft_created_over_canopied_main_deck")

	// Rain & storm helm shelter checks on main deck, upper deck and second deck.
	canopy_probe_assert(under_canopy(helm_turf, sailor) && sailor.rain_on_mob() == 0 && hull_helm_sheltered(helm_turf, sailor), "ship_canopy_blocks_rain_and_shelters_helm")
	canopy_probe_assert(canopy_masks_ground_weather(helm_turf) && !canopy_masks_ground_weather(locate(9, 8, 1)), "ground_weather_mask_only_on_storey_zero")
	canopy_probe_assert(c_helm.weather_mask_overlay && c_helm.weather_mask_overlay.plane == WEATHER_ROOF_PLANE, "weather_roof_plane_mask_present")

	var/obj/structure/loft_stairs/deck_ladder/dl1 = hull_storey_ladder_fit(locate(10, 8, 1), 1)
	var/mob/living/human/topman = canopy_probe_actor(10, 8, "Topman")
	canopy_probe_assert(dl1 && topman.loft_climb(dl1) && storey_of(topman) == 1, "topman_climbs_to_upper_deck")
	canopy_probe_assert(under_canopy(locate(9, 8, 1), topman) && topman.rain_on_mob() == 0, "upper_deck_canopy_blocks_rain")

	// Climbing onto or through a canopy is refused.
	canopy_probe_assert(!c_helm.climbable && !c_helm.is_climbable_with_support() && !c_helm.can_climb(sailor), "canopy_not_climbable")
	new /obj/covers/wood_wall(locate(8, 9, 1))
	var/list/climb_why = list()
	var/climb_dest = storey_ledge_destination(sailor, NORTH, climb_why)
	var/turf/fore_spot = locate(8, 8, 1)
	sailor.forceMove(fore_spot)
	climb_dest = storey_ledge_destination(sailor, NORTH, climb_why)
	canopy_probe_assert(isnull(climb_dest) && climb_why.len && findtext(climb_why[1], "canopy"), "climb_up_blocked_under_canopy ([climb_why.len ? climb_why[1] : "none"])")
	var/list/lad_why = list()
	canopy_probe_assert(isnull(storey_ladder_spot(fore_spot, sailor, lad_why)) && lad_why.len && findtext(lad_why[1], "canopy"), "ladder_blocked_under_canopy")
	sailor.forceMove(helm_turf)

	// Ship sails and turns 90 degrees with her canopies intact and neighbor borders rotated.
	var/turf/orig = B.origin()
	canopy_probe_assert(B.move_to(orig.x, orig.y + 1, NORTH), "ship_moves_north_with_canopies ([B.last_refusal])")
	canopy_probe_assert(!QDELETED(c_helm) && !QDELETED(c_fore) && !QDELETED(c_upper) && !QDELETED(c_second), "canopies_ride_with_ship")
	canopy_probe_assert(B.turn_to(EAST), "ship_turns_east_with_canopies ([B.last_refusal])")
	canopy_probe_assert(!QDELETED(c_helm) && !QDELETED(c_fore) && c_helm.neighbor_mask() == EAST && c_fore.neighbor_mask() == WEST, "canopy_borders_rotate_on_ship_turn ([c_helm.neighbor_mask()],[c_fore.neighbor_mask()])")

	// Falling person from upper deck onto main-deck canopy collapses it and drops its kit!
	var/turf/fore_now = get_turf(c_fore)
	var/obj/structure/loft/temp_high = new /obj/structure/loft/upper_deck(fore_now)
	var/mob/living/human/faller = canopy_probe_actor(fore_now.x, fore_now.y, "Faller")
	faller.loft_floor = temp_high
	faller.loft_leave(null, "fall")
	canopy_probe_assert(QDELETED(c_fore) && (locate(/obj/item/canopy_kit/ship) in fore_now), "falling_person_collapses_ship_canopy_and_drops_kit")
	qdel(temp_high)

	// Falling object from second deck onto upper-deck canopy collapses it and drops its tarred kit on storey 1!
	var/turf/up_now = get_turf(c_upper)
	var/obj/item/weapon/material/rock_drop = new /obj/item/stack/material/stone(up_now, 1)
	rock_drop.loft_item_put_up(2)
	canopy_fall_impact(up_now, 1, rock_drop)
	var/obj/item/canopy_kit/ship/tarred/dropped_tarred = locate() in up_now
	canopy_probe_assert(QDELETED(c_upper) && dropped_tarred && storey_of_own(dropped_tarred) == 1, "falling_object_collapses_upper_deck_canopy_onto_upper_deck")

	// ------------------------------------------------------------
	// 2. Ground patch: staked & pole canopies, free player walkthrough,
	//    and collapse when a vehicle hits a pole, a stake or a connecting rope
	// ------------------------------------------------------------
	for (var/gx = 24, gx <= 38, gx++)
		for (var/gy = 24, gy <= 38, gy++)
			var/turf/GT = locate(gx, gy, 1)
			GT.ChangeTurf(/turf/floor/dirt)
			area_take_turf(/area/caribbean, GT)

	var/mob/living/human/camper = canopy_probe_actor(26, 27, "Camper")

	// Build Rig A: pole at (27,27), stake at (30,27), connecting guy ropes at (28,27) & (29,27).
	var/turf/p1_t = locate(27, 27, 1)
	var/turf/r1_t = locate(28, 27, 1)
	var/turf/r2_t = locate(29, 27, 1)
	var/turf/s1_t = locate(30, 27, 1)
	canopy_probe_assert(canopy_ground_driveable(p1_t) && !canopy_ground_driveable(helm_turf), "driveable_ground_check")

	var/obj/structure/canopy_pole/pole_a = new(p1_t)
	var/obj/structure/canopy_stake/stake_a = new(s1_t)
	var/obj/item/stack/material/rope/coil = new(p1_t, 20)
	var/rig_a = canopy_string_rope(pole_a, stake_a, coil)
	var/obj/structure/canopy_rope/rope_a = locate() in r1_t
	canopy_probe_assert(istext(rig_a) && istype(rope_a) && (locate(/obj/structure/canopy_rope) in r2_t), "guy_rope_strung_between_pole_and_stake")

	// Non-collision check: stakes, poles and connecting guy ropes all have density == FALSE
	// and players walk freely right across all three tiles.
	canopy_probe_assert(!pole_a.density && !stake_a.density && !rope_a.density, "pole_stake_and_rope_non_dense")
	camper.Move(p1_t, EAST)
	canopy_probe_assert(camper.loc == p1_t && pole_a.CanPass(camper, p1_t) && !QDELETED(pole_a), "player_walks_freely_through_pole")
	camper.Move(r1_t, EAST)
	canopy_probe_assert(camper.loc == r1_t && rope_a.CanPass(camper, r1_t) && !QDELETED(rope_a), "player_walks_freely_through_rope_1")
	camper.Move(r2_t, EAST)
	canopy_probe_assert(camper.loc == r2_t, "player_walks_freely_through_rope_2")
	camper.Move(s1_t, EAST)
	canopy_probe_assert(camper.loc == s1_t && stake_a.CanPass(camper, s1_t) && !QDELETED(stake_a), "player_walks_freely_through_stake")

	// Pitch staked canopy over Rig A: adds zero storeys, blocks rain, blocks climbing.
	var/obj/structure/canopy/staked/cloth/sc_a1 = new(p1_t)
	sc_a1.rig_id = rig_a
	sc_a1.update_icon()
	var/obj/structure/canopy/staked/cloth/sc_a2 = new(r1_t)
	sc_a2.rig_id = rig_a
	sc_a2.update_icon()
	sc_a1.refresh_neighbors()
	camper.forceMove(r1_t)
	canopy_probe_assert(storey_count_at(r1_t) == 1 && !loft_at(r1_t, 1) && world.maxz == 1, "staked_canopy_adds_zero_storeys")
	canopy_probe_assert(under_canopy(r1_t, camper) && camper.rain_on_mob() == 0 && canopy_masks_ground_weather(r1_t), "staked_canopy_blocks_rain")
	canopy_probe_assert(!sc_a1.can_climb(camper) && !sc_a1.is_climbable_with_support(), "staked_canopy_not_climbable")

	// Upper-storey / overhead vehicle on another floor does NOT collapse a ground pole or rope.
	var/obj/structure/closet/crate/cart/wooden/air_dummy = new(locate(26, 28, 1))
	air_dummy.storey_fitting_put(1)
	air_dummy.forceMove(p1_t)
	canopy_probe_assert(!QDELETED(pole_a) && !QDELETED(sc_a1), "overhead_storey_vehicle_ignores_ground_pole")
	qdel(air_dummy)

	// Vehicle Test 1: Vehicle hitting the POLE collapses the pole, rope and connected staked canopies!
	camper.forceMove(locate(25, 25, 1))
	var/obj/structure/vehicleparts/frame/wood/truck_frame = new(locate(27, 26, 1))
	truck_frame.forceMove(p1_t)
	canopy_probe_assert(QDELETED(pole_a) && QDELETED(rope_a) && QDELETED(sc_a1) && QDELETED(sc_a2), "vehicle_hitting_pole_collapses_staked_canopy")
	canopy_probe_assert((locate(/obj/item/canopy_pole) in p1_t) && (locate(/obj/item/canopy_sheet/cloth) in p1_t), "collapsed_pole_rig_drops_pole_and_sheet")
	qdel(truck_frame)

	// Vehicle Test 2: Vehicle hitting a STAKE collapses the stake, rope and connected staked canopy!
	var/turf/p2_t = locate(27, 31, 1)
	var/turf/s2_t = locate(28, 31, 1) // span 1 adjacent pole + stake
	var/obj/structure/canopy_pole/pole_b = new(p2_t)
	var/obj/structure/canopy_stake/stake_b = new(s2_t)
	var/rig_b = canopy_string_rope(pole_b, stake_b, coil)
	var/obj/structure/canopy/staked/tarred/sc_b = new(p2_t)
	sc_b.rig_id = rig_b
	sc_b.update_icon()
	canopy_probe_assert(sc_b.support_ok(), "rig_b_supported")
	var/obj/structure/closet/crate/cart/wooden/cart = new(locate(28, 30, 1))
	cart.Move(s2_t, NORTH)
	canopy_probe_assert(QDELETED(stake_b) && QDELETED(sc_b) && (locate(/obj/item/canopy_sheet/tarred) in p2_t), "vehicle_hitting_stake_collapses_staked_canopy")
	qdel(cart)

	// Vehicle Test 3: Vehicle hitting a CONNECTING ROPE collapses the rope and connected staked canopy!
	var/turf/p3_t = locate(27, 35, 1)
	var/turf/rmid_t = locate(28, 35, 1)
	var/turf/s3_t = locate(29, 35, 1)
	var/obj/structure/canopy_pole/pole_c = new(p3_t)
	var/obj/structure/canopy_stake/stake_c = new(s3_t)
	var/rig_c = canopy_string_rope(pole_c, stake_c, coil)
	var/obj/structure/canopy_rope/rope_c = locate() in rmid_t
	var/obj/structure/canopy/staked/nylon/sc_c = new(p3_t)
	sc_c.rig_id = rig_c
	sc_c.update_icon()
	canopy_probe_assert(istype(rope_c) && sc_c.support_ok(), "rig_c_supported")
	var/obj/structure/vehicle/carriage/wagon = new(locate(28, 34, 1))
	wagon.forceMove(rmid_t)
	canopy_probe_assert(QDELETED(rope_c) && QDELETED(sc_c) && !QDELETED(pole_c) && !QDELETED(stake_c), "vehicle_hitting_connecting_rope_collapses_staked_canopy")
	canopy_probe_assert(locate(/obj/item/canopy_sheet/nylon) in p3_t, "rope_hit_drops_nylon_tarp")
	qdel(wagon)

	// Falling weight onto a staked hide canopy collapses it too.
	var/rig_d = canopy_string_rope(pole_c, stake_c, coil)
	var/obj/structure/canopy/staked/hide/sc_d = new(p3_t)
	sc_d.rig_id = rig_d
	sc_d.update_icon()
	var/obj/item/heavy_crate = new /obj/item/weapon/storage/toolbox(p3_t)
	canopy_fall_impact(p3_t, 0, heavy_crate)
	canopy_probe_assert(QDELETED(sc_d) && (locate(/obj/item/canopy_sheet/hide) in p3_t), "falling_object_collapses_staked_canopy")

/world/New()
	OpenPort("none")
	var/error = null
	try
		canopy_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("ok" = isnull(error) ? 1 : 0, "checks" = canopy_probe_checks, "error" = error, "byond_build" = byond_build)), "result.json")
	del(world)
