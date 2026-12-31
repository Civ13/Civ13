// ============================================================
// Vehicle roof decks: riding on top of a vehicle
// ------------------------------------------------------------
// The top of a vehicle is a raised deck on the street's own level, not a
// second z-level (multi-deck vehicles plan, Phase 1). Someone up there stands
// on the same tile as whoever rides inside, carries a deck (the frame under
// their feet) the way a tree climber carries a tree, and is drawn raised over
// the roof. So nothing falls through open air, nothing has to exist above the
// street, and a save only ever holds one level.
//
//   - Up: grab a roofed frame from outside with a free hand (or Climb Onto
//     Roof), or climb out through the hatch over your seat in a tank
//     (Climb Through Hatch).
//   - On top: walk across the roofed frames of that vehicle (or one parked
//     against it). The deck rides with the vehicle when it drives or turns.
//   - Off: walking off the edge is a jump that lands at once on the tile
//     beside the vehicle and hurts a little; Climb Down is the careful way,
//     back through a hatch when you stand on one.
//   - Up there you see over walls (los_terrain.dm), cannot reach anyone below
//     in melee, and can be shot at directly (projectile.dm).
//   - A crash or a hard turn at speed throws riders off, and driving under a
//     roof sweeps them off backwards (deck_jolt, deck_clearance).
//   - A covered upper deck (a covered double-decker bus) has sides and a roof
//     of its own: nobody climbs on or jumps off it, only the stairs inside
//     lead up and down, and crashes, hard turns and low roofs leave its
//     riders where they are. From outside its roof is drawn over them.
// ============================================================

#define VEHICLE_DECK_CLIMB_TIME 30
#define VEHICLE_DECK_DOWN_TIME 20
#define VEHICLE_DECK_THROW_RANGE 6
// A covered upper deck's roof: over its riders (VEHICLE_DECK_LAYER).
#define VEHICLE_DECK_COVER_LAYER 11.6
#define VEHICLE_DECK_COVER_LIGHTEN 0.12

// A frame whose top people may stand on even without a roof (an open-top
// upper deck).
/obj/structure/vehicleparts/frame/var/upper_deck = FALSE
// A roof opening over a seat that is not a tank hatch (a car's sunroof).
/obj/structure/vehicleparts/frame/var/sunroof = FALSE
// Every upper deck of this vehicle has sides and a roof (a covered double-decker bus).
/obj/structure/vehicleparts/axis/var/covered_deck = FALSE
// The covered deck's roof as drawn for people outside the vehicle, and the roof picture it copies.
/obj/structure/vehicleparts/frame/var/tmp/image/deck_cover = null
/obj/structure/vehicleparts/frame/var/tmp/image/deck_cover_of = null

/mob/living/human/var/tmp/vehicle_deck_busy = FALSE
/mob/living/human/var/tmp/vehicle_deck_old_layer = null

// A climb in progress is never saved: a restored character can climb again.
/mob/living/human/persistence_runtime_var(key)
	return key == "vehicle_deck_busy" || key == "turned_out_seat" || key == "turned_out_old_layer" || ..()

// Deck surfaces: what a rider can stand on top of. Either a vehicle frame
// (modular vehicles) or a tile of a roofed train car (train_platforms.dm),
// which is the segment on the rail tile or the deck part either side of it.
// A rider's vehicle_deck is the surface on their own tile; nothing else about
// the vehicle is kept, so a deck needs no saved references.

// The train segment a deck surface belongs to, or null.
/// Returns the train deck segment for atom D, or null.
/proc/train_deck_segment(atom/D)
	if (istype(D, /obj/structure/trains/platform))
		return D
	if (istype(D, /obj/structure/train_part/deck))
		var/obj/structure/train_part/deck/P = D
		return P.segment
	return null

// TRUE when someone may stand on top of D.
/// Returns TRUE when deck D is a vehicle or train roof that can be walked on.
/proc/vehicle_deck_walkable(atom/D)
	if (!D || QDELETED(D) || !isturf(D.loc))
		return FALSE
	if (istype(D, /obj/structure/vehicleparts/frame))
		var/obj/structure/vehicleparts/frame/F = D
		return F.axis && (F.upper_deck || !F.noroof)
	var/obj/structure/trains/platform/S = train_deck_segment(D)
	return S && S.roofed()

