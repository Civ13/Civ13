// Furniture with a shape on a tilted screen (tilt.dm), so it keeps its own direction when the view turns instead of facing the viewer.
//
// A table or bed is a flat top on legs, a locker or machine is a box, a sofa (sofas.dm), chair or toilet is a low front, a seat and a back, so that whoever sits
// on it stays in sight, and a railing or rope is one upright face along its run. All of
// it is made from the thing's own picture: a box's side is the edge of its picture drawn out over its depth, and its lid is the
// colour of its top. Each piece hangs on the thing itself, so clicking it clicks the thing.
//
// Only pictures of one tile are made this way; taller and wider ones still stand facing the viewer (free_view_upright()).
//
// A thing that runs on from tile to tile, such as a truss, can list its own faces (tilt_faces()). They meet at every
// bearing, where pictures from every side (models.dm) would show a step between two tiles.

#define SOLID_STOOL_BACK 5 // how thick the back of a toilet is
#define SOLID_TABLE_UP 9 // pixels from the floor to a table's top
#define SOLID_LEGS 5 // rows of a bed's picture that show its legs; a table has its own number (tilt_legs)
#define SOLID_SEEN 0.03 // the sine of the angle from which a side is drawn
// Places in a solid thing's record.
#define SOLID_REC_LOOK 1
#define SOLID_REC_KEY 2
#define SOLID_REC_PIECES 3
#define SOLID_REC_DENSE 4

/obj/structure/var/tilt_shape = null // Its shape on a tilted screen (TILT_SHAPE_...), over what tilt_solid_types() says; 0 for none.

/// Returns the faces of a thing with TILT_SHAPE_OWN, each as list(icon_state, how it stands: "lid" flat, "front" or "back" seen from that side only or "both", x, y, up), or null.
/// x and y are the middle of its foot from the tile's middle, and up its height over the floor, when the thing faces south.
/// Pictures are drawn at their own size: a flat one covers the tile, an upright one has its foot in its lowest row.
/obj/structure/proc/tilt_faces()
	return null

