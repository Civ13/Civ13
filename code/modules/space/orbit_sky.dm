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
// Past the edge of a plane there are no turfs, and near an edge (or with the
// map turned, anywhere an edge came into the picture) that part of the pane
// was black (seen in Dream Seeker, 2026-12-07). Two things made it so, and
// each alone is enough:
//
// - no vacuum is drawn there, so the sky's mask is empty;
// - no lighting overlay is drawn there either, and the light-only plane
//   (LIGHTING_MASK_PLANE, plane_master.dm) makes every pixel nothing covers
//   opaque black and multiplies the picture by it. That is what keeps unseen
//   turfs black, and it is also what blacked the sky out past the edge
//   whatever the mask held: the first try carried only the vacuum outward
//   and the pane stayed black.
//
// So a client with a sky holds images on the edge turfs near its eye
// (orbit_sky_edge_images_near(), none out in open space) that carry the
// vacuum's black outward on SPACE_PLANE for the mask, and the sky's vacuum
// light (/obj/screen/orbit_sky/vacuum_light), cut to that mask, gives the
// vacuum and the part past an edge their light on the light-only plane. The
// images turn with the map where the map turns and move with their turf in
// the same frame. They are client images: nothing is put on the map and
// nothing is saved.
//
// The world below is the limb's sprite with its body carried on under it: the
// limb sprite ends 162 px under the limb's top, which a wide view turned to its
// diagonal passes (35x25 by a few pixels). The "body" state is the same
// ground drawn on for another 480 px, a screen object of its own whose
// transform is the limb's after a step of one sprite down, turned at the same
// moment and for the same time, so no turn parts them.
//
// A few far-off asteroids drift across the sky, each turning at its own speed
// (orbit_sky_rocks.dm). They turn against the heading with the stars.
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
#define ORBIT_SKY_EDGE_REACH 40    // Tiles the vacuum is carried past the edge of a plane: more than half of any view.
#define ORBIT_SKY_EDGE_NEAR 40     // Tiles from the eye within which edge turfs are given: past half the diagonal of the widest grown view.
#define ORBIT_SKY_EDGE_STEP 8      // Tiles the eye moves before the edge images it is given are worked out again.

/client/var/tmp/datum/orbit_sky/orbit_sky = null
var/global/orbit_sky_timer = null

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

// The world's body goes on under the limb's sprite. It is a screen object of its own, given the limb's
// transform with a step of one sprite down before it (orbit_sky_body_matrix()): an underlay's pixel_y is
// not scaled or turned with its owner's transform, so an underlay body stayed one unscaled sprite under
// the middle and showed as a square of the world out in the stars once the sky turned (Dream Seeker, 2026-12-07).
/obj/screen/orbit_sky/body
	icon_state = "body"
	layer = 2.9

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

// Open vacuum has no lighting overlay (lighting_never, orbit_world.dm), and the
// light-only plane draws every pixel nothing covers as opaque black. This lays
// the cell a lighting overlay draws over open ground no lamp reaches across the
// whole view, cut to where vacuum is drawn, so the sky shows through. Hulls and
// floors keep their own lighting overlays, which are drawn over it.
/obj/screen/orbit_sky/vacuum_light
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	screen_loc = "SOUTHWEST to NORTHEAST"
	plane = LIGHTING_MASK_PLANE
	layer = 12.9 // Under the lighting overlays (13).
	blend_mode = BLEND_OVERLAY
	mouse_opacity = 0
	appearance_flags = RESET_COLOR | RESET_ALPHA
	invisibility = 101 // Hidden until relight() finds a light to give it.
	var/lit = null // The light it was last given, as text.

/obj/screen/orbit_sky/vacuum_light/New()
	..()
	filters += filter(type = "alpha", render_source = "orbit_space")
	relight()

/// Gives it the daylight of now. Returns TRUE when that changed it.
/obj/screen/orbit_sky/vacuum_light/proc/relight()
	var/list/light = orbit_sky_edge_light()
	if (!light)
		if (isnull(lit))
			return FALSE
		lit = null
		invisibility = 101
		return TRUE
	var/now = jointext(light, ",")
	if (now == lit)
		return FALSE
	lit = now
	invisibility = 0
	color = light
	return TRUE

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
	var/party = orbit_station_party(T)
	if (party)
		return list("mode" = "station", "heading" = orbit_heading_normal(orbit_attitude_error(party)), "drift" = null)
	return list("mode" = "eva", "heading" = 0, "drift" = null)

/// Returns how many times the 480 px sky is enlarged to cover view at any turn (a whole number, so its pixels stay square).
/proc/orbit_sky_scale(view)
	var/list/V = getviewsize(view)
	var/w = V[1] * 32
	var/h = V[2] * 32
	return max(1, -round(-sqrt(w * w + h * h) / ORBIT_SKY_ICON))

