// Sofas on a tilted screen: a low front, a seat, a deep back and, at the ends of a row, an arm (solid.dm has the other furniture).
//
// Every piece is cut from the sofa's own pictures. A sofa is one tile of a longer row, so its rows are cut at the same heights in
// each picture of a kind, and an end is drawn only where the row ends.

#define SOFA_FRONT 12 // pixels from the tile's middle to its front
#define SOFA_REAR -5 // and to its rear; the front of its back is at the middle
#define SOFA_SHADE "#a8a8a8" // how dark its sides are

var/global/list/tilt_sofa_cache = null // lazy: picture = tilt_sofa_art()

/// Returns picture = list(first row of its seat, first row of its back, then for an end with an arm: the end it is at (-1 left, 1 right), the arm's first and last column, and its top row), seen from the front.
/proc/tilt_sofa_kinds()
	return list(
		"fancysofa_middle" = list(11, 19),
		"fancysofa_r" = list(11, 19, -1, 2, 9, 17),
		"fancysofa_l" = list(11, 19, 1, 25, 32, 17),
		"sofa_forward" = list(8, 15),
		"sofa_forward_left" = list(8, 15, -1, 2, 6, 18),
		"sofa_forward_right" = list(8, 15, 1, 27, 31, 18),
		"custsofa_middle" = list(8, 15),
		"custsofaend_right" = list(8, 15, -1, 2, 6, 18),
		"custsofaend_left" = list(8, 15, 1, 27, 31, 18),
		"diner_booth_left" = list(6, 13),
		"diner_booth_right" = list(6, 13))

/// Returns columns x1 to x2 and rows y1 to y2 of I, filling a tile.
/proc/tilt_cut_out(icon/I, x1, x2, y1, y2)
	var/icon/part = icon(I)
	part.Crop(x1, y1, x2, y2)
	part.Scale(32, 32)
	return part

/// Returns the first and last row of I that run on over more than half of box (tilt_art()), so feet and knobs are left out.
/proc/tilt_long_rows(icon/I, list/box)
	var/first = 0
	var/last = 0
	for (var/y = box[3] to box[4])
		var/count = 0
		for (var/x = box[1] to box[2])
			if (I.GetPixel(x, y))
				count++
		if (count * 2 > box[2] - box[1])
			first = first || y
			last = y
	return list(first || box[3], last || box[4])

/// Returns I with nothing left out at one end (-1 left, 1 right) of rows y1 to y2, whose last column is outer: an arm is drawn narrower at its foot than at its top, and a solid one is as wide all the way down.
/proc/tilt_full_end(icon/I, end, outer, y1, y2)
	var/icon/full = icon(I)
	for (var/y = y1 to y2)
		var/gap = 0
		while (gap < 8 && !I.GetPixel(outer - end * gap, y))
			gap++
		if (gap)
			var/edge = outer - end * gap
			full.DrawBox(I.GetPixel(edge - end, y), min(outer, edge), y, max(outer, edge), y)
			full.DrawBox(I.GetPixel(edge, y), outer, y)
	return full

/// Returns the side of a sofa, deep and up pixels large, filling a tile: its front goes on round the corner, with the cover of its back above it. rows: the first row of its front, its seat and its back, and its last. column: where its picture has no arm.
/proc/tilt_sofa_side(icon/front, list/rows, column, deep, up, shade = SOFA_SHADE)
	var/x1 = column - round(deep / 2)
	var/icon/side = icon(front)
	side.Crop(x1, rows[1], x1 + deep - 1, rows[2] - 1)
	side.Scale(deep, min(up, TILT_SEAT_UP))
	if (up > TILT_SEAT_UP)
		var/more = up - TILT_SEAT_UP
		var/y = min(rows[3] + 2, rows[4] - more + 1)
		var/icon/cover = icon(front)
		cover.Crop(x1, y, x1 + deep - 1, y + more - 1)
		cover.Crop(1, 1 - TILT_SEAT_UP, deep, more)
		side.Crop(1, 1, deep, up)
		side.Blend(cover, ICON_OVERLAY)
	side.Blend(shade, ICON_MULTIPLY)
	side.Scale(32, 32)
	return side