/// Returns type = its shape for the things that have one; a type below them has the same unless it is listed too.
/proc/tilt_solid_types()
	return list(
		/obj/structure/table = TILT_SHAPE_TABLE,
		/obj/structure/table/rack = TILT_SHAPE_BOX,
		/obj/structure/closet = TILT_SHAPE_BOX,
		/obj/structure/vending = TILT_SHAPE_BOX,
		/obj/structure/bookcase = TILT_SHAPE_BOX,
		/obj/structure/oven = TILT_SHAPE_BOX,
		/obj/structure/oven/fireplace = 0,
		/obj/structure/piano = TILT_SHAPE_BOX,
		/obj/structure/component_workbench = TILT_SHAPE_BOX,
		/obj/structure/chemical_dispenser = TILT_SHAPE_BOX,
		/obj/structure/props/slot_machine = TILT_SHAPE_BOX,
		/obj/structure/postwar_appliance = TILT_SHAPE_BOX,
		/obj/structure/hvac_unit = TILT_SHAPE_BOX,
		/obj/structure/bed = TILT_SHAPE_TABLE,
		/obj/structure/bed/bedroll = 0,
		/obj/structure/bed/hammock = 0,
		/obj/structure/bed/chair = TILT_SHAPE_CHAIR,
		/obj/structure/bed/chair/carseat = 0,
		/obj/structure/bed/chair/commander = 0,
		/obj/structure/bed/chair/drivers = 0,
		/obj/structure/bed/chair/gunner = 0,
		/obj/structure/bed/chair/loader = 0,
		/obj/structure/bed/chair/mgunner = 0,
		/obj/structure/bed/chair/wheelchair = 0,
		/obj/structure/bed/chair/sofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/chair/comfy/diner_booth = TILT_SHAPE_SOFA,
		/obj/structure/bed/chair/comfy/fancy_sofa = TILT_SHAPE_SOFA,
		/obj/structure/medicalbed = TILT_SHAPE_TABLE,
		/obj/structure/toilet = TILT_SHAPE_STOOL,
		/obj/structure/toilet/outhouse = 0,
		/obj/structure/toilet/pit_latrine = 0,
		/obj/structure/tent = TILT_SHAPE_OWN,
		/obj/structure/vehicleparts/frame = TILT_SHAPE_CAR,
		/obj/structure/vehicleparts/movement = TILT_SHAPE_CAR,
		/obj/structure/vehicleparts/license_plate = TILT_SHAPE_CAR,
		/obj/structure/bedsheetbin = TILT_SHAPE_BOX,
		/obj/structure/modular_computer/desktop = TILT_SHAPE_BOX,
		/obj/structure/bed/sofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/custsofa = TILT_SHAPE_SOFA,
		/obj/structure/bed/custsofa/corner = 0,
		/obj/structure/props/sofa = TILT_SHAPE_SOFA,
		/obj/structure/loft_stairs = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/ladder = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/stairs = TILT_SHAPE_CLIMB,
		/obj/structure/multiz/stairs_wood = TILT_SHAPE_CLIMB,
		/obj/covers = TILT_SHAPE_CLIMB,
		/turf/floor/trench = TILT_SHAPE_PIT,
		/obj/structure/railing = TILT_SHAPE_EDGE,
		/obj/structure/simple_door = TILT_SHAPE_DOOR,
		/obj/structure/lift_platform = TILT_SHAPE_LIFT,
		/obj/structure/barricade/velvet_rope = TILT_SHAPE_FACE,
		/obj/structure/grille = TILT_SHAPE_FACE,
		/obj/structure/curtain = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/clothes_rail = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/tool_rack = TILT_SHAPE_FACE,
		/obj/structure/storage_container/rack/weapon_rack = TILT_SHAPE_FACE)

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
		if (istype(A, /obj/structure))
			var/obj/structure/S = A
			if (!isnull(S.tilt_shape))
				. = S.tilt_shape
		if (. == TILT_SHAPE_CLIMB && istype(A, /obj/covers))
			var/obj/covers/C = A
			if (!C.stairs && !C.ramp_sections && !C.deck_height)
				. = 0 // most floors lie flat
		tilt_solid_cache[A.type] = .
	if (!. || tilt_model(A) || (. == TILT_SHAPE_CLIMB && !tilt_climb(A)))
		return 0
	if (. == TILT_SHAPE_OWN)
		return
	if (. == TILT_SHAPE_CAR)
		return tilt_car_part(A) ? . : 0
	var/list/size = free_view_icon_size(A.icon)
	if (size[1] != 32 || size[2] != 32)
		return 0
	if (istype(A, /obj/structure/table))
		var/obj/structure/table/T = A
		if (T.flipped)
			return 0
	if (istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		if (B.modular_furniture_shape)
			return 0

/// Returns how far up A stands because of the table it is on.
/proc/tilt_on_table(atom/A)
	if (!isitem(A) || !isturf(A.loc))
		return 0
	var/turf/at = A.loc
	var/obj/structure/table/T = locate() in at // any storey
	if (!T)
		return 0
	var/s = civ_storey_fast(A)
	if (civ_storey_fast(T) != s)
		T = null
		for (var/obj/structure/table/T2 in at) // any storey
			if (civ_storey_fast(T2) == s)
				T = T2
				break
	return T && tilt_solid(T) == TILT_SHAPE_TABLE ? SOLID_TABLE_UP : 0

/// Returns how far up someone is because of what they sit or lie on.
/proc/tilt_on_seat(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	if (!M.buckled || tilt_car_over(M.buckled.loc)) // a car's seat is as low as its roof asks for
		return 0
	if (istype(M.buckled, /obj/item/weapon/barstool))
		return 11
	if (istype(M.buckled, /obj/structure/bed/chair/office))
		return 6
	if (tilt_model(M.buckled))
		return 6
	if (is_stool(M.buckled))
		return 5
	switch (tilt_solid(M.buckled))
		if (TILT_SHAPE_SOFA, TILT_SHAPE_CHAIR, TILT_SHAPE_STOOL)
			return 6
		if (TILT_SHAPE_TABLE)
			return SOLID_TABLE_UP

/// Returns the world-pixel horizontal offset list(x, y) placing a buckled sitter forward onto the cushion (and inboard away from a sofa end armrest), or null.
/proc/tilt_seat_offset(atom/A)
	if (!ismob(A))
		return null
	var/mob/M = A
	var/atom/seat = M.buckled
	if (!seat)
		return null
	var/way = seat.dir & (seat.dir - 1) ? seat.dir & (NORTH | SOUTH) : seat.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ahead = 0
	var/inboard = 0
	var/shape = tilt_solid(seat)
	if (shape == TILT_SHAPE_SOFA)
		ahead = 4
		var/list/art = tilt_sofa_art(seat)
		if (art && art["arm"])
			inboard = -art["arm"] * 3
	else if (shape == TILT_SHAPE_CHAIR || (istype(seat, /obj/structure/bed/chair) && tilt_model(seat)))
		ahead = 2
	if (!ahead && !inboard)
		return null
	// Along the sofa's picture (seen from front): (-fy, fx) points right (+1 end); -arm moves away from the arm.
	return list(fx * ahead - fy * inboard, fy * ahead + fx * inboard)

/// Returns the world pixel_y added by a bar stool or roller bed buckle so free_view cancels it before rotating with the camera.
/proc/tilt_seat_pixel_y(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	if (!M.buckled)
		return 0
	if (istype(M.buckled, /obj/item/weapon/barstool) || istype(M.buckled, /obj/structure/bed/roller))
		return M.pixel_y
	return 0

/// Returns TRUE when A is a mob lying buckled on a bed or medical bed (not a floor or sofa).
/proc/tilt_bed_lying(atom/A)
	if (!ismob(A))
		return FALSE
	var/mob/M = A
	if (!M.lying || !M.buckled)
		return FALSE
	return (istype(M.buckled, /obj/structure/bed) || istype(M.buckled, /obj/structure/medicalbed)) && M.buckled.buckle_lying

// ---- What a picture is made of ----

var/global/list/tilt_drawn_cache = null // lazy: look and direction = A's whole picture

/// Returns A's picture for one direction with everything drawn on it, as one icon. A bed or chair is only its overlays (bed.dm update_icon()).
/proc/tilt_drawn(atom/A, dir)
	if (!A.overlays.len)
		return tilt_drawn_part(A.icon, A.icon_state, null, dir)
	var/key = "\ref[A.icon]|[A.icon_state]|[dir]"
	var/list/parts = list()
	for (var/over in A.overlays)
		var/mutable_appearance/P = new(over)
		if (!P.icon)
			continue
		parts += P
		key += "|\ref[P.icon],[P.icon_state],[P.color],[P.pixel_x],[P.pixel_y]"
	LAZYINITLIST(tilt_drawn_cache)
	. = tilt_drawn_cache[key]
	if (.)
		return
	var/icon/I = icon(tilt_drawn_part(A.icon, A.icon_state, null, dir))
	for (var/mutable_appearance/P as anything in parts)
		I.Blend(tilt_drawn_part(P.icon, P.icon_state, P.color, dir), ICON_OVERLAY, 1 + P.pixel_x, 1 + P.pixel_y)
	tilt_drawn_cache[key] = I
	return I

/// Returns one direction of a picture in a colour. One that is drawn for a single direction has only that.
/proc/tilt_drawn_part(from, state, colour, dir)
	LAZYINITLIST(tilt_drawn_cache)
	var/key = "\ref[from]|[state]|[colour]|[dir]"
	. = tilt_drawn_cache[key]
	if (.)
		return
	var/icon/I = icon(from, state, dir, 1)
	if (dir != SOUTH && !tilt_art(from, state, dir))
		I = icon(from, state, SOUTH, 1)
	if (istext(colour))
		I.Blend(colour, ICON_MULTIPLY)
	tilt_drawn_cache[key] = I
	return I

var/global/list/tilt_art_cache = null // lazy: picture = list(first column, last column, first row, last row, side, colour of its top, and its back once that is asked for)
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

/// Returns the back of the box art is from (tilt_art()): its side, evened out towards the colour of its top.
/proc/tilt_back(list/art)
	if (art.len < 7)
		var/icon/back = icon(art[5])
		var/shade = art[6]
		back.MapColors(0.25,0,0,0, 0,0.25,0,0, 0,0,0.25,0, 0,0,0,1, GetRedPart(shade) * 0.75 / 255, GetGreenPart(shade) * 0.75 / 255, GetBluePart(shade) * 0.75 / 255, 0)
		art += back // art is the one in tilt_art_cache
	return art[7]

/// Returns a table's picture in two, and where its top ends: list(its top, filling the tile, and its legs, then the pixels from the tile's middle to the top's west, east and north edge). alone: the picture of such a table with none beside it, whose legs show where the floor is. legs: how many rows of the picture they take. With 0 the whole picture is top, since a table in front of it stands where its legs would be.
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
		skirt.Crop(1, first, 32, first + legs - 1)
		skirt.Scale(32, 32)
		top.Crop(1, first + legs, 32, art ? art[4] : 32)
		top.Scale(32, 32)
	. = list(top, skirt, tilt_reach(top, WEST), tilt_reach(top, EAST), tilt_reach(top, NORTH))
	tilt_table_cache[key] = .

/// Returns a side of a table, made from the front of such a table with none beside it (alone). left, right: whether the table goes on there, so that end has no leg.
/proc/tilt_table_side(from, alone, legs, left, right)
	var/icon/whole = tilt_table_art(from, alone, SOUTH, legs, alone)[2]
	if (!left && !right)
		return whole
	var/key = "\ref[from]|[alone]|side [!!left][!!right]"
	. = tilt_table_cache[key]
	if (.)
		return
	var/icon/between = icon(whole)
	between.Crop(16, 1, 17, 32)
	between.Scale(32, 32)
	var/icon/half = icon(right ? between : whole)
	half.Crop(17, 1, 32, 32)
	half.Crop(-15, 1, 16, 32) // back to a tile's width, on its right
	var/icon/side = icon(left ? between : whole)
	side.Crop(1, 1, 16, 32)
	side.Crop(1, 1, 32, 32)
	side.Blend(half, ICON_OVERLAY)
	tilt_table_cache[key] = side
	return side

/// Returns how many pixels picture I reaches from the middle of its tile that way, or half a tile when nothing is there. Straight through the middle, since the feet of some tables stick out at the corners.
/proc/tilt_reach(icon/I, way)
	for (var/n = 16, n >= 1, n--)
		if (I.GetPixel(way == EAST ? 16 + n : way == WEST ? 17 - n : 16, way == NORTH ? 16 + n : 16))
			return n
	return 16

var/global/list/tilt_seat_cache = null // lazy: picture = list(front, seat, back, rear, middle, width, height of the back)

/// Returns a seat's pictures, each filling a tile: list(its front, its seat, the front of its back, its rear, how far its middle is from the tile's, its width, how tall its back is), or null for an empty picture. front and behind: its pictures from there.
/proc/tilt_seat_art(front, behind)
	LAZYINITLIST(tilt_seat_cache)
	var/key = "\ref[front]"
	. = tilt_seat_cache[key]
	if (.)
		return
	var/list/art = tilt_art(front, "", SOUTH)
	if (!art)
		return null
	// Seen from the front, the lowest third of the picture is the front, the next quarter the seat and the rest the back.
	var/tall = art[4] - art[3] + 1
	var/seat = art[3] + max(1, round(tall * 0.3))
	var/back = max(seat + 1, seat + round(tall * 0.27))
	. = list()
	for (var/list/rows in list(list(art[3], seat - 1), list(seat, back - 1), list(min(back, art[4]), art[4])))
		var/icon/I = icon(front, "", SOUTH, 1)
		I.Crop(art[1], rows[1], art[2], max(rows[1], rows[2]))
		I.Scale(32, 32)
		. += I
	var/list/other = tilt_art(behind, "", SOUTH) || art
	var/icon/rear = icon(behind, "", SOUTH, 1)
	rear.Crop(other[1], other[3], other[2], other[4])
	rear.Scale(32, 32)
	. += list(rear, (art[1] + art[2] - 1) / 2 - 16, art[2] - art[1] + 1, TILT_SEAT_UP + max(6, art[4] - back + 1))
	tilt_seat_cache[key] = .

/// Returns seat A's picture from the side filling a tile, or null when it is drawn for one direction only.
/proc/tilt_seat_end(atom/A, dir)
	var/icon/whole = tilt_drawn(A, dir)
	if (whole == tilt_drawn(A, SOUTH))
		return null
	LAZYINITLIST(tilt_seat_cache)
	var/key = "end \ref[whole]"
	. = tilt_seat_cache[key]
	if (.)
		return
	var/list/art = tilt_art(whole, "", SOUTH)
	if (!art)
		return null
	var/icon/I = icon(whole, "", SOUTH, 1)
	I.Crop(art[1], art[3], art[2], art[4])
	I.Scale(32, 32)
	tilt_seat_cache[key] = I
	return I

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
	switch (quarter)
		if (90)
			return list(-y, x, -ay, ax)
		if (180)
			return list(-x, -y, -ax, -ay)
		if (270)
			return list(y, -x, ay, -ax)
	return list(x, y, ax, ay)

/// Returns the place of a flat picture at x, y, wide and deep of a tile, laid the way the map lies.
/datum/free_view/proc/flat_place(x, y, wide = 1, deep = 1)
	switch (quarter)
		if (90)
			return list(-y, x, 0, -deep, wide, 0)
		if (180)
			return list(-x, -y, -wide, 0, 0, -deep)
		if (270)
			return list(y, -x, 0, deep, -wide, 0)
	return list(x, y, wide, 0, 0, deep)

/// Returns the sides of a tile that face the viewer at any time in the leg in hand, as directions of the map. lean: how many degrees clockwise what stands there is drawn turned, for the sides of that.
/datum/free_view/proc/sides_seen(lean = 0)
	. = 0
	// The whole of the leg, also what is behind it: a side left out half way would have everything made anew in the middle of the turn.
	var/list/angles = leg_angles()
	if (angles.len > 1 && leg_nodes)
		angles = angles + leg_nodes
	for (var/off in angles)
		var/x = -sin(quarter + off - lean)
		var/y = -cos(quarter + off - lean)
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
		if (I.overlays.len || I.vis_contents.len)
			I.appearance_flags |= KEEP_TOGETHER // an end post has a layer of its own, which would lift it over the floors above
		I.appearance_flags |= PIXEL_SCALE
		I.dir = turn(SOUTH, -quarter) // the client turns it back to its front, whose rows the piece is placed by
	else
		var/image/free_view_picture/FP = new(source, A, state)
		FP.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA | PIXEL_SCALE
		FP.alpha = A.alpha
		if (source == 'icons/effects/effects.dmi')
			FP.icon_dx = 0
			FP.icon_dy = 0
		I = FP
	I.override = over
	var/turf/T = isturf(A.loc) ? A.loc : get_turf(A)
	var/light = lights[T] || tile_light(T)
	if (!colour)
		colour = A.color || "#ffffff"
	I.color = tilt_lit(colour, light)
	I.plane = TILT_PLANE
	part += TILT_THINGS + rows * TILT_ROW_PARTS
	I.layer = tilt_layer(A, storey, part)
	up += ground_of(T)
	var/list/base_place = place
	var/lean = tilt_lean(A)
	if (lean)
		place = tilt_place_turned(place, lean)
	var/key
	if (place.len == 4)
		key = "[place[1]],[place[2]],[place[3]],[place[4]],[up],[tall]"
	else if (place.len == 6)
		key = "[place[1]],[place[2]],[place[3]],[place[4]],[place[5]],[place[6]],[up],[tall]"
	else
		key = "[place[1]],[place[2]],[place[3]],[place[4]],[place[5]],[place[6]],[place[7]],[up],[tall]"
	if (istype(I, /image/free_view_picture))
		var/image/free_view_picture/FPI = I
		FPI.tilt_key = key
		if (!FPI.pixel_x && !FPI.pixel_y && !FPI.pixel_w && !FPI.pixel_z && FPI.icon_dx == 0 && FPI.icon_dy == 0)
			FPI.plain_pos = TRUE
	return list(I, key, up, tall, part, storey, istext(colour) ? colour : null, T, light, place, lean, base_place)

/// Returns whether the tile to one side of A has another of its shape on A's storey.
/proc/tilt_joined(atom/A, way, kind)
	var/turf/N = get_step(A, way)
	if (!N)
		return FALSE
	var/obj/found = locate(kind) in N // any storey
	if (!found)
		return FALSE
	var/s = civ_storey_fast(A)
	if (civ_storey_fast(found) == s)
		return TRUE
	for (var/obj/O in N) // any storey
		if (istype(O, kind) && civ_storey_fast(O) == s)
			return TRUE
	return FALSE

/// Returns the pieces of solid thing A.
/datum/free_view/proc/solid_pieces(atom/A, shape, seen)
	. = list()
	var/storey = civ_storey_fast(A)
	var/lift = storey * TILT_STOREY + (shape == TILT_SHAPE_CLIMB ? 0 : on_climb(A))
	switch (shape)
		if (TILT_SHAPE_TABLE)
			var/front = tilt_joined(A, SOUTH, /obj/structure/table)
			var/bed = !istype(A, /obj/structure/table)
			var/obj/structure/table/T = A
			var/legs = bed ? SOLID_LEGS : T.tilt_legs
			var/list/art = bed ? tilt_table_art(tilt_drawn(A, SOUTH), "", SOUTH, legs, "") : tilt_table_art(A.icon, A.icon_state, A.dir, front ? 0 : legs, initial(A.icon_state))
			. += list(solid_piece(A, art[1], "", null, flat_place(0, 0), lift + SOLID_TABLE_UP, 0, storey, 0, 0, TRUE))
			for (var/way in cardinal)
				if (!(seen & way) || (way == SOUTH ? front : tilt_joined(A, way, /obj/structure/table)))
					continue
				var/side = art[2]
				if (!bed && way != SOUTH) // from the viewer's left to right, that is from a quarter turn left of way
					side = tilt_table_side(A.icon, initial(A.icon_state), legs, tilt_joined(A, turn(way, -90), /obj/structure/table), tilt_joined(A, turn(way, 90), /obj/structure/table))
				. += list(solid_side(A, side || art[1], way, way == WEST ? art[3] : art[4], way == NORTH ? art[5] : 16, lift, SOLID_TABLE_UP, storey))
		if (TILT_SHAPE_BOX)
			var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
			if (!art)
				return
			var/x = (art[1] + art[2] - 1) / 2 - 16
			var/wide = art[2] - art[1] + 1
			var/deep = clamp(wide * 0.7, 10, 20)
			var/y = min(art[3] - 1, 16) - 16 + deep / 2 // the middle of its foot, when it faces south
			var/up = lift - (art[3] - 1)
			var/front = stand_way(A)
			var/turned = (dir2angle(SOUTH) - dir2angle(front) + 360) % 360 // anticlockwise
			var/list/foot = free_view_screen_offset(x, y, turned)
			var/fronts = front
			if (istype(A, /obj/structure/table/rack) || istype(A, /obj/structure/closet/crate)) // the same from both sides
				fronts |= turn(front, 180)
			var/lengthways = front & (EAST | WEST)
			var/shaft = istype(A, /obj/structure/closet/crate/dumbwaiter)
			if (shaft)
				. += shaft_pieces(A, front, seen, lift, storey, y, deep, up - lift + art[4])
			. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", side_view_blend(art[6], "#ffffff", 0.08), flat_place(foot[1], foot[2], (lengthways ? deep : wide) / 32, (lengthways ? wide : deep) / 32), up + art[4], 0, storey, shaft ? -0.02 : 0.02, 0, !(seen & fronts)))
			for (var/way in cardinal)
				if (!(seen & way))
					continue
				var/list/out = free_view_screen_offset(0, -1, (dir2angle(SOUTH) - dir2angle(way) + 360) % 360)
				if (way & fronts) // its picture is as wide as the tile
					var/list/middle = free_view_screen_offset(0, y, turned)
					. += list(solid_piece(A, A, null, null, upright_place(middle[1] + out[1] * deep / 2, middle[2] + out[2] * deep / 2, -out[2], out[1]), up, 32, storey, 0.01, 0, TRUE))
					continue
				var/back = way == turn(front, 180)
				var/half = (back ? deep : wide) / 2
				var/broad = (back ? wide : deep) / 32
				. += list(solid_piece(A, back ? tilt_back(art) : art[5], "", back ? "#b4b4b4" : "#9e9e9e", upright_place(foot[1] + out[1] * half, foot[2] + out[2] * half, -out[2] * broad, out[1] * broad), up, 32, storey, 0))
		if (TILT_SHAPE_CLIMB)
			. += climb_pieces(A, tilt_climb(A), seen, lift, storey)
		if (TILT_SHAPE_PIT)
			. += pit_pieces(A, seen)
		if (TILT_SHAPE_CHAIR, TILT_SHAPE_STOOL)
			. += seat_pieces(A, shape, seen, lift, storey)
		if (TILT_SHAPE_SOFA)
			. += sofa_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_OWN)
			. += own_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_CAR)
			. += car_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_DOOR)
			. += door_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_LIFT)
			. += lift_pieces(A, seen, lift, storey)
		if (TILT_SHAPE_FACE, TILT_SHAPE_EDGE)
			var/way = A.dir
			if (shape == TILT_SHAPE_FACE)
				var/kind = A.type
				var/across = tilt_joined(A, EAST, kind) || tilt_joined(A, WEST, kind)
				var/along = tilt_joined(A, NORTH, kind) || tilt_joined(A, SOUTH, kind)
				way = across == along ? (A.dir & (EAST | WEST) ? EAST : SOUTH) : (along ? EAST : SOUTH)
			else if (way & (way - 1))
				way &= NORTH | SOUTH // a corner is drawn as its long side
			var/out = shape == TILT_SHAPE_EDGE ? 15 : 0
			var/x = way == EAST ? out : way == WEST ? -out : 0
			var/y = way == NORTH ? out : way == SOUTH ? -out : 0
			var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
			var/up = lift - (art ? art[3] - 1 : 0)
			// It is seen from both sides, always the right way round.
			var/turned = way & (NORTH | SOUTH) ? (seen & SOUTH ? 1 : -1) : (seen & EAST ? 1 : -1)
			var/list/place = way & (NORTH | SOUTH) ? upright_place(x, y, turned, 0) : upright_place(x, y, 0, turned)
			. += list(solid_piece(A, A, null, null, place, up, 32, storey, 0, shape == TILT_SHAPE_EDGE ? (seen & way ? 0.45 : -0.45) : 0, TRUE))

