// Player HUD layout: a scale for the whole HUD, plus per-tile position, size
// and lock, saved per HUD style in the player's preferences.
//
// A position is kept per axis as an anchor (WEST/CENTER/EAST, SOUTH/CENTER/NORTH)
// and the pixel offset of the tile's lower-left corner from that anchor point
// (the left edge, the centre, or the right edge of the view). BYOND resolves
// the anchor keywords itself, so tiles stay on their edge when the view resizes.
// Stored offsets are unscaled, so changing the HUD scale keeps a custom layout.

#define HUD_LAYOUT_MIN_SIZE 0.5
#define HUD_LAYOUT_MAX_SIZE 3
#define HUD_LAYOUT_SIZE_STEP 0.25

var/global/list/hud_scale_choices = list("50%" = 0.5, "75%" = 0.75, "100%" = 1, "125%" = 1.25, "150%" = 1.5, "175%" = 1.75, "200%" = 2)

/datum/preferences
	var/hud_scale = 1
	// Size of the hover name text under the mouse, separate from hud_scale.
	var/hover_text_scale = 1
	// FALSE hides the hover name panel under the mouse (OOC > Toggle Hover Text).
	var/hover_text_enabled = TRUE
	// TRUE shows the hover name as a status line at the bottom of the screen
	// instead of at the pointer (OOC > Hover Text Position).
	var/hover_text_bottom = FALSE
	// Entries "style~key~ax~ox~ay~oy~size~locked"; ax is "D" when the tile
	// keeps its default position.
	var/list/hud_layout = list()

/client
	var/hud_edit_mode = FALSE
	// Stands in for the open storage window while editing; never on screen.
	var/obj/screen/hud_storage_handle = null // owned
	var/hud_grab_x = 0
	var/hud_grab_y = 0

/obj/screen
	var/hud_layout_key = null
	var/hud_default_loc = null
	var/hud_size = 1
	var/hud_ax = null
	var/hud_ox = 0
	var/hud_ay = null
	var/hud_oy = 0
	// Action buttons move as one bar; this is a button's offset from the first.
	var/hud_rel_x = 0
	var/hud_rel_y = 0

////////////////////////// screen_loc helpers //////////////////////////

// One axis of a screen_loc, e.g. "EAST-1:28", "7:5" or "CENTER".
// Returns list(anchor, pixel offset of the tile's lower-left from the anchor point).
/// Parses one screen location axis text such as WEST+2:8 into an anchor and offsets, or null if invalid.
/proc/hud_parse_axis(text, horizontal)
	var/px = 0
	var/colon = findtext(text, ":")
	if (colon)
		px = text2num(copytext(text, colon + 1))
		if (!isnum(px))
			px = 0
		text = copytext(text, 1, colon)
	text = trim(uppertext(text))
	var/low = horizontal ? "WEST" : "SOUTH"
	var/high = horizontal ? "EAST" : "NORTH"
	var/anchor = low
	var/base = 0
	var/shift_text = null
	if (findtext(text, low) == 1)
		shift_text = copytext(text, length(low) + 1)
	else if (findtext(text, high) == 1)
		anchor = high
		base = -32
		shift_text = copytext(text, length(high) + 1)
	else if (findtext(text, "CENTER") == 1)
		anchor = "CENTER"
		base = -16
		shift_text = copytext(text, 7)
	else
		var/tile = text2num(text)
		if (!isnum(tile))
			return null
		base = (tile - 1) * 32
	if (shift_text)
		var/shift = text2num(replacetext(shift_text, "+", ""))
		if (isnum(shift))
			base += shift * 32
	return list(anchor, base + px)

// Returns list(ax, ox, ay, oy) for a single-position screen_loc, or null.
/// Parses a screen_loc text into anchors and offsets for both axes, or returns null if it cannot be parsed.
/proc/hud_parse_screen_loc(loc)
	if (!istext(loc) || findtext(loc, " to ") || findtext(loc, ".map"))
		return null
	var/list/parts = splittext(loc, ",")
	if (parts.len != 2)
		return null
	var/list/X = hud_parse_axis(parts[1], TRUE)
	var/list/Y = hud_parse_axis(parts[2], FALSE)
	if (!X || !Y)
		return null
	return list(X[1], X[2], Y[1], Y[2])

/// Returns the screen location text for an anchor and pixel offset on one axis.
/proc/hud_axis_text(anchor, offset)
	offset = round(offset)
	switch (anchor)
		if ("EAST", "NORTH")
			offset += 32
		if ("CENTER")
			offset += 16
	return "[anchor]:[offset]"

// Scales a w x h pixel icon (32x32 unless given) by k about its lower-left
// corner. BYOND scales about the icon's centre, so a taller icon such as the
// body part selector needs its own height here or it drifts up or down.
/// Returns a matrix that scales a tile of size w by h by factor k about its centre, or null when k is 1.
/proc/hud_scale_matrix(k, w = 32, h = 32)
	if (k == 1)
		return null
	return matrix(k, 0, w / 2 * (k - 1), 0, k, h / 2 * (k - 1))

// True for identity and for matrices made by hud_scale_matrix(), so the HUD
// never overwrites an item's own rotation or flip.
/// Returns TRUE when matrix M is a plain HUD scaling matrix or null.
/proc/is_hud_scale_matrix(matrix/M)
	if (!M)
		return TRUE
	if (M.b != 0 || M.d != 0 || M.a != M.e)
		return FALSE
	return abs(M.c - 16 * (M.a - 1)) < 0.01 && abs(M.f - 16 * (M.a - 1)) < 0.01

/// Scales item I to match the HUD scale of the screen slot it sits in.
/proc/hud_scale_item(obj/item/I, obj/screen/slot)
	if (!I || !is_hud_scale_matrix(I.transform))
		return
	I.transform = slot ? slot.transform : null

/// Removes the HUD scaling from item I.
/proc/hud_unscale_item(obj/item/I)
	if (I && I.transform && is_hud_scale_matrix(I.transform))
		I.transform = null

