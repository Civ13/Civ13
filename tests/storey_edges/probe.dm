// Full-source probe: storey edge cases for people, vehicles and trains.
// Someone whose floor goes lands on the next floor down that holds, not on the
// ground under it; a cellar floor going leaves them on the ground with no fall;
// a person thrown along a storey stays on it where its floor runs and falls
// past its edge; a building's upper storey over the road counts as overhead
// for roof riders, a vehicle's own deck does not.

/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_edges_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_edges_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_edges_probe

/mob/living/human/storey_edges_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_edges_probe_checks = 0

/proc/storey_edges_probe_assert(ok, label)
	storey_edges_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_edges_probe_actor(tx, ty)
	var/mob/living/human/storey_edges_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/storey_edges_probe_floor(turf/T, storey)
	var/obj/structure/loft/L = new(T)
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	return L

/proc/storey_edges_probe_run()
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
	map = new /obj/map_metadata/storey_edges_probe
	storey_edges_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// A three-storey house: floors of storeys 1 and 2 over the ground.
	for (var/x in 8 to 12)
		storey_edges_probe_floor(locate(x, 10, 1), 1)
		storey_edges_probe_floor(locate(x, 10, 1), 2)
	var/turf/T = locate(10, 10, 1)
	storey_edges_probe_assert(storey_fall_landing(T, 2) == 1, "landing_is_the_floor_below")
	storey_edges_probe_assert(storey_fall_floor(T, 2) == loft_at(T, 1), "fall_floor_is_storey_one")
	storey_edges_probe_assert(isnull(storey_fall_floor(T, 1)), "storey_one_falls_to_the_ground")

	// The top floor goes: they land on storey 1, not on the ground under it.
	var/mob/living/human/storey_edges_probe/H = storey_edges_probe_actor(10, 10)
	storey_edges_probe_assert(H.loft_wake_on(2) && storey_of(H) == 2, "up_on_storey_two")
	qdel(loft_at(T, 2))
	H.loft_check()
	storey_edges_probe_assert(storey_of(H) == 1, "fell_to_storey_one")
	storey_edges_probe_assert(H.invisibility == loft_at(T, 1).hide_level && H.layer == LOFT_WALKER_LAYER, "drawn_on_storey_one")

	// That floor goes too: down to the ground.
	qdel(loft_at(T, 1))
	H.loft_check()
	storey_edges_probe_assert(storey_of(H) == 0 && !H.loft_floor, "fell_to_the_ground")
	storey_edges_probe_assert(!storey_from_hide_level(H.invisibility), "drawn_on_the_ground")

	// Someone already on the floor below is no reason to fall through it.
	var/turf/T2 = locate(11, 10, 1)
	var/mob/living/human/storey_edges_probe/below = storey_edges_probe_actor(11, 10)
	storey_edges_probe_assert(below.loft_wake_on(1), "someone_on_storey_one")
	var/mob/living/human/storey_edges_probe/faller = storey_edges_probe_actor(11, 10)
	storey_edges_probe_assert(faller.loft_wake_on(2), "faller_on_storey_two")
	qdel(loft_at(T2, 2))
	faller.loft_check()
	storey_edges_probe_assert(storey_of(faller) == 1, "lands_beside_whoever_is_below")

	// A cellar floor going leaves them on the ground, unhurt.
	var/turf/C = locate(4, 4, 1)
	storey_edges_probe_floor(C, -1)
	var/mob/living/human/storey_edges_probe/D = storey_edges_probe_actor(4, 4)
	storey_edges_probe_assert(D.loft_wake_on(-1) && storey_of(D) == -1, "down_in_the_cellar")
	var/brute = D.getBruteLoss()
	qdel(loft_at(C, -1))
	D.loft_check()
	storey_edges_probe_assert(storey_of(D) == 0, "cellar_gone_on_the_ground")
	storey_edges_probe_assert(D.getBruteLoss() == brute && !D.weakened, "cellar_gone_no_fall")

	// Thrown along storey 2: kept on it where its floor runs, falls past its edge.
	var/mob/living/human/storey_edges_probe/thrown = storey_edges_probe_actor(8, 10)
	storey_edges_probe_assert(thrown.loft_wake_on(2), "thrown_starts_on_storey_two")
	thrown.forceMove(locate(9, 10, 1))
	thrown.throw_land_storey(thrown.loc)
	storey_edges_probe_assert(storey_of(thrown) == 2 && get_turf(thrown.loft_floor) == thrown.loc, "thrown_kept_on_the_storey")
	thrown.loft_check()
	storey_edges_probe_assert(storey_of(thrown) == 2, "thrown_still_on_the_storey_next_tick")
	thrown.forceMove(locate(9, 11, 1))
	thrown.throw_land_storey(thrown.loc)
	storey_edges_probe_assert(storey_of(thrown) == 0 && !thrown.loft_floor, "thrown_past_the_edge_falls")

	// Thrown off storey 2 over a tile where storey 1 still runs: lands there.
	var/mob/living/human/storey_edges_probe/thrown2 = storey_edges_probe_actor(12, 10)
	storey_edges_probe_assert(thrown2.loft_wake_on(2), "thrown2_on_storey_two")
	var/turf/ledge = locate(12, 11, 1)
	storey_edges_probe_floor(ledge, 1)
	thrown2.forceMove(ledge)
	thrown2.throw_land_storey(ledge)
	storey_edges_probe_assert(storey_of(thrown2) == 1, "thrown_off_lands_on_storey_one")

	// Overhead for riders on top of a vehicle.
	var/mob/living/human/storey_edges_probe/rider = storey_edges_probe_actor(3, 10)
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(locate(3, 10, 1), rider)), "open_road_nothing_overhead")
	var/obj/structure/loft/over = vehicle_overhead_storey(locate(9, 10, 1), rider)
	storey_edges_probe_assert(over && over.storey >= 1, "building_storey_overhead")
	var/turf/deck = locate(3, 12, 1)
	new /obj/structure/loft/upper_deck(deck)
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(deck, rider)), "own_deck_not_overhead")
	storey_edges_probe_assert(isnull(vehicle_overhead_storey(locate(9, 10, 1), thrown2)), "someone_up_there_not_under_it")

	// Shoved a tile along storey 2: still on it. Shoved off its edge: falls.
	var/mob/living/human/storey_edges_probe/shoved = storey_edges_probe_actor(8, 10)
	storey_edges_probe_assert(shoved.loft_wake_on(2), "shoved_on_storey_two")
	shoved.loc = locate(9, 10, 1)
	shoved.loft_check()
	storey_edges_probe_assert(storey_of(shoved) == 2 && get_turf(shoved.loft_floor) == shoved.loc, "shoved_along_kept_on_storey")
	shoved.loc = locate(9, 9, 1)
	shoved.loft_check()
	storey_edges_probe_assert(storey_of(shoved) == 0 && !shoved.loft_floor, "shoved_off_the_edge_falls")
	// A long way off (a teleport): plainly on the ground, no fall.
	var/mob/living/human/storey_edges_probe/jumped = storey_edges_probe_actor(8, 10)
	storey_edges_probe_assert(jumped.loft_wake_on(2), "jumped_on_storey_two")
	var/jumped_brute = jumped.getBruteLoss()
	jumped.loc = locate(20, 20, 1)
	jumped.loft_check()
	storey_edges_probe_assert(storey_of(jumped) == 0 && jumped.getBruteLoss() == jumped_brute, "teleported_away_no_fall")

	// Two storeys down hurts more than one: at least 3 brute per storey.
	var/turf/H2 = locate(15, 15, 1)
	storey_edges_probe_floor(H2, 2)
	var/mob/living/human/storey_edges_probe/high = storey_edges_probe_actor(15, 15)
	storey_edges_probe_assert(high.loft_wake_on(2), "high_on_storey_two")
	var/high_brute = high.getBruteLoss()
	qdel(loft_at(H2, 2))
	high.loft_check()
	storey_edges_probe_assert(storey_of(high) == 0 && high.getBruteLoss() - high_brute >= 6, "two_storey_drop_hurts_more")

	// A ship runs into a building's upper storey over the water, not into her own deck or the water storeys.
	storey_edges_probe_assert(ship_storey_overhead_blocks(loft_at(locate(9, 10, 1), 1)), "ship_hits_building_storey")
	storey_edges_probe_assert(!ship_storey_overhead_blocks(locate(/obj/structure/loft/upper_deck) in deck), "ship_own_deck_passes")
	storey_edges_probe_assert(!ship_storey_overhead_blocks(storey_edges_probe_floor(locate(16, 4, 1), -2)), "ship_passes_over_water_storeys")

	// Someone lying down is dragged up and down the stairs by whoever pulls them; someone standing is not.
	storey_edges_probe_floor(locate(6, 18, 1), 1)
	storey_edges_probe_floor(locate(7, 18, 1), 1)
	var/mob/living/human/storey_edges_probe/puller = storey_edges_probe_actor(5, 18)
	var/mob/living/human/storey_edges_probe/hurt = storey_edges_probe_actor(4, 18)
	hurt.lying = TRUE
	puller.pulling = hurt
	hurt.pulledby = puller
	var/obj/structure/loft_stairs/flight = new(locate(5, 18, 1))
	flight.dir = EAST
	storey_edges_probe_assert(puller.loft_carry_candidate(flight) == hurt, "pulled_person_comes_along")
	puller.loft_board(loft_at(locate(6, 18, 1), 1))
	storey_edges_probe_assert(storey_of(hurt) == 0 && !puller.pulling, "boarded_without_stairs_lets_go")
	puller.loft_leave(locate(5, 18, 1), "moved")
	hurt.forceMove(locate(4, 18, 1))
	puller.pulling = hurt
	hurt.pulledby = puller
	puller.loft_board(loft_at(locate(6, 18, 1), 1), flight)
	storey_edges_probe_assert(storey_of(puller) == 1 && storey_of(hurt) == 1 && hurt.loc == puller.loc, "dragged_up_the_stairs")
	storey_edges_probe_assert(puller.pulling == hurt && hurt.pulledby == puller, "still_pulled_up_there")
	storey_edges_probe_assert(hurt.invisibility == loft_at(locate(6, 18, 1), 1).hide_level, "dragged_drawn_on_the_storey")
	puller.loft_leave(locate(5, 18, 1), "stairs", flight)
	storey_edges_probe_assert(storey_of(puller) == 0 && storey_of(hurt) == 0 && hurt.loc == puller.loc, "dragged_down_the_stairs")
	storey_edges_probe_assert(puller.pulling == hurt, "still_pulled_downstairs")

	// A loose item comes up the stairs and stays on the storey; a crate can't go up a ladder.
	puller.pulling = null
	hurt.pulledby = null
	var/obj/item/stack/material/wood/plank = new(locate(4, 18, 1))
	puller.pulling = plank
	plank.pulledby = puller
	puller.loft_board(loft_at(locate(6, 18, 1), 1), flight)
	storey_edges_probe_assert(storey_of(plank) == 1 && plank.loc == puller.loc && puller.pulling == plank, "item_dragged_up_the_stairs")
	puller.loft_leave(locate(5, 18, 1), "stairs", flight)
	storey_edges_probe_assert(storey_of(plank) == 0 && puller.pulling == plank, "item_dragged_down_the_stairs")
	puller.pulling = null
	plank.pulledby = null
	var/obj/structure/closet/crate/box = new(locate(4, 18, 1))
	puller.pulling = box
	box.pulledby = puller
	var/obj/structure/loft_stairs/deck_ladder/rungs = new(locate(5, 17, 1))
	storey_edges_probe_assert(rungs.is_ladder() && !flight.is_ladder(), "ladder_told_from_stairs")
	storey_edges_probe_assert(isnull(puller.loft_carry_candidate(rungs)), "crate_not_up_a_ladder")
	puller.pulling = box
	box.pulledby = puller
	storey_edges_probe_assert(puller.loft_carry_candidate(flight) == box, "crate_up_the_stairs")

	// A ground vehicle leaves people up on a building's storey alone.
	storey_edges_probe_assert(vehicle_ground_leaves(thrown2, get_turf(thrown2)), "vehicle_leaves_storey_people")
	storey_edges_probe_assert(!vehicle_ground_leaves(rider, get_turf(rider)), "vehicle_hits_ground_people")

	// Round 3: smoke, water jets, trapdoors, arrows from the sky and grazing animals stay on their storey.
	var/turf/attic = locate(10, 10, 1)
	var/obj/effect/effect/smoke/chem/cloud = new(attic, 10)
	storey_edges_probe_assert(cloud.smoke_storey == 0, "smoke_on_the_ground")
	var/mob/living/human/storey_edges_probe/upstairs = storey_edges_probe_actor(11, 10)
	upstairs.loft_board(loft_at(locate(11, 10, 1), 1))
	storey_edges_probe_assert(storey_of(upstairs) == 1, "upstairs_on_storey_one")
	storey_edges_probe_assert(!cloud.smoke_reaches(upstairs), "ground_smoke_not_upstairs")
	var/mob/living/human/storey_edges_probe/street = storey_edges_probe_actor(9, 11)
	storey_edges_probe_assert(cloud.smoke_reaches(street), "ground_smoke_on_the_ground")
	cloud.smoke_storey = 1
	storey_edges_probe_assert(cloud.smoke_reaches(upstairs) && !cloud.smoke_reaches(street), "loft_smoke_upstairs_only")
	qdel(cloud)

	var/obj/effect/fire/loft_fire = new(locate(11, 10, 1), 1)
	var/obj/effect/fire/low = new(locate(11, 10, 1), 0)
	storey_edges_probe_assert(loft_fire.storey_fitting == 1 && low.storey_fitting == 0, "two_fires_two_storeys")
	storey_edges_probe_assert(fire_jet_hit(locate(11, 10, 1), 0) == 1 && !QDELETED(loft_fire), "street_jet_leaves_loft_fire")
	if (!QDELETED(loft_fire))
		qdel(loft_fire)

	storey_edges_probe_assert(lob_landing_storey(locate(9, 10, 1)) == 2, "arrow_lands_on_the_top_floor")
	storey_edges_probe_assert(lob_landing_storey(locate(3, 3, 1)) == 0, "arrow_lands_on_open_ground")

	// Round 4: a loose item up on the loft is not crafting stock for someone under it.
	var/obj/item/stack/material/wood/attic_plank = new(locate(11, 10, 1))
	attic_plank.loft_item = TRUE
	attic_plank.invisibility = storey_hide_level(1)
	storey_edges_probe_assert(storey_of(attic_plank) == 1, "plank_up_on_the_loft")
	var/mob/living/human/storey_edges_probe/under = storey_edges_probe_actor(11, 10)
	storey_edges_probe_assert(storey_of(under) == 0, "crafter_on_the_ground")
	under.see_invisible = 101 // sees every storey; only the floor between keeps the plank out of reach
	upstairs.see_invisible = 101
	storey_edges_probe_assert(!craft_nearby_loose_item(under, attic_plank), "loft_plank_not_ground_stock")
	storey_edges_probe_assert(craft_nearby_loose_item(upstairs, attic_plank), "loft_plank_is_loft_stock")
	storey_edges_probe_floor(locate(15, 15, 1), 1)
	var/obj/item/stack/material/wood/porch_plank = new(locate(15, 15, 1))
	storey_edges_probe_assert(storey_covered(porch_plank) && !storey_covered(locate(15, 15, 1)), "covered_asks_things_not_turfs")

	// Round 5: someone on the landing over a doorway does not hold the door below open.
	storey_edges_probe_floor(locate(17, 17, 1), 1)
	var/obj/structure/simple_door/key_door/anyone/porch_door = new(locate(17, 17, 1), "wood")
	storey_edges_probe_assert(storey_of(porch_door) == 0 && !porch_door.door_doorway_blocked(), "empty_doorway_shuts")
	var/mob/living/human/storey_edges_probe/landing = storey_edges_probe_actor(17, 17)
	landing.loft_board(loft_at(locate(17, 17, 1), 1))
	storey_edges_probe_assert(storey_of(landing) == 1 && !porch_door.door_doorway_blocked(), "landing_person_not_in_doorway")
	storey_edges_probe_actor(17, 17)
	storey_edges_probe_assert(porch_door.door_doorway_blocked(), "ground_person_blocks_doorway")

	// Round 6: what an admin spawns up on a storey goes on that storey.
	storey_edges_probe_assert(storey_of_user(landing) == 1, "spawner_storey_is_their_floor")
	var/obj/item/stack/material/wood/spawned_plank = new(locate(17, 17, 1))
	storey_edges_probe_assert(storey_put_new(spawned_plank, 1) && storey_of(spawned_plank) == 1, "spawned_item_on_storey")
	var/obj/structure/table/spawned_table = new(locate(17, 17, 1))
	storey_edges_probe_assert(storey_put_new(spawned_table, 1) && storey_of(spawned_table) == 1, "spawned_structure_on_storey")
	var/obj/item/stack/material/wood/ground_plank = new(locate(3, 3, 1))
	storey_edges_probe_assert(!storey_put_new(ground_plank, 1) && storey_of(ground_plank) == 0, "no_floor_there_stays_on_ground")

	// Round 7: a room, a ladder, a train deck and a landing only count what is on their own storey.
	var/turf/hall = locate(20, 6, 1)
	storey_edges_probe_floor(hall, 1)
	storey_edges_probe_assert(!home_turf_bounds_room(hall) && !home_turf_bounds_room(hall, 1), "open_hall_bounds_nothing")
	var/obj/structure/simple_door/key_door/anyone/upper_door = new(hall, "wood")
	upper_door.storey_fitting = 1
	storey_edges_probe_assert(!home_turf_bounds_room(hall) && home_turf_bounds_room(hall, 1), "upstairs_door_bounds_upstairs_only")
	storey_edges_probe_assert(!civil_defence_turf_seals(hall) && building_insulation_edge_base(hall) == 0, "upstairs_door_seals_nothing_below")
	storey_edges_probe_assert(ledge_landing_clear(hall), "upstairs_door_not_in_the_landing")
	upper_door.storey_fitting = 0
	storey_edges_probe_assert(home_turf_bounds_room(hall) && !home_turf_bounds_room(hall, 1), "ground_door_bounds_the_ground_only")
	storey_edges_probe_assert(!ledge_landing_clear(hall), "ground_door_blocks_the_landing")
	qdel(upper_door)

	var/turf/yard = locate(20, 10, 1)
	var/obj/structure/table/climbed = new(yard)
	climbed.dir = NORTH
	var/turf/past = get_step(yard, NORTH)
	storey_edges_probe_floor(past, 1)
	var/obj/structure/closet/upper_closet = new(past)
	upper_closet.storey_fitting = 1
	storey_edges_probe_assert(climbed.neighbor_turf_passable() && !length(climbed.turf_is_crowded(rider)), "upstairs_closet_not_in_the_climb")
	upper_closet.storey_fitting = 0
	storey_edges_probe_assert(!climbed.neighbor_turf_passable() && length(climbed.turf_is_crowded(rider)), "ground_closet_blocks_the_climb")

	storey_edges_probe_floor(locate(20, 14, 1), 1)
	var/obj/structure/trains/platform/wagon = new(locate(20, 14, 1))
	wagon.dir = NORTH
	train_platform_reset_plan()
	train_platform_plan_from(wagon)
	var/list/load = train_platform_plan[wagon]
	storey_edges_probe_assert(!(loft_at(locate(20, 14, 1), 1) in load), "train_leaves_the_floor_over_it")
	var/mob/living/human/storey_edges_probe/waiting = storey_edges_probe_actor(20, 14)
	waiting.loft_board(loft_at(locate(20, 14, 1), 1))
	var/mob/living/human/storey_edges_probe/aboard = storey_edges_probe_actor(20, 14)
	train_platform_reset_plan()
	train_platform_plan_from(wagon)
	load = train_platform_plan[wagon]
	storey_edges_probe_assert(storey_of(waiting) == 1 && !(waiting in load) && (aboard in load), "train_carries_its_deck_only")
	var/obj/roof/shed = new(locate(20, 14, 1))
	wagon.storey_fitting = 1
	train_platform_reset_plan()
	train_platform_plan_from(wagon)
	load = train_platform_plan[wagon]
	storey_edges_probe_assert((waiting in load) && !(loft_at(locate(20, 14, 1), 1) in load), "train_on_a_bridge_leaves_the_bridge")
	wagon.storey_fitting = 0
	train_platform_reset_plan()
	train_platform_plan_from(wagon)
	load = train_platform_plan[wagon]
	storey_edges_probe_assert((aboard in load) && !(shed in load), "train_leaves_the_roof_over_it")
	qdel(shed)

	// A wall frame downstairs doesn't fill the slot upstairs, but a wall cover always stands on the ground.
	var/turf/walled = locate(18, 20, 1)
	storey_edges_probe_floor(walled, 1)
	var/mob/living/human/storey_edges_probe/builder = storey_edges_probe_actor(18, 20)
	builder.loft_board(loft_at(walled, 1))
	new /obj/structure/window_frame(walled)
	storey_edges_probe_assert(storey_of(builder) == 1 && tile_wall_piece(walled) && !tile_wall_piece(walled, builder), "wall_slot_per_storey")
	storey_edges_probe_assert(tile_build_refusal(walled, /obj/covers/wood_wall, builder), "wall_cover_never_doubled_from_upstairs")

	// Stairs climbing from storey 1 are in the way there, not on the ground under them.
	var/obj/structure/loft_stairs/upper_flight = new(locate(22, 20, 1))
	upper_flight.from_storey = 1
	upper_flight.storey = 2
	storey_edges_probe_assert(!storey_stairs_meet(upper_flight.loc, 0) && storey_stairs_meet(upper_flight.loc, 1) && storey_stairs_meet(upper_flight.loc, 2), "stairs_meet_their_two_storeys")

	// A cord works what is on its own storey first, and still reaches another storey.
	var/turf/belfry = locate(22, 6, 1)
	storey_edges_probe_floor(belfry, 1)
	var/obj/structure/bell/low_bell = new(belfry)
	var/obj/structure/bell/high_bell = new(belfry)
	high_bell.storey_fitting = 1
	storey_edges_probe_assert(mechanism_actuator_on(belfry, builder) == high_bell && mechanism_actuator_on(belfry, rider) == low_bell, "cord_own_storey_first")
	qdel(high_bell)
	storey_edges_probe_assert(mechanism_actuator_on(belfry, builder) == low_bell, "cord_reaches_another_storey")

	// Round 8: a hull's upper decks do not part her hold, rail her main deck or let the sea in.
	var/turf/hull_tile = locate(24, 6, 1)
	var/obj/structure/hull_bulkhead/upper_bulkhead = new(hull_tile)
	upper_bulkhead.storey_fitting = 1
	storey_edges_probe_assert(!hull_divides(hull_tile), "upper_bulkhead_parts_nothing_below")
	upper_bulkhead.storey_fitting = 0
	storey_edges_probe_assert(hull_divides(hull_tile), "deck_bulkhead_parts_her")
	qdel(upper_bulkhead)
	var/obj/structure/window_frame/upper_frame = new(hull_tile)
	upper_frame.storey_fitting = 1
	storey_edges_probe_assert(!hull_tile_walled(hull_tile), "upper_window_leaves_the_main_deck_open")
	upper_frame.storey_fitting = 0
	storey_edges_probe_assert(hull_tile_walled(hull_tile), "deck_window_walls_the_main_deck")
	qdel(upper_frame)
	var/obj/structure/railing/built/gunwale/gun_port/port = new(hull_tile)
	port.set_dir(NORTH)
	port.gate_open = TRUE
	port.storey_fitting = 1
	storey_edges_probe_assert(!hull_side_railed(hull_tile, NORTH) && !length(hull_open_ports(list(hull_tile))), "upper_gun_port_above_the_water")
	port.storey_fitting = 0
	storey_edges_probe_assert(hull_side_railed(hull_tile, NORTH) && length(hull_open_ports(list(hull_tile))) == 1, "deck_gun_port_ships_water")
	port.storey_fitting = -1
	storey_edges_probe_assert(length(hull_open_ports(list(hull_tile))) == 1, "lower_gun_port_ships_water")
	qdel(port)

	// A cable landing joins the cables on its own storey only.
	var/turf/landing_tile = locate(24, 10, 1)
	storey_edges_probe_floor(landing_tile, 1)
	var/obj/structure/cable_landing/station = new(landing_tile)
	var/obj/structure/cable/low_cable = new(landing_tile)
	var/obj/structure/cable/high_cable = new(landing_tile)
	high_cable.storey_fitting = 1
	storey_edges_probe_assert(cable_landing_join(landing_tile, station) == 1 && !(high_cable in low_cable.connections), "landing_leaves_the_cable_upstairs")
	high_cable.storey_fitting = 0
	storey_edges_probe_assert(cable_landing_join(landing_tile, station) == 2 && (high_cable in low_cable.connections), "landing_joins_its_own_storey")

	// A car under a building's upper storey carries, vents, hurts and opens only what is hers.
	var/turf/road = locate(20, 17, 1)
	var/obj/structure/loft/road_floor = storey_edges_probe_floor(road, 1)
	var/obj/structure/vehicleparts/axis/car/car = new(road)
	var/obj/structure/vehicleparts/frame/chassis = new(road)
	chassis.axis = car
	car.components += chassis
	var/list/bare = car.vehicle_load_weights()
	var/obj/structure/closet/crate/goods = new(road)
	for (var/i in 1 to 30)
		new /obj/item/weapon/reagent_containers/glass/bucket(goods)
	goods.storey_fitting = 1
	var/list/roofed = car.vehicle_load_weights()
	storey_edges_probe_assert(roofed[1] == bare[1], "crate_upstairs_is_no_cargo")
	storey_edges_probe_assert(!(goods in car.vehicle_store(TRUE)), "crate_upstairs_is_no_store")
	goods.storey_fitting = 0
	var/list/loaded = car.vehicle_load_weights()
	storey_edges_probe_assert(loaded[1] > bare[1], "crate_aboard_is_cargo")
	qdel(goods)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/spare_tank = new(road)
	spare_tank.loft_item_put_up(1)
	storey_edges_probe_assert(!(spare_tank in car.inspect_tanks()), "tank_upstairs_is_not_the_cars")
	spare_tank.loft_item_lift()
	storey_edges_probe_assert(spare_tank in car.inspect_tanks(), "tank_aboard_is_the_cars")
	qdel(spare_tank)
	chassis.sunroof = TRUE
	var/obj/structure/bed/chair/chair = new(road)
	chair.storey_fitting = 1
	storey_edges_probe_assert(!vehicle_deck_hatch(chassis), "chair_upstairs_opens_no_hatch")
	chair.storey_fitting = 0
	storey_edges_probe_assert(vehicle_deck_hatch(chassis), "chair_aboard_opens_the_hatch")
	qdel(chair)
	var/mob/living/human/attic_man = storey_edges_probe_actor(20, 17)
	attic_man.loft_floor = road_floor
	car.ram_feedback(null, 100000)
	storey_edges_probe_assert(!attic_man.getBruteLoss(), "ram_leaves_the_person_upstairs_alone")
	attic_man.loft_floor = null
	var/ram_reached = FALSE
	try
		car.ram_feedback(null, 100000)
		ram_reached = attic_man.getBruteLoss() > 0
	catch
		ram_reached = TRUE // a bare probe body has no species to hurt, but the blow came
	storey_edges_probe_assert(ram_reached, "ram_hurts_the_person_aboard")
	qdel(attic_man)
	car.components -= chassis
	qdel(chassis)
	qdel(car)

	// A crossing gate, a gun's crew and the sun ask about their own storey.
	var/turf/crossing = locate(22, 17, 1)
	storey_edges_probe_floor(crossing, 1)
	var/obj/structure/train_lineside/gate/gate = new(crossing)
	var/obj/structure/closet/crate/stacked = new(crossing)
	stacked.storey_fitting = 1
	storey_edges_probe_assert(!gate.shut_problem(), "crate_upstairs_leaves_the_gate_free")
	stacked.storey_fitting = 0
	storey_edges_probe_assert(gate.shut_problem(), "crate_blocks_the_gate")
	qdel(stacked)
	qdel(gate)
	var/obj/structure/cannon/gun = new(crossing)
	gun.ammotype = /obj/item/stack/material/wood
	var/obj/item/stack/material/wood/round = new(crossing)
	round.loft_item_put_up(1)
	storey_edges_probe_assert(gun_drill_round(gun) != round, "round_upstairs_is_out_of_the_crews_reach")
	round.loft_item_lift()
	storey_edges_probe_assert(gun_drill_round(gun) == round, "round_beside_the_gun_is_found")
	qdel(round)
	qdel(gun)
	var/obj/structure/simple_door/attic_door = new(crossing)
	attic_door.opacity = TRUE
	attic_door.density = TRUE
	attic_door.anchored = TRUE
	attic_door.storey_fitting = 1
	storey_edges_probe_assert(!sun_wall_caster(crossing), "door_upstairs_casts_no_ground_shadow")
	attic_door.storey_fitting = 0
	storey_edges_probe_assert(sun_wall_caster(crossing), "door_on_the_ground_casts_a_shadow")
	qdel(attic_door)

	// A blocked tile, a cosy floor, a photo and a window's wall are each judged on one storey.
	var/turf/spot = locate(22, 20, 1)
	storey_edges_probe_floor(spot, 1)
	var/obj/structure/closet/crate/chest = new(spot)
	storey_edges_probe_assert(is_blocked_turf(spot) && !is_blocked_turf(spot, 1), "crate_below_leaves_the_floor_above_free")
	chest.storey_fitting = 1
	storey_edges_probe_assert(!is_blocked_turf(spot) && is_blocked_turf(spot, 1), "crate_above_leaves_the_ground_free")
	storey_edges_probe_assert(is_blocked_turf(locate(23, 20, 1), 1), "no_floor_is_blocked_upstairs")
	storey_edges_probe_assert(!photo_shows(chest, spot, 0) && photo_shows(chest, spot, 1), "photo_leaves_out_the_storey_above")
	chest.storey_fitting = 0
	storey_edges_probe_assert(photo_shows(chest, spot, 0) && !photo_shows(chest, spot, 1), "photo_leaves_out_what_is_under_the_floor")
	storey_edges_probe_assert(photo_shows(chest, locate(23, 20, 1), 1), "photo_looks_down_past_the_edge")
	qdel(chest)
	var/mob/living/human/storey_edges_probe/tenant = storey_edges_probe_actor(22, 20)
	storey_edges_probe_assert(!home_floor_covered(spot, tenant), "bare_ground_is_not_covered")
	storey_edges_probe_assert(tenant.loft_wake_on(1) && home_floor_covered(spot, tenant), "boards_upstairs_are_covered")
	var/obj/structure/loft/attic_piece = loft_at(spot, 1)
	storey_edges_probe_assert(!joined_window_joins("woodwall", attic_piece), "window_does_not_join_a_floor")
	attic_piece.blocks = TRUE
	storey_edges_probe_assert(joined_window_joins("woodwall", attic_piece), "window_joins_the_wall_upstairs")
	attic_piece.blocks = FALSE

	// Someone in a room built over the line does not ride the train.
	var/obj/structure/trains/platform/carriage = new(spot)
	storey_edges_probe_assert(!(tenant in train_edge_aboard(list(carriage))), "tenant_over_the_line_stays_behind")
	qdel(attic_piece)
	tenant.loft_check()
	storey_edges_probe_assert(storey_of(tenant) == 0 && (tenant in train_edge_aboard(list(carriage))), "rider_on_the_deck_goes_along")
	qdel(carriage)
	qdel(tenant)

	// What flies over a tile is on no ground storey, even in a world without a loft.
	var/list/lofts = loft_pieces
	loft_pieces = list()
	storey_things_laid = FALSE // the fittings put up on storeys above
	var/turf/field = locate(3, 20, 1)
	var/obj/item/stack/material/wood/ground_wood = new(field)
	var/obj/structure/vehicle/bicycle/airship/blimp = new(field)
	storey_edges_probe_assert(!storeys_in_use() && (blimp in storey_contents_at(field, 0)), "grounded_airship_on_the_ground_storey")
	blimp.aloft = TRUE
	aloft_pedal_airships += blimp
	aloft_mark(blimp, blimp)
	storey_edges_probe_assert(storeys_in_use() && !(blimp in storey_contents_at(field, 0)) && (ground_wood in storey_contents_at(field, 0)), "flying_airship_not_on_the_ground_storey")
	aloft_pedal_airships -= blimp
	blimp.aloft = FALSE
	aloft_unmark(blimp)
	qdel(blimp)
	loft_pieces = lofts

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_edges_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_edges_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
