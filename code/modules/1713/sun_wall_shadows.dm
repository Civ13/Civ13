// Surface wall shadows are cosmetic, tile-clipped and owned by the ground.
// A phase projects five rectangles once: the centre and four possible joins.
// Each recipient takes the union of all admitted silhouettes.
#define SUN_WALL_REACH 3
#define SUN_WALL_SAMPLES 8
#define SUN_WALL_HALF_WIDTH 0.13

var/global/datum/sun_wall_shadows/wall_sun

/obj/effect/sun_wall_shadow
	plane = FLOOR_PLANE
	layer = 2.04
	mouse_opacity = 0
	vis_flags = VIS_INHERIT_PLANE
	appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | TILE_BOUND
	anchored = TRUE
	should_save = FALSE
	var/stamp_key
	var/list/rows // the mask it shows
	var/users = 0

/proc/sun_wall_casting_structure(atom/movable/A)
	if (!A.opacity || !A.density || !A.anchored || QDELETED(A))
		return FALSE
	if (istype(A, /obj/covers))
		var/obj/covers/W = A
		return W.wall
	// A door on an upper storey stands on no ground tile's wall line.
	return istype(A, /obj/structure/simple_door) && !storey_of(A)

/proc/sun_wall_caster(turf/T)
	for (var/obj/O in T) // any storey: sun_wall_casting_structure() checks the storey
		if (O.loc == T && sun_wall_casting_structure(O))
			return TRUE
	return FALSE

// Generic opacity/area changes come through the lighting hooks. Roof-only
// changes and the door constructor also notify when they have no opacity delta.
/proc/sun_wall_geometry_changed(turf/T)
	if (!T || (map && !sun_enabled()))
		return
	var/casts = sun_wall_caster(T)
	if (!wall_sun)
		if (!casts)
			return
		wall_sun = new
		wall_sun.set_phase(sun_tree_angles)
	wall_sun.changed(T, casts)

/proc/sun_wall_outdoor_ground(turf/T, through_joined_wall = FALSE)
	if (!istype(T, /turf/floor) || T.density || T.opacity || building_open_turf(T))
		return FALSE
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava))
		return FALSE
	var/area/A = T.loc
	if (!A || A.location != AREA_OUTSIDE || istype(A, /area/caribbean/dark))
		return FALSE
	for (var/atom/movable/O in T) // any storey: whatever is overhead keeps the sun off the ground
		if (QDELETED(O))
			continue
		if (O.loc == T && istype(O, /obj/roof))
			return FALSE
		if (O.opacity && !(through_joined_wall && O.loc == T && sun_wall_casting_structure(O)))
			return FALSE
	return TRUE

/datum/sun_wall_shadows
	var/list/sources = list()
	var/list/shown = list()
	var/list/stamps = list()
	var/list/dirty = list()
	var/list/angles
	var/list/offsets = list()
	var/surface_z
	var/scheduled = FALSE
	var/busy = FALSE

/datum/sun_wall_shadows/proc/set_phase(list/next_angles)
	if (sun_same_angles(next_angles, angles))
		return
	angles = next_angles
	offsets = list()
	surface_z = multiz_top_z()
	for (var/turf/T in shown)
		dirty[T] = TRUE
	if (angles && sources.len)
		build_offsets()
		for (var/turf/T in sources)
			if (T.z != surface_z)
				continue
			for (var/datum/sun_wall_offset/O in offsets)
				var/turf/target = locate(T.x + O.x, T.y + O.y, T.z)
				if (target)
					dirty[target] = TRUE
	schedule()

/datum/sun_wall_shadows/proc/changed(turf/T, casts)
	var/was_source = sources[T]
	if (casts)
		sources[T] = TRUE
	else if (was_source)
		sources -= T
	if (!angles || T.z != surface_z || (!sources.len && !shown.len))
		return
	if (!offsets.len && casts)
		build_offsets()
	// A projection may depend on this cell as ground, as a blocker on its
	// path, or as the source of a join one tile away. Queue only those tiles.
	var/join_changed = (!!was_source != !!casts)
	var/blocked = !sun_wall_outdoor_ground(T)
	var/reach = SUN_WALL_REACH + 1
	for (var/x in max(1, T.x - reach) to min(world.maxx, T.x + reach))
		for (var/y in max(1, T.y - reach) to min(world.maxy, T.y + reach))
			var/turf/source = locate(x, y, T.z)
			if (!sources[source] && !(source == T && was_source))
				continue
			var/join = join_changed && (abs(x - T.x) + abs(y - T.y) <= 1)
			for (var/datum/sun_wall_offset/O in offsets)
				var/turf/target = locate(x + O.x, y + O.y, T.z)
				if (!target)
					continue
				var/path_uses_turf = source != T && T.x >= min(x, target.x) && T.x <= max(x, target.x) && T.y >= min(y, target.y) && T.y <= max(y, target.y)
				if (!join && !path_uses_turf)
					continue
				dirty[target] = TRUE
				// A new blocker or removed join can make the old mask invalid
				// while the timer is waiting. Withdraw only dependent stamps.
				if (shown[target] && ((blocked && path_uses_turf) || (join && was_source)))
					show(target, null)
	schedule()

