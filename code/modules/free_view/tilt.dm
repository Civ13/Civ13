// The 2.5D view: the ground squashed as if seen from above at an angle, with walls, upper floors and roofs raised off it.
//
// It is the turned view (free_view.dm) with one more step on the ground's planes: after the turn they are squashed to
// client.view_squash of their height. With P for the two together, what stands is given the inverse of P about its foot
// (free_view_upright()), and everything raised is raised by the inverse of P times (0, height): a height is a distance up
// the screen, so it can't be a pixel offset, which the planes would turn and squash. A wall's side is a picture whose width
// lies along the tile's edge and whose height goes up the screen, so it stays joined to the ground at every angle.
// Those matrices are for a plane that turns with the ground; straight.dm makes them into ones for a plane that doesn't.
//
// Everything with a height is on a plane of its own (TILT_PLANE), ordered by how near the viewer it is (view_depth_layer()).
// That plane is over the light, which lies flat on the ground and would light a wall by the tile behind it, so each picture
// takes the colour of the light on its own tile, and a wall's side that of the tile it faces (tile_light()).

#define TILT_LAYER 5
#define TILT_ROWS 60 // most rows from the middle that are kept in order
#define TILT_STUB 8 // pixels left of a wall that is cut away in front of the player
#define TILT_DARK 38 // how bright the block in place of a tile that is out of sight is, of 255
#define TILT_RESCAN 60 // deciseconds a tile's walls and floors are kept for
#define TILT_HALL 20 // tiles to the walls round a hall that is open to its roof
#define TILT_HALL_STOREYS 4 // and the most storeys of galleries seen across it
#define TILT_GALLERY 10 // tiles the floor of such a hall goes on under its galleries,
#define TILT_HALL_KEPT 600 // and deciseconds that is kept for
#define TILT_BRIDGE 3 // tiles to the open on both sides of somebody who stands under a walkway across it
#define TILT_CUT 4 // rows in front of the player in which a building or wall of one storey hides them,
#define TILT_CUT_STOREYS 3 // and the storeys more that are looked for, at TILT_CUT_MORE rows each
#define TILT_CUT_MORE 3
#define TILT_PANE 38 // pixels a window is tall in its wall,
#define TILT_SILL 11 // which begins this far up
#define TILT_RUN 40 // tiles a wall is cut away along
#define TILT_SIDE 0.25 // how far a side must face the viewer to count, as the sine of its angle
#define TILT_AJAR 7 // where tilt_site() has the open doors
// Places in a raised tile's record.
#define TILT_UNSEEN -1
#define TILT_SEEN 1
#define TILT_REC_KEY 1
#define TILT_REC_PIECES 2 // list(list(image, side, up, layer part, storey)); side "laid" is a flat floor with a picture of its own

#define TILT_REC_MARKS 3 // what they were made from (site_marks())
#define TILT_REC_AGE 4 // how often its tile was read since without a change
#define TILT_REC_CUT 5 // what it was cut away from (tilt_cut())
#define TILT_REMAKE 4 // and after how many of those they are made again all the same, for the light at their corners

/// How much of its height the ground is drawn at: 1 looks straight down.
/client/var/tmp/view_squash = 1

/// Returns the layer of a picture of A on a tilted screen whose top is at bearing: farther rows first, then lower storeys, then part. zero is the depth (view_depth_key()) that lies in the middle of the layers.
/proc/view_depth_layer(atom/A, bearing, storey = 0, part = 0, zero = 0)
	. = TILT_LAYER + clamp(view_depth_key(A, bearing) - zero, -TILT_ROWS, TILT_ROWS) * TILT_ROW + storey * TILT_LEVEL + part * TILT_PART
	if (part >= TILT_THINGS)
		. += clamp(creature_depth_true_layer(A) - TURF_LAYER, 0, 5) * TILT_PART * 0.15

/datum/free_view
	var/list/raised = list() // turf = list(TILT_REC_...), the walls, upper floors and roofs drawn
	var/list/raised_blanks = list() // turf = list(atom = blank override image) or FALSE when none, kept across quarter crossings
	var/list/raised_blanks_inv = list() // turf = see_invisible value raised_blanks[turf] was built for
	var/list/raised_blanks_los = list() // turf = los_presenter.last_refresh value raised_blanks[turf] was built for
	var/list/solids = list() // thing = list(its look, what else its shape goes by, its pieces), the furniture with a shape (solid.dm)
	var/list/solid_adj = list() // atom = cached neighbour key suffix for solid_look(), kept across quarter crossings
	var/list/scanned = list() // turf = when its walls and floors are to be read again
	var/list/stamps = list() // turf = what its walls and floors looked like when they were last read (site_stamp())
	var/list/marks = list() // turf = a number that is another one each time that changes
	var/mark_last = 0
	var/list/sites = list() // turf = what tile_parts() reads there, where a tile has any walls, upper floors or roof, seen or not
	var/cuts_by = null // what decided those
	var/cuts_moved = FALSE // whether that has changed at this look
	var/list/cuts = list() // turf = the storey it is cut away from, as of the last look
	var/list/cut_whole = list() // buildings and walls that would hide the player = TRUE
	var/list/cut_own = list() // the building the player is in, or those round their hall = TRUE
	var/list/near_ways = list() // the sides of a tile that face the viewer
	var/list/hall_rows = list() // row or column = where the open floor of the player's hall begins and ends in it, as of the last look
	var/turf/hall_rows_centre = null // centre that hall_rows was cached for
	var/list/hall_floor = list() // the floor of that hall, open or under a gallery (read_hall())
	var/list/hall_spans = list() // "x5" or "y5" = the first and the last tile of it in that column or row
	var/hall_read = 0 // when it was found
	var/datum/side_view/reader = null // owned
	var/raised_for = null // the bearing and middle the pieces were last ordered for
	var/list/lights = list() // turf = the colour of its light, as of the last look
	var/lights_at = 0 // when that was
	var/lights_sky_changed_at = 0 // when daylight last changed
	var/lights_sky = null // and the daylight then
	var/day_red = null // and how much of each colour full daylight has
	var/day_green = 0
	var/day_blue = 0
	var/list/shade_corners = list() // quarter and side = piece_corners()
	var/list/floors_up = list() // floor = whether it is one laid on an upper storey, kept for one look
	var/turf/raised_from = null // where the player stood when walls and roofs were last gone over
	var/in_hall = FALSE // whether they are in an indoor hall that is open to its roof
	var/hall_top = 0 // the highest storey of the galleries that they see across that hall from its floor, or 0
	var/view_storey = 0 // the storey the player stands on
	var/view_ceiling = 1 // and the next one up that has a floor or roof over them
	var/list/raised_sets = null // cached matrices for run_raised() for raised_sets_angles
	var/list/raised_sets_angles = null
	var/list/upright_sets = null // cached matrices for run_upright() for upright_sets_angles
	var/list/upright_sets_angles = null
	var/hall_hide_rev = 0
	var/frustum_active = FALSE
	var/frustum_key = null
	var/frustum_cx = 0
	var/frustum_cy = 0
	var/frustum_inner_r2 = -1
	var/frustum_hw = 0
	var/frustum_ht_top = 0
	var/frustum_ht_bot = 0
	var/list/frustum_vecs = null // list(list(sin, cos, cx, cy), ...)
	var/list/frustum_tile_in = null // turf = TRUE/FALSE cached ground-level frustum result for frustum_key
	var/list/frustum_culled = null // turf = contents.len + 1 for clean out-of-frustum tiles in look_over()

/datum/free_view/proc/sync_plane_masters()
	if (owner && planes.len)
		draw()

/datum/free_view/proc/raised_sets_for(list/angles)
	if (raised_sets_angles != angles)
		raised_sets_angles = angles
		raised_sets = list()
	return raised_sets

/datum/free_view/proc/upright_sets_for(list/angles)
	if (upright_sets_angles != angles)
		upright_sets_angles = angles
		upright_sets = list()
	return upright_sets

/// Returns how far up the screen A stands off the ground.
/datum/free_view/proc/lift_of(atom/A)
	return owner.view_squash == 1 ? 0 : TILT_FOOT + hill_lift(A) + free_view_storey(A) * TILT_STOREY + A.view_flies() + tilt_on_table(A) + tilt_on_seat(A) + tilt_on_deck(A) + tilt_hang(A) + on_climb(A) - tilt_in_pit(A)

/// Returns the layer of a picture of A on this screen.
/datum/free_view/proc/tilt_layer(atom/A, storey, part)
	if (depth_trig_for != depth_bearing)
		depth_trig_for = depth_bearing
		depth_sin = sin(depth_bearing)
		depth_cos = cos(depth_bearing)
	. = TILT_LAYER + clamp(-(A.x * depth_sin + A.y * depth_cos) - depth_zero, -TILT_ROWS, TILT_ROWS) * TILT_ROW + storey * TILT_LEVEL + part * TILT_PART
	if (part >= TILT_THINGS)
		var/own_layer = A.layer
		if (ismob(A))
			var/mob/M = A
			if (M.creature_depth_hidden && own_layer == FLOAT_LAYER)
				own_layer = M.creature_depth_layer_kept
			. += order_inside(M, depth_sin, depth_cos)
		. += clamp(own_layer - TURF_LAYER, 0, 5) * TILT_PART * 0.15
		if (ismovable(A))
			var/atom/movable/AM = A
			if (AM.bound_width > 32 || AM.bound_height > 32)
				. += (max(0, (1 - AM.bound_width / 32) * depth_sin) + max(0, (1 - AM.bound_height / 32) * depth_cos)) * TILT_ROW
	if (swung_rows?[A])
		. += swung_nearer(A) * TILT_ROW

/// Takes the raised pieces off the player. With crossing, what the tiles were found to have on them is kept: it is the same from every side.
/datum/free_view/proc/clear_raised(crossing = FALSE)
	clear_covers()
	climbs = list()
	raised_sets_angles = null
	if (!crossing)
		scanned = list()
		stamps = list()
		marks = list()
		sites = list()
		solid_adj = list()
		lights = list()
		frustum_key = null
		frustum_tile_in = null
		frustum_culled = null
		if (owner && raised_blanks.len)
			var/list/bgone = list()
			for (var/turf/T as anything in raised_blanks)
				var/list/blist = raised_blanks[T]
				if (islist(blist))
					for (var/atom/A as anything in blist)
						bgone += blist[A]
			if (bgone.len)
				owner.images -= bgone
		raised_blanks = list()
		raised_blanks_inv = list()
		raised_blanks_los = list()
	if (!raised.len && !solids.len)
		return
	if (crossing)
		// Keep non-fading raised pieces and solids alive into look_over(TRUE)/look_raised() so raised_keep()/solid_keep() reuse images across quarter crossings instead of destroying and resending thousands of images.
		if (owner && fades.len)
			var/list/fgone = list()
			for (var/atom/A as anything in solids.Copy())
				var/has_fade = FALSE
				for (var/list/piece as anything in solids[A][3])
					if (fades[piece[1]])
						has_fade = TRUE
						break
				if (has_fade)
					for (var/list/piece as anything in solids[A][3])
						fgone += piece[1]
					solids -= A
			for (var/turf/T as anything in raised.Copy())
				var/has_fade = FALSE
				for (var/list/piece as anything in raised[T][TILT_REC_PIECES])
					if (fades[piece[1]])
						has_fade = TRUE
						break
				if (has_fade)
					for (var/list/piece as anything in raised[T][TILT_REC_PIECES])
						fgone += piece[1]
					raised -= T
			if (fgone.len)
				owner.images -= fgone
		settled = list()
		carried_light = list()
		raised_for = null
		return
	if (owner)
		var/list/gone = list()
		for (var/atom/A as anything in solids)
			for (var/list/piece in solids[A][3])
				gone += piece[1]
		for (var/turf/T in raised)
			for (var/list/piece in raised[T][TILT_REC_PIECES])
				gone += piece[1]
		if (gone.len)
			owner.images -= gone
	raised = list()
	solids = list()
	settled = list()
	carried_light = list()
	raised_for = null

/// Returns the colour of the light on turf T now, white where nothing shades it.
/datum/free_view/proc/tile_light(turf/T)
	if (!T)
		return "#ffffff"
	. = lights[T]
	if (.)
		return
	. = tilt_light(T)
	lights[T] = .

/// Works out the colour of the light on turf T: the mean of its four corners, with the daylight the client adds itself.
/proc/tilt_light(turf/T)
	var/atom/movable/lighting_overlay/O = T.lighting_overlay
	var/list/M = O ? O.color : null
	var/plain = T.plain_daylight()
	if (!plain && (!islist(M) || M.len < 15))
		return "#ffffff"
	var/red = plain ? 0 : (M[1] + M[5] + M[9] + M[13]) / 4
	var/green = plain ? 0 : (M[2] + M[6] + M[10] + M[14]) / 4
	var/blue = plain ? 0 : (M[3] + M[7] + M[11] + M[15]) / 4
	if (plain || daylight_on_client())
		var/day = daylight_lum(T.get_window_coeff())
		var/list/sun = sun_daylight_tint()
		red += sun ? day * sun[1] : day
		green += sun ? day * sun[2] : day
		blue += sun ? day * sun[3] : day
	// In whole steps, so a flicker too small to see sends nothing.
	return rgb(round(clamp(red, 0, 1) * 255, 5), round(clamp(green, 0, 1) * 255, 5), round(clamp(blue, 0, 1) * 255, 5))