// Pixel position of a screen-loc mouse parameter ("[map:]x:px,y:py"),
// counted from the view's lower-left. Returns list(x, y) or null.
/// Returns the mouse position in screen pixels from click params, or null if unavailable.
/proc/hud_mouse_pixels(params)
	var/list/P = params2list(params)
	var/loc = P ? P["screen-loc"] : null
	if (!loc)
		return null
	var/list/parts = splittext(loc, ",")
	if (parts.len != 2)
		return null
	var/list/out = list()
	for (var/i = 1 to 2)
		var/list/bits = splittext(parts[i], ":")
		if (bits.len < 2)
			return null
		var/tile = text2num(bits[bits.len - 1])
		var/px = text2num(bits[bits.len])
		if (!isnum(tile) || !isnum(px))
			return null
		out += (tile - 1) * 32 + px
	return out

/// Returns the pixel origin of an anchor along an axis of size size_px.
/proc/hud_anchor_origin(anchor, size_px)
	switch (anchor)
		if ("EAST", "NORTH")
			return size_px
		if ("CENTER")
			return size_px / 2
	return 0

////////////////////////// layout storage //////////////////////////

/// Returns the saved layout entry for HUD style and tile key, or null if none.
/datum/preferences/proc/hud_layout_entry(style, key)
	var/prefix = "[style]~[key]~"
	for (var/entry in hud_layout)
		if (istext(entry) && findtext(entry, prefix) == 1)
			var/list/F = splittext(entry, "~")
			if (F.len != 8)
				continue
			return F
	return null

/// Replaces the saved layout entry for style and tile key with F, or removes it when F is null.
/datum/preferences/proc/set_hud_layout_entry(style, key, list/F)
	var/prefix = "[style]~[key]~"
	for (var/entry in hud_layout.Copy())
		if (istext(entry) && findtext(entry, prefix) == 1)
			hud_layout -= entry
	if (F)
		hud_layout += jointext(F, "~")

/// Resets the saved HUD scale to 1 if it is not a valid number in range.
/datum/preferences/proc/sanitize_hud_scale()
	if (!isnum(hud_scale) || hud_scale < 0.5 || hud_scale > 3)
		hud_scale = 1

////////////////////////// reflow at large scales //////////////////////////

// A default tile scales toward the screen edge or centre it sits nearest.
/// Returns the nearest screen anchors and offsets for a tile at the given position in a view of view_w by view_h.
/proc/hud_infer_anchor(list/D, view_w, view_h)
	var/x = hud_anchor_origin(D[1], view_w) + D[2]
	var/y = hud_anchor_origin(D[3], view_h) + D[4]
	var/cx = x + 16
	var/cy = y + 16
	var/ax = cx < view_w / 3 ? "WEST" : (cx > view_w * 2 / 3 ? "EAST" : "CENTER")
	var/ay = cy < view_h / 3 ? "SOUTH" : (cy > view_h * 2 / 3 ? "NORTH" : "CENTER")
	return list(ax, x - hud_anchor_origin(ax, view_w), ay, y - hud_anchor_origin(ay, view_h))

// Splits list(tile, x, y, w, h) entries into runs that overlap along one axis
// (2 = x, 3 = y) at 100%, so tiles that share a spot or a column move together.
// w and h are the tile's footprint in pixels at 100% (32 when left out).
/// Returns the layout tiles sorted along axis and grouped into flows.
/proc/hud_flow_groups(list/entries, axis)
	var/list/sorted = list()
	for (var/list/T in entries)
		var/i = 1
		while (i <= sorted.len)
			var/list/O = sorted[i]
			if (O[axis] > T[axis])
				break
			i++
		sorted.Insert(i, list(T))
	. = list()
	var/list/current = null
	var/current_end = 0
	for (var/list/T in sorted)
		if (current && T[axis] < current_end)
			current += list(T)
		else
			current = list(T)
			. += list(current)
		current_end = max(current_end, T[axis] + hud_flow_extent(T, axis))

/// Returns the size of a layout tile along axis, defaulting to 32.
/proc/hud_flow_extent(list/T, axis)
	return T.len >= axis + 2 ? T[axis + 2] : 32

/// Places screen object S at x, y at scale g, kept inside the view, and updates its screen location.
/proc/hud_flow_place(obj/screen/S, x, y, g, view_w, view_h, w = 32, h = 32)
	x = clamp(x, 0, max(0, view_w - w * g))
	y = clamp(y, 0, max(0, view_h - h * g))
	S.hud_ax = (x + w * g / 2 > view_w / 2) ? "EAST" : "WEST"
	S.hud_ox = x - hud_anchor_origin(S.hud_ax, view_w)
	S.hud_ay = "SOUTH"
	S.hud_oy = y
	S.screen_loc = "[hud_axis_text(S.hud_ax, S.hud_ox)],[hud_axis_text(S.hud_ay, S.hud_oy)]"

// TRUE when scaling by g makes two tiles overlap that sit apart at 100%.
// flow: list(tile, x, y, w, h) at 100%; scaled: list(x, y) of the same tiles at g.
// Tiles that already share space at 100% (a button drawn in one corner of its
// icon, the swap bar over the equip button) are meant to.
/// Returns TRUE when any tiles in the flow would overlap each other at scale g.
/proc/hud_flow_collides(list/flow, list/scaled, g)
	for (var/i = 1 to flow.len - 1)
		var/list/A = flow[i]
		var/list/As = scaled[i]
		for (var/j = i + 1 to flow.len)
			var/list/B = flow[j]
			var/list/Bs = scaled[j]
			if (As[1] + A[4] * g - 0.5 <= Bs[1] || Bs[1] + B[4] * g - 0.5 <= As[1])
				continue
			if (As[2] + A[5] * g - 0.5 <= Bs[2] || Bs[2] + B[5] * g - 0.5 <= As[2])
				continue
			if (A[2] + A[4] > B[2] && B[2] + B[4] > A[2] && A[3] + A[5] > B[3] && B[3] + B[5] > A[3])
				continue
			return TRUE
	return FALSE