/// Returns what sofa A is made of, or null for an empty picture. Pictures fill a tile; places are pixels from the tile's middle along its picture, seen from the front, and heights pixels from the floor.
/proc/tilt_sofa_art(atom/A)
	LAZYINITLIST(tilt_sofa_cache)
	var/icon/front = tilt_drawn(A, SOUTH)
	var/key = "\ref[front]"
	. = tilt_sofa_cache[key]
	if (.)
		return
	var/list/box = tilt_art(front, "", SOUTH)
	if (!box)
		return null
	var/list/rows = tilt_long_rows(front, box)
	var/first = rows[1]
	var/last = rows[2]
	var/state = A.icon_state
	if (istype(A, /obj/structure/bed))
		var/obj/structure/bed/B = A
		state = B.base_icon
	var/list/kind = tilt_sofa_kinds()[state]
	var/seat = kind ? kind[1] : first + max(1, round((last - first + 1) * 0.3))
	var/back = kind ? kind[2] : max(seat + 1, seat + round((last - first + 1) * 0.27))
	var/arm = kind && kind.len > 2 ? kind[3] : 0
	// The seat goes from the arm to the other end.
	var/x1 = arm < 0 ? kind[5] + 1 : box[1]
	var/x2 = arm > 0 ? kind[4] - 1 : box[2]
	var/top = TILT_SEAT_UP + last - back + 1
	var/column = 16 - arm * 4
	rows = list(first, seat, back, last)
	. = list("top" = top, "arm" = arm)
	.["front"] = tilt_cut_out(front, x1, x2, first, seat - 1)
	.["seat"] = tilt_cut_out(front, x1, x2, seat, back - 1)
	.["seat_from"] = x1 - 17
	.["seat_to"] = x2 - 16
	.["lid"] = tilt_cut_out(front, 16, 16, last - 2, last - 2)
	.["end"] = tilt_sofa_side(front, rows, column, SOFA_FRONT - SOFA_REAR, TILT_SEAT_UP)
	// Its back, which is narrower than the arm of some and round at the top of others.
	var/b1 = box[1]
	var/b2 = box[2]
	var/slope = 0
	var/slope_up = top
	var/icon/behind = null
	if (arm)
		var/edge = arm < 0 ? box[1] : box[2]
		for (var/n = 1 to 8)
			if (front.GetPixel(edge, kind[6] + 2))
				break
			edge -= arm
		if (arm < 0)
			b1 = edge
		else
			b2 = edge
		while (!front.GetPixel(edge - arm * slope, last) && slope < 8)
			slope++
		if (slope > 1)
			for (var/y = last, y > kind[6] && !front.GetPixel(edge, y), y--)
				slope_up--
		else
			slope = 0
		// Where the arm was drawn, the cover goes on.
		behind = icon(front)
		for (var/y = back to kind[6] + 7)
			for (var/x = max(kind[4], b1) to min(kind[5], b2))
				if (x != edge && front.GetPixel(x, y))
					behind.DrawBox(front.GetPixel(x - arm * 8, y), x, y)
		// Its round corner fills up to the slope, or the wall behind it shows between the two.
		for (var/n = 1 to slope)
			var/x = edge - arm * (n - 1)
			for (var/k = 1, k < (top - slope_up) * n / slope + 1 && k <= top - slope_up, k++)
				if (!front.GetPixel(x, last - top + slope_up + k))
					behind.DrawBox(front.GetPixel(edge, kind[6] + 2), x, last - top + slope_up + k)
	.["back"] = tilt_cut_out(behind || front, b1, b2, back, last)
	.["back_from"] = b1 - 17
	.["back_to"] = b2 - 16
	.["slope"] = slope
	.["slope_up"] = slope_up
	.["back_end"] = tilt_sofa_side(front, rows, column, -SOFA_REAR, top)
	var/up = arm ? kind[6] - first + 1 : 0 // how tall its arm is
	// Its rear, from its picture from behind when it has one.
	var/icon/rear = null
	var/icon/away = tilt_faces_away(A) ? tilt_drawn(A, NORTH) : null
	var/list/other = away ? tilt_art(away, "", SOUTH) : null
	if (other)
		var/list/long = tilt_long_rows(away, other)
		if (arm) // seen from behind, left and right change places
			away = tilt_full_end(away, -arm, arm < 0 ? other[2] : other[1], long[1], long[1] - 1 + round(up * (long[2] - long[1] + 1) / top))
		rear = tilt_cut_out(away, other[1], other[2], long[1], long[2])
		.["rear_from"] = box[1] - 17
		.["rear_to"] = box[2] - 16
	else
		rear = tilt_sofa_side(front, rows, column, 20, top, "#c8c8c8")
		.["rear_from"] = b1 - 17
		.["rear_to"] = b2 - 16
	for (var/n = 1 to slope)
		var/x = arm < 0 ? 33 - n : n
		var/high = round((slope_up + (top - slope_up) * n / slope) * 32 / top)
		if (high < 32)
			rear.DrawBox(null, x, high + 1, x, 32)
	.["rear"] = rear
	if (!arm)
		tilt_sofa_cache[key] = .
		return
	.["arm_up"] = up
	.["arm_from"] = kind[4] - 17
	.["arm_to"] = kind[5] - 16
	.["arm_front"] = tilt_cut_out(tilt_full_end(front, arm, arm < 0 ? kind[4] : kind[5], first, kind[6]), kind[4], kind[5], first, kind[6])
	.["arm_top"] = tilt_cut_out(front, 13, 12 + kind[5] - kind[4] + 1, back + 1, min(last - 1, back + SOFA_FRONT))
	.["arm_side"] = tilt_sofa_side(front, rows, column, SOFA_FRONT - SOFA_REAR, up)
	var/icon/inner = tilt_cut_out(front, 11, 10 + SOFA_FRONT, back + 2, back + 1 + up - TILT_SEAT_UP)
	inner.Blend(SOFA_SHADE, ICON_MULTIPLY)
	.["arm_inner"] = inner
	tilt_sofa_cache[key] = .