// The deck surface on T, or null.
/// Returns the walkable vehicle deck at turf T, or null.
/proc/vehicle_deck_at(turf/T)
	if (!T)
		return null
	for (var/obj/O in T) // any storey: a deck piece on any storey of the tile
		if (O.loc == T && vehicle_deck_walkable(O))
			return O
	return null

// What D belongs to, so riders on the same vehicle can be told apart from
// riders on another: a frame's axis, or a train car's id.
/// Returns the vehicle that deck D belongs to.
/proc/vehicle_deck_vehicle(atom/D)
	if (istype(D, /obj/structure/vehicleparts/frame))
		var/obj/structure/vehicleparts/frame/F = D
		return F.axis
	var/obj/structure/trains/platform/S = train_deck_segment(D)
	return S ? S.car_id : null

// The vehicle M is riding on top of (frame axis or train car id), or null.
/// Returns the vehicle whose roof mob M stands on, or null.
/proc/vehicle_deck_group(mob/M)
	if (!los_on_vehicle_deck(M))
		return null
	return vehicle_deck_vehicle(M.vehicle_deck)

// TRUE when riders A and B can reach each other on top: the same vehicle, or
// two coupled train cars with the riders next to each other.
/// Returns TRUE when mobs A and B stand on the roof of the same vehicle.
/proc/vehicle_deck_same_roof(mob/A, mob/B)
	var/a = vehicle_deck_group(A)
	var/b = vehicle_deck_group(B)
	if (!a || !b)
		return FALSE
	if (a == b)
		return TRUE
	return istext(a) && istext(b) && get_dist(A, B) <= 1

// TRUE when M stands inside the vehicle D is part of (under its roof).
/// Returns TRUE when mob M is inside the vehicle that owns deck D.
/proc/vehicle_deck_inside(mob/M, atom/D)
	var/owner = vehicle_deck_vehicle(D)
	if (!owner || !isturf(M.loc))
		return FALSE
	for (var/obj/O in M.loc) // any storey: a vehicle's frame and a train's deck take the whole tile
		if ((istype(O, /obj/structure/vehicleparts/frame) || train_deck_segment(O)) && vehicle_deck_vehicle(O) == owner)
			return TRUE
	return FALSE

/// Returns TRUE when deck surface D is part of a covered upper deck.
/proc/vehicle_deck_covered(atom/D)
	var/obj/structure/vehicleparts/frame/F = D
	return istype(F) && F.upper_deck && F.axis && F.axis.covered_deck

/// Returns the covered deck's roof picture for this frame, drawn over its riders, or null.
/obj/structure/vehicleparts/frame/proc/deck_cover_image()
	if (!roof || noroof || !vehicle_deck_covered(src))
		return null
	if (!deck_cover || deck_cover_of != roof)
		deck_cover_of = roof
		var/list/look = body_look()
		deck_cover = look ? vehicle_body_cover(look, dir, override_color || axis.color) : null
		if (deck_cover)
			deck_cover.loc = src
			deck_cover.layer = VEHICLE_DECK_COVER_LAYER
			deck_cover.pixel_z = VEHICLE_DECK_PIXEL_Y // up the screen, in a turned view too
			return deck_cover
		deck_cover = image(roof)
		deck_cover.appearance = roof.appearance
		deck_cover.loc = src
		deck_cover.layer = VEHICLE_DECK_COVER_LAYER
		deck_cover.pixel_z = roof.pixel_z + VEHICLE_DECK_PIXEL_Y
		// The upper deck's own sides: the walls, windows and windscreen of the
		// deck below, again at its height, so it reads as a second storey.
		// Nearer the sun than the deck below, and no doors up here.
		if (istext(roof.color))
			deck_cover.color = BlendRGB(roof.color, "#ffffff", VEHICLE_DECK_COVER_LIGHTEN)
		for (var/image/wall as anything in overlays)
			if (copytext("[wall.icon_state]", 1, 3) != "c_")
				continue
			var/image/up = image(wall.icon, null, findtext(wall.icon_state, "door") ? "c_window" : wall.icon_state, FLOAT_LAYER, wall.dir)
			up.color = istext(wall.color) ? BlendRGB(wall.color, "#ffffff", VEHICLE_DECK_COVER_LIGHTEN) : wall.color
			up.appearance_flags |= RESET_COLOR
			deck_cover.overlays += up
	return deck_cover