/// Returns TRUE when the sky laid out for view and turned against heading covers the point (px, py) pixels from the middle of the view: the stars reach it, and it is not beside the world below or under the end of its body (with body unset, the end of the limb's own sprite).
/proc/orbit_sky_covers(view, heading, px, py, body = TRUE)
	var/list/V = getviewsize(view)
	var/scale = orbit_sky_scale(view)
	var/half = ORBIT_SKY_ICON / 2
	var/matrix/S = orbit_sky_stars_matrix(heading, scale)
	S.Invert()
	if (abs(px * S.a + py * S.b + S.c) > half || abs(px * S.d + py * S.e + S.f) > half)
		return FALSE
	var/matrix/L = orbit_sky_limb_matrix(heading, scale, V[2] * 32)
	L.Invert()
	// Over the limb's sprite is open sky, which the stars have.
	return abs(px * L.a + py * L.b + L.c) <= half && px * L.d + py * L.e + L.f >= -half - (body ? ORBIT_SKY_ICON : 0)

/// Returns how many points along the edges of view the sky leaves bare at heading: its corners and eight points along each side.
/proc/orbit_sky_bare(view, heading, body = TRUE)
	var/list/V = getviewsize(view)
	var/w = V[1] * 16
	var/h = V[2] * 16
	. = 0
	for (var/i in -4 to 4)
		for (var/list/point in list(list(w * i / 4, h), list(w * i / 4, -h), list(w, h * i / 4), list(-w, h * i / 4)))
			if (!orbit_sky_covers(view, heading, point[1], point[2], body))
				.++

/// Returns the transform of the black that carries vacuum outward from an edge turf: a tile wide and ORBIT_SKY_EDGE_REACH tiles out on the side (dx, dy), or a square that far each way for a corner.
/proc/orbit_sky_edge_matrix(dx, dy)
	var/w = dx ? ORBIT_SKY_EDGE_REACH : 1
	var/h = dy ? ORBIT_SKY_EDGE_REACH : 1
	return matrix(w, 0, dx * (16 + 16 * w), 0, h, dy * (16 + 16 * h))

/// Returns the sides turf T has the edge of its plane on, as a list of list(dx, dy): one for an edge turf, three for a corner (both sides and the corner between them), none inside.
/proc/orbit_sky_edge_sides(turf/T)
	var/list/out = list()
	if (!T)
		return out
	var/dx = T.x >= world.maxx ? 1 : (T.x <= 1 ? -1 : 0)
	var/dy = T.y >= world.maxy ? 1 : (T.y <= 1 ? -1 : 0)
	if (dx)
		out += list(list(dx, 0))
	if (dy)
		out += list(list(0, dy))
	if (dx && dy)
		out += list(list(dx, dy))
	return out

// "[z]:[world.maxx]x[world.maxy]" -> the images of that plane's edges, by edge turf. Made when a client first comes near an edge there.
var/global/list/orbit_sky_edges = null

/// Returns the cell the light-only plane holds over open vacuum (vacuum_light), as a colour matrix that turns whatever covers a pixel into it: no light of its own, the daylight where the client does not add it itself (the plane master does where it does, plane_master.dm), and full alpha. Null where lighting has no light-only plane.
/proc/orbit_sky_edge_light()
	#if LIGHTING_COMPOSITION_V2
	var/lum = daylight_on_client() ? 0 : daylight_lum()
	var/list/tint = sun_daylight_tint()
	var/r = tint ? lum * tint[1] : lum
	var/g = tint ? lum * tint[2] : lum
	var/b = tint ? lum * tint[3] : lum
	var/most = max(r, g, b)
	if (most > 1)
		r /= most
		g /= most
		b /= most
	return list(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, r, g, b, 1)
	#else
	return null
	#endif

/// Returns one image that carries an edge turf's vacuum outward on the side (dx, dy): black on SPACE_PLANE, so the sky's mask goes on past the edge. The mouse passes through it.
/proc/orbit_sky_edge_image(turf/T, dx, dy)
	var/image/I = image('icons/effects/effects.dmi', T, "white")
	I.plane = SPACE_PLANE
	I.color = "#000000"
	I.mouse_opacity = 0
	I.appearance_flags = RESET_COLOR | RESET_ALPHA
	I.transform = orbit_sky_edge_matrix(dx, dy)
	return I

