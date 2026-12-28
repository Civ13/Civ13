// Bedsheets in the 2.5D view: a sheet lies flat instead of standing up on its edge. On a bed it is spread over the
// mattress, and over whoever lies there up to the pillow, with its sides hanging down (sheet_pieces()). Anywhere else it
// lies at its own size. The 2D view goes on showing its picture.

#define SHEET_BED_UP 9 // pixels from the floor to a mattress, as SOLID_TABLE_UP
#define SHEET_FROM -15 // where it begins on a bed, in pixels from the middle of the tile along it: at the foot,
#define SHEET_TO 6 // and ends: short of the pillow, which lies to the east,
#define SHEET_TO_CHIN 1 // or lower, where somebody's head comes out of it,
#define SHEET_DEEP 30 // and how far it reaches across the bed.
#define SHEET_OVER 4 // pixels a body lifts it
#define SHEET_HANGS 3 // pixels its sides hang below the top of the mattress
#define SHEET_ROWS 12 // rows of a sheet's picture, over any tassels: a border, then the pattern, and at the bottom SHEET_HEM
#define SHEET_HEM 4 // rows with the fold along its lower edge.

var/global/list/tilt_sheet_cache = null // lazy: "icon_state,width on a bed or 0" = what tilt_sheet_art() returns

/// Returns the bed that sheet A is spread on, or null.
/proc/tilt_sheet_bed(atom/movable/A)
	if (!isturf(A.loc))
		return null
	for (var/obj/structure/O in storey_contents(A.loc, A))
		if (tilt_solid(O) == TILT_SHAPE_TABLE && !istype(O, /obj/structure/table) && O.can_buckle)
			return O

/// Returns whether somebody lies under sheet A, which is spread on a bed.
/proc/tilt_sheet_sleeper(atom/movable/A)
	for (var/mob/living/M in storey_contents(A.loc, A))
		if (M.lying)
			return TRUE
	return FALSE

/// Returns sheet A's cloth, a whole picture in the colour of its edge, and the columns and rows its own picture fills: list(icon, icon, x1, x2, y1, y2).
/// wide: how many pixels of it lie on a bed. The cloth is then as big as the bed, its pattern repeated across, with its lower left corner in that of the picture; else it is its own picture.
/proc/tilt_sheet_art(atom/A, wide = 0)
	LAZYINITLIST(tilt_sheet_cache)
	var/key = "[A.icon_state],[wide]"
	. = tilt_sheet_cache[key]
	if (.)
		return
	var/list/art = tilt_art(A.icon, A.icon_state, SOUTH)
	if (!art)
		return null
	var/low = max(art[3], art[4] - SHEET_ROWS + 1)
	var/icon/hem = icon(A.icon, A.icon_state, SOUTH, 1)
	hem.Crop(art[1] + 1, low, art[1] + 1, low)
	hem.Scale(32, 32)
	var/icon/cloth = icon(A.icon, A.icon_state, SOUTH, 1)
	if (wide)
		cloth.DrawBox(null, 1, 1, 32, 32)
		var/up = 1
		while (up <= SHEET_DEEP)
			var/from = up == 1 ? low : low + SHEET_HEM
			var/rows = min(art[4] - from, SHEET_DEEP - up) // all but the border, which comes last
			if (rows <= 0)
				from = art[4]
				rows = 1
			var/icon/strip = icon(A.icon, A.icon_state, SOUTH, 1)
			strip.Crop(art[1], from, art[1] + wide - 1, from + rows - 1)
			cloth.Blend(strip, ICON_OVERLAY, 1, up)
			up += rows
	. = list(cloth, hem, art[1], art[2], art[3], art[4])
	tilt_sheet_cache[key] = .

/// Returns what the pieces of sheet A depend on besides how it looks and where it is.
/datum/free_view/proc/sheet_key(atom/movable/A)
	var/bed = tilt_sheet_bed(A)
	return ",[!!bed][bed && tilt_sheet_sleeper(A)],[tilt_on_table(A)]"

/// Returns the pieces of sheet A: its cloth lying flat, and on a bed the sides that hang from it.
/datum/free_view/proc/sheet_pieces(atom/movable/A, seen, lift, storey)
	. = list()
	if (!tilt_sheet_bed(A))
		var/list/own = tilt_sheet_art(A)
		if (own)
			. += list(solid_piece(A, own[1], "", null, flat_place(A.pixel_x, A.pixel_y), lift + tilt_on_table(A) + 1, 0, storey, 0.02, 0, TRUE))
		return
	var/over = tilt_sheet_sleeper(A)
	var/ends = over ? SHEET_TO_CHIN : SHEET_TO
	var/list/art = tilt_sheet_art(A, ends - SHEET_FROM)
	if (!art)
		return
	var/top = SHEET_BED_UP + (over ? SHEET_OVER : 1)
	var/low = SHEET_BED_UP - SHEET_HANGS
	var/middle = (SHEET_FROM + ends) / 2
	var/wide = (ends - SHEET_FROM) / 32
	var/part = over ? TILT_CREATURES - TILT_THINGS + 0.5 : 0.05 // over whoever lies under it
	. += list(solid_piece(A, art[1], "", null, flat_place(SHEET_FROM + 16, 16 - SHEET_DEEP / 2), lift + top, 0, storey, part, 0, TRUE))
	for (var/way in list(SOUTH, NORTH, WEST))
		if (!(seen & way))
			continue
		var/list/place
		if (way == WEST)
			place = upright_place(SHEET_FROM, 0, 0, -SHEET_DEEP / 32)
		else
			place = upright_place(middle, way == SOUTH ? -SHEET_DEEP / 2 : SHEET_DEEP / 2, way == SOUTH ? wide : -wide, 0)
		. += list(solid_piece(A, art[2], "", way == WEST ? "#b4b4b4" : "#d2d2d2", place, lift + low, top - low, storey, part - 0.01))

/// Draws the sheets on M's tile anew in every tilted view, as M lay down or got up. Until the next look one would go on covering the head of somebody who sits up.
/proc/free_views_lying_changed(mob/living/M)
	if (!isturf(M.loc) || !clients.len)
		return
	var/list/sheets = list()
	for (var/obj/item/weapon/bedsheet/sheet in storey_contents(M.loc, M))
		sheets += sheet
	if (!sheets.len)
		return
	for (var/client/C in clients)
		var/datum/free_view/V = C.free_view
		if (C.view_squash != 1 && V)
			V.sheets_show(sheets)

/// Draws these sheets anew at once, those of them that are in view.
/datum/free_view/proc/sheets_show(list/sheets)
	if (!owner || !centre || raised_for != order_key())
		return
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/list/fresh = list()
	var/list/gone = list()
	for (var/obj/sheet as anything in sheets)
		if (solids[sheet])
			solid_look(sheet, TILT_SHAPE_SHEET, sides_seen(), solids, angles, each, raised_sets_for(angles), fresh, gone, FALSE)
	owner.images -= gone
	owner.images += fresh

#undef SHEET_BED_UP
#undef SHEET_FROM
#undef SHEET_TO
#undef SHEET_TO_CHIN
#undef SHEET_ROWS
#undef SHEET_HEM
#undef SHEET_DEEP
#undef SHEET_OVER
#undef SHEET_HANGS