// The vehicle M is riding on top of, or null.
/// Returns the vehicle axis whose roof mob M stands on, or null.
/proc/vehicle_deck_axis(mob/M)
	if (!los_on_vehicle_deck(M))
		return null
	var/obj/structure/vehicleparts/frame/F = M.vehicle_deck
	return istype(F) ? F.axis : null

// TRUE when F opens through its roof over a seat (a tank hatch or a sunroof),
// or has a bus's stairs up to its upper deck.
/// Returns TRUE when frame F has a hatch or stairs onto its roof.
/proc/vehicle_deck_hatch(obj/structure/vehicleparts/frame/F)
	if (!istype(F) || !F.axis)
		return FALSE
	if (storey_locate(/obj/structure/vehicle_stairs, F.loc, F))
		return TRUE
	if (!(storey_locate(/obj/structure/bed/chair, F.loc, F)))
		return FALSE
	return F.sunroof || istype(F.axis, /obj/structure/vehicleparts/axis/heavy)

/// Returns the vertical pixel offset for this human standing on a vehicle roof.
/mob/living/human/proc/vehicle_deck_pose_y()
	return initial(pixel_y) + VEHICLE_DECK_PIXEL_Y

/// Returns how many pixels over the ground a tilted view shows the feet of somebody on top of D.
/proc/vehicle_deck_height(atom/D)
	return VEHICLE_DECK_PIXEL_Y + tilt_deck_over(D)

/mob/living/human/rest_pixel_y()
	return los_on_vehicle_deck(src) ? vehicle_deck_pose_y() : ..()

// Null when the human can get up onto F now, otherwise why not.
// from_inside: through a hatch over their seat.
/// Returns text explaining why this human cannot climb onto roof F, or null if they can.
/mob/living/human/proc/vehicle_deck_refusal(obj/structure/vehicleparts/frame/F, from_inside = FALSE)
	if (!vehicle_deck_walkable(F))
		return "There is no roof there to stand on."
	if (vehicle_deck)
		return "You are already on top of a vehicle."
	if (climbed_tree)
		return "Climb down from the tree first."
	if (!isturf(loc) || F.z != z)
		return "You can't reach the roof from here."
	if (from_inside)
		if (F.loc != loc || !vehicle_deck_hatch(F))
			return "There is no hatch over you."
	else
		if (vehicle_deck_covered(F))
			return "The upper deck is closed in. Go up the stairs inside."
		if (get_dist(src, F) != 1)
			return "You need to stand next to \the [F]."
		if (vehicle_deck_inside(src, F))
			return "You are inside it. Climb out through a hatch, or get out first."
	if (stat || lying || resting || prone || weakened || stunned || paralysis || restrained())
		return "You can't climb right now."
	if (!from_inside && buckled)
		return "You can't climb right now."
	if (l_hand && r_hand)
		return "You need a free hand to climb."
	if (grabbed_by && grabbed_by.len)
		return "You can't climb while someone holds you."
	return null

/// Has this human climb onto vehicle roof F. Returns FALSE if refused.
/mob/living/human/proc/climb_onto_vehicle(obj/structure/vehicleparts/frame/F, from_inside = FALSE)
	if (!F || vehicle_deck_busy || !may_do_after)
		return FALSE
	var/why = vehicle_deck_refusal(F, from_inside)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	vehicle_deck_busy = TRUE
	visible_message(SPAN_NOTICE("[src] starts climbing onto \the [F]."), SPAN_NOTICE("You start climbing [from_inside ? ((storey_locate(/obj/structure/vehicle_stairs, F.loc, F)) ? "the stairs" : "out through the hatch") : "onto the roof"]..."))
	var/climb_time = from_inside ? VEHICLE_DECK_DOWN_TIME : VEHICLE_DECK_CLIMB_TIME
	var/datum/storey_climb/by_hand/climb = hand_climb(get_dir(src, F), TRUE, climb_time, vehicle_deck_height(F), HAND_CLIMB_SHOWN)
	if (climb)
		vehicle_deck_layer_up() // or the vehicle would be drawn over them as they go up its side
	var/done = do_after(src, climb_time, F)
	vehicle_deck_busy = FALSE
	why = done ? vehicle_deck_refusal(F, from_inside) : null
	if (!done || why)
		if (why)
			to_chat(src, SPAN_WARNING(why))
		hand_climb_back(climb)
		vehicle_deck_layer_down(climb)
		return FALSE
	return board_vehicle_deck(F, climb)

