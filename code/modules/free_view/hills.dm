// Hills on a tilted screen (tilt.dm).
//
// The height of the ground (1713/terrain_height.dm) is drawn on a plane of its own that nobody sees: one ramp a tile, raised as
// far up the screen as the tile is, nearer tiles over farther ones. That picture then bends every plane the ground is on
// (a displacement filter), so grass, roads, snow, blood, light and shadows follow a hill without being drawn again. What
// stands is raised by its own matrix, as the storeys are.
//
// Heights are counted in pixels from ground_base, a level near the player's own, and a corner of a tile has the mean height
// of the four tiles round it. The ground under a building is level, as in the side view.

#define HILL_RESCAN 60 // deciseconds between two readings of a tile's height
#define HILL_REBASE 4 // levels the player climbs before heights are counted from their new one
#define HILL_WALK 1 // deciseconds between looks at who has walked up or down
#define HILL_OVERLAP 2.5 // pixels by which a ramp is wider than its place, so no gap shows between two
#define HILL_TWIST 4 // pixels a square's corners may be off one plane
#define HILL_STEEP 20 // pixels the ground falls over a tile to hide its far side: as many as a tile is deep on the screen
#define HILL_ROWS 4 // most rows of ground drawn over what stands below them
#define HILL_FILTER "tilt_hills"
#define HILL_STRIDE 8 // pixels between two looks along the ground for what is under the pointer
#define HILL_NEAR 11 // pixels from the middle of a small thing that still point at it
// Places in a tile's record (free_view.hills).
#define HILL_KEY 1
#define HILL_PIECES 2 // its squares, as hill_piece() describes them
#define HILL_AGAIN 3 // when to read it again

/datum/free_view
	var/ground_base = null // the level heights are counted from, or null where there are no hills
	var/list/hills = list() // turf = list(HILL_...), the ground drawn
	var/list/ground_corners = list() // turf = how high its south-west, south-east, north-west and north-east corners are
	var/view_ground = 0 // how high the player's own ground was last drawn
	var/list/steeps = list() // turf = TRUE where the ground falls so fast that it hides something from one side
	var/list/ledges = list() // turf = list(its look, its piece, its corners), the ground drawn over what stands behind it
	var/list/walked = list() // creature = how high its ground was last drawn
	var/hill_order = null // the bearing the ground was last ordered for
	var/turf/hill_from = null // where the player stood when the ground was last gone over
	var/walk_timer = null
	var/obj/screen/free_view_hills/hill_plane = null // owned

/// Draws the height of the ground where no one sees it, for the filters that bend the ground's planes.
/obj/screen/free_view_hills
	name = ""
	icon = null
	plane = TILT_HILL_PLANE
	appearance_flags = PLANE_MASTER | NO_CLIENT_COLOR
	render_target = "*tilt_hills"
	mouse_opacity = 0
	should_save = FALSE
	screen_loc = "CENTER"

/// Returns the heights of the ground around the player, or null when their screen shows none.
/datum/free_view/proc/hill_heights()
	if (!owner || owner.view_squash == 1 || !centre || !map || !map.terrain_height_file)
		return null
	var/datum/terrain_heights/H = map.terrain_heights()
	return H && H.rows_by_z["[centre.z]"] ? H : null

/// Takes up the level heights are counted from. Returns TRUE when it changed, so everything must be drawn afresh.
/datum/free_view/proc/hill_rebase()
	var/datum/terrain_heights/H = hill_heights()
	if (!H)
		if (isnull(ground_base))
			return FALSE
		clear_hills()
		ground_base = null
		view_ground = 0
		return TRUE
	var/level = H.at(centre.x, centre.y, centre.z)
	if (!isnull(ground_base) && abs(level - ground_base) < HILL_REBASE)
		return FALSE
	clear_hills()
	if (!reader)
		reader = new /datum/side_view(null, null)
	ground_base = round(level, 1)
	view_ground = ground_of(owner.eye)
	if (!walk_timer)
		walk_timer = addtimer(CALLBACK(src, PROC_REF(hill_walk)), HILL_WALK, TIMER_LOOP | TIMER_STOPPABLE)
	return TRUE

