// Full-source probe: rock storeys under the cellars (storey_rock.dm). Depth
// bands, steps cut down into the rock, rock faces made only beside dug tiles,
// seeded veins that stay the same, opening the rock, drops kept on their
// storey, sight in the rock, the rock floor index, what refuses a dig, and the
// dark of the rock: which lights count and how dark each tile is.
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
	// The fixed checks below dig where the seed might hide a cavern; caverns have their own checks at the end.
	map.rock_caverns = FALSE
	storey_rock_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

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
	var/obj/item/stack/material/stone/got = rock_storey_drop(east, -3, /obj/item/stack/material/stone, 9)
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

	// The dark of the rock (storey_rock_sight.dm). Ann stands in the gallery at 12,10 with no light.
	var/list/no_lights = list()
	var/pitch = rock_dark_alpha_of(0)
	storey_rock_probe_assert(pitch >= 230 && pitch < 255 && rock_dark_alpha_of(1) == 0 && rock_dark_alpha_of(5) == 0, "pitch_dark_is_near_black")
	storey_rock_probe_assert(rock_dark_alpha(locate(14, 10, 1), east, -3, no_lights) == 255 && rock_dark_alpha(far_side, east, -3, no_lights) == 255, "rock_is_solid_black")
	storey_rock_probe_assert(rock_dark_alpha(B, east, -3, no_lights) == pitch && rock_dark_alpha(past, east, -3, no_lights) == pitch, "gallery_and_faces_pitch_dark")
	var/own = rock_dark_alpha(east, east, -3, no_lights)
	storey_rock_probe_assert(own < pitch && own > 128, "own_tile_just_seen")
	storey_rock_probe_assert(rock_dark_alpha(B, east, -4, no_lights) == 255 && rock_dark_alpha(east, east, -4, no_lights) == own, "another_storeys_rock")

	// A longer gallery, 11,10 to 15,10, and a lamp on its floor at the west end.
	for (var/gx in 13 to 15)
		rock_storey_open(locate(gx, 10, 1), -3)
	var/obj/item/flashlight/lamp = new(B)
	lamp.loft_item_put_up(-3)
	lamp.set_light(4, 1)
	storey_rock_probe_assert(storey_of(lamp) == -3 && lamp.light, "lamp_on_the_gallery_floor")
	var/list/lights = rock_sight_lights(east, -3, 12)
	var/list/first = length(lights) ? lights[1] : null
	storey_rock_probe_assert(lights.len == 1 && first[1] == B && first[2] == 4 && first[3] == 1, "the_lamp_is_found")
	storey_rock_probe_assert(!length(rock_sight_lights(east, -2, 12)) && !length(rock_sight_lights(east, 0, 12)) && !length(rock_sight_lights(locate(28, 28, 1), -3, 5)), "only_from_its_storey_and_near")
	var/near = rock_dark_alpha(B, east, -3, lights)
	var/mid = rock_dark_alpha(locate(14, 10, 1), east, -3, lights)
	var/far = rock_dark_alpha(locate(15, 10, 1), east, -3, lights)
	var/end_face = rock_dark_alpha(locate(16, 10, 1), east, -3, lights)
	storey_rock_probe_assert(near == 0 && near < mid && mid < far && far < end_face && end_face == pitch, "darker_away_from_the_lamp")
	storey_rock_probe_assert(rock_dark_alpha(locate(11, 11, 1), east, -3, lights) < pitch, "faces_lit_beside_the_lamp")
	storey_rock_probe_assert(rock_dark_alpha(locate(17, 10, 1), east, -3, lights) == 255 && rock_dark_alpha(locate(11, 12, 1), east, -3, lights) == 255, "rock_stays_black_by_lamplight")
	var/list/alphas = ann.rock_storey_dark_alphas(4, 4, lights)
	storey_rock_probe_assert(alphas.len == 81 && alphas[east] == 0 && alphas[B] == 0 && alphas[locate(15, 10, 1)] == far && alphas[far_side] == 255, "her_view_worked_out")
	storey_rock_probe_assert(rock_sight_lights_text(lights) == "11,10,4,1;" && rock_sight_lights_text(no_lights) == "", "lights_named")

	// What an agent character makes out from there (agent_control/agent_storeys.dm): its own storey, as far as the lamp shows it.
	var/datum/agent_storey_sight/sight = agent_storey_sight(ann, 6)
	var/turf/side_face = locate(12, 11, 1)
	storey_rock_probe_assert(sight && sight.below && sight.rock && sight.storey == -3, "agent_looks_on_its_own_storey")
	storey_rock_probe_assert(sight.sees(lamp) && sight.sees(got) && !sight.sees(surface_stone), "agent_sees_the_gallery_not_the_land")
	storey_rock_probe_assert(sight.sees(S) && sight.sees(rock_face_at(side_face, -3)) && !sight.sees_tile(far_side) && !sight.sees_ground(east), "agent_sees_faces_not_past_them")
	var/list/way = sight.side(B)
	storey_rock_probe_assert(way["type"] == "/obj/structure/loft/cellar/rock" && !way["blocked"], "gallery_is_open_to_the_agent")
	way = sight.side(side_face)
	storey_rock_probe_assert(way["type"] == "/obj/structure/rock_face" && way["blocked"], "rock_bars_the_agent")
	var/list/told = list()
	sight.tell_here(told)
	storey_rock_probe_assert(told["storey"] == -3 && told["light"] > 0.1 && !told["water"], "agent_is_told_its_storey")
	var/list/flight = S.agent_work_row()
	storey_rock_probe_assert(flight["from_storey"] == -2 && flight["to_storey"] == -3 && flight["faces"] == "east", "agent_is_told_where_steps_lead")
	var/list/warned = edge.agent_work_row()
	storey_rock_probe_assert(warned["bedrock"], "agent_is_told_of_bedrock")

	// The same lamp on the land, or on the cellar storey, lights nothing down here.
	lamp.loft_item_put_up(-2)
	storey_rock_probe_assert(!length(rock_sight_lights(east, -3, 12)), "cellar_lamp_gives_nothing")
	sight = agent_storey_sight(ann, 6)
	storey_rock_probe_assert(sight.sees_tile(B) && !sight.sees_tile(locate(15, 10, 1)) && !sight.sees(lamp), "agent_in_the_dark_sees_close_by")
	lamp.loft_item_lift()
	storey_rock_probe_assert(storey_of(lamp) == 0 && !length(rock_sight_lights(east, -3, 12)), "surface_lamp_gives_nothing")

	// A torch carried by someone on the storey counts; one carried over their heads does not.
	lamp.forceMove(ann)
	lamp.set_light(3, 1)
	lights = rock_sight_lights(B, -3, 12)
	first = length(lights) ? lights[1] : null
	storey_rock_probe_assert(lights.len == 1 && first[1] == east && first[2] == 3, "carried_torch_counts")
	storey_rock_probe_assert(rock_dark_alpha(B, B, -3, lights) == 0, "lit_by_her_torch")
	var/mob/living/human/storey_rock_probe/bob = storey_rock_probe_actor(13, 10, "Bob")
	lamp.forceMove(bob)
	lamp.set_light(3, 1)
	storey_rock_probe_assert(storey_of(bob) == 0 && !length(rock_sight_lights(east, -3, 12)), "torch_on_the_land_gives_nothing")
	sight = agent_storey_sight(ann, 6)
	storey_rock_probe_assert(!sight.sees(bob) && isnull(agent_storey_sight(bob, 6)), "agent_does_not_see_who_walks_above")

	// Light does not shine through rock: a pocket three tiles north of the gallery.
	var/turf/pocket = locate(12, 13, 1)
	rock_storey_open(pocket, -3)
	lamp.forceMove(pocket)
	lamp.loft_item_put_up(-3)
	lamp.set_light(6, 2)
	lights = rock_sight_lights(east, -3, 12)
	storey_rock_probe_assert(lights.len == 1 && !rock_light_reaches(pocket, east, -3) && rock_light_reaches(B, locate(16, 10, 1), -3), "rock_in_the_way")
	storey_rock_probe_assert(rock_dark_alpha(B, east, -3, lights) == pitch && rock_dark_alpha(east, east, -3, lights) == own && rock_dark_alpha(pocket, east, -3, lights) == 255 && rock_dark_alpha(pocket, pocket, -3, lights) == 0, "no_sight_or_light_through_rock")

	// No client: nothing is drawn, and nothing is left behind.
	ann.rock_storey_sight_update()
	ann.loft_wall_sight_update()
	storey_rock_probe_assert(!ann.rock_storey_sight_wanted() && isnull(ann.rock_dark_images) && isnull(ann.rock_weather_hidden) && isnull(ann.rock_roofs_lifted), "nothing_drawn_without_a_client")

	// A lamp in the rock keeps its reach; in a cellar it is cut as under any floorboards.
	lamp.forceMove(B)
	lamp.loft_item_put_up(-3)
	lamp.set_light(5, 1)
	lamp.light.check()
	storey_rock_probe_assert(lamp.light.light_storey == -3 && lamp.light.light_range == 5 && lamp.light.light_power == 1, "rock_lamp_at_full_reach")
	lamp.loft_item_put_up(-1)
	lamp.light.check()
	storey_rock_probe_assert(lamp.light.light_storey == -1 && lamp.light.light_range == 2 && lamp.light.light_power == 0.5, "cellar_lamp_still_cut")
	lamp.loft_item_put_up(-9)
	lamp.light.check()
	storey_rock_probe_assert(lamp.light.light_range == 5 && lamp.light.light_power == 1, "deep_lamp_at_full_reach")

	// Ground temperature: the land's average year from the second storey down, warmer deep.
	storey_rock_probe_assert(climate_annual_mean("temperate") == 9 && climate_annual_mean("tundra") == -10 && climate_annual_mean("nowhere") == 20, "annual_means")
	storey_rock_probe_assert(ground_storey_temperature("temperate", -1, 30) == 12 && ground_storey_temperature("temperate", -1, -20) == 5, "first_storey_feels_a_little_season")
	storey_rock_probe_assert(ground_storey_temperature("temperate", -2, 35) == 9 && ground_storey_temperature("temperate", -5, -30) == 9 && ground_storey_temperature("tundra", -3, 15) == -10, "steady_from_the_second_storey")
	storey_rock_probe_assert(ground_storey_temperature("semiarid", -4, 0) == 16, "rounded_to_the_nearest_degree")
	storey_rock_probe_assert(ground_storey_temperature("temperate", -9, 0) == 11 && ground_storey_temperature("temperate", -33, 0) == 23, "warmer_with_depth")
	var/mob/living/human/storey_rock_probe/cal = storey_rock_probe_actor(11, 10, "Cal")
	cal.loft_board(R1)
	var/mob/living/human/storey_rock_probe/dot = storey_rock_probe_actor(15, 15, "Dot")
	storey_rock_probe_assert(ground_storey_of(cal) == -3 && ground_storey_of(dot) == 0, "who_is_under_the_ground")
	storey_rock_probe_assert(turf_in_cool_cellar(cal) && !turf_in_cool_cellar(dot), "gallery_is_a_cellar")
	var/obj/item/stack/material/stone/crate = new(A)
	crate.loft_item_put_up(-2)
	storey_rock_probe_assert(ground_storey_of(crate) == -2 && turf_in_cool_cellar(crate), "things_in_the_cellar_keep_cool")
	var/area/cal_area = get_area(cal)
	storey_rock_probe_assert(get_temp(cal) == ground_storey_temperature(cal_area.climate, -3, 40), "gallery_air_is_the_annual_mean ([get_temp(cal)])")

	// Vein weights over 100 are scaled so the last vein still comes up.
	storey_rock_probe_assert(rock_face_vein_pick(list("a" = 60, "b" = 60, "c" = 30), 0.95) == "c" && rock_face_vein_pick(list("a" = 60, "b" = 60, "c" = 30), 0.1) == "a", "rich_ground_keeps_every_vein")
	storey_rock_probe_assert(isnull(rock_face_vein_pick(list("a" = 10), 0.5)) && rock_face_vein_pick(list("a" = 10), 0.05) == "a", "thin_ground_leaves_bare_rock")
	var/turf/walled = locate(20, 20, 1)
	walled.opacity = TRUE
	storey_rock_probe_assert(findtext(rock_storey_dig_refusal(walled, -3), "Walls"), "no_digging_under_walls")
	walled.opacity = FALSE

	// Ground heat: earth tubes pull a room to the ground's temperature, heat pumps hold it at 21.
	var/datum/building_room/room = new
	storey_rock_probe_assert(ground_heat_room_temperature(room, 30, "temperate") == 30, "no_fittings_no_change")
	room.ground_draw = 0.7
	storey_rock_probe_assert(ground_heat_room_temperature(room, 30, "temperate") == 15 && ground_heat_room_temperature(room, -20, "temperate") == 0, "earth_tubes_even_out_the_room")
	room.ground_draw = 0
	room.pump_draw = 1
	storey_rock_probe_assert(ground_heat_room_temperature(room, -25, "tundra") == 21 && ground_heat_room_temperature(room, 38, "desert") == 21, "heat_pump_holds_21")
	var/turf/tube_turf = locate(25, 25, 1)
	room.pump_draw = 0
	room.turfs = list(tube_turf)
	var/obj/structure/earth_tube/tube = new(tube_turf)
	building_room_ground_survey(room)
	storey_rock_probe_assert(room.ground_draw == 0.7 && room.pump_draw == 0, "tube_counted_in_its_room")
	tube.storey_fitting = 1
	building_room_ground_survey(room)
	storey_rock_probe_assert(room.ground_draw == 0 && !tube.earth_tube_reaches_ground(), "tube_on_a_loft_reaches_no_earth")
	tube.storey_fitting = -1
	building_room_ground_survey(room)
	storey_rock_probe_assert(room.ground_draw == 0 && ground_heat_room_temperature(room, 30, "temperate") == 30 && ground_heat_room_temperature(room, 30, "temperate", -1) == 15, "cellar_tube_cools_only_its_cellar")
	tube.storey_fitting = 0
	building_room_ground_survey(room)
	storey_rock_probe_assert(!room.below_draws && ground_heat_room_temperature(room, 30, "temperate", -1) == 30, "surface_tube_leaves_the_cellar")
	tube.storey_fitting = 1
	room.expires = world.time + 100
	building_room_of[tube_turf] = room
	ground_heat_room_changed(tube_turf)
	storey_rock_probe_assert(room.expires == 0, "switching_a_pump_resurveys_the_room")
	building_room_of -= tube_turf
	var/obj/structure/ground_heat_pump/pump = new(tube_turf)
	storey_rock_probe_assert(!pump.pumping() && pump.icon_state == "heat_pump", "unpowered_pump_does_nothing")
	room.ground_draw = 0.7
	storey_rock_probe_assert(findtext(building_room_ground_text(room), "earth tubes"), "judge_this_room_names_the_tubes")
	storey_rock_probe_assert(get_recipe_node_req("/obj/structure/ground_heat_pump") == "automation" || !length(recipe_node_requirements), "pump_needs_automation")

	// Natural caverns open whole when reached, closed in by faces.
	map.rock_caverns = TRUE
	var/turf/cave = null
	var/turf/beside = null
	var/cave_storey = -4
	for (var/s in -4 to -20 step -1)
		for (var/turf/T in block(locate(4, 4, 1), locate(27, 27, 1)))
			if (!rock_cavern_cell(T, s))
				continue
			for (var/turf/N in orange(1, T))
				if (N.x > 2 && N.y > 2 && N.x < 29 && N.y < 29 && !rock_cavern_cell(N, s) && !loft_at(N, s))
					beside = N
					break
			if (beside)
				cave = T
				cave_storey = s
				break
		if (cave)
			break
	storey_rock_probe_assert(cave && beside, "a_cavern_in_the_seed")
	rock_cavern_opened = 0
	rock_storey_open(beside, cave_storey)
	var/obj/structure/loft/cellar/rock/cavern/cave_floor = loft_at(cave, cave_storey)
	storey_rock_probe_assert(istype(cave_floor) && rock_cavern_opened >= 1 && cave_floor.storey == cave_storey, "cavern_opens_on_break_in")
	var/cells_unbumped = 0
	for (var/obj/structure/loft/cellar/rock/cavern/C in world)
		var/turf/CT = get_turf(C)
		if (CT && C.storey == cave_storey && !QDELETED(C) && !(rock_sight_epochs && rock_sight_epochs[rock_index_cell_key(CT.z, CT.x, CT.y)]))
			cells_unbumped++
	storey_rock_probe_assert(!cells_unbumped, "cavern_cells_bumped")
	var/sealed = TRUE
	for (var/obj/structure/loft/cellar/rock/cavern/C in world)
		if (C.storey != cave_storey || QDELETED(C))
			continue
		for (var/turf/N in orange(1, get_turf(C)))
			if (!loft_at(N, cave_storey) && !rock_face_at(N, cave_storey))
				sealed = FALSE
	storey_rock_probe_assert(sealed, "cavern_closed_in_by_faces")
	storey_rock_probe_assert(!rock_cavern_cell(cave, cave_storey), "opened_cavern_is_not_hollow_again")
	// Cave animals appear around someone standing in the cavern, on its storey, and go when nobody is there.
	var/datum/on_demand_population/cave_fauna/fauna = on_demand_population(/datum/on_demand_population/cave_fauna)
	var/placed = fauna.cycle(list(list(cave, cave_storey)))
	var/fauna_ok = placed > 0
	var/fauna_count = 0
	for (var/mob/living/simple_animal/beast in living_mob_list)
		if (!beast.cave_fauna)
			continue
		fauna_count++
		if (storey_of(beast) != cave_storey || !istype(beast.loft_floor, /obj/structure/loft/cellar/rock/cavern) || beast.should_save || beast.invisibility != beast.loft_floor.hide_level || get_dist(beast, cave) < 3)
			fauna_ok = FALSE
		if (istype(beast, /mob/living/simple_animal/hostile/bear) && rock_storey_depth(cave_storey) > 1)
			fauna_ok = FALSE
	storey_rock_probe_assert(fauna_ok && fauna_count == placed && placed <= 5, "cave_animals_appear_on_the_cavern_floor ([placed] [fauna.last_report])")
	storey_rock_probe_assert(!ecology_wild_animal(locate(/mob/living/simple_animal/blackbat/cave) in world), "cave_animals_not_counted_as_surface_wildlife")
	fauna.cycle(list())
	var/left_behind = 0
	for (var/mob/living/simple_animal/beast in living_mob_list)
		if (beast.cave_fauna && !QDELETED(beast))
			left_behind++
	storey_rock_probe_assert(!left_behind, "cave_animals_go_when_nobody_is_there")
	var/seen_pool = FALSE
	var/seen_lava = FALSE
	for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
		for (var/s in list(-5, -9, -26, -30))
			var/feature = rock_cavern_feature(T, s)
			if (feature == "pool")
				seen_pool = TRUE
			if (feature == "lava")
				storey_rock_probe_assert(s <= -25, "lava_only_in_the_deepest_rock")
				seen_lava = TRUE
	storey_rock_probe_assert(seen_pool && seen_lava, "pools_and_lava_in_the_seed")
	var/turf/pool_turf = locate(28, 3, 1)
	var/obj/structure/sink/puddle/nomosquitoes/cave/pool = new(pool_turf)
	pool.storey_fitting_put(-6)
	storey_rock_probe_assert(storey_of(pool) == -6 && pool.volume == 1000, "pool_on_its_storey")
	pool.volume = 500
	pool.seeped_at = world.time - 1200
	pool.refill()
	storey_rock_probe_assert(pool.volume == 550, "pool_seeps_back_25_a_minute ([pool.volume])")
	var/obj/structure/cave_lava/lava = new(pool_turf)
	lava.storey_fitting_put(-26)
	storey_rock_probe_assert(lava.density && storey_of(lava) == -26 && lava.light_range == 3, "lava_blocks_and_glows")
	// Flooded passages: part of some caverns is under water, seen first as weeping faces.
	var/flooded_cells = 0
	var/turf/flood_seed_turf = null
	var/flood_seed_storey = 0
	for (var/s in -5 to -20 step -1)
		for (var/turf/T in block(locate(3, 3, 1), locate(28, 28, 1)))
			if (rock_cavern_cell(T, s) && rock_flood_cell(T, s))
				flooded_cells++
				if (!flood_seed_turf && rock_cavern_feature(T, s) != "lava")
					flood_seed_turf = T
					flood_seed_storey = s
	storey_rock_probe_assert(flooded_cells > 0 && flood_seed_turf, "flooded_caverns_in_the_seed")
	rock_cavern_passage = "seed"
	rock_cavern_flood_share = rock_flood_start_share(flood_seed_turf, flood_seed_storey)
	rock_cavern_lay(flood_seed_turf, flood_seed_storey)
	var/obj/structure/cave_floodwater/seed_water = rock_flood_at(flood_seed_turf, flood_seed_storey)
	storey_rock_probe_assert(seed_water && !locate(/obj/structure/sink/puddle/nomosquitoes/cave) in flood_seed_turf && storey_of(seed_water) == flood_seed_storey && rock_flood_share(flood_seed_turf, flood_seed_storey) >= 0.6, "flooded_cavern_tile_gets_standing_water")
	qdel(seed_water)
	map.rock_caverns = FALSE
	var/list/flood_turfs = list(locate(20, 20, 1), locate(21, 20, 1), locate(22, 20, 1))
	for (var/turf/T in flood_turfs)
		rock_storey_open(T, -31)
	rock_storey_open(locate(23, 20, 1), -31)
	for (var/turf/T in flood_turfs)
		rock_flood_lay(T, -31, "probe", 1)
	storey_rock_probe_assert(rock_flood_tiles("probe").len == 3, "passage_holds_its_tiles")
	storey_rock_probe_assert(storey_water_share(locate(21, 20, 1), -31) >= STOREY_WATER_FULL && !storey_water_share(locate(23, 20, 1), -31), "passage_full_to_the_ceiling_and_bounded")
	storey_rock_probe_assert(!storey_water_share(locate(21, 20, 1), -30), "water_only_on_its_storey")
	var/obj/structure/cave_floodwater/W1 = rock_flood_at(locate(21, 20, 1), -31)
	storey_rock_probe_assert(W1.icon_state == "flood4" && W1.invisibility == storey_hide_level(-31), "flood_drawn_on_its_storey")
	storey_rock_probe_assert(rock_flood_seeps(locate(21, 21, 1), -31) && !rock_flood_seeps(locate(26, 26, 1), -31), "faces_beside_water_weep")
	var/mob/living/human/storey_rock_probe/eve = storey_rock_probe_actor(21, 20, "Eve")
	eve.loft_board(loft_at(locate(21, 20, 1), -31))
	var/obj/structure/rock_face/wet_face = rock_face_at(locate(21, 21, 1), -31)
	storey_rock_probe_assert(storey_of(eve) == -31 && wet_face && !wet_face.rock_face_mine(eve, null), "no_pick_under_water")
	storey_rock_probe_assert(rock_flood_take("probe", 300) == 300 && W1.volume == 300 && rock_flood_at(locate(20, 20, 1), -31).volume == 300, "level_falls_evenly")
	var/obj/structure/cellar_pump/lever/hand_pump = new(locate(23, 20, 1))
	hand_pump.storey_fitting_put(-31)
	storey_rock_probe_assert(rock_flood_passages_near(hand_pump) ~= list("probe"), "pump_reaches_the_passage")
	hand_pump.pumped_until = world.time + 3000
	rock_flood_minute()
	storey_rock_probe_assert(W1.volume == 200, "worked_hand_pump_lifts_a_minute ([W1.volume])")
	hand_pump.pumped_until = 0
	rock_flood_minute()
	storey_rock_probe_assert(W1.volume == 200, "idle_pump_lifts_nothing")
	var/obj/structure/cellar_pump/steam/mine_pump = new(locate(23, 20, 1))
	mine_pump.fuel = 2
	mine_pump.on = TRUE
	storey_rock_probe_assert(mine_pump.rock_flood_lift() > 0 && mine_pump.fuel == 1, "steam_pump_burns_fuel_as_it_lifts")
	qdel(mine_pump)
	rock_flood_take("probe", 10000)
	storey_rock_probe_assert(!rock_flood_tiles("probe").len && !rock_flood_at(locate(21, 20, 1), -31) && !storey_water_share(locate(21, 20, 1), -31), "drained_passage_is_dry")
	map.rock_caverns = TRUE
	// Gas in the rock: seeded pockets let firedamp out on their own storey only.
	map.rock_caverns = FALSE
	var/turf/gas_turf = null
	var/gas_storey = 0
	for (var/s in -9 to -20 step -1)
		for (var/turf/T in block(locate(4, 4, 1), locate(27, 27, 1)))
			if (!loft_at(T, s) && rock_gas_cell(T, s))
				gas_turf = T
				gas_storey = s
				break
		if (gas_turf)
			break
	storey_rock_probe_assert(gas_turf, "gas_pockets_in_the_seed")
	rock_storey_open(gas_turf, gas_storey)
	storey_rock_probe_assert(rock_gas_release(gas_turf, gas_storey, null) == "firedamp", "breaking_a_pocket_lets_firedamp_out")
	var/obj/effect/mine_damp/gas = rock_gas_damp_at(gas_turf, gas_storey)
	storey_rock_probe_assert(gas && gas.storey == gas_storey && !rock_gas_damp_at(gas_turf, 0), "firedamp_on_its_storey_only")
	var/obj/item/weapon/flame/candle/surface_candle = new(gas_turf)
	surface_candle.lit = TRUE
	storey_rock_probe_assert(!gas.flame_here(), "a_flame_on_the_land_above_does_not_set_it_off")
	var/mob/living/human/storey_rock_probe/miner = storey_rock_probe_actor(gas_turf.x, gas_turf.y, "Miner")
	miner.loft_board(loft_at(gas_turf, gas_storey))
	var/mob/living/human/storey_rock_probe/walker = storey_rock_probe_actor(gas_turf.x, gas_turf.y, "Walker")
	storey_rock_probe_assert(mine_damp_near(miner, 4)["firedamp"] == 0 && isnull(mine_damp_near(walker, 4)["firedamp"]), "lamps_sense_gas_on_their_own_storey")
	var/obj/item/weapon/flame/candle/gallery_candle = new(gas_turf)
	gallery_candle.lit = TRUE
	gallery_candle.loft_item_put_up(gas_storey)
	storey_rock_probe_assert(gas.flame_here(), "a_flame_in_the_gallery_sets_it_off")
	var/miner_burn = miner.getBurnLoss()
	var/walker_burn = walker.getBurnLoss()
	gas.ignite()
	storey_rock_probe_assert(miner.getBurnLoss() > miner_burn && walker.getBurnLoss() == walker_burn && QDELETED(gas), "the_blast_burns_only_the_gallery")
	// Tapping gas: a bore finds the shallowest pocket; a gas wellhead draws a finite reserve.
	var/gas_depth = rock_gas_depth_at(gas_turf, 33)
	var/shallower = FALSE
	for (var/d = 3 to gas_depth - 1)
		if (rock_gas_cell(gas_turf, -d))
			shallower = TRUE
	storey_rock_probe_assert(gas_depth >= 3 && gas_depth <= -gas_storey && rock_gas_cell(gas_turf, -gas_depth) && !shallower, "bores_find_the_shallowest_pocket")
	storey_rock_probe_assert(!rock_gas_depth_at(gas_turf, gas_depth - 1), "a_short_rig_misses_a_deeper_pocket")
	var/turf/well_turf = locate(28, 28, 1)
	var/obj/structure/gas_works/gas_wellhead/gas_well = new(well_turf)
	gas_well.reserve = 100
	gas_well.reserve_max = 100
	storey_rock_probe_assert(gas_well.work() && gas_well.reagents.get_reagent_amount("methane") == 3 && gas_well.reserve == 97, "a_wellhead_fills_with_natural_gas")
	gas_well.reserve = 10
	storey_rock_probe_assert(gas_well.flow() == 1, "pressure_falls_as_the_pocket_empties")
	gas_well.reserve = 0
	storey_rock_probe_assert(!gas_well.work(), "a_spent_pocket_gives_nothing")
	storey_rock_probe_assert(gas_wellhead_near(locate(24, 28, 1)) == gas_well && !gas_wellhead_near(locate(10, 10, 1)), "one_wellhead_drains_a_pocket")
	storey_rock_probe_assert(gas_well.fluid_supplies("methane") && gas_lamp_fuel(gas_well.reagents) == "methane", "natural_gas_pipes_and_burns_in_lamps")
	storey_rock_probe_assert(gas_pocket_reserve(gas_turf, gas_depth) == gas_pocket_reserve(gas_turf, gas_depth) && gas_pocket_reserve(gas_turf, gas_depth) >= 20000, "pocket_reserves_come_from_the_seed")
	qdel(gas_well)
	// Strata beds: seeded layers, a crystalline basement, and what a bed changes.
	var/turf/strata_turf = locate(15, 15, 1)
	var/top_bed = rock_strata_at(strata_turf, -3)
	var/bottom_bed = rock_strata_at(strata_turf, -33)
	storey_rock_probe_assert(top_bed && top_bed == rock_strata_at(strata_turf, -3) && (top_bed in rock_strata_kinds()), "every_rock_storey_lies_in_a_seeded_bed")
	storey_rock_probe_assert(!rock_strata_at(strata_turf, -2), "the_cellars_hold_no_bed")
	storey_rock_probe_assert(bottom_bed == "granite" || bottom_bed == "basalt", "the_deep_rock_is_a_crystalline_basement")
	var/list/strata_column = rock_strata_column(0, 0)
	var/basement_seen = FALSE
	var/sedimentary_under_basement = FALSE
	for (var/d = 3 to strata_column.len)
		if (strata_column[d] == "granite" || strata_column[d] == "basalt")
			basement_seen = TRUE
		else if (basement_seen)
			sedimentary_under_basement = TRUE
	storey_rock_probe_assert(basement_seen && !sedimentary_under_basement, "beds_lie_over_the_basement_never_under")
	var/list/shale_chances = rock_strata_vein_factors(list("coal" = 2, "copper" = 10), "shale")
	var/list/basalt_chances = rock_strata_vein_factors(list("coal" = 2, "copper" = 10), "basalt")
	storey_rock_probe_assert(shale_chances["coal"] == 6 && basalt_chances["coal"] == 0 && basalt_chances["obsidian"] > 0, "beds_change_what_veins_the_rock_holds")
	storey_rock_probe_assert(findtext(rock_strata_log(strata_turf), "from storey -3"), "the_survey_logs_the_beds_from_the_top")
	// Desert ground: limestone and shale are sandstone beds with the same veins and roofs.
	var/area/strata_area = get_area(strata_turf)
	var/strata_climate = strata_area.climate
	var/list/plain_beds = list()
	for (var/d = 3 to 33)
		plain_beds += rock_strata_at(strata_turf, -d)
	strata_area.climate = "desert"
	var/desert_beds_right = TRUE
	var/desert_swaps = 0
	for (var/d = 3 to 33)
		var/was = plain_beds[d - 2]
		var/now = rock_strata_at(strata_turf, -d)
		var/want = was == "limestone" ? "hard sandstone" : (was == "shale" ? "dark sandstone" : was)
		if (want != was)
			desert_swaps++
			if (rock_strata_kind(strata_turf, -d)[3] != /obj/item/stack/material/sandstone || rock_roof_fall_bed_chance(now) != rock_roof_fall_bed_chance(was))
				desert_beds_right = FALSE
		if (now != want)
			desert_beds_right = FALSE
	storey_rock_probe_assert(desert_swaps && desert_beds_right, "desert_beds_break_into_sandstone")
	storey_rock_probe_assert(rock_storey_spoil_type(strata_turf, -3) == /obj/item/stack/material/sandstone && rock_storey_spoil_type(strata_turf, -33) == /obj/item/stack/material/stone, "desert_spoil_is_sandstone_above_the_basement")
	// Mountain rock takes the climate of the nearest open land, not of the sea.
	var/turf/mountain_turf = locate(5, 5, 1)
	var/area/mountain_was = get_area(mountain_turf)
	var/area/caribbean/void/caves/mountain_area = new
	for (var/turf/T in block(locate(3, 3, 1), locate(7, 7, 1)))
		mountain_area.contents += T
	storey_rock_probe_assert(desert_ground(mountain_turf) && ground_stone_type(mountain_turf) == /obj/item/stack/material/sandstone, "a_mountain_in_the_desert_gives_sandstone")
	strata_area.climate = "sea"
	storey_rock_probe_assert(!desert_ground(mountain_turf), "a_mountain_in_the_sea_is_no_desert")
	strata_area.climate = "temperate"
	storey_rock_probe_assert(ground_stone_type(mountain_turf) == /obj/item/stack/material/stone, "other_mountains_give_stone")
	for (var/turf/T in block(locate(3, 3, 1), locate(7, 7, 1)))
		mountain_was.contents += T
	strata_area.climate = strata_climate
	// Props and roof falls: soft beds need propping once a gallery is wider than a tunnel.
	map.rock_caverns = FALSE
	var/soft_storey = 0
	var/hard_storey = 0
	var/turf/prop_turf = locate(23, 7, 1)
	for (var/s in -3 to -33 step -1)
		var/b = rock_strata_at(prop_turf, s)
		if (!soft_storey && rock_roof_fall_bed_chance(b))
			soft_storey = s
		if (!hard_storey && !rock_roof_fall_bed_chance(b))
			hard_storey = s
	storey_rock_probe_assert(soft_storey && hard_storey, "soft_and_hard_beds_in_the_column")
	rock_storey_open(locate(22, 7, 1), soft_storey)
	rock_storey_open(prop_turf, soft_storey)
	storey_rock_probe_assert(rock_gallery_held(prop_turf, soft_storey), "a_narrow_tunnel_holds_its_roof")
	for (var/turf/N in block(locate(22, 6, 1), locate(24, 8, 1)))
		if (N != prop_turf)
			rock_storey_open(N, soft_storey)
	storey_rock_probe_assert(!rock_gallery_held(prop_turf, soft_storey) && rock_roof_warning(prop_turf, soft_storey), "a_wide_soft_gallery_needs_props")
	var/obj/structure/mine_support/prop = new(locate(24, 8, 1))
	prop.storey_fitting_put(soft_storey)
	storey_rock_probe_assert(rock_gallery_held(prop_turf, soft_storey) && !rock_prop_near(prop_turf, soft_storey - 1), "a_prop_on_the_storey_holds_it")
	qdel(prop)
	for (var/turf/N in block(locate(22, 6, 1), locate(24, 8, 1)))
		rock_storey_open(N, hard_storey)
	storey_rock_probe_assert(rock_gallery_held(prop_turf, hard_storey) && !rock_roof_warning(prop_turf, hard_storey), "hard_rock_stands_unpropped")
	var/obj/structure/rock_face/fallen = rock_storey_fill(prop_turf, soft_storey)
	storey_rock_probe_assert(fallen && fallen.rubble && !fallen.vein && !loft_at(prop_turf, soft_storey) && fallen.name == "fallen rock", "a_roof_fall_fills_the_tile_with_fallen_rock")
	// Cave life: seeded guano heaps and mushrooms on cavern floors, coming back slowly.
	var/guano_heaps = 0
	var/mushroom_clumps = 0
	var/list/life_made = list()
	for (var/turf/T in block(locate(2, 2, 1), locate(29, 29, 1)))
		var/obj/life = cave_life_lay(T, -11)
		if (istype(life, /obj/structure/cave_guano))
			guano_heaps++
		else if (istype(life, /obj/structure/cave_mushrooms))
			mushroom_clumps++
		if (life)
			life_made += life
	storey_rock_probe_assert(guano_heaps && mushroom_clumps, "caverns_hold_guano_and_mushrooms")
	var/obj/structure/cave_guano/heap = locate() in life_made
	storey_rock_probe_assert(heap && heap.storey_fitting == -11 && (rock_cavern_jitter("caveguano", heap.x, heap.y, -11) < 0.03), "cave_life_follows_the_seed_on_its_storey")
	storey_rock_probe_assert(cave_life_regrown(0, 1000, 3, 1000) == 0 && cave_life_regrown(0, 1000, 3, 1000 + 125 MINUTES) == 2 && cave_life_regrown(1, 1000, 3, 1000 + 600 MINUTES) == 3 && cave_life_regrown(2, 0, 3) == 3, "cave_life_comes_back_an_hour_at_a_time")
	var/obj/structure/sink/puddle/nomosquitoes/cave/fish_pool = new(locate(3, 3, 1))
	storey_rock_probe_assert(fish_pool.fish_left == 3 && ispath(/obj/item/weapon/reagent_containers/food/snacks/rawfish/cave, /obj/item/weapon/reagent_containers/food/snacks/rawfish), "pools_hold_blind_fish")
	qdel(fish_pool)
	for (var/obj/O in life_made)
		qdel(O)
	var/obj/structure/rock_face/bed_face = rock_face_make(locate(16, 15, 1), -3)
	storey_rock_probe_assert(bed_face && findtext(bed_face.name, rock_strata_kinds()[rock_strata_at(bed_face.loc, -3)][1]) == 1, "a_face_is_named_for_its_bed")
	map.rock_caverns = TRUE
	map.rock_caverns = FALSE
	var/hollow = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
		if (rock_cavern_cell(T, -7))
			hollow++
	storey_rock_probe_assert(!hollow, "caverns_can_be_turned_off")

	// The fast lookups for sight (storey_rock_index.dm) agree with the floors and faces on every tile and storey.
	var/index_wrong = 0
	var/index_dug = 0
	var/index_example = null
	for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
		for (var/s in -3 to -33 step -1)
			var/obj/structure/loft/cellar/rock/floor_here = loft_at(T, s)
			var/dug_here = istype(floor_here) ? TRUE : FALSE
			var/face_found = FALSE
			for (var/obj/structure/rock_face/RF in T)
				if (!QDELETED(RF) && RF.storey_fitting == s)
					face_found = TRUE
			if (dug_here != rock_dug(T, s) || face_found != rock_face_here(T, s))
				index_wrong++
				if (!index_example)
					index_example = "[T.x],[T.y] storey [s]: floor [dug_here] bit [rock_dug(T, s)], face [face_found] bit [rock_face_here(T, s)]"
			if (dug_here)
				index_dug++
	storey_rock_probe_assert(index_dug && !index_wrong, "sight_index_matches_the_rock [index_wrong] [index_example]")
	storey_rock_probe_assert(rock_index_bit(-3) == 0 && rock_index_bit(-26) == 23 && rock_index_bit(-27) == 24 && rock_index_bit(-2) == -1, "sight_index_bits")
	var/turf/deep_tile = locate(20, 20, 1)
	rock_index_dug(deep_tile, -30, TRUE)
	storey_rock_probe_assert(rock_dug(deep_tile, -30) && !rock_dug(deep_tile, -29) && !rock_dug(deep_tile, -7), "sight_index_high_word")
	rock_index_dug(deep_tile, -30, FALSE)
	storey_rock_probe_assert(!rock_dug(deep_tile, -30), "sight_index_clears")
	var/before_epochs = rock_sight_epochs_text(1, 1, 30, 1, 30)
	rock_sight_bump(locate(5, 5, 1))
	storey_rock_probe_assert(rock_sight_epochs_text(1, 1, 30, 1, 30) != before_epochs && rock_sight_epochs_text(1, 100, 130, 100, 130) == "", "sight_epochs_per_cell")
	// An old cellar floor restored this deep counts as dug; changing the ground on top keeps the index.
	var/turf/old_cellar_tile = locate(22, 22, 1)
	var/obj/structure/loft/cellar/old_cellar = new(old_cellar_tile)
	old_cellar.storey = -3
	old_cellar.after_load()
	storey_rock_probe_assert(rock_dug(old_cellar_tile, -3), "old_deep_cellar_indexed")
	var/turf/changed = old_cellar_tile.ChangeTurf(old_cellar_tile.type)
	storey_rock_probe_assert(rock_dug(changed, -3), "index_survives_turf_change")
	qdel(old_cellar)
	storey_rock_probe_assert(!rock_dug(changed, -3), "old_deep_cellar_unindexed")

	// Water columns (storey_sea_columns.dm): the whole map goes under the sea, land along the west edge.
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(T.x == 1 ? /turf/floor/plating/storey_rock_probe : /turf/floor/beach/water/deep/saltwater)
	var/turf/sea_lake = locate(2, 15, 1)
	sea_lake = sea_lake.ChangeTurf(/turf/floor/beach/water/deep)
	var/turf/sea_ford = locate(2, 20, 1)
	sea_ford = sea_ford.ChangeTurf(/turf/floor/beach/water)
	var/turf/sea_shore = locate(1, 10, 1)
	var/turf/sea_near = locate(2, 10, 1)
	var/turf/sea_far = locate(29, 10, 1)
	var/near_bed = sea_seabed_storey(sea_near)
	var/far_bed = sea_seabed_storey(sea_far)
	storey_rock_probe_assert(!sea_seabed_storey(sea_shore) && !sea_seabed_storey(sea_ford), "no_column_on_land_or_shallows")
	storey_rock_probe_assert(near_bed <= -2 && near_bed >= -4, "shelf_by_the_coast [near_bed]")
	storey_rock_probe_assert(far_bed <= -13 && far_bed >= -26, "deep_far_out [far_bed]")
	storey_rock_probe_assert(sea_land_distance(sea_near) == 1 && sea_land_distance(sea_far) == 28, "distance_from_land")
	storey_rock_probe_assert(sea_seabed_storey(sea_lake) == -1 && sea_storey_is_water(sea_lake, -1) && !sea_storey_is_water(sea_lake, -2), "lake_column")
	storey_rock_probe_assert(sea_storey_is_water(sea_near, -1) && sea_storey_is_water(sea_near, near_bed) && !sea_storey_is_water(sea_near, near_bed - 1) && !sea_storey_is_water(sea_near, 0), "water_down_to_the_seabed")
	storey_rock_probe_assert(sea_zone_for_storey(-3) == SEA_ZONE_SHELF && sea_zone_for_storey(-10) == SEA_ZONE_OPEN && sea_zone_for_storey(-20) == SEA_ZONE_DEEP && sea_zone_for_storey(-30) == SEA_ZONE_ABYSS && !sea_zone_for_storey(0), "zones_by_storey")
	var/sea_refusal = rock_storey_dig_refusal(sea_far, -5)
	storey_rock_probe_assert(findtext(sea_refusal, "open sea") && isnull(rock_storey_dig_refusal(sea_far, far_bed - 1)), "rock_under_the_seabed_only [sea_refusal]")
	storey_rock_probe_assert(findtext(rock_storey_dig_refusal(sea_ford, -5), "seeps") && isnull(rock_storey_dig_refusal(sea_lake, -3)), "shallows_refuse_lakes_allow_below")
	storey_rock_probe_assert(sea_face_weeps(sea_far, -5) && !sea_face_weeps(sea_far, far_bed - 1) && !sea_face_weeps(sea_shore, -5), "faces_weep_by_the_sea")
	storey_rock_probe_assert(sea_seabed_storey(sea_far) == far_bed && sea_far.sea_seabed_cache == far_bed && sea_shore.sea_seabed_cache == 1, "seabed_cached")
	storey_rock_probe_assert(findtext(sea_depth_text(sea_far), "storeys down") && !sea_depth_text(sea_shore), "depth_text")
	// 4-way rings: a tile 3 across and 3 up from the land's corner is 6 steps out.
	var/turf/sea_corner_land = locate(15, 25, 1)
	sea_corner_land = sea_corner_land.ChangeTurf(/turf/floor/plating/storey_rock_probe)
	storey_rock_probe_assert(sea_land_distance(locate(18, 28, 1)) == 6, "four_way_distance [sea_land_distance(locate(18, 28, 1))]")
	var/turf/sea_iced = locate(16, 25, 1)
	sea_iced = sea_iced.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	storey_rock_probe_assert(sea_land_distance(locate(17, 25, 1)) == 2, "deep_ice_counts_as_water")
	// Ice over shallows is land, as the open shallows were: freezing and thawing them moves nothing.
	var/turf/sea_shallow = locate(17, 24, 1)
	sea_shallow = sea_shallow.ChangeTurf(/turf/floor/beach/water/shallowsaltwater)
	var/shallow_open = sea_land_distance(locate(18, 24, 1))
	// The weather's own freeze and thaw, beside deep salt water: the shallows come back as shallows.
	sea_shallow = ice_front_freeze(sea_shallow)
	var/shallow_frozen = sea_land_distance(locate(18, 24, 1))
	// Thickening drops the thin-ice marker; the shallows must still come back.
	for (var/obj/structure/broken_ice/thin_mark in sea_shallow)
		qdel(thin_mark)
		thin_mark.loc = null
	sea_shallow = ice_front_melt(sea_shallow)
	storey_rock_probe_assert(istype(sea_shallow, /turf/floor/beach/water/shallowsaltwater) && shallow_open == 1 && shallow_frozen == 1 && sea_land_distance(locate(18, 24, 1)) == 1, "shallow_ice_freeze_thaw_stable [sea_shallow?.type] [shallow_open] [shallow_frozen]")
	sea_shallow = sea_shallow.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	// A gallery dug under the water's bottom stays dry, whatever the bottom works out to later.
	rock_index_dug(sea_far, far_bed + 1, TRUE)
	storey_rock_probe_assert(!sea_storey_is_water(sea_far, far_bed + 1) && sea_storey_is_water(sea_far, far_bed), "dug_storey_stays_dry")
	rock_index_dug(sea_far, far_bed + 1, FALSE)
	// Frozen over, the column keeps its bottom and stays the sea.
	sea_far = sea_far.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	sea_far.sea_seabed_cache = 0
	storey_rock_probe_assert(sea_seabed_storey(sea_far) == far_bed && findtext(rock_storey_dig_refusal(sea_far, -5), "open sea") && isnull(rock_storey_dig_refusal(sea_far, far_bed - 1)) && sea_face_weeps(sea_far, -5), "deep_ice_keeps_its_column")
	sea_far = sea_far.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	sea_far.sea_seabed_cache = 0
	var/mob/living/human/storey_rock_probe/sea_miner = storey_rock_probe_actor(28, 12, "Moss")
	var/obj/structure/loft/cellar/rock/sea_miner_floor = rock_storey_open(locate(28, 12, 1), -30)
	sea_miner.loft_board(sea_miner_floor)
	sea_miner.handle_drowning()
	storey_rock_probe_assert(!sea_miner.drowning && !sea_miner.water_overlay && sea_miner.swim_tiredness == 0, "miner_under_the_sea_stays_dry")

	// Diving down the water storeys (storey_sea_diving.dm): no sea layer on this map, so the storeys take divers.
	storey_rock_probe_assert(sea_storey_diving_on(), "storey_diving_on_without_a_sea_layer")
	var/turf/dive_at = locate(5, 10, 1)
	var/dive_bed = sea_seabed_storey(dive_at)
	var/obj/structure/loft/sea_water/top_water = sea_storey_piece(dive_at, -1)
	storey_rock_probe_assert(istype(top_water) && !istype(top_water, /obj/structure/loft/sea_water/seabed) && !top_water.should_save && top_water.peek_sight == 5 && top_water.hide_level == storey_hide_level(-1), "water_piece_laid")
	storey_rock_probe_assert(sea_storey_piece(dive_at, -1) == top_water && !sea_storey_piece(dive_at, 0) && !sea_storey_piece(dive_at, dive_bed - 1) && !sea_storey_piece(sea_shore, -1), "water_piece_only_in_the_water")
	var/obj/structure/loft/sea_water/bottom = sea_storey_piece(dive_at, dive_bed)
	storey_rock_probe_assert(istype(bottom, /obj/structure/loft/sea_water/seabed), "seabed_piece_at_the_bottom [dive_bed]")
	var/mob/living/human/storey_rock_probe/diver = storey_rock_probe_actor(5, 10, "Dina")
	diver.loft_board(top_water)
	diver.free_diving = TRUE
	storey_rock_probe_assert(sea_storey_under(diver) == top_water && storey_of(diver) == -1, "diver_on_the_water_storey")
	storey_rock_probe_assert(!dive_at.outside_air_breathable(diver) && dive_at.outside_air_breathable(null) && dive_at.outside_ambient_c(diver) == 14 && isnull(dive_at.outside_ambient_c(null)), "nothing_to_breathe_down_there")
	storey_rock_probe_assert(diver.sea_updown_offer(UP) == "Surface" && diver.sea_updown_offer(DOWN) == "Dive", "hud_offers")
	storey_rock_probe_assert(isnull(diver.sea_storey_dive_refusal(dive_at, -2)) && findtext(diver.sea_storey_dive_refusal(dive_at, dive_bed - 1), "bottom"), "dive_refusals_shelf")
	storey_rock_probe_assert(findtext(diver.sea_storey_dive_refusal(sea_far, -6), "strong swimmer") && findtext(diver.sea_storey_dive_refusal(sea_far, -14), "sealed diving suit"), "dive_refusals_by_depth")
	var/obj/structure/loft/sea_water/second = sea_storey_piece(dive_at, -2)
	diver.sea_storey_move(second)
	sea_storey_piece_tidy(top_water)
	sea_storey_piece_tidy(second)
	storey_rock_probe_assert(storey_of(diver) == -2 && QDELETED(top_water) && !QDELETED(second), "down_a_storey_and_tidy")
	storey_rock_probe_assert(diver.sea_updown_offer(UP) == "Swim up", "swim_up_offered")
	diver.loft_step(EAST)
	storey_rock_probe_assert(get_turf(diver) == locate(6, 10, 1) && storey_of(diver) == -2 && istype(diver.loft_floor, /obj/structure/loft/sea_water), "swims_across_laying_water")
	var/obj/item/stack/material/wood/dropped_log = new(get_turf(diver))
	dropped_log.loft_item_settle(diver)
	storey_rock_probe_assert(storey_of(dropped_log) == sea_seabed_storey(get_turf(diver)), "let_go_sinks_to_the_bottom")
	var/obj/structure/loft/sea_water/log_bed = sea_storey_piece(get_turf(diver), sea_seabed_storey(get_turf(diver)))
	qdel(log_bed)
	storey_rock_probe_assert(storey_of(dropped_log) == sea_seabed_storey(get_turf(diver)) && dropped_log.loft_item, "water_taken_up_leaves_the_bottom_alone")
	storey_rock_probe_assert(diver.dive_zone(get_turf(diver)) == sea_zone_for_storey(-2), "scuba_reads_the_storey_zone")
	diver.free_diving = FALSE
	diver.handle_drowning()
	storey_rock_probe_assert(diver.free_diving && diver.swim_breath > 0, "unsealed_in_the_water_holds_breath")
	var/obj/structure/diving_bell/bell = new(dive_at)
	var/bell_why = bell.lower_refusal()
	storey_rock_probe_assert(isnull(bell_why) && bell.lower() && bell.storey_fitting == dive_bed && bell.on_seabed() && diving_bell_at(dive_at, dive_bed) == bell && !diving_bell_at(dive_at, -1), "bell_lowers_down_the_storeys [bell_why]")
	bell.air = 10
	storey_rock_probe_assert(isnull(bell.raise_refusal()) && bell.raise() && !bell.storey_fitting && !bell.on_seabed() && bell.air > 10, "bell_hauls_up_and_fills")
	qdel(bell)
	storey_rock_probe_assert(sea_storey_water_c(sea_far, -20) == 4 && sea_storey_water_c(sea_lake, -1) == 10, "water_temperatures")
	// Ice over the column: still nothing to breathe, and no way up until a hole is cut.
	var/turf/iced_over = get_turf(diver)
	iced_over = iced_over.ChangeTurf(/turf/floor/beach/water/ice/salty/deep)
	storey_rock_probe_assert(sea_storey_under(diver) && !iced_over.outside_air_breathable(diver) && !diver.swim_to_surface(TRUE) && storey_of(diver) == -2, "ice_closes_the_surface")
	diver.free_diving = TRUE
	storey_rock_probe_assert(!diver.scuba_slow_ascent() && storey_of(diver) == -2, "ascend_slowly_sees_the_ice")
	new /obj/structure/ice_hole(iced_over)
	var/oxy_before = diver.getOxyLoss()
	storey_rock_probe_assert(diver.swim_to_surface(TRUE) && !diver.loft_floor && !diver.free_diving && diver.getOxyLoss() > oxy_before && storey_of(diver) == 0, "breath_runs_out_surface")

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