// Puts the human on top of F at once.
/// Places this human on vehicle roof F, drawn as climb goes on if they climbed there. Returns FALSE if F is not walkable.
/mob/living/human/proc/board_vehicle_deck(obj/structure/vehicleparts/frame/F, datum/storey_climb/by_hand/climb = null)
	if (!vehicle_deck_walkable(F))
		return FALSE
	if (buckled)
		buckled.unbuckle_mob()
	stop_pulling()
	if (pulledby)
		pulledby.stop_pulling()
	if (loc != F.loc)
		forceMove(F.loc)
	step_x = 0
	step_y = 0
	if (loc != F.loc)
		return FALSE
	// Rolling, the roof is drawn at the vehicle's offset (craft/vehicle_offset.dm).
	vehicle_offset_square_on_deck(src)
	vehicle_deck = F
	vehicle_deck_layer_up()
	if (climb)
		pixel_y = vehicle_deck_pose_y()
		hand_climb_on(climb)
	else
		animate(src, pixel_y = vehicle_deck_pose_y(), time = 3)
	var/obj/structure/vehicleparts/frame/upper = F
	if (vehicle_deck_covered(upper))
		visible_message(SPAN_NOTICE("[src] goes up to the upper deck."), SPAN_NOTICE("You are on the covered upper deck. You can see out over walls from up here. Go back down the stairs to leave."))
	else if (istype(upper) && upper.upper_deck)
		visible_message(SPAN_NOTICE("[src] goes up to the upper deck."), SPAN_NOTICE("You are on the upper deck. You can see over walls from up here. Walk off the edge to jump down, or use Climb Down."))
	else
		visible_message(SPAN_NOTICE("[src] climbs up onto \the [F]."), SPAN_NOTICE("You are on top of \the [F]. You can see over walls from up here. Walk off the edge to jump down, or use Climb Down."))
	vehicle_deck_refresh_sight()
	return TRUE

/// Draws this human over the vehicle they are on top of or go up the side of.
/mob/living/human/proc/vehicle_deck_layer_up()
	if (isnull(vehicle_deck_old_layer))
		vehicle_deck_old_layer = creature_depth_true_layer(src)
	draw_at_layer(VEHICLE_DECK_LAYER)

/// Draws this human on the layer they had before, now that they are off the vehicle, or once they are done if they are still climbing.
/mob/living/human/proc/vehicle_deck_layer_down(climbing = null)
	if (vehicle_deck || vehicle_deck_busy)
		return // on top again by now, or on the way there
	if (climbing && storey_climb_now())
		addtimer(CALLBACK(src, PROC_REF(vehicle_deck_layer_down)), storey_climb_left() + world.tick_lag)
		return
	if (creature_depth_true_layer(src) == VEHICLE_DECK_LAYER)
		draw_at_layer(isnull(vehicle_deck_old_layer) ? initial(layer) : vehicle_deck_old_layer)
	vehicle_deck_old_layer = null

// Leaves the deck for dest (or stays on this tile when dest is null).
// how: "climb" (careful), "jump" (walked off the edge) or "fall".
/// Takes this human off the vehicle roof, to dest if given, drawn as climb goes on if they climb down.
/mob/living/human/proc/leave_vehicle_deck(turf/dest, how = "climb", datum/storey_climb/by_hand/climb = null)
	if (!vehicle_deck)
		return
	vehicle_deck = null
	animate(src)
	pixel_y = initial(pixel_y)
	if (dest && dest != loc)
		forceMove(dest)
		step_x = 0
		step_y = 0
	if (climb)
		hand_climb_on(climb)
	vehicle_deck_layer_down(climb)
	if (how == "jump" || how == "fall")
		canopy_fall_impact(get_turf(src), storey_of_own(src), src)
	switch (how)
		if ("jump")
			visible_message(SPAN_WARNING("[src] jumps down from the vehicle."), SPAN_WARNING("You jump down and hit the ground hard."))
			adjustBruteLoss(rand(1, 4))
			Weaken(1)
		if ("fall")
			visible_message(SPAN_DANGER("[src] falls off the vehicle!"), SPAN_DANGER("You fall off the vehicle!"))
			adjustBruteLoss(rand(3, 8))
			Weaken(2)
		else
			visible_message(SPAN_NOTICE("[src] climbs down."), SPAN_NOTICE("You climb down."))
	vehicle_deck_refresh_sight()