/// Returns whether seat A has a picture of its own from behind.
/proc/tilt_faces_away(atom/A)
	if (!A.overlays.len)
		return !!tilt_art(A.icon, A.icon_state, NORTH)
	for (var/over in A.overlays)
		var/mutable_appearance/P = new(over)
		if (P.icon && tilt_art(P.icon, P.icon_state, NORTH))
			return TRUE
	return FALSE

/// Returns whether another sofa stands to one side of A.
/proc/tilt_sofa_beside(atom/A, way)
	var/a_storey = civ_storey_fast(A)
	for (var/obj/O in get_step(A, way)) // any storey
		if (O.dir == A.dir && tilt_solid(O) == TILT_SHAPE_SOFA && civ_storey_fast(O) == a_storey)
			return TRUE
	return FALSE

/// Returns the pieces of sofa A. Its back is drawn over whoever sits there when it is between them and the viewer, and so is an arm.
/datum/free_view/proc/sofa_pieces(atom/A, seen, lift, storey)
	. = list()
	var/list/art = tilt_sofa_art(A)
	if (!art)
		return
	var/way = A.dir & (A.dir - 1) ? A.dir & (NORTH | SOUTH) : A.dir
	var/fx = way == EAST ? 1 : way == WEST ? -1 : 0 // the way it faces
	var/fy = way == NORTH ? 1 : way == SOUTH ? -1 : 0
	var/list/turned = list(-fy, fx, fx, fy) // and the way its picture runs, seen from the front, before it
	var/top = art["top"]
	var/before = seen & way ? 0 : 0.06 // rows nearer than the sitter
	. += list(solid_piece(A, art["seat"], "", null, sofa_flat(turned, art["seat_from"], art["seat_to"], 0, SOFA_FRONT), lift + TILT_SEAT_UP, 0, storey, 0, 0, TRUE))
	var/arm = art["arm"]
	var/slope = art["slope"]
	var/from = art["back_from"]
	var/to_end = art["back_to"]
	. += list(solid_piece(A, art["lid"], "", null, sofa_flat(turned, from + (arm < 0 ? slope : 0), to_end - (arm > 0 ? slope : 0), SOFA_REAR, 0), lift + top, 0, storey, 0.02, before))
	if (slope)
		// The round corner of its back, as one slope toward the middle.
		var/low = art["slope_up"]
		var/middle = arm < 0 ? from + slope / 2 : to_end - slope / 2
		var/list/spot = sofa_spot(turned, middle, SOFA_REAR / 2)
		var/list/deep = free_view_screen_offset(fx * SOFA_REAR / 32 * arm, fy * SOFA_REAR / 32 * arm, quarter)
		var/list/rise = free_view_screen_offset(turned[1] * -arm * slope / 32, turned[2] * -arm * slope / 32, quarter)
		. += list(solid_piece(A, art["lid"], "", null, spot + list(deep[1], rise[1], deep[2], rise[2], 1), lift + (top + low) / 2, top - low, storey, 0.021, before))
	if (seen & way)
		. += list(solid_piece(A, art["front"], "", null, sofa_face(turned, art["seat_from"], art["seat_to"], SOFA_FRONT, 1), lift, TILT_SEAT_UP, storey, 0.01))
		. += list(solid_piece(A, art["back"], "", null, sofa_face(turned, from, to_end, 0, 1), lift + TILT_SEAT_UP, top - TILT_SEAT_UP, storey, -0.01))
	if (seen & turn(way, 180))
		. += list(solid_piece(A, art["rear"], "", null, sofa_face(turned, art["rear_from"], art["rear_to"], SOFA_REAR, -1), lift, top, storey, 0.02, before))
	for (var/end in list(-1, 1))
		var/side = turn(way, 90 * end) // the way that end of its picture points
		var/open = (seen & side) && !tilt_sofa_beside(A, side)
		if (arm != end)
			if (open)
				. += list(solid_piece(A, art["end"], "", null, sofa_side(turned, end < 0 ? art["seat_from"] : art["seat_to"], SOFA_REAR, SOFA_FRONT, end), lift, TILT_SEAT_UP, storey, 0.01))
				. += list(solid_piece(A, art["back_end"], "", null, sofa_side(turned, end < 0 ? from : to_end, SOFA_REAR, 0, end), lift, top, storey, 0.02, before))
			continue
		var/up = art["arm_up"]
		var/near = seen & side ? ((seen & way) ? 0 : 0.06) : 0 // an arm on the viewer's side is before the sitter only from behind/side, not clipping front-diagonal sitters
		var/outer = end < 0 ? art["arm_from"] : art["arm_to"]
		var/edge = end < 0 ? from : to_end
		if (seen & way)
			. += list(solid_piece(A, art["arm_front"], "", null, sofa_face(turned, art["arm_from"], art["arm_to"], SOFA_FRONT, 1), lift, up, storey, 0.013, near))
		. += list(solid_piece(A, art["arm_top"], "", null, sofa_flat(turned, art["arm_from"], art["arm_to"], 0, SOFA_FRONT), lift + up, 0, storey, 0.014, near))
		if (outer != edge) // the arm stands out beside the back
			. += list(solid_piece(A, art["arm_top"], "", null, sofa_flat(turned, min(outer, edge), max(outer, edge), SOFA_REAR, 0), lift + up, 0, storey, 0.014, near))
			if ((seen & turn(way, 180)) && art[end < 0 ? "rear_from" : "rear_to"] == edge)
				. += list(solid_piece(A, art["arm_side"], "", null, sofa_face(turned, min(outer, edge), max(outer, edge), SOFA_REAR, -1), lift, up, storey, 0.015, before))
		if (seen & turn(side, 180))
			. += list(solid_piece(A, art["arm_inner"], "", null, sofa_side(turned, end < 0 ? art["arm_to"] : art["arm_from"], 0, SOFA_FRONT, -end), lift + TILT_SEAT_UP, up - TILT_SEAT_UP, storey, 0.012))
		if (!open)
			continue
		. += list(solid_piece(A, art["arm_side"], "", null, sofa_side(turned, outer, SOFA_REAR, SOFA_FRONT, end), lift, up, storey, 0.012, near))
		if (art["slope_up"] > up)
			. += list(solid_piece(A, art["back_end"], "", null, sofa_side(turned, edge, SOFA_REAR, 0, end), lift + up, art["slope_up"] - up, storey, 0.02, before))

