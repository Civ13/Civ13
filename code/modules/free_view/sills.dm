// Whoever stands in a broken window, in the tilted view.
//
// A wall is as deep as its tile, and its face is the side of it nearest the viewer. Somebody in the middle of the tile
// stood inside the wall: the wall beside it hid half of them, and the rest showed as a narrow strip next to the window
// for as long as one of the dead took to climb through. So they are drawn in the opening, at the face and up on the sill,
// from the side that the viewer sees. From the far side they come up in it, and go down behind the wall. In a wall that
// is cut low for the viewer they stand on what is left of it.

#define SILL_UP 11 // how high the glass begins, as TILT_SILL in the core's tilt.dm
#define SILL_LOW 8 // how high a wall is that is cut low, as TILT_STUB there
#define SILL_STEP 3 // deciseconds they take to get up on it or down

/// "\ref" of a mob in a broken window or just out of one = list(east, north, up, rows nearer), as this player sees them, and for one who still comes from behind also the first three of where they come up. Lazy.
/datum/free_view/civ13/var/list/sills = null

/// Returns that for M now, or null when no window has to do with them.
/datum/free_view/civ13/proc/sill_of(mob/M)
	var/turf/T = M.loc
	if (!isturf(T) || !owner || owner.view_squash == 1)
		return null
	var/s = storey_of(M)
	var/list/S = M.straight_slide
	if (S && world.time >= S[3] + S[4])
		S = null
	var/from_x = S ? round(S[1] / 32, 1) : 0
	var/from_y = S ? round(S[2] / 32, 1) : 0
	if (locate(/obj/structure/window_frame) in T) // any storey: window_frame_on() checks it
		var/list/side = window_frame_on(T, s) ? sill_side(T, s) : null
		if (!side)
			return null
		if (tilt_cut(T) <= s)
			return list(0, 0, SILL_LOW, 0)
		if (from_x * side[1] + from_y * side[2] < 0)
			return list(0, 0, 0, -4 / TILT_ROW_PARTS, list(side[1] * 16, side[2] * 16, SILL_UP)) // still on their way from behind it
		return list(side[1] * 16, side[2] * 16, SILL_UP, max(0, side[3] - 1.2 / TILT_ROW_PARTS))
	if (!from_x && !from_y)
		return null
	var/turf/left = locate(T.x + from_x, T.y + from_y, T.z)
	if (!left || !(locate(/obj/structure/window_frame) in left) || !window_frame_on(left, s) || tilt_cut(left) <= s) // any storey: the same
		return null
	var/list/side = sill_side(left, s)
	if (!side || from_x * side[1] + from_y * side[2] <= 0)
		return null
	return list(0, 0, 0, -order_rows_left(S, sin(depth_bearing), cos(depth_bearing))) // gone behind it

/// Returns list(east, north, rows): the way the viewer's side of the wall on storey s of T faces, and how many rows nearer the wall beside it is. Null when there is no wall.
/datum/free_view/civ13/proc/sill_side(turf/T, s)
	if (!walled(T, s))
		return null
	if (wall_upright(T, s))
		return list(sin(depth_bearing) > 0 ? -1 : 1, 0, abs(cos(depth_bearing)))
	return list(0, cos(depth_bearing) > 0 ? -1 : 1, abs(sin(depth_bearing)))

/datum/free_view/civ13/fv_seat_offset(mob/M)
	var/list/sill = sills?["\ref[M]"]
	return sill ? list(sill[1], sill[2]) : tilt_seat_offset(M)

/datum/free_view/civ13/fv_swung_nearer(atom/A)
	. = swung_rows && swung_rows[A] ? swung_nearer(A) : 0
	var/list/sill = sills?["\ref[A]"]
	if (sill)
		. += sill[4]
	if (glides)
		. += glide_rows(A) // straight.dm

/datum/free_view/civ13/creature_picture(mob/M)
	var/key = "\ref[M]"
	var/list/was = sills?[key]
	var/list/now = sill_of(M)
	if (!was && !now)
		return ..()
	var/image/drawn = creatures[M]
	if (now)
		for (var/other in sills)
			if (!creatures[locate(other)])
				sills -= other // gone, or out of sight
		LAZYSET(sills, key, now)
		var/list/S = M.straight_slide
		if (S && now[4] < 0) // another look once they have arrived
			addtimer(CALLBACK(src, PROC_REF(sill_look), M), max(world.tick_lag, S[3] + S[4] - world.time), TIMER_UNIQUE | TIMER_OVERRIDE)
	else
		LAZYREMOVE(sills, key)
	. = ..()
	var/image/I = .
	var/list/angles = leg_angles()
	if (!now && was.len > 4) // straight on without a stop in the opening: out of it, not out of the wall beside it
		was = was[5]
		drawn = I
	if (!I || I != drawn || angles.len > 1 || now?[4] < 0 || (was?.len > 3 && was[4] < 0))
		return
	var/east = (was ? was[1] : 0) - (now ? now[1] : 0)
	var/north = (was ? was[2] : 0) - (now ? now[2] : 0)
	var/up = (was ? was[3] : 0) - (now ? now[3] : 0)
	if (!east && !north && !up)
		return
	// They are drawn at their new place already: from there back to where they were seen, and over.
	var/list/off = free_view_screen_offset(east, north, quarter)
	var/matrix/G = fv_ground_matrix(angles[1], 1)
	I.pixel_w = G.a * off[1] + G.b * off[2]
	I.pixel_z = G.d * off[1] + G.e * off[2] + up
	animate(I, pixel_w = 0, pixel_z = 0, time = SILL_STEP, flags = ANIMATION_PARALLEL)

/// A step only slides the picture that is there, so whoever steps into a window or out of one is looked at again at once, not at the next look round.
/datum/free_view/civ13/straight_shift(image/I, x, y, list/slide, list/angles, each)
	. = ..()
	var/mob/M = I.loc
	if (slide && ismob(M) && creatures[M] == I && (sills?["\ref[M]"] || locate(/obj/structure/window_frame) in M.loc)) // any storey: sill_of() checks it
		creature_picture(M)

/// Draws M anew, who has come to a sill from behind the wall or gone down behind it.
/datum/free_view/civ13/proc/sill_look(mob/M)
	if (!QDELETED(M) && owner && creatures[M])
		creature_picture(M)

#undef SILL_UP
#undef SILL_LOW
#undef SILL_STEP