/// Takes the drawn ground off the player, to be drawn afresh.
/datum/free_view/proc/clear_ground()
	hill_order = null
	hill_from = null
	if ((hills.len || ledges.len) && owner)
		var/list/gone = list()
		for (var/turf/T as anything in hills)
			for (var/list/piece as anything in hills[T][HILL_PIECES])
				gone += piece[1]
		for (var/turf/T as anything in ledges)
			gone += ledges[T][2][1]
		owner.images -= gone
	hills = list()
	ledges = list()

/// Forgets the hills: their heights, their pictures and what bends the planes.
/datum/free_view/proc/clear_hills()
	if (walk_timer)
		deltimer(walk_timer)
		walk_timer = null
	ground_corners = list()
	steeps = list()
	walked = list()
	clear_ground()
	if (hill_plane)
		for (var/obj/screen/P in planes)
			P.filters -= P.filters?[HILL_FILTER]
		if (owner)
			owner.screen -= hill_plane
		QDEL_NULL(hill_plane)

/// Returns how high the corner between T and the three tiles toward (dx, dy) is, in pixels from the base.
/datum/free_view/proc/hill_corner(turf/T, dx, dy, datum/terrain_heights/H)
	var/total = 0
	var/count = 0
	var/built = null
	for (var/turf/N in list(T, locate(T.x + dx, T.y, T.z), locate(T.x, T.y + dy, T.z), locate(T.x + dx, T.y + dy, T.z)))
		var/level = reader?.building_level(N)
		if (!isnull(level))
			built = max(built, level)
		else
			total += H.at(N.x, N.y, N.z)
			count++
	return clamp(round(((isnull(built) ? total / count : built) - ground_base) * TILT_HILL, 1), -TILT_HILL_MOST, TILT_HILL_MOST)

/// Returns how high the four corners of T are: south-west, south-east, north-west and north-east.
/datum/free_view/proc/hill_corners(turf/T)
	. = ground_corners[T]
	if (.)
		return
	var/datum/terrain_heights/H = map.terrain_heights()
	var/built = reader?.building_level(T)
	if (isnull(built))
		. = list(hill_corner(T, -1, -1, H), hill_corner(T, 1, -1, H), hill_corner(T, -1, 1, H), hill_corner(T, 1, 1, H))
	else
		built = clamp(round((built - ground_base) * TILT_HILL, 1), -TILT_HILL_MOST, TILT_HILL_MOST)
		. = list(built, built, built, built)
	ground_corners[T] = .
	if (max(.[1], .[2], .[3], .[4]) - min(.[1], .[2], .[3], .[4]) >= HILL_STEEP)
		steeps[T] = TRUE
	else
		steeps -= T

/// Returns how high the ground under A is, in pixels from the base.
/datum/free_view/proc/ground_of(atom/A)
	if (isnull(ground_base) || !A)
		return 0
	var/turf/T = get_turf(A)
	if (!T || !centre || T.z != centre.z)
		return 0
	var/list/C = hill_corners(T)
	var/fx = 0.5
	var/fy = 0.5
	if (ismovable(A) && A.loc == T)
		var/atom/movable/M = A
		fx = clamp(0.5 + M.step_x / 32, 0, 1)
		fy = clamp(0.5 + M.step_y / 32, 0, 1)
	return round((C[1] * (1 - fx) + C[2] * fx) * (1 - fy) + (C[3] * (1 - fx) + C[4] * fx) * fy, 1)

