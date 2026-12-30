// Daylight on streamed ground (streamed_ground.dm). A lighting overlay and its
// corners take three quarters of a tile's memory, and all they say outdoors is
// that it is day. Here an area draws the daylight on all its tiles at once, on
// the lighting plane, and a tile gets an overlay and corners of its own only
// when a lamp first shines on it (lighting_source.dm, lighting_corner.dm).
// Those lie over the area's light, so nothing changes where they meet.

/datum/streamed_ground
	/// Area -> the image that lights its tiles.
	var/list/daylit = list()
	/// What the images were last drawn for.
	var/daylight_key = null

/// Returns TRUE when this tile has no light but daylight, drawn by its area.
/turf/proc/plain_daylight()
	if (lighting_overlay)
		return FALSE
	if (streamed_ground)
		return !streamed_ground.is_filler(src) && loc:dynamic_lighting
	if (lazy_daylight_instance && lazy_daylight_instance.manages_z(z))
		return civ13_lazy_daylight_area_is_dynamic(loc)
	return FALSE

/// Returns the colour of plain daylight on this tile, as list(red, green, blue) from 0 to 1.
/turf/proc/plain_daylight_colour()
	return daylight_colour(area_window_coeff(loc))

/// Returns the share of daylight that reaches an area.
/proc/area_window_coeff(area/A)
	return (A.location == AREA_OUTSIDE && !istype(A, /area/caribbean/dark)) ? 1 : 0.5

/// Returns the daylight now, cut to coeff, as list(red, green, blue), scaled so that the strongest is at most 1.
/proc/daylight_colour(coeff)
	var/light = daylight_lum(coeff)
	var/list/tint = sun_daylight_tint()
	. = tint ? list(light * tint[1], light * tint[2], light * tint[3]) : list(light, light, light)
	var/most = max(.[1], .[2], .[3])
	if (most > 1)
		for (var/i in 1 to 3)
			.[i] /= most

/// Makes sure area A draws the light on its tiles.
/datum/streamed_ground/proc/light_area(area/A)
	if (daylit[A])
		return
	// Under the tiles' own overlays, layer 13. By far: Dream Seeker draws an area's pictures
	// higher the further from the map's corner they are, by 2 to 3 layers at 19,800 x 16,000.
	// In a plain colour: a colour matrix would have each run of tiles drawn on its own, 195 of them on a street.
	var/image/I = image('icons/effects/effects.dmi', icon_state = "white", layer = 2)
	I.plane = LIGHTING_COMPOSITION_V2 ? LIGHTING_MASK_PLANE : LIGHTING_PLANE
	I.blend_mode = LIGHTING_COMPOSITION_V2 ? BLEND_OVERLAY : BLEND_MULTIPLY
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_APART
	I.mouse_opacity = 0
	daylit[A] = I
	draw_daylight(A)

/// Lights tile T, which a roof or its removal has just put in area A. Returns FALSE when T is not streamed ground.
/datum/streamed_ground/proc/light_new_area(turf/T, area/A)
	if (T.z != z)
		return FALSE
	light_area(A)
	ground_light_rev++
	T.lighting_overlay?.update_overlay()
	return TRUE

/// Returns the light area A draws on its tiles, as list(red, green, blue, alpha) from 0 to 1.
/proc/area_daylight(area/A)
	if (!A.dynamic_lighting)
		return list(1, 1, 1, 1)
	if (daylight_on_client())
		// The plane master adds the daylight by this alpha (lighting_overlay.dm).
		return list(0, 0, 0, area_window_coeff(A))
	return daylight_colour(area_window_coeff(A)) + 1

/// Draws area A's light as it is now.
/datum/streamed_ground/proc/draw_daylight(area/A)
	var/image/I = daylit[A]
	var/list/day = area_daylight(A)
	A.overlays -= I
	I.color = rgb(day[1] * 255, day[2] * 255, day[3] * 255)
	I.alpha = day[4] * 255
	A.overlays += I

/// Redraws every area's light, and every tile's own, when the daylight has changed.
/datum/streamed_ground/proc/follow_daylight()
	var/list/tint = sun_daylight_tint()
	var/key = "[daylight_level()],[daylight_on_client()],[tint ? tint.Join(",") : ""]"
	if (key == daylight_key)
		return
	daylight_key = key
	for (var/area/A as anything in daylit)
		draw_daylight(A)
	// So do the tiles near a lamp, which have a light of their own over their area's.
	if (!daylight_on_client())
		for (var/atom/movable/lighting_overlay/O as anything in lighting_overlay_list)
			var/turf/T = O.loc
			if (isturf(T) && T.z == z)
				O.queue_update()
	// Trees are drawn for each viewer in the light of their tile.
	for (var/datum/root_tree_presenter/P in root_tree_presenters)
		if (!P.retired && P.owner)
			P.owner.los_dirty = TRUE
	if (!lighting_update_overlays.len) // else the lighting process does it once those tiles are drawn
		ground_lights_settled() // free_view/ground_light.dm

