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
#define TILT_RESCAN 20 // deciseconds a tile's walls and floors are kept for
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
	var/list/solids = list() // thing = list(its look, what else its shape goes by, its pieces), the furniture with a shape (solid.dm)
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
	var/list/hall_floor = list() // the floor of that hall, open or under a gallery (read_hall())
	var/list/hall_spans = list() // "x5" or "y5" = the first and the last tile of it in that column or row
	var/hall_read = 0 // when it was found
	var/datum/side_view/reader = null // owned
	var/raised_for = null // the bearing and middle the pieces were last ordered for
	var/list/lights = list() // turf = the colour of its light, as of the last look
	var/lights_at = 0 // when that was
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

/// Returns how far up the screen A stands off the ground.
/datum/free_view/proc/lift_of(atom/A)
	return owner.view_squash == 1 ? 0 : TILT_FOOT + hill_lift(A) + free_view_storey(A) * TILT_STOREY + A.view_flies() + tilt_on_table(A) + tilt_on_seat(A) + tilt_on_deck(A) + tilt_hang(A) + on_climb(A) - tilt_in_pit(A)

/// Returns the layer of a picture of A on this screen.
/datum/free_view/proc/tilt_layer(atom/A, storey, part)
	. = view_depth_layer(A, depth_bearing, storey, part, depth_zero)
	if (part >= TILT_THINGS)
		. += order_wide_rows(A, sin(depth_bearing), cos(depth_bearing)) * TILT_ROW

/// Takes the raised pieces off the player. With crossing, what the tiles were found to have on them is kept: it is the same from every side.
/datum/free_view/proc/clear_raised(crossing = FALSE)
	clear_covers()
	climbs = list()
	if (!crossing)
		scanned = list()
		stamps = list()
		marks = list()
		sites = list()
	if (!raised.len && !solids.len)
		return
	if (owner)
		var/list/gone = list()
		for (var/atom/A as anything in solids)
			for (var/list/piece in solids[A][3])
				gone += piece[1]
		for (var/turf/T in raised)
			for (var/list/piece in raised[T][TILT_REC_PIECES])
				gone += piece[1]
		owner.images -= gone
	raised = list()
	solids = list()
	settled = list()
	lights = list()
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

/// Returns the colour matrix that draws a raised piece (raised_piece()) in the light of its tile's corners. Tiles share those, so the light runs on from one piece to the next without a step.
/datum/free_view/proc/piece_shade(list/piece)
	var/image/I = piece[1]
	var/turf/T = get_turf(I.loc)
	var/turf/lit_by = piece[8]
	var/list/colour = rgb2num(piece[7])
	var/red = colour[1] / 255
	var/green = colour[2] / 255
	var/blue = colour[3] / 255
	var/plain = lit_by && lit_by.plain_daylight()
	if (!T || !lit_by || (!plain && (!lit_by.lighting_overlay || !T.corner_ne)))
		return list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,1, red,green,blue,0)
	var/key = "[quarter][piece[2]]"
	var/list/at = shade_corners[key]
	if (!at)
		at = piece_corners(piece[2])
		shade_corners[key] = at
	if (isnull(day_red))
		look_day()
	var/day = lit_by.get_window_coeff()
	// The light at the four corners of the picture, up to 1, as red, green and blue in a row.
	var/list/L = list()
	for (var/k = 1 to at.len)
		var/datum/lighting_corner/C = T.get_corner(at[k])
		var/r = C ? C.lum_r + day * day_red : (plain ? day * day_red : 1)
		var/g = C ? C.lum_g + day * day_green : (plain ? day * day_green : 1)
		var/b = C ? C.lum_b + day * day_blue : (plain ? day * day_blue : 1)
		var/share = 1 / max(1, r, g, b)
		L += list(max(0, r) * share * red, max(0, g) * share * green, max(0, b) * share * blue)
	// The picture's red grows to the right, its green upward, and its blue is the two multiplied. What lies on the piece resets the colours but takes on whatever this does with opacity, so that row stays plain.
	if (at.len == 2)
		return list(L[4] - L[1], L[5] - L[2], L[6] - L[3], 0, 0,0,0,0, 0,0,0,0, 0,0,0,1, L[1], L[2], L[3], 0)
	return list(L[4] - L[1], L[5] - L[2], L[6] - L[3], 0, L[7] - L[1], L[8] - L[2], L[9] - L[3], 0,\
		L[1] + L[10] - L[4] - L[7], L[2] + L[11] - L[5] - L[8], L[3] + L[12] - L[6] - L[9], 0, 0,0,0,1, L[1], L[2], L[3], 0)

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
	if (!colour)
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
			light_pieces(solids[A][3], changed)
		for (var/atom/A as anything in shown)
			if (shown[A][FREE_PIC_STANDS] && changed[A.loc])
				relight(A, shown[A], A.loc)
	for (var/mob/M in creatures)
		var/image/I = creatures[M]
		var/light = tile_light(get_turf(M))
		if (I.color != light)
			I.color = light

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
			// A door or window in a wall.
			var/list/over = I.overlays.Copy()
			var/mutable_appearance/M = new(over[over.len])
			if (M.blend_mode != BLEND_MULTIPLY) // what the wall is built of is lit with it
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
	if (piece.len == 9)
		var/image/I = piece[1]
		var/lean = isturf(I.loc) ? 0 : leaning_tiles[get_turf(I.loc)]
		if (lean)
			run_leaning(piece, lean, angles, each)
			return
		if (piece[2] == "back")
			I.alpha = 0 // of a vehicle that lies square again
			return
		if (ismovable(I.loc))
			I.alpha = 255
	var/key = "[piece[2]],[piece[3]],[piece[4]]"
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
	if (tips && piece[6] > view_storey && cut_own.len)
		alphas = tip_fade()
	else if (tips && piece.len > 9)
		alphas = tip_shapes()
	if (alphas || fades[piece[1]])
		tilt_gather(piece[1])
	else
		tilt_part(piece[1])
	run_shown(piece[1], M, angles, each, alphas)

