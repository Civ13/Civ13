// ============================================================
// Drawing the weather systems (docs/weather-systems.md)
// ------------------------------------------------------------
// The rain, snow or sand under a moving system is drawn for the players near
// it, as images four tiles on a side that only their clients hold. An image
// is not an object: it is in no turf's contents, it is never saved, and an
// empty stretch of map costs nothing. Each image takes its look from the
// climate under it and its opacity from the storm's strength there, so the
// edge of the rain is a real line on the ground that moves with the storm.
//
// Roofed areas cut the weather away. They draw a mask on their own plane, and
// the weather plane removes whatever the mask covers.
//
// In the 2.5D view each of those planes would be a large hidden picture for
// the client to fill. There the pieces lie on the ground's own plane instead
// (weather_ground.dm).
// ============================================================

#define WEATHER_EDGE_LEVELS 3 // steps of fade at a piece's corner

var/global/list/weather_chunk_images = list() // image key = image

/client/var/tmp/list/weather_chunk_shown // image key = image this client holds
/client/var/tmp/list/weather_chunk_fading // images fading out, dropped next step
/client/var/tmp/weather_chunks_over = FALSE // TRUE while this client holds images on the weather plane

/obj/screen/plane_master/weather_roof_mask
	name = "weather roof mask plane master"
	plane = WEATHER_ROOF_PLANE
	render_target = "*weather_roof"
	blend_mode = BLEND_OVERLAY
	mouse_opacity = 0
	appearance_flags = NO_CLIENT_COLOR | PLANE_MASTER

/obj/screen/plane_master/weather_roof_mask/New()
	..()
	// Roofed areas draw their mask almost clear, so a client without this
	// plane master sees nothing of it. Here it is made solid. A filter does it:
	// the weather plane reads this plane as it is before its own colour is laid on.
	filters += filter(type = "color", color = list(1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,255, 0,0,0,0))

// A roofed area keeps the weather off its tiles. Safe to call again after a
// load has restored the area's saved icon state or location.
/// Gives this area the weather roof mask look when indoors, and restores it otherwise.
/area/proc/weather_roof_mask()
	if (location == AREA_INSIDE)
		icon = 'icons/effects/weather_roof.dmi'
		icon_state = "roof"
		plane = WEATHER_ROOF_PLANE
		alpha = 3
	else if (plane == WEATHER_ROOF_PLANE)
		icon = 'icons/effects/weather.dmi'
		icon_state = ""
		plane = LIGHTING_PLANE
		alpha = 255

// How strongly the cloud shadow and the rain are drawn at a point, 0 to
// WEATHER_EDGE_LEVELS. The corners of the pieces are asked, and a corner is
// shared by the four pieces round it, so the fade runs unbroken from one
// piece to the next.
/// Returns the shadow level for a storm strength, from 0 up to the edge level count.
/proc/weather_shadow_level_from_strength(strength)
	return round(WEATHER_EDGE_LEVELS * min(1, strength / WEATHER_BAND_STEADY), 1)

/// Returns the rain level for a storm strength, or 0 below the light rain band.
/proc/weather_rain_level_from_strength(strength)
	if (strength < WEATHER_BAND_LIGHT)
		return 0
	return min(WEATHER_EDGE_LEVELS, 1 + round((WEATHER_EDGE_LEVELS - 1) * (strength - WEATHER_BAND_LIGHT) / (WEATHER_BAND_STEADY - WEATHER_BAND_LIGHT), 1))

/// Returns the shadow level of the storm at x, y, from 0 up to the edge level count.
/proc/weather_shadow_level(x, y)
	return weather_shadow_level_from_strength(weather_storm_strength(x, y))

/// Returns the rain level of the storm at x, y, or 0 below the light rain band.
/proc/weather_rain_level(x, y)
	return weather_rain_level_from_strength(weather_storm_strength(x, y))

/// Returns the storm strength at shared chunk corner gx, gy, reusing corner_cache within a pass.
/proc/weather_chunk_corner_strength(gx, gy, list/corner_cache, off_x = 0, off_y = 0)
	var/wx = gx * WEATHER_CHUNK + 0.5 - off_x
	var/wy = gy * WEATHER_CHUNK + 0.5 - off_y
	if (corner_cache)
		var/key = "[gx],[gy]"
		var/cached = corner_cache[key]
		if (!isnull(cached))
			return cached
		var/strength = weather_storm_strength(wx, wy)
		corner_cache[key] = strength
		return strength
	return weather_storm_strength(wx, wy)

