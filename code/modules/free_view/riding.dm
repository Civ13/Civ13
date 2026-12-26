// Lifts on a tilted screen (multiz/lift_rides.dm).
//
// The car is a thin slab, level with the floor it stops at. While it rides, it and all that is on it are drawn between the two
// storeys (rising.dm), and the view goes along with a player on it.
//
// Up in its shaft the car is drawn by the floor it brings (/obj/structure/loft/lift_car), among the other floors of its storey
// (raised_pieces()): whoever sees those sees it, also from below. Where it has none it is drawn by the lift itself.

#define LIFT_SLAB 4 // pixels from the car's floor to its underside

/// Returns the pieces of A, which is a lift or the floor of its car: that floor, and the edges that face the viewer. On the ground it lies in its pit, and shows no edges until it rides.
/datum/free_view/proc/lift_pieces(obj/structure/A, seen, lift, storey)
	. = list()
	var/obj/structure/lift_platform/P = A
	if (istype(P) && P.storey_car_floor(storey))
		return list(blank_piece(A))
	. += list(solid_piece(A, turned_ground_cut(A.icon, A.icon_state, A.dir), "", null, flat_place(0, 0), lift, 0, storey, TILT_TOP - TILT_THINGS + 0.02, 0, istype(P)))
	if (istype(P) && !lift_ride_of(A))
		return
	var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
	var/half = (art[2] - art[1] + 1) / 2
	var/plain = side_view_colour(A)
	for (var/way in cardinal)
		if (!(seen & way))
			continue
		var/list/out = free_view_screen_offset(0, -1, (dir2angle(SOUTH) - dir2angle(way) + 360) % 360)
		. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(plain, "#000000", way & (EAST | WEST) ? 0.55 : 0.4), upright_place(out[1] * half, out[2] * half, -out[2] * half / 16, out[1] * half / 16), lift - LIFT_SLAB, LIFT_SLAB, storey, TILT_TOP - TILT_THINGS + 0.01))

/// Draws parts of a lift on T that have just begun to ride, or to ride on, without waiting for the next look. arrived: they have been put on another storey.
/datum/free_view/proc/ride_look(turf/T, list/parts, arrived)
	if (!owner || !owner.mob)
		return
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	if (arrived)
		door_moved(T)
		if (scanned[T] && raised_for == order_key() && !tile_unseen(T))
			look_raised(list(T), reach, angles, each)
	for (var/atom/movable/A as anything in parts)
		if (QDELETED(A))
			continue
		if (istype(A, /obj/structure/loft))
			raised_rides(A, angles, each)
			continue
		if (creatures[A])
			if (!straight) // else straight_step() does it at the end of this tick
				run_upright(creatures[A], angles, each, 0, fv_stood_person(A), list(), lift_of(A))
			continue
		var/list/had = solids[A]
		climb_along(A, angles, each)
		if (had && solids[A] == had) // it looks the same, so that has not run its pieces
			for (var/list/piece in had[3])
				run_raised(piece, angles, each, list())

/// Returns the floor of the car that the player rides in, if it still has the one of the storey it leaves.
/datum/free_view/proc/ride_floor()
	var/mob/living/human/H = owner && owner.eye == owner.mob ? owner.mob : null
	return istype(H) && istype(H.loft_floor, /obj/structure/loft/lift_car) && lift_ride_of(H) ? H.loft_floor : null

/// Shows the player, who rides in a lift, what is on the storey they pass instead of the last one.
/datum/free_view/proc/ride_passes()
	var/mob/living/human/H = owner.mob
	if (!istype(H) || !istype(H.storey_climb, /datum/storey_climb/lift))
		return
	H.update_sight()
	H.loft_under_sight_update()
	fade_creatures(H.loft_under_blanks)

/// Returns the storey this mob passes in a lift in a tilted view, or null when it doesn't. The server has it stand on the one it left until the ride is nearly over.
/mob/living/proc/lift_passes()
	if (!storey_climb || !client || client.view_squash == 1 || client.eye != src)
		return null
	var/datum/storey_climb/lift/ride = lift_ride_of(src)
	return ride ? ride.seen_from() : null

/// Returns whether the player sees what is on storey s of T, the tile of a lift. The car's own floor hides nothing under it: it leaves with the car.
/datum/free_view/proc/ride_sees(turf/T, s)
	var/own = storey_of(owner.mob)
	if (s >= own || own <= 0 || s < 0)
		return climb_sees(T, s)
	for (var/obj/structure/loft/L in T) // any storey
		if (!QDELETED(L) && L.storey > s && L.storey <= own && !istype(L, /obj/structure/loft/lift_car) && !storey_murder_hole_at(T, L.storey))
			return FALSE
	return TRUE

/// Returns whether the player sees A, a part of a lift on T, on storey s: its car as far as they see the floors there, also from below.
/datum/free_view/proc/ride_shows(atom/A, turf/T, s)
	return ride_sees(T, s) || (s > 0 && (istype(A, /obj/structure/lift_platform) || istype(A, /obj/structure/loft)) && round(tilt_cut(T)) >= s)

/// Fades picture I of something on a lift for a player who sees only one of the two storeys of ride C.
/datum/free_view/proc/ride_fade(image/I, datum/storey_climb/lift/C)
	if (owner.view_squash == 1)
		return
	var/turf/T = get_turf(I.loc)
	if (I.loc == owner.mob || (get_turf(owner.mob) == T && lift_ride_of(owner.mob)))
		return // they ride along
	var/other = C.other_storey()
	if (C.arrives() && !ride_shows(I.loc, T, C.stands_on()))
		storey_climb_fade_run(I, C, TRUE, FALSE) // gone for them, though the server takes a moment to hide it
	else if ((!isnull(other) && !ride_shows(I.loc, T, other)) || (C.faded_before && ("\ref[I]" in C.faded_before)))
		storey_climb_fade_run(I, C)

#undef LIFT_SLAB
