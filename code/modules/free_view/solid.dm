// Furniture with a shape on a tilted screen (tilt.dm), so it keeps its own direction when the view turns instead of facing the viewer.
//
// A table is a flat top on legs, a locker or machine is a box, a sofa is a low front, a seat and a back, so that whoever sits
// on it stays in sight, and a railing or rope is one upright face along its run. All of
// it is made from the thing's own picture: a box's side is the edge of its picture drawn out over its depth, and its lid is the
// colour of its top. Each piece hangs on the thing itself, so clicking it clicks the thing.
//
// Only pictures of one tile are made this way; taller and wider ones still stand facing the viewer (free_view_upright()).

#define SOLID_TABLE 1
#define SOLID_BOX 2
#define SOLID_FACE 3 // one upright face through the middle of the tile, along its neighbours
#define SOLID_EDGE 4 // one upright face on the side of the tile it is turned to
#define SOLID_SOFA 5
#define SOLID_CLIMB 6 // stairs, ramps, ladders and raised floors (climb.dm)
#define SOLID_SEAT_UP 9 // pixels from the floor to a sofa's seat
#define SOLID_SOFA_FRONT 12 // pixels from the tile's middle to a sofa's front
#define SOLID_SOFA_REAR 5 // and to the rear of its back, which reaches to the middle
#define SOLID_TABLE_UP 9 // pixels from the floor to a table's top
#define SOLID_LEGS 5 // rows of a table's picture that show its legs
#define SOLID_SEEN 0.03 // the sine of the angle from which a side is drawn
// Places in a solid thing's record.
#define SOLID_REC_LOOK 1
#define SOLID_REC_KEY 2
#define SOLID_REC_PIECES 3

/// Returns type = its shape for the things that have one; a type below them has the same unless it is listed too.
/proc/tilt_solid_types()
	return list(
		/obj/structure/table = SOLID_TABLE,
		/obj/structure/table/rack = SOLID_BOX,
		/obj/structure/closet = SOLID_BOX,
		/obj/structure/vending = SOLID_BOX,
		/obj/structure/bookcase = SOLID_BOX,
		/obj/structure/oven = SOLID_BOX,
		/obj/structure/oven/fireplace = 0,
		/obj/structure/piano = SOLID_BOX,
		/obj/structure/component_workbench = SOLID_BOX,
		/obj/structure/chemical_dispenser = SOLID_BOX,
		/obj/structure/props/slot_machine = SOLID_BOX,
		/obj/structure/postwar_appliance = SOLID_BOX,
		/obj/structure/hvac_unit = SOLID_BOX,
		/obj/structure/bed/chair/comfy/fancy_sofa = SOLID_SOFA,
		/obj/structure/bed/sofa = SOLID_SOFA,
		/obj/structure/bed/custsofa = SOLID_SOFA,
		/obj/structure/bed/custsofa/corner = 0,
		/obj/structure/props/sofa = SOLID_SOFA,
		/obj/structure/loft_stairs = SOLID_CLIMB,
		/obj/structure/multiz/ladder/up = SOLID_CLIMB,
		/obj/structure/multiz/ladder/ww2/up = SOLID_CLIMB,
		/obj/structure/multiz/stairs = SOLID_CLIMB,
		/obj/structure/multiz/stairs_wood = SOLID_CLIMB,
		/obj/covers = SOLID_CLIMB,
		/obj/structure/railing = SOLID_EDGE,
		/obj/structure/barricade/velvet_rope = SOLID_FACE,
		/obj/structure/grille = SOLID_FACE,
		/obj/structure/curtain = SOLID_FACE,
		/obj/structure/storage_container/rack/clothes_rail = SOLID_FACE,
		/obj/structure/storage_container/rack/tool_rack = SOLID_FACE,
		/obj/structure/storage_container/rack/weapon_rack = SOLID_FACE)

var/global/list/tilt_solid_cache = null // lazy: type = its shape, or 0