// Above 100% the default HUD no longer fits a standard view. The right-hand
// status column stacks up the right edge, wrapping leftward when too tall;
// every other column of tiles drops into the lowest free spot from the left,
// so the bar wraps into extra rows instead of overlapping.
/// Rearranges the tiles in flow at scale g so they fit the view without overlapping.
/proc/hud_reflow(list/flow, g, view_w, view_h)
	var/s = 32 * g
	var/list/east = list()
	var/list/rest = list()
	for (var/list/T in flow)
		if (T[2] + 16 > view_w - 32)
			east += list(T)
		else
			rest += list(T)
	var/east_w = 0
	if (east.len)
		east_w = s
		var/col_x = view_w - s
		var/y = 0
		for (var/list/G in hud_flow_groups(east, 3))
			var/y0 = G[1][3]
			var/y1 = y0
			for (var/list/T in G)
				y0 = min(y0, T[3])
				y1 = max(y1, T[3] + hud_flow_extent(T, 3))
			var/gh = (y1 - y0) * g
			if (y > 0 && y + gh > view_h)
				col_x -= s
				east_w += s
				y = 0
			for (var/list/T in G)
				hud_flow_place(T[1], col_x, y + (T[3] - y0) * g, g, view_w, view_h, hud_flow_extent(T, 2), hud_flow_extent(T, 3))
			y += gh
	var/limit = round(view_w - east_w)
	var/step = 4
	var/list/sky = new /list(round(limit / step) + 1)
	for (var/i = 1 to sky.len)
		sky[i] = 0
	for (var/list/G in hud_flow_groups(rest, 2))
		var/x0 = G[1][2]
		var/x1 = x0
		var/y0 = G[1][3]
		var/y1 = y0
		for (var/list/T in G)
			x0 = min(x0, T[2])
			x1 = max(x1, T[2] + hud_flow_extent(T, 2))
			y0 = min(y0, T[3])
			y1 = max(y1, T[3] + hud_flow_extent(T, 3))
		var/gw = (x1 - x0) * g
		var/gh = (y1 - y0) * g
		var/cells = max(1, round(-(-gw / step)))
		var/best_cell = 1
		var/best_top = null
		for (var/c = 1, c + cells - 1 <= sky.len, c++)
			var/top = 0
			for (var/j = c, j < c + cells, j++)
				top = max(top, sky[j])
			if (isnull(best_top) || top < best_top - 0.01)
				best_top = top
				best_cell = c
		if (isnull(best_top))
			best_top = 0
		for (var/j = best_cell, j < min(sky.len + 1, best_cell + cells), j++)
			sky[j] = best_top + gh
		var/gx = (best_cell - 1) * step
		for (var/list/T in G)
			hud_flow_place(T[1], gx + (T[2] - x0) * g, best_top + (T[3] - y0) * g, g, view_w, view_h, hud_flow_extent(T, 2), hud_flow_extent(T, 3))

// Where a storage window goes, in whole tiles from its usual place.
// x0/y0: the window's usual lower-left pixel; w/h: its size in pixels.
// custom: list(x, y) the player dragged it to, or null. rects: list(x, y, size)
// or list(x, y, w, h) of the HUD tiles on screen. Above 100% a window in its usual place moves up
// clear of the tiles below it. The window always stays on screen.
/// Returns how far to shift a storage window at x0, y0 so it fits the view and avoids other HUD rectangles.
/proc/hud_storage_shift_for(x0, y0, w, h, g, view_w, view_h, list/custom, list/rects)
	var/dx = 0
	var/dy = 0
	if (custom)
		dx = round((custom[1] - x0) / 32, 1)
		dy = round((custom[2] - y0) / 32, 1)
	else if (g > 1)
		var/top = y0
		for (var/list/R in rects)
			var/rh = R.len >= 4 ? R[4] : R[3]
			if (R[1] < x0 + w && R[1] + R[3] > x0 && R[2] < view_h / 2)
				top = max(top, R[2] + rh)
		dy = -round(-(top - y0) / 32)
	var/min_dx = -round(x0 / 32)
	var/min_dy = -round(y0 / 32)
	dx = max(min_dx, min(dx, round((view_w - w - x0) / 32)))
	dy = max(min_dy, min(dy, round((view_h - h - y0) / 32)))
	return list(dx, dy)

////////////////////////// applying the layout //////////////////////////

var/global/list/hud_icon_px_cache = list()

// The tile's icon size in pixels, which the scale matrix needs.
/// Returns the pixel width and height of this screen object's icon, cached per icon file.
/obj/screen/proc/hud_icon_px()
	if (!icon)
		return list(32, 32)
	var/key = "[icon]"
	var/list/px = hud_icon_px_cache[key]
	if (!px)
		var/icon/I = icon(icon)
		px = list(I.Width() || 32, I.Height() || 32)
		hud_icon_px_cache[key] = px
	return px

// Enlarged tiles keep sharp pixels. Shrunk tiles stay smoothed: dropping
// whole pixel rows below 100% garbles the lettering on buttons.
/// Turns pixel scaling on for atom A when k is above 1, otherwise off.
/proc/hud_pixel_scale(atom/A, k)
	if (k > 1)
		A.appearance_flags |= PIXEL_SCALE
	else
		A.appearance_flags &= ~PIXEL_SCALE

// The space the tile takes on screen at 100%, including offset overlays.
/// Returns the pixel size this screen object occupies in the HUD layout.
/obj/screen/proc/hud_footprint()
	return hud_icon_px()

// Called after the tile's scale changes; k is its total scale.
/// Hook called when the HUD is rescaled by factor k. Does nothing by default.
/obj/screen/proc/hud_rescaled(k)
	return

// The swap button is two 32px halves: the left icon and a right overlay one
// tile over. Overlay offsets are not scaled by the transform, so the right
// half's offset follows the scale or the button splits apart (below 100%) or
// overlaps itself (above).
/obj/screen/swap/hud_footprint()
	return list(64, 32)