/// Returns plane z's edge turfs, each with the images that carry it outward (orbit_sky_edge_image()), made once a plane.
/proc/orbit_sky_edge_table(z)
	if (!isnum(z) || z < 1 || z > world.maxz)
		return null
	if (!orbit_sky_edges)
		orbit_sky_edges = list()
	var/key = "[z]:[world.maxx]x[world.maxy]"
	var/list/table = orbit_sky_edges[key]
	if (table)
		return table
	table = list()
	var/list/turfs = block(locate(1, 1, z), locate(world.maxx, 1, z)) | block(locate(1, world.maxy, z), locate(world.maxx, world.maxy, z)) | block(locate(1, 1, z), locate(1, world.maxy, z)) | block(locate(world.maxx, 1, z), locate(world.maxx, world.maxy, z))
	for (var/turf/T in turfs)
		var/list/mine = list()
		for (var/list/side in orbit_sky_edge_sides(T))
			mine += orbit_sky_edge_image(T, side[1], side[2])
		table[T] = mine
	orbit_sky_edges[key] = table
	return table

/// Returns every image that carries plane z past its edges.
/proc/orbit_sky_edge_images(z)
	var/list/table = orbit_sky_edge_table(z)
	if (!table)
		return null
	var/list/out = list()
	for (var/turf/T in table)
		out += table[T]
	return out

/// Returns the images of the edge turfs within reach tiles of turf at, each way: all a view centred there can show past the edge. Empty out in open space, which is nearly everywhere on a 2000-tile plane.
/proc/orbit_sky_edge_images_near(turf/at, reach = ORBIT_SKY_EDGE_NEAR)
	var/list/out = list()
	if (!at)
		return out
	var/x1 = max(1, at.x - reach)
	var/x2 = min(world.maxx, at.x + reach)
	var/y1 = max(1, at.y - reach)
	var/y2 = min(world.maxy, at.y + reach)
	if (x1 > 1 && y1 > 1 && x2 < world.maxx && y2 < world.maxy)
		return out
	var/list/table = orbit_sky_edge_table(at.z)
	if (!table)
		return out
	var/list/turfs = list()
	if (y1 == 1)
		turfs |= block(locate(x1, 1, at.z), locate(x2, 1, at.z))
	if (y2 == world.maxy)
		turfs |= block(locate(x1, world.maxy, at.z), locate(x2, world.maxy, at.z))
	if (x1 == 1)
		turfs |= block(locate(1, y1, at.z), locate(1, y2, at.z))
	if (x2 == world.maxx)
		turfs |= block(locate(world.maxx, y1, at.z), locate(world.maxx, y2, at.z))
	for (var/turf/T in turfs)
		out += table[T]
	return out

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

/// Returns the transform of the world's body: the limb's, after a step of one sprite down, so it is scaled, placed and turned as the part of the limb's sprite below its end.
/proc/orbit_sky_body_matrix(heading, scale, view_h)
	var/matrix/M = matrix()
	M.Translate(0, -ORBIT_SKY_ICON)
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
	var/obj/screen/orbit_sky/space_mask/space_mask // owned
	var/obj/screen/orbit_sky/master/master // owned
	var/obj/screen/orbit_sky/vacuum_light/vacuum_light // owned
	var/obj/screen/orbit_sky/stars/stars // owned
	var/obj/screen/orbit_sky/sun/sun // owned
	var/obj/screen/orbit_sky/limb/limb // owned
	var/obj/screen/orbit_sky/body/body // owned
	// Far-off asteroids drifting across the sky (orbit_sky_rocks.dm).
	var/obj/screen/orbit_sky/rocks/rocks // owned
	var/obj/screen/orbit_compass/compass // owned
	var/obj/screen/orbit_compass/drift/drift // owned
	var/obj/screen/orbit_compass/needle/needle // owned
	// What is drawn now; null until the first aim().
	var/mode = null
	var/heading = null
	var/drift_heading = null
	var/sunlit = null
	var/view = null
	var/compass_on = FALSE
	// The images that carry vacuum past the edges near the owner's eye (orbit_sky_edge_images_near()), and where the eye was.
	var/list/edges = null
	var/edges_key = null

/datum/orbit_sky/New(client/C)
	..()
	owner = C
	space_mask = new()
	master = new()
	vacuum_light = new()
	stars = new()
	sun = new()
	limb = new()
	body = new()
	rocks = new()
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
	vacuum_light = null
	stars = null
	sun = null
	limb = null
	body = null
	rocks = null
	compass = null
	drift = null
	needle = null
	return ..()

