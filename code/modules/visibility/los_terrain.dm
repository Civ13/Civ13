// Height-aware line of sight (docs/terrain-height.md#line-of-sight). On a map
// with hills, ground between the eye and a target hides the target when it
// rises above the sight line: ridges hide what lies behind them and a viewer
// on higher ground sees further down the far slope. Flat maps, and levels
// without heights, skip all of this.
//
// Heights are fixed map data, so the terrain answer for one eye position never
// changes. It is computed once per eye position (tile, sampled eye offset,
// posture, view radius) and kept in a small shared cache, then each target is
// one list read. The sweep walks rings outward from the eye: each cell's
// sight-line floor comes from the two cells of the previous ring that the ray
// from the eye passes between (an interpolated horizon, like XDraw), so the
// whole view costs one pass over its cells instead of one ray per target.

// Eye height above the ground, in height levels.
#define LOS_EYE_STANDING 1.5
#define LOS_EYE_LOW 0.5
// Up a tree (tree_climbing.dm): near the top of the canopy, above other tree
// tops (5) and walls (3), so a climber sees over both outdoors.
#define LOS_EYE_CLIMBED 7
// Standing on top of a vehicle (vehicle_decks.dm): over a wall, under a tree.
#define LOS_EYE_DECK 3.5
// One half-tile per axis gives four quadrants for a 32-pixel tile.
#define LOS_EYE_OFFSET_QUANTUM 16
// Bare ground counts as seen when this far above it is.
#define LOS_GROUND_TOP 0.25
// Share of the ground's rise that blocks sight. Height levels are steep for
// movement (a 3-level step is a scramble), so at full weight every gentle slope
// and small rise hid most of the view; at half weight only real ridges, cliffs
// and plateau edges cast shadows. Eye height and target tops are not scaled.
#define LOS_TERRAIN_RELIEF 0.5
// A target still shows when its top is at most this far below the sight line
// (in sight units, after LOS_TERRAIN_RELIEF), so the crest of a rise and what
// stands just past it show; ground well behind a ridge stays hidden.
#define LOS_TERRAIN_ALLOWANCE 0.5
// Hidden ground with at most this many hidden neighbours is shown (despeckle).
#define LOS_SPECKLE_NEIGHBOURS 2
// Terrain answers kept for recent eye positions.
#define LOS_TERRAIN_CACHE_MAX 96
// A target is seen when its top reaches the sight-line floor within this much.
#define LOS_TERRAIN_EPSILON 0.001

var/global/list/los_terrain_cache = list()
var/global/datum/terrain_heights/los_terrain_cache_source = null

// The extra eye steps pause while the server is busy (world.cpu, the share of
// each tick used): presentation refreshes are the main sight cost in battles.
#define LOS_EYE_OFFSET_PAUSE_CPU 85
#define LOS_EYE_OFFSET_RESUME_CPU 60
// The CPU reading; tests/los_terrain/run.py defines it to a probe variable.
#ifndef LOS_EYE_CPU
#define LOS_EYE_CPU world.cpu
#endif
var/global/los_eye_offsets_paused = FALSE

/// Returns TRUE when per-step eye offsets are allowed, pausing them while server CPU load is high.
/proc/los_eye_offsets_allowed()
	if (los_eye_offsets_paused)
		if (LOS_EYE_CPU < LOS_EYE_OFFSET_RESUME_CPU)
			los_eye_offsets_paused = FALSE
	else if (LOS_EYE_CPU > LOS_EYE_OFFSET_PAUSE_CPU)
		los_eye_offsets_paused = TRUE
	return !los_eye_offsets_paused

// Physical quadrant index per axis. Signed offsets also cover riders drawn
// beyond their anchor turf.
/// Returns the eye offset quadrant for a step value.
/proc/los_eye_quadrant(step)
	return round(step / LOS_EYE_OFFSET_QUANTUM)

// Keep the established sight origin at alignment; quadrant admission limits
// when this sampled position may change, not where the eye starts at rest.
/// Returns a step value rounded to the middle of its eye offset quadrant.
/proc/los_eye_quantized(step)
	return round(step / LOS_EYE_OFFSET_QUANTUM + 0.5) * LOS_EYE_OFFSET_QUANTUM

