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
	// Optional car body skin (e.g. "piccolino", "falcon") and factory wall state/side/overlay when unbolted from a premade car.
	var/skin = null
	var/source_wall = null
	var/source_side = null
	var/source_overlay = null
	var/source_frame_type = null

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

/obj/item/vehicle_body_part/examine(mob/user, distance = -1)
	. = ..()
	if (wall && wall.len >= 5)
		var/max_hp = max(isnum(full) ? full : 0, wall[5])
		var/pct = max_hp > 0 ? round(100 * wall[5] / max_hp) : 100
		if (skin)
			to_chat(user, SPAN_NOTICE("Finished in [vehicle_skin_label(skin)] body styling."))
		if (pct < 100)
			to_chat(user, SPAN_WARNING("Condition: [pct]%. Repair with [vehicle_wall_glass(wall) ? "glass" : "steel and a welding tool"]."))

/obj/item/vehicle_body_part/attackby(obj/item/I, mob/living/human/H)
	if (istype(H) && mend_part(I, H))
		return TRUE
	return ..()

/// Repairs a damaged carried/loose body part up to its full health. Returns TRUE when handled.
/obj/item/vehicle_body_part/proc/mend_part(obj/item/I, mob/living/human/H)
	if (!wall || wall.len < 5)
		return FALSE
	var/max_hp = max(isnum(full) ? full : 0, wall[5])
	if (wall[5] >= max_hp)
		return FALSE
	var/glass = vehicle_wall_glass(wall)
	if (glass)
		if (!istype(I, /obj/item/stack/material/glass))
			return FALSE
	else
		if (!istype(I, /obj/item/stack/material/steel))
			return FALSE
		var/obj/item/W = H.get_inactive_hand()
		if (!W || !is_tool(W, TOOL_WELDER))
			to_chat(H, SPAN_WARNING("Hold a welding tool in your other hand to weld the steel onto \the [src]."))
			return TRUE
	var/obj/item/stack/material/S = I
	H.visible_message(SPAN_NOTICE("[H] starts repairing \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_BODY_WORK_TIME, "mechanic"), src) || QDELETED(src) || QDELETED(S) || QDELETED(H))
		return TRUE
	if (wall[5] >= max_hp)
		return TRUE
	if (!glass)
		var/obj/item/W_after = H.get_inactive_hand()
		if (!W_after || !is_tool(W_after, TOOL_WELDER))
			return TRUE
	if (!S.use(1))
		return TRUE
	wall[5] = min(max_hp, wall[5] + 30)
	H.visible_message(SPAN_NOTICE("[H] repairs \the [src]."))
	return TRUE

/// Returns the car body skin id for frame F, or null for plain modular frames.
/proc/vehicle_frame_skin(obj/structure/vehicleparts/frame/F)
	if (!istype(F))
		return null
	if (F.axis && F.axis.body_make)
		return F.axis.body_make
	var/list/path = splittext("[F.type]", "/")
	var/at = path.Find("car")
	var/make = (at && at < path.len) ? path[at + 1] : null
	switch (make)
		if ("van")
			return "volle"
		if ("umek")
			return "erstenklasse"
		if ("type94")
			return "isuzu"
		if ("type95")
			return "kurogane"
		if ("bus", "piccolino", "quattroporte", "falcon", "wyoming", "toyota", "shinobu", "kazoku")
			return make
	return null

/// Returns the human-readable skin label for a car body skin id.
/proc/vehicle_skin_label(skin)
	switch (skin)
		if ("piccolino")
			return "Piccolino"
		if ("quattroporte")
			return "Quattroporte"
		if ("erstenklasse")
			return "Erstenklasse"
		if ("falcon")
			return "Falcon"
		if ("wyoming")
			return "Wyoming"
		if ("toyota")
			return "Toyota"
		if ("shinobu")
			return "Shinobu"
		if ("kazoku")
			return "Kazoku"
		if ("volle")
			return "Volle"
		if ("bus")
			return "Bus"
		if ("isuzu")
			return "Isuzu"
		if ("kurogane")
			return "Kurogane"
	return skin ? capitalize(skin) : null

/// Returns a new wall entry for the wall type type_name, from the vehicle wall table when it lists it.
/proc/vehicle_body_wall(type_name)
	var/list/data = VEHICLE_CONSTANTS.VEHICLE_WALLS[type_name]
	if (data)
		return list(type_name, data["opacity"], data["density"], data["armor"], data["max_health"], data["can_open"], FALSE, FALSE)
	switch (type_name)
		if ("c_windoweddoor")
			return list("c_windoweddoor", FALSE, TRUE, 10, 35, TRUE, FALSE, FALSE)
	return list(type_name, TRUE, TRUE, 20, 50, FALSE, FALSE, FALSE)

/// Returns the item type a wall comes off as, or null when it is not a bolt-on part.
/proc/vehicle_body_part_type(list/wall)
	if (!wall || wall.len < 6 || !wall[1] || wall[5] <= 0)
		return null
	var/name = wall[1]
	if (findtext(name, "armored") || findtext(name, "sub_") || findtext(name, "boat_") || findtext(name, "_frame") || findtext(name, "l3_"))
		return null
	if (isnum(wall[4]) && wall[4] >= 30)
		return null
	if (name == "none")
		// Premade cars represent painted cabin doors with "none" + can_open = TRUE.
		return wall[6] ? /obj/item/vehicle_body_part/door/glazed : null
	if (findtext(name, "windshield"))
		return /obj/item/vehicle_body_part/glass/windshield
	if (wall[6])
		return (findtext(name, "window") || findtext(name, "glass")) ? /obj/item/vehicle_body_part/door/glazed : /obj/item/vehicle_body_part/door
	if (vehicle_wall_glass(wall))
		return /obj/item/vehicle_body_part/glass
	if (findtext(name, "c_", 1, 3))
		return /obj/item/vehicle_body_part
	// Premade car outer panels (van*, car*, truck*, as_*, um_*, smc_*, ys_*, type94*, type95*, toyota*).
	if (findtext(name, "van", 1, 4) || findtext(name, "car", 1, 4) || findtext(name, "truck", 1, 6) || findtext(name, "as_", 1, 4) || findtext(name, "um_", 1, 4) || findtext(name, "smc_", 1, 5) || findtext(name, "ys_", 1, 4) || findtext(name, "type94", 1, 7) || findtext(name, "type95", 1, 7) || findtext(name, "toyota", 1, 7))
		return /obj/item/vehicle_body_part
	return null

/// Returns the bolt-on body part type for side on this frame, including painted side panels on car frames.
/obj/structure/vehicleparts/frame/proc/side_body_part_type(side)
	var/list/wall = wall_list(side)
	. = vehicle_body_part_type(wall)
	if (.)
		return
	if (wall && wall.len >= 6 && wall[1] == "none" && !wall[6] && wall[5] >= 1 && istype(src, /obj/structure/vehicleparts/frame/car) && outer_side(side))
		if (!isnum(wall[4]) || wall[4] < 30)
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

/// Returns TRUE when side is an exterior edge or a roofed cabin bulkhead facing an unroofed hood or bed.
/obj/structure/vehicleparts/frame/proc/body_part_side_allowed(side)
	if (outer_side(side))
		return TRUE
	if (removesroof || noroof)
		return FALSE
	var/d = side_dir(side)
	if (!d)
		return FALSE
	var/turf/T = get_step(src, d)
	if (!T)
		return TRUE
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F != src && (F.axis ? F.axis == axis : !axis) && (F.removesroof || F.noroof))
			return TRUE
	return FALSE

/// Returns the outer sides with no wall, where a body part can go.
/obj/structure/vehicleparts/frame/proc/open_body_sides()
	. = list()
	for (var/side in list("front", "back", "left", "right"))
		var/list/wall = wall_list(side)
		if (wall && (!wall[1] || wall[1] == "") && !(breached_walls && breached_walls[side]) && body_part_side_allowed(side))
			. += side

/// Returns the sides whose wall comes off as a body part.
/obj/structure/vehicleparts/frame/proc/removable_body_sides()
	. = list()
	for (var/side in list("front", "back", "left", "right"))
		if (side_body_part_type(side))
			. += side
		// Armour plates a player bolted on (vehicle_conversions.dm).
		else if (plated && (side in plated))
			var/list/wall = wall_list(side)
			if (wall && wall[1] && wall[5] > 0)
				. += side

/// Bolts part P onto side. Returns TRUE when it was fitted.
/obj/structure/vehicleparts/frame/proc/fit_body_part(obj/item/vehicle_body_part/P, side)
	var/list/existing = wall_list(side)
	var/open_here = existing && (!existing[1] || existing[1] == "") && !(breached_walls && breached_walls[side])
	var/same_factory = P && P.source_wall && P.skin && P.skin == vehicle_frame_skin(src) && P.source_side == side && (!P.source_frame_type || P.source_frame_type == type)
	var/matching_factory = open_here && same_factory
	if (!P || (!(side in open_body_sides()) && !matching_factory))
		return FALSE
	if (istype(P, /obj/item/vehicle_body_part/armour_plate))
		if (!armour_allowed())
			return FALSE
		LAZYDISTINCTADD(plated, side)
	var/list/wall = P.wall.Copy()
	while (wall.len < 8)
		wall += FALSE
	wall[7] = FALSE
	// Restore the factory premade wall state only when bolted back onto its matching frame subtype and side;
	// otherwise use the normalized modular c_* wall so it fits cleanly onto any vehicle frame.
	if (same_factory)
		wall[1] = P.source_wall
		if (P.source_overlay && !hasoverlay)
			hasoverlay = P.source_overlay
	if (isnum(P.full) && P.full > 0)
		LAZYINITLIST(wall_full)
		wall_full[wall[1]] = max(isnum(wall_full[wall[1]]) ? wall_full[wall[1]] : 0, P.full)
	set_wall_list(side, wall)
	update_icon()
	return TRUE

/// Takes the part on side off and returns it as an item on loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_body_part(side, atom/loc_to)
	var/list/wall = wall_list(side)
	var/part_type = side_body_part_type(side)
	if (plated && (side in plated))
		part_type = wall && wall[1] && wall[5] > 0 ? /obj/item/vehicle_body_part/armour_plate : null
		LAZYREMOVE(plated, side)
	if (!part_type)
		return null
	var/obj/item/vehicle_body_part/P = new part_type(loc_to)
	var/list/taken = wall.Copy()
	taken[7] = FALSE
	var/skin_id = vehicle_frame_skin(src)
	if (skin_id)
		P.skin = skin_id
		P.name = "[vehicle_skin_label(skin_id)] [initial(P.name)]"
		if (override_color || axis?.color)
			P.color = override_color || axis.color
	if (!findtext(taken[1], "c_", 1, 3))
		P.source_wall = taken[1]
		P.source_side = side
		P.source_frame_type = type
		taken[1] = P.default_wall
		if ((side == "front" || side == "back") && hasoverlay)
			P.source_overlay = hasoverlay
			hasoverlay = null
	P.wall = taken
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