/datum/free_view/proc/draw_raised(list/angles, each)
	var/list/sets = list()
	for (var/turf/T in raised)
		for (var/list/piece in raised[T][TILT_REC_PIECES])
			run_raised(piece, angles, each, sets)
	for (var/atom/A as anything in solids)
		for (var/list/piece in solids[A][3])
			run_raised(piece, angles, each, sets)
	for (var/image/I as anything in leaving)
		run_raised(leaving[I], angles, each, sets)
	draw_covers(angles, each)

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
		settled_for = null
	hall_look(in_hall && !storey ? min(view_ceiling - 1, TILT_HALL_STOREYS) : 0)
	if (hall_top)
		hall_hide(tiles)
	if (. && owner.mob.storey_climb)
		ride_passes()

/// Brings the raised pieces in line with the walls, floors and roofs around the player.
/datum/free_view/proc/look_raised(list/tiles, reach, list/angles, each)
	var/list/sets = list()
	var/list/fresh = list()
	var/list/gone = list()
	var/list/hidden = owner.los_presenter ? owner.los_presenter.images : null
	var/order = order_key()
	var/reorder = raised_for != order
	var/list/known = list() // the buildings the player sees some part of
	var/list/unseen = list() // the tiles of buildings that are out of sight
	var/list/seen_part = null // the corners of the part of the building round the player's hall that they see, as list(west, south, east, north)
	raised_for = order
	for (var/turf/T in raised)
		if (get_dist(T, centre) > reach)
			for (var/list/piece in raised[T][TILT_REC_PIECES])
				gone += piece[1]
			raised -= T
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
			if (!isnull(reader.building_level(T)))
				unseen += T
			continue
		var/cut = tilt_cut(T)
		var/list/turned = swing_tiles[T]
		var/atom/movable/carrier = free_view_carrier(T)
		var/lean = carrier == T ? 0 : tilt_lean(carrier)
		var/key = "[cut],[ground_of(T)],[turned ? turned[1] : null],[!!lean]"
		for (var/way in near_ways)
			var/turf/N = get_step(T, way)
			key += N ? ",[tilt_cut(N)][cut == view_storey && tile_unseen(N) ? "u" : ""]" : ","
		var/same = had && had[TILT_REC_KEY] == key && !(reorder && turned)
		var/made_from = stale || !same ? site_marks(T) : null
		if (same && stale && had[TILT_REC_MARKS] == made_from && had[TILT_REC_AGE] < TILT_REMAKE)
			// Nothing changed on it or beside it, and pictures made again would all have to be sent again.
			had[TILT_REC_AGE]++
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
		var/list/pieces = raised_pieces(T, cut)
		var/list/same_ones = had && carrier == T && !turned ? raised_keep(had[TILT_REC_PIECES], pieces) : null
		if (had && carrier == T && !turned && had[TILT_REC_KEY] != key && had[TILT_REC_KEY] != TILT_UNSEEN)
			swap_pieces(had[TILT_REC_PIECES], pieces, same_ones, had.len < TILT_REC_CUT ? null : had[TILT_REC_CUT], cut, gone)
		else if (had)
			for (var/list/piece in had[TILT_REC_PIECES])
				if (!same_ones?[piece[1]])
					gone += piece[1]
		else if (carrier == T && cuts_were?[T] < cut)
			swap_pieces(null, pieces, null, cuts_were?[T], cut, gone)
		if (had)
			raised -= T
		raised[T] = list(key, pieces, made_from, 0, cut)
		for (var/list/piece in pieces)
			if (same_ones?[piece[1]])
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
		if (had && had[TILT_REC_CUT] == cut)
			if (reorder)
				for (var/list/piece in had[TILT_REC_PIECES])
					var/image/I = piece[1]
					I.layer = tilt_layer(T, piece[6], piece[5])
			continue
		var/list/pieces = null
		if (cut_own[building])
			pieces = unseen_pieces(T, cut)
		else
			var/list/piece = roof_piece(T)
			pieces = piece ? list(piece) : list()
		swap_pieces(had ? had[TILT_REC_PIECES] : null, pieces, null, had ? had[TILT_REC_CUT] : cuts_were?[T], cut, gone)
		raised[T] = list(TILT_UNSEEN, pieces, null, 0, cut)
		for (var/list/piece in pieces)
			run_raised(piece, angles, each, sets)
			fresh += piece[1]
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/// Puts those of the pieces in had that are the same again in the place of the ones in pieces, and returns their pictures = TRUE. They are where they should be already, and sending them again takes the client longer than finding them.
/datum/free_view/proc/raised_keep(list/had, list/pieces)
	. = list()
	for (var/n = 1 to pieces.len)
		var/list/piece = pieces[n]
		var/image/I = piece[1]
		for (var/list/old as anything in had)
			var/image/was = old[1]
			if (.[was] || was.loc != I.loc || old.len != piece.len || old[2] != piece[2] || old[3] != piece[3] || old[4] != piece[4] || old[5] != piece[5] || old[6] != piece[6])
				continue
			var/list/laid = tilt_laid(was)
			if (was.icon != I.icon || was.icon_state != I.icon_state || was.override != I.override || !(laid ~= tilt_laid(I)))
				continue
			for (var/k = 7 to piece.len)
				old[k] = piece[k]
			var/shade = tilt_shade_of(I)
			if (json_encode(tilt_shade_of(was)) != json_encode(shade))
				tilt_shade(was, shade)
			if (abs(was.layer - I.layer) > TILT_PART / 10)
				was.layer = I.layer
			pieces[n] = old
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
		if (D.loc == T && !D.density && reader.wall_beside(T, storey_of(D)))
			ajar["[storey_of(D)]"] = D
	parts += list(ajar)
	return walls.len || openings.len || ajar.len || parts[4] || parts[5] ? parts : null