// The presented eye offset moves only when the body does. world.cpu chooses
// the eye of a body that has just moved (tile centre while busy, the sampled
// offset at a quadrant crossing otherwise). A body standing still keeps its
// eye. The CPU share swings across the pause thresholds many times a second; reading it on every refresh moved a still viewer's eye between the
// tile centre and its offset, redrawing hills and walls at random.
/// Returns the live line of sight context of mob M, or null when it has none.
/proc/los_eye_context(mob/M)
	if (!M || !M.client)
		return null
	var/datum/los_context/V = M.client.los_context
	if (!V || V.retired || V.body != M)
		return null
	return V

/// Returns the quantized horizontal eye position of mob M.
/proc/los_eye_x(mob/M)
	var/datum/los_context/V = los_eye_context(M)
	if (V)
		V.settle_eye()
		return V.eye_qx
	if (!M || !los_eye_offsets_allowed())
		return 0
	return los_eye_quantized(M.step_x)

/// Returns the quantized vertical eye position of mob M.
/proc/los_eye_y(mob/M)
	var/datum/los_context/V = los_eye_context(M)
	if (V)
		V.settle_eye()
		return V.eye_qy
	if (!M || !los_eye_offsets_allowed())
		return 0
	return los_eye_quantized(M.step_y)

// Presented eye offset (pixels) and the body position it was chosen at.
/datum/los_context/var/eye_qx = 0
/datum/los_context/var/eye_qy = 0
/datum/los_context/var/atom/eye_loc
/datum/los_context/var/eye_step_x = 0
/datum/los_context/var/eye_step_y = 0
/datum/los_context/var/eye_quadrant_x
/datum/los_context/var/eye_quadrant_y

/// Updates the stored quantized eye position when the body has moved.
/datum/los_context/proc/settle_eye()
	if (!body)
		return
	var/atom/where = body.loc
	if (where == eye_loc && body.step_x == eye_step_x && body.step_y == eye_step_y)
		return
	var/qx = los_eye_quadrant(body.step_x)
	var/qy = los_eye_quadrant(body.step_y)
	eye_step_x = body.step_x
	eye_step_y = body.step_y
	// Recheck load only on a physical quadrant or turf transition. A small
	// pulse must not move the displayed eye solely because load recovered.
	if (where == eye_loc && qx == eye_quadrant_x && qy == eye_quadrant_y)
		return
	eye_quadrant_x = qx
	eye_quadrant_y = qy
	if (los_eye_offsets_allowed())
		eye_qx = los_eye_quantized(body.step_x)
		eye_qy = los_eye_quantized(body.step_y)
	else if (where != eye_loc)
		// Busy: a new tile starts at its centre; a step inside the same tile
		// keeps the current eye until the server has room again.
		eye_qx = 0
		eye_qy = 0
	eye_loc = where

/// Returns the eye position of M as a text key, or null.
/proc/los_eye_bucket(mob/M)
	if (!M)
		return null
	return "[los_eye_x(M)],[los_eye_y(M)]"

/// Returns the eye height level of M, such as standing or climbed.
/proc/los_eye_level(mob/M)
	if (!M)
		return LOS_EYE_STANDING
	if (los_up_tree(M))
		return LOS_EYE_CLIMBED
	if (los_on_vehicle_deck(M))
		return LOS_EYE_DECK
	if (M.resting || M.lying || M.prone)
		return LOS_EYE_LOW
	return LOS_EYE_STANDING

// Height of an atom's top above its ground, in levels. A target is seen over
// the terrain when its top is. People and tall things show over a crest
// before the ground they stand on does.
/// Returns the height of the top of atom A for sight checks.
/proc/los_target_top(atom/A)
	if (isturf(A))
		return A.opacity ? 3 : LOS_GROUND_TOP
	if (ismob(A))
		var/mob/M = A
		if (M.resting || M.lying || M.prone)
			return 0.5
		if (los_on_vehicle_deck(M))
			return 3.5
		return ishuman(M) ? 1.5 : 1
	if (A.opacity)
		return root_tree_family(A) ? 5 : 3
	return A.density ? 1 : 0.5