/// Returns a spot of a sofa as the screen's quarter has it: along pixels along its picture and ahead pixels before the tile's middle. turned: the ways of those two, as sofa_pieces() has them.
/datum/free_view/proc/sofa_spot(list/turned, along, ahead)
	return free_view_screen_offset(turned[1] * along + turned[3] * ahead, turned[2] * along + turned[4] * ahead, quarter)

/// Returns the place of a flat piece from one spot along a sofa's picture to another, and from rear to ahead of the tile's middle. The top of its picture is toward the rear.
/datum/free_view/proc/sofa_flat(list/turned, from, to_end, rear, ahead)
	var/list/right = free_view_screen_offset(turned[1] * (to_end - from) / 32, turned[2] * (to_end - from) / 32, quarter)
	var/list/far = free_view_screen_offset(-turned[3] * (ahead - rear) / 32, -turned[4] * (ahead - rear) / 32, quarter)
	return sofa_spot(turned, (from + to_end) / 2, (rear + ahead) / 2) + list(right[1], far[1], right[2], far[2])

/// Returns the place of an upright piece along a sofa's picture, seen from the front (seen_from 1) or from behind (-1).
/datum/free_view/proc/sofa_face(list/turned, from, to_end, ahead, seen_from)
	var/wide = (to_end - from) / 32 * seen_from
	return sofa_spot(turned, (from + to_end) / 2, ahead) + free_view_screen_offset(turned[1] * wide, turned[2] * wide, quarter)

/// Returns the place of an upright piece across a sofa from rear to ahead, seen from the end of its picture that end names.
/datum/free_view/proc/sofa_side(list/turned, along, rear, ahead, end)
	var/deep = (ahead - rear) / 32 * -end
	return sofa_spot(turned, along, (rear + ahead) / 2) + free_view_screen_offset(turned[3] * deep, turned[4] * deep, quarter)

#undef SOFA_FRONT
#undef SOFA_REAR
#undef SOFA_SHADE