/// Reads what T has raised, for the looks to come.
/datum/free_view/proc/read_site(turf/T)
	// Spread out, so the tiles are not all read again in one tick.
	scanned[T] = world.time + TILT_RESCAN + (T.x * 3 + T.y * 7) % 10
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

/// Returns a text that is another one whenever a wall, floor, roof or anything else built on T, whose parts are these, looks different.
/datum/free_view/proc/site_stamp(turf/T, list/parts)
	. = "\ref[T.appearance]"
	for (var/obj/A in T) // any storey
		if (A.loc == T && !isitem(A))
			. += "\ref[A]\ref[A.appearance]"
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
		if (opening && !storey_of(A) && tilt_faces_seen(T, hidden))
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

/// Returns whether the roof of T is over a door or window in a wall that has none over it: the top of the wall runs on there.
/datum/free_view/proc/roof_in_wall(turf/T, list/parts)
	if (!parts[2]["[parts[4]]"])
		return FALSE
	var/atom/wall = parts[1]["[parts[4]]"]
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
	hall_rows = list()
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
/datum/free_view/proc/hall_hide(list/tiles)
	if (!ishuman(owner.mob))
		return
	var/list/kept_out = list()
	for (var/turf/T as anything in tiles)
		if (!site_parts(T))
			continue
		var/cut = tilt_cut(T)
		var/shown_to = cut == 99 || cut <= view_storey ? 0 : cut
		for (var/atom/movable/A in T) // any storey
			var/level = A.invisibility ? storey_from_hide_level(A.invisibility) : 0
			if (level > shown_to || level < 0)
				kept_out[A] = TRUE
	var/mob/living/human/H = owner.mob
	H.loft_under_blanks = storey_sight_blanks_apply(owner, H.loft_under_blanks, kept_out)
	fade_creatures(H.loft_under_blanks)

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
	var/way = quarter + (side == "front" ? 180 : side == "right" ? 90 : side == "left" ? 270 : 0)
	return get_step(T, angle2dir(way % 360))