/// Refreshes this human's line of sight after moving on a vehicle roof.
/mob/living/human/proc/vehicle_deck_refresh_sight()
	if (looking)
		look_into_distance(src, FALSE)
	if (client && CIV13_GEOMETRIC_LOS_CORE)
		client.los_dirty = TRUE
		client.reconcile_geometric_los()

// TRUE when a person can land on T from a vehicle's top.
/// Returns TRUE when turf T is clear to land on from a vehicle roof.
/proc/vehicle_deck_landing_clear(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/AM in T) // any storey: vehicle_ground_leaves() checks the storey
		if (AM.density && !ismob(AM) && !vehicle_ground_leaves(AM, T))
			return FALSE
	return TRUE

// A movement key while on top: walk across the deck, or jump off the edge.
/// Moves this human one step in direct while on a vehicle roof.
/mob/living/human/proc/vehicle_deck_step(direct)
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	dir = direct
	if (!dest)
		return FALSE
	var/obj/structure/vehicleparts/frame/next = vehicle_deck_at(dest)
	if (next)
		forceMove(dest)
		step_x = 0
		step_y = 0
		vehicle_offset_square_on_deck(src)
		vehicle_deck = next
		pixel_y = vehicle_deck_pose_y()
		vehicle_deck_refresh_sight()
		return TRUE
	if (vehicle_deck_covered(vehicle_deck))
		to_chat(src, SPAN_WARNING("The upper deck's sides are closed. Go down the stairs."))
		return FALSE
	if (!vehicle_deck_landing_clear(dest))
		to_chat(src, SPAN_WARNING("You can't jump down there."))
		return FALSE
	leave_vehicle_deck(dest, "jump")
	return TRUE

// Climb Down from the top: back through the hatch under you, otherwise over
// the side onto the nearest clear ground.
/// Starts this human climbing down from a vehicle roof. Returns FALSE if they cannot.
/mob/living/human/proc/start_vehicle_deck_down()
	if (!vehicle_deck || vehicle_deck_busy || !may_do_after)
		return FALSE
	var/obj/structure/vehicleparts/frame/F = vehicle_deck
	var/turf/dest = null
	if (vehicle_deck_hatch(F))
		dest = get_turf(F)
	else if (vehicle_deck_covered(F))
		to_chat(src, SPAN_WARNING("The upper deck is closed in. Go down the stairs."))
		return FALSE
	else
		for (var/d in list(dir, NORTH, SOUTH, EAST, WEST))
			var/turf/T = get_step(F.loc, d)
			if (T && !vehicle_deck_at(T) && vehicle_deck_landing_clear(T))
				dest = T
				break
	if (!dest)
		to_chat(src, SPAN_WARNING("There is no clear ground beside the vehicle to climb down to."))
		return FALSE
	vehicle_deck_busy = TRUE
	to_chat(src, SPAN_NOTICE("You start climbing down..."))
	var/datum/storey_climb/by_hand/climb = hand_climb(get_dir(F, dest), FALSE, VEHICLE_DECK_DOWN_TIME, vehicle_deck_height(F), HAND_CLIMB_SHOWN)
	var/done = do_after(src, VEHICLE_DECK_DOWN_TIME, F)
	vehicle_deck_busy = FALSE
	if (!done || vehicle_deck != F)
		hand_climb_back(climb)
		return FALSE
	if (dest != get_turf(F) && !vehicle_deck_landing_clear(dest))
		to_chat(src, SPAN_WARNING("Something is in the way now."))
		hand_climb_back(climb)
		return FALSE
	leave_vehicle_deck(dest == get_turf(F) ? null : dest, "climb", climb)
	return TRUE