/datum/los_terrain_field
	should_save = FALSE
	var/radius = 0
	var/side = 0
	// Absolute eye height in levels (for seeing over walls and trees).
	var/eye = 0
	// TRUE when every ground cell in the view equals the eye's ground.
	var/flat = FALSE
	// Flat lists, index (i + radius) * side + (j + radius) + 1 for the cell
	// (i, j) relative to the eye tile: ground height in levels and the sight
	// line's floor there in sight units (ground counts LOS_TERRAIN_RELIEF of
	// its height; null = always seen).
	var/list/ground
	var/list/required

/// Returns the list index for the cell at offset (i, j) from the field centre.
/datum/los_terrain_field/proc/index(i, j)
	return (i + radius) * side + (j + radius) + 1

// TRUE when a target on the cell (i, j), whose top is top levels above its
// ground, is above the terrain's sight-line floor. Cells beyond the field have
// no terrain answer and are left to the other sight rules.
/// Returns TRUE when a target of height top at offset (i, j) is visible over terrain.
/datum/los_terrain_field/proc/visible(i, j, top)
	if (abs(i) > radius || abs(j) > radius)
		return TRUE
	var/n = index(i, j)
	var/need = required[n]
	if (isnull(need))
		return TRUE
	return ground[n] * LOS_TERRAIN_RELIEF + top + LOS_TERRAIN_ALLOWANCE >= need - LOS_TERRAIN_EPSILON

// Fills the field for an eye at the tile (x, y, z) shifted by (fx, fy) tiles,
// each within half a tile. Returns FALSE for flat ground.
/// Builds the terrain visibility field around (x, y, z) from the height data H.
/datum/los_terrain_field/proc/build(datum/terrain_heights/H, x, y, z, fx, fy, eye_level, view_radius)
	radius = max(1, view_radius)
	side = radius * 2 + 1
	var/list/rows = H.rows_by_z["[z]"]
	var/maxx = H.maxx
	var/maxy = H.maxy
	ground = new /list(side * side)
	required = new /list(side * side)
	var/list/floor_h = new /list(side * side)
	var/base = 0
	if (x >= 1 && x <= maxx && y >= 1 && y <= maxy)
		base = terrain_height_levels[text2ascii(rows[maxy - y + 1], x)]
	flat = TRUE
	var/n = 1
	for (var/i = -radius, i <= radius, i++)
		var/cx = x + i
		var/in_bounds_x = cx >= 1 && cx <= maxx
		for (var/j = -radius, j <= radius, j++)
			var/cy = y + j
			var/g = 0
			if (in_bounds_x && cy >= 1 && cy <= maxy)
				g = terrain_height_levels[text2ascii(rows[maxy - cy + 1], cx)]
			if (g != base)
				flat = FALSE
			ground[n] = g
			floor_h[n] = g * LOS_TERRAIN_RELIEF
			n++
	if (flat)
		ground = null
		required = null
		return FALSE
	eye = base + eye_level
	// The sweep works in sight units: ground scaled by LOS_TERRAIN_RELIEF.
	var/sight_eye = base * LOS_TERRAIN_RELIEF + eye_level
	// One pass over rings 2..radius (rings 0 and 1 are always seen). Inlined:
	// a proc call per cell doubled the cost of a fresh field.
	var/list/hidden_flag = new /list(side * side)
	var/list/hidden = list()
	for (var/k = 2, k <= radius, k++)
		var/km = k - 1
		var/top_row = 2 * k
		var/left_col = 4 * k + 1
		var/right_col = 6 * k
		for (var/c in 0 to 8 * k - 1)
			// Walk the ring: bottom row, top row, left column, right column.
			var/i
			var/j
			if (c <= top_row)
				i = c - k
				j = -k
			else if (c <= left_col)
				i = c - top_row - 1 - k
				j = k
			else if (c <= right_col)
				i = -k
				j = c - left_col - k
			else
				i = k
				j = c - right_col - k
			// The ray from the eye to this cell crosses the previous ring's
			// column (or row) between two cells; their sight-line floor (the
			// higher of ground and their own floor), interpolated and projected
			// out from the eye, is this cell's floor.
			var/d
			var/dp
			var/cross
			var/lo
			var/a
			var/b
			if (abs(i) >= abs(j))
				var/s = i > 0 ? 1 : -1
				d = i - fx
				dp = d - s
				cross = fy + (j - fy) * dp / d
				lo = round(cross)
				var/col = (i - s + radius) * side + radius + 1
				a = floor_h[col + clamp(lo, -km, km)]
				b = floor_h[col + clamp(lo + 1, -km, km)]
			else
				var/s = j > 0 ? 1 : -1
				d = j - fy
				dp = d - s
				cross = fx + (i - fx) * dp / d
				lo = round(cross)
				var/row = j - s + radius + 1
				a = floor_h[(clamp(lo, -km, km) + radius) * side + row]
				b = floor_h[(clamp(lo + 1, -km, km) + radius) * side + row]
			var/need = sight_eye + (a + (b - a) * (cross - lo) - sight_eye) * d / dp
			n = (i + radius) * side + j + radius + 1
			required[n] = need
			var/g = floor_h[n]
			if (need > g)
				floor_h[n] = need
				if (g + LOS_GROUND_TOP + LOS_TERRAIN_ALLOWANCE < need - LOS_TERRAIN_EPSILON)
					hidden_flag[n] = TRUE
					hidden += n
	// A small dip one level below its rim hides at grazing angles and leaves
	// scattered black specks across an open slope. Ground hidden with at most
	// LOS_SPECKLE_NEIGHBOURS hidden neighbours is shown instead; real shadows
	// behind ridges are wide and keep their shape.
	for (var/h in hidden)
		var/hi = round((h - 1) / side)
		var/hj = (h - 1) % side
		var/count = 0
		var/low_j = max(0, hj - 1)
		var/high_j = min(side - 1, hj + 1)
		for (var/di in max(0, hi - 1) to min(side - 1, hi + 1))
			for (var/dj in low_j to high_j)
				if (hidden_flag[di * side + dj + 1])
					count++
		// The count includes the cell itself.
		if (count - 1 <= LOS_SPECKLE_NEIGHBOURS)
			required[h] = ground[h] * LOS_TERRAIN_RELIEF
	return TRUE