/// Draws the ground on tiles, and bends the planes by it.
/datum/free_view/proc/look_hills(list/tiles, list/angles, each)
	// The ground changes little: it is gone over when the player moves or turns, and otherwise every third look.
	if (isnull(ground_base) || (centre == hill_from && hill_order == depth_bearing && looks % 3))
		return
	hill_from = centre
	var/list/fresh = list()
	var/list/gone = list()
	var/list/sets = list()
	var/reorder = hill_order != depth_bearing
	hill_order = depth_bearing
	var/list/kept = list()
	var/flat = TRUE
	for (var/turf/T as anything in tiles)
		var/list/had = hills[T]
		if (had && world.time < had[HILL_AGAIN])
			if (reorder)
				for (var/list/piece as anything in had[HILL_PIECES])
					var/image/I = piece[1]
					I.layer = tilt_layer(T, 0, 0)
			kept[T] = had
			flat = FALSE
			continue
		ground_corners -= T
		var/list/C = hill_corners(T)
		if (C[1] || C[2] || C[3] || C[4])
			flat = FALSE
		var/key = "[C[1]],[C[2]],[C[3]],[C[4]]"
		var/again = world.time + HILL_RESCAN + (T.x * 3 + T.y * 7) % 20
		if (had && had[HILL_KEY] == key)
			had[HILL_AGAIN] = again
			kept[T] = had
			continue
		if (had)
			for (var/list/piece as anything in had[HILL_PIECES])
				gone += piece[1]
		var/list/pieces = hill_pieces(T, C)
		kept[T] = list(key, pieces, again)
		for (var/list/piece as anything in pieces)
			fresh += piece[1]
			run_hill(piece, angles, each, sets)
	if (flat)
		// Level as far as the screen goes: nothing to bend, and nothing to draw until that changes.
		for (var/turf/T as anything in hills)
			for (var/list/piece as anything in hills[T][HILL_PIECES])
				gone += piece[1]
		for (var/turf/T as anything in ledges)
			gone += ledges[T][2][1]
		kept = list()
		ledges = list()
		fresh = list()
	else
		for (var/turf/T as anything in hills)
			if (!kept[T])
				ground_corners -= T
				steeps -= T
				for (var/list/piece as anything in hills[T][HILL_PIECES])
					gone += piece[1]
	hills = kept
	look_ledges(angles, each, fresh, gone)
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh
	if (flat)
		return
	if (!hill_plane)
		hill_plane = new
		owner.screen += hill_plane
		run_hill_plane(angles, each)
	for (var/obj/screen/P in planes)
		if (P.plane >= UNDERFLOOR_PLANE && P.plane != TILT_PLANE && P.plane != CHAT_PLANE && !(P.filters?[HILL_FILTER]))
			P.filters += filter(type = "displace", name = HILL_FILTER, size = (TILT_HILL_MOST + 1) / TILT_SQUASH, render_source = "*tilt_hills")

/// Brings the ground that stands before something lower in line with the way the player looks.
/datum/free_view/proc/look_ledges(list/angles, each, list/fresh, list/gone)
	var/list/kept = list()
	var/list/hidden = owner.los_presenter ? owner.los_presenter.images : list()
	var/toward = turn(angle2dir(look_bearing), 180)
	for (var/turf/S as anything in steeps)
		var/list/low = hill_corners(S)
		var/foot = (low[1] + low[2] + low[3] + low[4]) / 4
		var/turf/T = S
		// The tiles before the drop that stand over the feet of what is on S: under a cliff, several rows of them.
		for (var/i = 1 to HILL_ROWS)
			T = get_step(T, toward)
			if (!T || !hills[T] || hidden[T])
				break
			if (kept[T])
				continue
			var/list/C = hill_corners(T)
			var/drop = (C[1] + C[2] + C[3] + C[4]) / 4 - foot
			if (drop < HILL_STEEP * (i - 0.5))
				continue
			var/key = "[quarter],[C[1]],[C[2]],[C[3]],[C[4]]"
			var/list/had = ledges[T]
			if (!hill_bare(T))
				continue
			var/image/I = had?[2][1]
			if (!had || had[1] != T.appearance || had[3] != key)
				var/list/piece = hill_pieces(T, C, TRUE)[1]
				I = lying_picture(T)[1]
				I.override = FALSE
				I.overlays = ledge_overlays(I.overlays)
				I.plane = TILT_PLANE
				I.appearance_flags |= KEEP_TOGETHER
				I.mouse_opacity = 0
				piece[1] = I
				had = list(T.appearance, piece, key)
				run_ledge(piece, angles, each)
				fresh += I
			else
				ledges -= T
			I.color = tilt_lit(T.color, tile_light(T))
			I.layer = tilt_layer(T, 0, TILT_FACE) - TILT_PART / 2
			kept[T] = had
	for (var/turf/T as anything in ledges)
		gone += ledges[T][2][1]
	ledges = kept