// Once per Life tick while on top.
/// Checks this human is still on a valid vehicle roof, dropping them off if not.
/mob/living/human/proc/vehicle_deck_check()
	var/obj/structure/vehicleparts/frame/F = vehicle_deck
	if (!vehicle_deck_walkable(F) || F.loc != loc || !isturf(loc))
		// The roof went away under them, or they were moved off it.
		leave_vehicle_deck(null, (F && QDELETED(F)) || (F && F.loc == loc) ? "fall" : "climb")
		return
	// On a covered deck the sides hold someone who drops where they are.
	if (vehicle_deck_covered(F))
		if (buckled)
			leave_vehicle_deck(null)
			return
		if (pixel_y != vehicle_deck_pose_y())
			pixel_y = vehicle_deck_pose_y()
		draw_at_layer(VEHICLE_DECK_LAYER)
		return
	if (stat || paralysis || weakened || stunned || sleeping > 0 || buckled)
		var/turf/beside = null
		for (var/d in shuffle(list(NORTH, SOUTH, EAST, WEST)))
			var/turf/T = get_step(loc, d)
			if (T && !vehicle_deck_at(T) && vehicle_deck_landing_clear(T))
				beside = T
				break
		leave_vehicle_deck(beside, "fall")
		return
	if (pixel_y != vehicle_deck_pose_y())
		pixel_y = vehicle_deck_pose_y()
	draw_at_layer(VEHICLE_DECK_LAYER)

/mob/living/human/Life()
	. = ..()
	loft_check() // loft_storeys.dm
	if (turned_out_seat || !isnull(turned_out_old_layer))
		turn_out_check() // standing in a turret hatch (vehicle_turn_out.dm)
	if (vehicle_deck)
		vehicle_deck_check()
	else if (creature_depth_true_layer(src) == VEHICLE_DECK_LAYER && !vehicle_deck_busy && !storey_climb_now())
		// Off the roof (a save loaded without the deck): back to the ground.
		vehicle_deck_layer_down()
		pixel_y = initial(pixel_y)

// Thrown off the top towards throw_dir: past the vehicle's edge onto clear
// ground, else onto any clear tile beside it, else down onto the frame's own
// tile. why: what the rider is told.
/// Throws this human off a vehicle roof in throw_dir for the given reason.
/mob/living/human/proc/vehicle_deck_thrown(throw_dir, why)
	if (!vehicle_deck)
		return
	var/turf/dest = null
	if (throw_dir)
		var/turf/T = loc
		for (var/i = 1 to VEHICLE_DECK_THROW_RANGE)
			T = get_step(T, throw_dir)
			if (!T)
				break
			if (vehicle_deck_at(T))
				continue
			if (vehicle_deck_landing_clear(T))
				dest = T
			break
	if (!dest)
		for (var/d in shuffle(list(NORTH, SOUTH, EAST, WEST)))
			var/turf/T = get_step(loc, d)
			if (T && !vehicle_deck_at(T) && vehicle_deck_landing_clear(T))
				dest = T
				break
	if (why)
		to_chat(src, SPAN_DANGER(why))
	leave_vehicle_deck(dest, "fall")

// Everyone riding on top of this vehicle.
/// Returns the list of humans riding on this vehicle's decks.
/obj/structure/vehicleparts/axis/proc/deck_riders()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc))
			continue
		for (var/mob/living/human/H in F.loc) // any storey: only those riding on this frame's roof
			if (H.vehicle_deck == F)
				. += H

// A crash, a stall or a hard turn at speed: each rider on top is thrown off
// with chance percent.
/// Randomly throws deck riders off in throw_dir with the given chance percent, giving why.
/obj/structure/vehicleparts/axis/proc/deck_jolt(chance, throw_dir, why)
	if (chance <= 0)
		return
	for (var/mob/living/human/H in deck_riders())
		if (!vehicle_deck_covered(H.vehicle_deck) && prob(chance))
			H.vehicle_deck_thrown(throw_dir, why)