// The shared terrain answer for a body's eye, or null when the body's level
// has no heights or the ground in view is flat.
/// Returns the terrain visibility field for body, or null when the map has no height data.
/proc/los_terrain_for(mob/body, view_radius)
	if (!body || !map || !isturf(body.loc))
		return null
	var/datum/terrain_heights/H = map.terrain_height_file ? map.terrain_heights() : null
	if (!H || !H.rows_by_z["[body.z]"])
		return los_canopy_field_for(body, view_radius, null)
	if (los_terrain_cache_source != H)
		los_terrain_cache = list()
		los_terrain_cache_source = H
	// The eye tile is the tile centre nearest the eye; the rest is (fx, fy).
	var/qx = los_eye_x(body)
	var/qy = los_eye_y(body)
	var/tile_x = body.x + round(qx / 32 + 0.5)
	var/tile_y = body.y + round(qy / 32 + 0.5)
	var/fx = body.x + qx / 32 - tile_x
	var/fy = body.y + qy / 32 - tile_y
	var/eye_level = los_eye_level(body)
	var/key = "[tile_x],[tile_y],[body.z]|[fx],[fy]|[eye_level]|[view_radius]"
	var/datum/los_terrain_field/F = los_terrain_cache[key]
	if (!F)
		F = new
		F.build(H, tile_x, tile_y, body.z, fx, fy, eye_level, view_radius)
		if (los_terrain_cache.len >= LOS_TERRAIN_CACHE_MAX)
			los_terrain_cache.Cut(1, round(LOS_TERRAIN_CACHE_MAX / 2) + 1)
		los_terrain_cache[key] = F
	if (F.flat)
		return los_canopy_field_for(body, view_radius, H)
	return list(F, tile_x, tile_y)

// A climber's eye is far above flat ground, so walls and other trees below it
// can be seen over even where the ground has no heights. The field is open
// (no ground hides anything); only its eye and ground levels matter, for
// los_blocker_top and los_height_clears. Null for anyone not up a tree.
/// Returns the canopy visibility field for a body up a tree or on a vehicle deck, or null otherwise.
/proc/los_canopy_field_for(mob/body, view_radius, datum/terrain_heights/H)
	if (!los_up_tree(body) && !los_on_vehicle_deck(body))
		return null
	var/base = 0
	if (H && H.rows_by_z["[body.z]"])
		base = H.at(body.x, body.y, body.z)
	var/key = "canopy|[base]|[view_radius]|[los_eye_level(body)]"
	var/datum/los_terrain_field/F = los_terrain_cache[key]
	if (!F)
		F = new
		F.radius = max(1, view_radius)
		F.side = F.radius * 2 + 1
		F.ground = new /list(F.side * F.side)
		for (var/n in 1 to F.ground.len)
			F.ground[n] = base
		F.required = new /list(F.side * F.side)
		F.eye = base + los_eye_level(body)
		if (los_terrain_cache.len >= LOS_TERRAIN_CACHE_MAX)
			los_terrain_cache.Cut(1, round(LOS_TERRAIN_CACHE_MAX / 2) + 1)
		los_terrain_cache[key] = F
	return list(F, body.x, body.y)