/// Returns whether A has a front and a back but is drawn from the front only, so that a turned view has to find out which way it faces (stand_way()).
/proc/tilt_one_front(atom/A)
	var/list/model = tilt_model(A)
	if (model)
		return !model[5] && (istype(A, /obj/structure/reagent_dispensers/fountain) || istype(A, /obj/structure/table/rack/shelf/store) || istype(A, /obj/structure/modular_computer/desktop) || istype(A, /obj/structure/props/slot_machine))
	return tilt_solid(A) == TILT_SHAPE_BOX

/// Returns the way A, which is drawn from the front only, faces in its room: away from the wall it stands at, or south. In a row of such things all face across the row.
/datum/free_view/proc/stand_way(atom/A)
	var/turf/T = get_turf(A)
	if (!reader || !T)
		return SOUTH
	var/a_storey = civ_storey_fast(A)
	var/s = max(0, a_storey)
	var/beside = 0
	for (var/way in cardinal)
		for (var/obj/structure/O in get_step(T, way)) // any storey: the storey is checked below
			if (civ_storey_fast(O) == a_storey && tilt_one_front(O))
				beside |= way
				break
	var/list/backs = cardinal
	if ((beside & (EAST | WEST)) && !(beside & (NORTH | SOUTH)))
		backs = list(NORTH, SOUTH)
	else if ((beside & (NORTH | SOUTH)) && !(beside & (EAST | WEST)))
		backs = list(EAST, WEST)
	for (var/way in backs)
		var/turf/N = get_step(T, way)
		if (N && walled(N, s))
			return turn(way, 180)
	return SOUTH

