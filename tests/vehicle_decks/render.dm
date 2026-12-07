// Headless renders of real game atoms for vehicle deck evidence. Builds on
// tests/visible_connections/render.dm and adds what a client would also draw:
// the images a viewer is shown (vehicle and turret roofs, a covered deck's
// roof), and an atom's inverse alpha mask filter (the hatch and water masks),
// applied to the atom and its overlays. Writes only when
// CIV13_PROBE_RENDER_DIR names a directory; otherwise a no-op.

// The inverse of an alpha mask: white where the mask is clear, clear where it is solid.
/proc/vd_render_inverse_mask(icon/mask)
	var/icon/M = icon(mask)
	M.MapColors(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1, 1, 1, 1, 1)
	return M

// The inverse alpha mask filter on A, as an icon to multiply by, or null.
/proc/vd_render_mask_of(atom/A)
	for (var/F in A.filters)
		if (F:type == "alpha" && F:icon && (F:flags & MASK_INVERSE))
			var/icon/M = icon(F:icon)
			if (F:y)
				M.Shift(NORTH, F:y)
			M = vd_render_inverse_mask(M)
			if (.)
				var/icon/both = .
				both.Blend(M, ICON_MULTIPLY)
			else
				. = M

// A person drawn flat from their body and the clothes on it (as tests/body_motion does).
/proc/vd_render_person(mob/living/human/H)
	var/icon/flat = icon(H.stand_icon, null, H.dir, 1)
	for (var/image/I in H.overlays_standing)
		if (!I || !I.icon)
			continue
		var/icon/O = vd_render_state(I.icon, I.icon_state, H.dir)
		if (O)
			flat.Blend(O, ICON_OVERLAY, 1 + I.pixel_x, 1 + I.pixel_y)
		for (var/image/sub in I.overlays)
			var/icon/S = sub.icon ? vd_render_state(sub.icon, sub.icon_state, H.dir) : null
			if (S)
				flat.Blend(S, ICON_OVERLAY)
	return flat

// One frame of a state facing dir, or null when the file has no such state.
/proc/vd_render_state(f, s, dir)
	if (!s)
		s = ""
	if (!(s in icon_states(f)))
		return null
	return icon(f, s, dir, 1)

/proc/vd_render_collect(list/parts, atom/A, px, py, order)
	if (ishuman(A))
		vd_render_add(parts, vd_render_person(A), A.layer + order, px + A.pixel_x, py + A.pixel_y, null, vd_render_mask_of(A))
		return
	var/c = istext(A.color) ? A.color : null
	var/base = A.layer + order
	var/icon/mask = vd_render_mask_of(A)
	var/n = 0
	for (var/U in A.underlays)
		vd_render_add(parts, U, U:layer > 0 ? U:layer : base - 0.00001 * (A.underlays.len - n++), px + A.pixel_x, py + A.pixel_y, c, mask)
	vd_render_add(parts, A, base, px, py, null, mask)
	n = 0
	for (var/O in A.overlays)
		vd_render_add(parts, O, O:layer > 0 ? O:layer : base + 0.00001 * ++n, px + A.pixel_x, py + A.pixel_y, c, mask)

/proc/vd_render_add(list/parts, X, layer, px, py, c, icon/mask)
	var/entry = list(layer, X, px, py, c, mask)
	var/i = 1
	while (i <= parts.len && parts[i][1] <= layer)
		i++
	parts.Insert(i, null)
	parts[i] = entry

/// Renders the block from (x1, y1) to (x2, y2) on z, with the given client images, into name.png.
/proc/vd_render_block(x1, y1, x2, y2, z, name, list/images = null, see_invisible = 25)
	var/dir = vc_render_dir()
	if (!dir)
		return FALSE
	var/icon/canvas = icon('icons/32x32.dmi', "nothing")
	canvas.Scale((x2 - x1 + 1) * 32, (y2 - y1 + 1) * 32)
	var/list/parts = list()
	var/order = 0
	for (var/turf/T in block(locate(x1, y1, z), locate(x2, y2, z)))
		vd_render_collect(parts, T, (T.x - x1) * 32, (T.y - y1) * 32, -100)
		for (var/atom/movable/AM in T)
			if (AM.invisibility > see_invisible || !AM.icon && !length(AM.overlays))
				continue
			vd_render_collect(parts, AM, (AM.x - x1) * 32, (AM.y - y1) * 32, 0.0000001 * ++order)
	for (var/image/I in images)
		var/atom/L = I.loc
		if (!L || L.z != z || L.x < x1 - 4 || L.x > x2 + 4 || L.y < y1 - 4 || L.y > y2 + 4)
			continue
		vd_render_add(parts, I, I.layer, (L.x - x1) * 32 + L.pixel_x, (L.y - y1) * 32 + L.pixel_y, null, null)
		var/n = 0
		for (var/O in I.overlays)
			vd_render_add(parts, O, O:layer > 0 ? O:layer : I.layer + 0.00001 * ++n, (L.x - x1) * 32 + L.pixel_x + I.pixel_x, (L.y - y1) * 32 + L.pixel_y + I.pixel_y, istext(I.color) ? I.color : null, null)
	for (var/list/P in parts)
		var/flat = isicon(P[2])
		var/icon/I = flat ? icon(P[2]) : vc_render_icon(P[2], P[5])
		if (!I)
			continue
		var/icon/mask = P[6]
		if (mask)
			I.Blend(mask, ICON_MULTIPLY)
		canvas.Blend(I, ICON_OVERLAY, P[3] + (flat ? 0 : P[2]:pixel_x) + 1, P[4] + (flat ? 0 : P[2]:pixel_y) + 1)
	fcopy(canvas, "[dir]/[name].png")
	return TRUE