// The fade of one piece, from the levels at its four corners (south-west,
// south-east, north-west, north-east): a state of weather_edge.dmi such as
// "m0123", "" where it is drawn whole, or null where nothing is drawn.
/// Returns the edge mask state name for the four corner levels. Null when all are clear and empty text when all are full.
/proc/weather_edge_mask(sw, se, nw, ne)
	if (!sw && !se && !nw && !ne)
		return null
	if (sw == WEATHER_EDGE_LEVELS && se == sw && nw == sw && ne == sw)
		return ""
	return "m[sw][se][nw][ne]"

// What to draw over one chunk: list(precipitation look or null, its opacity
// at the middle, cloud shadow opacity, shadow fade, precipitation fade), or
// null for clear sky. The fades are weather_edge_mask() answers. The shadow
// reaches further out than the rain does, so the cloud is seen arriving
// before it breaks.
/// Returns the shadow and rain look of the weather chunk at cx, cy on level z, or null when clear.
/proc/weather_chunk_state(cx, cy, z, list/corner_cache = null)
	var/x = cx * WEATHER_CHUNK + 1
	var/y = cy * WEATHER_CHUNK + 1
	// Prefer the middle or a corner for the chunk's climate before evaluating storm trig.
	// Indoor, underground and unloaded streamed-ground filler chunks return immediately.
	var/area/place
	var/static/list/sample_offsets = weather_chunks_sample_offsets_table()
	for (var/list/at in sample_offsets)
		var/turf/T = locate(min(x + at[1], world.maxx), min(y + at[2], world.maxy), z)
		var/area/here = T ? T.loc : null
		if (istype(here, /area/caribbean) && here.location == AREA_OUTSIDE)
			place = here
			break
	if (!place)
		return null
	var/off_x = 0
	var/off_y = 0
	var/datum/sparse_bubble_atlas/atlas = sparse_atlas_for(z, FALSE)
	if (atlas && atlas.mode == SPARSE_ATLAS_MODE_VIRTUAL)
		var/datum/atlas_bubble/B = atlas.bubble_at_phys_tile(x + 2, y + 2)
		if (!B)
			return null
		off_x = B.off_x
		off_y = B.off_y
	// Tiles are centred on whole numbers, so the piece's edges lie half a tile out.
	var/s_sw = weather_chunk_corner_strength(cx, cy, corner_cache, off_x, off_y)
	var/s_se = weather_chunk_corner_strength(cx + 1, cy, corner_cache, off_x, off_y)
	var/s_nw = weather_chunk_corner_strength(cx, cy + 1, corner_cache, off_x, off_y)
	var/s_ne = weather_chunk_corner_strength(cx + 1, cy + 1, corner_cache, off_x, off_y)
	var/shadow_mask = weather_edge_mask(
		weather_shadow_level_from_strength(s_sw),
		weather_shadow_level_from_strength(s_se),
		weather_shadow_level_from_strength(s_nw),
		weather_shadow_level_from_strength(s_ne))
	if (isnull(shadow_mask))
		return null
	var/rain_mask = weather_edge_mask(
		weather_rain_level_from_strength(s_sw),
		weather_rain_level_from_strength(s_se),
		weather_rain_level_from_strength(s_nw),
		weather_rain_level_from_strength(s_ne))
	var/strength = weather_storm_strength(x + WEATHER_CHUNK / 2 - off_x, y + WEATHER_CHUNK / 2 - off_y)
	var/severe = weather_storm_severe
	var/shadow = round(190 * min(1, strength / WEATHER_BAND_STEADY))
	var/turf/middle = locate(min(x + 2, world.maxx), min(y + 2, world.maxy), z)
	var/list/state = isnull(rain_mask) ? null : weather_precip_adjust(weather_storm_state(place.climate, max(strength, WEATHER_BAND_LIGHT), severe), middle, strength)
	// Zone weather already draws itself on the area.
	if (!state || (place.weather == state[2] && place.weather_intensity >= state[3]))
		return list(null, 0, shadow, shadow_mask, null)
	var/alpha = 255
	if (strength < WEATHER_BAND_STEADY)
		alpha = round(70 + 185 * max(0, strength - WEATHER_BAND_LIGHT) / (WEATHER_BAND_STEADY - WEATHER_BAND_LIGHT))
	return list(weather_precip_draw_look(state), alpha, shadow, shadow_mask, rain_mask)

/// Returns the table of tile offsets sampled within a weather chunk.
/proc/weather_chunks_sample_offsets_table()
	return list(
		list(2, 2), list(0, 0), list(3, 3), list(0, 3), list(3, 0),
		list(1, 0), list(2, 0),
		list(0, 1), list(1, 1), list(2, 1), list(3, 1),
		list(0, 2), list(1, 2), list(3, 2),
		list(1, 3), list(2, 3)
	)