/// Returns whether the raised wall round door A shows it: it is shut, and there is a wall, which isn't cut away for the player.
/datum/free_view/proc/door_in_wall(atom/A)
	var/turf/T = get_turf(A)
	var/s = max(0, civ_storey_fast(A))
	var/obj/structure/simple_door/D = A
	if (!(istype(D) ? D.door_looks_shut() : A.density) || !reader || tilt_cut(T) <= s)
		return FALSE
	for (var/way in cardinal)
		var/list/parts = site_parts(get_step(T, way))
		if (parts && parts[1]["[s]"])
			return TRUE
	return FALSE

/// Returns the way door A faces, across the wall it is in: SOUTH or EAST.
/datum/free_view/proc/door_way(atom/A)
	var/s = max(0, civ_storey_fast(A))
	var/turf/T = get_turf(A)
	if (reader)
		var/across = walled(get_step(T, EAST), s) + walled(get_step(T, WEST), s)
		var/along = walled(get_step(T, NORTH), s) + walled(get_step(T, SOUTH), s)
		if (across != along)
			return along > across ? EAST : SOUTH
	return A.dir & (EAST | WEST) ? EAST : SOUTH

/// Returns the pieces of door A: its picture, which shows it from the front, shut or open, upright in the middle of its wall.
/datum/free_view/proc/door_pieces(atom/A, seen, lift, storey)
	if (door_in_wall(A) || (reader && storey > round(tilt_cut(get_turf(A)))))
		return list(blank_piece(A))
	// It is seen from both sides, always the right way round.
	var/turned = door_way(A) == SOUTH ? (seen & SOUTH ? 1 : -1) : (seen & EAST ? 1 : -1)
	var/list/place = door_way(A) == SOUTH ? upright_place(0, 0, turned, 0) : upright_place(0, 0, 0, turned)
	return list(solid_piece(A, A, null, null, place, lift, TILT_DOOR, storey, 0, 0, TRUE))

