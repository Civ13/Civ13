// ============================================================
// The turning sky in orbit (docs/orbit-drift.md)
// ------------------------------------------------------------
// The map stays square on the screen, so somebody aboard a turned craft reads
// its turn from the sky: each player on the orbit world has a backdrop of
// stars, the sun and the edge of the world below, and all three turn
// against the heading of whatever the player is aboard:
//
// - clamped to a module pod with magboots: the pod's heading;
// - on a station's plane: how far the station is off its facing;
// - anywhere else (out in open space): nothing, the sky stands square.
//
// A small compass at the top of the screen shows that heading while aboard,
// and for a pod the way it drifts. The compass is HUD (HUD_PLANE): it never
// turns with anything.
//
// How it is drawn: vacuum turfs are on SPACE_PLANE. A client with a sky holds
// a plane master that keeps that plane as a mask ("orbit_space", still drawn
// and clickable underneath), and a second one on PARALLAX_PLANE that cuts the
// sky to that mask. So the sky covers exactly the vacuum the client is sent, hulls
// and floors cover it, and a client without a sky (the preference off, or a
// screen that was cleared) sees the plain space tile as before.
//
// Cost: nothing is sent per frame. Once a second each client's reference is
// read; only a changed heading, view or day sends a new transform, which the
// client turns to by itself with animate(). Nothing here is saved.
// ============================================================

#define ORBIT_SKY_INTERVAL 10      // Deciseconds between checks, and the length of a turn.
#define ORBIT_SKY_ICON 480         // Pixels each way of the stars and limb sprites.
#define ORBIT_SKY_LIMB_PEAK 78     // Pixels the top of the limb lies under the middle of its sprite.
#define ORBIT_SKY_LIMB_SHARE 0.25  // Share of the view's height the world below takes at its top.
#define ORBIT_SKY_SUN_X 0.24       // Where the sun stands from the middle of a square sky,
#define ORBIT_SKY_SUN_Y 0.27       // as shares of the view's width and height.
#define ORBIT_SKY_DRIFT_MIN 1      // Pixels per second under which no drift is shown.
#define ORBIT_SKY_SPLIT 90         // A turn longer than this many degrees goes by way of its middle.

/client/var/tmp/datum/orbit_sky/orbit_sky = null

/datum/client_preference/orbit_sky
	description = "Turning sky and compass in orbit"
	key = "ORBIT_SKY"
	enabled_description = "Yes"
	disabled_description = "No"

// ---------------------------------------------------------------- screen objects

/obj/screen/orbit_sky
	name = ""
	icon = 'icons/mob/screen/orbit_sky.dmi'
	// A 480 px sprite with its middle on the middle of the view. The seven tiles are written as tiles, not as
	// 224 pixels: the client leaves pixel offsets out when it works out whether a large icon spills past the
	// view, so at "CENTER:-224" it took the sprite to reach 14 tiles east and north of the middle tile and
	// added a border for it (orbit_sky_spill()). Stretched to fit, the whole picture then shrank into a corner.
	screen_loc = "CENTER-7,CENTER-7"
	plane = PARALLAX_PLANE
	layer = 1
	mouse_opacity = 0
	appearance_flags = PIXEL_SCALE

/obj/screen/orbit_sky/stars
	icon_state = "stars"

/obj/screen/orbit_sky/sun
	icon = 'icons/mob/screen/orbit_sky_small.dmi'
	icon_state = "sun"
	screen_loc = "CENTER:-16,CENTER:-16"
	layer = 2
	blend_mode = BLEND_ADD
	alpha = 0

// Over the sun, so the sun is hidden wherever the world below covers it.
/obj/screen/orbit_sky/limb
	icon_state = "limb"
	layer = 3

// Keeps the vacuum turfs as the sky's mask. They stay drawn underneath (the
// target's name has no "*"), and this master keeps its mouse opacity: a plane
// master at 0 takes the mouse off everything on its plane, and a hidden target
// is not on the screen to be clicked, so either would leave open space
// unclickable (building, throwing and shooting out there).
/obj/screen/orbit_sky/space_mask
	icon = null
	screen_loc = "CENTER"
	plane = SPACE_PLANE
	render_target = "orbit_space"
	mouse_opacity = 1
	appearance_flags = PLANE_MASTER | NO_CLIENT_COLOR

// Cuts the sky to where vacuum is drawn.
/obj/screen/orbit_sky/master
	icon = null
	screen_loc = "CENTER"
	appearance_flags = PLANE_MASTER

/obj/screen/orbit_sky/master/New()
	..()
	filters += filter(type = "alpha", render_source = "orbit_space")

