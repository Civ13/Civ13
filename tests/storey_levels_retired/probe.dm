// Full-source probe: storeys in place of the upper building levels
// (storey_levels_retired.dm). A new roof lays a rooftop storey instead of a
// floor on the level above; lofts and stairs under it lift the rooftop;
// building on top of a rooftop makes it a floor; a roof coming down drops its
// rooftop; nothing is built on the retired level; ladders and Climb Up reach
// the storeys.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/storey_levels_retired_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_levels_retired_probe/New()
	map = src

/turf/floor/plating/storey_levels_retired_probe

/mob/living/human/storey_levels_retired_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_levels_retired_probe_checks = 0

/proc/storey_levels_retired_probe_assert(ok, label)
	storey_levels_retired_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_levels_retired_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_levels_retired_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_levels_retired_probe_build(x, y, path, mob/user, dir = SOUTH)
	var/obj/O = new path(locate(x, y, 1))
	O.dir = dir
	storey_fitting_settle(O, user)
	return O

/proc/storey_levels_retired_probe_roof(x, y)
	var/turf/T = locate(x, y, 1)
	new /obj/roof/wood(T)
	return storey_roof_top_lay(T)

/proc/storey_levels_retired_probe_run()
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
	map = new /obj/map_metadata/storey_levels_retired_probe
	map.building_levels = 4
	map.building_level_standing = TRUE
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	building_collapse_running = TRUE
	// Level 2 stands in for an upper building level.
	building_compiled_maxz = 1
	storey_levels_retired_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	storey_levels_retired_probe_assert(!storeys_replace_levels(), "off_by_default")
	map.storeys_replace_levels = TRUE
	storey_levels_retired_probe_assert(storey_retired_level(2) && !storey_retired_level(1), "level_two_retired")

	// Nothing more goes up on the retired level, and no stairs climb to it.
	storey_levels_retired_probe_assert(findtext(tile_build_refusal(locate(5, 5, 2), /obj/covers/wood) || "", "storeys"), "no_floor_up_there")
	storey_levels_retired_probe_assert(findtext(tile_build_refusal(locate(5, 5, 1), /obj/covers/wood/stairs) || "", "loft stairs"), "no_stairs_to_it")
	storey_levels_retired_probe_assert(findtext(tile_build_refusal(locate(5, 5, 2), /obj/covers/wood/stairs) || "", "storeys"), "no_stairs_on_it")
	storey_levels_retired_probe_assert(isnull(storey_retired_level_build_refusal(locate(5, 5, 1), /obj/covers/wood)), "ground_floors_fine")
	storey_levels_retired_probe_assert(findtext(building_roof_error(locate(5, 5, 2)) || "", "storeys"), "no_roof_up_there")
	storey_levels_retired_probe_assert(storey_placed_ladder_refused(list(locate(5, 5, 1), locate(5, 5, 2)), list()), "no_ladder_to_it")

	// A roof built by hand lays a rooftop, not a floor on level 2.
	var/mob/living/human/storey_levels_retired_probe/bob = storey_levels_retired_probe_actor(11, 11, "Bob")
	new /obj/structure/mine_support/stone(locate(12, 11, 1))
	var/turf/RT = locate(11, 10, 1)
	storey_levels_retired_probe_assert(isnull(building_floor_above_error(RT)), "roof_will_have_a_top")
	var/obj/roof/R = building_construct_roof(RT, /obj/roof/wood, bob, null)
	storey_levels_retired_probe_assert(R && R.loc == RT, "roof_built")
	var/obj/structure/loft/built/roof_top/top = storey_roof_top_at(RT)
	storey_levels_retired_probe_assert(top && top.storey == 1 && top.invisibility == storey_hide_level(1), "rooftop_on_storey_one")
	storey_levels_retired_probe_assert(!(locate(/obj/covers) in locate(11, 10, 2)) && world.maxz == 2, "nothing_on_level_two")
	storey_levels_retired_probe_assert(!R.building_pair_id, "roof_unpaired")

	// Stairs and a loft built under it lift the rooftop over them.
	for (var/x = 12 to 13)
		storey_levels_retired_probe_roof(x, 10)
	storey_levels_retired_probe_assert(isnull(storey_land_build_refusal(RT, /obj/structure/loft_stairs/built, bob)), "stairs_under_a_rooftop")
	var/obj/structure/loft_stairs/built/S = storey_levels_retired_probe_build(11, 10, /obj/structure/loft_stairs/built, bob, EAST)
	storey_levels_retired_probe_assert(S.storey == 1 && top.storey == 2 && top.invisibility == storey_hide_level(2), "stairs_lift_the_rooftop")
	var/turf/LT = locate(12, 10, 1)
	storey_levels_retired_probe_assert(isnull(storey_land_build_refusal(LT, /obj/structure/loft/built, bob)), "loft_under_a_rooftop")
	var/obj/structure/loft/built/roof_top/top2 = storey_roof_top_at(LT)
	var/obj/structure/loft/built/F = storey_levels_retired_probe_build(12, 10, /obj/structure/loft/built, bob)
	storey_levels_retired_probe_assert(F.storey == 1 && top2.storey == 2 && storey_top_floor(LT) == 1, "loft_lifts_the_rooftop")
	storey_levels_retired_probe_assert(storey_roof_top_level(LT) == 2, "rooftop_over_the_loft")

	// Building on top of a rooftop makes it a floor; a new rooftop goes over.
	var/obj/structure/loft/built/roof_top/top3 = storey_levels_retired_probe_roof(20, 10)
	var/mob/living/human/storey_levels_retired_probe/ann = storey_levels_retired_probe_actor(20, 10, "Ann")
	storey_levels_retired_probe_assert(ann.loft_board(top3) && ann.loft_floor == top3 && storey_of(ann) == 1, "ann_on_the_rooftop")
	var/obj/item/thing = new /obj/item/weapon/hammer(locate(20, 10, 1))
	thing.loft_item_put_up(1)
	var/obj/structure/loft_stairs/built/S2 = storey_levels_retired_probe_build(20, 10, /obj/structure/loft_stairs/built, ann, NORTH)
	storey_levels_retired_probe_assert(S2.from_storey == 1 && S2.storey == 2, "stairs_from_the_rooftop")
	storey_levels_retired_probe_assert(QDELETED(top3), "rooftop_retired")
	var/obj/structure/loft/floor_now = ann.loft_floor
	storey_levels_retired_probe_assert(floor_now && !QDELETED(floor_now) && floor_now.storey == 1 && !istype(floor_now, /obj/structure/loft/built/roof_top), "ann_on_a_plain_floor")
	storey_levels_retired_probe_assert(storey_of(thing) == 1 && thing.loc == locate(20, 10, 1), "her_hammer_stays_up")
	var/obj/structure/loft/built/roof_top/top4 = storey_roof_top_at(locate(20, 10, 1))
	storey_levels_retired_probe_assert(top4 && top4.storey == 3, "new_rooftop_over_the_stairs")

	// A roof coming down drops its rooftop, and whoever stood on it.
	var/obj/structure/loft/built/roof_top/top5 = storey_levels_retired_probe_roof(22, 10)
	var/mob/living/human/storey_levels_retired_probe/carl = storey_levels_retired_probe_actor(22, 10, "Carl")
	carl.loft_board(top5)
	qdel(locate(/obj/roof) in locate(22, 10, 1))
	storey_levels_retired_probe_assert(QDELETED(top5) && !carl.loft_floor && !storey_roof_top_at(locate(22, 10, 1)), "roof_down_rooftop_down")

	// Ladders: leaning on a rooftop from outside, never through a roof.
	var/obj/structure/loft/built/roof_top/top6 = storey_levels_retired_probe_roof(25, 16)
	var/mob/living/human/storey_levels_retired_probe/dan = storey_levels_retired_probe_actor(24, 15, "Dan")
	var/list/why = list()
	var/list/spot = storey_ladder_spot(locate(25, 15, 1), dan, why)
	storey_levels_retired_probe_assert(spot && spot[1] == 0 && spot[2] == NORTH, "ladder_leans_on_the_rooftop")
	storey_levels_retired_probe_assert(!storey_ladder_spot(locate(25, 16, 1), dan, why) && findtext(why[1], "roof over you"), "no_ladder_through_the_roof")
	storey_levels_retired_probe_assert(!storey_ladder_spot(locate(5, 25, 1), dan, why), "nothing_to_lean_on")
	var/obj/structure/loft_stairs/upper_ladder/U = new(locate(25, 15, 1))
	U.from_storey = 0
	U.storey = 1
	U.lean_dir = NORTH
	storey_levels_retired_probe_assert(U.top_turf() == locate(25, 16, 1), "ladder_top_on_the_rooftop")
	dan.forceMove(locate(25, 15, 1))
	storey_levels_retired_probe_assert(dan.loft_climb(U) && dan.loft_floor == top6, "dan_climbs_the_ladder")
	// In a house, a ladder climbs straight to the loft over it.
	var/obj/structure/loft/built/F13 = storey_levels_retired_probe_build(13, 10, /obj/structure/loft/built, bob)
	storey_levels_retired_probe_assert(F13.storey == 1, "second_loft_board")
	var/list/in_house = storey_ladder_spot(locate(13, 10, 1), bob, why)
	storey_levels_retired_probe_assert(in_house && in_house[2] == 0, "ladder_up_to_the_loft")

	// Climb Up a wall onto the rooftop over it.
	new /obj/covers/wood_wall(locate(15, 20, 1))
	var/obj/structure/loft/built/roof_top/top7 = storey_levels_retired_probe_roof(15, 20)
	var/mob/living/human/storey_levels_retired_probe/eve = storey_levels_retired_probe_actor(15, 19, "Eve")
	eve.set_dir(NORTH)
	storey_levels_retired_probe_assert(storey_ledge_climb_applies(eve), "eve_climbs_storeys")
	why = list()
	storey_levels_retired_probe_assert(storey_ledge_destination(eve, NORTH, why) == top7, "wall_top_is_the_rooftop")
	storey_levels_retired_probe_assert(!storey_ledge_destination(eve, EAST, why) && findtext(why[1], "no wall"), "no_wall_east")
	new /obj/roof/wood(locate(15, 19, 1))
	storey_levels_retired_probe_assert(!storey_ledge_destination(eve, NORTH, why) && findtext(why[1], "roof or floor over you"), "roofed_climber_refused")

	// Up on the second floor, the boards underfoot are no loft floor already laid overhead.
	var/turf/F2 = locate(5, 15, 1)
	new /obj/structure/roof_support(locate(5, 16, 1))
	new /obj/structure/roof_support(locate(6, 16, 1))
	storey_levels_retired_probe_roof(5, 15)
	storey_levels_retired_probe_roof(6, 15)
	var/mob/living/human/storey_levels_retired_probe/fay = storey_levels_retired_probe_actor(6, 15, "Fay")
	storey_levels_retired_probe_build(5, 15, /obj/structure/loft/built, fay)
	var/obj/structure/loft/built/second = storey_levels_retired_probe_build(6, 15, /obj/structure/loft/built, fay)
	storey_levels_retired_probe_assert(findtext(storey_land_build_refusal(locate(6, 15, 1), /obj/structure/loft/built, fay) || "", "already a loft floor"), "no_second_floor_twice")
	fay.loft_board(second)
	storey_levels_retired_probe_assert(storey_of(fay) == 1, "fay_on_the_second_floor")
	storey_levels_retired_probe_build(5, 15, /obj/structure/loft_stairs/built, fay, EAST)
	storey_levels_retired_probe_assert(storey_locate(/obj/structure/loft/built, locate(6, 15, 1), fay) == second, "boards_underfoot_found")
	storey_levels_retired_probe_assert(!one_per_tile_taken(/obj/structure/loft/built, locate(6, 15, 1), fay), "boards_underfoot_do_not_count")
	storey_levels_retired_probe_assert(findtext(storey_land_build_refusal(locate(6, 15, 1), /obj/structure/loft/built, fay) || "", "Nothing would hold"), "third_floor_needs_walls_below")
	storey_levels_retired_probe_roof(6, 16)
	storey_levels_retired_probe_build(6, 16, /obj/structure/loft/built, eve)
	storey_levels_retired_probe_build(6, 16, /obj/structure/loft/wall/built, fay)
	var/refused = storey_land_build_refusal(locate(6, 15, 1), /obj/structure/loft/built, fay)
	storey_levels_retired_probe_assert(isnull(refused), "third_floor_allowed: [refused]")
	var/obj/structure/loft/built/third = storey_levels_retired_probe_build(6, 15, /obj/structure/loft/built, fay)
	storey_levels_retired_probe_assert(third.storey == 2 && fay.loft_floor == second, "third_floor_laid")
	storey_levels_retired_probe_assert(findtext(storey_land_build_refusal(locate(6, 15, 1), /obj/structure/loft/built, fay) || "", "already a floor"), "no_third_floor_twice")
	new /obj/structure/table(F2)
	storey_levels_retired_probe_assert(one_per_tile_taken(/obj/structure/table, F2, eve) && !one_per_tile_taken(/obj/structure/table, F2, fay), "furniture_still_one_per_tile")

	// The same once the upper levels are gone from the world: plain stairs are refused, and those already built say why.
	world.maxz = 1
	var/turf/ST = locate(5, 5, 1)
	storey_levels_retired_probe_assert(!multiz_level_above(1), "no_level_above")
	storey_levels_retired_probe_assert(findtext(tile_build_refusal(ST, /obj/covers/wood/stairs) || "", "loft stairs"), "no_stairs_without_levels")
	storey_levels_retired_probe_assert(isnull(storey_retired_level_build_refusal(ST, /obj/covers/wood)), "floors_fine_without_levels")
	storey_levels_retired_probe_assert(!build_marker_built("stairs", locate(6, 5, 1)), "peg_waits_for_stairs")
	storey_levels_retired_probe_build(6, 5, /obj/structure/loft_stairs/built, eve, EAST)
	storey_levels_retired_probe_assert(build_marker_built("stairs", locate(6, 5, 1)), "loft_stairs_answer_the_peg")
	var/obj/covers/wood/stairs/old_stairs = new(ST)
	why = list()
	storey_levels_retired_probe_assert(!stairs_destination(eve, old_stairs, why) && findtext(why[1], "loft stairs"), "old_stairs_say_why")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_levels_retired_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_levels_retired_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