// After a step or a turn: a roof overhead sweeps riders off the top,
// backwards (back_dir) when driving under it.
/// Knocks off deck riders who are under a roof as the vehicle moves toward back_dir.
/obj/structure/vehicleparts/axis/proc/deck_clearance(back_dir)
	for (var/mob/living/human/H in deck_riders())
		if (vehicle_deck_covered(H.vehicle_deck))
			continue
		// A roof, or a building's upper storey over the road (vehicle_ground.dm).
		var/atom/R = (locate(/obj/roof) in H.loc) || vehicle_overhead_storey(H.loc, H)
		if (R)
			H.vehicle_deck_thrown(back_dir, "You hit \the [R] overhead and are knocked off!")
	// Crew turned out of a turret hatch duck in under it (vehicle_turn_out.dm).
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc))
			continue
		var/roofed = !!(locate(/obj/roof) in F.loc)
		for (var/mob/living/human/H in F.loc) // any storey: vehicle_ground_leaves() checks the storey
			if (H.turned_out() && !vehicle_ground_leaves(H, F.loc, src) && (roofed || vehicle_overhead_storey(F.loc, H)))
				H.turn_in(SPAN_WARNING("You duck back in under the roof!"))

// ---- Train car roofs (train_platforms.dm) ----

// TRUE when this car has a roof to ride on: coaches, sleepers, dining,
// storage and armored cars. Flatbeds and gun cars are open decks.
/// Returns TRUE when this train platform has a roof over its riders.
/obj/structure/trains/platform/proc/roofed()
	if (wrecked || !isturf(loc))
		return FALSE
	var/list/L = layout()
	// A locomotive has a roof over its cab only (train_locomotives.dm); a
	// tram over every section people ride in (train_electric.dm).
	if (L && L["body"] && seg_index != L["cab"] && seg_index != L["cab2"] && segment_layout()["solid"])
		return FALSE
	return L && L["roof"]

// The roof pictures of this segment's three tiles, drawn over the car for
// everyone but those riding inside it (process_train_roofs). Made only when
// the art for this car and position exists.
/// Builds the roof images for this platform.
/obj/structure/trains/platform/proc/make_roof_images()
	roof_images = null
	if (!roofed())
		return
	var/list/L = layout()
	var/list/segs = L["segments"]
	var/row = seg_index <= 1 ? "f" : (seg_index >= segs.len ? "b" : "m")
	if (L["body"])
		// The rear cab's roof faces the other way; a section between the cabs has its own.
		row = (L["cab2"] && seg_index == L["cab2"]) ? "b" : (seg_index == L["cab"] ? "" : "m")
	var/list/states = train_roof_states()
	var/list/made = list()
	for (var/i in 1 to 3)
		var/state = "roof_[L["roof"]]_[row][copytext("lcr", i, i + 1)]"
		if (!(state in states))
			return
		made += state
	roof_images = list()
	for (var/i in 1 to 3)
		var/image/R = image(icon, null, made[i], 8, dir)
		roof_images += R
	// Centre on the segment; the sides on their deck parts once placed.
	var/image/C = roof_images[2]
	C.loc = src
	train_roof_segments |= src

// Segments with roof pictures, for process_train_roofs.
var/global/list/train_roof_segments = list()

/// Returns the cached icon states of the train platform icon.
/proc/train_roof_states()
	var/static/list/states = null
	if (!states)
		states = icon_states('icons/obj/vehicles/train_platforms.dmi')
	return states

// Hangs the side roof pictures on the deck parts made for them.
/// Attaches the roof images to the platform's deck parts.
/obj/structure/trains/platform/proc/hang_roof_images()
	if (!roof_images)
		return
	for (var/obj/structure/train_part/deck/D in deck_parts)
		var/image/R = roof_images[D.side + 2]
		R.loc = D

// After a car moves: anyone riding on top under a roof is knocked off,
// backwards along the track.
/// Returns whether train deck passengers in cargo clear a roof when moving in back_dir.
/proc/train_deck_clearance(list/cargo, back_dir)
	for (var/mob/living/human/H in cargo)
		if (!H.vehicle_deck || !train_deck_segment(H.vehicle_deck))
			continue
		var/atom/R = (locate(/obj/roof) in H.loc) || vehicle_overhead_storey(H.loc, H)
		if (R)
			H.vehicle_deck_thrown(back_dir, "You hit \the [R] overhead and are knocked off!")
		else
			// A live overhead line (train_electric.dm).
			train_catenary_strike(H, back_dir)