/// Returns the pieces of A that it lists itself (tilt_faces()).
/datum/free_view/proc/own_pieces(obj/structure/A, seen, lift, storey)
	. = list()
	var/way = A.dir & (A.dir - 1) ? A.dir & (NORTH | SOUTH) : A.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0 // the way it faces
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ax = -fy // and the way its pictures run, seen from the front
	var/ay = fx
	var/list/along = free_view_screen_offset(ax, ay, quarter)
	var/list/far = free_view_screen_offset(-fx, -fy, quarter)
	var/list/size = free_view_icon_size(A.icon)
	var/first = TRUE // that one takes the place of the thing's flat picture
	for (var/list/face in A.tilt_faces())
		var/stands = face[2]
		if ((stands == "front" && !(seen & way) && (seen & turn(way, 180))) || (stands == "back" && (seen & way) && !(seen & turn(way, 180))))
			continue
		var/x = ax * face[3] - fx * face[4]
		var/y = ay * face[3] - fy * face[4]
		// The side nearer to the viewer is drawn over the farther one, and all of it over a raised floor and behind what else is in the tile.
		var/part = (seen & way ? -face[4] : face[4]) / 100 - 0.5
		var/list/piece
		if (stands == "lid")
			var/list/at = free_view_screen_offset(x, y, quarter)
			piece = solid_piece(A, A.icon, face[1], null, at + list(along[1], far[1], along[2], far[2]), lift + face[5], 0, storey, part, 0, first)
		else
			var/turned = stands == "back" ? -1 : 1
			piece = solid_piece(A, A.icon, face[1], null, upright_place(x, y, ax * turned, ay * turned), lift + face[5] + (size[2] - 32) / 2, 32, storey, part, 0, first)
		var/image/free_view_picture/I = piece[1]
		I.icon_dx = (size[1] - 32) * 0.5
		I.icon_dy = (size[2] - 32) * 0.5
		I.pixel_w = 16 - size[1] / 2
		I.pixel_z = 16 - size[2] / 2
		// Where it stands in its tile is in the faces.
		I.pixel_x = -A.pixel_x
		I.pixel_y = -A.pixel_y
		if (A.tilt_glows && stands != "back")
			piece[7] = null // the light of its tile doesn't change it
			var/obj/shine = A.tilt_shine()
			I.color = shine ? null : A.color
			if (shine)
				I.vis_contents += shine
		. += list(piece)
		first = FALSE

