// Even light on the ground of the 2.5D view.
//
// Light has a plane of its own (LIGHTING_MASK_PLANE), laid over the finished ground. In a turned view the client fills
// a hidden picture of some two thousand pixels a side for it, for each frame, and without a graphics card nothing else
// in the 2.5D view takes as long. By day most tiles in sight are lit alike. So while none is brighter than open ground that
// plane rests, the ground's own planes take the colour of the daylight, and each tile that is darker, such as a floor
// indoors, or that a lamp gives a colour, gets a picture that darkens it (GROUND_LIGHT_LAYER, over all else on the ground).
// Where something is brighter, as round a lamp at night, the light is drawn on its plane as in the flat view. (To darken
// all open ground at night, tile by tile, takes the client as long as that plane.)

#define GROUND_LIGHT_LAYER 100
#define GROUND_LIGHT_BRIGHT -1 // a look: brighter than open ground
#define GROUND_LIGHT_MOST 150 // tiles in sight that a lamp may colour; each is drawn on its own, twice
#define GROUND_LIGHT_WAIT 30 // deciseconds before the plane rests again
#define GROUND_LIGHT_LOOKS 3000 // most looks kept

var/global/ground_light_rev = 0 // goes up whenever some tile's light changes
var/global/list/ground_light_looks = null // lazy: appearance of a lighting overlay = its look, by the daylight of now
var/global/ground_light_looks_for = null // that daylight

/datum/free_view/civ13
	var/ground_light_on = FALSE // the light plane rests
	var/ground_light_for = null // what the pictures were last worked out for
	var/ground_light_wait = 0
	var/ground_light_quarter = 0
	var/list/ground_lit = null // tile = its look
	var/list/ground_lit_images = null // tile = its picture, or a list of two

/obj/screen/plane_master/light_mask/rest(on)
	. = ..()
	if (. && on)
		color = list(0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0, 1,1,1,1) // white, which changes nothing it is laid over

/// Returns the colour of open ground by daylight now, and forgets the looks of tiles that were worked out for another. Returns null
/// while the daylight has changed and some tiles still wait to be drawn by it.
/proc/ground_light_day()
	var/list/day = daylight_colour(1)
	var/key = day.Join(",")
	if (ground_light_looks_for && ground_light_looks_for != key && lighting_update_overlays.len)
		return null
	if (ground_light_looks_for != key || length(ground_light_looks) > GROUND_LIGHT_LOOKS)
		ground_light_looks_for = key
		ground_light_looks = list()
	return day

/// Returns the look of a tile whose light is given corner by corner (a lighting overlay's colour) beside open ground lit by day:
/// 0 the same, 1 to 255 darker all over by that much, GROUND_LIGHT_BRIGHT, or the matrix of its corners.
/proc/ground_light_look_of(list/light, list/day)
	if (!islist(light) || light.len < 16)
		return GROUND_LIGHT_BRIGHT
	var/list/shares = list()
	var/low = 1
	var/high = 0
	for (var/row = 0 to 3)
		for (var/i = 1 to 3)
			var/share = light[row * 4 + i] / max(day[i], 0.004)
			if (share > 1.02)
				return GROUND_LIGHT_BRIGHT
			share = min(share, 1)
			low = min(low, share)
			high = max(high, share)
			shares += share
		shares += 0
	if (high - low < 0.01)
		return round(255 * (1 - low), 1)
	return shares + list(0, 0, 0, 1)

/// Returns the look of a tile without a lighting overlay.
/proc/ground_light_bare_look(turf/T, list/day)
	var/list/light = list(0, 0, 0)
	if (T.plain_daylight())
		light = T.plain_daylight_colour()
	else if (T.needs_fullbright_coverage())
		light = list(1, 1, 1)
	else if (streamed_ground && streamed_ground.is_filler(T))
		return 0
	var/list/row = light + 0
	return ground_light_look_of(row + row + row + row, day)

/// Returns TRUE while this view may draw the light without its plane: nothing else that lies under that plane is in use.
/datum/free_view/civ13/proc/ground_light_fits()
	if (!owner.weather_on_ground() || daylight_on_client() || owner.mob.see_invisible >= INVISIBILITY_LEVEL_TWO)
		return FALSE
	return !free_view_roof_plane_count && !free_view_underfloor_count && !weather_plane_needed(owner) && !owner.orbit_sky && !orbit_world()

/// Draws the light on the ground for what is in sight now, or has its plane draw it.
/datum/free_view/civ13/proc/ground_light_look()
	var/obj/screen/plane_master/light_mask/L = owner?.mob?.hud_used?.plane_masters["[LIGHTING_MASK_PLANE]"]
	var/turf/middle = owner ? map_turn_atom_turf(owner.eye) : null
	if (!L || !middle)
		return
	if (!ground_light_fits())
		ground_light_off(L)
		return
	if (!ground_light_on && world.time < ground_light_wait)
		return
	var/list/day = ground_light_day()
	if (!day)
		return // the lighting process calls again (ground_lights_settled())
	var/key = "[middle.x],[middle.y],[middle.z],[owner.view],[quarter],[ground_light_rev],[ground_light_looks_for],[owner.los_presenter?.last_refresh]"
	if (ground_light_for == key)
		return
	ground_light_for = key
	var/list/next = ground_light_wanted(middle, day)
	if (!next)
		ground_light_off(L)
		return
	ground_light_lay(next)
	if (!ground_light_on)
		ground_light_on = TRUE
		L.rest(TRUE)
		owner.map_turn_forget_plane(L)
		sync_plane_masters()
	ground_light_tint(day)