// Trees never hide anyone: they are not opaque (wild.dm), and there is no
// foliage cover. Climbing a tree only lifts the climber's eye.
// Someone who has climbed the tree on their tile (tree_climbing.dm) looks out
// over the canopy from LOS_EYE_CLIMBED.
/mob/var/tmp/atom/movable/climbed_tree = null

/// Returns TRUE when mob M is up a tree on its current tile.
/proc/los_up_tree(mob/M)
	return ismob(M) && M.climbed_tree && M.climbed_tree.loc == M.loc && isturf(M.loc)

// Someone standing on top of a vehicle (vehicle_decks.dm) on the street's own
// level: the frame under their feet rides with them.
/mob/var/tmp/obj/vehicle_deck = null

/// Returns TRUE when mob M is on a vehicle deck on its current tile.
/proc/los_on_vehicle_deck(mob/M)
	return ismob(M) && M.vehicle_deck && M.vehicle_deck.loc == M.loc && isturf(M.loc)

// One-target terrain test for NPC sight, without a field or cache: TRUE when
// ground under the straight line from the viewer's eye to the target's top
// rises above it, with the same relief and allowance as the sweep. One sample per tile along the longer axis; the viewer's
// neighbours (always seen, as in the sweep) and the target's tile are skipped.
// About a dozen height reads; levels without heights return at once.
/// Returns TRUE when terrain height blocks the line from viewer to target.
/proc/los_terrain_ray_blocked(atom/viewer, atom/target)
	if (!viewer || !target || !map || !map.terrain_height_file)
		return FALSE
	var/turf/A = get_turf(viewer)
	var/turf/B = get_turf(target)
	if (!A || !B || A.z != B.z)
		return FALSE
	var/dx = B.x - A.x
	var/dy = B.y - A.y
	var/steps = max(abs(dx), abs(dy))
	if (steps < 3)
		return FALSE
	var/datum/terrain_heights/H = map.terrain_heights()
	if (!H || !H.rows_by_z["[A.z]"])
		return FALSE
	var/eye = H.at(A.x, A.y, A.z) * LOS_TERRAIN_RELIEF + (ismob(viewer) ? los_eye_level(viewer) : LOS_EYE_STANDING)
	var/rise = H.at(B.x, B.y, B.z) * LOS_TERRAIN_RELIEF + los_target_top(target) + LOS_TERRAIN_ALLOWANCE - eye
	for (var/n in 2 to steps - 1)
		var/t = n / steps
		if (H.at(A.x + round(dx * t + 0.5), A.y + round(dy * t + 0.5), A.z) * LOS_TERRAIN_RELIEF > eye + rise * t + LOS_TERRAIN_EPSILON)
			return TRUE
	return FALSE

// Grading changed a tile's level: drop every cached answer (grading is rare)
// and refresh the viewers around it.
/// Clears cached terrain data after the heights near T changed and invalidates sight there.
/proc/los_terrain_heights_changed(turf/T)
	los_terrain_cache = list()
	if (T)
		los_invalidate(T, TRUE)

// Height-aware sight for one target against a snapshot's terrain answer.
/// Returns TRUE when target is visible over the terrain recorded in snapshot S.
/proc/los_terrain_target_visible(datum/los_snapshot/S, atom/target)
	if (!S || !S.terrain || !target)
		return TRUE
	return S.terrain.visible(target.x - S.terrain_tile_x, target.y - S.terrain_tile_y, los_target_top(target))