/// Drops all wall-shadow tracking for T when streamed ground unloads it.
/datum/sun_wall_shadows/proc/forget_turf(turf/T)
	sources -= T
	dirty -= T
	if (shown[T])
		show(T, null)

/datum/sun_wall_shadows/proc/schedule()
	if (!scheduled && !busy && dirty.len)
		scheduled = TRUE
		addtimer(CALLBACK(src, PROC_REF(flush)), 0)

/datum/sun_wall_shadows/proc/flush()
	scheduled = FALSE
	if (busy)
		return 0
	busy = TRUE
	. = 0
	while (dirty.len)
		var/list/batch = dirty
		dirty = list()
		for (var/turf/T in batch)
			refresh_tile(T)
			.++
			CHECK_TICK
	busy = FALSE

/datum/sun_wall_shadows/proc/refresh_tile(turf/T)
	if (!angles || T.z != surface_z || !sun_wall_outdoor_ground(T))
		show(T, null)
		return

	var/list/mask
	for (var/datum/sun_wall_offset/O in offsets)
		var/turf/caster = locate(T.x - O.x, T.y - O.y, T.z)
		if (!caster || !sources[caster] || !sun_wall_caster(caster))
			continue
		var/joins = 0
		for (var/direction in cardinal)
			var/turf/neighbour = get_step(caster, direction)
			if (neighbour && sources[neighbour] && sun_wall_caster(neighbour))
				joins |= direction
		var/list/rows = O.joined_mask(joins)
		if (rows)
			rows = clip_blockers(O, caster, rows, joins)
		if (!rows)
			continue
		if (!mask)
			mask = rows.Copy()
			continue
		for (var/i in 1 to SUN_WALL_SAMPLES)
			mask[i] |= rows[i]
	show(T, mask)

/datum/sun_wall_shadows/proc/show(turf/T, list/mask)
	var/obj/effect/sun_wall_shadow/old = shown[T]
	var/cloud = mask ? cloud_shadow_step_at(T) : 0 // cloud_shadows.dm
	var/key = mask ? "[jointext(mask, ",")][cloud ? "|[cloud]" : ""]" : null
	if (old && old.stamp_key == key)
		if (!(old in T.vis_contents))
			T.vis_contents += old
		return
	if (old)
		T.vis_contents -= old
		shown -= T
		if (!--old.users)
			stamps -= old.stamp_key
			qdel(old)
	if (!mask)
		return
	var/obj/effect/sun_wall_shadow/I = stamps[key]
	if (!I)
		I = new /obj/effect/sun_wall_shadow(null)
		I.stamp_key = key
		I.rows = mask
		I.alpha = cloud_shadow_alpha(255, cloud)
		I.overlays = sun_wall_stamp(mask)
		stamps[key] = I
	I.users++
	shown[T] = I
	T.vis_contents += I

// The shadow's rectangles as overlays from a ready-made sheet
// (tests/sprites/create_sun_wall_shadow.py). Never build an /icon here: BYOND
// stores every generated icon in the world's resource file, and the whole
// world waits for that disk write (58 s for 69 masks on Gaia, 2026-12-21).
// The rectangles never overlap, so no pixel is shaded twice.
/proc/sun_wall_stamp(list/rows)
	. = list()
	var/cell = world.icon_size / SUN_WALL_SAMPLES
	var/list/left = rows.Copy()
	for (var/y in 1 to SUN_WALL_SAMPLES)
		var/x = 1
		while (x <= SUN_WALL_SAMPLES)
			if (!(left[y] & (1 << (x - 1))))
				x++
				continue
			// The longest run in this row, then as many rows as repeat it.
			var/width = 1
			while (x + width <= SUN_WALL_SAMPLES && (left[y] & (1 << (x + width - 1))))
				width++
			var/run = ((1 << width) - 1) << (x - 1)
			var/height = 1
			while (y + height <= SUN_WALL_SAMPLES && (left[y + height] & run) == run)
				left[y + height] &= ~run
				height++
			var/image/piece = image('icons/effects/sun_wall_shadow.dmi', "[x]-[width]-[height]")
			piece.pixel_y = (y - 1) * cell
			. += piece
			x += width

/datum/sun_wall_offset
	var/x
	var/y
	var/list/pieces = list()
	var/list/combined = list()
	var/list/blocker_paths = list()

/datum/sun_wall_blocker_path
	var/x
	var/y
	var/direction
	var/list/rows

// A connected straight run occupies one thin silhouette. Its adjacent
// wall tiles cannot clip one another's rays with an entire tile of opacity.
// Roofs, other blockers, and walls beyond a break still clip normally.
/datum/sun_wall_shadows/proc/clip_blockers(datum/sun_wall_offset/O, turf/caster, list/rows, joins)
	var/list/clipped = rows
	for (var/datum/sun_wall_blocker_path/B in O.blocker_paths)
		var/turf/blocker = locate(caster.x + B.x, caster.y + B.y, caster.z)
		var/through_joined_wall = (B.direction & joins) && sources[blocker] && same_wall_run(caster, blocker, B.direction)
		if (sun_wall_outdoor_ground(blocker, through_joined_wall))
			continue
		if (clipped == rows)
			clipped = rows.Copy()
		for (var/i in 1 to SUN_WALL_SAMPLES)
			clipped[i] &= ~B.rows[i]
	if (clipped == rows)
		return rows
	for (var/row in clipped)
		if (row)
			return clipped
	return null

