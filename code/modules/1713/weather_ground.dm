// ============================================================
// The weather on the ground of the 2.5D view (docs/weather-systems.md)
// ------------------------------------------------------------
// The flat view draws the weather on a plane of its own and cuts the roofs out
// of it with another. In the 2.5D view every such plane is a hidden picture of
// some two thousand pixels a side that the client fills for each frame, more
// than the rain in it costs. There the weather lies on the ground's own plane
// instead, over all that is on the ground (GROUND_WEATHER_LAYER) and under the
// black of unseen tiles (GROUND_UNSEEN_LAYER). An area under a roof has no
// weather to draw, and a storm's pieces beside a roof leave its tiles out.
//
// The storm's pieces are things that stand nowhere, shared by all who see
// them. Each client holds one image that shows them (vis_contents). It hangs on
// a thing without a picture that goes with the client from tile to tile: an
// image on a turf would take the clicks meant for what lies under it, and is not
// drawn at all where the turf is out of sight. The pieces keep their places by
// a corner of the map that many tiles share, and the thing is drawn there.
// ============================================================

#define GROUND_SPAN 128 // tiles from one shared corner to the next
#define WINDOW_SPARE 2 // tiles the view may go on before the storm is chosen anew
#define CHUNK_HALF ((WEATHER_CHUNK - 1) * 16) // pixels from the middle of a chunk's south-west tile to its own

var/global/list/weather_ground_pieces = null // lazy: key = the piece somebody sees
var/global/list/weather_ground_gone = null // pieces that fade out until the next step

/// What a client's image of the weather hangs on. It takes no part in anything, like the lighting it is a kind of.
/atom/movable/weather_anchor
	parent_type = /atom/movable/lighting_fullbright
	icon = null
	color = null
	plane = GAME_PLANE
	layer = GROUND_WEATHER_LAYER
	invisibility = 0
	animate_movement = NO_STEPS
	counted = FALSE

/// One layer of one chunk of a storm, shown by the clients' images.
/atom/movable/weather_piece
	icon = 'icons/effects/weather_chunks.dmi'
	plane = GAME_PLANE
	mouse_opacity = FALSE
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	vis_flags = 0

/datum/free_view/civ13
	var/atom/movable/weather_anchor/weather_anchor = null // owned
	var/image/weather_image = null
	var/list/weather_pieces = null // key = piece this client is shown
	var/list/weather_pieces_fading = null
	var/weather_place = null // the corner and the turn that those were made for
	var/list/weather_window = null // what the window showed of the ground when they were last chosen (weather_window_now())
	var/weather_los_rev = -1
	var/list/weather_culled_chunks = null // list of list(cx, cy, z, roofs) skipped because all open tiles were LOS-masked

/datum/free_view/civ13/Destroy()
	weather_ground_drop()
	return ..()

/// Returns TRUE when this client draws the weather on the ground's plane: in the 2.5D view.
/client/proc/weather_on_ground()
	return free_view && view_squash != 1

/// Returns TRUE while this client's player is down in the rock, where no weather falls.
/client/proc/weather_out_of_sight()
	var/mob/living/human/H = mob
	return istype(H) && !!H.rock_weather_hidden

/// Lays the black of unseen tiles where the weather is drawn now, after the 2.5D view was turned on or off.
/client/proc/weather_ground_changed()
	if (los_presenter)
		los_presenter.lay_blacks()
	var/mob/living/human/H = mob
	if (istype(H) && H.loft_wall_blanks)
		H.loft_wall_blanks_clear()
		H.loft_wall_sight_update()
	if (!weather_on_ground() && free_view)
		var/datum/free_view/civ13/V = free_view
		V.weather_ground_drop()

/// Takes the storm away from this view at once.
/datum/free_view/civ13/proc/weather_ground_drop(clear_culled = TRUE)
	if (owner && weather_image)
		owner.images -= weather_image
	weather_image = null
	weather_pieces = null
	weather_pieces_fading = null
	weather_place = null
	if (clear_culled)
		weather_window = null
		weather_culled_chunks = null
	if (weather_anchor)
		qdel(weather_anchor)
		weather_anchor = null