/obj/screen/orbit_compass
	name = "heading"
	icon = 'icons/mob/screen/orbit_sky_small.dmi'
	icon_state = "compass"
	screen_loc = "CENTER:-16,NORTH-1:-6" // 64 px, top middle: clear of both HUD columns.
	mouse_opacity = 0
	appearance_flags = PIXEL_SCALE | NO_CLIENT_COLOR

/obj/screen/orbit_compass/drift
	icon_state = "compass_drift"
	layer = 20.1
	alpha = 0

/obj/screen/orbit_compass/needle
	icon_state = "compass_needle"
	layer = 20.2

// ---------------------------------------------------------------- what the sky turns by

/// Returns the heading a drift moves along (degrees clockwise from north), or null when it is at rest.
/proc/orbit_sky_drift_heading(datum/vehicle_offset/drift/D)
	if (!istype(D) || D.speed() < ORBIT_SKY_DRIFT_MIN)
		return null
	return orbit_heading_normal(arctan(D.vel_y, D.vel_x))

/// Returns what M's sky turns by as list("mode", "heading", "drift"), or null when M has no orbit sky. Mode is "pod", "station" or "eva"; drift is a heading or null.
/proc/orbit_sky_reference(mob/M)
	if (!istype(M) || !orbit_world())
		return null
	var/turf/T = get_turf(M)
	if (!T)
		return null
	// PROTOTYPE (orbit_map_turn.dm): a debug test heading stands in for a pod's.
	var/test = orbit_map_turn_test_heading(M)
	if (isnum(test))
		return list("mode" = "pod", "heading" = orbit_heading_normal(test), "drift" = null)
	var/obj/structure/orbit_pod/P = M.buckled
	if (istype(P))
		return list("mode" = "pod", "heading" = orbit_heading_normal(P.orbit_heading), "drift" = orbit_sky_drift_heading(P.orbit_body_drift))
	var/party = orbit_station_party(T.z)
	if (party)
		return list("mode" = "station", "heading" = orbit_heading_normal(orbit_attitude_error(party)), "drift" = null)
	return list("mode" = "eva", "heading" = 0, "drift" = null)

/// Returns how many times the 480 px sky is enlarged to cover view at any turn (a whole number, so its pixels stay square).
/proc/orbit_sky_scale(view)
	var/list/V = getviewsize(view)
	var/w = V[1] * 32
	var/h = V[2] * 32
	return max(1, -round(-sqrt(w * w + h * h) / ORBIT_SKY_ICON))

/// Returns the tiles of border the client adds east and north of view for an icon of w by h pixels at screen_loc loc, as list(east, north). A border makes the map larger than the view, and a map stretched to fit is then drawn smaller and off the middle. The client counts whole tiles and the icon's own size: pixel offsets and transforms are left out (DM reference, "HUD / screen objects", "Outside the map").
/proc/orbit_sky_spill(loc, w, h, view)
	var/list/V = getviewsize(view)
	var/list/size = list(w, h)
	var/list/out = list(0, 0)
	var/list/words = istext(loc) ? splittext(loc, ",") : null
	if (!words || words.len != 2)
		return out
	for (var/i in 1 to 2)
		var/word = trim(words[i])
		var/colon = findtext(word, ":")
		if (colon)
			word = copytext(word, 1, colon)
		var/tile = 1
		var/rest = word
		for (var/anchor in list("WEST", "SOUTH", "EAST", "NORTH", "CENTER"))
			if (findtextEx(word, anchor) != 1)
				continue
			rest = copytext(word, length(anchor) + 1)
			if (anchor == "EAST" || anchor == "NORTH")
				tile = V[i]
			else if (anchor == "CENTER")
				tile = -round(-V[i] / 2)
			word = null
			break
		var/offset = text2num(replacetext(rest, "+", ""))
		if (isnum(offset))
			// A number alone is the tile itself; after a word it counts from that word.
			tile = isnull(word) ? tile + round(offset) : round(offset)
		out[i] = max(0, tile + -round(-size[i] / 32) - 1 - V[i])
	return out

/// Returns the stars' transform: enlarged, and turned against heading.
/proc/orbit_sky_stars_matrix(heading, scale)
	var/matrix/M = matrix()
	M.Scale(scale)
	if (heading)
		M.Turn(-heading)
	return M

