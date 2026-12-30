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
	var/cloud_step = 0
	var/users = 0
	var/tmp/list/sun_turned_images = null // lazy: "degrees" = override image for a view turned that far

/client/var/tmp/list/sun_wall_turned_shown = null // lazy: turned wall shadow override images sent

/// Returns the override image drawing this wall shadow turned back by a degrees clockwise, or null.
/obj/effect/sun_wall_shadow/proc/sun_turned_image(a)
	if (!a)
		return null
	var/key = "[a]"
	var/image/I = sun_turned_images ? sun_turned_images[key] : null
	if (I)
		return I
	I = new
	I.appearance = appearance
	I.loc = src
	I.override = TRUE
	I.plane = FLOOR_PLANE
	I.transform = turn(matrix(), -a)
	LAZYINITLIST(sun_turned_images)
	sun_turned_images[key] = I
	return I

/// Sends this client the turned picture of wall shadow S for its map's turn.
/client/proc/sun_wall_turned_give(obj/effect/sun_wall_shadow/S)
	if (!sun_shadow_turn || !S || QDELETED(S))
		return
	var/image/I = S.sun_turned_image(sun_shadow_turn)
	if (!I)
		return
	LAZYINITLIST(sun_wall_turned_shown)
	if (I in sun_wall_turned_shown)
		return
	sun_wall_turned_shown += I
	images |= I

/// Takes turned wall shadow override pictures off this client.
/client/proc/sun_wall_turned_take()
	if (sun_wall_turned_shown)
		images -= sun_wall_turned_shown
	sun_wall_turned_shown = null

/// Clears turned wall shadow overrides from every turned client (called when sun phase changes).
/proc/sun_wall_turned_reset()
	if (!sun_shadow_turned_clients)
		return
	sun_shadow_turned_prune()
	if (!sun_shadow_turned_clients)
		return
	for (var/client/C in sun_shadow_turned_clients)
		C.sun_wall_turned_take()

/// Sends wall shadow stamp S to every client whose map is turned.
/proc/sun_wall_turned_shown_now(obj/effect/sun_wall_shadow/S)
	if (!S || !sun_shadow_turned_clients)
		return
	sun_shadow_turned_prune()
	if (!sun_shadow_turned_clients)
		return
	for (var/client/C in sun_shadow_turned_clients)
		C.sun_wall_turned_give(S)

/proc/sun_wall_casting_structure(atom/movable/A)
	if (!A.opacity || !A.density || !A.anchored || QDELETED(A))
		return FALSE
	if (istype(A, /obj/covers))
		var/obj/covers/W = A
		return W.wall
	// A door on an upper storey stands on no ground tile's wall line.
	return istype(A, /obj/structure/simple_door) && !civ_storey_fast(A)

/// Returns how many storeys of wall stand on T (1 for ground alone, up to SUN_WALL_REACH with upper-storey loft walls stacked above it), or 0 when T casts no wall shadow.
/proc/sun_wall_height(turf/T)
	if (!T)
		return 0
	var/ground = FALSE
	var/top = 0
	var/has_lofts = length(loft_pieces)
	for (var/obj/O in T) // any storey: ground wall plus any upper-storey loft walls stacked over it
		if (O.loc != T || QDELETED(O))
			continue
		if (sun_wall_casting_structure(O))
			ground = TRUE
		else if (has_lofts && istype(O, /obj/structure/loft))
			var/obj/structure/loft/L = O
			if (L.blocks && L.storey > top)
				top = L.storey
	if (!ground)
		return 0
	return min(SUN_WALL_REACH, top + 1)

/proc/sun_wall_caster(turf/T)
	return !!sun_wall_height(T)

// Generic opacity/area changes come through the lighting hooks. Roof-only
// changes and the door constructor also notify when they have no opacity delta.
/proc/sun_wall_geometry_changed(turf/T)
	if (!T || (map && !sun_enabled()))
		return
	var/casts = sun_wall_height(T)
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
	var/has_lofts = length(loft_pieces)
	for (var/atom/movable/O in T) // any storey: whatever is overhead keeps the sun off the ground
		if (QDELETED(O))
			continue
		if (O.loc == T)
			if (istype(O, /obj/roof))
				return FALSE
			if (has_lofts && istype(O, /obj/structure/loft))
				var/obj/structure/loft/L = O
				if (L.storey > 0 && !(through_joined_wall && L.blocks) && !storey_murder_hole_at(T, L.storey))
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
	var/list/offsets_by_height = list()
	var/max_source_height = 1
	var/surface_z
	var/scheduled = FALSE
	var/busy = FALSE

/datum/sun_wall_shadows/proc/offsets_for_height(height = 1)
	var/h = clamp(height, 1, SUN_WALL_REACH)
	if (h == 1)
		if (!offsets.len && angles)
			build_offsets()
		return offsets
	var/list/found = offsets_by_height["[h]"]
	if (!found && angles)
		found = build_offsets_for(h)
		offsets_by_height["[h]"] = found
	return found

/datum/sun_wall_shadows/proc/set_phase(list/next_angles)
	if (sun_same_angles(next_angles, angles))
		return
	angles = next_angles
	offsets = list()
	offsets_by_height = list()
	surface_z = multiz_top_z()
	sun_wall_turned_reset()
	for (var/turf/T in shown)
		dirty[T] = TRUE
	if (angles && sources.len)
		max_source_height = 1
		build_offsets()
		for (var/turf/T in sources)
			if (T.z != surface_z)
				continue
			var/h = sources[T]
			if (h > max_source_height)
				max_source_height = h
			for (var/datum/sun_wall_offset/O in offsets_for_height(h))
				var/turf/target = locate(T.x + O.x, T.y + O.y, T.z)
				if (target)
					dirty[target] = TRUE
	schedule()