/// Gives tile T an overlay and corners of its own, for a lamp to shine on.
/datum/streamed_ground/proc/light_tile(turf/T)
	if (T.lighting_overlay || T.lighting_never || is_filler(T) || !T.loc:dynamic_lighting)
		return
	var/atom/movable/lighting_overlay/O
	if (spare_overlays.len)
		O = spare_overlays[spare_overlays.len]
		spare_overlays.len--
		O.loc = T
		O.invisibility = initial(O.invisibility) // one made before the round began was hidden
		O.color_committed = FALSE
		O.light_lit = FALSE
		O.TOD = time_of_day
		T.window_coeff_dirty = TRUE
		T.lighting_overlay = O
		T.luminosity = FALSE
	else
		O = new(T, TRUE)
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i) || neighbour_corner(T, i) || new /datum/lighting_corner(T, LIGHTING_CORNER_DIAGONAL[i], TRUE)
		C.active = TRUE
		T.set_corner(i, C)
	// It starts as its area draws it and waits its turn with the tiles round it: a lamp reaches a tile's
	// corners one after the other, and drawn half way each tile would show them differently from its neighbours.
	if (daylit[T.loc])
		O.color = list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0) + area_daylight(T.loc)
		O.luminosity = initial(T.luminosity)
		O.last_luminosity = O.luminosity
		O.queue_update()
	else
		O.update_overlay()
	O.lighting_overlay_register()

/// Takes the overlay and corners off T again once no lamp reaches it.
/datum/streamed_ground/proc/unlight_tile(turf/T)
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i)
		if (length(C?.affecting))
			return
	if (length(T.affecting_lights))
		return
	strip_lighting(T)
	T.luminosity = initial(T.luminosity)

/// Lets the lamps on and beside square S shine on its new ground.
/datum/streamed_ground/proc/light_square(datum/ground_square/S)
	if (!created_lighting_corners_and_overlays)
		return
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/x1 = x0 + GROUND_SQUARE - 1
	var/y1 = y0 + GROUND_SQUARE - 1
	var/rx0 = max(1, x0 - 1)
	var/rx1 = min(world.maxx, x1 + 1)
	var/list/lamps = S.lamps
	S.lamps = null
	// Scan only the 1-tile perimeter rim (<= 132 tiles) instead of the full 34x34 block.
	if (y0 > 1)
		for (var/turf/T as anything in block(rx0, y0 - 1, z, rx1, y0 - 1, z))
			if (T.affecting_lights)
				if (!lamps)
					lamps = list()
				lamps |= T.affecting_lights
	if (y1 < world.maxy)
		for (var/turf/T as anything in block(rx0, y1 + 1, z, rx1, y1 + 1, z))
			if (T.affecting_lights)
				if (!lamps)
					lamps = list()
				lamps |= T.affecting_lights
	if (x0 > 1)
		for (var/turf/T as anything in block(x0 - 1, y0, z, x0 - 1, y1, z))
			if (T.affecting_lights)
				if (!lamps)
					lamps = list()
				lamps |= T.affecting_lights
	if (x1 < world.maxx)
		for (var/turf/T as anything in block(x1 + 1, y0, z, x1 + 1, y1, z))
			if (T.affecting_lights)
				if (!lamps)
					lamps = list()
				lamps |= T.affecting_lights
	for (var/datum/light_source/L as anything in lamps)
		L.force_update()

/// Returns the corner another loaded tile already has where T's corner i lies, or null.
/datum/streamed_ground/proc/neighbour_corner(turf/T, i)
	var/diagonal = LIGHTING_CORNER_DIAGONAL[i]
	var/corner_x = T.x + ((diagonal & EAST) ? 0.5 : -0.5)
	var/corner_y = T.y + ((diagonal & NORTH) ? 0.5 : -0.5)
	for (var/j = 1 to 4)
		var/toward = LIGHTING_CORNER_DIAGONAL[j]
		// The tile that has this point as its corner j lies opposite of it.
		var/turf/N = locate(corner_x + ((toward & EAST) ? -0.5 : 0.5), corner_y + ((toward & NORTH) ? -0.5 : 0.5), z)
		if (N && N != T)
			var/datum/lighting_corner/C = N.get_corner(j)
			if (C)
				return C
	return null

/// Takes T out of the light: its overlay, and every lamp's memory of it and of the corners only it still has.
/datum/streamed_ground/proc/strip_lighting(turf/T)
	if (!T.lighting_overlay && !T.affecting_lights && !T.corner_ne && !T.corner_se && !T.corner_sw && !T.corner_nw)
		return
	if (T.lighting_overlay)
		var/atom/movable/lighting_overlay/O = T.lighting_overlay
		O.loc = null
		T.lighting_overlay = null
		// One still queued for an update would be deleted when its turn comes.
		if (spare_overlays.len < scaled_pool_cap(128, 64, GROUND_SPARE_OVERLAYS) && !O.needs_update)
			O.lighting_overlay_unregister()
			spare_overlays += O
		else
			qdel(O)
	for (var/datum/light_source/L as anything in T.affecting_lights)
		L.affecting_turfs -= T
	if (T.affecting_lights)
		T.affecting_lights = null
	for (var/i = 1 to 4)
		var/datum/lighting_corner/C = T.get_corner(i)
		if (!C)
			continue
		T.set_corner(i, null)
		if (C.affecting && !neighbour_corner(T, i))
			for (var/datum/light_source/L as anything in C.affecting)
				L.effect_str -= C
			C.affecting = null