/// Returns what a tile shows raised, as list(list(image, side, up, tall, part, storey, colour, the turf whose light it takes, that light)): its walls up to storey cut (a half: whole up to there, and open above), its upper floors and its roof.
/datum/free_view/proc/raised_pieces(turf/T, cut)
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
	for (var/obj/A in T) // any storey
		if (A.loc == T && (istype(A, /obj/roof) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_ghost) || (istype(A, /obj/structure/loft) && storey_of(A) > 0) || floor_up(A)))
			. += list(blank_piece(A))
	// The walls beside it, and how high those are left: a side is only drawn where it shows.
	var/list/next = list()
	var/list/next_open = list()
	var/list/next_cut = list()
	var/atom/base = free_view_carrier(T)
	for (var/side in swing_tiles[T] || leaning_tiles[T] ? list("front", "left", "right", "back") : list("front", "left", "right"))
		var/turf/N = beside(T, side)
		var/list/beyond = N ? site_parts(N) : null
		next[side] = beyond ? beyond[1] : list()
		next_open[side] = beyond ? beyond[2] : list()
		next_cut[side] = N ? tilt_cut(N) : 0
		if (cut == view_storey && next[side]["[cut]"] && tile_unseen(N))
			next[side] = list() // a wall out of sight isn't drawn, and leaves the end of this one bare
	for (var/s = 0 to min(top, round(cut)))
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
		var/list/style = tilt_wall_style(T, wall)
		var/colour = style ? style[2] : side_view_colour(wall)
		var/texture = style ? style[1] : wall.tilt_texture()
		var/atom/hung = s || lintel ? base : (opening || wall)
		for (var/side in next)
			// Between two windows in a row there is no side to see, or the row would read as a line of blocks.
			var/obj/structure/simple_door/end = next_open[side]["[s]"]
			if ((next[side]["[s]"] || (end && (opening || stub))) && (stub || next_cut[side] > s) && (!istype(end) || door_in_wall(end)))
				continue
			var/turf/faced = beside(T, side) || T
			var/area/outer = get_area(faced)
			var/inside = style && outer && outer.location == AREA_INSIDE
			. += list(raised_piece(hung, stub ? null : opening, side_view_blend(inside ? style[4] : colour, "#000000", side == "front" ? 0.1 : 0.3), side, up, tall, TILT_FACE, s, FALSE, faced, inside ? style[3] : texture))
		. += list(raised_piece(hung, null, side_view_blend(colour, "#000000", 0.4), "top", up + tall, 0, TILT_TOP, s, !s && !lintel, opening ? get_turf(wall) : null)) // over a window the top is as light as the wall beside it, not as the room
	var/obj/structure/loft/lift_car/car = T == centre ? ride_floor() : null
	if (car && car.storey > round(cut))
		. += lift_pieces(car, NORTH | SOUTH | EAST | WEST, car.storey * TILT_STOREY, car.storey) // the player is on it, under the floor it has left
	if (roof && cut > top + 1 && !roof_in_wall(T, parts))
		. += list(roof_top(T, roof, top))

/// Returns what a tile that is out of sight shows raised, in the building round the player's hall: its upper storeys, which go on from those of the tiles beside it, and a dark block in place of whatever is on the ground there.
/datum/free_view/proc/unseen_pieces(turf/T, cut)
	. = list()
	for (var/list/piece as anything in raised_pieces(T, cut))
		if (piece[8] && (piece[6] || piece[5] == TILT_CREATURES)) // the roof of a building without upper storeys counts as on the ground
			. += list(piece)
	var/tall = cut <= view_storey ? TILT_STUB : TILT_STOREY
	for (var/side in list("top", "front", "left", "right")) // a block beside it covers the side between them
		var/top = side == "top"
		var/list/piece = raised_piece(T, null, "#ffffff", side, top ? tall : 0, top ? 0 : tall, top ? TILT_TOP : TILT_FACE, 0)
		piece[7] = null // in no light: that would tell of the room
		var/image/I = piece[1]
		var/shade = (top ? TILT_DARK : TILT_DARK * 0.7) / 255
		I.color = list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,1, shade,shade,shade,0)
		. += list(piece)