/obj/screen/swap/hud_rescaled(k)
	overlays.Cut()
	var/image/right = image(icon = icon, icon_state = "swap-r", pixel_x = 32 * k)
	hud_pixel_scale(right, k)
	overlays += right

/// Returns the list of HUD tiles that can be moved by the layout editor.
/mob/living/human/proc/hud_layout_elements()
	. = list()
	for (var/name in HUDneed)
		if (name == "hover name")
			continue
		var/obj/screen/S = HUDneed[name]
		if (istype(S))
			if (!S.hud_layout_key)
				S.hud_layout_key = "need:[name]"
			. += S
	for (var/obj/screen/inventory/S in HUDinventory)
		if (!S.hud_layout_key)
			S.hud_layout_key = "inv:[S.slot_id]"
		. += S
	if (hud_used)
		for (var/obj/screen/S in hud_used.vehicle_hud)
			if (!S.hud_layout_key)
				S.hud_layout_key = "veh:[S.type]"
			. += S
		for (var/obj/screen/S in hud_used.train_hud)
			if (!S.hud_layout_key)
				S.hud_layout_key = "train:[S.type]"
			. += S

// Action buttons in bar order, skipping any an older drag pinned in place.
/// Returns the action buttons that have not been moved by hand.
/mob/living/human/proc/hud_action_buttons()
	. = list()
	for (var/datum/action/A in actions)
		var/obj/screen/movable/action_button/B = A.button
		. += B
	for (var/obj/screen/movable/action_button/B in .)
		if (B.moved)
			. -= B

/mob/living/human/update_action_buttons()
	..()
	apply_action_bar_layout()

// The action bar keeps its default spacing; its first button is the bar's
// position, and HUD scale and the bar's size scale the whole bar.
/// Positions the action button bar according to the player's saved layout and scale.
/mob/living/human/proc/apply_action_bar_layout()
	if (!client || !client.prefs || !hud_used)
		return
	var/datum/preferences/P = client.prefs
	P.sanitize_hud_scale()
	var/g = P.hud_scale
	var/size = 1
	var/list/D1 = hud_parse_screen_loc(hud_used.ButtonNumberToScreenCoords(1))
	if (!D1)
		return
	var/list/bar = D1
	var/list/F = P.hud_layout_entry(defaultHUD, "actions")
	if (F)
		var/stored_size = text2num(F[7])
		if (isnum(stored_size))
			size = clamp(stored_size, HUD_LAYOUT_MIN_SIZE, HUD_LAYOUT_MAX_SIZE)
		if (F[3] != "D")
			var/ox = text2num(F[4])
			var/oy = text2num(F[6])
			if (isnum(ox) && isnum(oy) && (F[3] in list("WEST", "CENTER", "EAST")) && (F[5] in list("SOUTH", "CENTER", "NORTH")))
				bar = list(F[3], ox, F[5], oy)
	var/k = g * size
	var/list/V = getviewsize(client.view)
	if (client.view_shown)
		V = getviewsize(client.view_shown)
	var/view_w = V[1] * 32
	var/view_h = V[2] * 32
	var/x0 = hud_anchor_origin(bar[1], view_w)
	var/y0 = hud_anchor_origin(bar[3], view_h)
	var/n = 0
	for (var/datum/action/A in actions)
		n++
		var/obj/screen/movable/action_button/B = A.button
		if (!B || B.moved)
			continue
		var/list/Dn = hud_parse_screen_loc(hud_used.ButtonNumberToScreenCoords(n))
		if (!Dn)
			continue
		B.hud_layout_key = "actions"
		B.hud_size = size
		B.hud_rel_x = (Dn[2] - D1[2]) * k
		B.hud_rel_y = (Dn[4] - D1[4]) * k
		B.hud_ax = bar[1]
		B.hud_ay = bar[3]
		B.hud_ox = clamp(x0 + bar[2] * g + B.hud_rel_x, 0, max(0, view_w - 32 * k)) - x0
		B.hud_oy = clamp(y0 + bar[4] * g + B.hud_rel_y, 0, max(0, view_h - 32 * k)) - y0
		B.screen_loc = "[hud_axis_text(B.hud_ax, B.hud_ox)],[hud_axis_text(B.hud_ay, B.hud_oy)]"
		B.transform = hud_scale_matrix(k)
		hud_pixel_scale(B, k)
		if (client.hud_edit_mode)
			B.color = hud_tile_locked(B) ? "#ff8a8a" : "#9cff9c"
	client.hud_laid_out()