/// Returns which corners of its tile (get_corner()) a raised piece on side runs between: its picture's lower left, lower right, upper left and upper right. A wall's side has only the two along its foot.
/datum/free_view/proc/piece_corners(side)
	var/list/at
	switch (side)
		if ("laid")
			return list(3, 2, 4, 1) // turned with the ground
		if ("front")
			at = list(3, 2)
		if ("left")
			at = list(4, 3)
		if ("right")
			at = list(2, 1)
		if ("back")
			at = list(1, 4)
		else
			at = list(3, 2, 4, 1)
	for (var/k = 1 to at.len)
		at[k] = (at[k] - 1 + quarter / 90) % 4 + 1
	return at

var/global/list/tilt_rgb_norm = null // lazy: "#rrggbb" = list(r/255, g/255, b/255)

/// Returns the colour matrix that draws a raised piece (raised_piece()) in the light of its tile's corners. Tiles share those, so the light runs on from one piece to the next without a step.
/datum/free_view/proc/piece_shade(list/piece)
	var/image/I = piece[1]
	var/turf/T = isturf(I.loc) ? I.loc : get_turf(I.loc)
	var/turf/lit_by = piece[8]
	LAZYINITLIST(tilt_rgb_norm)
	var/cname = piece[7]
	var/list/norm = tilt_rgb_norm[cname]
	if (!norm)
		var/list/colour = rgb2num(cname)
		norm = list(colour[1] / 255, colour[2] / 255, colour[3] / 255)
		tilt_rgb_norm[cname] = norm
	var/red = norm[1]
	var/green = norm[2]
	var/blue = norm[3]
	var/plain = lit_by && lit_by.plain_daylight()
	// On streamed ground a wall may have no light of its own beside a room tile that a lamp has reached: what it lacks is daylight.
	var/bare = plain || (T && T.plain_daylight())
	if (!T || !lit_by || (!plain && (!lit_by.lighting_overlay || (!bare && !T.corner_ne))))
		return list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,1, red,green,blue,0)
	var/key = "[quarter][piece[2]]"
	var/list/at = shade_corners[key]
	if (!at)
		at = piece_corners(piece[2])
		shade_corners[key] = at
	if (isnull(day_red))
		look_day()
	var/day = lit_by.get_window_coeff()
	var/dr = day * day_red
	var/dg = day * day_green
	var/db = day * day_blue
	// The light at the corners of the picture, up to 1, as red, green and blue (unrolled to avoid 3-5 temporary list allocations per piece).
	var/datum/lighting_corner/C
	var/r
	var/g
	var/b
	var/share
	var/k1 = at[1]
	C = k1 == 1 ? T.corner_ne : (k1 == 2 ? T.corner_se : (k1 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l1 = max(0, r) * share * red
	var/l2 = max(0, g) * share * green
	var/l3 = max(0, b) * share * blue
	var/k2 = at[2]
	C = k2 == 1 ? T.corner_ne : (k2 == 2 ? T.corner_se : (k2 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l4 = max(0, r) * share * red
	var/l5 = max(0, g) * share * green
	var/l6 = max(0, b) * share * blue
	// The picture's red grows to the right, its green upward, and its blue is the two multiplied. What lies on the piece resets the colours but takes on whatever this does with opacity, so that row stays plain.
	if (at.len == 2)
		return list(l4 - l1, l5 - l2, l6 - l3, 0, 0,0,0,0, 0,0,0,0, 0,0,0,1, l1, l2, l3, 0)
	var/k3 = at[3]
	C = k3 == 1 ? T.corner_ne : (k3 == 2 ? T.corner_se : (k3 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l7 = max(0, r) * share * red
	var/l8 = max(0, g) * share * green
	var/l9 = max(0, b) * share * blue
	var/k4 = at[4]
	C = k4 == 1 ? T.corner_ne : (k4 == 2 ? T.corner_se : (k4 == 3 ? T.corner_sw : T.corner_nw))
	r = C ? C.lum_r + dr : (bare ? dr : 1)
	g = C ? C.lum_g + dg : (bare ? dg : 1)
	b = C ? C.lum_b + db : (bare ? db : 1)
	share = 1 / max(1, r, g, b)
	var/l10 = max(0, r) * share * red
	var/l11 = max(0, g) * share * green
	var/l12 = max(0, b) * share * blue
	return list(l4 - l1, l5 - l2, l6 - l3, 0, l7 - l1, l8 - l2, l9 - l3, 0,\
		l1 + l10 - l4 - l7, l2 + l11 - l5 - l8, l3 + l12 - l6 - l9, 0, 0,0,0,1, l1, l2, l3, 0)

/// Takes up the colour of full daylight now.
/datum/free_view/proc/look_day()
	var/day = daylight_lum()
	var/list/sun = sun_daylight_tint()
	day_red = sun ? day * sun[1] : day
	day_green = sun ? day * sun[2] : day
	day_blue = sun ? day * sun[3] : day

/// Returns colour as it looks in light.
/proc/tilt_lit(colour, light)
	if (light == "#ffffff")
		return colour
	if (!colour || colour == "#ffffff")
		return light
	if (!istext(colour))
		return colour
	var/list/C = rgb2num(colour)
	var/list/L = rgb2num(light)
	return rgb(C[1] * L[1] / 255, C[2] * L[2] / 255, C[3] * L[3] / 255)

/// Puts the light of now on everything that stands on this screen.
/datum/free_view/proc/look_light()
	var/sky = "[time_of_day]"
	if (daylight_on_client())
		sky += json_encode(sun_daylight_tint())
	var/list/changed = carried_light
	carried_light = list()
	// Every tile afresh when the daylight changes, and now and then for what else lets it in; between, those whose own light has.
	var/afresh = sky != lights_sky || !(looks % 20)
	if (sky != lights_sky)
		lights_sky_changed_at = world.time
	lights_sky = sky
	look_day()
	for (var/turf/T as anything in lights)
		var/atom/movable/lighting_overlay/O = T.lighting_overlay
		if (!afresh && (!O || O.changed_at < lights_at))
			continue
		var/now = tilt_light(T)
		if (now != lights[T])
			lights[T] = now
			changed[T] = TRUE
	lights_at = world.time
	if (changed.len)
		for (var/turf/T as anything in raised)
			light_pieces(raised[T][TILT_REC_PIECES], changed)
		for (var/atom/A as anything in solids)
			if (isturf(A.loc) && !changed[A.loc] && !order_is_wide(A))
				continue
			light_pieces(solids[A][3], changed)
		for (var/atom/A as anything in shown)
			if (shown[A][FREE_PIC_STANDS] && changed[A.loc])
				relight(A, shown[A], A.loc)
	for (var/mob/M in creatures)
		var/image/I = creatures[M]
		var/light = creature_light(M)
		if (I.color != light)
			I.color = light

/// Returns the light that creature M is drawn in on this screen: that of its tile.
/datum/free_view/proc/creature_light(mob/M)
	var/turf/T = isturf(M.loc) ? M.loc : get_turf(M)
	return T ? (lights[T] || tile_light(T)) : "#ffffff"

/// Gives everything that stands on a tilted screen the light the ground has just been given, which the client puts on the ground by itself. At the next look it would come up to a third of a second later.
/proc/tilt_lights_settled()
	for (var/client/C in clients)
		var/datum/free_view/V = C.free_view
		if (V && C.view_squash != 1 && V.lights.len)
			V.look_light()

/// Puts the light of now on those of these pieces that take it from a tile in changed.
/datum/free_view/proc/light_pieces(list/pieces, list/changed)
	for (var/list/piece as anything in pieces)
		if (!piece[7] || !changed[piece[8]])
			continue
		var/light = lights[piece[8]]
		piece[9] = light
		var/image/I = piece[1]
		if (piece.len > 9)
			I.color = tilt_lit(piece[7], light)
			continue
		tilt_shade(I, piece_shade(piece))
		var/list/laid = tilt_laid(I)
		if (piece[2] != "laid" && laid.len)
			// A door or window in a wall (an opening overlay has no icon of its own; wall texture overlays do).
			var/list/over = I.overlays.Copy()
			var/mutable_appearance/M = new(over[over.len])
			if (M.blend_mode != BLEND_MULTIPLY && !M.icon) // what the wall is built of is lit with it
				M.color = light
				over[over.len] = M
				I.overlays = over

/// Returns the matrix of a raised piece on ground turned off by off degrees: side is "top" (flat, up pixels up), or "front", "left" or "right" (that side of the tile, from up to up + tall pixels).
/proc/tilt_matrix(side, off, squash, up, tall)
	// One pixel up the screen, on the ground's plane.
	var/qx = sin(off) / squash
	var/qy = cos(off) / squash
	if (side == "top")
		return matrix(1, 0, up * qx, 0, 1, up * qy)
	var/k = tall / 32
	var/mid = up + tall / 2
	switch (side)
		if ("back")
			return matrix(-1, k * qx, mid * qx, 0, k * qy, mid * qy + 16)
		if ("left")
			return matrix(0, k * qx, mid * qx - 16, -1, k * qy, mid * qy)
		if ("right")
			return matrix(0, k * qx, mid * qx + 16, 1, k * qy, mid * qy)
	return matrix(1, k * qx, mid * qx, 0, k * qy, mid * qy - 16)

/// Runs piece through angles, each lasting each. sets keeps the matrices the pieces share.
/datum/free_view/proc/run_raised(list/piece, list/angles, each, list/sets)
	if (run_later || !piece[8]) // one that only hides a thing (blank_piece()) shows nothing
		return
	if ((piece.len > 9 ? swings.len : swing_tiles.len) && run_swinging(piece, angles, each))
		return
	var/image/I = piece[1]
	if (piece.len == 9)
		if (leaning_tiles.len && !isturf(I.loc))
			var/lean = leaning_tiles[get_turf(I.loc)]
			if (lean)
				run_leaning(piece, lean, angles, each)
				return
		if (piece[2] == "back")
			if (I.alpha)
				I.alpha = 0 // of a vehicle that lies square again
			return
		if (ismovable(I.loc) && I.alpha != 255)
			I.alpha = 255
	var/key = piece.len > 9 ? piece[2] : "[piece[2]],[piece[3]],[piece[4]]"
	var/list/M = sets[key]
	if (!M)
		M = list()
		for (var/k = 1 to angles.len)
			var/tip = tip_of(k)
			var/up = piece[3] * tip
			var/tall = piece[4] * max(tip, 0.01) // a face with no height at all has no matrix
			if (piece[2] == "laid")
				// Turned to lie as it does in the world.
				var/matrix/laid = matrix()
				laid.Turn(-quarter)
				M += laid * tilt_matrix("top", angles[k], squash_at(k), up, 0)
			else
				M += piece.len > 9 ? tilt_face_matrix(piece[10], angles[k], squash_at(k), up, tall) : tilt_matrix(piece[2], angles[k], squash_at(k), up, tall)
		sets[key] = M
	// From indoors, the storeys over the player were not there in the flat view.
	var/list/alphas = null
	if (tips)
		if (piece[6] > view_storey && cut_own.len)
			alphas = tip_fade()
		else if (piece.len > 9)
			alphas = tip_shapes()
	if (alphas || (fades.len && fades[I]))
		tilt_gather(I)
	else if (I.appearance_flags & KEEP_TOGETHER)
		tilt_part(I)
	run_shown(I, M, angles, each, alphas)

/datum/free_view/proc/draw_raised(list/angles, each)
	var/list/sets = raised_sets_for(angles)
	if (straight && !tips && !run_later && !swings.len && !swing_tiles.len && !leaning_tiles.len && !climb_ends && !vehicle_offset_riders.len)
		draw_raised_fast(angles, each, sets)
		for (var/image/I as anything in leaving)
			run_raised(leaving[I], angles, each, sets)
		draw_covers(angles, each)
		return
	for (var/turf/T as anything in raised)
		for (var/list/piece as anything in raised[T][TILT_REC_PIECES])
			if (piece[8])
				run_raised(piece, angles, each, sets)
	for (var/atom/A as anything in solids)
		for (var/list/piece as anything in solids[A][3])
			if (piece[8])
				run_raised(piece, angles, each, sets)
	for (var/image/I as anything in leaving)
		run_raised(leaving[I], angles, each, sets)
	draw_covers(angles, each)

/// Fast straight-plane draw loop for static raised walls/floors/solids: hoists leg invariants and per-turf coordinates out of the per-piece loop, skipping run_raised()/run_shown() dispatch.
/datum/free_view/proc/draw_raised_fast(list/angles, each, list/sets)
	var/list/grounds = straight_grounds(angles)
	var/list/steps = order_angles == angles ? order_steps_row : order_through_row(angles)
	var/n = angles.len
	var/const_each = isnum(each)
	var/first_t = n >= 2 ? (const_each ? each : free_view_step_time(each, 1)) : 0
	var/t2 = n >= 3 ? (const_each ? each : free_view_step_time(each, 2)) : 0
	var/sx = straight_x
	var/sy = straight_y
	var/q = quarter
	var/ox = order_x
	var/oy = order_y
	var/list/shift = order_shift
	var/s1x = shift ? shift[1] : 0
	var/s1y = shift ? shift[2] : 0
	var/s1c = shift ? shift[3] : 0
	var/list/S1 = steps ? steps[1] : null
	var/list/S2 = steps && n >= 2 ? steps[2] : null
	var/list/S3 = steps && n >= 3 ? steps[3] : null
	var/has_fades = fades.len > 0
	var/list/gm_map = list()
	var/matrix/G1 = grounds[1]
	var/g1_7 = G1.a - 1
	var/g1_8 = G1.b
	var/g1_9 = G1.d
	var/g1_10 = G1.e - 1
	var/g2_7 = 0
	var/g2_8 = 0
	var/g2_9 = 0
	var/g2_10 = 0
	var/g3_7 = 0
	var/g3_8 = 0
	var/g3_9 = 0
	var/g3_10 = 0
	if (n >= 2)
		var/matrix/G2 = grounds[2]
		g2_7 = G2.a - 1
		g2_8 = G2.b
		g2_9 = G2.d
		g2_10 = G2.e - 1
	if (n >= 3)
		var/matrix/G3 = grounds[3]
		g3_7 = G3.a - 1
		g3_8 = G3.b
		g3_9 = G3.d
		g3_10 = G3.e - 1
	for (var/turf/T as anything in raised)
		var/list/pieces = raised[T][TILT_REC_PIECES]
		if (!pieces.len)
			continue
		var/tx = T.x * 32 - sx
		var/ty = T.y * 32 - sy
		var/tfx
		var/tfy
		switch (q)
			if (90)
				tfx = -ty
				tfy = tx
			if (180)
				tfx = -tx
				tfy = -ty
			if (270)
				tfx = ty
				tfy = -tx
			else
				tfx = tx
				tfy = ty
		var/tox1 = g1_7 * tfx + g1_8 * tfy
		var/toy1 = g1_9 * tfx + g1_10 * tfy
		var/tox2 = n >= 2 ? (g2_7 * tfx + g2_8 * tfy) : 0
		var/toy2 = n >= 2 ? (g2_9 * tfx + g2_10 * tfy) : 0
		var/tox3 = n >= 3 ? (g3_7 * tfx + g3_8 * tfy) : 0
		var/toy3 = n >= 3 ? (g3_9 * tfx + g3_10 * tfy) : 0
		var/t_shift = shift ? (T.x * s1x + T.y * s1y + s1c) * TILT_ROW : 0
		var/tdx = T.x - ox
		var/tdy = T.y - oy
		var/l1 = S1 ? (tdx * S1[1] + tdy * S1[2]) : 0
		var/l2 = S2 ? (tdx * S2[1] + tdy * S2[2]) : 0
		var/l3 = S3 ? (tdx * S3[1] + tdy * S3[2]) : 0
		var/layer_moves = steps && (abs(l2 - l1) > 0.00001 || (n >= 3 && abs(l3 - l2) > 0.00001))
		for (var/list/piece as anything in pieces)
			if (!piece[8])
				continue
			var/image/free_view_picture/I = piece[1]
			var/atom/A = I.loc
			if (A != T || I.plane != TILT_PLANE || I.trip || (has_fades && fades[I]))
				run_raised(piece, angles, each, sets)
				continue
			var/plen = piece.len
			if (plen == 9 && piece[2] == "back")
				if (I.alpha)
					I.alpha = 0
				continue
			if ((has_fades || I.faced) && (I.appearance_flags & KEEP_TOGETHER))
				tilt_part(I)
			var/key = I.tilt_key || (plen > 9 ? piece[2] : "[piece[2]],[piece[3]],[piece[4]]")
			var/list/gm = gm_map[key]
			if (!gm)
				var/list/M = sets[key]
				if (!M)
					M = list()
					for (var/k = 1 to n)
						if (piece[2] == "laid")
							var/matrix/laid = matrix()
							laid.Turn(-q)
							M += laid * tilt_matrix("top", angles[k], owner.view_squash, piece[3], 0)
						else
							M += plen > 9 ? tilt_face_matrix(piece[10], angles[k], owner.view_squash, piece[3], piece[4]) : tilt_matrix(piece[2], angles[k], owner.view_squash, piece[3], piece[4])
					sets[key] = M
				gm = straight_gm_of(M, grounds)
				gm_map[key] = gm
			if (t_shift)
				I.layer -= t_shift
			var/list/T1 = gm[1]
			if (I.plain_pos)
				I.transform = matrix(T1[1], T1[2], T1[3] + tox1, T1[4], T1[5], T1[6] + toy1)
				if (n == 3)
					var/list/T2 = gm[2]
					var/list/T3 = gm[3]
					if (layer_moves)
						var/base_layer = I.layer
						I.layer = base_layer - l1
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + tox2, T2[4], T2[5], T2[6] + toy2), layer = base_layer - l2, time = first_t)
						animate(transform = matrix(T3[1], T3[2], T3[3] + tox3, T3[4], T3[5], T3[6] + toy3), layer = base_layer - l3, time = t2)
					else
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + tox2, T2[4], T2[5], T2[6] + toy2), time = first_t)
						animate(transform = matrix(T3[1], T3[2], T3[3] + tox3, T3[4], T3[5], T3[6] + toy3), time = t2)
				else if (n >= 2)
					if (layer_moves)
						var/base_layer = I.layer
						I.layer = base_layer - l1
						var/list/T2 = gm[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + tox2, T2[4], T2[5], T2[6] + toy2), layer = base_layer - l2, time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							var/list/Sk = steps[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * tfx + Tk[8] * tfy, Tk[4], Tk[5], Tk[6] + Tk[9] * tfx + Tk[10] * tfy), layer = base_layer - (tdx * Sk[1] + tdy * Sk[2]), time = const_each ? each : free_view_step_time(each, k - 1))
					else
						var/list/T2 = gm[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + tox2, T2[4], T2[5], T2[6] + toy2), time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * tfx + Tk[8] * tfy, Tk[4], Tk[5], Tk[6] + Tk[9] * tfx + Tk[10] * tfy), time = const_each ? each : free_view_step_time(each, k - 1))
				continue
			var/fx = tfx
			var/fy = tfy
			if (I.pixel_x || I.pixel_y || I.pixel_w || I.pixel_z || isnull(I.icon_dx) || I.icon_dx || I.icon_dy)
				var/ix = tx + I.pixel_x
				var/iy = ty + I.pixel_y
				var/ir = I.pixel_w
				var/iu = I.pixel_z
				if (isnull(I.icon_dx))
					if (I.icon && I.icon != 'icons/effects/tilt_ground.dmi' && I.icon != 'icons/effects/effects.dmi')
						var/list/psize = free_view_icon_size(I.icon)
						I.icon_dx = (psize[1] - 32) * 0.5
						I.icon_dy = (psize[2] - 32) * 0.5
					else
						I.icon_dx = 0
						I.icon_dy = 0
				ir += I.icon_dx
				iu += I.icon_dy
				switch (q)
					if (90)
						fx = -iy + ir
						fy = ix + iu
					if (180)
						fx = -ix + ir
						fy = -iy + iu
					if (270)
						fx = iy + ir
						fy = -ix + iu
					else
						fx = ix + ir
						fy = iy + iu
			I.transform = matrix(T1[1], T1[2], T1[3] + T1[7] * fx + T1[8] * fy, T1[4], T1[5], T1[6] + T1[9] * fx + T1[10] * fy)
			if (n == 3)
				var/list/T2 = gm[2]
				var/list/T3 = gm[3]
				if (layer_moves)
					var/base_layer = I.layer
					I.layer = base_layer - l1
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), layer = base_layer - l2, time = first_t)
					animate(transform = matrix(T3[1], T3[2], T3[3] + T3[7] * fx + T3[8] * fy, T3[4], T3[5], T3[6] + T3[9] * fx + T3[10] * fy), layer = base_layer - l3, time = t2)
				else
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), time = first_t)
					animate(transform = matrix(T3[1], T3[2], T3[3] + T3[7] * fx + T3[8] * fy, T3[4], T3[5], T3[6] + T3[9] * fx + T3[10] * fy), time = t2)
			else if (n >= 2)
				if (layer_moves)
					var/base_layer = I.layer
					I.layer = base_layer - l1
					var/list/T2 = gm[2]
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), layer = base_layer - l2, time = first_t)
					for (var/k = 3 to n)
						var/list/Tk = gm[k]
						var/list/Sk = steps[k]
						animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), layer = base_layer - (tdx * Sk[1] + tdy * Sk[2]), time = const_each ? each : free_view_step_time(each, k - 1))
				else
					var/list/T2 = gm[2]
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), time = first_t)
					for (var/k = 3 to n)
						var/list/Tk = gm[k]
						animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), time = const_each ? each : free_view_step_time(each, k - 1))
	for (var/atom/A as anything in solids)
		var/list/pieces = solids[A][3]
		if (!pieces.len)
			continue
		var/atom/movable/AM = ismovable(A) ? A : null
		if (AM && (!isturf(A.loc) || AM.step_x || AM.step_y || AM.storey_climb || AM.bound_width > 32 || AM.bound_height > 32 || isliving(A) || straight_at[A] || free_view_moved?[A]))
			for (var/list/piece as anything in pieces)
				if (piece[8])
					run_raised(piece, angles, each, sets)
			continue
		var/ax = A.x * 32 - sx + (AM ? AM.pixel_x : 0)
		var/ay = A.y * 32 - sy + (AM ? AM.pixel_y : 0)
		var/aright = AM ? AM.pixel_w : 0
		var/aup = AM ? AM.pixel_z : 0
		var/t_shift = shift ? (A.x * s1x + A.y * s1y + s1c) * TILT_ROW : 0
		var/tdx = A.x - ox
		var/tdy = A.y - oy
		var/l1 = S1 ? (tdx * S1[1] + tdy * S1[2]) : 0
		var/l2 = S2 ? (tdx * S2[1] + tdy * S2[2]) : 0
		var/l3 = S3 ? (tdx * S3[1] + tdy * S3[2]) : 0
		var/slayer_moves = steps && (abs(l2 - l1) > 0.00001 || (n >= 3 && abs(l3 - l2) > 0.00001))
		var/afx
		var/afy
		switch (q)
			if (90)
				afx = -ay + aright
				afy = ax + aup
			if (180)
				afx = -ax + aright
				afy = -ay + aup
			if (270)
				afx = ay + aright
				afy = -ax + aup
			else
				afx = ax + aright
				afy = ay + aup
		var/aox1 = g1_7 * afx + g1_8 * afy
		var/aoy1 = g1_9 * afx + g1_10 * afy
		var/aox2 = n >= 2 ? (g2_7 * afx + g2_8 * afy) : 0
		var/aoy2 = n >= 2 ? (g2_9 * afx + g2_10 * afy) : 0
		var/aox3 = n >= 3 ? (g3_7 * afx + g3_8 * afy) : 0
		var/aoy3 = n >= 3 ? (g3_9 * afx + g3_10 * afy) : 0
		for (var/list/piece as anything in pieces)
			if (!piece[8])
				continue
			var/image/free_view_picture/I = piece[1]
			if (I.loc != A || I.plane != TILT_PLANE || I.trip || (has_fades && fades[I]))
				run_raised(piece, angles, each, sets)
				continue
			if ((has_fades || I.faced) && (I.appearance_flags & KEEP_TOGETHER))
				tilt_part(I)
			var/key = I.tilt_key || piece[2]
			var/list/gm = gm_map[key]
			if (!gm)
				var/list/M = sets[key]
				if (!M)
					M = list()
					for (var/k = 1 to n)
						M += tilt_face_matrix(piece[10], angles[k], owner.view_squash, piece[3], piece[4])
					sets[key] = M
				gm = straight_gm_of(M, grounds)
				gm_map[key] = gm
			if (t_shift)
				I.layer -= t_shift
			var/list/T1 = gm[1]
			if (I.plain_pos)
				I.transform = matrix(T1[1], T1[2], T1[3] + aox1, T1[4], T1[5], T1[6] + aoy1)
				if (n == 3)
					var/list/T2 = gm[2]
					var/list/T3 = gm[3]
					if (slayer_moves)
						var/base_layer = I.layer
						I.layer = base_layer - l1
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + aox2, T2[4], T2[5], T2[6] + aoy2), layer = base_layer - l2, time = first_t)
						animate(transform = matrix(T3[1], T3[2], T3[3] + aox3, T3[4], T3[5], T3[6] + aoy3), layer = base_layer - l3, time = t2)
					else
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + aox2, T2[4], T2[5], T2[6] + aoy2), time = first_t)
						animate(transform = matrix(T3[1], T3[2], T3[3] + aox3, T3[4], T3[5], T3[6] + aoy3), time = t2)
				else if (n >= 2)
					if (slayer_moves)
						var/base_layer = I.layer
						I.layer = base_layer - l1
						var/list/T2 = gm[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + aox2, T2[4], T2[5], T2[6] + aoy2), layer = base_layer - l2, time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							var/list/Sk = steps[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * afx + Tk[8] * afy, Tk[4], Tk[5], Tk[6] + Tk[9] * afx + Tk[10] * afy), layer = base_layer - (tdx * Sk[1] + tdy * Sk[2]), time = const_each ? each : free_view_step_time(each, k - 1))
					else
						var/list/T2 = gm[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + aox2, T2[4], T2[5], T2[6] + aoy2), time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * afx + Tk[8] * afy, Tk[4], Tk[5], Tk[6] + Tk[9] * afx + Tk[10] * afy), time = const_each ? each : free_view_step_time(each, k - 1))
				continue
			if (isnull(I.icon_dx))
				if (I.icon && I.icon != 'icons/effects/tilt_ground.dmi' && I.icon != 'icons/effects/effects.dmi')
					var/list/psize = free_view_icon_size(I.icon)
					I.icon_dx = (psize[1] - 32) * 0.5
					I.icon_dy = (psize[2] - 32) * 0.5
				else
					I.icon_dx = 0
					I.icon_dy = 0
			var/ix = ax + I.pixel_x
			var/iy = ay + I.pixel_y
			var/ir = aright + I.pixel_w + I.icon_dx
			var/iu = aup + I.pixel_z + I.icon_dy
			var/fx
			var/fy
			switch (q)
				if (90)
					fx = -iy + ir
					fy = ix + iu
				if (180)
					fx = -ix + ir
					fy = -iy + iu
				if (270)
					fx = iy + ir
					fy = -ix + iu
				else
					fx = ix + ir
					fy = iy + iu
			I.transform = matrix(T1[1], T1[2], T1[3] + T1[7] * fx + T1[8] * fy, T1[4], T1[5], T1[6] + T1[9] * fx + T1[10] * fy)
			if (n == 3)
				var/list/T2 = gm[2]
				var/list/T3 = gm[3]
				if (slayer_moves)
					var/base_layer = I.layer
					I.layer = base_layer - l1
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), layer = base_layer - l2, time = first_t)
					animate(transform = matrix(T3[1], T3[2], T3[3] + T3[7] * fx + T3[8] * fy, T3[4], T3[5], T3[6] + T3[9] * fx + T3[10] * fy), layer = base_layer - l3, time = t2)
				else
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), time = first_t)
					animate(transform = matrix(T3[1], T3[2], T3[3] + T3[7] * fx + T3[8] * fy, T3[4], T3[5], T3[6] + T3[9] * fx + T3[10] * fy), time = t2)
			else if (n >= 2)
				if (slayer_moves)
					var/base_layer = I.layer
					I.layer = base_layer - l1
					var/list/T2 = gm[2]
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), layer = base_layer - l2, time = first_t)
					for (var/k = 3 to n)
						var/list/Tk = gm[k]
						var/list/Sk = steps[k]
						animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), layer = base_layer - (tdx * Sk[1] + tdy * Sk[2]), time = const_each ? each : free_view_step_time(each, k - 1))
				else
					var/list/T2 = gm[2]
					animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), time = first_t)
					for (var/k = 3 to n)
						var/list/Tk = gm[k]
						animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), time = const_each ? each : free_view_step_time(each, k - 1))