/// Returns the shape of A on a tilted screen, or 0 when it has none.
/proc/tilt_solid(atom/A)
	LAZYINITLIST(tilt_solid_cache)
	. = tilt_solid_cache[A.type]
	if (isnull(.))
		. = 0
		var/nearest = null
		var/list/kinds = tilt_solid_types()
		for (var/kind in kinds)
			if (istype(A, kind) && (!nearest || ispath(kind, nearest)))
				nearest = kind
				. = kinds[kind]
		if (. == SOLID_CLIMB && istype(A, /obj/covers))
			var/obj/covers/C = A
			if (!C.stairs && !C.ramp_sections && !C.deck_height)
				. = 0 // most floors lie flat
		tilt_solid_cache[A.type] = .
	if (!. || (. == SOLID_CLIMB && !tilt_climb(A)))
		return 0
	var/list/size = free_view_icon_size(A.icon)
	if (size[1] != 32 || size[2] != 32)
		return 0
	if (. == SOLID_TABLE)
		var/obj/structure/table/T = A
		if (T.flipped)
			return 0
	if (. == SOLID_SOFA && istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		if (B.modular_furniture_shape)
			return 0

/// Returns how far up A stands because of the table it is on.
/proc/tilt_on_table(atom/A)
	if (!isitem(A) || !isturf(A.loc))
		return 0
	var/obj/structure/table/T = storey_locate_at(/obj/structure/table, A.loc, storey_of(A))
	return T && tilt_solid(T) == SOLID_TABLE ? SOLID_TABLE_UP : 0

/// Returns how far up someone sits because of the sofa they are on.
/proc/tilt_on_sofa(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	return M.buckled && tilt_solid(M.buckled) == SOLID_SOFA ? round(SOLID_SEAT_UP / 2) : 0

// ---- What a picture is made of ----

var/global/list/tilt_art_cache = null // lazy: picture = list(first column, last column, first row, last row, side, colour of its top)
var/global/list/tilt_table_cache = null // lazy: picture = list(top, legs)

/// Returns what the sides and lid of a box with this picture are made of: list(first column, last column, first row, last row, the side drawn out, the lid's colour), or null for an empty picture.
/proc/tilt_art(from, state, dir)
	LAZYINITLIST(tilt_art_cache)
	var/key = "\ref[from]|[state]|[dir]"
	if (key in tilt_art_cache)
		return tilt_art_cache[key]
	var/icon/I = icon(from, state, dir, 1)
	var/x1 = 0
	var/x2 = 0
	var/y1 = 0
	var/y2 = 0
	for (var/x = 1, x <= 32 && !x1, x++)
		for (var/y = 1 to 32)
			if (I.GetPixel(x, y))
				x1 = x
				break
	if (!x1)
		tilt_art_cache[key] = null
		return null
	for (var/x = 32, x >= x1 && !x2, x--)
		for (var/y = 1 to 32)
			if (I.GetPixel(x, y))
				x2 = x
				break
	for (var/y = 1, y <= 32 && !y1, y++)
		for (var/x = x1 to x2)
			if (I.GetPixel(x, y))
				y1 = y
				break
	for (var/y = 32, y >= y1 && !y2, y--)
		for (var/x = x1 to x2)
			if (I.GetPixel(x, y))
				y2 = y
				break
	// The outermost column is often an outline: the one inside it has the colours of the side.
	var/icon/side = icon(from, state, dir, 1)
	var/column = max(x1, x2 - 2)
	side.Crop(column, 1, column, 32)
	side.Scale(32, 32)
	var/lid = I.GetPixel(round((x1 + x2) / 2), max(y1, y2 - 2)) || "#808080"
	. = list(x1, x2, y1, y2, side, copytext(lid, 1, 8))
	tilt_art_cache[key] = .

/// Returns a table's picture in two: list(its top, filling the tile, and its legs). alone: the picture of such a table with none beside it, whose legs show where the floor is. With legs FALSE the whole picture is top, since a table in front of it stands where its legs would be.
/proc/tilt_table_art(from, state, dir, legs, alone)
	LAZYINITLIST(tilt_table_cache)
	var/key = "\ref[from]|[state]|[dir]|[legs]"
	. = tilt_table_cache[key]
	if (.)
		return
	var/icon/top = icon(from, state, dir, 1)
	var/icon/skirt = null
	if (legs)
		var/list/art = tilt_art(from, state, dir)
		var/list/single = tilt_art(from, alone, SOUTH) || art
		var/first = single ? single[3] : 1
		skirt = icon(from, state, dir, 1)
		skirt.Crop(1, first, 32, first + SOLID_LEGS - 1)
		skirt.Scale(32, 32)
		top.Crop(1, first + SOLID_LEGS, 32, art ? art[4] : 32)
		top.Scale(32, 32)
	. = list(top, skirt)
	tilt_table_cache[key] = .

var/global/list/tilt_sofa_cache = null // lazy: picture = list(front, seat, back, rear, middle, width, height of the back)

/// Returns a sofa's pictures, each filling a tile: list(its front, its seat, the front of its back, its rear, how far its middle is from the tile's, its width, how tall its back is), or null for an empty picture.
/proc/tilt_sofa_art(from, state)
	LAZYINITLIST(tilt_sofa_cache)
	var/key = "\ref[from]|[state]"
	. = tilt_sofa_cache[key]
	if (.)
		return
	var/list/art = tilt_art(from, state, SOUTH)
	if (!art)
		return null
	// Seen from the front, the lowest third of the picture is the front, the next quarter the seat and the rest the back.
	var/tall = art[4] - art[3] + 1
	var/seat = art[3] + max(1, round(tall * 0.3))
	var/back = max(seat + 1, seat + round(tall * 0.27))
	. = list()
	for (var/list/rows in list(list(art[3], seat - 1), list(seat, back - 1), list(min(back, art[4]), art[4])))
		var/icon/I = icon(from, state, SOUTH, 1)
		I.Crop(art[1], rows[1], art[2], max(rows[1], rows[2]))
		I.Scale(32, 32)
		. += I
	var/list/behind = tilt_art(from, state, NORTH)
	var/icon/rear = icon(from, state, behind ? NORTH : SOUTH, 1) // some have one direction only
	behind = behind || art
	rear.Crop(behind[1], behind[3], behind[2], behind[4])
	rear.Scale(32, 32)
	. += list(rear, (art[1] + art[2] - 1) / 2 - 16, art[2] - art[1] + 1, SOLID_SEAT_UP + max(6, art[4] - back + 1))
	tilt_sofa_cache[key] = .

// ---- Where its faces are ----

/// Returns the matrix of a face on ground turned off by off degrees. place is list(x, y, along x, along y) for an upright one: the middle of its foot from the middle of the tile, and the way its picture runs, both as the screen's quarter has them. With two numbers more it is a flat one: list(x, y, then the matrix it is laid with), and with a third a slope that rises by tall.
/proc/tilt_face_matrix(list/place, off, squash, up, tall)
	var/qx = sin(off) / squash
	var/qy = cos(off) / squash
	if (place.len > 6)
		// A slope: what is farther up its picture is also higher, by as many pixels as the last number over the whole of it.
		var/rise = tall / 32
		return matrix(place[3], place[4] + rise * qx, place[1] + up * qx, place[5], place[6] + rise * qy, place[2] + up * qy)
	if (place.len > 4)
		return matrix(place[3], place[4], place[1] + up * qx, place[5], place[6], place[2] + up * qy)
	var/k = tall / 32
	var/mid = up + tall / 2
	return matrix(place[3], k * qx, place[1] + mid * qx, place[4], k * qy, place[2] + mid * qy)

/// Returns the place of an upright face with its foot's middle at x, y whose picture runs toward ax, ay.
/datum/free_view/proc/upright_place(x, y, ax, ay)
	return free_view_screen_offset(x, y, quarter) + free_view_screen_offset(ax, ay, quarter)

/// Returns the place of a flat picture at x, y, wide and deep of a tile, laid the way the map lies.
/datum/free_view/proc/flat_place(x, y, wide = 1, deep = 1)
	var/list/right = free_view_screen_offset(wide, 0, quarter)
	var/list/far = free_view_screen_offset(0, deep, quarter)
	return free_view_screen_offset(x, y, quarter) + list(right[1], far[1], right[2], far[2])

/// Returns the sides of a tile that face the viewer at any time in the leg in hand, as directions of the map.
/datum/free_view/proc/sides_seen()
	. = 0
	for (var/off in leg_angles())
		var/x = -sin(quarter + off)
		var/y = -cos(quarter + off)
		if (abs(x) > SOLID_SEEN)
			. |= x > 0 ? EAST : WEST
		if (abs(y) > SOLID_SEEN)
			. |= y > 0 ? NORTH : SOUTH

// ---- The pieces ----

/// Returns one piece of A: the picture source (an icon, or A itself) on a face at place, in the record raised_piece() describes. rows: how far toward the viewer it is ordered, in tiles.
/datum/free_view/proc/solid_piece(atom/A, source, state, colour, list/place, up, tall, storey, part, rows = 0, over = FALSE)
	var/image/I = null
	if (source == A)
		I = picture_of(A)
		I.dir = SOUTH
	else
		I = new /image/free_view_picture(source, A, state)
		I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA | KEEP_TOGETHER
		I.alpha = A.alpha
	I.override = over
	var/turf/T = get_turf(A)
	var/light = tile_light(T)
	if (!colour)
		colour = A.color || "#ffffff"
	I.color = tilt_lit(colour, light)
	I.plane = TILT_PLANE
	part += TILT_THINGS + rows * TILT_ROW_PARTS
	I.layer = tilt_layer(A, storey, part)
	return list(I, "[json_encode(place)]", up, tall, part, storey, istext(colour) ? colour : null, T, light, place)

/// Returns whether the tile to one side of A has another of its shape on A's storey.
/proc/tilt_joined(atom/A, way, kind)
	return !!storey_locate_at(kind, get_step(A, way), storey_of(A))

/// Returns the pieces of solid thing A.
/datum/free_view/proc/solid_pieces(atom/A, shape, seen)
	. = list()
	var/storey = storey_of(A)
	var/lift = storey * TILT_STOREY + (shape == SOLID_CLIMB ? 0 : on_climb(A))
	switch (shape)
		if (SOLID_TABLE)
			var/front = tilt_joined(A, SOUTH, /obj/structure/table)
			var/list/art = tilt_table_art(A.icon, A.icon_state, A.dir, !front, initial(A.icon_state))
			. += list(solid_piece(A, art[1], "", null, flat_place(0, 0), lift + SOLID_TABLE_UP, 0, storey, 0, 0, TRUE))
			for (var/way in cardinal)
				if (!(seen & way) || (way == SOUTH ? front : tilt_joined(A, way, /obj/structure/table)))
					continue
				. += list(solid_side(A, art[2] || art[1], way, 16, 16, lift, SOLID_TABLE_UP, storey))
		if (SOLID_BOX)
			var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
			if (!art)
				return
			var/x = (art[1] + art[2] - 1) / 2 - 16
			var/wide = art[2] - art[1] + 1
			var/deep = clamp(wide * 0.7, 10, 20)
			var/y = min(art[3] - 1, 16) - 16 + deep / 2 // the middle of its foot
			var/up = lift - (art[3] - 1)
			. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(art[6], "#ffffff", 0.08), flat_place(x, y, wide / 32, deep / 32), up + art[4], 0, storey, 0.02, 0, !(seen & (NORTH | SOUTH))))
			if (seen & (NORTH | SOUTH))
				var/turned = seen & SOUTH ? 1 : -1
				. += list(solid_piece(A, A, null, null, upright_place(0, y - turned * deep / 2, turned, 0), up, 32, storey, 0.01, 0, TRUE))
			for (var/way in list(EAST, WEST))
				if (seen & way)
					var/turned = way == EAST ? 1 : -1
					. += list(solid_piece(A, art[5], "", "#9e9e9e", upright_place(x + turned * wide / 2, y, 0, turned * deep / 32), up, 32, storey, 0))
		if (SOLID_CLIMB)
			. += climb_pieces(A, tilt_climb(A), seen, lift, storey)
		if (SOLID_SOFA)
			. += sofa_pieces(A, seen, lift, storey)
		if (SOLID_FACE, SOLID_EDGE)
			var/way = A.dir
			if (shape == SOLID_FACE)
				var/kind = A.type
				var/across = tilt_joined(A, EAST, kind) || tilt_joined(A, WEST, kind)
				var/along = tilt_joined(A, NORTH, kind) || tilt_joined(A, SOUTH, kind)
				way = across == along ? (A.dir & (EAST | WEST) ? EAST : SOUTH) : (along ? EAST : SOUTH)
			else if (way & (way - 1))
				way &= NORTH | SOUTH // a corner is drawn as its long side
			var/out = shape == SOLID_EDGE ? 15 : 0
			var/x = way == EAST ? out : way == WEST ? -out : 0
			var/y = way == NORTH ? out : way == SOUTH ? -out : 0
			var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
			var/up = lift - (art ? art[3] - 1 : 0)
			// It is seen from both sides, always the right way round.
			var/turned = way & (NORTH | SOUTH) ? (seen & SOUTH ? 1 : -1) : (seen & EAST ? 1 : -1)
			var/list/place = way & (NORTH | SOUTH) ? upright_place(x, y, turned, 0) : upright_place(x, y, 0, turned)
			. += list(solid_piece(A, A, null, null, place, up, 32, storey, 0, shape == SOLID_EDGE ? (seen & way ? 0.45 : -0.45) : 0, TRUE))

