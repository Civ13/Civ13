// Full-source probe: riding on top of a vehicle (vehicle_decks.dm). Getting up
// from outside and through a hatch, walking across the roof, riding along when
// it drives and turns, sight over walls, melee only between people on top,
// shots aimed at someone on top, jumping off and falling when the roof goes.
// do_after is skipped by calling board_vehicle_deck after the same refusal.
// Also: crew turning out of a turret hatch (vehicle_turn_out.dm), the covered
// double-decker bus and deck lockers (deck_locker.dm), with renders of each
// when CIV13_PROBE_RENDER_DIR is set (render.dm).
/world
	hub = ""
	visibility = 0
	maxx = 60
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/vehicle_decks_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/vehicle_decks_probe/New()
	map = src

/turf/floor/plating/vehicle_decks_probe

/mob/living/human/vehicle_decks_probe/human_subtile_authority(client/owner)
	return TRUE

var/vehicle_decks_probe_checks = 0

/proc/vehicle_decks_probe_assert(ok, label)
	vehicle_decks_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/vehicle_decks_probe_actor(tx, ty, char_name = "Rider")
	var/mob/living/human/vehicle_decks_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

// A 2 by 3 car facing north with its south-west corner at x,y.
/proc/vehicle_decks_probe_car(x, y, axis_type = /obj/structure/vehicleparts/axis/car)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame(locate(x + dx, y + dy, 1))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(locate(x, y + 1, 1))
	E.anchored = FALSE
	new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline(locate(x + 1, y + 1, 1))
	var/obj/structure/bed/chair/drivers/D = new(locate(x + 1, y, 1))
	D.anchored = FALSE
	for (var/turf/T in list(locate(x, y, 1), locate(x + 1, y, 1), locate(x, y + 2, 1), locate(x + 1, y + 2, 1)))
		new /obj/structure/vehicleparts/movement(T)
	var/obj/structure/vehicleparts/axis/A = new axis_type(locate(x, y, 1))
	var/why = A.assemble(NORTH)
	vehicle_decks_probe_assert(isnull(why), "car_assembled ([why])")
	return A

/proc/vehicle_decks_probe_frame(obj/structure/vehicleparts/axis/A, turf/T)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis == A)
			return F
	return null