/// Runs the raised pieces of floor A, which has just begun to ride (riding.dm).
/datum/free_view/proc/raised_rides(atom/movable/A, list/angles, each)
	for (var/list/piece in raised[A.loc]?[TILT_REC_PIECES])
		var/image/I = piece[1]
		if (I.loc == A)
			run_raised(piece, angles, each, list())

/// Works out what is cut away for the player on these tiles. A look does so before it goes over the things there: those on an upper floor are shown or left out with that floor. Returns TRUE when the leg in hand was laid out anew for it.
/datum/free_view/proc/look_cut(list/tiles, bearing)
	if (!reader)
		reader = new /datum/side_view(null, null)
	var/was_storey = view_storey
	var/was_ceiling = view_ceiling
	var/was_hall = in_hall
	var/storey = own_storey()
	if (storey != view_storey)
		view_storey = storey
		draw()
		. = TRUE
	var/list/edges = tilt_inside()
	var/list/own = list()
	for (var/turf/T in edges)
		own[reader.buildings[T]] = TRUE
	in_hall = edges.len && !isnull(hall_tile())
	view_ceiling = storey + 1
	if (in_hall)
		view_ceiling = max(view_ceiling, hall_ceiling(edges))
	else
		var/list/over = reader.tile_parts(centre, 0)
		var/list/over_floors = over[3]
		while (view_ceiling < over[4] && !over_floors["[view_ceiling]"])
			view_ceiling++
	cuts_were = cuts
	cut_update(bearing, own)
	var/cut_by = "[jointext(near_ways, " ")],[view_ceiling],[in_hall],[cut_whole.len],[own.len]"
	if (cut_by != cuts_by)
		cuts_by = cut_by
		cuts_moved = TRUE
		if (view_storey != was_storey || view_ceiling != was_ceiling || in_hall != was_hall || !cuts_were || !settled.len)
			settled_for = null
		else
			// Only invalidate settled tiles whose cut height actually changed (plus cardinal neighbors for wall lights).
			for (var/turf/ST as anything in sites)
				var/ncut = tilt_cut(ST)
				if (cuts_were[ST] != ncut)
					settled -= ST
					for (var/way in cardinal)
						settled -= get_step(ST, way)
	var/was_hall_top = hall_top
	hall_look(in_hall && !storey ? min(view_ceiling - 1, TILT_HALL_STOREYS) : 0)
	var/turning = turn_time > 0 && world.time < turn_start + turn_time
	if (hall_top && (cuts_moved || hall_top != was_hall_top || !(looks % (turning ? 12 : 6))))
		hall_hide(tiles, cuts_moved || hall_top != was_hall_top)
	if (. && owner.mob.storey_climb)
		ride_passes()