/datum/sun_wall_shadows/proc/changed(turf/T, casts)
	var/was_source = sources[T] || 0
	var/height = isnum(casts) ? casts : (casts ? 1 : 0)
	if (height)
		sources[T] = height
		if (height > max_source_height)
			max_source_height = height
	else if (was_source)
		sources -= T
	if (!angles || T.z != surface_z || (!sources.len && !shown.len))
		return
	if (!offsets.len && height)
		build_offsets()
	// A projection may depend on this cell as ground, as a blocker on its
	// path, or as the source of a join one tile away. Queue only those tiles.
	var/join_changed = (was_source != height)
	var/blocked = !sun_wall_outdoor_ground(T)
	var/reach = SUN_WALL_REACH + 1
	for (var/x in max(1, T.x - reach) to min(world.maxx, T.x + reach))
		for (var/y in max(1, T.y - reach) to min(world.maxy, T.y + reach))
			var/turf/source = locate(x, y, T.z)
			var/source_h = sources[source] || 0
			if (!source_h && !(source == T && was_source))
				continue
			var/join = join_changed && (abs(x - T.x) + abs(y - T.y) <= 1)
			var/eff_h = max(source_h, source == T ? was_source : 0)
			for (var/datum/sun_wall_offset/O in offsets_for_height(eff_h))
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
	var/top_h = max(1, min(SUN_WALL_REACH, max_source_height))
	for (var/h in 1 to top_h)
		for (var/datum/sun_wall_offset/O in offsets_for_height(h))
			var/turf/caster = locate(T.x - O.x, T.y - O.y, T.z)
			if (!caster || !sources[caster])
				continue
			var/actual_h = sun_wall_height(caster)
			if (!actual_h)
				sources -= caster
				continue
			if (sources[caster] != actual_h)
				sources[caster] = actual_h
				if (actual_h > max_source_height)
					max_source_height = actual_h
			if (actual_h != h)
				continue
			var/joins = 0
			for (var/direction in cardinal)
				var/turf/neighbour = get_step(caster, direction)
				if (neighbour && sources[neighbour])
					var/nh = sun_wall_height(neighbour)
					if (!nh)
						sources -= neighbour
					else if (nh >= h)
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
	if (old && !QDELETED(old) && old.stamp_key == key)
		if (!(old in T.vis_contents))
			T.vis_contents += old
		return
	if (old)
		T.vis_contents -= old
		shown -= T
		if (!QDELETED(old) && !--old.users)
			stamps -= old.stamp_key
			qdel(old)
	if (!mask)
		return
	var/obj/effect/sun_wall_shadow/I = stamps[key]
	if (!I)
		I = new /obj/effect/sun_wall_shadow(null)
		I.stamp_key = key
		I.rows = mask
		I.cloud_step = cloud
		I.alpha = cloud_shadow_alpha(255, cloud)
		I.overlays = sun_wall_stamp(mask)
		stamps[key] = I
	I.users++
	shown[T] = I
	T.vis_contents += I
	sun_wall_turned_shown_now(I)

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
	var/list/core = pieces["0"]
	if (core)
		has_pixels = TRUE
		for (var/i in 1 to SUN_WALL_SAMPLES)
			result[i] |= core[i]
	for (var/direction in cardinal)
		if (!(direction & joins))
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
// wall of the given storey height, with a hard cap on the footprint at low sun.
/datum/sun_wall_shadows/proc/build_offsets()
	offsets = build_offsets_for(1)

/datum/sun_wall_shadows/proc/build_offsets_for(height = 1)
	. = list()
	var/distance = min(SUN_WALL_REACH, height / tan(angles[2]))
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
			. += O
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
	var/b1 = box[1]
	var/b2 = box[2]
	var/b3 = box[3]
	var/b4 = box[4]
	var/inv_dx = dx ? 1 / dx : 0
	var/inv_dy = dy ? 1 / dy : 0
	var/step = 1 / SUN_WALL_SAMPLES
	for (var/sy in 1 to SUN_WALL_SAMPLES)
		var/py = y - 0.5 + (sy - 0.5) * step
		var/y_first = 0
		var/y_last = 1
		if (dy)
			var/ya = (py - b2) * inv_dy
			var/yb = (py - b4) * inv_dy
			y_first = max(0, min(ya, yb))
			y_last = min(1, max(ya, yb))
			if (y_first > y_last)
				continue
		else if (py < b2 || py > b4)
			continue
		var/row_bits = 0
		for (var/sx in 1 to SUN_WALL_SAMPLES)
			var/px = x - 0.5 + (sx - 0.5) * step
			var/first = y_first
			var/last = y_last
			if (dx)
				var/a = (px - b1) * inv_dx
				var/b = (px - b3) * inv_dx
				first = max(first, min(a, b))
				last = min(last, max(a, b))
			else if (px < b1 || px > b3)
				continue
			if (first <= last)
				row_bits |= 1 << (sx - 1)
		if (row_bits)
			rows[sy] = row_bits
			has_pixels = TRUE
	return has_pixels ? rows : null

#undef SUN_WALL_REACH
#undef SUN_WALL_SAMPLES
#undef SUN_WALL_HALF_WIDTH