/// Puts the anchor on the tile this view is centred on, where it is always in sight. Returns FALSE where no weather is to be seen.
/datum/free_view/civ13/proc/weather_anchor_place()
	var/turf/T = map_turn_atom_turf(owner.eye)
	if (!T || owner.weather_out_of_sight())
		weather_ground_drop()
		return FALSE
	var/corner_x = round(T.x, GROUND_SPAN)
	var/corner_y = round(T.y, GROUND_SPAN)
	var/place = "[corner_x],[corner_y],[T.z],[quarter]"
	if (weather_place != place)
		if (weather_anchor)
			weather_image.vis_contents.Cut()
		weather_place = place
		weather_pieces = null
		weather_pieces_fading = null
	if (!weather_anchor)
		weather_anchor = new
		weather_image = image(null, weather_anchor)
		owner.images += weather_image
	if (weather_anchor.loc != T)
		weather_anchor.loc = T
		weather_anchor.pixel_x = (corner_x - T.x) * 32
		weather_anchor.pixel_y = (corner_y - T.y) * 32
	return TRUE

/// Returns what the window shows of the ground round tile T: list(east and north of its middle, how many tiles it reaches from
/// there across and up the screen, its bearing, cos(bearing), sin(bearing)). While the view turns the bearing is null, and the window reaches as far any way.
/datum/free_view/civ13/proc/weather_window_now(turf/T)
	var/bearing = bearing_now()
	var/list/pane = map_turn_view_size(fv_shown_view())
	var/across = pane[1] / 2
	var/up = (pane[2] / 2 + (fv_hills_enabled() ? TILT_HILL_MOST / 32 : 0)) / owner.view_squash
	// Upstairs, on a hill or in a vehicle the ground is drawn moved, so another part of it is in the window.
	var/matrix/G = fv_ground_matrix(off_quarter(bearing))
	var/off_across = -G.c / 32
	var/off_up = -G.f / 32 / owner.view_squash
	var/x = T.x + owner.pixel_x / 32
	var/y = T.y + owner.pixel_y / 32
	if (held || turn_time > 0 && world.time < turn_start + turn_time)
		across = sqrt(across * across + up * up) + sqrt(off_across * off_across + off_up * off_up)
		return list(x, y, across, across, null)
	var/cb = cos(bearing)
	var/sb = sin(bearing)
	return list(x + off_across * cb + off_up * sb, y - off_across * sb + off_up * cb, across, up, bearing, cb, sb)

/// Returns TRUE when some of chunk cx, cy may be in the window, also WINDOW_SPARE tiles further on. The client would draw what lies
/// outside it too, and the view reaches far beyond: it is a square that holds the window at any turn.
/datum/free_view/civ13/proc/weather_chunk_seen(cx, cy)
	var/east = cx * WEATHER_CHUNK + (WEATHER_CHUNK + 1) / 2 - weather_window[1]
	var/north = cy * WEATHER_CHUNK + (WEATHER_CHUNK + 1) / 2 - weather_window[2]
	var/spare = WEATHER_CHUNK * 0.71 + WINDOW_SPARE // from the middle of a chunk to its corner, and the steps to come
	var/bearing = weather_window[5]
	if (isnull(bearing))
		return sqrt(east * east + north * north) <= weather_window[3] + spare
	var/cb = weather_window.len >= 7 ? weather_window[6] : cos(bearing)
	var/sb = weather_window.len >= 7 ? weather_window[7] : sin(bearing)
	return abs(east * cb - north * sb) <= weather_window[3] + spare && abs(east * sb + north * cb) <= weather_window[4] + spare

/// Returns TRUE when every non-roofed tile of chunk cx, cy on level z is currently covered by a black LOS turf mask.
/proc/weather_chunk_all_unseen(cx, cy, z, roofs, list/los_hidden)
	if (!length(los_hidden))
		return FALSE
	var/base_x = cx * WEATHER_CHUNK
	var/base_y = cy * WEATHER_CHUNK
	var/bit = 1
	for (var/y in 1 to WEATHER_CHUNK)
		var/ty = base_y + y
		for (var/x in 1 to WEATHER_CHUNK)
			if (!(roofs & bit))
				var/turf/T = locate(base_x + x, ty, z)
				if (T)
					var/image/M = los_hidden[T]
					if (!M || !M.icon)
						return FALSE
			bit <<= 1
	return TRUE

/// Returns TRUE when at least one previously LOS-culled storm chunk now has an unmasked open tile on level z.
/datum/free_view/civ13/proc/weather_culled_revealed(z)
	if (!length(weather_culled_chunks))
		return FALSE
	var/list/los_hidden = fv_los_hidden()
	if (!length(los_hidden))
		return TRUE
	for (var/list/entry as anything in weather_culled_chunks)
		if (entry[3] != z || !weather_chunk_all_unseen(entry[1], entry[2], entry[3], entry[4], los_hidden))
			return TRUE
	return FALSE