/// Brings the raised pieces in line with the walls, floors and roofs around the player.
/datum/free_view/proc/look_raised(list/tiles, reach, list/angles, each)
	var/list/sets = raised_sets_for(angles)
	var/list/fresh = list()
	var/list/gone = list()
	var/list/hidden = owner.los_presenter ? owner.los_presenter.images : null
	var/order = order_key()
	var/reorder = raised_for != order
	var/list/known = list() // the buildings the player sees some part of
	var/list/unseen = list() // the tiles of buildings that are out of sight
	var/list/seen_part = null // the corners of the part of the building round the player's hall that they see, as list(west, south, east, north)
	raised_for = order
	var/see_inv = owner?.mob ? owner.mob.see_invisible : 100
	var/los_rev = owner?.los_presenter ? owner.los_presenter.last_refresh : 0
	var/blanks_sig = "[los_rev]|[hall_hide_rev]"
	var/mob/living/human/r_human = ishuman(owner?.mob) ? owner.mob : null
	var/list/loft_blanked = r_human ? r_human.loft_under_blanks : null
	var/seen_sides = sides_seen()
	for (var/turf/T in raised)
		if (get_dist(T, centre) > reach)
			for (var/list/piece in raised[T][TILT_REC_PIECES])
				gone += piece[1]
			raised -= T
	for (var/turf/T in raised_blanks)
		if (get_dist(T, centre) > reach)
			var/list/blist = raised_blanks[T]
			if (islist(blist))
				for (var/atom/A as anything in blist)
					gone += blist[A]
			raised_blanks -= T
			raised_blanks_inv -= T
			raised_blanks_los -= T
	for (var/turf/T in scanned)
		if (get_dist(T, centre) > reach)
			scanned -= T
			stamps -= T
			marks -= T
			sites -= T
	for (var/turf/T as anything in tiles)
		var/stale = world.time >= scanned[T]
		if (stale)
			read_site(T)
		var/list/had = raised[T]
		if (!sites[T] && !had)
			if (!isnull(raised_blanks[T]))
				var/list/blist = raised_blanks[T]
				if (islist(blist))
					for (var/atom/A as anything in blist)
						gone += blist[A]
				raised_blanks -= T
				raised_blanks_inv -= T
				raised_blanks_los -= T
			continue
		var/sight = hidden ? tilt_sight(T, hidden) : TILT_SEEN
		if (sight == TILT_SEEN && !isnull(reader.building_level(T)))
			known[reader.buildings[T]] = TRUE
			if (in_hall && cut_own[reader.buildings[T]])
				seen_part = seen_part ? list(min(seen_part[1], T.x), min(seen_part[2], T.y), max(seen_part[3], T.x), max(seen_part[4], T.y)) : list(T.x, T.y, T.x, T.y)
		if (sight == TILT_UNSEEN && had && had[TILT_REC_KEY] != TILT_UNSEEN)
			// Out of sight now.
			for (var/list/piece in had[TILT_REC_PIECES])
				gone += piece[1]
			raised -= T
		if (sight == TILT_UNSEEN)
			if (!isnull(raised_blanks[T]))
				var/list/blist = raised_blanks[T]
				if (islist(blist))
					for (var/atom/A as anything in blist)
						gone += blist[A]
				raised_blanks -= T
				raised_blanks_inv -= T
				raised_blanks_los -= T
			if (!isnull(reader.building_level(T)))
				unseen += T
			continue
		var/list/sp = sites[T]
		var/list/turned = swing_tiles[T]
		var/atom/movable/carrier = free_view_carrier(T)
		var/lean = carrier == T ? 0 : tilt_lean(carrier)
		var/cut = tilt_cut(T)
		if (frustum_active && !turned && !lean && carrier == T && !frustum_tile_in?[T])
			var/extra_bot = 1
			if (sp)
				var/top_s = sp[4]
				var/max_h
				if (sp[5] && cut > top_s + 1)
					max_h = (top_s + 1) * TILT_STOREY
				else if (cut == view_storey)
					max_h = view_storey * TILT_STOREY + TILT_STUB
				else
					max_h = (min(top_s, round(cut)) + 1) * TILT_STOREY
				extra_bot = max_h / (32 * owner.view_squash)
			if (!frustum_in(T.x, T.y, extra_bot))
				if (had)
					var/had_fading_f = FALSE
					if (fades.len)
						for (var/list/fp as anything in had[TILT_REC_PIECES])
							if (fades[fp[1]])
								had_fading_f = TRUE
								break
					if (!had_fading_f)
						for (var/list/piece as anything in had[TILT_REC_PIECES])
							gone += piece[1]
						raised -= T
						if (!isnull(raised_blanks[T]))
							var/list/blist_f = raised_blanks[T]
							if (islist(blist_f))
								for (var/atom/A as anything in blist_f)
									gone += blist_f[A]
							raised_blanks -= T
							raised_blanks_inv -= T
							raised_blanks_los -= T
						continue
				else
					if (!isnull(raised_blanks[T]))
						var/list/blist_f2 = raised_blanks[T]
						if (islist(blist_f2))
							for (var/atom/A as anything in blist_f2)
								gone += blist_f2[A]
						raised_blanks -= T
						raised_blanks_inv -= T
						raised_blanks_los -= T
					continue
		if (stale || isnull(raised_blanks[T]) || raised_blanks_inv[T] != see_inv || raised_blanks_los[T] != blanks_sig)
			raised_blanks_sync(T, see_inv, blanks_sig, hidden, loft_blanked, fresh, gone)
		var/floor_only = sp && !sp[1].len && !sp[2].len && !sp[TILT_AJAR].len && !sp[5] && T != centre
		var/key
		if (floor_only)
			key = "F,[cut],[ground_of(T)],[turned ? turned[1] : null],[!!lean]"
		else
			key = "[quarter],[seen_sides],[cut],[ground_of(T)],[turned ? turned[1] : null],[!!lean]"
			for (var/way in near_ways)
				var/turf/N = get_step(T, way)
				key += N ? ",[tilt_cut(N)][cut == view_storey && tile_unseen(N) ? "u" : ""]" : ","
		var/same = had && had[TILT_REC_KEY] == key && !(reorder && turned)
		var/made_from = stale || !same ? (floor_only ? "[marks[T]]" : site_marks(T)) : null
		if (same && stale && had[TILT_REC_MARKS] == made_from)
			if (had[TILT_REC_AGE] < TILT_REMAKE)
				had[TILT_REC_AGE]++
				stale = FALSE
			else
				// Only remake for corner lighting when daylight or a referenced tile's lighting overlay changed since these pieces were shaded.
				var/lit_at = had.len >= 6 ? had[6] : 0
				var/lit_dirty = lights_sky_changed_at > lit_at
				if (!lit_dirty)
					var/atom/movable/lighting_overlay/LO = T.lighting_overlay
					if (LO && LO.changed_at > lit_at)
						lit_dirty = TRUE
					else
						for (var/list/piece as anything in had[TILT_REC_PIECES])
							var/turf/LT = piece[8]
							if (LT && LT != T)
								var/atom/movable/lighting_overlay/NLO = LT.lighting_overlay
								if (NLO && NLO.changed_at > lit_at)
									lit_dirty = TRUE
									break
				if (!lit_dirty)
					had[TILT_REC_AGE] = 0
					stale = FALSE
		if (same && !stale)
			if (reorder)
				var/more = lean ? lean_layers(carrier) : 0
				for (var/list/piece in had[TILT_REC_PIECES])
					var/image/I = piece[1]
					I.layer = tilt_layer(T, piece[6], piece[5]) + more
			continue
		if (carrier == T)
			leaning_tiles -= T
		else
			leaning_tiles[T] = lean
		var/list/pieces = raised_pieces(T, cut, TRUE, seen_sides)
		var/same_quarter = !had || had.len < 7 || had[7] == quarter
		var/list/same_ones = had && carrier == T && !turned ? raised_keep(had[TILT_REC_PIECES], pieces, !same_quarter) : null
		if (had && same_quarter && carrier == T && !turned && had[TILT_REC_KEY] != key && had[TILT_REC_KEY] != TILT_UNSEEN)
			swap_pieces(had[TILT_REC_PIECES], pieces, same_ones, had.len < TILT_REC_CUT ? null : had[TILT_REC_CUT], cut, gone)
		else if (had)
			for (var/list/piece in had[TILT_REC_PIECES])
				if (!same_ones?[piece[1]])
					gone += piece[1]
		else if (carrier == T && cuts_were?[T] < cut)
			swap_pieces(null, pieces, null, cuts_were?[T], cut, gone)
		if (had)
			raised -= T
		raised[T] = list(key, pieces, made_from, 0, cut, world.time, quarter, seen_sides)
		for (var/list/piece in pieces)
			if (same_ones?[piece[1]])
				if (!same_quarter && !run_later)
					run_raised(piece, angles, each, sets)
				continue
			run_raised(piece, angles, each, sets)
			fresh += piece[1]
	// A building in sight shows its whole roof: only the part over the tiles in sight would leave holes in it. The one round the player's hall shows no holes either, as far as they see any of it.
	for (var/turf/T in unseen)
		var/list/had = raised[T]
		var/building = reader.buildings[T]
		var/cut = tilt_cut(T)
		if (!known[building] || (cut_own[building] ? !seen_part || T.x < seen_part[1] || T.y < seen_part[2] || T.x > seen_part[3] || T.y > seen_part[4] : cut != 99))
			if (had)
				for (var/list/piece in had[TILT_REC_PIECES])
					gone += piece[1]
				raised -= T
			continue
		var/same_quarter = !had || had.len < 7 || had[7] == quarter
		var/same_seen = !had || had.len < 8 || had[8] == seen_sides
		if (had && had[TILT_REC_CUT] == cut && same_quarter && same_seen)
			if (reorder)
				for (var/list/piece in had[TILT_REC_PIECES])
					var/image/I = piece[1]
					I.layer = tilt_layer(T, piece[6], piece[5])
			continue
		var/list/pieces = null
		if (cut_own[building])
			pieces = unseen_pieces(T, cut, seen_sides)
		else
			var/list/piece = roof_piece(T)
			pieces = piece ? list(piece) : list()
		var/list/same_ones = had ? raised_keep(had[TILT_REC_PIECES], pieces, !same_quarter) : null
		if (same_quarter)
			swap_pieces(had ? had[TILT_REC_PIECES] : null, pieces, same_ones, had ? had[TILT_REC_CUT] : cuts_were?[T], cut, gone)
		else if (had)
			for (var/list/piece in had[TILT_REC_PIECES])
				if (!same_ones?[piece[1]])
					gone += piece[1]
		raised[T] = list(TILT_UNSEEN, pieces, null, 0, cut, world.time, quarter, seen_sides)
		for (var/list/piece in pieces)
			if (same_ones?[piece[1]])
				if (!same_quarter && !run_later)
					run_raised(piece, angles, each, sets)
				continue
			run_raised(piece, angles, each, sets)
			fresh += piece[1]
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/// Returns TRUE when two colour matrices or colour strings are equal.
/proc/tilt_shade_same(a, b)
	if (a == b)
		return TRUE
	if (!islist(a) || !islist(b))
		return FALSE
	return a ~= b