/// Returns TRUE when nothing lies on T that its raised picture would hide.
/datum/free_view/proc/hill_bare(turf/T)
	if (length(raised[T]?[2]))
		return FALSE
	for (var/atom/movable/A as anything in T) // any storey
		if (A.icon && A.alpha && A.mouse_opacity && A.invisibility <= owner.mob.see_invisible && !hill_stands(A))
			return FALSE
	return TRUE

/// Returns these overlays of a tile as they lie on it, on its own plane.
/proc/ledge_overlays(list/pieces)
	. = list()
	for (var/piece in pieces)
		var/mutable_appearance/P = new(piece)
		if (P.plane != FLOAT_PLANE && P.plane != FLOOR_PLANE)
			continue
		P.plane = FLOAT_PLANE
		if (P.layer > 0)
			P.layer = FLOAT_LAYER - 1 + P.layer / 100 // over the tile's own picture, in the order they had
		. += P

/datum/free_view/proc/run_ledge(list/piece, list/angles, each)
	var/list/M = list()
	for (var/k = 1 to angles.len)
		var/matrix/laid = matrix()
		laid.Turn(-quarter)
		M += laid * tilt_hill_matrix(piece[2], piece[3], piece[4], piece[5], piece[6], piece[7], angles[k], squash_at(k), tip_of(k))
	run_shown(piece[1], M, angles, each)

/// Returns the pieces of the ground on T, whose corners are C. whole: only one, as near as it comes.
/datum/free_view/proc/hill_pieces(turf/T, list/C, whole = FALSE)
	// The corners as this screen lies.
	var/sw = C[1]
	var/se = C[2]
	var/nw = C[3]
	var/ne = C[4]
	switch (quarter)
		if (90)
			sw = C[3]
			se = C[1]
			nw = C[4]
			ne = C[2]
		if (180)
			sw = C[4]
			se = C[3]
			nw = C[2]
			ne = C[1]
		if (270)
			sw = C[2]
			se = C[4]
			nw = C[1]
			ne = C[3]
	var/twist = ne - nw - se + sw
	// A tile whose corners do not lie on one plane is drawn in smaller squares that do, near enough.
	var/cells = whole ? 1 : max(1, -round(-sqrt(abs(twist) / HILL_TWIST)))
	. = list()
	for (var/i = 1 to cells)
		for (var/j = 1 to cells)
			var/u = (i - 0.5) / cells
			var/v = (j - 0.5) / cells
			. += list(hill_piece(T, sw + (se - sw) * u + (nw - sw) * v + twist * u * v, se - sw + twist * v, nw - sw + twist * u, u * 32 - 16, v * 32 - 16, 1 / cells))

/// Returns one flat piece of the ground on T: share of the tile wide and deep with its middle at x, y, where it is high pixels up, on a slope that rises by east and by north over a whole tile.
/datum/free_view/proc/hill_piece(turf/T, high, east, north, x, y, share)
	var/image/free_view_picture/I = new('icons/effects/tilt_ground.dmi', T, "ramp")
	I.plane = TILT_HILL_PLANE
	I.layer = tilt_layer(T, 0, 0)
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	I.mouse_opacity = 0
	// Its height, from the lowest to the highest that can be told, is how red it is.
	var/size = share + HILL_OVERLAP / 32
	var/low = high - (east + north) * size / 2 + TILT_HILL_MOST + 1
	I.color = list(east * size / 255, 0, 0, 0, north * size / 255, 0, 0, 0, low / 255, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0)
	return list(I, high, east, north, x, y, share)