/// Returns the pieces of chair or toilet A. Its back is drawn over whoever sits there when it is between them and the viewer.
/datum/free_view/proc/seat_pieces(atom/A, shape, seen, lift, storey)
	. = list()
	var/front = tilt_drawn(A, SOUTH)
	var/list/art = tilt_seat_art(front, tilt_drawn(A, NORTH))
	if (!art)
		return
	// How far its front, the front of its back and its rear are from the middle, toward the way it faces.
	var/fore = clamp(round(art[6] / 2), 5, 9)
	var/back = 1 - fore
	var/rear = back - (shape == TILT_SHAPE_CHAIR ? 1 : SOLID_STOOL_BACK)
	var/way = A.dir & (A.dir - 1) ? A.dir & (NORTH | SOUTH) : A.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0 // the way it faces
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/ax = -fy // and the way its picture runs, seen from the front
	var/ay = fx
	var/mx = ax * art[5]
	var/my = ay * art[5]
	var/wide = art[6] / 32
	var/top = art[7]
	var/before = seen & way ? 0 : 0.06 // rows nearer than the sitter
	// Flat pieces: their picture runs along the seat, and up the picture is toward its back.
	var/list/along = free_view_screen_offset(ax * wide, ay * wide, quarter)
	var/list/seat_far = free_view_screen_offset(-fx * (fore - back) / 32, -fy * (fore - back) / 32, quarter)
	var/list/lid_far = free_view_screen_offset(-fx * (back - rear) / 32, -fy * (back - rear) / 32, quarter)
	var/list/seat_at = free_view_screen_offset(mx + fx * (fore + back) / 2, my + fy * (fore + back) / 2, quarter)
	var/list/lid_at = free_view_screen_offset(mx + fx * (back + rear) / 2, my + fy * (back + rear) / 2, quarter)
	. += list(solid_piece(A, art[2], "", null, seat_at + list(along[1], seat_far[1], along[2], seat_far[2]), lift + TILT_SEAT_UP, 0, storey, 0, 0, TRUE))
	var/list/lid = tilt_art(front, "", SOUTH)
	. += list(solid_piece(A, 'icons/effects/effects.dmi', "white", lid[6], lid_at + list(along[1], lid_far[1], along[2], lid_far[2]), lift + top, 0, storey, 0.02, before))
	if (seen & way)
		. += list(solid_piece(A, art[1], "", null, upright_place(mx + fx * fore, my + fy * fore, ax * wide, ay * wide), lift, TILT_SEAT_UP, storey, 0.01))
		. += list(solid_piece(A, art[3], "", null, upright_place(mx + fx * back, my + fy * back, ax * wide, ay * wide), lift + TILT_SEAT_UP, top - TILT_SEAT_UP, storey, -0.01))
	if (seen & turn(way, 180))
		. += list(solid_piece(A, art[4], "", null, upright_place(mx + fx * rear, my + fy * rear, -ax * wide, -ay * wide), lift, top, storey, 0.02, before))
	for (var/hand in list(1, -1))
		var/side = turn(way, 90 * hand) // left of the way it faces, then right
		if (!(seen & side))
			continue
		var/ex = mx + ax * hand * art[6] / 2
		var/ey = my + ay * hand * art[6] / 2
		// A chair's own picture from the side, its front on the right seen from its right.
		var/icon/end = tilt_seat_end(A, hand == 1 ? WEST : EAST)
		if (end)
			var/along_seat = -hand * (fore - rear) / 32
			. += list(solid_piece(A, end, "", "#dcdcdc", upright_place(ex + fx * (fore + rear) / 2, ey + fy * (fore + rear) / 2, fx * along_seat, fy * along_seat), lift, top, storey, 0.02))
			continue
		// The low end under the seat, and the taller one of its back.
		. += list(solid_piece(A, lid[5], "", "#a8a8a8", upright_place(ex + fx * (fore + rear) / 2, ey + fy * (fore + rear) / 2, fx * (fore - rear) / 32, fy * (fore - rear) / 32), lift, TILT_SEAT_UP, storey, 0.01))
		. += list(solid_piece(A, lid[5], "", "#a8a8a8", upright_place(ex + fx * (back + rear) / 2, ey + fy * (back + rear) / 2, fx * (back - rear) / 32, fy * (back - rear) / 32), lift, top, storey, 0.02, before))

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