/// Keeps the storm in its place as the view moves on, and shows it anew at once where the pieces for another corner, level or turn
/// are needed, or the window has moved on to others.
/datum/free_view/civ13/proc/weather_ground_look()
	if (!weather_storm_count)
		weather_culled_chunks = null
	if ((!weather_pieces && !weather_culled_chunks) || !owner || !owner.weather_on_ground())
		return
	var/turf/eye_t = map_turn_atom_turf(owner.eye)
	if (!eye_t || owner.weather_out_of_sight())
		weather_ground_drop()
		return
	var/los_revealed = FALSE
	if (weather_culled_chunks && fv_los_rev() != weather_los_rev)
		los_revealed = weather_culled_revealed(eye_t.z)
		if (!los_revealed)
			weather_los_rev = fv_los_rev()
	if (!weather_pieces && !los_revealed)
		if (!weather_window)
			return
		var/list/early_now = weather_window_now(eye_t)
		if (early_now[5] == weather_window[5] && max(abs(early_now[1] - weather_window[1]), abs(early_now[2] - weather_window[2])) < WINDOW_SPARE)
			return
	var/place = weather_place
	if (!weather_anchor_place())
		return
	if (weather_pieces && weather_place == place && weather_window && !los_revealed)
		var/list/now = weather_window_now(weather_anchor.loc)
		if (now[5] == weather_window[5] && max(abs(now[1] - weather_window[1]), abs(now[2] - weather_window[2])) < WINDOW_SPARE)
			return
	var/list/had_live = weather_ground_pieces ? weather_ground_pieces.Copy() : list()
	var/list/live = had_live.Copy()
	weather_ground_show(owner.weather_chunks_wanted(weather_chunks_known || list(), live, list(), weather_shadow_look()), live)
	for (var/key in weather_pieces)
		if (!had_live[key])
			var/atom/movable/weather_piece/P = weather_pieces[key]
			animate(P, alpha = P.alpha, time = 0) // not faded in

/// Adds to want the pieces of the chunk at cx, cy, which has the given state (weather_chunk_state()).
/datum/free_view/civ13/proc/weather_ground_wanted(list/want, cx, cy, z, list/state, list/known, list/live, shadow_look, list/los_hidden = null)
	var/roof_key = "r[cx],[cy],[z]"
	var/roofs = known[roof_key]
	if (isnull(roofs))
		roofs = weather_chunk_roofs(cx, cy, z)
		known[roof_key] = roofs
	if (roofs == 0xFFFF)
		return
	if (los_hidden && weather_chunk_all_unseen(cx, cy, z, roofs, los_hidden))
		LAZYADD(weather_culled_chunks, list(list(cx, cy, z, roofs)))
		return
	for (var/shadow in 0 to 1)
		var/look = shadow ? weather_shadow_piece(shadow_look, cx, cy) : state[1]
		if (!look)
			continue
		var/mask = shadow ? state[4] : state[5]
		var/key = "[cx],[cy]:[weather_place]:[look]:[mask]:[roofs]"
		var/atom/movable/weather_piece/P = live[key]
		if (!P)
			P = weather_ground_piece(key, cx, cy, look, shadow, mask, roofs)
			live[key] = P
			var/strength = shadow ? 190 : mask ? 255 : state[2]
			if (P.alpha != strength)
				animate(P, alpha = strength, time = 20)
		want[key] = P