/// Returns the matrix that raises a piece of ground (hill_piece()) on a map turned off by off degrees and squashed to squash, tip of the way.
/proc/tilt_hill_matrix(high, east, north, x, y, share, off, squash, tip = 1)
	var/qx = sin(off) / squash * tip
	var/qy = cos(off) / squash * tip
	var/size = share + HILL_OVERLAP / 32
	return matrix((1 + east * qx / 32) * size, north * qx / 32 * size, x + high * qx, east * qy / 32 * size, (1 + north * qy / 32) * size, y + high * qy)

/// Runs a piece of ground through angles, each lasting each. sets keeps the matrices that pieces share.
/datum/free_view/proc/run_hill(list/piece, list/angles, each, list/sets)
	var/key = "[piece[2]],[piece[3]],[piece[4]],[piece[5]],[piece[6]],[piece[7]]"
	var/list/M = sets[key]
	if (!M)
		M = list()
		for (var/k = 1 to angles.len)
			M += tilt_hill_matrix(piece[2], piece[3], piece[4], piece[5], piece[6], piece[7], angles[k], squash_at(k), tip_of(k))
		sets[key] = M
	free_view_run(piece[1], M, each)

/// Returns the colour matrix that turns the drawn height into how far the ground's planes are bent: to the side in red and up in green.
/proc/tilt_hill_colour(off, squash, tip = 1)
	var/share = TILT_SQUASH / squash * tip
	var/across = -sin(off) * share
	var/up = cos(off) * share
	var/half = (TILT_HILL_MOST + 1) / 255
	return list(across, up, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, half * (1 - across), half * (1 - up), 0, 0)

/datum/free_view/proc/run_hill_plane(list/angles, each)
	if (!hill_plane)
		return
	hill_plane.color = tilt_hill_colour(angles[1], squash_at(1), tip_of(1))
	for (var/k = 2 to angles.len)
		if (k == 2)
			animate(hill_plane, color = tilt_hill_colour(angles[k], squash_at(k), tip_of(k)), time = free_view_step_at(each, 1))
		else
			animate(color = tilt_hill_colour(angles[k], squash_at(k), tip_of(k)), time = free_view_step_at(each, k - 1) - free_view_step_at(each, k - 2))

/// Runs the whole ground through angles, each lasting each.
/datum/free_view/proc/draw_hills(list/angles, each)
	if (!hills.len)
		return
	var/list/sets = list()
	for (var/turf/T as anything in hills)
		for (var/list/piece as anything in hills[T][HILL_PIECES])
			run_hill(piece, angles, each, sets)
	for (var/turf/T as anything in ledges)
		run_ledge(ledges[T][2], angles, each)
	run_hill_plane(angles, each)

/// Returns the matrix of the ground's planes at step k of the leg in hand, off degrees off the quarter.
/datum/free_view/proc/ground_matrix(off, k)
	var/list/at = pivot_at(k)
	. = orbit_map_turn_matrix(-off, at[1], at[2])
	if (owner.view_squash != 1)
		var/matrix/G = .
		G.Scale(1, squash_at(k))
		G.Translate(0, -(view_storey * TILT_STOREY + view_ground) * tip_of(k))

/// Returns how far A's own picture is raised for the ground under it: not at all under a vehicle's roof, where it lies on the ground's planes and is bent with them.
/datum/free_view/proc/hill_lift(atom/A)
	return under_vehicle_roof(A) ? 0 : ground_of(A)

