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
/datum/free_view/civ13/proc/weather_ground_drop()
	if (owner && weather_image)
		owner.images -= weather_image
	weather_image = null
	weather_pieces = null
	weather_pieces_fading = null
	weather_place = null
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

/// Keeps the storm in its place as the view moves on, and shows it anew at once where the pieces for another corner, level or turn are needed.
/datum/free_view/civ13/proc/weather_ground_look()
	if (!weather_pieces || !owner.weather_on_ground())
		return
	var/place = weather_place
	if (!weather_anchor_place() || weather_place == place)
		return
	var/list/live = weather_ground_pieces.Copy()
	weather_ground_show(owner.weather_chunks_wanted(list(), list(), list(), weather_shadow_look()), live)
	for (var/key in weather_pieces)
		if (!live[key])
			var/atom/movable/weather_piece/P = weather_pieces[key]
			animate(P, alpha = P.alpha, time = 0) // not faded in

/// Adds to want the pieces of the chunk at cx, cy, which has the given state (weather_chunk_state()).
/datum/free_view/civ13/proc/weather_ground_wanted(list/want, cx, cy, z, list/state, list/known, list/live, shadow_look)
	var/roof_key = "r[cx],[cy],[z]"
	var/roofs = known[roof_key]
	if (isnull(roofs))
		roofs = weather_chunk_roofs(cx, cy, z)
		known[roof_key] = roofs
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
		weather_ground_drop()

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
			if (!A || A.plane == WEATHER_ROOF_PLANE)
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
#undef GROUND_SPAN