// The first step is already known to be joined. Only inspect intermediate
// tiles for longer collinear paths (bounded by the projection reach).
/datum/sun_wall_shadows/proc/same_wall_run(turf/caster, turf/blocker, direction)
	var/turf/peer = get_step(caster, direction)
	while (peer != blocker)
		peer = get_step(peer, direction)
		if (!peer || !sources[peer] || !sun_wall_caster(peer))
			return FALSE
	return TRUE

/datum/sun_wall_offset/proc/joined_mask(joins)
	var/key = "[joins]"
	if (key in combined)
		return combined[key]
	var/list/result = new/list(SUN_WALL_SAMPLES)
	var/has_pixels = FALSE
	for (var/direction in list(0, NORTH, SOUTH, EAST, WEST))
		if (direction && !(direction & joins))
			continue
		var/list/piece = pieces["[direction]"]
		if (!piece)
			continue
		has_pixels = TRUE
		for (var/i in 1 to SUN_WALL_SAMPLES)
			result[i] |= piece[i]
	combined[key] = has_pixels ? result : null
	return combined[key]

// The footprint is a thin core and arms to the edge of adjacent closed wall
// or door tiles. Extrude it away from the sun by the shadow length of a
// one-tile wall, with a hard cap on the footprint at low sun.
/datum/sun_wall_shadows/proc/build_offsets()
	var/distance = min(SUN_WALL_REACH, 1 / tan(angles[2]))
	var/dx = -distance * sin(angles[1])
	var/dy = -distance * cos(angles[1])
	var/w = SUN_WALL_HALF_WIDTH
	var/list/footprints = list("0" = list(-w, -w, w, w), "[NORTH]" = list(-w, w, w, 0.5), "[SOUTH]" = list(-w, -0.5, w, -w), "[EAST]" = list(w, -w, 0.5, w), "[WEST]" = list(-0.5, -w, -w, w))
	for (var/x in min(0, floor(dx)) to max(0, ceil(dx)))
		for (var/y in min(0, floor(dy)) to max(0, ceil(dy)))
			if (!x && !y)
				continue
			var/datum/sun_wall_offset/O = new
			O.x = x
			O.y = y
			for (var/key in footprints)
				var/list/rows = sun_wall_project_tile(x, y, dx, dy, footprints[key])
				if (rows)
					O.pieces[key] = rows
			if (!O.pieces.len)
				continue
			offsets += O
			// Monotone rays between source and recipient stay in their shared
			// tile rectangle. Cache the subcells that touch each intermediate
			// tile, including the two sides of a corner when a ray straddles it.
			for (var/bx in min(0, x) to max(0, x))
				for (var/by in min(0, y) to max(0, y))
					if ((!bx && !by) || (bx == x && by == y))
						continue
					var/list/box = list(bx - 0.5, by - 0.5, bx + 0.5, by + 0.5)
					var/list/rows = sun_wall_project_tile(x, y, dx, dy, box)
					if (!rows)
						continue
					var/datum/sun_wall_blocker_path/B = new
					B.x = bx
					B.y = by
					if (!bx)
						B.direction = by > 0 ? NORTH : SOUTH
					else if (!by)
						B.direction = bx > 0 ? EAST : WEST
					B.rows = rows
					O.blocker_paths += B

// For each subcell ask whether tracing back along the projected vector
// intersects the wall footprint. Intersect the two axis intervals in [0,1].
/proc/sun_wall_project_tile(x, y, dx, dy, list/box)
	var/list/rows = new/list(SUN_WALL_SAMPLES)
	var/has_pixels = FALSE
	for (var/sy in 1 to SUN_WALL_SAMPLES)
		var/py = y - 0.5 + (sy - 0.5) / SUN_WALL_SAMPLES
		for (var/sx in 1 to SUN_WALL_SAMPLES)
			var/px = x - 0.5 + (sx - 0.5) / SUN_WALL_SAMPLES
			var/first = 0
			var/last = 1
			if (dx)
				var/a = (px - box[1]) / dx
				var/b = (px - box[3]) / dx
				first = max(first, min(a, b))
				last = min(last, max(a, b))
			else if (px < box[1] || px > box[3])
				continue
			if (dy)
				var/a = (py - box[2]) / dy
				var/b = (py - box[4]) / dy
				first = max(first, min(a, b))
				last = min(last, max(a, b))
			else if (py < box[2] || py > box[4])
				continue
			if (first <= last)
				rows[sy] |= 1 << (sx - 1)
				has_pixels = TRUE
	return has_pixels ? rows : null

#undef SUN_WALL_REACH
#undef SUN_WALL_SAMPLES
#undef SUN_WALL_HALF_WIDTH