/// Returns the piece for key, making it when nobody has seen it yet. An icon stays upright on a client turned by quarter turns
/// and hangs from the corner of its tile, so a piece is placed by its middle.
/datum/free_view/civ13/proc/weather_ground_piece(key, cx, cy, look, shadow, mask, roofs)
	var/atom/movable/weather_piece/P = weather_ground_pieces ? weather_ground_pieces[key] : null
	if (P)
		return P
	var/turf/T = weather_anchor.loc
	P = new(null)
	// The shadow of the clouds is a picture of the map and turns with it. Rain falls down the screen.
	var/matrix/turned = shadow && quarter ? matrix().Turn(-quarter) : null
	if (roofs)
		P.icon = 'icons/effects/weather_edge.dmi' // as big as the fade laid over it, wherever its tiles are
		P.icon_state = "clear"
	else
		if (shadow)
			P.icon = 'icons/effects/weather_storm.dmi'
		P.icon_state = look
	P.layer = shadow ? GROUND_SHADOW_LAYER : GROUND_WEATHER_LAYER
	P.alpha = 0
	P.pixel_x = (cx * WEATHER_CHUNK + 1 - round(T.x, GROUND_SPAN)) * 32 + CHUNK_HALF
	P.pixel_y = (cy * WEATHER_CHUNK + 1 - round(T.y, GROUND_SPAN)) * 32 + CHUNK_HALF
	P.pixel_w = -CHUNK_HALF
	P.pixel_z = -CHUNK_HALF
	if (roofs)
		var/list/tiles = list()
		var/bit = 1
		for (var/y in 0 to WEATHER_CHUNK - 1)
			for (var/x in 0 to WEATHER_CHUNK - 1)
				if (!(roofs & bit))
					var/image/tile = shadow ? image('icons/effects/weather_storm_tiles.dmi', "[copytext(look, 1, -2)][(cx % 2) * WEATHER_CHUNK + x][(cy % 2) * WEATHER_CHUNK + y]") : image('icons/effects/weather.dmi', look)
					tile.pixel_x = x * 32 - CHUNK_HALF
					tile.pixel_y = y * 32 - CHUNK_HALF
					tile.pixel_w = CHUNK_HALF
					tile.pixel_z = CHUNK_HALF
					if (turned)
						tile.transform = turned
					tiles += tile
				bit <<= 1
		P.overlays = tiles
		if (mask)
			P.appearance_flags |= KEEP_TOGETHER
	else if (turned)
		P.transform = turned
	if (mask)
		// A whole piece of shadow is turned with its fade. The others stay upright on the screen, and so does theirs.
		P.filters = filter(type = "alpha", icon = weather_edge_icon(turned && !roofs ? mask : weather_edge_turned(mask, quarter)))
	LAZYSET(weather_ground_pieces, key, P)
	return P

/// Shows this client the pieces in want instead of those it had. live names those that somebody still sees.
/datum/free_view/civ13/proc/weather_ground_show(list/want, list/live)
	if (!weather_anchor)
		return
	var/list/off = weather_pieces_fading || list() // gone clear since the last step
	var/list/on = list()
	weather_pieces_fading = null
	for (var/key in weather_pieces)
		if (want[key])
			continue
		if (live[key])
			off += weather_pieces[key]
		else
			LAZYADD(weather_pieces_fading, weather_pieces[key])
	for (var/key in want)
		if (!weather_pieces || !weather_pieces[key])
			on += want[key]
	if (off.len)
		weather_image.vis_contents -= off
	if (on.len)
		weather_image.vis_contents += on
	weather_pieces = want.len ? want : null
	if (!weather_pieces && !weather_pieces_fading)
		weather_ground_drop(!length(weather_culled_chunks))

/// Lets the pieces go that nobody is shown any more: they fade out until the next step.
/proc/weather_ground_step(list/live)
	for (var/atom/movable/weather_piece/P in weather_ground_gone)
		qdel(P)
	weather_ground_gone = null
	for (var/key in weather_ground_pieces)
		if (live[key])
			continue
		var/atom/movable/weather_piece/P = weather_ground_pieces[key]
		animate(P, alpha = 0, time = 20)
		LAZYADD(weather_ground_gone, P)
		weather_ground_pieces -= key
	if (!length(weather_ground_pieces) && !weather_ground_gone)
		weather_ground_pieces = null

/// Returns which tiles of chunk cx, cy on level z are under a roof or off the map, one bit each: 1 for the south-west tile, 2 for the one east of it.
/proc/weather_chunk_roofs(cx, cy, z)
	. = 0
	var/bit = 1
	for (var/y in 1 to WEATHER_CHUNK)
		for (var/x in 1 to WEATHER_CHUNK)
			var/turf/T = locate(cx * WEATHER_CHUNK + x, cy * WEATHER_CHUNK + y, z)
			var/area/A = T ? T.loc : null
			if (!A || A.plane == WEATHER_ROOF_PLANE || canopy_masks_ground_weather(T))
				. |= bit
			bit <<= 1

/// Returns the edge fade for mask (weather_edge_mask()) as it lies on a screen whose map is turned by quarter degrees.
/proc/weather_edge_turned(mask, quarter)
	if (!mask || !quarter)
		return mask
	var/sw = copytext(mask, 2, 3)
	var/se = copytext(mask, 3, 4)
	var/nw = copytext(mask, 4, 5)
	var/ne = copytext(mask, 5, 6)
	switch (quarter)
		if (90)
			return "m[nw][sw][ne][se]"
		if (180)
			return "m[ne][nw][se][sw]"
	return "m[se][ne][sw][nw]"

#undef CHUNK_HALF
#undef WINDOW_SPARE
#undef GROUND_SPAN