/// Returns the screen objects of the backdrop.
/datum/orbit_sky/proc/sky_parts()
	return list(space_mask, master, vacuum_light, stars, sun, body, limb, rocks)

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
	// The vacuum's daylight follows the day like the lighting overlays beside it.
	var/relit = vacuum_light ? vacuum_light.relight() : FALSE
	if (new_mode == mode && new_heading == heading && new_drift == drift_heading && new_sunlit == sunlit && new_view == view)
		return relit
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
		turn_part(body, orbit_sky_body_matrix(new_heading, scale, view_h), isnull(mid_heading) ? null : orbit_sky_body_matrix(mid_heading, scale, view_h), time)
		turn_part(rocks, orbit_sky_rocks_matrix(new_heading), isnull(mid_heading) ? null : orbit_sky_rocks_matrix(mid_heading), time)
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
	show_edges()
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

/// Gives the owner the images that carry the vacuum past the edges near their eye (none out in open space), worked out again when the eye has moved ORBIT_SKY_EDGE_STEP tiles.
/datum/orbit_sky/proc/show_edges()
	if (!owner)
		return
	var/turf/at = get_turf(owner.eye)
	var/key = at ? "[at.z]:[round(at.x / ORBIT_SKY_EDGE_STEP)]:[round(at.y / ORBIT_SKY_EDGE_STEP)]" : null
	if (key != edges_key)
		var/list/want = at ? orbit_sky_edge_images_near(at, ORBIT_SKY_EDGE_NEAR) : null
		if (edges)
			owner.images -= edges
		edges = length(want) ? want : null
		edges_key = key
		if (edges)
			owner.images += edges
	else if (edges && edges.len && !(edges[1] in owner.images))
		// Something emptied the client's images.
		owner.images += edges

/// Takes everything off the owner's screen.
/datum/orbit_sky/proc/hide()
	if (owner)
		owner.screen -= sky_parts() + compass_parts()
		if (edges)
			owner.images -= edges
	edges = null
	edges_key = null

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
	// Rocks that have crossed the sky set off again (orbit_sky_rocks.dm).
	var/list/V = getviewsize(view)
	sky.rocks.drift_on(V[1] * 32, V[2] * 32)
	return sky

/// Brings this client's orbit sky up to date, turning over time deciseconds.
/client/proc/orbit_sky_update(sunlit, time = ORBIT_SKY_INTERVAL)
	// PROTOTYPE: a map turn that is gone leaves no grown view or fixed zoom behind (orbit_map_turn.dm).
	orbit_map_turn_tidy()
	// The sky is laid out for the view the player sees: the map turn prototype may hold a larger one (mob_view.dm),
	// and then the pane may show more than that view when it is wider than the view stretched to fit.
	var/sky_view = (orbit_map_turn && !QDELETED(orbit_map_turn)) ? orbit_map_turn.seen_view() : null
	orbit_sky = orbit_sky_step(orbit_sky, src, mob, sky_view ? sky_view : shown_view(), sunlit, is_preference_enabled(/datum/client_preference/orbit_sky), time)
	// PROTOTYPE, off unless a debug verb made it: the map turns with the sky (orbit_map_turn.dm).
	orbit_map_turn_update(time)

/// Starts the orbit sky repeating timer on demand when running on an orbit world.
/proc/orbit_sky_ensure_timer()
	if (orbit_sky_timer)
		return
	orbit_sky_timer = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_sky_tick)), ORBIT_SKY_INTERVAL, TIMER_LOOP | TIMER_STOPPABLE)

/// Updates M's sky at once (clamping onto a pod or letting go), without waiting for the next check.
/proc/orbit_sky_refresh(mob/M)
	if (orbit_world())
		orbit_sky_ensure_timer()
	if (M && M.client && (M.client.orbit_sky || orbit_world()))
		M.client.orbit_sky_update(orbit_sunlit(), ORBIT_SKY_INTERVAL / 2)

/// Updates the orbit sky of every connected client. Retires its timer once a non-orbit map is active.
/proc/orbit_sky_tick()
	if (!orbit_world())
		if (map && orbit_sky_timer)
			deltimer(orbit_sky_timer)
			orbit_sky_timer = null
		return
	var/sunlit = orbit_sunlit()
	for (var/client/C in clients)
		C.orbit_sky_update(sunlit)

/// Startup hook that begins the repeating orbit sky check unless a non-orbit map is already loaded.
/hook/startup/proc/orbit_sky_start()
	if (!map || orbit_world())
		orbit_sky_ensure_timer()
	return TRUE

#undef ORBIT_SKY_INTERVAL
#undef ORBIT_SKY_ICON
#undef ORBIT_SKY_LIMB_PEAK
#undef ORBIT_SKY_LIMB_SHARE
#undef ORBIT_SKY_SUN_X
#undef ORBIT_SKY_SUN_Y
#undef ORBIT_SKY_DRIFT_MIN
#undef ORBIT_SKY_SPLIT
#undef ORBIT_SKY_EDGE_REACH
#undef ORBIT_SKY_EDGE_NEAR
#undef ORBIT_SKY_EDGE_STEP