/// Brings the doors in line with the walls, when those have been cut away or put back.
/datum/free_view/proc/look_doors(list/angles, each)
	var/list/fresh = list()
	var/list/gone = list()
	var/list/sets = raised_sets_for(angles)
	var/seen = sides_seen()
	for (var/atom/A as anything in solids)
		if (istype(A, /obj/structure/simple_door) && !QDELETED(A) && A.loc)
			solid_look(A, TILT_SHAPE_DOOR, seen, solids, angles, each, sets, fresh, gone, FALSE)
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/// Brings solid thing A's pieces up to date and marks it kept. seen: the sides that face the viewer (sides_seen()).
/datum/free_view/proc/solid_look(atom/A, shape, seen, list/kept, list/angles, each, list/sets, list/fresh, list/gone, reorder)
	var/list/had = solids[A]
	var/seen_key = seen
	if (shape == TILT_SHAPE_EDGE)
		var/ew = A.dir & (A.dir - 1) ? (A.dir & (NORTH | SOUTH)) : A.dir
		seen_key = (ew & (NORTH | SOUTH)) ? (seen & (NORTH | SOUTH)) : (seen & (EAST | WEST))
	else if (shape == TILT_SHAPE_DOOR)
		seen_key = door_way(A) == SOUTH ? !!(seen & SOUTH) : !!(seen & EAST)
	// While a car's turn is drawn she goes on over the tile lines and may get another look. Her pieces hang on her and go along: made anew they came round a little after the rest of her.
	var/swung = shape == TILT_SHAPE_CAR && swings[A]
	var/key = "[seen_key],[quarter],[A.dir],[swung ? "swings" : "[A.x],[A.y],[A.z],[ground_of(A)]"]"
	if (shape == TILT_SHAPE_CLIMB)
		climbs[A.loc] = A
		var/list/cached_climb = solid_adj[A]
		if (cached_climb && cached_climb[1] == A.loc && cached_climb[2] == A.dir && looks - cached_climb[4] < 3)
			key += cached_climb[3]
		else
			var/ck = climb_key(A)
			solid_adj[A] = list(A.loc, A.dir, ck, looks)
			key += ck
	else if (climbs.len)
		key += ",[on_climb(A)]"
	else
		key += ",0"
	if (shape == TILT_SHAPE_PIT)
		key += pit_key(A)
	if (shape == TILT_SHAPE_CAR)
		key += car_key(A)
	if (shape == TILT_SHAPE_DOOR)
		key += ",[A.density],[door_in_wall(A)],[door_way(A)],[reader ? civ_storey_fast(A) > round(tilt_cut(get_turf(A))) : 0]"
	if (istype(A, /obj/structure/closet/crate/dumbwaiter))
		key += shaft_key(A)
	if (shape == TILT_SHAPE_LIFT)
		key += ",[civ_storey_fast(A)],[!!lift_ride_of(A)]"
	if (shape == TILT_SHAPE_TABLE || shape == TILT_SHAPE_FACE || shape == TILT_SHAPE_BOX || shape == TILT_SHAPE_SOFA)
		var/list/cached_adj = solid_adj[A]
		if (cached_adj && cached_adj[1] == A.loc && cached_adj[2] == A.dir && looks - cached_adj[4] < 3)
			key += cached_adj[3]
		else
			var/adj
			if (shape == TILT_SHAPE_TABLE || shape == TILT_SHAPE_FACE)
				// Its neighbours decide where it ends. Recomputed after three looks.
				adj = ","
				for (var/way in cardinal)
					adj += tilt_joined(A, way, shape == TILT_SHAPE_TABLE ? /obj/structure/table : A.type) ? "1" : "0"
			else if (shape == TILT_SHAPE_SOFA)
				adj = ",[tilt_sofa_beside(A, turn(A.dir, 90))][tilt_sofa_beside(A, turn(A.dir, -90))]"
			else
				adj = ",[stand_way(A)]"
			solid_adj[A] = list(A.loc, A.dir, adj, looks)
			key += adj
	if (had && (swung || had[SOLID_REC_LOOK] == A.appearance) && had[SOLID_REC_KEY] == key)
		kept[A] = had
		if (reorder && shape != TILT_SHAPE_PIT && !swung)
			for (var/list/piece in had[SOLID_REC_PIECES])
				var/image/I = piece[1]
				I.layer = tilt_layer(A, piece[6], piece[5])
		return
	var/list/pieces = solid_pieces(A, shape, seen)
	var/list/reused = null
	if (had)
		// The blank of a door that is drawn with its wall stays through a new look: a newer one would hide the top of that wall, which takes the door's place too.
		if (had[SOLID_REC_LOOK] == A.appearance || (shape == TILT_SHAPE_DOOR && !pieces[1][8]))
			reused = solid_keep(had[SOLID_REC_PIECES], pieces)
		for (var/list/piece as anything in had[SOLID_REC_PIECES])
			if (!reused?[piece[1]])
				gone += piece[1]
		// Its picture changes as the swing starts, and it opens or shuts as the swing ends.
		if (shape == TILT_SHAPE_DOOR && (had[SOLID_REC_LOOK] != A.appearance || had[SOLID_REC_DENSE] != A.density))
			door_moved(A.loc)
	else if (shape == TILT_SHAPE_DOOR && !pieces[1][8])
		door_wall_anew(A, gone) // out of sight until now, so its blank is newer than that wall
	kept[A] = list(A.appearance, key, pieces, A.density)
	var/comes = !had && moves_with_storey(A, A.loc, 1)
	for (var/list/piece as anything in pieces)
		if (comes && piece[8] && !reused?[piece[1]])
			fade_in(piece[1])
		run_raised(piece, angles, each, sets)
		if (!reused?[piece[1]])
			fresh += piece[1]