/// Puts those of the pieces in had that are the same again in the place of the ones in pieces, and returns their pictures = TRUE. They are where they should be already, and sending them again takes the client longer than finding them.
/datum/free_view/proc/raised_keep(list/had, list/pieces, crossed = FALSE)
	. = list()
	for (var/n = 1 to pieces.len)
		var/list/piece = pieces[n]
		var/image/free_view_picture/I = piece[1]
		var/flat_face = piece[2] == "top" || piece[2] == "laid"
		for (var/list/old as anything in had)
			var/image/free_view_picture/was = old[1]
			if (.[was] || was.loc != I.loc || old.len != piece.len || old[3] != piece[3] || old[4] != piece[4] || old[5] != piece[5] || old[6] != piece[6])
				continue
			if (crossed)
				if (flat_face || old[2] == "top" || old[2] == "laid")
					if (old[2] != piece[2])
						continue
				else if (old[8] != piece[8])
					continue
			else if (old[2] != piece[2])
				continue
			if (was.override != I.override)
				continue
			var/same_art = FALSE
			if (istype(was) && istype(I) && was.floor_info && I.floor_info)
				same_art = was.floor_info[1] == I.floor_info[1] && was.floor_info[2] == I.floor_info[2]
			else if (istype(was) && istype(I) && was.tex_info && I.tex_info)
				same_art = (was.tex_info ~= I.tex_info) && (tilt_laid(was).len == tilt_laid(I).len)
				if (same_art && tilt_laid(I).len > 1)
					same_art = (tilt_laid(was)[tilt_laid(was).len] == tilt_laid(I)[tilt_laid(I).len])
			else if (istype(was) && istype(I) && !was.faced && !I.faced && !was.overlays.len && !I.overlays.len)
				same_art = (was.icon == I.icon && was.icon_state == I.icon_state)
			else
				var/list/laid = tilt_laid(was)
				same_art = (was.icon == I.icon && was.icon_state == I.icon_state && (laid ~= tilt_laid(I)))
			if (!same_art)
				continue
			var/shade = tilt_shade_of(I)
			if (istype(was) && was.floor_info && !I.faced)
				if (was.faced || was.color != I.color)
					tilt_shade(was, piece_shade(piece))
			else if (istype(was) && was.tex_info && !I.faced)
				if (was.faced || was.color != shade)
					tilt_shade(was, shade)
			else if (!tilt_shade_same(tilt_shade_of(was), shade) || (istype(was) && was.faced != (istype(I) && I.faced)))
				tilt_shade(was, shade)
			if (abs(was.layer - I.layer) > TILT_PART / 10)
				was.layer = I.layer
			if (istype(was))
				was.tilt_key = "[piece[2]],[piece[3]],[piece[4]]"
			piece[1] = was
			.[was] = TRUE
			break

/// Returns whether T is indoors and open to the roof, with no upper floor over it.
/datum/free_view/proc/hall_open(turf/T)
	var/area/A = get_area(T)
	return A && A.location == AREA_INSIDE && isnull(reader.building_level(T))

/// Returns the tile the hall round the player is looked over from: their own, or the nearest open one when they stand under a walkway with open hall on both sides. Null in a room and out of doors.
/datum/free_view/proc/hall_tile()
	if (hall_open(centre))
		return centre
	if (view_storey || isnull(reader.building_level(centre)))
		return null
	for (var/way in list(NORTH, EAST))
		var/turf/near = null
		var/sides = 0
		for (var/side in list(way, turn(way, 180)))
			var/turf/T = centre
			for (var/i = 1 to TILT_BRIDGE)
				T = get_step(T, side)
				if (!T || walled(T, 0))
					break
				if (hall_open(T))
					sides++
					if (!near || get_dist(centre, T) < get_dist(centre, near))
						near = T
					break
		if (sides == 2)
			return near

/// Returns the player's own tile when it is in a building. In an indoor hall that is open to its roof, the nearest tiles of the building on each side of it. An empty list out of doors.
/datum/free_view/proc/tilt_inside()
	. = list()
	var/turf/from = hall_tile()
	if (!from)
		return isnull(reader.building_level(centre)) ? . : list(centre)
	var/list/ways = list(from, from, from, from)
	for (var/i = 1 to TILT_HALL)
		for (var/k = 1 to 4)
			var/turf/T = ways[k]
			T = T ? get_step(T, cardinal[k]) : null
			if (T && !isnull(reader.building_level(T)))
				. += T
				T = null
			ways[k] = T

/// Returns the storey over the highest gallery on these tiles round a hall, which is open right up to the roof.
/datum/free_view/proc/hall_ceiling(list/edges)
	. = 0
	for (var/turf/T in edges)
		var/list/parts = reader.tile_parts(T, 0)
		var/top = parts[4]
		. = max(., istype(parts[3]["[top]"], /obj/structure/loft/built/roof_top) ? top : top + 1)

/// Returns the walls, openings, upper floors and roof of T as the side view reads them, with the open doors of its walls as storey = door added (TILT_AJAR), or null when it has none.
/datum/free_view/proc/tilt_site(turf/T)
	var/list/parts = reader.tile_parts(T, 0)
	var/list/walls = parts[1]
	var/list/openings = parts[2]
	var/list/ajar = list()
	for (var/obj/structure/simple_door/D in T) // any storey
		var/ds = civ_storey_fast(D)
		if (D.loc == T && !D.door_looks_shut() && reader.wall_beside(T, ds))
			ajar["[ds]"] = D
	parts += list(ajar)
	return walls.len || openings.len || ajar.len || parts[4] || parts[5] ? parts : null

/// Reads what T has raised, for the looks to come.
/datum/free_view/proc/read_site(turf/T)
	// Spread out, so the tiles are not all read again in one tick.
	scanned[T] = world.time + TILT_RESCAN + (T.x * 3 + T.y * 7) % 30
	var/list/parts = tilt_site(T)
	if (parts)
		sites[T] = parts
	else
		sites -= T
	cuts -= T
	var/stamp = site_stamp(T, parts)
	if (stamps[T] != stamp)
		stamps[T] = stamp
		marks[T] = ++mark_last

/// Has the wall round a door on T that has just opened or shut drawn anew at once, with the walls beside it.
/datum/free_view/proc/door_moved(turf/T)
	if (!T || !scanned[T])
		return
	read_site(T)
	scanned[T] = 1 // long ago
	for (var/way in cardinal)
		var/turf/N = get_step(T, way)
		if (N && scanned[N])
			scanned[N] = 1
	raised_from = null

/// Draws door A, which has just opened or shut, and the wall round it anew at once in every tilted view near it. One seen from the side is out of sight while it is open, so the look over what the player sees passes it by.
/proc/free_views_door_moved(atom/A)
	for (var/client/C in clients)
		if (C.view_squash != 1)
			C.free_view?.door_show(A)

/// Draws door A and the wall round it as they are now, not at the next look, when somebody may be walking through it already.
/datum/free_view/proc/door_show(atom/A)
	var/turf/T = get_turf(A)
	if (!T || !scanned[T])
		return
	door_moved(T)
	if (!owner || !centre || T.z != centre.z || !solids[A] || raised_for != order_key())
		return // the next look does
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/list/fresh = list()
	var/list/gone = list()
	// The door first: its blank has to be older than the wall that takes its place (door_wall_anew()).
	solid_look(A, TILT_SHAPE_DOOR, sides_seen(), solids, angles, each, raised_sets_for(angles), fresh, gone, FALSE)
	owner.images -= gone
	owner.images += fresh
	var/list/hidden = owner.los_presenter?.images
	var/list/round_it = list()
	for (var/turf/N in list(T, get_step(T, NORTH), get_step(T, SOUTH), get_step(T, EAST), get_step(T, WEST)))
		var/list/had = raised[N]
		if (had && had[TILT_REC_KEY] != TILT_UNSEEN && (!hidden || tilt_sight(N, hidden) != TILT_UNSEEN))
			round_it += N
	if (round_it.len)
		look_raised(round_it, reach, angles, each)

/// Has the wall round shut door A drawn anew at this look, after the door's blank: of the pictures on one thing, a newer blank hides the top of the wall.
/datum/free_view/proc/door_wall_anew(atom/A, list/gone)
	var/turf/T = A.loc
	var/list/had = raised[T]
	for (var/list/piece in had?[TILT_REC_PIECES])
		var/image/I = piece[1]
		if (I.loc != A)
			continue
		for (var/list/old in had[TILT_REC_PIECES])
			gone += old[1]
		raised -= T
		door_moved(T)
		return

/// Returns a text that is another one whenever a wall, floor, roof or anything else built on T, whose parts are these, looks different.
/datum/free_view/proc/site_stamp(turf/T, list/parts)
	. = "\ref[T.appearance]"
	for (var/obj/A in T) // any storey
		if (A.loc == T && !isitem(A))
			. += "\ref[A]\ref[A.appearance][A.density]" // a door opens as its swing ends, some time after its picture changed
	if (parts)
		// The wall round a door or window is that of the tile beside it.
		var/list/walls = parts[1]
		for (var/s in walls)
			var/atom/wall = walls[s]
			if (wall)
				. += "[s]\ref[wall.appearance]"

/// Returns a text for what the raised pieces of T are made from: T, and the tiles its sides face with how far those are cut away.
/datum/free_view/proc/site_marks(turf/T)
	. = "[marks[T]]"
	for (var/side in list("front", "left", "right", "back"))
		var/turf/N = beside(T, side)
		. += N ? ",[marks[N]] [tilt_cut(N)]" : ","