/mob/living/human/var/tmp/list/train_roofs_shown = null

// Shows train car roofs to this person, except the car they ride inside.
/// Shows or hides train roofs for this human depending on where they stand.
/mob/living/human/proc/process_train_roofs()
	if (!client)
		train_roofs_shown = null
		return
	var/list/want = list()
	var/inside = null
	if (!vehicle_deck && isturf(loc))
		for (var/obj/O in loc) // any storey: the vehicle frame carries its whole tile
			inside = train_roof_car_id(O)
			if (inside)
				break
	var/reach = 12
	for (var/obj/structure/trains/S in train_roof_segments)
		if (QDELETED(S) || !S.roof_images)
			train_roof_segments -= S
			continue
		if (S.z != z || S.car_id == inside || get_dist(S, src) > reach)
			continue
		want += S.roof_images
	var/list/had = train_roofs_shown || list()
	if (had.len)
		client.images -= (had - want)
	if (want.len)
		client.images |= want
	train_roofs_shown = want.len ? want : null

// Grab intent and a free hand on a vehicle from outside: climb onto its roof.
/// Has this human climb onto vehicle A with grab intent. Returns TRUE if they started.
/mob/living/human/proc/grab_climb_vehicle(atom/A)
	if (a_intent != I_GRAB || get_active_hand() || vehicle_deck)
		return FALSE
	var/atom/F = null
	if (vehicle_deck_walkable(A))
		F = A
	else if (isturf(A) || istype(A, /obj/structure/vehicleparts/frame) || istype(A, /obj/structure/train_part/deck) || istype(A, /obj/structure/trains/platform))
		// A roofless frame or a car's floor: the roof on that tile, if any.
		F = vehicle_deck_at(get_turf(A))
	if (!F || get_dist(src, F) != 1 || vehicle_deck_inside(src, F))
		return FALSE
	climb_onto_vehicle(F)
	return TRUE

/obj/structure/vehicleparts/frame/verb/climb_onto_roof_verb()
	set name = "Climb Onto Roof"
	set category = null
	set src in view(1)
	if (!ishuman(usr))
		return
	var/mob/living/human/H = usr
	H.climb_onto_vehicle(src)

/obj/structure/train_part/deck/verb/climb_onto_car_roof_verb()
	set name = "Climb Onto Roof"
	set category = null
	set src in view(1)
	if (ishuman(usr))
		var/mob/living/human/H = usr
		H.climb_onto_vehicle(src)

/obj/structure/trains/platform/verb/climb_onto_car_roof_verb()
	set name = "Climb Onto Roof"
	set category = null
	set src in view(1)
	if (ishuman(usr))
		var/mob/living/human/H = usr
		H.climb_onto_vehicle(src)

/// Verb that climbs out through the hatch or sunroof onto the vehicle roof.
/mob/living/human/verb/climb_through_hatch_verb()
	set name = "Climb Through Hatch"
	set category = "IC"
	set desc = "Climb out through the hatch or sunroof over your seat onto the vehicle's roof."
	var/obj/structure/vehicleparts/frame/F = null
	for (var/obj/structure/vehicleparts/frame/candidate in loc)
		if (vehicle_deck_hatch(candidate))
			F = candidate
			break
	if (!F)
		to_chat(src, SPAN_WARNING("There is no hatch over you."))
		return
	climb_onto_vehicle(F, TRUE)

/obj/structure/vehicleparts/frame/examine(mob/user, distance = -1)
	. = ..()
	if (!user || get_dist(user, src) > 3)
		return
	for (var/mob/living/human/H in loc) // any storey: riders are matched by the deck they stand on
		if (H.vehicle_deck == src)
			to_chat(user, SPAN_NOTICE("[H] is standing on top of it."))

#undef VEHICLE_DECK_CLIMB_TIME
#undef VEHICLE_DECK_DOWN_TIME
#undef VEHICLE_DECK_THROW_RANGE
#undef VEHICLE_DECK_COVER_LAYER
#undef VEHICLE_DECK_COVER_LIGHTEN
