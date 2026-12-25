// Full-source probe: fire escapes (storey_fire_escape.dm). Iron landings bolted
// beside a house wall outside its roof, iron stairs up to them, a drop ladder
// that the ground can't reach until someone on the landing lets it down, and
// nothing but more fire escape built from a landing.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_fire_escape_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_fire_escape_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_fire_escape_probe

/mob/living/human/storey_fire_escape_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_fire_escape_probe_checks = 0

/proc/storey_fire_escape_probe_assert(ok, label)
	storey_fire_escape_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_fire_escape_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_fire_escape_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_fire_escape_probe_refusal(x, y, path, mob/user)
	return storey_land_build_refusal(locate(x, y, 1), path, user)

/proc/storey_fire_escape_probe_unsquashed(atom/A)
	var/matrix/M = A.transform
	return !M || (M.a == 1 && M.b == 0 && M.c == 0 && M.d == 0 && M.e == 1 && M.f == 0)

/proc/storey_fire_escape_probe_run()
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
	map = new /obj/map_metadata/storey_fire_escape_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	building_collapse_running = TRUE
	storey_fire_escape_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// The east wall of a house runs up x = 10; its roof is west of it, and one roofed tile outside.
	for (var/y = 6 to 14)
		new /turf/wall(locate(10, y, 1))
		new /obj/roof/wood(locate(9, y, 1))
	new /obj/roof/wood(locate(11, 14, 1))
	var/LANDING = /obj/structure/loft/built/fire_escape
	var/STAIRS = /obj/structure/loft_stairs/built/fire_escape
	var/LADDER = /obj/structure/loft_stairs/built/fire_escape/drop_ladder

	var/mob/living/human/storey_fire_escape_probe/ann = storey_fire_escape_probe_actor(11, 10, "Ann")
	var/mob/living/human/storey_fire_escape_probe/bob = storey_fire_escape_probe_actor(12, 10, "Bob")
	storey_fire_escape_probe_assert(storey_fire_escape_type(LANDING) && storey_fire_escape_type(LADDER) && storey_built_piece_type(LADDER), "types")

	// Landings: outside, beside the wall, held up by it.
	storey_fire_escape_probe_assert(isnull(storey_fire_escape_probe_refusal(11, 10, LANDING, ann)), "landing_beside_the_wall")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(13, 10, LANDING, ann), "bolted"), "landing_away_from_the_house")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 14, LANDING, ann), "roof"), "landing_never_under_the_roof")
	storey_fire_escape_probe_assert(tile_build_refusal(locate(13, 10, 1), LANDING, ann) == storey_fire_escape_probe_refusal(13, 10, LANDING, ann), "tile_refusal_asks_the_escape_rules")
	var/obj/structure/loft/built/fire_escape/L1 = new LANDING(locate(11, 10, 1))
	storey_piece_settle(L1, ann)
	storey_fire_escape_probe_assert(L1.storey == 1 && L1.structural && L1.storey_supported() && !L1.flammable && !L1.wooden, "landing_is_an_iron_first_storey")
	storey_fire_escape_probe_assert(L1.invisibility == storey_hide_level(1), "landing_drawn_on_its_storey")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 10, LANDING, ann), "already"), "one_landing_per_tile_and_storey")

	// Iron stairs from the ground up to it, climbed like loft stairs.
	storey_fire_escape_probe_assert(isnull(storey_fire_escape_probe_refusal(12, 10, STAIRS, bob)), "stairs_from_the_ground")
	var/obj/structure/loft_stairs/built/fire_escape/S = new STAIRS(locate(12, 10, 1))
	S.dir = WEST
	storey_piece_settle(S, bob)
	storey_fire_escape_probe_assert(S.from_storey == 0 && S.storey == 1 && S.top_turf() == locate(11, 10, 1), "stairs_climb_to_the_landing")
	storey_fire_escape_probe_assert(bob.loft_climb(S) && storey_of(bob) == 1 && storey_on_fire_escape(bob), "bob_climbs_onto_the_escape")
	storey_fire_escape_probe_assert(!storey_covered(bob), "out_in_the_weather")
	bob.loft_descend(S)
	storey_fire_escape_probe_assert(!bob.loft_floor, "bob_back_down")

	// From a landing, nothing but the fire escape is built.
	ann.loft_board(L1)
	storey_fire_escape_probe_assert(storey_on_fire_escape(ann), "ann_on_the_landing")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 10, /obj/structure/loft/built, ann), "only build more"), "no_loft_floor_from_a_landing")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 10, /obj/structure/loft/wall/built, ann), "only build more"), "no_loft_wall_on_a_landing")
	storey_fire_escape_probe_assert(isnull(storey_build_refusal(ann, STAIRS)) && isnull(storey_build_refusal(ann, LADDER)), "escape_pieces_built_up_there")
	storey_fire_escape_probe_assert(isnull(storey_fire_escape_probe_refusal(11, 10, STAIRS, ann)), "stairs_on_up_from_the_landing")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 10, LANDING, ann), "Nothing would hold"), "second_storey_needs_its_own_support")

	// A second landing along the wall, beside the first.
	storey_fire_escape_probe_assert(isnull(storey_fire_escape_probe_refusal(11, 11, LANDING, bob)), "second_landing_along_the_wall")
	var/obj/structure/loft/built/fire_escape/L2 = new LANDING(locate(11, 11, 1))
	storey_piece_settle(L2, bob)

	// Inside the house, a storey's own floor can't sprout a landing.
	var/obj/structure/loft/built/inside = new(locate(9, 10, 1))
	var/mob/living/human/storey_fire_escape_probe/cat = storey_fire_escape_probe_actor(9, 10, "Cat")
	cat.loft_board(inside)
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(9, 10, LANDING, cat), "outside of a house"), "no_landing_from_inside")

	// The drop ladder: hung under the first-storey landing, from it or from below.
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(13, 10, LADDER, bob), "lowest fire escape landing"), "ladder_needs_a_landing")
	storey_fire_escape_probe_assert(isnull(storey_fire_escape_probe_refusal(11, 10, LADDER, ann)), "ladder_hung_from_the_landing")
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D = new LADDER(locate(11, 10, 1))
	storey_piece_settle(D, ann)
	storey_fire_escape_probe_assert(D.from_storey == 0 && D.storey == 1 && D.top_turf() == locate(11, 10, 1), "ladder_spans_its_own_tile")
	storey_fire_escape_probe_assert(D.drawn_up && D.icon_state == "drop_ladder_up" && !D.invisibility, "hung_from_above_it_starts_drawn_up")
	storey_fire_escape_probe_assert(findtext(storey_fire_escape_probe_refusal(11, 10, LADDER, ann), "already climbs"), "one_ladder")

	// Nobody on the ground can reach a drawn-up ladder.
	bob.forceMove(locate(11, 10, 1))
	storey_fire_escape_probe_assert(!bob.loft_climb(D) && findtext(D.climb_refusal(bob), "drawn up"), "drawn_up_out_of_reach")
	D.attack_hand(bob)
	storey_fire_escape_probe_assert(D.drawn_up, "ground_cant_pull_it_down")

	// Ann lets it down by clicking the landing she stands on, steps aside, and Bob climbs it.
	var/obj/structure/loft/built/fire_escape/over = ann.loft_floor
	storey_fire_escape_probe_assert(istype(over) && over.hung_ladder() == D, "landing_knows_its_ladder")
	over.attack_hand(ann)
	storey_fire_escape_probe_assert(!D.drawn_up && D.icon_state == "drop_ladder", "landing_lets_it_down")
	ann.loft_board(L2)
	storey_fire_escape_probe_assert(bob.loft_climb(D) && bob.loft_floor == L1, "bob_climbs_the_ladder")
	L1.AltClick(bob)
	storey_fire_escape_probe_assert(D.drawn_up, "drawn_up_after_him")
	storey_fire_escape_probe_assert(findtext(D.descent_refusal(bob), "drawn up"), "drawn_up_ladder_wont_take_him_down")
	L1.attack_hand(bob)
	storey_fire_escape_probe_assert(!D.drawn_up, "let_down_again")
	L1.attack_hand(bob)
	storey_fire_escape_probe_assert(!bob.loft_floor && bob.loc == D.loc, "landing_click_climbs_down")
	D.AltClick(bob)
	storey_fire_escape_probe_assert(D.drawn_up, "pushed_up_from_the_ground")

	// The slide ends on the new picture.
	bob.forceMove(locate(13, 10, 1))
	D.set_drawn_up(FALSE, null)
	storey_fire_escape_probe_assert(D.icon_state == "drop_ladder" && storey_fire_escape_probe_unsquashed(D), "let_down_ends_let_down")
	D.set_drawn_up(TRUE, null)
	storey_fire_escape_probe_assert(D.icon_state == "drop_ladder_up" && storey_fire_escape_probe_unsquashed(D), "slide_up_ends_drawn_up")
	D.set_drawn_up(FALSE, null)
	storey_fire_escape_probe_assert(D.icon_state == "drop_ladder" && storey_fire_escape_probe_unsquashed(D), "slide_down_ends_let_down")

	// Built from the ground, it is left down.
	qdel(D)
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D2 = new LADDER(locate(11, 10, 1))
	storey_piece_settle(D2, bob)
	storey_fire_escape_probe_assert(!D2.drawn_up, "built_from_below_left_down")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_fire_escape_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_fire_escape_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