/proc/vehicle_decks_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	map = new /obj/map_metadata/vehicle_decks_probe
	vehicle_decks_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	var/obj/structure/vehicleparts/axis/A = vehicle_decks_probe_car(10, 10)
	var/obj/structure/vehicleparts/frame/side = vehicle_decks_probe_frame(A, locate(10, 11, 1))
	vehicle_decks_probe_assert(side && vehicle_deck_walkable(side), "roofed_frame_walkable")

	// Up from outside: next to the car, not inside it.
	var/mob/living/human/vehicle_decks_probe/ann = vehicle_decks_probe_actor(9, 11, "Ann")
	var/mob/living/human/vehicle_decks_probe/bob = vehicle_decks_probe_actor(10, 12, "Bob")
	var/mob/living/human/vehicle_decks_probe/far = vehicle_decks_probe_actor(5, 20, "Far")
	vehicle_decks_probe_assert(isnull(ann.vehicle_deck_refusal(side)), "adjacent_climb_allowed")
	vehicle_decks_probe_assert(findtext(bob.vehicle_deck_refusal(side), "inside it"), "inside_needs_a_hatch")
	vehicle_decks_probe_assert(findtext(far.vehicle_deck_refusal(side), "next to"), "must_be_adjacent")
	vehicle_decks_probe_assert(los_eye_level(ann) == LOS_EYE_STANDING, "ground_eye")
	vehicle_decks_probe_assert(ann.board_vehicle_deck(side), "boarded")
	vehicle_decks_probe_assert(ann.loc == side.loc && ann.vehicle_deck == side && los_on_vehicle_deck(ann) && vehicle_deck_axis(ann) == A, "on_top")
	vehicle_decks_probe_assert(ann.layer > 11 && ann.rest_pixel_y() > 0, "drawn_above_roof")
	vehicle_decks_probe_assert(los_eye_level(ann) == LOS_EYE_DECK && los_target_top(ann) > 3, "eye_over_walls")
	var/list/field = los_terrain_for(ann, 7)
	vehicle_decks_probe_assert(islist(field) && field.len == 3, "deck_field")
	var/datum/los_terrain_field/LF = field[1]
	vehicle_decks_probe_assert(LF.eye == LOS_EYE_DECK, "deck_field_eye")
	vehicle_decks_probe_assert(findtext(ann.vehicle_deck_refusal(side), "already"), "one_deck_at_a_time")

	// Walk across the roof: the next frame north is still the car.
	vehicle_decks_probe_assert(ann.vehicle_deck_step(NORTH) && ann.loc == locate(10, 12, 1) && vehicle_deck_axis(ann) == A, "walk_across_roof")
	vehicle_decks_probe_assert(ann.vehicle_deck_step(EAST) && ann.loc == locate(11, 12, 1) && vehicle_deck_axis(ann) == A, "walk_over_inner_walls")

	// Melee: nobody inside or on the ground reaches the roof; riders on the
	// same roof reach each other.
	vehicle_decks_probe_assert(tree_melee_blocked(bob, ann) && tree_melee_blocked(ann, bob), "no_melee_roof_to_inside")
	var/mob/living/human/vehicle_decks_probe/cat = vehicle_decks_probe_actor(12, 12, "Cat")
	vehicle_decks_probe_assert(tree_melee_blocked(cat, ann), "no_melee_ground_to_roof")
	vehicle_decks_probe_assert(cat.board_vehicle_deck(vehicle_decks_probe_frame(A, locate(11, 11, 1))), "second_rider")
	vehicle_decks_probe_assert(!tree_melee_blocked(cat, ann) && !tree_melee_blocked(ann, cat), "same_roof_melee")
	cat.leave_vehicle_deck(locate(12, 11, 1), "climb")
	vehicle_decks_probe_assert(!cat.vehicle_deck && cat.loc == locate(12, 11, 1) && cat.pixel_y == 0, "climbed_down_beside")

	// Shots: one aimed at the rider meets her before the car's walls.
	var/obj/item/projectile/P = new(locate(13, 12, 1))
	P.original = ann
	var/list/order = P.projectile_tile_order(ann.loc)
	vehicle_decks_probe_assert(order.len && order[1] == ann, "aimed_shot_reaches_rider_first")
	P.original = bob
	order = P.projectile_tile_order(ann.loc)
	vehicle_decks_probe_assert(order[1] != ann, "stray_shots_keep_tile_order")
	qdel(P)

	// The roof rides with the car when it drives and turns.
	var/turf/before = get_turf(ann)
	vehicle_decks_probe_assert(A.do_move() && get_turf(ann) == get_step(before, NORTH), "rides_along")
	ann.vehicle_deck_check()
	vehicle_decks_probe_assert(los_on_vehicle_deck(ann) && vehicle_deck_axis(ann) == A, "still_on_top_after_driving")
	turn_swing_last = null
	vehicle_decks_probe_assert(A.do_matrix(A.dir, TURN_LEFT(A.dir), "left"), "turns")
	// The turn is drawn as the car swinging round its pivot on an arc, its
	// frames turning as they go and the rider carried round upright.
	var/list/swing = turn_swing_last
	vehicle_decks_probe_assert(swing && swing[3] == 90 && swing[4] > swing[5] && swing[5] > 0, "turn_drawn_as_one_swing ([swing ? "[swing[3]] degrees, [swing[4]] swung, [swing[5]] turning" : "none"])")
	var/matrix/upright = ann.transform
	vehicle_decks_probe_assert(upright.a == 1 && upright.e == 1 && !upright.b && !upright.d, "rider_swings_round_upright")
	sleep(20)
	ann.vehicle_deck_check()
	vehicle_decks_probe_assert(A.dir == WEST && los_on_vehicle_deck(ann) && vehicle_deck_axis(ann) == A, "still_on_top_after_turning")

	// Jumping off the edge lands at once on the ground beside the car.
	var/obj/structure/vehicleparts/frame/now = ann.vehicle_deck
	var/turf/edge = null
	for (var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/T = get_step(now.loc, d)
		if (T && !vehicle_deck_at(T))
			edge = T
			ann.dir = d
			break
	vehicle_decks_probe_assert(edge, "found_an_edge")
	var/brute = ann.getBruteLoss()
	vehicle_decks_probe_assert(ann.vehicle_deck_step(ann.dir) && ann.loc == edge && !ann.vehicle_deck && ann.pixel_y == 0 && ann.layer < 11, "jumped_off_edge")
	vehicle_decks_probe_assert(ann.getBruteLoss() > brute, "jump_hurts")
	vehicle_decks_probe_assert(los_eye_level(ann) != LOS_EYE_DECK, "eye_back_down")

	// Through a hatch: a seat under a sunroof lets the rider up from inside.
	var/obj/structure/vehicleparts/axis/B = vehicle_decks_probe_car(20, 10)
	var/obj/structure/vehicleparts/frame/seat_frame = vehicle_decks_probe_frame(B, locate(21, 10, 1))
	var/mob/living/human/vehicle_decks_probe/dan = vehicle_decks_probe_actor(21, 10, "Dan")
	vehicle_decks_probe_assert(findtext(dan.vehicle_deck_refusal(seat_frame, TRUE), "no hatch"), "no_hatch_in_a_plain_car")
	seat_frame.sunroof = TRUE
	vehicle_decks_probe_assert(vehicle_deck_hatch(seat_frame) && isnull(dan.vehicle_deck_refusal(seat_frame, TRUE)), "sunroof_is_a_hatch")
	vehicle_decks_probe_assert(dan.board_vehicle_deck(seat_frame) && dan.loc == seat_frame.loc && los_on_vehicle_deck(dan), "up_through_sunroof")
	dan.leave_vehicle_deck(null)
	vehicle_decks_probe_assert(!dan.vehicle_deck && dan.loc == seat_frame.loc, "back_down_through_sunroof")

	// The roof going away drops the rider; so does a stun.
	vehicle_decks_probe_assert(dan.board_vehicle_deck(seat_frame), "up_again")
	brute = dan.getBruteLoss()
	qdel(seat_frame)
	dan.vehicle_deck_check()
	vehicle_decks_probe_assert(!dan.vehicle_deck && dan.getBruteLoss() > brute && dan.pixel_y == 0, "fell_when_roof_gone")
	var/obj/structure/vehicleparts/frame/back = vehicle_decks_probe_frame(B, locate(20, 12, 1))
	var/mob/living/human/vehicle_decks_probe/eve = vehicle_decks_probe_actor(19, 12, "Eve")
	vehicle_decks_probe_assert(eve.board_vehicle_deck(back), "eve_up")
	eve.weakened = 3
	eve.vehicle_deck_check()
	vehicle_decks_probe_assert(!eve.vehicle_deck && !vehicle_deck_at(get_turf(eve)), "stun_falls_beside")

	// The double-decker bus: built from the works layout, every frame an
	// upper deck, stairs inside lead up and back down without leaving it.
	var/obj/structure/car_workshop/W = new(locate(2, 20, 1))
	vehicle_decks_probe_assert(W.model_size("Double-decker bus") == 5 && W.largest_model_size() == 4, "bus_oversize_bay")
	var/obj/effects/premadevehicles/bus/doubledecker/plan = new(null, TRUE)
	var/obj/structure/vehicleparts/axis/bus = W.assemble_layout(plan, 5)
	qdel(plan)
	vehicle_decks_probe_assert(istype(bus, /obj/structure/vehicleparts/axis/car/bus), "bus_assembled")
	var/decks = 0
	var/obj/structure/vehicle_stairs/stairs = null
	for (var/obj/structure/vehicleparts/frame/F in bus.components)
		if (F.upper_deck && vehicle_deck_walkable(F))
			decks++
		if (!stairs)
			stairs = locate(/obj/structure/vehicle_stairs) in F.loc
	vehicle_decks_probe_assert(decks == 10 && stairs, "bus_upper_deck_and_stairs")
	var/obj/structure/vehicleparts/frame/stair_frame = vehicle_decks_probe_frame(bus, stairs.loc)
	vehicle_decks_probe_assert(vehicle_deck_hatch(stair_frame), "stairs_lead_up")
	var/mob/living/human/vehicle_decks_probe/fay = vehicle_decks_probe_actor(stairs.x, stairs.y, "Fay")
	vehicle_decks_probe_assert(isnull(fay.vehicle_deck_refusal(stair_frame, TRUE)), "upstairs_allowed")
	vehicle_decks_probe_assert(fay.board_vehicle_deck(stair_frame) && los_on_vehicle_deck(fay) && vehicle_deck_axis(fay) == bus, "upstairs")
	fay.leave_vehicle_deck(null)
	vehicle_decks_probe_assert(!fay.vehicle_deck && fay.loc == stairs.loc, "downstairs_inside")
	var/mob/living/human/vehicle_decks_probe/gus = vehicle_decks_probe_actor(stairs.x, stairs.y - 1, "Gus")
	vehicle_decks_probe_assert(findtext(gus.vehicle_deck_refusal(vehicle_decks_probe_frame(bus, gus.loc), TRUE), "no hatch"), "only_the_stairs_lead_up")

	// Crashes, hard turns and low roofs throw riders off the top.
	var/obj/structure/vehicleparts/axis/C = vehicle_decks_probe_car(24, 20)
	var/mob/living/human/vehicle_decks_probe/hal = vehicle_decks_probe_actor(23, 21, "Hal")
	vehicle_decks_probe_assert(hal.board_vehicle_deck(vehicle_decks_probe_frame(C, locate(24, 21, 1))) && C.deck_riders().len == 1, "hal_up")
	C.deck_jolt(100, NORTH, "Crash!")
	vehicle_decks_probe_assert(!hal.vehicle_deck && hal.loc == locate(24, 23, 1), "crash_throws_ahead_past_the_edge")
	vehicle_decks_probe_assert(hal.board_vehicle_deck(vehicle_decks_probe_frame(C, locate(24, 22, 1))), "hal_up_again")
	C.currentspeed = 2
	vehicle_decks_probe_assert(C.do_matrix(C.dir, TURN_LEFT(C.dir), "left") && hal.vehicle_deck, "slow_turn_keeps_rider")
	sleep(20)
	C.currentspeed = 5
	vehicle_decks_probe_assert(C.do_matrix(C.dir, TURN_LEFT(C.dir), "left") && !hal.vehicle_deck && !vehicle_deck_at(get_turf(hal)), "hard_turn_flings_rider")
	sleep(20)
	C.currentspeed = 0
	var/obj/structure/vehicleparts/frame/lead = null
	for (var/obj/structure/vehicleparts/frame/F in C.components)
		var/turf/ahead = get_step(F.loc, C.dir)
		if (ahead && !vehicle_deck_at(ahead))
			lead = F
			break
	var/mob/living/human/vehicle_decks_probe/ivy = vehicle_decks_probe_actor(hal.x, hal.y, "Ivy")
	vehicle_decks_probe_assert(lead && ivy.board_vehicle_deck(lead), "ivy_up_front")
	new /obj/roof(get_step(lead.loc, C.dir))
	vehicle_decks_probe_assert(C.do_move() && !ivy.vehicle_deck && !(locate(/obj/roof) in get_turf(ivy)), "low_roof_sweeps_rider_off")

	// Train roofs: two coaches facing east, coupled; ride on top, walk from
	// car to car, ride along, jump off. Flatbeds have no roof.
	var/obj/structure/train_car_kit/coach/K1 = new(locate(14, 4, 1))
	var/obj/structure/trains/platform/car1 = K1.assemble(EAST)
	var/obj/structure/train_car_kit/coach/K2 = new(locate(10, 4, 1))
	var/obj/structure/trains/platform/car2 = K2.assemble(EAST)
	var/obj/structure/trains/platform/tail1 = car1
	while (tail1.connected)
		tail1 = tail1.connected
	tail1.connected = car2
	vehicle_decks_probe_assert(car1.roofed() && car2.roofed() && car1.car_id != car2.car_id, "coaches_have_roofs")
	var/obj/structure/train_car_kit/flat_kit = new(locate(25, 4, 1))
	var/obj/structure/trains/platform/flat = flat_kit.assemble(EAST)
	vehicle_decks_probe_assert(!flat.roofed() && !vehicle_deck_at(flat.loc), "flatbed_has_no_roof")
	var/atom/side_deck = vehicle_deck_at(locate(12, 5, 1))
	vehicle_decks_probe_assert(istype(side_deck, /obj/structure/train_part/deck) && istype(vehicle_deck_at(locate(12, 4, 1)), /obj/structure/trains/platform), "car_tiles_are_deck_surfaces")
	vehicle_decks_probe_assert(car1.roof_images && car1.roof_images.len == 3, "coach_has_roof_pictures")
	var/image/roof_left = car1.roof_images[1]
	var/image/roof_mid = car1.roof_images[2]
	vehicle_decks_probe_assert(roof_mid.loc == car1 && istype(roof_left.loc, /obj/structure/train_part/deck) && roof_mid.icon_state == "roof_coach_fc" && roof_mid.dir == EAST, "roof_pictures_ride_the_car")
	vehicle_decks_probe_assert(isnull(flat.roof_images), "flatbed_has_no_roof_picture")
	var/mob/living/human/vehicle_decks_probe/jo = vehicle_decks_probe_actor(12, 6, "Jo")
	var/mob/living/human/vehicle_decks_probe/kim = vehicle_decks_probe_actor(13, 4, "Kim")
	vehicle_decks_probe_assert(isnull(jo.vehicle_deck_refusal(side_deck)), "climb_onto_coach_from_beside")
	vehicle_decks_probe_assert(findtext(kim.vehicle_deck_refusal(vehicle_deck_at(locate(13, 5, 1))), "inside it"), "inside_the_coach_cannot_climb")
	vehicle_decks_probe_assert(jo.board_vehicle_deck(side_deck) && los_eye_level(jo) == LOS_EYE_DECK, "on_the_coach_roof")
	vehicle_decks_probe_assert(jo.vehicle_deck_step(SOUTH) && istype(jo.vehicle_deck, /obj/structure/trains/platform) && jo.loc == locate(12, 4, 1), "walk_onto_the_centre")
	vehicle_decks_probe_assert(jo.vehicle_deck_step(WEST) && jo.vehicle_deck_step(WEST) && vehicle_deck_group(jo) == car2.car_id, "walk_car_to_car")
	vehicle_decks_probe_assert(tree_melee_blocked(kim, jo), "no_melee_inside_to_roof")
	var/mob/living/human/vehicle_decks_probe/lee = vehicle_decks_probe_actor(11, 6, "Lee")
	vehicle_decks_probe_assert(lee.board_vehicle_deck(vehicle_deck_at(locate(11, 5, 1))) && !tree_melee_blocked(lee, jo), "melee_across_the_coupling")
	lee.leave_vehicle_deck(locate(11, 6, 1))
	var/turf/jo_was = get_turf(jo)
	vehicle_decks_probe_assert(car1.Move(get_step(car1.loc, EAST), EAST) && get_turf(jo) == get_step(jo_was, EAST), "rides_along_the_track")
	jo.vehicle_deck_check()
	vehicle_decks_probe_assert(los_on_vehicle_deck(jo) && vehicle_deck_group(jo) == car2.car_id, "still_on_the_roof_after_moving")
	new /obj/roof(get_turf(jo))
	train_deck_clearance(list(jo), WEST)
	vehicle_decks_probe_assert(!jo.vehicle_deck && !vehicle_deck_at(get_turf(jo)), "low_roof_sweeps_train_rider")
	var/mob/living/human/vehicle_decks_probe/max = vehicle_decks_probe_actor(14, 6, "Max")
	vehicle_decks_probe_assert(max.board_vehicle_deck(vehicle_deck_at(locate(14, 5, 1))) && max.vehicle_deck_step(NORTH) && !max.vehicle_deck && max.loc == locate(14, 6, 1), "jump_off_the_coach")

// Every vehicle roof, covered deck roof and turret picture in the block, as a
// viewer outside every vehicle there is shown them (human_helpers.dm). Images of
// the vehicle inside_axis are left out, as for someone riding in it.
/proc/vehicle_decks_probe_images(x1, y1, x2, y2, obj/structure/vehicleparts/axis/inside_axis = null)
	. = list()
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		for (var/obj/structure/vehicleparts/frame/F in T)
			if (inside_axis && F.axis == inside_axis)
				continue
			if (F.roof)
				. += F.roof
			var/image/cover = F.deck_cover_image()
			if (cover)
				. += cover
		for (var/obj/structure/turret/TT in T)
			if (TT.turret_image)
				. += TT.turret_image
			var/obj/structure/vehicleparts/frame/under = locate() in TT.loc
			if (TT.turret_roof_image && !(inside_axis && under && under.axis == inside_axis))
				. += TT.turret_roof_image

// Dresses H for a render.
/proc/vehicle_decks_probe_dress(mob/living/human/H)
	H.h_style = "Short Hair"
	H.equip_to_slot_or_del(new /obj/item/clothing/under/medieval(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/medieval(H), slot_shoes)
	H.update_hair(0)
	H.regenerate_icons()

/proc/vehicle_decks_probe_more()
	// ---- Turning out of a turret hatch (vehicle_turn_out.dm) ----
	// A Panzer IV from its map layout: hull, tracks, engine, seats and turret.
	var/obj/effects/premadevehicles/tank/panzeriv/tank_plan = new(null, TRUE)
	for (var/coords in tank_plan.tocreate)
		var/list/C = splittext(coords, ",")
		for (var/partpath in tank_plan.tocreate[coords])
			if (!ispath(partpath, /obj/item))
				new partpath(locate(33 + text2num(C[1]), 1 + text2num(C[2]), 1))
	var/obj/structure/vehicleparts/axis/hull = new tank_plan.axis(locate(34, 2, 1))
	qdel(tank_plan)
	var/hull_why = hull.assemble(SOUTH)
	vehicle_decks_probe_assert(isnull(hull_why), "tank_hull_assembled ([hull_why])")
	for (var/obj/structure/vehicleparts/movement/track in block(locate(34, 2, 1), locate(36, 5, 1)))
		track.MouseDrop(locate(/obj/structure/vehicleparts/frame) in track.loc)
	var/obj/structure/turret/TT = locate() in locate(35, 3, 1)
	for (var/obj/structure/vehicleparts/frame/F in hull.components)
		F.update_icon()
	vehicle_decks_probe_assert(TT && TT.commander_seat && TT.gunner_seat, "tank_turret_with_seats")
	var/obj/structure/vehicleparts/frame/tank_frame = locate() in TT.loc
	var/obj/structure/vehicleparts/axis/tank = tank_frame ? tank_frame.axis : null
	vehicle_decks_probe_assert(istype(tank, /obj/structure/vehicleparts/axis/heavy), "tank_assembled")
	TT.update_icon()
	TT.commander_seat.update_icon()
	TT.gunner_seat.update_icon()
	var/mob/living/human/vehicle_decks_probe/cmdr = vehicle_decks_probe_actor(TT.commander_seat.x, TT.commander_seat.y, "Commander")
	vehicle_decks_probe_assert(findtext(cmdr.turn_out_refusal(), "commander or gunner"), "turn_out_needs_a_turret_seat")
	TT.commander_seat.buckle_mob(cmdr)
	vehicle_decks_probe_assert(cmdr.buckled == TT.commander_seat && isnull(cmdr.turn_out_refusal()), "commander_may_turn_out")
	var/mob/living/human/vehicle_decks_probe/gnr = vehicle_decks_probe_actor(TT.gunner_seat.x, TT.gunner_seat.y, "Gunner")
	TT.gunner_seat.buckle_mob(gnr)
	vehicle_decks_probe_dress(cmdr)
	vehicle_decks_probe_dress(gnr)
	vehicle_decks_probe_assert(gnr.buckled == TT.gunner_seat && isnull(gnr.turn_out_refusal()), "gunner_may_turn_out")
	vehicle_decks_probe_assert(!cmdr.in_roof_hatch() && los_eye_level(cmdr) == LOS_EYE_STANDING && !cmdr.gun_hatch_mask_state(), "turned_in_by_default")
	vd_render_block(32, 1, 38, 8, 1, "tank-crew-turned-in", vehicle_decks_probe_images(32, 1, 38, 8))
	vehicle_decks_probe_assert(cmdr.turn_out_now() && cmdr.turned_out() && cmdr.in_roof_hatch(), "commander_turns_out")
	vehicle_decks_probe_assert(cmdr.buckled == TT.commander_seat && cmdr.layer > 13, "still_seated_drawn_over_the_turret_roof")
	vehicle_decks_probe_assert(cmdr.gun_hatch_mask_state() == "gunner_hatch_mask", "only_upper_body_shows")
	vehicle_decks_probe_assert(los_eye_level(cmdr) == LOS_EYE_DECK && los_target_top(cmdr) > 3, "turned_out_sees_and_is_seen_over_walls")
	vehicle_decks_probe_assert(cmdr.climb_view_stages() == 2, "turned_out_view_widens")
	var/list/hatch_field = los_terrain_for(cmdr, 7)
	vehicle_decks_probe_assert(islist(hatch_field) && hatch_field.len == 3, "turned_out_field")
	var/obj/item/projectile/hatch_shot = new(locate(cmdr.x + 4, cmdr.y, 1))
	hatch_shot.original = cmdr
	var/list/hatch_order = hatch_shot.projectile_tile_order(cmdr.loc)
	vehicle_decks_probe_assert(hatch_order.len && hatch_order[1] == cmdr, "aimed_shot_reaches_turned_out_crew_first")
	qdel(hatch_shot)
	vehicle_decks_probe_assert(gnr.turn_out_now() && gnr.turned_out(), "gunner_turns_out")
	cmdr.regenerate_icons()
	gnr.regenerate_icons()
	vd_render_block(32, 1, 38, 8, 1, "tank-crew-turned-out", vehicle_decks_probe_images(32, 1, 38, 8))
	cmdr.turn_out_check()
	vehicle_decks_probe_assert(cmdr.turned_out(), "stays_out_while_seated")
	var/obj/roof/low = new(cmdr.loc)
	cmdr.turn_out_check()
	vehicle_decks_probe_assert(!cmdr.turned_out() && cmdr.layer < 13 && !cmdr.gun_hatch_mask_state(), "roof_overhead_ducks_crew_in")
	vehicle_decks_probe_assert(findtext(cmdr.turn_out_refusal(), "roof"), "no_turning_out_under_a_roof")
	qdel(low)
	vehicle_decks_probe_assert(cmdr.turn_out_now(), "out_again")
	cmdr.paralysis = 5
	cmdr.turn_out_check()
	vehicle_decks_probe_assert(!cmdr.turned_out(), "knocked_out_slumps_in")
	cmdr.paralysis = 0
	TT.gunner_seat.unbuckle_mob()
	gnr.turn_out_check()
	vehicle_decks_probe_assert(!gnr.turned_out() && !gnr.in_roof_hatch() && gnr.layer < 13 && los_eye_level(gnr) == LOS_EYE_STANDING, "leaving_the_seat_turns_in")

	// ---- The covered double-decker bus (vehicle_decks.dm, bus.dm) ----
	var/obj/structure/car_workshop/W = new(locate(32, 20, 1))
	vehicle_decks_probe_assert(W.model_size("Covered double-decker bus") == 5, "covered_bus_in_the_works")
	var/obj/effects/premadevehicles/bus/doubledecker/covered/plan = new(null, TRUE)
	var/obj/structure/vehicleparts/axis/bus = W.assemble_layout(plan, 5)
	qdel(plan)
	vehicle_decks_probe_assert(istype(bus, /obj/structure/vehicleparts/axis/car/bus/covered) && bus.covered_deck, "covered_bus_assembled")
	var/obj/structure/vehicle_stairs/stairs = null
	var/covered = 0
	for (var/obj/structure/vehicleparts/frame/F in bus.components)
		F.update_icon()
		if (vehicle_deck_covered(F))
			covered++
		if (!stairs)
			stairs = locate(/obj/structure/vehicle_stairs) in F.loc
	vehicle_decks_probe_assert(covered == 10 && stairs, "every_upper_deck_frame_covered")
	var/obj/structure/vehicleparts/frame/stair_frame = vehicle_decks_probe_frame(bus, stairs.loc)
	var/image/cover = stair_frame.deck_cover_image()
	vehicle_decks_probe_assert(cover && cover.layer > 11.5 && cover.pixel_y > stair_frame.roof.pixel_y && cover.loc == stair_frame, "covered_deck_roof_drawn_over_riders")
	var/obj/structure/vehicleparts/frame/side = null
	var/turf/outside = null
	for (var/obj/structure/vehicleparts/frame/F in bus.components)
		var/turf/E = get_step(F.loc, EAST)
		if (E && !vehicle_deck_at(E))
			side = F
			outside = E
			break
	var/mob/living/human/vehicle_decks_probe/nan = vehicle_decks_probe_actor(outside.x, outside.y, "Nan")
	vehicle_decks_probe_assert(findtext(nan.vehicle_deck_refusal(side), "closed in"), "no_climbing_onto_a_covered_deck")
	var/mob/living/human/vehicle_decks_probe/oli = vehicle_decks_probe_actor(stairs.x, stairs.y, "Oli")
	vehicle_decks_probe_assert(isnull(oli.vehicle_deck_refusal(stair_frame, TRUE)) && oli.board_vehicle_deck(stair_frame), "up_the_covered_bus_stairs")
	oli.forceMove(side.loc)
	oli.vehicle_deck = side
	oli.dir = EAST
	vehicle_decks_probe_assert(!oli.vehicle_deck_step(EAST) && oli.vehicle_deck == side && oli.loc == side.loc, "covered_sides_stop_a_jump")
	vehicle_decks_probe_assert(!oli.start_vehicle_deck_down() && oli.vehicle_deck == side, "climb_down_only_by_the_stairs")
	bus.deck_jolt(100, NORTH, "Crash!")
	vehicle_decks_probe_assert(oli.vehicle_deck == side, "crash_leaves_covered_riders")
	var/obj/roof/over_bus = new(side.loc)
	bus.deck_clearance(SOUTH)
	vehicle_decks_probe_assert(oli.vehicle_deck == side, "low_roof_leaves_covered_riders")
	qdel(over_bus)
	oli.weakened = 3
	oli.vehicle_deck_check()
	vehicle_decks_probe_assert(oli.vehicle_deck == side, "covered_deck_holds_a_fallen_rider")
	oli.weakened = 0
	oli.dir = SOUTH
	vehicle_decks_probe_dress(oli)
	vd_render_block(31, 19, 39, 27, 1, "covered-bus-from-outside", vehicle_decks_probe_images(31, 19, 39, 27))
	vd_render_block(31, 19, 39, 27, 1, "covered-bus-from-inside", vehicle_decks_probe_images(31, 19, 39, 27, bus))

	// ---- Deck lockers (deck_locker.dm) ----
	var/obj/structure/closet/deck_locker/DL = new(locate(45, 10, 1))
	vehicle_decks_probe_assert(!DL.density && DL.anchored && !DL.store_mobs, "deck_locker_lies_flat")
	var/mob/living/human/vehicle_decks_probe/pip = vehicle_decks_probe_actor(44, 10, "Pip")
	vehicle_decks_probe_assert(DL.CanPass(pip, DL.loc), "walk_over_a_shut_locker")
	vehicle_decks_probe_assert(DL.open() && !DL.density, "locker_opens_flat")
	var/obj/item/weapon/storage/toolbox/emergency/kit = new(DL.loc)
	pip.forceMove(DL.loc)
	vehicle_decks_probe_assert(DL.close() && kit.loc == DL && pip.loc == DL.loc && !DL.density, "close_stows_things_not_people")
	vehicle_decks_probe_assert(DL.craft_cargo() && sea_crossing_closet_ok(DL.type), "locker_sails_and_crosses_with_her")
	pip.forceMove(locate(44, 10, 1))
	var/obj/structure/closet/deck_locker/DL2 = new(locate(47, 10, 1))
	DL2.open()
	vd_render_block(43, 8, 49, 12, 1, "deck-lockers-shut-and-open")

/world/New()
	OpenPort("none")
	var/error = null
	try
		vehicle_decks_probe_run()
		vehicle_decks_probe_more()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = vehicle_decks_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