/// Applies the player's saved HUD layout and scale to all HUD tiles.
/mob/living/human/proc/apply_hud_layout()
	if (!client || !client.prefs)
		return
	var/datum/preferences/P = client.prefs
	P.sanitize_hud_scale()
	var/g = P.hud_scale
	var/list/V = getviewsize(client.view)
	// The part of a larger view the player sees (mob_view.dm).
	if (client.view_shown)
		V = getviewsize(client.view_shown)
	var/view_w = V[1] * 32
	var/view_h = V[2] * 32
	var/list/design = getviewsize(HUD_DESIGN_VIEW)
	var/design_w = design[1] * 32
	var/design_h = design[2] * 32
	fit_fullscreen_overlays(V)
	// Default inventory and control tiles above 100% are reflowed together so
	// they never cover each other; entries are list(tile, x, y, w, h) at 100%.
	var/list/flow = list()
	// Where each flow tile lands when it only scales toward its own edge.
	var/list/scaled = list()
	var/datum/hud/style = global.HUDdatums[defaultHUD]
	var/anchored = style && style.anchored_layout
	var/list/wide = (style && V[1] >= design[1] + 2) ? style.wide_locs : null
	for (var/obj/screen/S in hud_layout_elements())
		if (!S.hud_default_loc)
			S.hud_default_loc = S.screen_loc
		var/list/D = hud_parse_screen_loc(S.hud_default_loc)
		if (!D)
			continue
		var/list/foot = S.hud_footprint()
		var/list/px = S.hud_icon_px()
		var/size = 1
		var/custom = FALSE
		var/list/F = P.hud_layout_entry(defaultHUD, S.hud_layout_key)
		if (F)
			var/stored_size = text2num(F[7])
			if (isnum(stored_size))
				size = clamp(stored_size, HUD_LAYOUT_MIN_SIZE, HUD_LAYOUT_MAX_SIZE)
			if (F[3] != "D")
				var/ox = text2num(F[4])
				var/oy = text2num(F[6])
				if (isnum(ox) && isnum(oy) && (F[3] in list("WEST", "CENTER", "EAST")) && (F[5] in list("SOUTH", "CENTER", "NORTH")))
					D = list(F[3], ox, F[5], oy)
					custom = TRUE
		if (!custom)
			// Default positions are written for the 15x15 design grid; anchor them
			// there so the right-hand column and bar follow the edge of a wider view.
			// An anchored style names each tile's edge itself.
			// A style may name another spot for a tile on a wide view (wide_locs).
			var/list/W = wide ? hud_parse_screen_loc(wide[S.hud_layout_key]) : null
			if (W)
				D = W
			else if (!anchored)
				D = hud_infer_anchor(D, design_w, design_h)
			if (g > 1 && size == 1 && (findtext(S.hud_layout_key, "need:") == 1 || findtext(S.hud_layout_key, "inv:") == 1))
				flow += list(list(S, hud_anchor_origin(D[1], view_w) + D[2], hud_anchor_origin(D[3], view_h) + D[4], foot[1], foot[2]))
				scaled += list(list(hud_anchor_origin(D[1], view_w) + D[2] * g, hud_anchor_origin(D[3], view_h) + D[4] * g))
		S.hud_size = size
		S.hud_ax = D[1]
		S.hud_ay = D[3]
		// Keep every tile fully on screen; a large scale on a narrow view
		// would otherwise push edge tiles past the far edge.
		var/edge_w = foot[1] * g * size
		var/edge_h = foot[2] * g * size
		var/x0 = hud_anchor_origin(S.hud_ax, view_w)
		var/y0 = hud_anchor_origin(S.hud_ay, view_h)
		S.hud_ox = clamp(x0 + D[2] * g, 0, max(0, view_w - edge_w)) - x0
		S.hud_oy = clamp(y0 + D[4] * g, 0, max(0, view_h - edge_h)) - y0
		S.screen_loc = "[hud_axis_text(S.hud_ax, S.hud_ox)],[hud_axis_text(S.hud_ay, S.hud_oy)]"
		S.transform = hud_scale_matrix(g * size, px[1], px[2])
		hud_pixel_scale(S, g * size)
		S.hud_rescaled(g * size)
	// An anchored style keeps its groups while they still fit side by side.
	if (anchored && !hud_flow_collides(flow, scaled, g))
		flow = list()
	if (flow.len)
		hud_reflow(flow, g, view_w, view_h)
	sync_inventory_screen_locs()
	apply_action_bar_layout()
	if (istype(s_active, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/open_storage = s_active
		open_storage.orient2hud(src)
	if (client.hud_edit_mode)
		hud_edit_tint()
	hud_lock_refresh()
	client.hud_laid_out()

// Full-screen overlays (damage, blindness, gas mask, field of vision) are
// 480x480 icons drawn for a 15x15 view. Centre them and scale them up evenly so
// they still cover a wider view; the rows past the top and bottom are clipped.
/// Scales the fullscreen overlays to fit a view of size V.
/mob/living/human/proc/fit_fullscreen_overlays(list/V)
	var/k = max(V[1], V[2]) / 15
	for (var/name in list("damageoverlay", "fov", "gasmask"))
		var/obj/screen/S = HUDtech[name]
		if (!istype(S))
			continue
		S.screen_loc = "CENTER-7,CENTER-7"
		if (k == 1)
			S.transform = null
			continue
		// A transform scales about the centre of the object's own icon; the
		// 480px picture can be an underlay of a 32px object, so move its centre
		// back to the middle of the screen.
		var/list/px = S.hud_icon_px()
		var/shift_x = (240 - px[1] / 2) * (1 - k)
		var/shift_y = (240 - px[2] / 2) * (1 - k)
		S.transform = matrix(k, 0, shift_x, 0, k, shift_y)

/// Returns how far a storage window at x0, y0 should shift. No shift by default.
/mob/proc/hud_storage_shift(x0, y0, w, h)
	return list(0, 0)

/mob/living/human/hud_storage_shift(x0, y0, w, h)
	if (!client || !client.prefs)
		return list(0, 0)
	var/list/V = getviewsize(client.shown_view())
	var/view_w = V[1] * 32
	var/view_h = V[2] * 32
	var/g = client.prefs.hud_scale
	var/list/custom = null
	var/list/F = client.prefs.hud_layout_entry(defaultHUD, "storage")
	if (F && F[3] != "D")
		var/ox = text2num(F[4])
		var/oy = text2num(F[6])
		if (isnum(ox) && isnum(oy))
			custom = list(hud_anchor_origin(F[3], view_w) + ox * g, hud_anchor_origin(F[5], view_h) + oy * g)
	var/list/rects = list()
	if (!custom && g > 1)
		for (var/obj/screen/S in hud_layout_elements())
			if (S.hud_ax && (S in client.screen))
				var/list/foot = S.hud_footprint()
				rects += list(list(hud_anchor_origin(S.hud_ax, view_w) + S.hud_ox, hud_anchor_origin(S.hud_ay, view_h) + S.hud_oy, foot[1] * g * S.hud_size, foot[2] * g * S.hud_size))
	. = hud_storage_shift_for(x0, y0, w, h, g, view_w, view_h, custom, rects)
	var/obj/screen/handle = hud_storage_tile()
	handle.hud_ax = "WEST"
	handle.hud_ox = x0 + .[1] * 32
	handle.hud_ay = "SOUTH"
	handle.hud_oy = y0 + .[2] * 32
	// A storage window is placed by tile number, which counts from the edge of the whole view.
	var/list/pad = client.shown_view_pad()
	.[1] += pad[1] / 32
	.[2] += pad[2] / 32

/// Returns the movable handle tile for the storage window, creating it if needed.
/mob/living/human/proc/hud_storage_tile()
	if (!client.hud_storage_handle)
		var/obj/screen/S = new
		S.name = "storage window"
		S.hud_layout_key = "storage"
		client.hud_storage_handle = S
	return client.hud_storage_handle

/// Returns TRUE when tile S is locked in the layout editor.
/mob/living/human/proc/hud_tile_locked(obj/screen/S)
	var/list/F = client.prefs.hud_layout_entry(defaultHUD, S.hud_layout_key)
	return F && F[8] == "1"

/// Tints HUD tiles green or red to show which are unlocked or locked while editing.
/mob/living/human/proc/hud_edit_tint()
	for (var/obj/screen/S in hud_layout_elements() + hud_action_buttons())
		S.color = hud_tile_locked(S) ? "#ff8a8a" : "#9cff9c"

// The editable tile under the mouse: the tile itself or an item worn in its slot.
/// Returns the editable HUD tile that object refers to, or null.
/mob/living/human/proc/hud_layout_target(object)
	if (!istype(object, /atom))
		return null
	var/list/elements = hud_layout_elements()
	if (object in elements)
		return object
	if (istype(object, /obj/screen/movable/action_button) && (object in hud_action_buttons()))
		return object
	if (istype(s_active, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/T = s_active
		if ((object in list(T.boxes, T.storage_start, T.storage_continue, T.storage_end, T.closer)) || (istype(object, /obj/item) && object:loc == T))
			return hud_storage_tile()
	if (istype(object, /obj/item))
		for (var/obj/screen/inventory/S in HUDinventory)
			if (S.slot_id && get_equipped_item(S.slot_id) == object && (S in elements))
				return S
	return null

/// Returns a readable name for HUD tile S.
/proc/hud_tile_name(obj/screen/S)
	if (S.hud_layout_key == "actions")
		return "The action bar"
	if (S.hud_layout_key == "storage")
		return "The storage window"
	return capitalize(S.name)

/// Returns the saved layout entry for tile S, or a default entry.
/mob/living/human/proc/hud_tile_entry(obj/screen/S)
	var/list/F = client.prefs.hud_layout_entry(defaultHUD, S.hud_layout_key)
	if (!F)
		F = list(defaultHUD, S.hud_layout_key, "D", "0", "D", "0", "1", "0")
	return F

/// Moves tile S to follow the mouse position, counted from the corner of shown_view(), and saves its new place.
/mob/living/human/proc/hud_move_tile(obj/screen/S, list/mouse)
	var/list/V = getviewsize(client.shown_view())
	var/w = V[1] * 32
	var/h = V[2] * 32
	var/g = client.prefs.hud_scale
	var/k = g * S.hud_size
	var/list/foot = S.hud_footprint()
	var/x = clamp(mouse[1] - client.hud_grab_x - S.hud_rel_x, 0, max(0, w - foot[1] * k))
	var/y = clamp(mouse[2] - client.hud_grab_y - S.hud_rel_y, 0, max(0, h - foot[2] * k))
	var/cx = x + foot[1] / 2 * k
	var/cy = y + foot[2] / 2 * k
	var/ax = cx < w / 3 ? "WEST" : (cx > w * 2 / 3 ? "EAST" : "CENTER")
	var/ay = cy < h / 3 ? "SOUTH" : (cy > h * 2 / 3 ? "NORTH" : "CENTER")
	var/list/F = hud_tile_entry(S)
	F[3] = ax
	F[4] = "[round((x - hud_anchor_origin(ax, w)) / g, 0.01)]"
	F[5] = ay
	F[6] = "[round((y - hud_anchor_origin(ay, h)) / g, 0.01)]"
	client.prefs.set_hud_layout_entry(defaultHUD, S.hud_layout_key, F)
	apply_hud_layout()

/// Changes the size of tile S by step within the allowed range and saves it.
/mob/living/human/proc/hud_resize_tile(obj/screen/S, step)
	var/list/F = hud_tile_entry(S)
	var/size = text2num(F[7])
	if (!isnum(size))
		size = 1
	size = clamp(size + step, HUD_LAYOUT_MIN_SIZE, HUD_LAYOUT_MAX_SIZE)
	F[7] = "[size]"
	client.prefs.set_hud_layout_entry(defaultHUD, S.hud_layout_key, F)
	apply_hud_layout()
	to_chat(src, SPAN_NOTICE("[hud_tile_name(S)] is now [round(size * 100)]% size."))

/// Locks or unlocks tile S in the layout editor.
/mob/living/human/proc/hud_toggle_lock(obj/screen/S)
	var/list/F = hud_tile_entry(S)
	F[8] = (F[8] == "1") ? "0" : "1"
	if (F[3] == "D" && F[7] == "1" && F[8] == "0")
		F = null
	client.prefs.set_hud_layout_entry(defaultHUD, S.hud_layout_key, F)
	hud_edit_tint()
	to_chat(src, SPAN_NOTICE("[hud_tile_name(S)] is now [(F && F[8] == "1") ? "locked" : "unlocked"]."))

/// Ends HUD layout editing mode and restores normal HUD colours.
/mob/living/human/proc/end_hud_edit()
	if (!client)
		return
	client.hud_edit_mode = FALSE
	recolor_HUD(client.prefs.UI_style_color, client.prefs.UI_style_alpha)
	if (hud_used)
		for (var/obj/screen/S in hud_used.vehicle_hud)
			S.color = null
		for (var/obj/screen/S in hud_used.train_hud)
			S.color = null
	// Restores each action button's availability colour.
	update_action_buttons()
	hud_lock_refresh()

////////////////////////// padlock key //////////////////////////

// The quarter-tile padlock in every HUD style (datums/hud.dm): the same switch
// as the Edit HUD Layout verb. Open while the HUD can be dragged about.
/obj/screen/hud_lock
	name = "unlock HUD"
	desc = "Unlock your HUD to drag its parts around, then lock it again to keep them there."
	icon_state = "hud_locked"

// Drawn as a 16px button in the lower-left corner of its tile.
/obj/screen/hud_lock/hud_footprint()
	return list(16, 16)

/obj/screen/hud_lock/Click()
	if (usr != parentmob || !usr.client)
		return TRUE
	usr.client.edit_hud_layout()
	return TRUE

/// Shows on the padlock key whether the HUD can be dragged about now.
/mob/living/human/proc/hud_lock_refresh()
	var/obj/screen/hud_lock/key = HUDneed["hud lock"]
	if (!istype(key) || !client)
		return
	key.icon_state = client.hud_edit_mode ? "hud_unlocked" : "hud_locked"
	key.name = client.hud_edit_mode ? "lock HUD" : "unlock HUD"

////////////////////////// mouse hooks //////////////////////////

/// Returns this client's human mob while in HUD edit mode, otherwise null.
/client/proc/hud_edit_human()
	if (!hud_edit_mode)
		return null
	if (!ishuman(mob) || !mob.client)
		hud_edit_mode = FALSE
		return null
	return mob

/// Returns the mouse position in pixels from the corner of shown_view(), where HUD tiles are placed, or null.
/client/proc/hud_shown_mouse(params)
	var/list/mouse = hud_mouse_pixels(params)
	if (!mouse)
		return null
	var/list/pad = shown_view_pad()
	return list(mouse[1] - pad[1], mouse[2] - pad[2])

/client/MouseDown(object, location, control, params)
	agent_human_input()
	var/mob/living/human/H = hud_edit_human()
	if (H)
		var/obj/screen/S = H.hud_layout_target(object)
		if (S)
			var/list/mouse = hud_shown_mouse(params)
			var/list/V = getviewsize(shown_view())
			if (mouse && S.hud_ax)
				hud_grab_x = mouse[1] - (hud_anchor_origin(S.hud_ax, V[1] * 32) + S.hud_ox)
				hud_grab_y = mouse[2] - (hud_anchor_origin(S.hud_ay, V[2] * 32) + S.hud_oy)
			else
				hud_grab_x = 16
				hud_grab_y = 16
			return
	return ..()

/client/MouseDrop(src_object, over_object, src_location, over_location, src_control, over_control, params)
	agent_human_input()
	// PROTOTYPE, off unless a debug verb made it (orbit_map_turn.dm): both ends
	// of a drag are what is drawn under the pointer on a turned map.
	if (orbit_map_turn)
		var/list/seen = orbit_map_turn.click(over_object, params, FALSE)
		var/atom/from = orbit_map_turn.take_pressed(src_object)
		if (seen || from != src_object)
			if (from != src_object)
				src_object = from
				src_location = isturf(from) ? from : from.loc
			if (seen)
				var/atom/onto = seen[1]
				if (!onto)
					return
				over_object = onto
				over_location = isturf(onto) ? onto : onto.loc
	// Held still while they leave for another land (travel_hold.dm).
	if (travel_hold_input(mob))
		return
	// Nobody drags a leaving traveller, their things or anything aboard their ship.
	if (travel_holds && ((isatom(src_object) && travel_hold_refuses(mob, src_object)) || (isatom(over_object) && travel_hold_refuses(mob, over_object))))
		return
	var/mob/living/human/H = hud_edit_human()
	if (H)
		var/obj/screen/S = H.hud_layout_target(src_object)
		if (S)
			if (H.hud_tile_locked(S))
				to_chat(H, SPAN_WARNING("[hud_tile_name(S)] is locked. Click it to unlock it."))
				return
			var/list/mouse = hud_shown_mouse(params)
			if (mouse)
				H.hud_move_tile(S, mouse)
				// A player may leave the game with the HUD still unlocked.
				prefs.save_preferences()
			return
	return ..()

/client/Click(object, location, control, params, human_input = TRUE)
	if (human_input)
		agent_human_input()
	var/mob/living/human/H = hud_edit_human()
	if (H)
		var/obj/screen/S = H.hud_layout_target(object)
		// The padlock key ends the editing; it has no lock of its own.
		if (S && !istype(S, /obj/screen/hud_lock))
			H.hud_toggle_lock(S)
			return
	return ..()

/client/MouseWheel(object, delta_x, delta_y, location, control, params)
	agent_human_input()
	var/mob/living/human/H = hud_edit_human()
	if (H)
		var/obj/screen/S = H.hud_layout_target(object)
		if (S)
			if (H.hud_tile_locked(S))
				to_chat(H, SPAN_WARNING("[hud_tile_name(S)] is locked. Click it to unlock it."))
				return
			if (S.hud_layout_key == "storage")
				to_chat(H, SPAN_WARNING("The storage window can't be resized; drag it to move it."))
				return
			if (delta_y)
				H.hud_resize_tile(S, delta_y > 0 ? HUD_LAYOUT_SIZE_STEP : -HUD_LAYOUT_SIZE_STEP)
			return
	return ..()

////////////////////////// verbs //////////////////////////

/// Verb that starts or stops editing the HUD layout, letting you move, resize and lock tiles.
/client/verb/edit_hud_layout()
	set name = "Edit HUD Layout"
	set category = "OOC"
	set desc = "Move, resize and lock your HUD tiles."

	if (!ishuman(mob) || !mob:hud_used)
		to_chat(src, SPAN_WARNING("You need a body with a HUD to edit it."))
		return
	var/mob/living/human/H = mob
	if (hud_edit_mode)
		H.end_hud_edit()
		prefs.save_preferences()
		to_chat(src, SPAN_NOTICE("HUD layout saved."))
		return
	hud_edit_mode = TRUE
	H.hud_edit_tint()
	H.hud_lock_refresh()
	to_chat(src, SPAN_NOTICE("<b>Editing your HUD.</b> Drag a tile to move it. Scroll the mouse wheel over a tile to resize it. Click a tile to lock or unlock it; locked tiles are red and stay put. Action buttons move and resize together as one bar. Open a bag first to drag its storage window. Click the <b>padlock</b> or use <b>Edit HUD Layout</b> again to save and finish."))

/// Verb that sets how large the whole HUD is.
/client/verb/set_hud_scale()
	set name = "HUD Scale"
	set category = "OOC"
	set desc = "Make your whole HUD larger or smaller."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!owner || !preference_choice_current(user, owner))
		return
	var/current = owner.hud_scale
	var/choice = pick_preference_choice(user, "Choose a HUD scale.", "HUD Scale", hud_scale_choices, current, "100%")
	if (!(choice in hud_scale_choices) || !preference_choice_current(user, owner) || owner.hud_scale != current)
		return
	owner.hud_scale = hud_scale_choices[choice]
	owner.save_preferences()
	if (ishuman(user))
		var/mob/living/human/H = user
		H.apply_hud_layout()
	to_chat(src, SPAN_NOTICE("HUD scale set to [choice]."))

/// Verb that sets the size of the hover name text.
/client/verb/set_hover_text_size()
	set name = "Hover Text Size"
	set category = "OOC"
	set desc = "Make the name under your mouse larger or smaller."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!owner || !preference_choice_current(user, owner))
		return
	var/current = owner.hover_text_scale
	var/choice = pick_preference_choice(user, "Choose the size of hover names.", "Hover Text Size", hud_scale_choices, current, "100%")
	if (!(choice in hud_scale_choices) || !preference_choice_current(user, owner) || owner.hover_text_scale != current)
		return
	owner.hover_text_scale = hud_scale_choices[choice]
	owner.save_preferences()
	to_chat(src, SPAN_NOTICE("Hover text size set to [choice]."))

/// Verb that shows or hides the name under the mouse.
/client/verb/toggle_hover_text()
	set name = "Toggle Hover Text"
	set category = "OOC"
	set desc = "Show or hide the name under your mouse."

	prefs.hover_text_enabled = !prefs.hover_text_enabled
	prefs.save_preferences()
	if (!prefs.hover_text_enabled)
		clear_hover_name()
	to_chat(src, SPAN_NOTICE("Hover text [prefs.hover_text_enabled ? "shown" : "hidden"]. Use <b>Toggle Hover Text</b> again to [prefs.hover_text_enabled ? "hide" : "show"] it."))

// mode: 0 hidden, 1 at the pointer, 2 at the bottom of the screen.
/// Sets the hover text mode: 0 hidden, 1 under the mouse, 2 at the bottom of the screen.
/client/proc/set_hover_text_mode(mode)
	if (!prefs)
		return
	prefs.hover_text_enabled = mode ? TRUE : FALSE
	if (mode)
		prefs.hover_text_bottom = mode == 2
	prefs.save_preferences()
	clear_hover_name()

/// Returns the current hover text mode: 0 hidden, 1 under the mouse, 2 at the bottom.
/client/proc/hover_text_mode()
	if (!prefs || !prefs.hover_text_enabled)
		return 0
	return prefs.hover_text_bottom ? 2 : 1

/// Verb that chooses whether names show under the mouse, at the bottom of the screen, or not at all.
/client/verb/set_hover_text_position()
	set name = "Hover Text Position"
	set category = "OOC"
	set desc = "Show names under your mouse or in a line at the bottom of the screen."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!owner || !preference_choice_current(user, owner))
		return
	var/list/choices = list("Under the mouse" = 1, "At the bottom of the screen" = 2, "Hidden" = 0)
	var/current = hover_text_mode()
	var/choice = pick_preference_choice(user, "Where should the name of the thing under your mouse be shown?", "Hover Text Position", choices, current)
	if (!(choice in choices) || !preference_choice_current(user, owner) || hover_text_mode() != current)
		return
	set_hover_text_mode(choices[choice])
	to_chat(src, SPAN_NOTICE("Hover text: [lowertext(choice)]."))

/// Verb that puts HUD tiles back in their default places.
/client/verb/reset_hud_layout()
	set name = "Reset HUD Layout"
	set category = "OOC"
	set desc = "Put HUD tiles back in their default places."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!owner || !preference_choice_current(user, owner))
		return
	var/mob/living/human/H = ishuman(user) ? user : null
	var/preferred_style = owner.UI_style
	var/style = H ? H.defaultHUD : preferred_style
	var/current_scale = owner.hud_scale
	var/layout_snapshot = json_encode(owner.hud_layout)
	var/list/rows = list(
		picker_option("Unlocked tiles", "Keep locked tiles and the current HUD scale.", value = "unlocked"),
		picker_option("All tiles and the HUD scale", "Include locked tiles and return the scale to 100%.", value = "all"))
	var/choice = pick_option(user, "Reset which tiles of the [style] HUD?", "Reset HUD Layout", rows)
	if (!choice || !preference_choice_current(user, owner) || owner.UI_style != preferred_style || (H && H.defaultHUD != style))
		return
	if (json_encode(owner.hud_layout) != layout_snapshot || (choice == "all" && owner.hud_scale != current_scale))
		return
	var/prefix = "[style]~"
	for (var/entry in owner.hud_layout.Copy())
		if (!istext(entry) || findtext(entry, prefix) != 1)
			continue
		var/list/F = splittext(entry, "~")
		if (choice == "unlocked" && F.len == 8 && F[8] == "1")
			continue
		owner.hud_layout -= entry
	if (choice == "all")
		owner.hud_scale = 1
	owner.save_preferences()
	if (H)
		H.apply_hud_layout()
	to_chat(src, SPAN_NOTICE("HUD layout reset."))

#undef HUD_LAYOUT_MIN_SIZE
#undef HUD_LAYOUT_MAX_SIZE
#undef HUD_LAYOUT_SIZE_STEP