// The cloud shadow slides the way the wind carries the storms.
/// Returns the shadow icon state matching the wind direction.
/proc/weather_shadow_look()
	var/list/wind = weather_wind_vector()
	if (wind[1] > 0)
		return "shadow_e"
	if (wind[1] < 0)
		return "shadow_w"
	return wind[2] > 0 ? "shadow_n" : "shadow_s"

// The cloud is one field two chunks on a side, so the pattern repeats every
// eight tiles: each chunk shows the quarter of it that its place calls for.
/// Returns the icon state for one piece of the shadow at chunk cx, cy.
/proc/weather_shadow_piece(look, cx, cy)
	return "[look]_[cx % 2][cy % 2]"

// One icon for each fade, made the first time it is asked for.
var/global/list/weather_edge_icons = list()

/// Returns the cached edge fade icon for mask, creating it if needed.
/proc/weather_edge_icon(mask)
	var/icon/fade = weather_edge_icons[mask]
	if (!fade)
		fade = icon('icons/effects/weather_edge.dmi', mask)
		weather_edge_icons[mask] = fade
	return fade

// The shared image for one layer of one chunk. A piece on the storm's edge
// is cut by a fade (mask): the mask then carries the strength, and the image
// is drawn at the layer's full opacity under it. The key names the mask, so
// a piece whose fade changes is a new image that fades in while the old one
// fades out.
/// Returns the cached weather chunk image for key, creating or updating it with the given look, alpha, layer and mask.
/proc/weather_chunk_image(key, cx, cy, z, sheet, look, alpha, layer, mask)
	var/image/I = weather_chunk_images[key]
	if (!I)
		I = image(sheet, locate(cx * WEATHER_CHUNK + 1, cy * WEATHER_CHUNK + 1, z), look)
		I.plane = LIGHTING_PLANE
		I.layer = layer
		I.mouse_opacity = 0
		I.alpha = 0
		if (mask)
			I.filters = filter(type = "alpha", icon = weather_edge_icon(mask))
		weather_chunk_images[key] = I
	else if (I.icon_state != look)
		I.icon_state = look
	if (I.alpha != alpha)
		animate(I, alpha = alpha, time = 20)
	return I

var/global/weather_chunks_fading = FALSE // some client still holds a faded image
var/global/list/weather_chunks_known = null // what the last step found out about chunks, for views that move on before the next
var/global/weather_chunks_plane_active = FALSE // TRUE while storm chunk planes are forced active

/// Returns the pieces this client should hold now, key = image, or key = thing where they lie on the ground. The lists are
/// shared by the clients of one pass: known (chunk = its state), live (key = piece) and corner_cache (corner = strength).
/client/proc/weather_chunks_wanted(list/known, list/live, list/corner_cache, shadow_look)
	. = list()
	var/turf/T = get_turf(eye) || get_turf(mob)
	if (!T)
		return
	var/datum/free_view/civ13/V = weather_on_ground() ? free_view : null
	var/list/size = getviewsize(view)
	var/reach_x = round(size[1] / 2) + WEATHER_CHUNK
	var/reach_y = round(size[2] / 2) + WEATHER_CHUNK
	var/cx_low = max(0, round((T.x - reach_x - 1) / WEATHER_CHUNK))
	var/cx_high = min(round((world.maxx - 1) / WEATHER_CHUNK), round((T.x + reach_x - 1) / WEATHER_CHUNK))
	var/cy_low = max(0, round((T.y - reach_y - 1) / WEATHER_CHUNK))
	var/cy_high = min(round((world.maxy - 1) / WEATHER_CHUNK), round((T.y + reach_y - 1) / WEATHER_CHUNK))
	var/off_x = T.x - sparse_atlas_world_x(T)
	var/off_y = T.y - sparse_atlas_world_y(T)
	if (!weather_any_storm_in_box(cx_low * WEATHER_CHUNK + 0.5 - off_x, cy_low * WEATHER_CHUNK + 0.5 - off_y, (cx_high + 1) * WEATHER_CHUNK + 0.5 - off_x, (cy_high + 1) * WEATHER_CHUNK + 0.5 - off_y))
		if (V)
			V.weather_culled_chunks = null
			V.weather_window = null
		return
	var/list/los_hidden = null
	if (V)
		V.weather_culled_chunks = null
		if (!V.weather_anchor_place())
			return
		var/turf/anchor_t = V.weather_anchor ? V.weather_anchor.loc : T
		V.weather_window = V.weather_window_now(anchor_t)
		V.weather_los_rev = V.fv_los_rev()
		var/list/cand_los = V.fv_los_hidden()
		if (length(cand_los))
			los_hidden = cand_los
		var/list/win = V.weather_window
		var/wspare = WEATHER_CHUNK * 0.71 + 2.5
		var/wbearing = win[5]
		var/wex = wspare + win[3]
		var/wey = wspare + win[4]
		if (!isnull(wbearing))
			var/wcb = win.len >= 7 ? abs(win[6]) : abs(cos(wbearing))
			var/wsb = win.len >= 7 ? abs(win[7]) : abs(sin(wbearing))
			var/hw = win[3] + wspare
			var/hu = win[4] + wspare
			wex = wcb * hw + wsb * hu
			wey = wsb * hw + wcb * hu
		cx_low = max(cx_low, round((win[1] - wex - 1) / WEATHER_CHUNK))
		cx_high = min(cx_high, round((win[1] + wex - 1) / WEATHER_CHUNK))
		cy_low = max(cy_low, round((win[2] - wey - 1) / WEATHER_CHUNK))
		cy_high = min(cy_high, round((win[2] + wey - 1) / WEATHER_CHUNK))
	for (var/cx = cx_low, cx <= cx_high, cx++)
		for (var/cy = cy_low, cy <= cy_high, cy++)
			if (V && !V.weather_chunk_seen(cx, cy))
				continue
			var/key = "[cx],[cy],[T.z]"
			var/list/state = known[key]
			if (isnull(state))
				state = weather_chunk_state(cx, cy, T.z, corner_cache)
				known[key] = state || FALSE
			if (!state)
				continue
			if (V)
				V.weather_ground_wanted(., cx, cy, T.z, state, known, live, shadow_look, los_hidden)
				continue
			if (state[1])
				var/rain_key = "[key]:[state[5]]"
				if (!live[rain_key])
					live[rain_key] = weather_chunk_image(rain_key, cx, cy, T.z, 'icons/effects/weather_chunks.dmi', state[1], state[5] ? 255 : state[2], 10, state[5])
				.[rain_key] = live[rain_key]
			var/shadow_key = "s[key]:[state[4]]"
			if (!live[shadow_key])
				live[shadow_key] = weather_chunk_image(shadow_key, cx, cy, T.z, 'icons/effects/weather_storm.dmi', weather_shadow_piece(shadow_look, cx, cy), 190, 9, state[4])
			.[shadow_key] = live[shadow_key]