// Seeing over lower blockers from high ground.
//
// A wall, door or tree on a hill blocks a sight line only while its top is
// above the line at that point. Inside a building (a roofed area) nothing is
// seen over walls, and a roofed blocker blocks from any height.
//
// BYOND hides everything behind an opaque atom for the client, whatever our
// geometry says, so a viewer who could see over something gets the SEE_TURFS,
// SEE_OBJS and SEE_MOBS sight flags while it is true, after its presentation
// has masked everything it cannot see. The flags are dropped again before any
// failed or withdrawn presentation, so the mask is never missing while they
// are on. Visible messages check the same rule for such a viewer.
#define LOS_HEIGHT_SIGHT (SEE_TURFS|SEE_OBJS|SEE_MOBS)

/mob/var/tmp/los_height_sight = 0

// TRUE inside a roofed area (area location AREA_INSIDE, which is 0; areas.dm
// is compiled after this file).
/// Returns TRUE when turf T lies in an area with a roof.
/proc/los_turf_roofed(turf/T)
	var/area/A = T ? T.loc : null
	return A && A.location == 0

// Absolute top of a blocker standing on T, height levels tall; null when it
// blocks from any height (roofed, or outside the terrain answer).
/// Returns the top height of a blocker on turf T for snapshot S, or null when unknown.
/proc/los_blocker_top(datum/los_snapshot/S, turf/T, height)
	if (!S || !S.terrain || !T || los_turf_roofed(T))
		return null
	var/i = T.x - S.terrain_tile_x
	var/j = T.y - S.terrain_tile_y
	var/datum/los_terrain_field/F = S.terrain
	if (abs(i) > F.radius || abs(j) > F.radius)
		return null
	return F.ground[F.index(i, j)] + height

/// Sets whether the viewer in snapshot S can see over any of its blockers.
/proc/los_snapshot_see_over(datum/los_snapshot/S)
	S.see_over = FALSE
	if (!S.terrain)
		return
	for (var/datum/los_cell/B in S.blockers)
		if (!isnull(B.top) && B.top < S.eye_top)
			S.see_over = TRUE
			return

// The target's absolute top for seeing over blockers, or null when the rule
// does not apply (flat ground, nothing low enough, or the target is indoors).
/// Returns the height used to test whether target can be seen over blockers, or null.
/proc/los_height_query_top(datum/los_snapshot/S, atom/target)
	if (!S || !S.see_over || !target)
		return null
	var/turf/T = get_turf(target)
	if (!T || los_turf_roofed(T))
		return null
	var/top = los_blocker_top(S, T, los_target_top(target))
	return top

// TRUE when the sight line from the eye to the query target passes over the
// blocker B, measured at the blocker's centre.
/// Returns TRUE when the viewer's height lets sight pass over blocker B toward (tx, ty).
/proc/los_height_clears(datum/los_snapshot/S, datum/los_cell/B, tx, ty)
	if (isnull(S.query_top) || isnull(B.top))
		return FALSE
	var/length2 = tx * tx + ty * ty
	if (!length2)
		return FALSE
	var/t = clamp((B.cell_x * tx + B.cell_y * ty) / length2, 0, 1)
	return B.top < S.eye_top + (S.query_top - S.eye_top) * t - LOS_TERRAIN_EPSILON

// Called after a full publication: grant or drop the sight flags.
/// Grants or removes the height based sight of mob M according to snapshot S.
/proc/los_height_sight_update(mob/M, datum/los_snapshot/S)
	if (!M)
		return
	if (S && S.see_over)
		if (M.los_height_sight != LOS_HEIGHT_SIGHT)
			M.los_height_sight = LOS_HEIGHT_SIGHT
			M.sight |= LOS_HEIGHT_SIGHT
	else
		los_height_sight_revoke(M)

// Drops the flags, keeping any that equipment provides.
/// Removes the height based sight from mob M.
/proc/los_height_sight_revoke(mob/M)
	if (!M || !M.los_height_sight)
		return
	var/keep = 0
	if (ishuman(M))
		var/mob/living/human/H = M
		keep = H.equipment_vision_flags
	M.sight &= ~(M.los_height_sight & ~keep)
	M.los_height_sight = 0

// A viewer who only sees past walls through height still gets visible
// messages only for what the height rule shows it.
/// Returns TRUE when a message from source should be hidden from M by line of sight.
/proc/los_height_message_hidden(mob/M, atom/source)
	if (!M || !M.los_height_sight || !source || !M.client)
		return FALSE
	return !los_read_allowed(M, source, "observe")
