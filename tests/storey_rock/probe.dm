// Full-source probe: rock storeys under the cellars (storey_rock.dm). Depth
// bands, steps cut down into the rock, rock faces made only beside dug tiles,
// seeded veins that stay the same, opening the rock, drops kept on their
// storey, sight in the rock, the rock floor index, and what refuses a dig.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_rock_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_rock_probe/New()
	map = src

/turf/floor/plating/storey_rock_probe
	is_diggable = TRUE

/mob/living/human/storey_rock_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_rock_probe_checks = 0

/proc/storey_rock_probe_assert(ok, label)
	storey_rock_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_rock_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_rock_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_rock_probe_faces(storey)
	. = 0
	for (var/obj/structure/rock_face/F in world)
		if (F.storey_fitting == storey && !QDELETED(F) && isturf(F.loc))
			.++

/proc/storey_rock_probe_run()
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
	map = new /obj/map_metadata/storey_rock_probe
	storey_rock_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// Depth bands.
	storey_rock_probe_assert(!rock_storey(-2) && rock_storey(-3) && !rock_storey(0) && !rock_storey(2), "rock_starts_under_the_cellars")
	storey_rock_probe_assert(rock_storey_depth(-2) == 0 && rock_storey_depth(-3) == 1 && rock_storey_depth(-8) == 1, "depth_one_band")
	storey_rock_probe_assert(rock_storey_depth(-9) == 2 && rock_storey_depth(-16) == 2 && rock_storey_depth(-17) == 3 && rock_storey_depth(-25) == 4 && rock_storey_depth(-33) == 4, "deeper_bands")
	storey_rock_probe_assert(!length(loft_pieces), "no_storeys_yet")

	// A cellar two storeys down, then the rock under it.
	var/turf/A = locate(10, 10, 1)
	var/turf/B = locate(11, 10, 1)
	var/obj/structure/loft/cellar/floor2 = storey_cellar_lay(A, -2)
	var/mob/living/human/storey_rock_probe/ann = storey_rock_probe_actor(10, 10, "Ann")
	ann.loft_board(floor2)
	storey_rock_probe_assert(ann.loft_floor == floor2 && storey_of(ann) == -2, "ann_in_the_cellar")
	ann.dir = EAST
	storey_rock_probe_assert(findtext(storey_cellar_steps_refusal(ann), "pickaxe"), "shovel_meets_rock")
	storey_rock_probe_assert(findtext(storey_cellar_dig_refusal(B, -3), "pickaxe"), "no_cellar_in_the_rock")
	storey_rock_probe_assert(isnull(rock_steps_refusal(ann)), "rock_steps_may_be_cut")
	storey_rock_probe_assert(storey_rock_probe_faces(-3) == 0, "no_rock_before_digging")
	var/obj/structure/loft_stairs/cellar/rock/S = rock_steps_make(A, EAST, -2)
	var/obj/structure/loft/cellar/rock/R1 = loft_at(B, -3)
	storey_rock_probe_assert(istype(R1) && R1.storey == -3 && R1.earth_bound && R1.invisibility == storey_hide_level(-3), "gallery_floor_laid")
	storey_rock_probe_assert(S.from_storey == -2 && S.storey == -3 && S.storey_fitting == -2 && S.top_turf() == B, "steps_on_the_cellar_floor")
	storey_rock_probe_assert(findtext(rock_steps_refusal(ann), "already"), "one_flight_here")

	// Faces only round the dug tile, made on demand.
	storey_rock_probe_assert(storey_rock_probe_faces(-3) == 8, "faces_round_the_first_tile")
	var/turf/east = locate(12, 10, 1)
	var/obj/structure/rock_face/F = rock_face_at(east, -3)
	storey_rock_probe_assert(F && F.density && !F.opacity && F.invisibility == storey_hide_level(-3) && storey_of(F) == -3, "face_on_its_storey")
	storey_rock_probe_assert(isnull(rock_face_at(east, -4)) && isnull(rock_face_at(locate(13, 10, 1), -3)), "nothing_past_the_ring")
	storey_rock_probe_assert(F.vein == rock_face_vein_at(east, -3), "vein_from_the_seed")
	var/rolled = F.vein
	qdel(F)
	F = rock_face_make(east, -3)
	storey_rock_probe_assert(F.vein == rolled, "same_rock_same_vein")
	storey_rock_probe_assert(rock_face_make(east, -3) == F, "one_face_per_tile")

	// The same tile, deeper or elsewhere, rolls its own rock.
	var/list/differs = list()
	for (var/x in 2 to 28)
		differs["[rock_face_roll(x, 5, -3)]"] = TRUE
	storey_rock_probe_assert(differs.len > 20 && rock_face_roll(5, 5, -3) != rock_face_roll(5, 5, -20), "rolls_vary_by_tile_and_storey")
	var/list/shallow = rock_face_vein_chances(east, 1)
	var/list/deep = rock_face_vein_chances(east, 3)
	storey_rock_probe_assert(shallow["copper"] > 0 && deep["silver"] > shallow["silver"] && deep["bauxite"] <= shallow["bauxite"], "depth_changes_the_odds")

	// Down the steps into the rock: faces stop her, and hide what lies past them.
	storey_rock_probe_assert(ann.loft_climb(S) && ann.loft_floor == R1 && ann.loc == B, "ann_down_into_the_rock")
	storey_rock_probe_assert(!ann.loft_step(EAST) && ann.loc == B, "rock_stops_her")
	storey_rock_probe_assert(findtext(storey_cellar_widen_refusal(ann), "pickaxe"), "no_shovel_in_the_rock")
	var/list/hidden = ann.loft_walls_hidden_turfs(4, 4)
	var/turf/past = locate(13, 10, 1)
	var/turf/far_side = locate(11, 13, 1)
	storey_rock_probe_assert(!(east in hidden) && !(B in hidden) && (past in hidden) && (far_side in hidden), "faces_seen_past_them_hidden")

	// Opening the rock: the face goes, floor comes, and new faces form past it.
	storey_rock_probe_assert(isnull(rock_storey_dig_refusal(east, -3)), "face_may_be_broken")
	var/obj/item/stack/material/stone/surface_stone = new(east, 5, FALSE)
	rock_storey_open(east, -3)
	storey_rock_probe_assert(QDELETED(F) && istype(loft_at(east, -3), /obj/structure/loft/cellar/rock), "rock_opened")
	storey_rock_probe_assert(rock_face_at(locate(13, 10, 1), -3) && storey_rock_probe_faces(-3) == 10, "ring_grows")
	var/obj/item/stack/material/stone/quarried/got = rock_storey_drop(east, -3, /obj/item/stack/material/stone/quarried, 9)
	storey_rock_probe_assert(got && got.amount == 9 && got.loft_item && storey_of(got) == -3, "stone_on_the_gallery_floor")
	storey_rock_probe_assert(surface_stone.amount == 5 && !surface_stone.loft_item, "surface_stone_untouched")
	storey_rock_probe_assert(ann.loft_step(EAST) && ann.loc == east, "walk_the_gallery")

	// The rock floor index.
	storey_rock_probe_assert(rock_floor_count == 2 && length(loft_pieces) && (rock_floor_marker in loft_pieces), "floors_counted")
	storey_rock_probe_assert(rock_floor_near(1, 9, 13, 9, 11) && !rock_floor_near(1, 20, 28, 20, 28), "floors_found_by_cell")
	storey_rock_probe_assert(storey_routes_near(1, 9, 13, 9, 11), "routes_mind_the_gallery")
	var/turf/lone = locate(25, 25, 1)
	var/obj/structure/loft/cellar/rock/R3 = rock_storey_open(lone, -12)
	storey_rock_probe_assert(rock_floor_count == 3 && R3.invisibility == storey_hide_level(-12) && rock_face_at(locate(26, 26, 1), -12), "deep_gallery")
	qdel(R3)
	storey_rock_probe_assert(rock_floor_count == 2 && !rock_floor_near(1, 24, 26, 24, 26), "floor_taken_off_the_index")

	// What refuses a dig.
	var/obj/structure/rock_face/edge = rock_face_make(locate(1, 5, 1), -3)
	storey_rock_probe_assert(edge.bedrock && findtext(rock_storey_dig_refusal(locate(1, 5, 1), -3), "bedrock"), "bedrock_at_the_edge")
	var/obj/structure/multiz/ladder/ww2/tunneltop/pit/mouth = new(locate(20, 5, 1))
	storey_rock_probe_assert(findtext(rock_storey_dig_refusal(locate(20, 5, 1), -3), "tunnel"), "no_gallery_through_a_shaft")
	storey_rock_probe_assert(mouth && findtext(rock_storey_dig_refusal(east, -3), "already"), "already_dug")
	var/deepest = -3
	while (storey_hide_level(deepest - 1))
		deepest--
	storey_rock_probe_assert(isnull(rock_storey_dig_refusal(locate(5, 20, 1), deepest)) && findtext(rock_storey_dig_refusal(locate(5, 20, 1), deepest - 1), "deeper"), "as_deep_as_storeys_go")
	var/turf/wet = locate(15, 20, 1)
	wet = wet.ChangeTurf(/turf/floor/beach/water)
	storey_rock_probe_assert(findtext(rock_storey_dig_refusal(wet, -5), "Water"), "no_digging_under_water")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_rock_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_rock_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