/// Returns whether the player sees T, or the wall that stands on it, by the pictures their line of sight hides.
/proc/tilt_sight(turf/T, list/hidden)
	if (!hidden[T])
		return TILT_SEEN
	for (var/obj/A in T) // any storey
		var/opening = istype(A, /obj/structure/simple_door) || istype(A, /obj/structure/window) || istype(A, /obj/structure/window_frame)
		if (A.density && !hidden[A] && (opening || istype(A, /obj/covers)))
			return TILT_SEEN
		// A door or window is part of its wall. The line of sight only shows walls from their sides, and what one can see through from
		// straight before it, which would leave a hole in the wall for everybody who looks along it.
		if (opening && !civ_storey_fast(A) && tilt_faces_seen(T, hidden))
			return TILT_SEEN
	return TILT_UNSEEN

/// Returns whether there is open ground in sight right beside T, so a wall on T would be seen.
/proc/tilt_faces_seen(turf/T, list/hidden)
	for (var/way in cardinal)
		var/turf/N = get_step(T, way)
		if (N && !hidden[N] && !N.density && !(locate(/obj/structure/simple_door) in N) && !(locate(/obj/structure/window) in N)) // any storey: a wall runs on that way
			return TRUE
	return FALSE

/// Returns whether T and the wall on it are out of the player's sight now.
/datum/free_view/proc/tile_unseen(turf/T)
	var/list/hidden = owner && owner.los_presenter ? owner.los_presenter.images : null
	return hidden && tilt_sight(T, hidden) == TILT_UNSEEN

/// Returns the raised piece for the roof of T, or null when it has none.
/datum/free_view/proc/roof_piece(turf/T)
	var/list/parts = site_parts(T)
	if (!parts)
		return null
	var/top = parts[4]
	if (parts[5] && !roof_in_wall(T, parts))
		return roof_top(T, parts[5], top)
	// A ship's cabin has her upper deck for a roof.
	var/obj/deck = parts[3]["[top]"]
	return istype(deck, /obj/structure/loft/upper_deck) ? floor_piece(T, deck, top * TILT_STOREY, top) : null

/// Returns whether the roof of T is over a door, shut or open, or a window in a wall that has none over it: the top of the wall runs on there.
/datum/free_view/proc/roof_in_wall(turf/T, list/parts)
	var/top = parts[4]
	var/ajar = parts[TILT_AJAR]["[top]"]
	if (!parts[2]["[top]"] && !ajar)
		return FALSE
	var/atom/wall = ajar ? reader.wall_beside(T, top) : parts[1]["[top]"]
	var/turf/N = get_turf(wall)
	return N && N != T && !(locate(/obj/roof) in N)

/// Returns the raised piece for this roof over the storeys of T.
/datum/free_view/proc/roof_top(turf/T, obj/roof/roof, top)
	var/list/style = roof.tilt_texture() ? streamed_ground?.source?.wall_style(T.x, T.y) : null
	return raised_piece(free_view_carrier(T), null, style ? style[5] : side_view_colour(roof), "top", (top + 1) * TILT_STOREY, 0, TILT_CREATURES, top, texture = roof.tilt_texture())

/// Returns whether the view is in a leg of a turn of its own, which stays between the edge and the middle of a quarter.
/datum/free_view/proc/leg_running()
	return !swing && turn_time > 0 && world.time < turn_start + turn_time

/// Returns the sides of a tile that face the viewer when bearing is at the top of the screen, as a list of directions of the map. While the view turns, those that do at the start or the end of the leg in hand: they stay the same all through it.
/datum/free_view/proc/near_sides(bearing)
	var/sides = 0
	for (var/at in leg_running() ? list(turn_from, turn_to) : list(bearing))
		var/x = -sin(at)
		var/y = -cos(at)
		if (abs(x) > TILT_SIDE)
			sides |= x > 0 ? EAST : WEST
		if (abs(y) > TILT_SIDE)
			sides |= y > 0 ? NORTH : SOUTH
	. = list()
	for (var/way in cardinal)
		if (sides & way)
			. += way

/// Returns a text for the sides of things that show in the leg in hand.
/datum/free_view/proc/leg_sides()
	return "[jointext(near_sides(bearing_now()), " ")],[sides_seen()]"

/// Works out what is cut away for the player this look: the sides of a tile that face the viewer, and the buildings and walls that would hide the player.
/datum/free_view/proc/cut_update(bearing, list/own)
	cut_own = own
	cuts = list()
	if (hall_rows_centre != centre || world.time >= hall_read + TILT_HALL_KEPT)
		hall_rows = list()
		hall_rows_centre = centre
	near_ways = near_sides(bearing)
	if (in_hall)
		read_hall()
	var/x = -sin(bearing) // the way to the viewer, along the map
	var/y = -cos(bearing)
	cut_whole = list()
	for (var/k = 1 to TILT_CUT + TILT_CUT_MORE * TILT_CUT_STOREYS)
		for (var/across = -1 to 1)
			var/turf/T = locate(round(centre.x + x * k + y * across, 1), round(centre.y + y * k - x * across, 1), centre.z)
			if (!T || T == centre)
				continue
			var/list/parts = site_parts(T)
			if (!parts)
				continue
			if (k > TILT_CUT + TILT_CUT_MORE * parts[4])
				continue
			if (!isnull(reader.building_level(T)))
				cut_whole[reader.buildings[T]] = TRUE
				continue
			if (!walled(T, view_storey))
				continue
			// A wall with no building behind it goes down along its whole straight length, not tile by tile.
			cut_whole[T] = TRUE
			for (var/way in cardinal)
				var/turf/N = get_step(T, way)
				for (var/i = 1 to TILT_RUN)
					if (!N || !walled(N, view_storey))
						break
					cut_whole[N] = TRUE
					N = get_step(N, way)

/// Returns what tile T has raised, as the side view's tile_parts() does, or null when it has nothing.
/datum/free_view/proc/site_parts(turf/T)
	return scanned[T] ? sites[T] : tilt_site(T)

/// Sets how far up the galleries round the player's hall are in sight of its floor. Upper storeys are kept from people on the ground by their level of invisibility (storey_hide_level()).
/datum/free_view/proc/hall_look(top)
	if (top == hall_top)
		return
	hall_top = top
	hall_hide_rev++
	if (!ishuman(owner?.mob))
		return
	var/mob/living/human/H = owner.mob
	if (top)
		H.see_invisible = max(H.see_invisible, storey_hide_level(top))
		H.loft_under_sight_resend_soon() // what hall_hide() keeps out of sight there
	else
		H.update_sight()
		H.loft_under_sight_clear()

/// Returns the highest storey of galleries this mob sees from the floor of a hall in a tilted view, or 0.
/mob/living/proc/galleries_seen()
	return client && client.free_view ? client.free_view.hall_top : 0

/// Hides what is on upper storeys anywhere but on the galleries shown across the hall.
/datum/free_view/proc/hall_hide(list/tiles, cuts_changed = FALSE)
	if (!ishuman(owner.mob))
		return
	var/mob/living/human/H = owner.mob
	var/see_inv = H.see_invisible
	var/list/los_hidden = owner.los_presenter ? owner.los_presenter.images : null
	var/list/kept_out = list()
	for (var/turf/T as anything in tiles)
		if (!site_parts(T))
			continue
		var/shown_to = hall_shown_to(T)
		for (var/atom/movable/A in T) // any storey
			if (A.invisibility > see_inv || los_hidden?[A])
				continue
			var/level = A.invisibility ? storey_from_hide_level(A.invisibility) : 0
			if (level > shown_to || level < 0)
				kept_out[A] = TRUE
	var/old_n = length(H.loft_under_blanks)
	H.loft_under_blanks = storey_sight_blanks_apply(owner, H.loft_under_blanks, kept_out)
	if (cuts_changed || length(H.loft_under_blanks) != old_n)
		hall_hide_rev++
	fade_creatures(H.loft_under_blanks)

/// Returns the highest storey of T whose people and things are shown to somebody on the floor of the hall.
/datum/free_view/proc/hall_shown_to(turf/T)
	var/cut = tilt_cut(T)
	return cut == 99 || cut <= view_storey ? 0 : cut

/// Hides A, which has just passed to another storey, or shows it, as hall_hide() would: that goes over them all only now and then.
/datum/free_view/proc/hall_passed(atom/movable/A)
	var/mob/living/human/H = owner?.mob
	var/turf/T = A.loc
	if (!istype(H) || A == H || !istype(T) || !scanned[T])
		return
	var/level = A.invisibility ? storey_from_hide_level(A.invisibility) : 0
	var/out = site_parts(T) && A.invisibility <= H.see_invisible && !owner.los_presenter?.images?[A] && (level > hall_shown_to(T) || level < 0)
	var/image/blank = H.loft_under_blanks?[A]
	if (!out == !blank)
		return
	if (out)
		blank = loft_sight_blank(A)
		LAZYSET(H.loft_under_blanks, A, blank)
		owner.images += blank
	else
		owner.images -= blank
		LAZYREMOVE(H.loft_under_blanks, A)
	var/mob/M = A
	if (istype(M) && M.creature_depth_hidden)
		owner.creature_depth_refresh() // it is drawn by a picture of it, which goes and comes with that

/// Returns whether T has a wall, or a door, shut or open, or a window in one, on storey s.
/datum/free_view/proc/walled(turf/T, s)
	var/list/parts = site_parts(T)
	if (!parts)
		return FALSE
	var/list/walls = parts[1]
	var/list/openings = parts[2]
	var/list/ajar = parts[TILT_AJAR]
	return !!(walls["[s]"] || openings["[s]"] || ajar["[s]"])

/// Returns the lowest storey of T whose walls are cut away so the player is not hidden, or a storey above every roof.
/datum/free_view/proc/tilt_cut(turf/T)
	. = cuts[T]
	if (!isnull(.))
		return
	. = 99
	var/building = isnull(reader.building_level(T)) ? null : reader.buildings[T]
	if (building && cut_own[building])
		// Their own building is open above them. Under a high ceiling the storeys behind and beside them show as far up as it goes.
		. = view_ceiling - 0.5
		if (!in_hall && walled(T, view_storey) ? hides_room(T) : ahead(T))
			. = view_storey
	else if (cut_whole[building || T])
		. = view_storey
	cuts[T] = .

/// Returns whether T lies on the viewer's side of the player. It goes by whole rows of the map, so what is cut ends in a straight line. In a hall that is open to the roof, what hides none of the floor stays whole.
/datum/free_view/proc/ahead(turf/T)
	var/sides = 0
	for (var/way in near_ways)
		if (way & (EAST | WEST) ? (way == EAST ? T.x > centre.x : T.x < centre.x) : (way == NORTH ? T.y > centre.y : T.y < centre.y))
			if (!in_hall || hall_behind(T, way))
				return TRUE
			sides++
	return sides > 1

/// Returns whether T, on the side of the player that way is, stands before what they should see of their hall: there is some of its open floor behind it, or, when T is outside the hall, some of its floor under the galleries.
/datum/free_view/proc/hall_behind(turf/T, way)
	var/along = way & (EAST | WEST)
	if (before_row(T, way, hall_row(along, along ? T.y : T.x)))
		return TRUE
	if (hall_floor[T])
		return FALSE // a gallery beside the open floor
	if (before_hall(T, way))
		return TRUE
	// The outer wall beside the rooms before the hall goes with them. Where the hall begins it stays, up to its end.
	for (var/side in list(turn(way, 90), turn(way, -90)))
		var/turf/N = get_step(T, side)
		var/turf/outer = get_step(T, turn(side, 180))
		if (N && !hall_floor[N] && !hall_floor[get_step(N, turn(way, 180))] && before_hall(N, way) && (!outer || isnull(reader.building_level(outer))))
			return TRUE
	return FALSE

/// Returns whether T is on the side of a row of tiles that way is. ends: its first and last tile, or zeros.
/datum/free_view/proc/before_row(turf/T, way, list/ends)
	if (!ends || !ends[1])
		return FALSE
	var/at = way & (EAST | WEST) ? T.x : T.y
	return way & (NORTH | EAST) ? at > ends[1] : at < ends[2]

/// Returns whether some of the floor of the player's hall, open or under a gallery, lies behind T for a viewer on the side that way is.
/datum/free_view/proc/before_hall(turf/T, way)
	return before_row(T, way, hall_spans[way & (EAST | WEST) ? "y[T.y]" : "x[T.x]"])