/// Returns the raised piece for upper floor boards on storey s of T, with the picture of what is laid there.
/datum/free_view/proc/floor_piece(turf/T, obj/boards, up, s)
	var/obj/top = boards
	for (var/obj/covers/C in T) // any storey
		if (floor_up(C) && storey_of(C) == s)
			top = C
	. = raised_piece(free_view_carrier(T), null, "#ffffff", "laid", up, 0, TILT_TOP, s)
	var/mutable_appearance/M = new
	M.icon = tilt_floor_picture(top)
	M.color = top.color
	M.appearance_flags = RESET_COLOR
	M.blend_mode = BLEND_MULTIPLY // on the light, which is the piece itself
	M.plane = FLOAT_PLANE
	M.layer = FLOAT_LAYER
	tilt_cover(.[1], M)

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
	return istype(A, /obj/covers) && !A.density && storey_of(A) > 0 && !tilt_solid(A)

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
	return reader && (wall_gone(A, T) || ceiling_gone(A, T) || (tilt_hang(A) && floor_hides(A, T)))

/// Returns whether A hangs on a wall that is cut away for the player.
/datum/free_view/proc/wall_gone(obj/A, turf/T)
	if (!isobj(A) || A.density || (!site_parts(T) && !tilt_wall_light(A)))
		return FALSE
	var/s = max(0, storey_of(A))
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
	return istype(A) && A.tilt_ceiling && !ceiled(T, max(0, storey_of(A)) + 1)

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
	return max(0, storey_of(owner.mob) * TILT_STOREY + view_ground) / (world.icon_size * owner.view_squash)

/// Returns whether a floor or roof that is drawn lies between the viewer and the middle of A, a thing on T. Every storey up covers what stands TILT_STOREY pixels of the screen farther away.
/datum/free_view/proc/floor_hides(atom/A, turf/T)
	if (!T)
		return FALSE
	var/s = max(0, storey_of(A))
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

/// Returns one raised piece, hung on atom hung: plain in colour, or with opening's own picture on it. over: it stands in for the atom's own picture.
/datum/free_view/proc/raised_piece(atom/hung, atom/opening, colour, side, up, tall, part, storey, over = FALSE, turf/lit_by = null, texture = null)
	var/image/I = new /image/free_view_picture('icons/effects/tilt_ground.dmi', hung, "light")
	if (!isnull(ground_base))
		var/high = ground_of(get_turf(hung))
		if (side != "top" && !storey)
			// A wall on a slope goes down to the lowest corner of its tile.
			var/list/C = ground_corners[get_turf(hung)]
			var/low = min(C[1], C[2], C[3], C[4])
			tall += high - low
			high = low
		up += high
	if (!lit_by)
		lit_by = get_turf(hung)
	var/light = tile_light(lit_by)
	. = list(I, side, up, tall, part, storey, colour, lit_by, light)
	I.color = piece_shade(.)
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA // not kept together: the light's colours would run over what lies on it
	I.plane = TILT_PLANE
	I.layer = tilt_layer(hung, storey, part)
	I.override = over
	if (texture)
		tilt_wall_cover(I, texture, storey ? up - storey * TILT_STOREY : (side == "top" ? 0 : max(0, up)), tall)
	if (opening && side != "top")
		// Its light is on the outer of two, so that can change (light_pieces()) while a painted door keeps its paint.
		var/mutable_appearance/M = new
		var/mutable_appearance/shows = new
		var/pane = !istype(opening, /obj/structure/simple_door)
		shows.icon = pane ? tilt_wall_cut(istype(opening, /obj/structure/window_frame) ? "broken" : "window", 1, TILT_PANE) : opening.icon
		shows.icon_state = pane ? "" : opening.icon_state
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
		I.overlays += M

/datum/orbit_map_turn/free/planes()
	. = ..()
	if (owner && owner.view_squash != 1)
		. += TILT_PLANE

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
	var/on = view_squash == 1 || (free_view && !free_view.tip_to)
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