/// Updates the weather chunk images each client should see this step.
/proc/weather_chunks_step()
	if (!weather_storm_count && !weather_chunk_images.len && !weather_chunks_fading && !weather_ground_pieces)
		if (weather_chunks_plane_active)
			weather_chunks_plane_active = FALSE
			sync_all_weather_planes()
		return
	if (!weather_chunks_plane_active)
		weather_chunks_plane_active = TRUE
		sync_all_weather_planes(TRUE)
	weather_chunks_fading = FALSE
	var/list/live = list() // key = image or thing on the ground, drawn for somebody this step
	var/list/known = list() // chunk key = its state, or FALSE for clear sky
	weather_chunks_known = known
	var/list/corner_cache = list() // "gx,gy" = cached storm strength shared across adjacent chunks
	var/list/wants = list() // client = the images or things it should hold
	var/shadow_look = weather_shadow_look()
	for (var/client/C in clients)
		wants[C] = weather_storm_count ? C.weather_chunks_wanted(known, live, corner_cache, shadow_look) : list()
	for (var/client/C in wants)
		var/list/want = wants[C]
		var/datum/free_view/civ13/V = C.weather_on_ground() ? C.free_view : null
		if (V)
			V.weather_ground_show(want, live)
			want = list() // it holds no images of the flat view, and lets those go that it had
		// Images that were fading out last step have gone clear.
		if (C.weather_chunk_fading)
			C.images -= C.weather_chunk_fading
			C.weather_chunk_fading = null
		var/list/shown = C.weather_chunk_shown
		if (shown)
			for (var/key in shown)
				if (want[key] == shown[key])
					continue
				if (live[key] == shown[key])
					// Still drawn for somebody: it only left this player's view.
					C.images -= shown[key]
				else
					// No longer drawn at all: it fades out below, then goes.
					if (!C.weather_chunk_fading)
						C.weather_chunk_fading = list()
					C.weather_chunk_fading += shown[key]
					weather_chunks_fading = TRUE
		for (var/key in want)
			if (!shown || shown[key] != want[key])
				C.images += want[key]
		C.weather_chunk_shown = want.len ? want : null
		C.weather_chunks_over = want.len || C.weather_chunk_fading
	for (var/key in weather_chunk_images)
		if (!live[key])
			var/image/gone = weather_chunk_images[key]
			animate(gone, alpha = 0, time = 20)
			weather_chunk_images -= key
	weather_ground_step(live)
	weather_lightning_step()
	if (!weather_storm_count && !weather_chunk_images.len && !weather_chunks_fading && !weather_ground_pieces)
		if (weather_chunks_plane_active)
			weather_chunks_plane_active = FALSE
			sync_all_weather_planes()

#undef WEATHER_EDGE_LEVELS