/// Returns whether another sofa stands to one side of A.
/proc/tilt_sofa_beside(atom/A, way)
	for (var/obj/O in get_step(A, way)) // any storey
		if (O.dir == A.dir && tilt_solid(O) == SOLID_SOFA && storey_of(O) == storey_of(A))
			return TRUE
	return FALSE

/// Returns the pieces of sofa A. Its back is drawn over whoever sits there when it is between them and the viewer.
/datum/free_view/proc/sofa_pieces(atom/A, seen, lift, storey)
	. = list()
	var/from = A.icon
	var/state = A.icon_state
	if (!state && istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A // drawn as an overlay (bed.dm update_icon())
		from = 'icons/obj/bed_chair.dmi'
		state = B.base_icon
	var/list/art = tilt_sofa_art(from, state)
	if (!art)
		return
	var/way = A.dir & (A.dir - 1) ? A.dir & (NORTH | SOUTH) : A.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0 // the way it faces
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ax = -fy // and the way its picture runs, seen from the front
	var/ay = fx
	var/mx = ax * art[5]
	var/my = ay * art[5]
	var/wide = art[6] / 32
	var/top = art[7]
	var/before = seen & way ? 0 : 0.3 // rows nearer than the sitter
	// Flat pieces: their picture runs along the sofa, and up the picture is toward its back.
	var/list/along = free_view_screen_offset(ax * wide, ay * wide, quarter)
	var/list/seat_far = free_view_screen_offset(-fx * SOLID_SOFA_FRONT / 32, -fy * SOLID_SOFA_FRONT / 32, quarter)
	var/list/lid_far = free_view_screen_offset(-fx * SOLID_SOFA_REAR / 32, -fy * SOLID_SOFA_REAR / 32, quarter)
	var/list/seat_at = free_view_screen_offset(mx + fx * SOLID_SOFA_FRONT / 2, my + fy * SOLID_SOFA_FRONT / 2, quarter)
	var/list/lid_at = free_view_screen_offset(mx - fx * SOLID_SOFA_REAR / 2, my - fy * SOLID_SOFA_REAR / 2, quarter)
	. += list(solid_piece(A, art[2], "", null, seat_at + list(along[1], seat_far[1], along[2], seat_far[2]), lift + SOLID_SEAT_UP, 0, storey, 0, 0, TRUE))
	var/list/lid = tilt_art(from, state, SOUTH)
	. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", lid[6], lid_at + list(along[1], lid_far[1], along[2], lid_far[2]), lift + top, 0, storey, 0.02, before))
	if (seen & way)
		. += list(solid_piece(A, art[1], "", null, upright_place(mx + fx * SOLID_SOFA_FRONT, my + fy * SOLID_SOFA_FRONT, ax * wide, ay * wide), lift, SOLID_SEAT_UP, storey, 0.01))
		. += list(solid_piece(A, art[3], "", null, upright_place(mx, my, ax * wide, ay * wide), lift + SOLID_SEAT_UP, top - SOLID_SEAT_UP, storey, 0.01))
	if (seen & turn(way, 180))
		. += list(solid_piece(A, art[4], "", null, upright_place(mx - fx * SOLID_SOFA_REAR, my - fy * SOLID_SOFA_REAR, -ax * wide, -ay * wide), lift, top, storey, 0.02, before))
	for (var/hand in list(1, -1))
		var/side = turn(way, 90 * hand) // left of the way it faces, then right
		if (!(seen & side) || tilt_sofa_beside(A, side))
			continue
		var/ex = mx - ax * hand * art[6] / 2
		var/ey = my - ay * hand * art[6] / 2
		// The low end under the seat, and the taller one of its back.
		var/middle = (SOLID_SOFA_FRONT - SOLID_SOFA_REAR) / 2
		var/deep = (SOLID_SOFA_FRONT + SOLID_SOFA_REAR) / 32
		. += list(solid_piece(A, lid[5], "", "#a8a8a8", upright_place(ex + fx * middle, ey + fy * middle, fx * deep, fy * deep), lift, SOLID_SEAT_UP, storey, 0.01))
		. += list(solid_piece(A, lid[5], "", "#a8a8a8", upright_place(ex - fx * SOLID_SOFA_REAR / 2, ey - fy * SOLID_SOFA_REAR / 2, fx * SOLID_SOFA_REAR / 32, fy * SOLID_SOFA_REAR / 32), lift, top, storey, 0.02, before))

/// Returns the skirt of A on side way of a shape that reaches half_x and half_y from the tile's middle.
/datum/free_view/proc/solid_side(atom/A, source, way, half_x, half_y, up, tall, storey)
	var/list/place
	switch (way)
		if (SOUTH)
			place = upright_place(0, -half_y, 1, 0)
		if (NORTH)
			place = upright_place(0, half_y, -1, 0)
		if (EAST)
			place = upright_place(half_x, 0, 0, 1)
		if (WEST)
			place = upright_place(-half_x, 0, 0, -1)
	return solid_piece(A, source, "", way & (EAST | WEST) ? "#a8a8a8" : null, place, up, tall, storey, -0.02)

/// Brings solid thing A's pieces up to date and marks it kept. seen: the sides that face the viewer (sides_seen()).
/datum/free_view/proc/solid_look(atom/A, shape, seen, list/kept, list/angles, each, list/sets, list/fresh, list/gone, reorder)
	var/list/had = solids[A]
	var/key = "[seen],[quarter],[A.dir],[A.x],[A.y]"
	if (shape == SOLID_CLIMB)
		climbs[A.loc] = A
		key += climb_key(A)
	else
		key += ",[on_climb(A)]"
	if ((shape == SOLID_TABLE || shape == SOLID_FACE) && had && looks % 3 && findtext(had[SOLID_REC_KEY], key, 1, length(key) + 1))
		key = had[SOLID_REC_KEY]
	else if (shape == SOLID_TABLE || shape == SOLID_FACE)
		// Its neighbours decide where it ends. They are asked every third look.
		key += ","
		for (var/way in cardinal)
			key += tilt_joined(A, way, shape == SOLID_TABLE ? /obj/structure/table : A.type) ? "1" : "0"
	if (had && had[SOLID_REC_LOOK] == A.appearance && had[SOLID_REC_KEY] == key)
		kept[A] = had
		if (reorder)
			for (var/list/piece in had[SOLID_REC_PIECES])
				var/image/I = piece[1]
				I.layer = tilt_layer(A, piece[6], piece[5])
		return
	if (had)
		for (var/list/piece in had[SOLID_REC_PIECES])
			gone += piece[1]
	var/list/pieces = solid_pieces(A, shape, seen)
	kept[A] = list(A.appearance, key, pieces)
	for (var/list/piece in pieces)
		run_raised(piece, angles, each, sets)
		fresh += piece[1]

#undef SOLID_TABLE
#undef SOLID_BOX
#undef SOLID_FACE
#undef SOLID_EDGE
#undef SOLID_SOFA
#undef SOLID_CLIMB
#undef SOLID_SEAT_UP
#undef SOLID_SOFA_FRONT
#undef SOLID_SOFA_REAR
#undef SOLID_TABLE_UP
#undef SOLID_LEGS
#undef SOLID_SEEN
#undef SOLID_REC_LOOK
#undef SOLID_REC_KEY
#undef SOLID_REC_PIECES