/// Raises or lowers whoever has walked up or down, and the whole view with the player.
/datum/free_view/proc/hill_walk()
	if (!owner || isnull(ground_base) || !hills.len)
		return
	var/turf/at = get_turf(owner.eye)
	if (!at || at.z != centre?.z)
		return // the next look sees to it
	var/turning = turn_time > 0 && world.time < turn_start + turn_time
	var/list/angles = leg_angles(TRUE)
	var/each = leg_each(angles)
	var/mine = ground_of(owner.eye)
	if (mine != view_ground && !view_climb())
		view_ground = mine
		straight_angles = null
		if (turning)
			run_planes(angles, each)
		else
			var/matrix/ground = ground_matrix(angles[1], 1)
			for (var/obj/screen/P in planes)
				animate(P, transform = straight && P.plane == TILT_PLANE ? straight_plane(list(ground))[1] : ground, time = hill_pace(owner.eye))
	var/list/moved = list()
	for (var/mob/M as anything in creatures)
		var/high = hill_lift(M)
		if (walked[M] == high || (M.storey_climb && M.storey_climb_now())) // on stairs they rise otherwise (rising.dm)
			continue
		var/first = isnull(walked[M])
		walked[M] = high
		if (first)
			continue
		moved[M] = TRUE
		lifts[M] = lift_of(M)
		if (turning)
			run_upright(creatures[M], angles, each, 0, null, list(), lifts[M])
		else
			var/image/I = creatures[M]
			var/list/stands = list(free_view_upright(angles[1], 0, null, squash_at(1), lifts[M] * tip_of(1)))
			if (straight && I.plane == TILT_PLANE)
				stands = straight_matrices(I, stands, straight_grounds(angles))
			animate(I, transform = stands[1], time = hill_pace(M))
	if (moved.len)
		for (var/image/I as anything in texts)
			if (moved[I.loc])
				run_text(I, angles, each)
	for (var/mob/M as anything in walked)
		if (!creatures[M])
			walked -= M

/// Returns how long A's way to the height it has reached takes: as long as it glides over a whole tile, or till the next look.
/datum/free_view/proc/hill_pace(atom/A)
	if (!ismovable(A))
		return HILL_WALK
	var/atom/movable/M = A
	return M.step_x || M.step_y || M.glide_size <= 0 ? HILL_WALK : clamp(32 / M.glide_size * world.tick_lag, HILL_WALK, 10)

// ---- The pointer ----
// The client tells what is under the pointer from the ground as it lies unbent. What stands is where it is drawn; for the rest,
// the tile is worked out here from the heights.

/// Returns TRUE when A is drawn standing on this screen, or has a wall or roof there: the client points at those rightly.
/datum/free_view/proc/hill_stands(atom/A)
	if (ismob(A) || solids[A])
		return TRUE
	var/list/pic = shown[A]
	if (pic && pic[FREE_PIC_STANDS])
		return TRUE
	var/turf/T = get_turf(A)
	return !!length(raised[T]?[2])

/// Returns what is drawn on the ground under screen pixel (sx, sy), as hill_spot() does, or null when that is no tile. Pixels count from 1 at the lower left of the whole view.
/datum/free_view/proc/hill_under(sx, sy)
	var/datum/orbit_map_turn/T = owner.orbit_map_turn
	if (!T || !centre)
		return null
	var/list/V = getviewsize(owner.view)
	var/off = off_quarter(bearing_now())
	var/list/cam = T.camera()
	var/list/shift = free_view_screen_offset(cam[1], cam[2], quarter)
	// The middle of the view from the middle of the player's tile, as the screen's quarter lies.
	var/mid_x = shift[1] + (V[1] % 2 ? 0 : -16)
	var/mid_y = shift[2] + (V[2] % 2 ? 0 : -16)
	return hill_hit(sx - 0.5 - V[1] * 16, sy - 0.5 - V[2] * 16 + view_storey * TILT_STOREY + view_ground, off, owner.view_squash, mid_x, mid_y)

/// Returns what is drawn on the ground across pixels to the right and up pixels up from the middle of the view, as hill_spot() does, or null. The middle lies mid_x, mid_y from the middle of the player's tile, as the screen's quarter has it.
/datum/free_view/proc/hill_hit(across, up, off, squash, mid_x = 0, mid_y = 0)
	var/c = cos(off)
	var/s = sin(off)
	// Along the ground from the viewer's side, to where it first comes up to that height on the screen.
	var/was = null
	var/list/before = null
	for (var/row = (up - TILT_HILL_MOST) / squash to (up + TILT_HILL_MOST) / squash + HILL_STRIDE step HILL_STRIDE)
		var/gx = across * c + row * s + mid_x
		var/gy = row * c - across * s + mid_y
		var/list/world_at = free_view_screen_offset(gx, gy, (360 - quarter) % 360)
		var/list/at = hill_spot(world_at[1], world_at[2])
		var/now = at ? row * squash + at[4] - up : null
		if (at && now >= 0)
			if (isnull(was) || now - was <= 0)
				return at
			// The two looks lie either side of it: the nearer one to it is right, or the point between them.
			var/share = -was / (now - was)
			var/list/found = hill_spot(before[1] + (world_at[1] - before[1]) * share, before[2] + (world_at[2] - before[2]) * share)
			return found || at
		was = now
		before = world_at
	return null