/// Returns the limb's transform: enlarged, its top a fixed share of the way up a view view_h pixels high when square, and carried round the middle of the view against heading with the stars.
/proc/orbit_sky_limb_matrix(heading, scale, view_h)
	var/matrix/M = matrix()
	M.Scale(scale)
	M.Translate(0, round(ORBIT_SKY_LIMB_PEAK * scale - (0.5 - ORBIT_SKY_LIMB_SHARE) * view_h, 1))
	if (heading)
		M.Turn(-heading)
	return M

/// Returns the sun's transform: its place in a square sky, carried round the middle of the view against heading.
/proc/orbit_sky_sun_matrix(heading, view_w, view_h)
	var/matrix/M = matrix()
	M.Translate(round(ORBIT_SKY_SUN_X * view_w, 1), round(ORBIT_SKY_SUN_Y * view_h, 1))
	if (heading)
		M.Turn(-heading)
	return M

/// Returns a compass hand's transform, pointing at heading.
/proc/orbit_sky_hand_matrix(heading)
	var/matrix/M = matrix()
	if (heading)
		M.Turn(heading)
	return M

// ---------------------------------------------------------------- one client's sky

/datum/orbit_sky
	var/client/owner = null
	var/obj/screen/orbit_sky/space_mask/space_mask
	var/obj/screen/orbit_sky/master/master
	var/obj/screen/orbit_sky/stars/stars
	var/obj/screen/orbit_sky/sun/sun
	var/obj/screen/orbit_sky/limb/limb
	var/obj/screen/orbit_compass/compass
	var/obj/screen/orbit_compass/drift/drift
	var/obj/screen/orbit_compass/needle/needle
	// What is drawn now; null until the first aim().
	var/mode = null
	var/heading = null
	var/drift_heading = null
	var/sunlit = null
	var/view = null
	var/compass_on = FALSE

/datum/orbit_sky/New(client/C)
	..()
	owner = C
	space_mask = new()
	master = new()
	stars = new()
	sun = new()
	limb = new()
	compass = new()
	drift = new()
	needle = new()

/datum/orbit_sky/Destroy()
	hide()
	owner = null
	for (var/obj/screen/S in sky_parts() + compass_parts())
		qdel(S)
	space_mask = null
	master = null
	stars = null
	sun = null
	limb = null
	compass = null
	drift = null
	needle = null
	return ..()

/// Returns the screen objects of the backdrop.
/datum/orbit_sky/proc/sky_parts()
	return list(space_mask, master, stars, sun, limb)

/// Returns the screen objects of the compass.
/datum/orbit_sky/proc/compass_parts()
	return list(compass, drift, needle)

/// Turns O to matrix M over time deciseconds, by way of mid when the turn is a long one, with extra alpha when given.
/datum/orbit_sky/proc/turn_part(obj/screen/O, matrix/M, matrix/mid, time, new_alpha = null)
	if (isnull(new_alpha))
		new_alpha = O.alpha
	if (time <= 0)
		animate(O, transform = M, alpha = new_alpha, time = 0)
	else if (mid)
		animate(O, transform = mid, alpha = new_alpha, time = time / 2)
		animate(transform = M, time = time / 2)
	else
		animate(O, transform = M, alpha = new_alpha, time = time)

/// Draws the reference ref (orbit_sky_reference()) for a view and a day, turning to it over time deciseconds. Returns TRUE when anything changed.
/datum/orbit_sky/proc/aim(list/ref, new_view, new_sunlit, time = ORBIT_SKY_INTERVAL)
	if (!islist(ref))
		return FALSE
	var/new_mode = ref["mode"]
	var/new_heading = orbit_heading_normal(ref["heading"])
	var/new_drift = ref["drift"]
	new_sunlit = new_sunlit ? TRUE : FALSE
	if (new_mode == mode && new_heading == heading && new_drift == drift_heading && new_sunlit == sunlit && new_view == view)
		return FALSE
	var/first = isnull(heading)
	if (first || new_view != view)
		time = 0 // Nothing to turn from, or the sky is laid out again.
	var/list/V = getviewsize(new_view)
	var/view_w = V[1] * 32
	var/view_h = V[2] * 32
	var/scale = orbit_sky_scale(new_view)
	// A long turn (clamping onto a pod that faces the other way) goes through
	// its middle, so the client never takes it for a flip.
	var/mid_heading = null
	if (!first && time > 0)
		var/d = orbit_heading_delta(heading, new_heading)
		if (abs(d) > ORBIT_SKY_SPLIT)
			mid_heading = heading + d / 2
	if (first || new_heading != heading || new_view != view || new_sunlit != sunlit)
		turn_part(stars, orbit_sky_stars_matrix(new_heading, scale), isnull(mid_heading) ? null : orbit_sky_stars_matrix(mid_heading, scale), time)
		turn_part(sun, orbit_sky_sun_matrix(new_heading, view_w, view_h), isnull(mid_heading) ? null : orbit_sky_sun_matrix(mid_heading, view_w, view_h), time, new_sunlit ? 255 : 0)
		turn_part(needle, orbit_sky_hand_matrix(new_heading), isnull(mid_heading) ? null : orbit_sky_hand_matrix(mid_heading), time)
		// The world below turns with the stars: it is part of the same sky.
		turn_part(limb, orbit_sky_limb_matrix(new_heading, scale, view_h), isnull(mid_heading) ? null : orbit_sky_limb_matrix(mid_heading, scale, view_h), time)
	if (first || new_drift != drift_heading)
		// The arrow fades in already pointing the right way, and keeps its way as it fades out.
		if (isnull(new_drift))
			animate(drift, alpha = 0, time = time)
		else if (isnull(drift_heading))
			drift.transform = orbit_sky_hand_matrix(new_drift)
			animate(drift, alpha = 255, time = time)
		else
			animate(drift, transform = orbit_sky_hand_matrix(new_drift), alpha = 255, time = time)
	mode = new_mode
	heading = new_heading
	drift_heading = new_drift
	sunlit = new_sunlit
	view = new_view
	compass_on = (mode == "pod" || mode == "station")
	return TRUE