/// Finds the floor of the player's hall: what is open to the roof, and what lies under its galleries and walkways with no wall or door between.
/datum/free_view/proc/read_hall()
	var/turf/from = hall_tile()
	if (!from || (hall_floor[from] && world.time < hall_read + TILT_HALL_KEPT))
		return
	hall_read = world.time
	hall_spans = list()
	hall_floor = list()
	hall_floor[from] = 1 // one more than the tiles from there to the open floor
	var/list/kinds = list() // a tile of the map = whether it is open, or -1 where the hall ends
	var/list/found = list(from)
	for (var/i = 1, i <= found.len, i++)
		var/turf/F = found[i]
		var/far = hall_floor[F] + 1
		for (var/way in cardinal)
			var/turf/N = get_step(F, way)
			if (!N)
				continue
			var/open = kinds[N]
			if (isnull(open))
				open = isnull(reader.building_level(N)) ? (hall_open(N) || -1) : (cut_own[reader.buildings[N]] ? FALSE : -1)
				if (get_dist(N, from) > TILT_HALL * 2 || (open != -1 && walled(N, 0)))
					open = -1
				kinds[N] = open
			if (open == -1)
				continue
			var/there = open ? 1 : far
			if (there > TILT_GALLERY + 1 || (hall_floor[N] && hall_floor[N] <= there))
				continue
			hall_floor[N] = there
			found += N
	for (var/turf/F as anything in hall_floor)
		for (var/key in list("x[F.x]", "y[F.y]"))
			var/at = key == "x[F.x]" ? F.y : F.x
			var/list/ends = hall_spans[key]
			if (ends)
				ends[1] = min(ends[1], at)
				ends[2] = max(ends[2], at)
			else
				hall_spans[key] = list(at, at)

/// Returns the first and the last tile of open floor in a row of the player's hall, or zeros. along: whether the row runs west to east, at that y; else it runs south to north, at that x.
/datum/free_view/proc/hall_row(along, line)
	var/key = "[along ? "y" : "x"][line]"
	. = hall_rows[key]
	if (.)
		return
	. = list(0, 0)
	for (var/i = -TILT_HALL to TILT_HALL)
		var/turf/N = along ? locate(centre.x + i, line, centre.z) : locate(line, centre.y + i, centre.z)
		if (N && hall_open(N))
			.[2] = along ? N.x : N.y
			.[1] ||= .[2]
	hall_rows[key] = .

/// Returns whether a wall on T stands between the viewer and a room of the player's building. This is the same along a straight wall, wherever the player stands.
/datum/free_view/proc/hides_room(turf/T)
	var/corner = 0
	for (var/way in near_ways)
		corner |= way
		if (room(get_step(T, turn(way, 180))))
			return TRUE
	return near_ways.len > 1 && room(get_step(T, turn(corner, 180)))

/// Returns whether T is open floor in the player's building, or in a hall that is open to the roof.
/datum/free_view/proc/room(turf/T)
	if (!T || walled(T, view_storey))
		return FALSE
	return isnull(reader.building_level(T)) ? hall_open(T) : cut_own[reader.buildings[T]]

/// Returns the turf one tile to a side of T on this screen.
/datum/free_view/proc/beside(turf/T, side)
	switch (quarter)
		if (0)
			return get_step(T, side == "front" ? SOUTH : side == "right" ? EAST : side == "left" ? WEST : NORTH)
		if (90)
			return get_step(T, side == "front" ? WEST : side == "right" ? SOUTH : side == "left" ? NORTH : EAST)
		if (180)
			return get_step(T, side == "front" ? NORTH : side == "right" ? WEST : side == "left" ? EAST : SOUTH)
		if (270)
			return get_step(T, side == "front" ? EAST : side == "right" ? NORTH : side == "left" ? SOUTH : WEST)
	var/way = quarter + (side == "front" ? 180 : side == "right" ? 90 : side == "left" ? 270 : 0)
	return get_step(T, angle2dir(way % 360))

/// Keeps the quarter-independent blank overrides for flat roofs/lofts on tile T up to date, reusing existing images across quarter crossings.
/datum/free_view/proc/raised_blanks_sync(turf/T, see_inv, blanks_sig, list/los_hidden, list/loft_blanked, list/fresh, list/gone)
	var/list/old = islist(raised_blanks[T]) ? raised_blanks[T] : null
	var/list/keep = null
	for (var/obj/A in T) // any storey
		if (A.loc == T && A.invisibility <= see_inv && !los_hidden?[A] && !loft_blanked?[A] && (istype(A, /obj/roof) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_ghost) || (istype(A, /obj/structure/loft) && civ_storey_fast(A) > 0) || floor_up(A)))
			if (!keep)
				keep = list()
			var/image/I = old?[A]
			if (!I)
				I = new /image/free_view_picture(null, A)
				I.override = TRUE
				fresh += I
			keep[A] = I
	if (old)
		for (var/atom/A as anything in old)
			if (!keep?[A])
				gone += old[A]
	raised_blanks[T] = keep || FALSE
	raised_blanks_inv[T] = see_inv
	raised_blanks_los[T] = blanks_sig

/// Returns what a tile shows raised, as list(list(image, side, up, tall, part, storey, colour, the turf whose light it takes, that light)): its walls up to storey cut (a half: whole up to there, and open above), its upper floors and its roof.
/datum/free_view/proc/raised_pieces(turf/T, cut, skip_blanks = FALSE, seen_sides = 0)
	. = list()
	var/list/parts = site_parts(T)
	if (!parts)
		return
	var/list/walls = parts[1]
	var/list/openings = parts[2]
	var/list/floors = parts[3]
	var/top = parts[4]
	var/obj/roof/roof = parts[5]
	var/list/ajar = parts[TILT_AJAR]
	// What lies flat over the tile in a square view: the upper floors and the roof.
	if (!skip_blanks)
		var/see_inv = owner?.mob ? owner.mob.see_invisible : 100
		var/list/los_hidden = owner?.los_presenter ? owner.los_presenter.images : null
		for (var/obj/A in T) // any storey
			if (A.loc == T && A.invisibility <= see_inv && !los_hidden?[A] && (istype(A, /obj/roof) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_ghost) || (istype(A, /obj/structure/loft) && civ_storey_fast(A) > 0) || floor_up(A)))
				. += list(blank_piece(A))
	// The walls beside it, and how high those are left: a side is only drawn where it shows.
	var/list/next = null
	var/list/next_open = null
	var/list/next_cut = null
	var/list/next_turf = null
	var/atom/base = free_view_carrier(T)
	var/cull_back = seen_sides && !swing_tiles[T] && !leaning_tiles[T]
	var/left_dir = quarter == 0 ? WEST : quarter == 90 ? NORTH : quarter == 180 ? EAST : SOUTH
	var/right_dir = quarter == 0 ? EAST : quarter == 90 ? SOUTH : quarter == 180 ? WEST : NORTH
	if (walls.len || openings.len || ajar.len)
		next = list()
		next_open = list()
		next_cut = list()
		next_turf = list()
		var/list/side_list
		if (swing_tiles[T] || leaning_tiles[T])
			side_list = list("front", "left", "right", "back")
		else if (cull_back && !openings.len)
			side_list = list("front")
			if (seen_sides & left_dir)
				side_list += "left"
			if (seen_sides & right_dir)
				side_list += "right"
		else
			side_list = list("front", "left", "right")
		for (var/side in side_list)
			var/turf/N = beside(T, side)
			next_turf[side] = N
			var/list/beyond = N ? site_parts(N) : null
			next[side] = beyond ? beyond[1] : list()
			next_open[side] = beyond ? beyond[2] : list()
			next_cut[side] = N ? tilt_cut(N) : 0
			if (cut == view_storey && next[side]["[cut]"] && tile_unseen(N))
				next[side] = list() // a wall out of sight isn't drawn, and leaves the end of this one bare
	var/max_s = min(top, round(cut))
	var/has_roof = roof && cut > top + 1 && !roof_in_wall(T, parts)
	for (var/s = 0 to max_s)
		var/up = s * TILT_STOREY
		var/atom/opening = openings["[s]"]
		var/alone = istype(opening, /obj/structure/simple_door) && !door_in_wall(opening) // such a door stands by itself (door_pieces())
		// A wall, door or window fills its tile, and would have the floor over its foot.
		if (s && floors["[s]"] && !walls["[s]"] && (!opening || alone))
			. += istype(floors["[s]"], /obj/structure/loft/lift_car) ? lift_pieces(floors["[s]"], NORTH | SOUTH | EAST | WEST, up, s) : list(floor_piece(T, floors["[s]"], up, s))
		var/atom/wall = walls["[s]"] || (opening && wall_along(T, s)) || opening
		var/stub = s == cut
		var/tall = stub ? TILT_STUB : TILT_STOREY
		var/lintel = !wall && ajar["[s]"] && !stub // over an open door the wall goes on
		if (lintel)
			wall = reader.wall_beside(T, s)
			up += TILT_DOOR
			tall -= TILT_DOOR
		if (!wall || alone)
			continue
		var/list/style = streamed_ground?.source && istype(wall, /turf/wall) ? streamed_ground.source.wall_style(T.x, T.y) : null
		var/colour = style ? style[2] : side_view_colour(wall)
		var/texture = style ? style[1] : wall.tilt_texture()
		var/atom/hung = s || lintel ? base : (opening || wall)
		// Skip completely buried "top" wall caps covered by a solid wall on storey s+1 or by an opaque roof at the exact same height.
		var/buried_top = !stub && !lintel && ((s < max_s && walls["[s + 1]"]) || (s == top && has_roof))
		var/need_over = !s && !lintel
		var/emitted_over = FALSE
		for (var/side in next)
			if (cull_back && !opening && ((side == "left" && !(seen_sides & left_dir)) || (side == "right" && !(seen_sides & right_dir))))
				continue
			// Between two windows in a row there is no side to see, or the row would read as a line of blocks.
			var/obj/structure/simple_door/end = next_open[side]["[s]"]
			if ((next[side]["[s]"] || (end && (opening || stub))) && (stub || next_cut[side] > s) && (!istype(end) || door_in_wall(end)))
				continue
			var/turf/faced = next_turf[side] || T
			var/area/outer = get_area(faced)
			var/inside = style && outer && outer.location == AREA_INSIDE
			var/use_over = buried_top && need_over && !emitted_over
			if (use_over)
				emitted_over = TRUE
			. += list(raised_piece(hung, stub ? null : opening, tilt_darken(inside ? style[4] : colour, side == "front" ? 0.1 : 0.3), side, up, tall, TILT_FACE, s, use_over, faced, inside ? style[3] : texture))
		if (!buried_top)
			. += list(raised_piece(hung, null, tilt_darken(colour, 0.4), "top", up + tall, 0, TILT_TOP, s, need_over, opening || lintel ? get_turf(wall) : null)) // over a window or an open door the top is as light as the wall beside it, not as the room
		else if (need_over && !emitted_over)
			. += list(blank_piece(hung))
	var/obj/structure/loft/lift_car/car = T == centre ? ride_floor() : null
	if (car && car.storey > round(cut))
		. += lift_pieces(car, NORTH | SOUTH | EAST | WEST, car.storey * TILT_STOREY, car.storey) // the player is on it, under the floor it has left
	if (has_roof)
		. += list(roof_top(T, roof, top))

/// Returns what a tile that is out of sight shows raised, in the building round the player's hall: its upper storeys, which go on from those of the tiles beside it, and a dark block in place of whatever is on the ground there.
/datum/free_view/proc/unseen_pieces(turf/T, cut, seen_sides = 0)
	. = list()
	for (var/list/piece as anything in raised_pieces(T, cut, TRUE, seen_sides))
		if (piece[8] && (piece[6] || piece[5] == TILT_CREATURES)) // the roof of a building without upper storeys counts as on the ground
			. += list(piece)
	var/tall = cut <= view_storey ? TILT_STUB : TILT_STOREY
	var/list/block_sides = list("top", "front")
	if (seen_sides)
		var/left_dir = quarter == 0 ? WEST : quarter == 90 ? NORTH : quarter == 180 ? EAST : SOUTH
		var/right_dir = quarter == 0 ? EAST : quarter == 90 ? SOUTH : quarter == 180 ? WEST : NORTH
		if (seen_sides & left_dir)
			block_sides += "left"
		if (seen_sides & right_dir)
			block_sides += "right"
	else
		block_sides += list("left", "right")
	for (var/side in block_sides) // a block beside it covers the side between them
		var/top = side == "top"
		var/list/piece = raised_piece(T, null, "#ffffff", side, top ? tall : 0, top ? 0 : tall, top ? TILT_TOP : TILT_FACE, 0)
		piece[7] = null // in no light: that would tell of the room
		var/image/I = piece[1]
		I.icon = 'icons/effects/effects.dmi'
		I.icon_state = "white"
		I.color = top ? "#262626" : "#1b1b1b"
		. += list(piece)

/// Returns the raised piece for upper floor boards on storey s of T, with the picture of what is laid there.
/datum/free_view/proc/floor_piece(turf/T, obj/boards, up, s)
	var/obj/top = boards
	for (var/obj/covers/C in T) // any storey
		if (floor_up(C) && civ_storey_fast(C) == s)
			top = C
	. = raised_piece(free_view_carrier(T), null, "#ffffff", "laid", up, 0, TILT_TOP, s)
	var/image/free_view_picture/I = .[1]
	var/icon/fpic = tilt_floor_picture(top)
	// On real lit maps, collapse uniform/near-uniform upper floors to a single 1-pass tinted sprite (no BLEND_MULTIPLY, no 20-float matrix).
	if (T.lighting_overlay)
		I.floor_info = list(fpic, top.color)
		var/flat = tilt_uniform_rgb(I.color)
		if (flat)
			I.icon = fpic
			I.icon_state = ""
			I.color = tilt_lit(top.color, flat)
			return
	var/mutable_appearance/M = new
	M.icon = fpic
	M.color = top.color
	M.appearance_flags = RESET_COLOR
	M.blend_mode = BLEND_MULTIPLY // on the light, which is the piece itself
	M.plane = FLOAT_PLANE
	M.layer = FLOAT_LAYER
	tilt_cover(I, M)