/// Returns tile = look for every tile in sight round middle that is not lit like open ground, or null where one is brighter
/// or lamps colour too many.
/datum/free_view/civ13/proc/ground_light_wanted(turf/middle, list/day)
	. = list()
	var/list/looks = ground_light_looks
	var/list/hidden = fv_los_hidden()
	var/list/areas = list()
	var/coloured = 0
	var/list/size = map_turn_view_size(owner.view)
	var/half_x = round(size[1] / 2)
	var/half_y = round(size[2] / 2)
	var/list/pane = map_turn_view_size(fv_shown_view())
	var/corner = sqrt(pane[1] ** 2 + (pane[2] / owner.view_squash) ** 2) / 2 + 3 // no tile further off is ever in the window
	for (var/y = max(1, middle.y - half_y) to min(world.maxy, middle.y + half_y))
		var/row = min(half_x, round(sqrt(max(0, corner ** 2 - (y - middle.y) ** 2))))
		for (var/turf/T as anything in block(max(1, middle.x - row), y, middle.z, min(world.maxx, middle.x + row), y, middle.z))
			var/atom/movable/lighting_overlay/O = T.lighting_overlay
			var/look
			if (O)
				look = looks[O.appearance]
				if (isnull(look))
					look = ground_light_look_of(O.color, day)
					looks[O.appearance] = look
			else
				look = areas[T.loc]
				if (isnull(look))
					look = ground_light_bare_look(T, day)
					areas[T.loc] = look
			if (!look || (hidden && hidden[T]))
				continue
			if (look == GROUND_LIGHT_BRIGHT || (islist(look) && ++coloured > GROUND_LIGHT_MOST))
				return null
			.[T] = look

/// Shows this client the pictures for next (tile = look) instead of those it has.
/datum/free_view/civ13/proc/ground_light_lay(list/next)
	var/list/gone = list()
	var/list/fresh = list()
	var/list/images = list()
	var/turned = quarter != ground_light_quarter
	for (var/turf/T as anything in ground_lit)
		if (next[T] == ground_lit[T] && !(turned && islist(next[T])))
			images[T] = ground_lit_images[T]
		else
			gone += ground_lit_images[T]
	for (var/turf/T as anything in next)
		if (images[T])
			continue
		var/look = next[T]
		var/made
		if (islist(look))
			made = list(ground_light_image(T, look, FLOOR_PLANE), ground_light_image(T, look, GAME_PLANE))
		else
			made = ground_light_image(T, look, GAME_PLANE)
		images[T] = made
		fresh += made
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh
	ground_lit = next
	ground_lit_images = images
	ground_light_quarter = quarter

/// Returns the picture that darkens what plane has on tile T.
/datum/free_view/civ13/proc/ground_light_image(turf/T, look, plane)
	var/image/I
	if (islist(look))
		I = image('icons/effects/lighting_corners.dmi', T, "", GROUND_LIGHT_LAYER)
		I.dir = T.lighting_overlay.dir
		I.color = look
		I.blend_mode = BLEND_MULTIPLY
		if (quarter)
			I.transform = turn(matrix(), -quarter)
	else
		// Black that lets the ground through darkens both planes at once, as this one lies over the floor's.
		I = image('icons/turf/areas.dmi', T, "black", GROUND_LIGHT_LAYER)
		I.alpha = look
	I.plane = plane
	I.mouse_opacity = 0
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	return I

/// Gives the ground's planes the colour of daylight, or their own again.
/datum/free_view/civ13/proc/ground_light_tint(list/day = null)
	var/colour = day ? rgb(day[1] * 255, day[2] * 255, day[3] * 255) : null
	if (colour == "#ffffff")
		colour = null
	for (var/atom/movable/P in planes)
		if ((P.plane == FLOOR_PLANE || P.plane == GAME_PLANE) && P.color != colour)
			P.color = colour

/// Has the light drawn on its plane again.
/datum/free_view/civ13/proc/ground_light_off(obj/screen/plane_master/light_mask/L)
	if (!ground_light_on)
		ground_light_for = null
		return
	ground_light_wait = world.time + GROUND_LIGHT_WAIT
	ground_light_drop(owner, L)
	owner.map_turn_forget_plane(L)
	sync_plane_masters()

/// Takes the pictures away from client C and wakes the light plane L.
/datum/free_view/civ13/proc/ground_light_drop(client/C, obj/screen/plane_master/light_mask/L)
	ground_light_on = FALSE
	ground_light_for = null
	ground_light_tint()
	if (C)
		for (var/turf/T as anything in ground_lit_images)
			C.images -= ground_lit_images[T]
	ground_lit = null
	ground_lit_images = null
	if (L && L.rest(FALSE))
		L.last_lighting_bypass = null
		L.backdrop(C?.mob)

/// Draws the light on the ground anew for everyone who sees it so, once changed lights have settled.
/proc/ground_lights_settled()
	for (var/client/C in clients)
		var/datum/free_view/civ13/V = C.free_view
		if (istype(V) && C.view_squash != 1)
			V.ground_light_look()

#undef GROUND_LIGHT_LAYER
#undef GROUND_LIGHT_BRIGHT
#undef GROUND_LIGHT_MOST
#undef GROUND_LIGHT_WAIT
#undef GROUND_LIGHT_LOOKS