/// Puts the sky, and the compass while aboard, on the owner's screen.
/datum/orbit_sky/proc/show()
	if (!owner)
		return
	owner.screen |= sky_parts()
	if (compass_on)
		// The compass is HUD: it goes on at its own place every time, and a view
		// grown past what the player sees moves it in again (hud_laid_out()).
		if (!(compass in owner.screen))
			for (var/obj/screen/S in compass_parts())
				S.screen_loc = initial(S.screen_loc)
			owner.screen |= compass_parts()
			owner.hud_laid_out()
	else
		owner.screen -= compass_parts()

/// Takes everything off the owner's screen.
/datum/orbit_sky/proc/hide()
	if (owner)
		owner.screen -= sky_parts() + compass_parts()

// ---------------------------------------------------------------- upkeep

/// Brings sky up to date for M: makes it when M has an orbit sky and wanted is set, deletes it otherwise. Returns the sky to keep, or null.
/proc/orbit_sky_step(datum/orbit_sky/sky, client/C, mob/M, view, sunlit, wanted = TRUE, time = ORBIT_SKY_INTERVAL)
	var/list/ref = wanted ? orbit_sky_reference(M) : null
	if (!ref)
		if (sky)
			qdel(sky)
		return null
	if (!sky || QDELETED(sky))
		sky = new /datum/orbit_sky(C)
	sky.aim(ref, view, sunlit, time)
	sky.show()
	return sky

/// Brings this client's orbit sky up to date, turning over time deciseconds.
/client/proc/orbit_sky_update(sunlit, time = ORBIT_SKY_INTERVAL)
	// The sky is laid out for the view the player sees: the map turn prototype may hold a larger one (mob_view.dm).
	orbit_sky = orbit_sky_step(orbit_sky, src, mob, shown_view(), sunlit, is_preference_enabled(/datum/client_preference/orbit_sky), time)
	// PROTOTYPE, off unless a debug verb made it: the map turns with the sky (orbit_map_turn.dm).
	orbit_map_turn_update(time)

/// Updates M's sky at once (clamping onto a pod or letting go), without waiting for the next check.
/proc/orbit_sky_refresh(mob/M)
	if (M && M.client && (M.client.orbit_sky || orbit_world()))
		M.client.orbit_sky_update(orbit_sunlit(), ORBIT_SKY_INTERVAL / 2)

/// Updates the orbit sky of every connected client. Does nothing off the orbit world.
/proc/orbit_sky_tick()
	if (!orbit_world())
		return
	var/sunlit = orbit_sunlit()
	for (var/client/C in clients)
		C.orbit_sky_update(sunlit)

/// Startup hook that begins the repeating orbit sky check.
/hook/startup/proc/orbit_sky_start()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_sky_tick)), ORBIT_SKY_INTERVAL, TIMER_LOOP | TIMER_STOPPABLE)
	return TRUE

#undef ORBIT_SKY_INTERVAL
#undef ORBIT_SKY_ICON
#undef ORBIT_SKY_LIMB_PEAK
#undef ORBIT_SKY_LIMB_SHARE
#undef ORBIT_SKY_SUN_X
#undef ORBIT_SKY_SUN_Y
#undef ORBIT_SKY_DRIFT_MIN
#undef ORBIT_SKY_SPLIT
