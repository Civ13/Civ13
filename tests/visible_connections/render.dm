// Headless render of a block of real game atoms for #8940 evidence. Each atom
// is drawn from its own appearance: underlays, base state and overlays, with
// their pixel offsets, so a join drawn onto the next tile shows where it lies.
// Writes only when CIV13_PROBE_RENDER_DIR names a directory; otherwise a no-op.

/proc/vc_render_dir()
	var/dir = world.GetConfig("env", "CIV13_PROBE_RENDER_DIR")
	return length(dir) ? dir : null

/proc/vc_render_icon(X, inherited_color)
	var/f = X:icon
	var/s = X:icon_state ? X:icon_state : "" // a generated icon has one "" state
	if (!f || !(s in icon_states(f)))
		return null
	var/icon/I = null
	if (X:dir && X:dir != SOUTH)
		I = icon(f, s, X:dir, 1)
		if (!I || !length(icon_states(I)))
			I = null
	if (!I)
		I = icon(f, s, SOUTH, 1)
		if (!I || !length(icon_states(I)))
			I = icon(f, s, null, 1)
	var/c = X:color
	if (!c && !(X:appearance_flags & RESET_COLOR))
		c = inherited_color
	if (istext(c))
		I.Blend(c, ICON_MULTIPLY)
	// A see-through atom (a shade, a ghost) is drawn as faint as the client draws it.
	var/a = X:alpha
	if (isnum(a) && a < 255)
		I.Blend(rgb(255, 255, 255, a), ICON_MULTIPLY)
	return I

// Each drawn part: list(layer, appearance, x, y, inherited colour). An overlay
// or underlay with its own layer sorts by it; a floating one stays with its atom.
/proc/vc_render_add(list/parts, X, layer, px, py, c)
	var/entry = list(layer, X, px, py, c)
	var/i = 1
	while (i <= parts.len && parts[i][1] <= layer)
		i++
	parts.Insert(i, null)
	parts[i] = entry

/proc/vc_render_collect(list/parts, atom/A, px, py, order)
	var/c = istext(A.color) ? A.color : null
	var/base = A.layer + order
	var/n = 0
	for (var/U in A.underlays)
		vc_render_add(parts, U, U:layer > 0 ? U:layer : base - 0.00001 * (A.underlays.len - n++), px + A.pixel_x, py + A.pixel_y, c)
	vc_render_add(parts, A, base, px, py, null)
	n = 0
	for (var/O in A.overlays)
		vc_render_add(parts, O, O:layer > 0 ? O:layer : base + 0.00001 * ++n, px + A.pixel_x, py + A.pixel_y, c)

/// Renders the turfs and objects from (x1, y1) to (x2, y2) on z into name.png in the render directory.
/proc/vc_render_block(x1, y1, x2, y2, z, name)
	var/dir = vc_render_dir()
	if (!dir)
		return FALSE
	var/icon/canvas = icon('icons/32x32.dmi', "nothing")
	canvas.Scale((x2 - x1 + 1) * 32, (y2 - y1 + 1) * 32)
	var/list/parts = list()
	var/order = 0
	for (var/turf/T in block(locate(x1, y1, z), locate(x2, y2, z)))
		// Turfs draw under every object.
		vc_render_collect(parts, T, (T.x - x1) * 32, (T.y - y1) * 32, -100)
		for (var/atom/movable/AM in T)
			if (AM.invisibility || !AM.icon)
				continue
			vc_render_collect(parts, AM, (AM.x - x1) * 32, (AM.y - y1) * 32, 0.0000001 * ++order)
	for (var/list/P in parts)
		var/icon/I = vc_render_icon(P[2], P[5])
		if (I)
			canvas.Blend(I, ICON_OVERLAY, P[3] + P[2]:pixel_x + 1, P[4] + P[2]:pixel_y + 1)
	fcopy(canvas, "[dir]/[name].png")
	return TRUE