/// Returns what lies x and y pixels from the middle of the player's tile, as list(turf, pixels from its west edge, pixels from its south edge, how high it is), or null past the edge of the map.
/datum/free_view/proc/hill_spot(x, y)
	var/dx = round((x + 16) / 32)
	var/dy = round((y + 16) / 32)
	var/turf/T = locate(centre.x + dx, centre.y + dy, centre.z)
	if (!T)
		return null
	var/in_x = x + 16 - dx * 32
	var/in_y = y + 16 - dy * 32
	var/list/C = hill_corners(T)
	var/fx = in_x / 32
	var/fy = in_y / 32
	return list(T, in_x, in_y, (C[1] * (1 - fx) + C[2] * fx) * (1 - fy) + (C[3] * (1 - fx) + C[4] * fx) * fy)

/// Returns what the player points at at screen pixel (sx, sy), the client having reported object, as orbit_map_turn_resolve() does, or null to go by the client.
/datum/free_view/proc/hill_pointed(atom/object, sx, sy)
	if (!hills.len || !isatom(object) || (!isturf(object) && !isturf(object.loc)) || hill_stands(object))
		return null
	var/list/at = hill_under(sx, sy)
	if (!at)
		return null
	var/turf/T = at[1]
	var/turf/reported = get_turf(object)
	if (T == reported && abs(at[4]) < HILL_NEAR / 3)
		return null // near enough where the client has it
	var/atom/target = T
	var/list/hidden = owner.los_presenter ? owner.los_presenter.images : null
	for (var/atom/movable/A in T) // any storey
		if (!A.mouse_opacity || !A.alpha || A.invisibility > owner.mob.see_invisible || A.plane >= CHAT_PLANE || (hidden && hidden[A]) || hill_stands(A))
			continue
		// The client goes by a thing's picture; here it is near enough to its middle.
		if (abs(at[2] - 16 - A.pixel_x) > HILL_NEAR || abs(at[3] - 16 - A.pixel_y) > HILL_NEAR)
			continue
		if (target == T || A.plane > target.plane || (A.plane == target.plane && A.layer >= target.layer))
			target = A
	return list("verdict" = "neither", "seen" = T, "flat" = reported, "target" = target, "moved" = TRUE, "icon_x" = clamp(round(at[2]) + 1, 1, 32), "icon_y" = clamp(round(at[3]) + 1, 1, 32))

/datum/orbit_map_turn/free/pointer(atom/object, sx, sy)
	var/datum/free_view/V = owner?.free_view
	return V?.hills.len && isnum(sx) && isnum(sy) ? V.hill_pointed(object, sx, sy) : ..()

/// Returns what is under the pointer, the client having reported object with params: the same, except on a hill in the tilted view.
/client/proc/pointed_on_hill(atom/object, params)
	if (!free_view?.hills.len || !params)
		return object
	var/list/point = hud_mouse_pixels(params)
	var/list/found = point ? free_view.hill_pointed(object, point[1], point[2]) : null
	return found ? found["target"] : object

#undef HILL_RESCAN
#undef HILL_REBASE
#undef HILL_WALK
#undef HILL_OVERLAP
#undef HILL_TWIST
#undef HILL_STEEP
#undef HILL_ROWS
#undef HILL_FILTER
#undef HILL_STRIDE
#undef HILL_NEAR
#undef HILL_KEY
#undef HILL_PIECES
#undef HILL_AGAIN
