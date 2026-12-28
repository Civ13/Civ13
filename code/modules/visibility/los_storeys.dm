// Line of sight between storeys: somebody in the street and somebody at a
// window upstairs, or the other way round.
//
// Players never need it: their picture shows one storey at a time. What acts
// without a client asks los_between_storeys(). It follows the straight line
// from the eye to the top of the target through the same cells as the view
// (los_ray_entry()), and how high the line runs over each tile tells which
// storey is in its way there: its walls, its shut doors and drawn curtains, or
// the floor it would have to go through. A window lets it through between its
// sill and its top. So from the street somebody shows who stands close to a
// window, from a few tiles away, but not from right under it, and nobody shows
// who stands well back in the room or lies on its floor.

/// Heights over its floor between which a window, or the panes of a shut door, can be looked through, in height levels.
#define LOS_SILL 0.8
#define LOS_LINTEL 2.2

/// Returns TRUE when nothing hides target from viewer, who is on another storey. top is how high over its floor target still shows.
/proc/los_between_storeys(atom/viewer, atom/target, top = los_target_top(target))
	var/turf/A = get_turf(viewer)
	var/turf/B = get_turf(target)
	if (!A || !B || A == B || A.z != B.z)
		return FALSE
	var/from_storey = storey_of(viewer)
	var/to_storey = storey_of(target)
	if (from_storey < 0 || to_storey < 0)
		return FALSE // the ground lies between them
	var/eye = from_storey * STOREY_HEIGHT_LEVELS + (ismob(viewer) ? los_eye_level(viewer) : LOS_EYE_STANDING)
	var/rise = to_storey * STOREY_HEIGHT_LEVELS + top - eye
	var/dx = B.x - A.x
	var/dy = B.y - A.y
	for (var/x in min(0, dx) to max(0, dx))
		for (var/y in min(0, dy) to max(0, dy))
			var/list/enters = los_ray_entry(0, 0, dx, dy, x, y)
			if (!enters)
				continue
			var/list/leaves = los_ray_entry(dx, dy, 0, 0, x, y)
			var/turf/T = locate(A.x + x, A.y + y, A.z)
			if (los_storeys_cut(T, eye + rise * enters[1] / enters[2], eye + rise * (1 - leaves[1] / leaves[2]), T != A && T != B))
				return FALSE
	return TRUE

/// Returns TRUE when a sight line that comes over T at height enters and leaves it at height leaves is cut there: by a floor, or when between is TRUE by what stands on T.
/proc/los_storeys_cut(turf/T, enters, leaves, between)
	var/low = min(enters, leaves)
	var/middle = (enters + leaves) / 2
	var/lowest = round(low / STOREY_HEIGHT_LEVELS)
	var/highest = round(max(enters, leaves) / STOREY_HEIGHT_LEVELS)
	for (var/storey in lowest + 1 to highest)
		if (los_floor_over(T, storey))
			return TRUE
	if (!between)
		return FALSE
	if (T.opacity && low < STOREY_HEIGHT_LEVELS)
		return TRUE
	for (var/storey in lowest to highest)
		if (storey && loft_wall_on(T, storey))
			return TRUE
	for (var/atom/movable/A in T) // any storey: each at its own height
		if (A.opacity)
			if (low < los_target_top(A))
				return TRUE
			continue
		var/obj/structure/S = A
		if (!istype(S) || S.storey_fitting < lowest || S.storey_fitting > highest)
			continue
		if (S.storey_fitting && S.storey_hides())
			return TRUE
		var/over = middle - S.storey_fitting * STOREY_HEIGHT_LEVELS
		if (S.pane_kind() && over >= 0 && over < STOREY_HEIGHT_LEVELS && (over > LOS_LINTEL || (over < LOS_SILL && !S.stands_open())))
			return TRUE
	return FALSE

/// Returns TRUE when the floor of storey, or a roof at its height, covers T.
/proc/los_floor_over(turf/T, storey)
	if (loft_at(T, storey))
		return TRUE
	var/area/place = get_area(T)
	if (storey > 1 ? !loft_at(T, storey - 1) : place.location != AREA_INSIDE)
		return FALSE
	// A roof, but for a stairwell or a room that is open to the floor beside it.
	for (var/obj/structure/loft/L in range(1, T))
		if (L.storey == storey && !L.blocks)
			return FALSE
	return TRUE

/// Returns TRUE when this would hide what is behind it were it on the ground. Upstairs nothing is opaque (storey_fittings.dm).
/obj/structure/proc/storey_hides()
	return FALSE

/obj/structure/curtain/storey_hides()
	return hides()

/obj/structure/simple_door/storey_hides()
	return !state && !override_opacity && !judas_open

/obj/structure/boards/storey_hides()
	return count >= 3

/// Returns TRUE when one can look through this down to the floor: a door that stands open.
/obj/structure/proc/stands_open()
	return FALSE

/obj/structure/simple_door/stands_open()
	return !!state

#undef LOS_SILL
#undef LOS_LINTEL
