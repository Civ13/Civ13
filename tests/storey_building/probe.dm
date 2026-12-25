// Full-source probe: what holds a loft storey up (storey_building.dm). Building
// a loft floor and stairs in a house, support reach and tiers, load adding up
// storey by storey, the hillside holding a loft, sagging and collapse, and the
// pillar on a loft carrying the storey above it.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_building_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_building_probe/New()
	map = src

/turf/floor/plating/storey_building_probe

/mob/living/human/storey_building_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_building_probe_checks = 0

/proc/storey_building_probe_assert(ok, label)
	storey_building_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_building_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_building_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_building_probe_refusal(x, y, path, mob/user = null)
	return storey_land_build_refusal(locate(x, y, 1), path, user)

/proc/storey_building_probe_build(x, y, path, mob/user, dir = SOUTH)
	var/obj/O = new path(locate(x, y, 1))
	O.dir = dir
	storey_fitting_settle(O, user)
	return O

/proc/storey_building_probe_run()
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
	map = new /obj/map_metadata/storey_building_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	building_collapse_running = TRUE
	storey_building_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	storey_building_probe_assert(storey_built_piece_type(/obj/structure/loft/wall/built/stone) && !storey_built_piece_type(/obj/structure/loft/wall), "built_pieces_known")

	// A house: roofed, a stone pillar inside, stairs up to the loft.
	for (var/x = 10 to 16)
		for (var/y = 10 to 12)
			new /obj/roof/wood(locate(x, y, 1))
	new /obj/structure/mine_support/stone(locate(12, 11, 1))
	var/mob/living/human/storey_building_probe/bob = storey_building_probe_actor(15, 12, "Bob")
	var/mob/living/human/storey_building_probe/ann = storey_building_probe_actor(11, 10, "Ann")
	var/obj/structure/loft_stairs/built/S1 = storey_building_probe_build(11, 10, /obj/structure/loft_stairs/built, bob, EAST)
	storey_building_probe_assert(S1.from_storey == 0 && S1.storey == 1 && !S1.storey_fitting, "ground_stairs_climb_to_the_loft")
	var/obj/structure/loft/built/F1 = storey_building_probe_build(12, 10, /obj/structure/loft/built, bob)
	var/obj/structure/loft/built/F1b = storey_building_probe_build(13, 10, /obj/structure/loft/built, bob)
	storey_building_probe_build(13, 11, /obj/structure/loft/built, bob)
	storey_building_probe_assert(F1.storey == 1 && F1b.storey == 1 && F1.invisibility == storey_hide_level(1), "ground_builder_lays_the_loft")

	// Loft walls: built up on a storey, never from the room below.
	storey_building_probe_assert(findtext(storey_building_probe_refusal(12, 10, /obj/structure/loft/wall/built, bob), "climb up"), "walls_not_from_the_room")
	storey_building_probe_assert(ann.loft_climb(S1) && ann.loft_floor == F1, "ann_up_on_the_loft")
	storey_building_probe_assert(isnull(storey_building_probe_refusal(12, 10, /obj/structure/loft/wall/built, ann)), "wall_on_the_loft")
	storey_building_probe_assert(isnull(storey_build_refusal(ann, /obj/structure/loft/wall/built)), "up_there_walls_may_be_built")
	var/obj/structure/loft/wall/built/W = storey_building_probe_build(12, 10, /obj/structure/loft/wall/built, ann)
	storey_building_probe_assert(W.storey == 1 && W.blocks && W.invisibility == storey_hide_level(1) && W.ghost, "wall_on_anns_storey")
	storey_building_probe_assert(findtext(storey_building_probe_refusal(12, 10, /obj/structure/loft/wall/built, ann), "already"), "one_wall_per_tile")
	storey_building_probe_assert(W.building_support_tier() == BUILDING_TIER_WOOD && storey_structural_at(locate(12, 10, 1), 1) == F1, "wooden_wall_tier")
	var/obj/structure/loft/wall/built/stone/stone_wall = new(locate(20, 20, 1))
	stone_wall.storey = 1
	storey_building_probe_assert(stone_wall.building_support_tier() == BUILDING_TIER_STONE && !stone_wall.wooden, "stone_wall_tier")
	qdel(stone_wall)
	storey_building_probe_assert(ann.loft_step(EAST) && ann.loft_floor == F1b, "ann_walks_out_of_the_wall")
	storey_building_probe_assert(!ann.loft_step(WEST) && ann.loft_floor == F1b, "the_wall_blocks_her")

	// Stairs from the loft to a second storey.
	storey_building_probe_assert(findtext(storey_building_probe_refusal(13, 10, /obj/structure/loft/built, ann), "stairs lead up"), "second_storey_grows_from_stairs")
	storey_building_probe_assert(isnull(storey_building_probe_refusal(13, 10, /obj/structure/loft_stairs/built, ann)), "stairs_on_the_loft")
	var/obj/structure/loft_stairs/built/S2 = storey_building_probe_build(13, 10, /obj/structure/loft_stairs/built, ann, NORTH)
	storey_building_probe_assert(S2.from_storey == 1 && S2.storey == 2 && S2.storey_fitting == 1 && storey_of(S2) == 1, "stairs_from_the_loft")
	storey_building_probe_assert(S2.invisibility == storey_hide_level(1), "stairs_hidden_from_the_room")
	storey_building_probe_assert(findtext(storey_building_probe_refusal(13, 10, /obj/structure/loft_stairs/built, ann), "already"), "one_flight_per_storey")
	storey_building_probe_assert(findtext(storey_building_probe_refusal(13, 10, /obj/structure/loft/built, ann), "not over them"), "no_boards_over_the_stairs")
	storey_building_probe_assert(findtext(storey_building_probe_refusal(13, 10, /obj/structure/loft/wall/built, ann), "stairs"), "no_wall_on_the_stairs")
	storey_building_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(13, 11, 1) && storey_of(ann) == 1, "no_climb_walking_across")
	storey_building_probe_assert(isnull(storey_building_probe_refusal(13, 11, /obj/structure/loft/built, ann)), "floor_where_the_stairs_lead")
	var/list/info = storey_support_info(locate(13, 11, 1), 2)
	storey_building_probe_assert(info && info[1] == 2, "wall_holds_the_second_storey")
	var/obj/structure/loft/built/F2 = storey_building_probe_build(13, 11, /obj/structure/loft/built, ann)
	storey_building_probe_assert(F2.storey == 2 && F2.invisibility == storey_hide_level(2) && F2.storey_supported(), "second_storey_laid")
	storey_building_probe_assert(atom_height(F2) == 6, "two_storeys_six_levels")

	// Up and down the second flight.
	storey_building_probe_assert(ann.loft_step(SOUTH) && ann.loft_floor == F1b, "back_onto_the_stairs_tile")
	storey_building_probe_assert(findtext(ann.loft_climb_refusal(S1) || "", "already"), "ground_stairs_not_climbed_from_the_loft")
	ann.storey_stairs_climb_after(S2, locate(13, 10, 1))
	storey_building_probe_assert(ann.loft_floor == F2 && ann.loc == F2.loc && ann.invisibility == storey_hide_level(2), "walked_up_to_storey_two")
	storey_building_probe_assert(atom_height(ann) == 6, "ann_six_levels_up")
	bob.forceMove(locate(13, 12, 1))
	storey_building_probe_assert(get_dist(ann, bob) == 1 && !in_range(ann, bob), "out_of_reach_of_the_room")
	storey_building_probe_assert(ann.loft_step(SOUTH) && ann.loft_floor == F1b && ann.loc == locate(13, 10, 1), "down_to_the_loft")
	ann.storey_stairs_climb_after(S2, locate(12, 12, 1))
	storey_building_probe_assert(ann.loft_floor == F1b, "climb_needs_her_on_the_stairs")

	// How high: the rules stop only where the storeys can no longer be drawn apart.
	var/top = 1
	while (storey_hide_level(top + 1))
		top++
	storey_building_probe_assert(top >= 5, "many_storeys_possible")
	var/obj/structure/loft/high = new(locate(25, 25, 1))
	high.storey = top
	var/obj/structure/loft/was = ann.loft_floor
	ann.loft_floor = high
	storey_building_probe_assert(findtext(storey_building_probe_refusal(13, 10, /obj/structure/loft_stairs/built, ann), "any higher"), "top_storey_has_no_stairs")
	high.storey = top - 1
	storey_building_probe_assert(isnull(storey_building_probe_refusal(14, 12, /obj/structure/loft_stairs/built, ann)), "below_the_top_stairs_go_on")
	ann.loft_floor = was
	qdel(high)

	// A loft at the height of the hill beside it.
	map.terrain_height_file = "storey_building_probe"
	var/text = "civ13-terrain-heights 2\nsize 30 30\nz 1\n"
	for (var/y = 1 to 30)
		text += "000000000000000000603000000000\n"
	map.terrain_heights_cache = terrain_heights_parse(text, 30, 30, 1)
	storey_building_probe_assert(!map.terrain_heights_cache.error && terrain_height_at(locate(21, 5, 1)) == 3 && terrain_height_at(locate(19, 5, 1)) == 6, "hill_read")
	new /obj/roof/wood(locate(20, 5, 1))
	var/obj/structure/loft/built/H1 = new(locate(20, 5, 1))
	storey_building_probe_assert(H1.storey_supported(), "hillside_holds_it")
	storey_building_probe_assert(storey_hill_level_with(locate(21, 5, 1), locate(20, 5, 1), 1), "hill_level_with_the_loft")
	storey_building_probe_assert(!storey_hill_level_with(locate(19, 5, 1), locate(20, 5, 1), 1), "higher_hill_not_level")
	storey_building_probe_assert(storey_hill_level_with(locate(19, 5, 1), locate(20, 5, 1), 2), "higher_hill_level_with_storey_two")
	var/mob/living/human/storey_building_probe/carl = storey_building_probe_actor(21, 5, "Carl")
	carl.forceMove(locate(20, 5, 1))
	storey_hill_step_on(carl, locate(20, 5, 1), locate(21, 5, 1))
	storey_building_probe_assert(carl.loft_floor == H1 && carl.loc == H1.loc, "walked_off_the_hill_onto_the_loft")
	storey_building_probe_assert(carl.loft_step(EAST) && !carl.loft_floor && carl.loc == locate(21, 5, 1), "walked_back_onto_the_hill")
	var/mob/living/human/storey_building_probe/dan = storey_building_probe_actor(20, 4, "Dan")
	dan.forceMove(locate(20, 5, 1))
	storey_hill_step_on(dan, locate(20, 5, 1), locate(20, 4, 1))
	storey_building_probe_assert(!dan.loft_floor, "from_level_ground_you_walk_under_it")
	dan.forceMove(locate(20, 4, 1))
	carl.forceMove(locate(20, 5, 1))
	storey_hill_step_on(carl, locate(20, 5, 1), locate(21, 5, 1))
	storey_building_probe_assert(carl.loft_floor == H1, "carl_back_up")
	storey_building_probe_assert(!carl.loft_step(WEST) && carl.loft_floor == H1, "higher_hill_is_a_bank_not_a_step")
	var/obj/structure/closet/crate = new(locate(21, 5, 1))
	crate.density = TRUE
	storey_building_probe_assert(!carl.loft_step(EAST) && carl.loft_floor == H1, "something_solid_on_the_hill")
	qdel(crate)
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	storey_building_probe_assert(!storey_hill_level_with(locate(21, 5, 1), locate(20, 5, 1), 1), "flat_map_no_hill_steps")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_building_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_building_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
