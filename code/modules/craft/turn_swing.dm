// Turning swings (docs/craft-core.md "Turning swings"): Civ13's part.
//
// The shared core shows a vehicle's turn as one swing round (core/core/modules/vehicles/turn_swing.dm, core/docs/turn-swings.md).
// Here is what turns with a vehicle and what else has to come round with her, and the turn of a one-object boat.

/datum/core_hooks/civ13/maps_turned()
	return length(sun_shadow_turned_clients) > 0

/datum/core_hooks/civ13/camera_shaken(mob/M)
	return M.shakecamera

// Read from the vehicle itself: a frame ship coming round carries nobody by her shared offset (vehicle_offset_deck_place() is null).
/datum/core_hooks/civ13/swing_deck_place(mob/M)
	var/V = camera_vehicle_at(M)
	if (!V)
		return null
	var/turf/at = null
	var/off_x = 0
	var/off_y = 0
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		at = C.body ? C.body.origin() : null
		// A built hull's tiles hold still between her tile steps: her offset is on what she carries.
		var/datum/vehicle_offset/O = vehicle_offset_riders[M]
		if (O)
			off_x = O.ox
			off_y = O.oy
	else
		var/atom/movable/A = V
		if (ismovable(A.loc))
			A = A.loc // an aircraft's controls sit inside one of her frames
		at = get_turf(A)
		off_x = A.step_x
		off_y = A.step_y
	if (!at)
		return null
	return list(V, (M.x - at.x) * world.icon_size + M.step_x - off_x, (M.y - at.y) * world.icon_size + M.step_y - off_y)

/datum/core_hooks/civ13/swing_lies_with_floor(atom/movable/M)
	return vehicle_turns_with_floor(M)

// The map itself carries the camera of a view turned with her (free_view/follow.dm).
/datum/core_hooks/civ13/swing_carries_camera(client/C)
	return C.free_view && C.free_view.follow && C.free_view.aboard

// A boat's hull hangs from her floors, but comes round with her (ships/hull_shape.dm).
/datum/core_hooks/civ13/swing_hung(atom/movable/M, angle, time, steps, matrix/rest)
	hull_shape_swing(M, angle, time, steps, rest)

/datum/core_hooks/civ13/swing_drawn(atom/movable/M, angle, time, span, own_spin)
	vehicle_tilt_swinging(M, time, turn_swing_steps(angle, span), own_spin)
	// A rider whose view is turned with her keeps seeing her as she swings round (naval/sea_view.dm).
	if (ismob(M))
		var/mob/rider = M
		if (rider.client)
			rider.client.sea_view_swing(angle, time, span)

/datum/core_hooks/civ13/swing_shown(list/was_at, list/dirs, angle, time, steps, px, py)
	deck_wide_swung(was_at, angle, time, steps, px, py) // 1713/sawmill_facing.dm
	swing_fade_sides(was_at, dirs, angle, time, steps) // craft/swing_fade.dm
	free_view_swung(was_at, dirs, angle, time, steps, px, py) // free_view/lying.dm

/datum/core_hooks/civ13/swing_walked(client/C, list/arc)
	if (C.free_view)
		C.free_view.follow_walked(arc)

// ---- What turns with a vehicle ----

/obj/structure/vehicleparts/frame/turn_swing_turns()
	return TRUE

/obj/covers/turn_swing_turns()
	return TRUE

/obj/roof/turn_swing_turns()
	return TRUE

// A hull's gunwales run along her edge seen from above, so they turn with the floor they stand on.
/obj/structure/railing/built/gunwale/turn_swing_turns()
	return TRUE

/// Returns the facing M is about to turn from, for turn_swing_all(), or null for what is drawn from the side (a barrel, a chair, a
/// sextant) or has one picture for every facing (an anchor, an axle): turned back to its old facing it would lie tipped over as the swing
/// began, so it only leans with the deck.
/proc/turn_swing_was_dir(atom/movable/M)
	return (M.view_stands() || turn_swing_one_picture(M)) ? null : M.dir

var/global/list/turn_swing_one_pictures = null // lazy: "icon|state" = TRUE when it is drawn the same whichever way it faces

/// Returns TRUE when M's icon state has no pictures of its own for other facings than south. icon() gives an empty picture for those, though the client shows the one there is.
/proc/turn_swing_one_picture(atom/movable/M)
	if (!isfile(M.icon))
		return FALSE
	var/key = "[M.icon]|[M.icon_state]"
	LAZYINITLIST(turn_swing_one_pictures)
	if (isnull(turn_swing_one_pictures[key]))
		turn_swing_one_pictures[key] = turn_swing_drawn(M, SOUTH) && !turn_swing_drawn(M, NORTH) && !turn_swing_drawn(M, EAST) && !turn_swing_drawn(M, WEST)
	return turn_swing_one_pictures[key]

/// Returns TRUE when M's icon state has a picture for facing d.
/proc/turn_swing_drawn(atom/movable/M, d)
	var/icon/I = icon(M.icon, M.icon_state, d, 1)
	var/w = I.Width()
	var/h = I.Height()
	for (var/x = 1, x <= w, x++)
		for (var/y = 1, y <= h, y++)
			if (I.GetPixel(x, y))
				return TRUE
	return FALSE

// ---- One-object vehicles ----
// A boat drawn from above (an outrigger, a RHIB) turns in place on screen:
// its new facing is drawn turned back to the old one and turns round. Side-
// view sprites (rafts, motorcycles, carriages) would tip over, so they keep
// the plain change of facing.

/obj/structure/vehicle
	var/turn_swings = FALSE // TRUE when its sprite is seen from above and may be drawn turning.

/obj/structure/vehicle/boat
	turn_swings = TRUE

// After its facing changed from was: shows the change as a short turn.
/// Animates the vehicle swinging round from its old facing was to its current facing.
/obj/structure/vehicle/proc/turn_swing_facing(was)
	// A vehicle steering freely draws its own heading (vehicle_free_steer.dm).
	if (steer_hold())
		return
	if (!turn_swings || !was || was == dir || !isturf(loc))
		return
	var/angle = craft_turn_angle(was, dir)
	if (!angle)
		return
	var/matrix/rest_t = matrix(transform)
	var/matrix/T = matrix(rest_t)
	T.Turn(angle)
	transform = T
	animate(src, transform = rest_t, time = abs(angle) >= 180 ? 4 : 3, easing = SINE_EASING)