/// Reuses unchanged solid images from had in pieces (e.g. across quarter crossings) and returns reused image = TRUE.
/datum/free_view/proc/solid_keep(list/had, list/pieces)
	. = list()
	for (var/n = 1 to pieces.len)
		var/list/piece = pieces[n]
		var/image/I = piece[1]
		for (var/list/old as anything in had)
			var/image/was = old[1]
			if (.[was] || was.loc != I.loc || was.icon != I.icon || was.icon_state != I.icon_state || was.dir != I.dir || was.override != I.override || was.alpha != I.alpha || was.pixel_x != I.pixel_x || was.pixel_y != I.pixel_y || was.pixel_w != I.pixel_w || was.pixel_z != I.pixel_z)
				continue
			if ((was.appearance_flags & KEEP_TOGETHER) != (I.appearance_flags & KEEP_TOGETHER) || was.overlays.len != I.overlays.len || was.vis_contents.len != I.vis_contents.len)
				continue
			if ((was.overlays.len && !(was.overlays ~= I.overlays)) || (was.vis_contents.len && !(was.vis_contents ~= I.vis_contents)))
				continue
			if (was.color != I.color)
				was.color = I.color
			if (abs(was.layer - I.layer) > TILT_PART / 10)
				was.layer = I.layer
			if (istype(was, /image/free_view_picture))
				var/image/free_view_picture/FW = was
				FW.tilt_key = piece[2]
			piece[1] = was
			.[was] = TRUE
			break

#undef SOLID_STOOL_BACK
#undef SOLID_TABLE_UP
#undef SOLID_LEGS
#undef SOLID_SEEN
#undef SOLID_REC_LOOK
#undef SOLID_REC_KEY
#undef SOLID_REC_PIECES
#undef SOLID_REC_DENSE
