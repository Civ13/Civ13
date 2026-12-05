// ============================================================
// Doors, glass and body panels as parts (docs/vehicle-maintenance.md, part 2)
// ------------------------------------------------------------
// A land vehicle's plain walls, doors and glass come off and go back on by
// hand. Each kind of part is optional and gives something you can see:
//
// - a door gives cover, keeps weather out and carries the vehicle's lock: a
//   side with no door has no lock and no cover (opening_walls() in
//   vehicle_door_hold.dm finds only fitted doors);
// - glass stops light shots and weather and still lets you see out;
// - a body panel is a plain wall: cover and weather, no view.
//
// Taking one off: a wrench on the frame, from inside the vehicle when it is
// locked. The part comes away as an item that keeps the wall it was (its
// type and health) and what it held new, so it goes back exactly as it was.
// Armour and a model's own hull sections are not bolt-on parts.
//
// Putting one on: hold the part with a wrench in the other hand and use it
// on a frame with an open outer side (a side with no wall that does not face
// another frame of the same vehicle). A bare frame from a vehicle sheet gets
// its body this way.
// ============================================================

#define VEHICLE_BODY_WORK_TIME (4 SECONDS)

/obj/item/vehicle_body_part
	name = "car body panel"
	desc = "A pressed steel side panel for a car. Hold it with a wrench in your other hand and use it on an open side of a vehicle frame to bolt it on."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "car_panel"
	w_class = ITEM_SIZE_HUGE
	flammable = FALSE
	// The wall this part makes: type, opacity, density, armour, health, opens, is open, embrasure.
	var/list/wall = null
	// The health the wall had new, or null to take its health as new.
	var/full = null
	var/default_wall = "c_wall"

/obj/item/vehicle_body_part/door
	name = "car door"
	desc = "A steel car door on its hinges, with a lock. Fitted, it gives cover, keeps the weather out and locks with the vehicle's key. Hold it with a wrench in your other hand and use it on an open side of a vehicle frame."
	icon_state = "car_door"
	default_wall = "c_door"

/obj/item/vehicle_body_part/door/glazed
	name = "glazed car door"
	desc = "A car door with a window in it. Fitted, it locks with the vehicle's key and lets you see out. Hold it with a wrench in your other hand and use it on an open side of a vehicle frame."
	icon_state = "car_door_glazed"
	default_wall = "c_windoweddoor"

/obj/item/vehicle_body_part/glass
	name = "car window"
	desc = "A pane of car window glass in its rubber seal. Fitted, it stops light shots and weather and lets you see out. Hold it with a wrench in your other hand and use it on an open side of a vehicle frame."
	icon_state = "car_window"
	default_wall = "c_window"

/obj/item/vehicle_body_part/glass/windshield
	name = "windshield"
	desc = "A curved windshield in its rubber seal, for the front of a car. Hold it with a wrench in your other hand and use it on an open side of a vehicle frame."
	icon_state = "car_windshield"
	default_wall = "c_windshield"

/obj/item/vehicle_body_part/New()
	..()
	if (!wall)
		wall = vehicle_body_wall(default_wall)

/// Returns a new wall entry for the wall type type_name, from the vehicle wall table when it lists it.
/proc/vehicle_body_wall(type_name)
	var/list/data = VEHICLE_CONSTANTS.VEHICLE_WALLS[type_name]
	if (data)
		return list(type_name, data["opacity"], data["density"], data["armor"], data["max_health"], data["can_open"], FALSE, FALSE)
	switch (type_name)
		if ("c_windoweddoor")
			return list("c_windoweddoor", FALSE, TRUE, 10, 25, TRUE, FALSE, FALSE)
	return list(type_name, TRUE, TRUE, 20, 50, FALSE, FALSE, FALSE)

/// Returns the item type a wall comes off as, or null when it is not a bolt-on part.
/proc/vehicle_body_part_type(list/wall)
	if (!wall || wall.len < 6 || !wall[1] || wall[5] <= 0)
		return null
	var/name = wall[1]
	if (findtext(name, "armored") || findtext(name, "sub_") || findtext(name, "boat_") || findtext(name, "_frame"))
		return null
	if (!findtext(name, "c_", 1, 3))
		return null
	if (wall[6])
		return vehicle_wall_glass(list(name, FALSE, TRUE, 0, 1, FALSE, FALSE)) ? /obj/item/vehicle_body_part/door/glazed : /obj/item/vehicle_body_part/door
	if (findtext(name, "windshield"))
		return /obj/item/vehicle_body_part/glass/windshield
	if (vehicle_wall_glass(wall))
		return /obj/item/vehicle_body_part/glass
	return /obj/item/vehicle_body_part

/// Returns the world direction the side faces.
/obj/structure/vehicleparts/frame/proc/side_dir(side)
	for (var/d in cardinal)
		if (side_toward(d) == side)
			return d
	return null

/// Returns TRUE when the side has no other frame of this vehicle beyond it.
/obj/structure/vehicleparts/frame/proc/outer_side(side)
	var/d = side_dir(side)
	if (!d)
		return FALSE
	var/turf/T = get_step(src, d)
	if (!T)
		return TRUE
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F != src && (F.axis ? F.axis == axis : !axis))
			return FALSE
	return TRUE