var/global/list/tilt_floor_pictures = null // lazy: picture = the same with its holes filled
/// Returns the picture of floor A with something dark in its holes, as a grating has: light falls on the whole tile, and would shine through them.
/proc/tilt_floor_picture(atom/A)
	LAZYINITLIST(tilt_floor_pictures)
	var/icon/cut = turned_ground_cut(A.icon, A.icon_state, A.dir)
	. = tilt_floor_pictures[cut]
	if (.)
		return
	var/icon/whole = icon('icons/effects/effects.dmi', "white")
	whole.Blend("#181818", ICON_MULTIPLY)
	whole.Blend(cut, ICON_OVERLAY)
	tilt_floor_pictures[cut] = whole
	return whole

/// Returns whether A is a floor laid on an upper storey, which is drawn as that storey's floor (floor_piece()).
/proc/tilt_floor_up(atom/A)
	return istype(A, /obj/covers) && !A.density && civ_storey_fast(A) > 0 && !tilt_solid(A)

/// Returns whether A is a floor laid on an upper storey, worked out once a look: each look asks it of every floor several times.
/datum/free_view/proc/floor_up(atom/A)
	if (!istype(A, /obj/covers))
		return FALSE
	. = floors_up[A]
	if (isnull(.))
		. = tilt_floor_up(A)
		floors_up[A] = .

/// Returns whether A is a light on the wall beside its tile, the way it faces.
/proc/tilt_wall_light(obj/A)
	if (istype(A, /obj/structure/light_fixture))
		var/obj/structure/light_fixture/F = A
		return F.mount == "wall"
	return istype(A, /obj/structure/lamp/lamp_small) || istype(A, /obj/structure/lamp/lamp_big)

/// Returns how far up A hangs from the ceiling: the top of its picture is just under the floor above.
/proc/tilt_hang(atom/A)
	if (!isobj(A) || tilt_model(A))
		return 0
	var/ceiling = initial(A.layer) == LIGHT_FIXTURE_CEILING_LAYER // its layer now depends on its storey
	if (istype(A, /obj/structure/light_fixture))
		var/obj/structure/light_fixture/F = A
		ceiling = F.mount == "ceiling"
	if (!ceiling)
		return 0
	var/obj/structure/S = A
	return TILT_STOREY - 34 - (istype(S) ? S.tilt_lower : 0)

/// Returns whether A is left out for the player: it goes with the wall or ceiling it hangs on, and a lamp hung under a floor is not seen from above.
/datum/free_view/proc/left_out(atom/A, turf/T)
	return tilt_car_covers(A) || (reader && (wall_gone(A, T) || ceiling_gone(A, T) || (tilt_hang(A) && floor_hides(A, T))))

/// Returns whether A hangs on a wall that is cut away for the player.
/datum/free_view/proc/wall_gone(obj/A, turf/T)
	if (!isobj(A) || A.density || (!site_parts(T) && !tilt_wall_light(A)))
		return FALSE
	var/s = max(0, civ_storey_fast(A))
	if (!walled(T, s))
		if (!tilt_wall_light(A))
			return FALSE
		T = get_step(T, A.dir)
		if (!T || !walled(T, s))
			return FALSE
	else if (reader.is_opening(A) || istype(A, /obj/covers))
		return FALSE
	return tilt_cut(T) <= s

/// Returns whether A hangs from a ceiling that is left out for the player: with nothing over it, it would float in the air.
/datum/free_view/proc/ceiling_gone(obj/structure/A, turf/T)
	return istype(A) && A.tilt_ceiling && !ceiled(T, max(0, civ_storey_fast(A)) + 1)

/// Returns whether T has a floor on storey k, or its roof there, that is drawn for the player.
/datum/free_view/proc/ceiled(turf/T, k)
	var/list/parts = T ? site_parts(T) : null
	if (!parts)
		return FALSE
	var/cut = tilt_cut(T)
	if (parts[5] && k == parts[4] + 1)
		return cut > k
	return k <= cut && !!parts[3]["[k]"]

/// Returns how many tiles farther from the viewer than the player's own the ground in the middle of the screen is, for someone on an upper storey or up a hill.
/datum/free_view/proc/tilt_behind()
	return max(0, civ_storey_fast(owner.mob) * TILT_STOREY + view_ground) / (world.icon_size * owner.view_squash)

/// Returns whether a floor or roof that is drawn lies between the viewer and the middle of A, a thing on T. Every storey up covers what stands TILT_STOREY pixels of the screen farther away.
/datum/free_view/proc/floor_hides(atom/A, turf/T)
	if (!T)
		return FALSE
	var/s = max(0, civ_storey_fast(A))
	var/high = s * TILT_STOREY + tilt_hang(A) + 8
	for (var/k = s + 1 to view_storey + 1)
		var/rows = (k * TILT_STOREY - high) / (world.icon_size * owner.view_squash)
		if (ceiled(locate(round(T.x - sin(look_bearing) * rows, 1), round(T.y - cos(look_bearing) * rows, 1), T.z), k))
			return TRUE
	return FALSE

/// Returns a piece that hides A's own picture.
/datum/free_view/proc/blank_piece(atom/A)
	var/image/free_view_picture/I = new(null, A)
	I.override = TRUE
	return list(I, "top", 0, 0, TILT_FACE, 0, null, null, null)

var/global/list/tilt_darken_cache = null // lazy: "colour|share" = darkened hex

/// Returns colour blended toward black by share, cached by colour and share.
/proc/tilt_darken(colour, share)
	LAZYINITLIST(tilt_darken_cache)
	var/key = "[colour]|[share]"
	. = tilt_darken_cache[key]
	if (!.)
		. = side_view_blend(colour, "#000000", share)
		tilt_darken_cache[key] = .

/// Returns one raised piece, hung on atom hung: plain in colour, or with opening's own picture on it. over: it stands in for the atom's own picture.
/datum/free_view/proc/raised_piece(atom/hung, atom/opening, colour, side, up, tall, part, storey, over = FALSE, turf/lit_by = null, texture = null)
	var/image/free_view_picture/I = texture ? new(null, hung) : new('icons/effects/tilt_ground.dmi', hung, "light")
	I.icon_dx = 0
	I.icon_dy = 0
	I.plain_pos = TRUE
	if (!isnull(ground_base))
		var/turf/ht = isturf(hung) ? hung : get_turf(hung)
		var/high = ground_of(ht)
		if (side != "top" && !storey)
			// A wall on a slope goes down to the lowest corner of its tile.
			var/list/C = ground_corners[ht]
			var/low = min(C[1], C[2], C[3], C[4])
			tall += high - low
			high = low
		up += high
	if (!lit_by)
		lit_by = isturf(hung) ? hung : get_turf(hung)
	var/light = tile_light(lit_by)
	I.tilt_key = "[side],[up],[tall]"
	. = list(I, side, up, tall, part, storey, colour, lit_by, light)
	var/shade = piece_shade(.)
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA // not kept together: the light's colours would run over what lies on it
	I.plane = TILT_PLANE
	I.layer = tilt_layer(hung, storey, part)
	I.override = over
	if (texture)
		var/w_up = storey ? up - storey * TILT_STOREY : (side == "top" ? 0 : max(0, up))
		var/w_tall = side == "top" ? 0 : tall
		I.tex_info = list(texture, w_up, w_tall)
		var/flat_t = tilt_uniform_rgb(shade)
		if (flat_t)
			if (side == "top")
				I.icon = tilt_wall_cut(texture, 1, 32)
				I.icon_state = ""
				I.color = flat_t
				return
			I.color = flat_t
			var/mutable_appearance/direct_ov = tilt_wall_direct_overlay(texture, w_up, tall)
			if (opening)
				I.overlays = list(direct_ov, tilt_opening_overlay(opening, tall, light))
			else
				I.overlays = list(direct_ov)
			return
		I.faced = TRUE
		var/mutable_appearance/wall_ov = tilt_wall_overlay(texture, w_up, tall)
		if (opening && side != "top")
			I.overlays = list(tilt_face(shade), wall_ov, tilt_opening_overlay(opening, tall, light))
		else
			I.overlays = list(tilt_face(shade), wall_ov)
		return
	var/flat = side != "laid" ? tilt_uniform_rgb(shade) : null
	if (flat)
		I.icon = 'icons/effects/effects.dmi'
		I.icon_state = "white"
		I.color = flat
	else
		I.color = shade
	if (opening && side != "top")
		I.overlays += tilt_opening_overlay(opening, tall, light)

/// Returns the overlay for a door or window opening placed on a raised wall face.
/proc/tilt_opening_overlay(atom/opening, tall, light)
	// Its light is on the outer of two, so that can change (light_pieces()) while a painted door keeps its paint.
	var/mutable_appearance/M = new
	var/mutable_appearance/shows = new
	var/obj/structure/simple_door/door = opening
	var/pane = !istype(door)
	shows.icon = pane ? tilt_wall_cut(istype(opening, /obj/structure/window_frame) ? "broken" : "window", 1, TILT_PANE) : opening.icon
	shows.icon_state = pane ? "" : (door.door_looks_shut() ? door.basic_icon : door.icon_state) // a door that starts to open is still shut in its wall
	shows.color = pane ? null : opening.color
	shows.plane = FLOAT_PLANE
	shows.layer = FLOAT_LAYER
	// The wall's face is a tile's picture drawn out to the wall's height, and its opening is only so tall.
	var/list/size = free_view_icon_size(shows.icon)
	var/part_of = (pane ? TILT_PANE : TILT_DOOR) * 32 / (tall * size[2])
	var/matrix/fit = matrix()
	fit.Scale(1, part_of)
	fit.Translate(0, (pane ? TILT_SILL * 32 / tall : 0) - size[2] / 2 * (1 - part_of))
	shows.transform = fit
	M.overlays += shows
	M.appearance_flags = RESET_COLOR
	M.color = light
	M.plane = FLOAT_PLANE
	M.layer = FLOAT_LAYER
	return M

/datum/orbit_map_turn/free/planes()
	// Dynamically include only world planes that have live content for this client/round (base orbit_map_turn_planes() stays untouched).
	. = list(FLOOR_PLANE, GAME_PLANE, LIGHTING_MASK_PLANE, CHAT_PLANE)
	if (owner && owner.view_squash != 1)
		. += TILT_PLANE
	if (orbit_world() || (owner && owner.orbit_sky))
		. += SPACE_PLANE
	if (free_view_underfloor_count > 0)
		. += UNDERFLOOR_PLANE
	if (free_view_roof_plane_count > 0)
		. += ROOF_PLANE
	if (free_view_concert_light_count > 0)
		. += CONCERT_LIGHT_PLANE
	if (weather_plane_needed(owner))
		. += LIGHTING_PLANE
	if (owner && ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		if (H.rock_dark_images)
			. += STOREY_DARK_PLANE

/datum/orbit_map_turn/free/masters(mob/M)
	. = ..()
	if (own.len)
		for (var/key in own.Copy())
			var/obj/screen/P = own[key]
			if (!(P in .))
				own -= key
				turned -= P
				if (owner)
					owner.screen -= P
				qdel(P)

// ---- Turning it on ----
/// Tilts this client's view, or looks straight down again.
/client/proc/tilt_view(on)
	var/want = on ? TILT_SQUASH : 1
	if (want == view_squash || (on && !free_view_allowed(src)))
		return
	var/datum/free_view/V = free_view
	if (V)
		V.clear_pictures()
		V.tip_end()
	view_squash = want
	V = free_view_get()
	if (!V)
		view_squash = 1
		return
	V.creatures = list()
	V.turn_by(0)
	creature_depth_update()
	V.look_over(TRUE)

/client/verb/tilt_view_verb()
	set name = "Tilted View"
	set category = "OOC"
	set desc = "Look at the world from above at an angle, with walls and roofs standing up."
	var/on = !tilt_on()
	tilt_tip(on ? 1 : 0, TIP_TIME)
	tilt_chosen(on)

#undef TILT_LAYER
#undef TILT_ROWS
#undef TILT_STUB
#undef TILT_DARK
#undef TILT_RESCAN
#undef TILT_CUT
#undef TILT_CUT_STOREYS
#undef TILT_CUT_MORE
#undef TILT_PANE
#undef TILT_AJAR
#undef TILT_SILL
#undef TILT_RUN
#undef TILT_SIDE
#undef TILT_HALL
#undef TILT_HALL_STOREYS
#undef TILT_BRIDGE
#undef TILT_UNSEEN
#undef TILT_SEEN
#undef TILT_REC_KEY
#undef TILT_REC_PIECES
#undef TILT_REC_MARKS
#undef TILT_REC_AGE
#undef TILT_REC_CUT
#undef TILT_REMAKE