/// Returns the outer sides with no wall, where a body part can go.
/obj/structure/vehicleparts/frame/proc/open_body_sides()
	. = list()
	for (var/side in list("front", "back", "left", "right"))
		var/list/wall = wall_list(side)
		if (wall && (!wall[1] || wall[1] == "") && !(breached_walls && breached_walls[side]) && outer_side(side))
			. += side

/// Returns the sides whose wall comes off as a body part.
/obj/structure/vehicleparts/frame/proc/removable_body_sides()
	. = list()
	for (var/side in list("front", "back", "left", "right"))
		if (vehicle_body_part_type(wall_list(side)))
			. += side
		// Armour plates a player bolted on (vehicle_conversions.dm).
		else if (plated && (side in plated))
			var/list/wall = wall_list(side)
			if (wall && wall[1] && wall[5] > 0)
				. += side

/// Bolts part P onto side. Returns TRUE when it was fitted.
/obj/structure/vehicleparts/frame/proc/fit_body_part(obj/item/vehicle_body_part/P, side)
	if (!P || !(side in open_body_sides()))
		return FALSE
	if (istype(P, /obj/item/vehicle_body_part/armour_plate))
		if (!armour_allowed())
			return FALSE
		LAZYDISTINCTADD(plated, side)
	var/list/wall = P.wall.Copy()
	while (wall.len < 8)
		wall += FALSE
	wall[7] = FALSE
	if (isnum(P.full) && P.full > 0)
		LAZYINITLIST(wall_full)
		wall_full[wall[1]] = max(isnum(wall_full[wall[1]]) ? wall_full[wall[1]] : 0, P.full)
	set_wall_list(side, wall)
	update_icon()
	return TRUE

/// Takes the part on side off and returns it as an item on loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_body_part(side, atom/loc_to)
	var/list/wall = wall_list(side)
	var/part_type = vehicle_body_part_type(wall)
	if (plated && (side in plated))
		part_type = wall && wall[1] && wall[5] > 0 ? /obj/item/vehicle_body_part/armour_plate : null
		LAZYREMOVE(plated, side)
	if (!part_type)
		return null
	var/obj/item/vehicle_body_part/P = new part_type(loc_to)
	P.wall = wall.Copy()
	P.wall[7] = FALSE
	P.full = wall_full_health(side)
	if (door_hold && door_hold.loc)
		qdel(door_hold)
	set_wall_list(side, list("", FALSE, FALSE, 0, 0, FALSE, FALSE, FALSE))
	update_icon()
	return P

/// Fits or removes doors, glass and panels by hand. Returns TRUE when it handled the item.
/obj/structure/vehicleparts/frame/proc/body_parts_attackby(obj/item/I, mob/living/human/H)
	if (istype(I, /obj/item/vehicle_body_part))
		var/obj/item/W = H.get_inactive_hand()
		if (!W || !is_tool(W, TOOL_WRENCH))
			to_chat(H, SPAN_WARNING("Hold a wrench in your other hand to bolt \the [I] on."))
			return TRUE
		if (istype(I, /obj/item/vehicle_body_part/armour_plate) && !armour_allowed())
			to_chat(H, SPAN_WARNING("Armour plates go on a heavy vehicle. Change it onto a heavy axis first."))
			return TRUE
		var/list/sides = open_body_sides()
		if (!sides.len)
			to_chat(H, SPAN_WARNING("\The [src] has no open outer side for \the [I]."))
			return TRUE
		var/side = pick_side(H, sides, "fit \the [I] to")
		if (side)
			fit_body_by(I, side, H)
		return TRUE
	if (!is_tool(I, TOOL_WRENCH) || !axis)
		return FALSE
	var/list/sides = removable_body_sides()
	if (!sides.len)
		return FALSE
	if (has_door_lock() && !door_unlocked && !door_inside(H))
		to_chat(H, SPAN_WARNING("\The [src] is locked. Its doors and panels unbolt only from inside."))
		return TRUE
	var/side = pick_side(H, sides, "unbolt")
	if (side)
		unbolt_body_by(side, H)
	return TRUE

// Shared by the hand and the Inspect vehicle window (vehicle_inspection.dm).
/// H bolts body part I onto side. Returns TRUE when it went on.
/obj/structure/vehicleparts/frame/proc/fit_body_by(obj/item/vehicle_body_part/I, side, mob/living/human/H)
	H.visible_message(SPAN_NOTICE("[H] starts bolting \the [I] onto \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_BODY_WORK_TIME, "mechanic"), src) || QDELETED(I) || I.loc != H || !(side in open_body_sides()))
		return FALSE
	if (!fit_body_part(I, side))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] bolts \the [I] onto the [side] of \the [src]."))
	qdel(I)
	return TRUE

/// H unbolts the part on side and takes it. Returns the part, or null.
/obj/structure/vehicleparts/frame/proc/unbolt_body_by(side, mob/living/human/H)
	H.visible_message(SPAN_NOTICE("[H] starts unbolting the [side] of \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_BODY_WORK_TIME, "mechanic"), src) || !(side in removable_body_sides()))
		return null
	var/obj/item/vehicle_body_part/P = remove_body_part(side, get_turf(H))
	if (P)
		H.visible_message(SPAN_NOTICE("[H] takes \the [P] off \the [src]."))
		H.put_in_hands(P)
	return P

#undef VEHICLE_BODY_WORK_TIME
