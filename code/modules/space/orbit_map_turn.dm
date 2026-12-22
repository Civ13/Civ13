// ============================================================
// The nearby map turns around the crew (docs/orbit-drift.md, plan step 6)
// ------------------------------------------------------------
// On for every player clamped to a module pod on an orbit world
// (orbit_map_turn_rider(), free-rotation ocean navigation plan phase 7): the
// turn is made when they clamp on and dropped when they let go. The click
// test on 2026-12-16 found that Dream Seeker resolves clicks on the turned
// picture, so these turns leave clicks to the client. The debug verb "Orbit
// Map Turn (prototype)" still makes one by hand, with every setting open;
// nothing is saved and no preference shows it.
//
// What turns: somebody clamped to a module pod sees the pod upright and the
// rest of the map turned against the pod's heading, about the pod. Aboard a
// station the map already is the station, so nothing turns there but the sky
// (orbit_sky.dm). The verb can also set a test heading, which stands in for a
// pod's heading anywhere on the orbit world.
//
// The pod itself: its sprite is turned to its heading for everybody, and the
// map turned back by the same angle should leave it upright. In Dream Seeker
// it did not: the pod was seen tilted for the length of every turn and square
// again after it. The server sets both in the same tick with no animation on
// either, but they reach the client by different routes (an appearance on
// the map, an animate() on a screen object) and nothing makes the client
// draw them in the same frame. A turning pod turns by a step every tick, so
// one of the two a frame behind shows as a steady tilt for as long as the
// turn lasts and none after it. That is the likely cause, and it cannot be
// settled without a client. So the rider is not shown the turned sprite at
// all. While their map carries the
// pod's turn they get an image over the pod, for their client only, that
// stands in for its sprite (override), ignores the pod's own turn
// (RESET_TRANSFORM) and is drawn on ORBIT_POD_UPRIGHT_PLANE, which no master
// turns. Nothing has to arrive in step any more: the pod is upright in every
// frame, and only the world turns. So that the world's pod and the upright
// one are the same place, the map turns about the pod where it is drawn and
// leaves it there.
//
// The rider: standing on the pod's middle, on the game plane, they turned
// with the map, and where the client's picture and the turn's pivot differ by
// a few pixels they were also carried off the middle. So the rider is drawn
// with the pod, not with the world: for as long as the pod is shown upright
// their client gets an image over their own mob as well (show_rider()), which
// stands in for the mob (override), ignores its transform, is on the same
// plane as the upright pod, over it, on the pod's middle, and faces the pod's
// forward - up the screen. Its look is the mob's own, taken again whenever
// the mob's appearance is another one (a look every ORBIT_MAP_TURN_SWEEP).
// Everybody else sees the rider as before.
//
// How it is drawn: every plane of the world scene is turned by the same
// matrix on its plane master - the HUD's own masters where it has them, the
// sky's vacuum mask for SPACE_PLANE, and masters made here for the planes
// that have none. Not turned: the HUD, the black backdrop, the sky's own
// plane (the stars already turn against the same heading, so turning their
// plane as well would turn them twice) and masters that are only ever hidden
// masks ("*" targets), which are used in the turned planes' own space.
// While the root tree compositor holds the game plane, or the HUD is being
// edited, the map stays square.
//
// When it turns: with the pod. A pod's heading is drawn a whole degree at a
// time with no animation, so the pod calls here each time its heading or its
// drift offset changes and the map (and this client's sky) is set at once,
// in the same tick. Only clamping on, letting go and the test heading turn
// over time.
//
// The corners: a turned picture needs tiles past the view's rectangle. For
// as long as the owner rides a pod (or has a test heading), square to the map
// or not, client.view is grown to a square that covers the view's diagonal
// (orbit_map_turn_view()); it is dropped back when they let go and the map
// is square again. It is not dropped at a square heading in between: each
// change of view moved the picture and the HUD.
// So that the picture stays the size it was, the map control's zoom is first
// fixed at the zoom it stretched to (a larger map is then cut off at the
// control's edges, the middle staying put). BYOND cannot set the view and the
// zoom in one step: the view goes with the map, the zoom is a skin setting
// sent by winset(). So they go in an order in which every frame between is
// the right size: the zoom is fixed and the client has answered that it is
// (the picture does not change), then the view is grown (still square, so
// still the same picture), and only then is the map turned. Every screen object anchored
// to an edge of the view is moved in by the tiles added on that side
// (orbit_map_turn_loc_shift()). client.view_shown holds the view the player
// still sees, for code that lays the HUD out. All of this rests on the map
// being exactly the view: a screen object that makes the client add a border
// (orbit_sky_spill()) makes the map larger, and the picture smaller or off
// the middle. The verb's "Report the map pane" lists any that do.
//
// Clicks: whether Dream Seeker takes a plane master's transform into account
// when it decides what is under the pointer could not be settled without a
// real client. So every click is checked against both readings: the tile
// under the pointer in the turned picture ("seen") and the tile there in a
// square one ("flat"), both worked out from the click's screen-loc. In the
// "auto" mode a click the client plainly resolved on the square picture is
// sent on to the top thing of the seen tile instead; "client" never touches a
// click and "server" always remaps. The verb reports what each click did and
// keeps counts, which is the evidence to keep or drop this by. The hover
// label is deliberately left as the client reports it: it names what the
// client itself thinks is under the pointer.
// ============================================================

#define ORBIT_MAP_TURN_TILE 32
#define ORBIT_MAP_TURN_SPLIT 90    // A turn longer than this goes by way of its middle, as the sky's does.
#define ORBIT_MAP_TURN_POD_REACH 3 // Tiles a pod's 160 px sprite and its drift offset can lie from its own tile.
#define ORBIT_MAP_TURN_BLEND 15    // Degrees of turn over which the pod is brought to the middle of the view.
#define ORBIT_MAP_TURN_VIEW_MAX 41 // Tiles a side past which the view is not grown (a scope's view is already wide). A wide pane showing 30x17 tiles needs 39.
#define ORBIT_MAP_TURN_SWEEP 2     // Deciseconds between looks for new screen objects while the view is grown.
// Tiles the grown view has to spare past the view's diagonal. A pod is drawn up to half a tile off the middle each
// way (23 px along the diagonal), and a map turned about it there is carried up to twice that off the middle: 46 px
// a side, three tiles in all.
#define ORBIT_MAP_TURN_SPARE 3
#define ORBIT_MAP_TURN_SETTLE 1    // Deciseconds a grown view is given to reach the client before the map is first turned in it.
#define ORBIT_MAP_TURN_RIDER_DIR NORTH // The way the upright rider faces: the pod's forward, which is up the screen.

/client/var/tmp/datum/orbit_map_turn/orbit_map_turn = null
// The turn that was last made for this client, until it is deleted. Whoever nulls orbit_map_turn without deleting
// the datum (an operator setting the var) leaves a turn that still holds the view grown and the zoom fixed; the
// next sky update finds it here and deletes it (orbit_map_turn_tidy()).
/client/var/tmp/datum/orbit_map_turn/orbit_map_turn_made = null

// A plane master for a world plane that has none. Under /obj/screen/orbit_sky
// so the scope and distance views keep it with the rest of the renderer.
/obj/screen/orbit_sky/map_plane
	icon = null
	screen_loc = "CENTER"
	layer = 0
	mouse_opacity = 1 // At 0 a plane master takes the mouse off everything on its plane.
	appearance_flags = PLANE_MASTER

// ---------------------------------------------------------------- pure geometry

/// Returns angle as whole degrees from -179 to 180.
/proc/orbit_map_turn_fold(angle)
	var/a = orbit_heading_normal(angle)
	return a > 180 ? a - 360 : a

/// Returns how far the map is drawn turned, in degrees clockwise, for a sky reference (orbit_sky_reference()).
/proc/orbit_map_turn_angle(list/ref)
	if (!islist(ref) || ref["mode"] != "pod")
		return 0
	return orbit_map_turn_fold(-ref["heading"])

/// Returns the transform of a plane turned angle degrees clockwise about the point (pivot_x, pivot_y) pixels from the middle of the view. That point is brought to the middle, and then moved (back_x, back_y) from it.
/proc/orbit_map_turn_matrix(angle, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	var/matrix/M = matrix()
	if (pivot_x || pivot_y)
		M.Translate(-pivot_x, -pivot_y)
	if (angle)
		M.Turn(angle)
	if (back_x || back_y)
		M.Translate(back_x, back_y)
	return M

/// Returns how much of a pod's offset from the middle the map is shifted by at angle: none while square, all of it from ORBIT_MAP_TURN_BLEND degrees, so a square map is never shifted off its tiles.
/proc/orbit_map_turn_blend(angle)
	return min(1, abs(orbit_map_turn_fold(angle)) / ORBIT_MAP_TURN_BLEND)

/// Returns the share of its pivot a map turned to angle is shifted by. A turn that leaves its pivot where it was shifts nothing at a square angle, so it is never blended; one that moves the pivot is, by orbit_map_turn_blend().
/proc/orbit_map_turn_share(angle, at_x, at_y, to_x, to_y)
	if (at_x == to_x && at_y == to_y)
		return 1
	return orbit_map_turn_blend(angle)

/// Returns TRUE when a rider of a pod at heading, whose map is turned to angle and from degrees on the way there, is shown the pod upright: the map carries the pod's whole turn and no turn over time is in hand. A turn over time (clamping on) is drawn with the pod's own turned sprite, which is still on the turning plane and so turns with it.
/proc/orbit_map_turn_shows_upright(angle, from, heading)
	return angle == from && angle == orbit_map_turn_fold(-heading)

/// Returns where pod P is drawn from the middle of the view of an eye on turf eye, as list(pixels east, pixels north). eye_x and eye_y are the eye's own offset from its tile where the camera follows it.
/proc/orbit_map_turn_pod_offset(turf/eye, obj/structure/orbit_pod/P, eye_x = 0, eye_y = 0)
	var/turf/T = istype(P) ? get_turf(P) : null
	if (!istype(eye) || !T || T.z != eye.z)
		return list(0, 0)
	return list((T.x - eye.x) * ORBIT_MAP_TURN_TILE + P.step_x - eye_x, (T.y - eye.y) * ORBIT_MAP_TURN_TILE + P.step_y - eye_y)

/// Returns the view that covers view turned to any angle about a pod drawn anywhere on the middle tile, as "WxH": a square of the view's diagonal and ORBIT_MAP_TURN_SPARE tiles to spare, each side as odd or even as the view's so the middle stays the middle. With pane (the tiles the map pane shows at its fixed zoom, list(wide, high)) the diagonal is the larger of the two each way: a pane wider than the view stretched to fit showed bands either side, and once the view grows at that zoom it shows map there, whose corners a turn then left black. Null when that is past ORBIT_MAP_TURN_VIEW_MAX.
/proc/orbit_map_turn_view(view, list/pane = null, squash = 1)
	var/list/V = getviewsize(view)
	var/w = V[1]
	var/h = V[2]
	if (islist(pane) && pane.len == 2 && isnum(pane[1]) && isnum(pane[2]))
		w = max(w, pane[1])
		h = max(h, pane[2])
	h /= squash
	var/need = sqrt(w * w + h * h) + ORBIT_MAP_TURN_SPARE
	var/list/out = list()
	for (var/i in 1 to 2)
		var/n = -round(-need)
		if ((n - V[i]) % 2)
			n++
		out += n
	if (max(out[1], out[2]) > (squash == 1 ? ORBIT_MAP_TURN_VIEW_MAX : 47))
		return null
	return "[out[1]]x[out[2]]"

/// Returns TRUE when views a and b are the same size, however each is written (7 is "15x15").
/proc/orbit_map_turn_same_view(a, b)
	if (isnull(a) || isnull(b))
		return FALSE
	var/list/A = getviewsize(a)
	var/list/B = getviewsize(b)
	return A[1] == B[1] && A[2] == B[2]

/// Returns the pixels a grown view adds on each side of view, as list(left and right, bottom and top).
/proc/orbit_map_turn_pad(view, grown)
	var/list/V = getviewsize(view)
	var/list/G = getviewsize(grown)
	return list((G[1] - V[1]) * ORBIT_MAP_TURN_TILE / 2, (G[2] - V[2]) * ORBIT_MAP_TURN_TILE / 2)

/// Returns the zoom at which the map control shows view stretched to fit: from the size the map is drawn at ("WxH", the control's view-size) when that has the view's shape, else from the control's own size. 0 when neither is known.
/proc/orbit_map_turn_zoom(view, size, drawn)
	var/list/V = getviewsize(view)
	var/list/D = istext(drawn) ? splittext(drawn, "x") : null
	if (D && D.len == 2)
		var/dw = text2num(D[1])
		var/dh = text2num(D[2])
		// Screen objects past the view's edge make the map larger than the view; then its size says nothing about the tiles.
		if (dw > 0 && dh > 0 && abs(dw * V[2] - dh * V[1]) <= max(V[1], V[2]))
			return dw / (V[1] * ORBIT_MAP_TURN_TILE)
	var/list/S = istext(size) ? splittext(size, "x") : null
	if (S && S.len == 2)
		var/w = text2num(S[1])
		var/h = text2num(S[2])
		if (w > 0 && h > 0)
			return min(w / (V[1] * ORBIT_MAP_TURN_TILE), h / (V[2] * ORBIT_MAP_TURN_TILE))
	return 0

/// Returns the tiles the map pane of size size ("WxH" pixels) shows when a tile is drawn tile_px pixels wide, as list(wide, high), or null when either is not known.
/proc/orbit_map_turn_pane(size, tile_px)
	var/list/S = istext(size) ? splittext(size, "x") : null
	if (!S || S.len != 2 || !isnum(tile_px) || tile_px <= 0)
		return null
	var/w = text2num(S[1])
	var/h = text2num(S[2])
	if (!(w > 0 && h > 0))
		return null
	return list(w / tile_px, h / tile_px)

/// Returns TRUE when view looks like one a map turn grew from seen: larger each way and square to within a tile.
/proc/orbit_map_turn_grown_from(view, seen)
	if (isnull(view) || isnull(seen))
		return FALSE
	var/list/G = getviewsize(view)
	var/list/V = getviewsize(seen)
	return G[1] > V[1] && G[2] > V[2] && abs(G[1] - G[2]) <= 1

/// Returns one word of a screen_loc ("WEST+1:8") moved in from the edge it names by pad pixels, or the word as it is when it names no edge. A moved word keeps its whole tiles as tiles ("WEST+3:40"): the client leaves pixel offsets out when it works out whether a large icon spills past the view and needs a border, so tiles written as pixels would grow the map. It is written a tile short with 32 to 63 pixels to make it up, which nothing else writes.
/proc/orbit_map_turn_loc_word(word, pad_x, pad_y)
	var/px = 0
	var/head = word
	var/colon = findtext(word, ":")
	if (colon)
		px = text2num(copytext(word, colon + 1))
		if (!isnum(px))
			return word
		head = copytext(word, 1, colon)
	head = trim(head)
	var/anchor = null
	var/shift = 0
	if (findtextEx(head, "WEST") == 1)
		anchor = "WEST"
		shift = pad_x
	else if (findtextEx(head, "EAST") == 1)
		anchor = "EAST"
		shift = -pad_x
	else if (findtextEx(head, "SOUTH") == 1)
		anchor = "SOUTH"
		shift = pad_y
	else if (findtextEx(head, "NORTH") == 1)
		anchor = "NORTH"
		shift = -pad_y
	else
		return word
	var/tiles = 0
	var/rest = copytext(head, length(anchor) + 1)
	if (length(rest))
		// "NORTHWEST", "WEST+50%" and the like are left alone.
		if (findtext(rest, "%") || !(copytext(rest, 1, 2) in list("+", "-")))
			return word
		tiles = text2num(replacetext(rest, "+", ""))
		if (!isnum(tiles))
			return word
	var/total = round(tiles * ORBIT_MAP_TURN_TILE + px + shift, 1)
	var/whole = round(total / ORBIT_MAP_TURN_TILE) // Rounds down.
	var/left = total - whole * ORBIT_MAP_TURN_TILE
	// A tile short, unless that is a tile off the low edge of the view, which would itself be a border.
	if (whole >= 1 || anchor == "EAST" || anchor == "NORTH")
		whole--
		left += ORBIT_MAP_TURN_TILE
	return "[anchor][whole < 0 ? "-" : "+"][abs(whole)]:[left]"

/// Returns screen_loc loc as it must be written in a view grown by pad_x and pad_y pixels a side for the object to stay where it was: words that name an edge of the view move in, the middle stays the middle, and tile numbers are left as they are (they come from the pointer, which already counts in the grown view).
/proc/orbit_map_turn_loc_shift(loc, pad_x, pad_y)
	if (!istext(loc) || (!pad_x && !pad_y))
		return loc
	var/list/ends = splittext(loc, " to ")
	for (var/i in 1 to ends.len)
		var/list/words = splittext(ends[i], ",")
		if (words.len != 2)
			return loc
		words[1] = orbit_map_turn_loc_word(words[1], pad_x, pad_y)
		words[2] = orbit_map_turn_loc_word(words[2], pad_x, pad_y)
		ends[i] = jointext(words, ",")
	return jointext(ends, " to ")

/// Returns screen_loc loc with its tile numbers moved by (dx, dy) tiles and kept inside view (null: not kept), or loc as it is when it is not written in tile numbers alone ("23:5,14" is; an edge word, the middle or another map is not). Tile numbers count from the lower left of the whole view, so what is written in them - the hover label and the crosshair at the pointer, a storage window - moves by the tiles a grown view adds below and left of it, and back when the view drops: left as it was, such an object lies past the east or north edge of the smaller view, the client adds a border for it and a map stretched to fit is drawn smaller in a corner of the pane.
/proc/orbit_map_turn_loc_tiles(loc, dx, dy, view = null)
	if (!istext(loc) || (!dx && !dy && isnull(view)))
		return loc
	var/list/V = isnull(view) ? null : getviewsize(view)
	var/list/by = list(dx, dy)
	var/list/ends = splittext(loc, " to ")
	for (var/i in 1 to ends.len)
		var/list/words = splittext(ends[i], ",")
		if (words.len != 2)
			return loc
		for (var/n in 1 to 2)
			var/word = trim(words[n])
			var/rest = ""
			var/colon = findtext(word, ":")
			if (colon)
				rest = copytext(word, colon)
				word = copytext(word, 1, colon)
			var/tile = text2num(word)
			if (!isnum(tile) || "[tile]" != word)
				return loc
			tile += by[n]
			if (V)
				tile = clamp(tile, 1, V[n])
			words[n] = "[tile][rest]"
		ends[i] = jointext(words, ",")
	return jointext(ends, " to ")

/// Returns the planes of the world scene, which all turn together.
/proc/orbit_map_turn_planes()
	return list(SPACE_PLANE, OPENSPACE_PLANE, OVER_OPENSPACE_PLANE, UNDERFLOOR_PLANE, FLOOR_PLANE, GAME_PLANE, ROOF_PLANE, LIGHTING_PLANE, LIGHTING_MASK_PLANE, STOREY_DARK_PLANE, CONCERT_LIGHT_PLANE, CHAT_PLANE)

/// Returns what lies under screen pixel (sx, sy) of a view whose map is drawn turned angle degrees clockwise about the point pivot pixels from its middle, which is left back pixels from the middle (orbit_map_turn_matrix()), as list(tiles east of the eye, tiles north of it, icon-x, icon-y). Pixels count from 1 at the lower left of view, which is the whole view the client is sent; cam is how far the camera stands from the eye's tile (the client's pixel_x and pixel_y, and the eye's own offset where the camera follows it).
/proc/orbit_map_turn_tile(sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	var/list/V = getviewsize(view)
	var/w = V[1] * ORBIT_MAP_TURN_TILE
	var/h = V[2] * ORBIT_MAP_TURN_TILE
	// The middle of the pointed pixel, from where the turn left its pivot.
	var/px = sx - 0.5 - w / 2 - back_x
	var/py = sy - 0.5 - h / 2 - back_y
	// The picture is the map turned clockwise, so the map point is the screen point turned back.
	var/c = cos(angle)
	var/s = sin(angle)
	var/wx = px * c - py * s + pivot_x
	var/wy = px * s + py * c + pivot_y
	// From the lower left of the eye's tile. The eye's tile is the middle one (in an even view, the one past the middle).
	wx += w / 2 - round(V[1] / 2) * ORBIT_MAP_TURN_TILE + cam_x
	wy += h / 2 - round(V[2] / 2) * ORBIT_MAP_TURN_TILE + cam_y
	var/tx = round(wx / ORBIT_MAP_TURN_TILE)
	var/ty = round(wy / ORBIT_MAP_TURN_TILE)
	return list(tx, ty, clamp(round(wx - tx * ORBIT_MAP_TURN_TILE) + 1, 1, ORBIT_MAP_TURN_TILE), clamp(round(wy - ty * ORBIT_MAP_TURN_TILE) + 1, 1, ORBIT_MAP_TURN_TILE))

/// Returns TRUE when the tile (dx, dy) from the eye is one the client is sent for view. Past a view that was not grown, the corners a turned picture leaves empty are not.
/proc/orbit_map_turn_sent(dx, dy, view)
	var/list/V = getviewsize(view)
	var/left = round(V[1] / 2)
	var/down = round(V[2] / 2)
	return dx >= -left && dx <= V[1] - left - 1 && dy >= -down && dy <= V[2] - down - 1

/// Returns the turf under screen pixel (sx, sy) for an eye on turf eye, or null when that is no tile the client is sent.
/proc/orbit_map_turn_turf(turf/eye, sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	if (!istype(eye))
		return null
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)
	if (!orbit_map_turn_sent(at[1], at[2], view))
		return null
	return locate(eye.x + at[1], eye.y + at[2], eye.z)

/// Returns TRUE when object, as the client reported it, can be what is drawn over turf T.
/proc/orbit_map_turn_near(atom/object, turf/T)
	if (!T || !object)
		return FALSE
	var/turf/at = isturf(object) ? object : object.loc
	if (!isturf(at))
		return FALSE
	var/reach = 0
	if (!isturf(object))
		reach = istype(object, /obj/structure/orbit_pod) ? ORBIT_MAP_TURN_POD_REACH : 1
	// Decks seen through open space are other levels over the same tiles.
	return abs(at.x - T.x) <= reach && abs(at.y - T.y) <= reach

/// Returns which picture the client resolved a click on: "client" (the turned one it draws), "flat" (a square one), "same" (both agree here) or "neither".
/proc/orbit_map_turn_verdict(atom/object, turf/seen, turf/flat)
	var/on_seen = orbit_map_turn_near(object, seen)
	var/on_flat = orbit_map_turn_near(object, flat)
	if (on_seen && on_flat)
		return "same"
	if (on_seen)
		return "client"
	if (on_flat)
		return "flat"
	return "neither"

/// Returns the top thing on T that viewer can point at: the server's stand-in for the client's pixel test, which it cannot repeat.
/proc/orbit_map_turn_pick(mob/viewer, turf/T)
	if (!istype(T))
		return null
	var/atom/best = T
	var/list/things = T.contents.Copy()
	var/obj/structure/orbit_pod/pod = orbit_pod_hull_at(T)
	if (pod)
		things |= pod
	var/sees = viewer ? viewer.see_invisible : 0
	for (var/atom/movable/A in things)
		if (!A.mouse_opacity || !A.alpha || A.invisibility > sees)
			continue
		if (A.plane > best.plane || (A.plane == best.plane && A.layer >= best.layer))
			best = A
	return best

/// Works one pointer event out for a viewer whose eye is on turf eye. Returns list("verdict", "seen", "flat", "target", "moved", "icon_x", "icon_y"): target is what to act on (null: nothing is drawn there) and moved says it is not the object the client reported.
/proc/orbit_map_turn_resolve(mob/viewer, turf/eye, view, angle, clicks, cam_x, cam_y, atom/object, sx, sy, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)
	var/turf/seen = orbit_map_turn_turf(eye, sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)
	var/turf/flat = orbit_map_turn_turf(eye, sx, sy, view, 0, cam_x, cam_y)
	var/verdict = orbit_map_turn_verdict(object, seen, flat)
	var/atom/target = object
	if (clicks == "server" || (clicks == "auto" && verdict == "flat"))
		target = orbit_map_turn_pick(viewer, seen)
	return list("verdict" = verdict, "seen" = seen, "flat" = flat, "target" = target, "moved" = (target != object), "icon_x" = at[3], "icon_y" = at[4])

// ---------------------------------------------------------------- one client's turned map

/datum/orbit_map_turn
	var/client/owner = null
	var/clicks = "auto"      // "auto", "client" (never touch a click) or "server" (always remap).
	// How the client is taken to draw the pod its rider is clamped to, which is the point the map turns about.
	// The rider and the pod carry the same drift offset (step_x, step_y):
	// "tile": the camera stands on the middle of the rider's tile, so the pod is drawn its offset from the middle, and is left there;
	// "eye": the camera follows the rider's offset inside each plane, so the pod is drawn in the middle already;
	// "scroll": the camera follows the rider's offset, but scrolls the planes after their masters have turned them;
	// "middle": the map turns about the middle of the view whatever the pod does.
	var/centre = "tile"
	var/grow = TRUE          // Send the tiles a turned picture needs past the view.
	var/test_heading = null  // A heading to pretend a pod has, or null to follow the real one.
	var/tell = TRUE          // Say in chat what each click did.
	var/angle = 0            // Degrees clockwise the map is turned to.
	var/angle_from = 0       // Where the turn in hand began,
	var/turn_start = 0       // when,
	var/turn_time = 0        // and how long it takes.
	var/pivot_x = 0          // Where the pod is drawn from the middle of the view,
	var/pivot_y = 0          // before orbit_map_turn_blend(),
	var/back_x = 0           // and where it is left from the middle once turned
	var/back_y = 0           // (the client then scrolls it back: "scroll").
	var/list/own = list()    // "[plane]" -> a master made here.
	var/list/turned = list() // Every master that carries the turn now.
	var/list/counts = list("client" = 0, "flat" = 0, "same" = 0, "neither" = 0, "moved" = 0)
	var/datum/weakref/pressed = null    // What the last mouse press was really over, for a drag,
	var/datum/weakref/pressed_as = null // and what the client reported it as.
	// The grown view.
	var/base_view = null     // The view the player still sees while client.view is grown, or null.
	var/grown_view = null    // What client.view was set to.
	var/pad_x = 0            // Pixels the grown view adds on the left and on the right,
	var/pad_y = 0            // and at the bottom and at the top.
	var/zoom = null          // The map control's zoom: null (not asked), "asking", "held" (fixed here), "fixed" (the player's own icon size) or "failed".
	var/list/pane = null     // The tiles the map pane shows at that zoom, list(wide, high) (orbit_map_turn_pane()), or null.
	var/list/hud_shifts = list() // A moved screen_loc -> the one it stands for.
	var/list/hud_moved = list()  // The screen objects that were moved.
	var/sweep_timer = null
	var/hold = FALSE         // The owner rides a pod (or has a test heading): the view stays grown at every heading.
	var/grown_at = 0         // When the view was last grown.
	var/wait_time = null     // The time the first turn was asked to take while it waits for the grown view, or null.
	var/wait_timer = null
	var/swing_timer = null   // Runs out when the turn over time in hand ends, to show the pod upright from then.
	// The pod drawn upright for the owner, and how: "image" (placed as an overlay of the pod is, from the pod's own
	// pixel offsets), "offset" (the image carries the pod's pixel offsets itself, should the client not add them)
	// or "off" (the pod's own turned sprite, as before).
	var/image/pod_image = null
	var/pod_mode = "image"
	// The rider drawn upright on the middle of that pod for the owner (show_rider()), for as long as the pod is.
	var/image/rider_image = null
	var/rider_look = null    // The mob's appearance the image was last made from.
	var/rider_timer = null   // Looks for a new appearance while the image is shown.
	var/rider_mode = TRUE    // FALSE: the rider's own sprite, turned with the map, as before.
	var/auto = FALSE         // Made for a pod's rider (orbit_map_turn_rider()), not by the debug verb: dropped when they let go.

/datum/orbit_map_turn/New(client/C)
	..()
	owner = C
	if (C)
		// One turn a client: an older one still holds the view and the zoom.
		if (C.orbit_map_turn_made && C.orbit_map_turn_made != src && !QDELETED(C.orbit_map_turn_made))
			qdel(C.orbit_map_turn_made)
		C.orbit_map_turn_made = src

/datum/orbit_map_turn/Destroy()
	for (var/obj/screen/P in turned)
		if (!QDELETED(P))
			animate(P, transform = matrix(), time = 0)
	turned.Cut()
	show_pod(null)
	show_rider(null, null)
	if (wait_timer)
		deltimer(wait_timer)
		wait_timer = null
	if (swing_timer)
		deltimer(swing_timer)
		swing_timer = null
	shrink_view()
	// Held, or fixed a moment ago and still waiting for the client's answer.
	if (owner && owner.view_zoom_held)
		// After the smaller view has reached the client: a grown view stretched to fit would flash small.
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_map_turn_zoom_back), owner), 2)
	for (var/key in own)
		var/obj/screen/P = own[key]
		if (owner)
			owner.screen -= P
		qdel(P)
	own.Cut()
	pressed = null
	pressed_as = null
	if (owner)
		// Deleted directly (not by the verb's "Off"): the client is not left holding a deleted turn.
		if (owner.orbit_map_turn == src)
			owner.orbit_map_turn = null
		if (owner.orbit_map_turn_made == src)
			owner.orbit_map_turn_made = null
	owner = null
	return ..()

/// Returns how far the map is drawn turned at this moment, part way through a turn.
/datum/orbit_map_turn/proc/angle_now()
	if (turn_time <= 0 || world.time >= turn_start + turn_time)
		return angle
	return angle_from + orbit_map_turn_fold(angle - angle_from) * (world.time - turn_start) / turn_time

/// Returns the planes this turn carries.
/datum/orbit_map_turn/proc/planes()
	return orbit_map_turn_planes()

/// Returns the plane masters that carry the turn for M's screen, making the missing ones.
/datum/orbit_map_turn/proc/masters(mob/M)
	var/list/out = list()
	var/datum/hud/HUD = M ? M.hud_used : null
	for (var/number in planes())
		var/key = "[number]"
		var/obj/screen/P = HUD ? HUD.plane_masters[key] : null
		if (!P && number == SPACE_PLANE && owner && owner.orbit_sky && !QDELETED(owner.orbit_sky.space_mask))
			P = owner.orbit_sky.space_mask
		var/obj/screen/mine = own[key]
		if (P)
			// Somebody else masters this plane now: two masters on a plane fight.
			if (mine)
				own -= key
				turned -= mine
				if (owner)
					owner.screen -= mine
				qdel(mine)
			// A hidden mask is never drawn; it is used inside a turned plane.
			if (istext(P.render_target) && copytext(P.render_target, 1, 2) == "*")
				continue
		else
			if (!mine)
				mine = new /obj/screen/orbit_sky/map_plane()
				mine.plane = number
				if (number == CONCERT_LIGHT_PLANE) // light is added to what is under it: laid over it in one picture, it would darken it
					mine.blend_mode = BLEND_ADD
				own[key] = mine
			P = mine
			if (owner)
				owner.screen |= mine
		// The HUD and everything over it never turns, whatever the list of planes comes to hold.
		if (P.plane >= HUD_PLANE)
			continue
		out += P
	return out

/// Returns the transform of the map turned to at degrees with the pod drawn (at_x, at_y) from the middle and left (to_x, to_y) from it.
/datum/orbit_map_turn/proc/matrix_at(at, at_x, at_y, to_x, to_y)
	var/share = orbit_map_turn_share(at, at_x, at_y, to_x, to_y)
	return orbit_map_turn_matrix(at, at_x * share, at_y * share, to_x * share, to_y * share)

/// Turns the map to want degrees clockwise about the point (at_x, at_y) pixels from the middle of the view, leaving that point (to_x, to_y) from the middle, over time deciseconds, for M's screen. Returns TRUE when anything changed. With noted_only set the turn is only kept note of: the caller draws it on the planes itself.
/datum/orbit_map_turn/proc/draw(mob/M, want, time = 0, at_x = 0, at_y = 0, to_x = 0, to_y = 0, noted_only = FALSE)
	want = orbit_map_turn_fold(want)
	var/from = angle_now()
	var/turning = (want != angle)
	if (!turning)
		if (turn_time > 0 && world.time < turn_start + turn_time)
			// A turn in hand ends where it was aimed; the pod's offset is caught up after it.
			at_x = pivot_x
			at_y = pivot_y
			to_x = back_x
			to_y = back_y
		// Only a turn takes time: the pod's own offset is drawn as it is.
		time = 0
	var/changed = (turning || at_x != pivot_x || at_y != pivot_y || to_x != back_x || to_y != back_y)
	var/list/now = masters(M)
	var/matrix/goal = matrix_at(want, at_x, at_y, to_x, to_y)
	// The middle of a long turn, so the client never takes it for a flip.
	var/delta = orbit_map_turn_fold(want - from)
	var/matrix/mid = (time > 0 && abs(delta) > ORBIT_MAP_TURN_SPLIT) ? matrix_at(from + delta / 2, at_x, at_y, to_x, to_y) : null
	for (var/obj/screen/P in now)
		if (noted_only)
			break
		if (!(P in turned))
			// A master met for the first time (a new HUD, the sky switched on) joins at once.
			animate(P, transform = goal, time = 0)
		else if (changed)
			if (time <= 0)
				animate(P, transform = goal, time = 0)
			else if (mid)
				animate(P, transform = mid, time = time / 2)
				animate(transform = goal, time = time / 2)
			else
				animate(P, transform = goal, time = time)
	// Masters no longer ours to turn (an old HUD's) go back square.
	for (var/obj/screen/P in turned)
		if (!(P in now) && !QDELETED(P))
			animate(P, transform = matrix(), time = 0)
	turned = now
	pivot_x = at_x
	pivot_y = at_y
	back_x = to_x
	back_y = to_y
	if (turning)
		angle_from = from
		angle = want
		turn_start = world.time
		turn_time = max(0, time)
	return changed

/// Returns the owner's eye's own offset from its tile as list(pixels east, pixels north): the drift offset of a rider.
/datum/orbit_map_turn/proc/eye_step()
	var/atom/movable/E = owner ? owner.eye : null
	return istype(E) ? list(E.step_x, E.step_y) : list(0, 0)

/// Returns how far the picture inside a plane is taken to stand from the middle of the eye's tile, as list(pixels east, pixels north).
/datum/orbit_map_turn/proc/camera()
	var/list/cam = list(owner ? owner.pixel_x : 0, owner ? owner.pixel_y : 0)
	if (centre == "eye" || centre == "middle")
		var/list/E = eye_step()
		cam[1] += E[1]
		cam[2] += E[2]
	return cam

/// Returns where the pod M is clamped to is drawn from the middle of the view and where the turn leaves it, as list(pixels east, pixels north, east, north): the point the map turns about.
/datum/orbit_map_turn/proc/pod_at(mob/M)
	if (centre == "middle" || !owner || !M)
		return list(0, 0, 0, 0)
	var/list/E = eye_step()
	var/list/at = orbit_map_turn_pod_offset(get_turf(owner.eye), M.buckled, centre == "eye" ? E[1] : 0, centre == "eye" ? E[2] : 0)
	if (centre == "scroll" && istype(M.buckled, /obj/structure/orbit_pod))
		return list(at[1], at[2], E[1], E[2])
	// The pod is left where the client draws it: its upright image (show_pod()) stands there, on a plane that is not turned.
	if (centre == "tile")
		return list(at[1], at[2], at[1], at[2])
	return list(at[1], at[2], 0, 0)

/// Returns where the turn leaves its pivot on the screen, as list(pixels east, pixels north) from the middle. For "scroll" that is the middle: the client is taken to scroll the pivot back there.
/datum/orbit_map_turn/proc/left_at()
	return centre == "tile" ? list(back_x, back_y) : list(0, 0)

/// Brings the turned map up to date for the owner, turning over time deciseconds.
/datum/orbit_map_turn/proc/update(time = 0)
	if (!owner)
		return
	var/mob/M = owner.mob
	var/want = 0
	var/list/ref = null
	// The root tree compositor needs the game plane square and holds it by lease; the HUD editor reads the pointer in the view as it stands.
	var/datum/root_tree_presenter/trees = owner.root_tree_presenter
	if (M && !(trees && trees.scene_active) && !owner.hud_edit_mode)
		ref = orbit_sky_reference(M)
		want = orbit_map_turn_angle(ref)
	// Riding: the view is grown now, square or not, and stays grown until they let go.
	hold = (islist(ref) && ref["mode"] == "pod")
	fit_view()
	if (want && !angle && !angle_now() && view_pending())
		// The first turn waits for the grown view, so no frame shows a turned map with empty corners or at another size.
		if (isnull(wait_time))
			wait_time = time
		if (!wait_timer && (zoom == "held" || zoom == "fixed"))
			wait_timer = addtimer(CALLBACK(src, PROC_REF(waited)), ORBIT_MAP_TURN_SETTLE, TIMER_STOPPABLE)
		want = 0
	else
		wait_time = null
	var/list/at = pod_at(M)
	draw(M, want, time, at[1], at[2], at[3], at[4])
	fit_view()
	var/obj/structure/orbit_pod/P = M ? M.buckled : null
	if (!istype(P) || QDELETED(P) || !hold || isnum(test_heading) || pod_mode == "off")
		P = null
	else if (!orbit_map_turn_shows_upright(angle, angle_now(), P.orbit_heading))
		// A turn over time (clamping on) is in hand: the upright pod takes over as it ends, before the pod next turns.
		if (!swing_timer && turn_time > 0 && world.time < turn_start + turn_time)
			swing_timer = addtimer(CALLBACK(src, PROC_REF(swung)), turn_start + turn_time - world.time + 1, TIMER_STOPPABLE)
		P = null
	show_pod(P)
	show_rider(M, P)

/// The turn over time in hand has ended.
/datum/orbit_map_turn/proc/swung()
	swing_timer = null
	update(0)

/// Returns TRUE while a first turn must wait for the view to be grown: the zoom is still being asked, or the view was grown too short a while ago to have reached the client.
/datum/orbit_map_turn/proc/view_pending()
	if (!owner || !grow)
		return FALSE
	if (isnull(zoom) || zoom == "asking")
		return TRUE
	if (zoom != "held" && zoom != "fixed")
		return FALSE
	// Null: too wide to grow (a scope), and the corners stay empty.
	return grown_view ? (world.time < grown_at + ORBIT_MAP_TURN_SETTLE) : FALSE

/// Draws the turn that waited for the grown view.
/datum/orbit_map_turn/proc/waited()
	if (wait_timer)
		deltimer(wait_timer)
		wait_timer = null
	var/time = wait_time
	wait_time = null
	update(isnum(time) ? time : 0)

// ---------------------------------------------------------------- the pod, upright

/// Shows the owner pod P upright whatever its heading, or with a null P stops doing so. The image stands in for the pod's own sprite for this client only (override), ignores the pod's turn (RESET_TRANSFORM) and is on a plane no master turns, so neither the pod's turn nor the map's reaches it. It follows the pod as an overlay does, pixel offsets and all, and a click on it is a click on the pod.
/datum/orbit_map_turn/proc/show_pod(obj/structure/orbit_pod/P)
	if (pod_image && pod_image.loc != P)
		if (owner)
			owner.images -= pod_image
		pod_image.loc = null
		pod_image = null
	if (!P)
		return
	if (!pod_image)
		pod_image = image(P.icon, P, P.icon_state, P.layer)
		pod_image.name = P.name
		pod_image.override = TRUE
		pod_image.plane = ORBIT_POD_UPRIGHT_PLANE
		pod_image.appearance_flags = RESET_TRANSFORM
		pod_image.mouse_opacity = P.mouse_opacity
		if (owner)
			owner.images += pod_image
	else if (pod_image.icon_state != P.icon_state)
		// The thrusters firing, or the frame wrecked.
		pod_image.icon_state = P.icon_state
	var/own_x = pod_mode == "offset" ? P.pixel_x : 0
	var/own_y = pod_mode == "offset" ? P.pixel_y : 0
	if (pod_image.pixel_x != own_x || pod_image.pixel_y != own_y)
		pod_image.pixel_x = own_x
		pod_image.pixel_y = own_y

/// Returns where the upright image of a rider must be drawn from the rider's own place to stand on the middle of pod P, as list(pixels east, pixels north). A clamped rider is on the pod's tile at the pod's drift offset, so this only takes back the mob's own pixel offsets (the client adds those to an image over the mob, as it does the pod's to the pod's image).
/proc/orbit_map_turn_rider_offset(mob/M, obj/structure/orbit_pod/P)
	var/turf/at = M ? get_turf(M) : null
	var/turf/onto = P ? get_turf(P) : null
	if (!at || !onto || at.z != onto.z)
		return list(0, 0)
	return list((onto.x - at.x) * ORBIT_MAP_TURN_TILE + P.step_x - M.step_x - M.pixel_x - M.pixel_w, (onto.y - at.y) * ORBIT_MAP_TURN_TILE + P.step_y - M.step_y - M.pixel_y - M.pixel_z)

/// Shows the owner their own mob M upright on the middle of pod P, facing the pod's forward, or with a null P (or the rider's image switched off) stops doing so. The image stands in for the mob for this client only (override), so the turned sprite is not drawn for them and everybody else sees the rider as before; it takes no transform (RESET_TRANSFORM, and none of its own) and is on the upright pod's plane, over the pod. A click on it is a click on the mob.
/datum/orbit_map_turn/proc/show_rider(mob/M, obj/structure/orbit_pod/P)
	if (!M || !P || !rider_mode || QDELETED(M))
		M = null
	if (rider_image && rider_image.loc != M)
		if (owner)
			owner.images -= rider_image
		rider_image.loc = null
		rider_image = null
		rider_look = null
	if (!M)
		if (rider_timer)
			deltimer(rider_timer)
			rider_timer = null
		return
	var/list/at = orbit_map_turn_rider_offset(M, P)
	if (!rider_image)
		rider_image = image(null, M)
		rider_look = null
		if (owner)
			owner.images += rider_image
	if (rider_look != M.appearance)
		// Clothes, something in a hand, the facing: the mob's whole look, taken as it is now.
		rider_look = M.appearance
		rider_image.appearance = rider_look
		// A creature drawn through depth images (creature_depth.dm) hides itself through its render target.
		rider_image.render_target = null
		rider_image.override = TRUE
		rider_image.plane = ORBIT_POD_UPRIGHT_PLANE
		rider_image.layer = max(M.layer, P.layer + 0.1)
		rider_image.appearance_flags |= RESET_TRANSFORM
		rider_image.transform = matrix()
		rider_image.dir = ORBIT_MAP_TURN_RIDER_DIR
		rider_image.pixel_w = 0
		rider_image.pixel_z = 0
		rider_image.pixel_x = at[1]
		rider_image.pixel_y = at[2]
	else if (rider_image.pixel_x != at[1] || rider_image.pixel_y != at[2])
		rider_image.pixel_x = at[1]
		rider_image.pixel_y = at[2]
	if (!rider_timer)
		rider_timer = addtimer(CALLBACK(src, PROC_REF(rider_look_again)), ORBIT_MAP_TURN_SWEEP, TIMER_LOOP | TIMER_STOPPABLE)

/// Takes the rider's look again if it is another one now. Runs only while the rider's image is shown.
/datum/orbit_map_turn/proc/rider_look_again()
	var/mob/M = rider_image ? rider_image.loc : null
	if (!owner || !istype(M) || owner.mob != M || !pod_image || M.buckled != pod_image.loc)
		// The client left, took another body or let go: update() takes the image away where there is a client to do it for.
		show_rider(null, null)
		if (owner)
			update(0)
		return
	if (rider_look != M.appearance)
		show_rider(M, pod_image.loc)

// ---------------------------------------------------------------- the grown view

/// Returns TRUE while the owner's view should be grown: for a whole ride, and for as long as the map is turned at all.
/datum/orbit_map_turn/proc/wants_view()
	return grow && (hold || angle || angle_now()) ? TRUE : FALSE

/// Grows the owner's view for a ride or a turned map and drops it back once that is over and the map is square.
/datum/orbit_map_turn/proc/fit_view()
	if (!owner)
		return
	if (!wants_view())
		shrink_view()
		return
	if (isnull(zoom))
		ask_zoom()
	else if (zoom == "held" || zoom == "fixed")
		grow_view()

/// Asks the client how large it draws a tile and fixes the map control's zoom there, so a larger view is cut off at the control's edges and not shrunk to fit. Grows the view only when the client has answered that the zoom is in place: a view grown in the same tick could be drawn once at the old, stretched zoom, the whole picture small.
/datum/orbit_map_turn/proc/ask_zoom()
	set waitfor = FALSE
	if (!owner || !isnull(zoom))
		return
	zoom = "asking"
	var/client/C = owner
	var/list/got = params2list(winget(C, "mapwindow.map", "size;view-size;icon-size"))
	if (QDELETED(src) || !C || owner != C || zoom != "asking")
		return
	// A zoom this prototype left fixed (switched off and on again at once) is not the player's own.
	if (text2num(got["icon-size"]) > 0 && !C.view_zoom_held)
		zoom = "fixed"
		pane = orbit_map_turn_pane(got["size"], text2num(got["icon-size"]))
	else
		var/factor = orbit_map_turn_zoom(C.shown_view(), got["size"], grown_view ? null : got["view-size"])
		if (!factor)
			zoom = "failed"
			// A zoom an earlier turn left fixed is not kept.
			orbit_map_turn_zoom_back(C)
			to_chat(C, "<span class='warning'>Map turn: the map pane did not say how large it is, so the view is not grown and the corners stay empty.</span>")
			waited()
			return
		winset(C, "mapwindow.map", "zoom=[factor]")
		C.view_zoom_held = TRUE
		pane = orbit_map_turn_pane(got["size"], factor * ORBIT_MAP_TURN_TILE)
		// The answer comes after the client has taken the winset() in.
		winget(C, "mapwindow.map", "zoom")
		if (QDELETED(src) || !C || owner != C || zoom != "asking")
			return
		zoom = "held"
	waited()

/// Fixes the zoom again for a map pane that changed size.
/datum/orbit_map_turn/proc/refit()
	set waitfor = FALSE
	if (!owner || zoom != "held")
		return
	var/client/C = owner
	var/size = winget(C, "mapwindow.map", "size")
	if (QDELETED(src) || !C || owner != C || zoom != "held")
		return
	var/factor = orbit_map_turn_zoom(C.shown_view(), size, null)
	if (factor)
		winset(C, "mapwindow.map", "zoom=[factor]")
		pane = orbit_map_turn_pane(size, factor * ORBIT_MAP_TURN_TILE)
		// A pane of another shape may need another grown view.
		if (grown_view)
			grow_view()

/// Takes note that the player chose icon size size for the map (0: stretch to fit).
/datum/orbit_map_turn/proc/zoom_chosen(size)
	if (!owner)
		return
	owner.view_zoom_held = FALSE
	if (size > 0)
		zoom = "fixed"
	else
		zoom = null
		fit_view()

/// Sets the owner's view to the one that covers its view (and the map pane) at any turn, and moves the HUD in to where it was. Grows it again when the pane changed shape.
/datum/orbit_map_turn/proc/grow_view()
	if (!owner)
		return
	// The view the player sees: the one held while grown, or what client.view is now (not grown yet, or somebody set
	// another view since: a scope, a preference).
	var/still_grown = grown_view && orbit_map_turn_same_view(owner.view, grown_view)
	var/seen = still_grown ? base_view : owner.view
	var/target = orbit_map_turn_view(seen, pane, owner.view_squash)
	if (still_grown && orbit_map_turn_same_view(target, grown_view))
		return
	var/was = grown_view
	if (was)
		restore_hud()
		base_view = null
		grown_view = null
		owner.view_shown = null
		pad_x = 0
		pad_y = 0
		if (still_grown)
			owner.view = seen
	if (!target)
		// Too wide already (a scope): the corners stay empty.
		if (was)
			lay_hud()
		return
	var/list/pad = orbit_map_turn_pad(seen, target)
	pad_x = pad[1]
	pad_y = pad[2]
	base_view = seen
	grown_view = target
	// The hover label goes back to its own place: it is next written where the pointer is in the grown view.
	owner.hover_name_view_changed()
	owner.view_shown = base_view
	owner.view = grown_view
	grown_at = world.time
	// What is written in tile numbers stays where it is on the screen (orbit_map_turn_loc_tiles()).
	for (var/atom/movable/A in owner.screen)
		// A panel pinned to its tiles is moved once by shift_hud(), which remembers where it was.
		if (A.hud_tile_pinned())
			continue
		var/moved = orbit_map_turn_loc_tiles(A.screen_loc, pad_x / ORBIT_MAP_TURN_TILE, pad_y / ORBIT_MAP_TURN_TILE, grown_view)
		if (moved != A.screen_loc)
			A.screen_loc = moved
			hud_moved |= A
	lay_hud()
	sweep()
	if (!sweep_timer)
		sweep_timer = addtimer(CALLBACK(src, PROC_REF(sweep)), ORBIT_MAP_TURN_SWEEP, TIMER_LOOP | TIMER_STOPPABLE)

/// Returns the view the player sees while the view is grown, as "WxH", when the map pane shows more than base_view (a pane wider than the view stretched to fit), or null. The sky is laid out for it, so it covers the whole pane at any turn.
/datum/orbit_map_turn/proc/seen_view()
	if (!grown_view || !base_view || !islist(pane) || pane.len != 2)
		return null
	var/list/V = getviewsize(base_view)
	var/w = max(V[1], -round(-pane[1]))
	var/h = max(V[2], -round(-pane[2]))
	if (w == V[1] && h == V[2])
		return null
	return "[w]x[h]"

/// Puts the owner's view back and the HUD with it.
/datum/orbit_map_turn/proc/shrink_view()
	if (sweep_timer)
		deltimer(sweep_timer)
		sweep_timer = null
	if (!grown_view)
		return
	if (owner)
		owner.hover_name_view_changed()
	restore_hud()
	if (owner)
		if (orbit_map_turn_same_view(owner.view, grown_view))
			owner.view = base_view
		owner.view_shown = null
	base_view = null
	grown_view = null
	pad_x = 0
	pad_y = 0
	lay_hud()
	// The map must be exactly the view again, or stretching it to fit draws it smaller.
	if (owner)
		var/list/borders = orbit_map_turn_borders(owner.screen, owner.view)
		if (borders.len)
			to_chat(owner, "<span class='warning'>Map turn: with the view back at [owner.view] these screen objects lie past it, and the map is drawn smaller for them: [jointext(borders, "; ")].</span>")

/// Lays the owner's HUD out again for the view as it stands.
/datum/orbit_map_turn/proc/lay_hud()
	var/mob/living/human/H = owner ? owner.mob : null
	if (istype(H) && H.hud_used && owner.prefs)
		H.apply_hud_layout()

/// Moves every screen object anchored to an edge of the view in to where that edge was. Called again and again while the view is grown: new objects turn up all the time.
/datum/orbit_map_turn/proc/sweep()
	if (!owner)
		// The client left: nothing holds this but its own timer.
		if (sweep_timer)
			deltimer(sweep_timer)
			sweep_timer = null
		return
	if (!grown_view)
		return
	if (!orbit_map_turn_same_view(owner.view, grown_view))
		// Somebody set another view: grow that one.
		fit_view()
		return
	shift_hud(owner.screen)

/// Moves each of things that is anchored to an edge of the view in by the grown view's pad. Returns how many it moved.
/datum/orbit_map_turn/proc/shift_hud(list/things)
	. = 0
	for (var/atom/movable/A in things)
		var/loc = A.screen_loc
		if (!istext(loc) || hud_shifts[loc])
			continue
		var/moved = loc
		if (findtextEx(loc, "ST") || findtextEx(loc, "TH"))
			// A word that names an edge moves (WEST, EAST, NORTH, SOUTH), and a moved one is left alone: an item takes its slot's.
			moved = orbit_map_turn_loc_shift(loc, pad_x, pad_y)
		else if (A.hud_tile_pinned())
			// A panel laid out in tile numbers keeps its place in the view the player sees.
			moved = orbit_map_turn_loc_tiles(loc, pad_x / ORBIT_MAP_TURN_TILE, pad_y / ORBIT_MAP_TURN_TILE)
		if (moved == loc)
			continue
		A.screen_loc = moved
		hud_shifts[moved] = loc
		hud_moved |= A
		.++

/// Puts every moved screen object, and any of also that took a moved one's place, back where the smaller view has it. What is written in tile numbers (it follows the pointer, which counts in the grown view) moves back by the tiles the grown view added, and is kept inside the smaller view.
/datum/orbit_map_turn/proc/restore_hud(list/also = null)
	var/list/all = hud_moved.Copy()
	if (also)
		all |= also
	if (owner)
		all |= owner.screen
	for (var/atom/movable/A in all)
		if (QDELETED(A))
			continue
		var/was = istext(A.screen_loc) ? hud_shifts[A.screen_loc] : null
		if (was)
			A.screen_loc = was
		else if (pad_x || pad_y)
			was = orbit_map_turn_loc_tiles(A.screen_loc, -pad_x / ORBIT_MAP_TURN_TILE, -pad_y / ORBIT_MAP_TURN_TILE, base_view)
			if (was != A.screen_loc)
				A.screen_loc = was
	hud_shifts = list()
	hud_moved = list()

/// Lets go of a zoom the map turn fixed for client C, back to stretching to fit.
/proc/orbit_map_turn_zoom_back(client/C)
	if (!C || !C.view_zoom_held)
		return
	var/datum/orbit_map_turn/T = C.orbit_map_turn_made
	// Another turn holds the zoom now, or is about to.
	if (T && !QDELETED(T) && (T.zoom == "held" || T.zoom == "asking"))
		return
	C.view_zoom_held = FALSE
	winset(C, "mapwindow.map", "zoom=0")
	C.fit_viewport_soon()

/// Puts right what a map turn that is gone, or no longer this client's, left behind: called with every sky update, so the normal view stretched to fit is what a client without a turn always comes back to.
/client/proc/orbit_map_turn_tidy()
	var/datum/orbit_map_turn/T = orbit_map_turn_made
	if (T && (QDELETED(T) || T.owner != src))
		orbit_map_turn_made = null
		T = null
	if (orbit_map_turn && QDELETED(orbit_map_turn))
		orbit_map_turn = null
	if (T && T != orbit_map_turn)
		// Its var was nulled without deleting it: deleting it drops the view and lets go of the zoom.
		qdel(T)
		T = null
	if (T || !view_shown)
		return
	// No turn at all, and the view still grown (a turn deleted without Destroy()).
	if (orbit_map_turn_grown_from(view, view_shown))
		view = view_shown
	view_shown = null
	hover_name_view_changed()
	var/mob/living/human/H = mob
	if (istype(H) && H.hud_used && prefs)
		H.apply_hud_layout()
	if (view_zoom_held)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_map_turn_zoom_back), src), 2)

// ---------------------------------------------------------------- clicks

/// Works out what the owner's pointer at screen pixel (sx, sy) is over, the client having reported object. Returns orbit_map_turn_resolve()'s list, or null when the map is square or object is not on the map.
/datum/orbit_map_turn/proc/pointer(atom/object, sx, sy)
	if (!owner || !isatom(object) || !isnum(sx) || !isnum(sy))
		return null
	// Screen objects (loc null) are not turned.
	if (!isturf(object) && !isturf(object.loc))
		return null
	// Nor is the pod drawn upright: the client hit it where it is drawn.
	if (pod_image && object == pod_image.loc)
		return null
	// Nor the rider drawn upright on it.
	if (rider_image && object == rider_image.loc)
		return null
	var/now = angle_now()
	if (!now)
		return null
	var/turf/eye = get_turf(owner.eye)
	if (!eye)
		return null
	var/list/cam = camera()
	var/share = orbit_map_turn_share(now, pivot_x, pivot_y, back_x, back_y)
	var/list/left = left_at()
	return orbit_map_turn_resolve(owner.mob, eye, owner.view, now, clicks, cam[1], cam[2], object, sx, sy, pivot_x * share, pivot_y * share, left[1] * share, left[2] * share)

/// Checks one click or press. Returns null to leave it alone, or list(object, params) to act on instead; a null object means nothing is drawn under the pointer.
/datum/orbit_map_turn/proc/click(atom/object, params, count = TRUE)
	var/list/point = hud_mouse_pixels(params)
	if (!point)
		return null
	var/list/found = pointer(object, point[1], point[2])
	if (!found)
		return null
	var/atom/target = found["target"]
	if (count)
		counts[found["verdict"]]++
		if (found["moved"])
			counts["moved"]++
		if (tell)
			var/turf/seen = found["seen"]
			var/turf/flat = found["flat"]
			to_chat(owner, "<span class='notice'>Map turn [round(angle_now())]: pointer over [seen ? "([seen.x],[seen.y])" : "an empty corner"] as drawn, [flat ? "([flat.x],[flat.y])" : "nothing"] if square. Client reported [object] ([object.x],[object.y]): [orbit_map_turn_verdict_name(found["verdict"])]. [found["moved"] ? "Sent to [target ? "[target] ([target.x],[target.y])" : "nothing"] instead." : "Left alone."]</span>")
	if (!found["moved"])
		return null
	// The spot inside the tile, for throws, shots and things put down by pixel.
	var/list/P = params2list(params)
	P["icon-x"] = "[found["icon_x"]]"
	P["icon-y"] = "[found["icon_y"]]"
	return list(target, list2params(P))

/// Remembers what a mouse press was over, the client having reported object, for the drag that may follow.
/datum/orbit_map_turn/proc/press(atom/object, params)
	var/list/seen = click(object, params, FALSE)
	pressed = (seen && isatom(seen[1])) ? WEAKREF(seen[1]) : null
	pressed_as = pressed ? WEAKREF(object) : null

/// Returns what a drag the client reports as starting on src_object really started on.
/datum/orbit_map_turn/proc/take_pressed(atom/src_object)
	var/atom/real = pressed ? pressed.resolve() : null
	var/atom/reported = pressed_as ? pressed_as.resolve() : null
	pressed = null
	pressed_as = null
	return (real && reported == src_object && !QDELETED(real)) ? real : src_object

/// Returns a click verdict in words.
/proc/orbit_map_turn_verdict_name(verdict)
	switch (verdict)
		if ("client")
			return "the client followed the turned picture"
		if ("flat")
			return "the client read a square picture"
		if ("same")
			return "both readings agree here"
	return "matches neither reading"

/// Returns the click counts so far as one line.
/datum/orbit_map_turn/proc/report()
	return "Clicks checked while turned: [counts["client"]] followed the turned picture, [counts["flat"]] read a square one, [counts["same"]] could be either, [counts["neither"]] matched neither; [counts["moved"]] were sent somewhere else. Mode: [clicks]. Turning about: [centre_name()]. View: [view_name()]. Pod: [pod_image ? "shown upright on its own plane" : "its own sprite"] (upright pod: [pod_mode]). Rider: [rider_image ? "shown upright on the pod's middle" : "their own sprite"] (upright rider: [rider_mode ? "on" : "off"])."

/// Returns the point the map turns about in words.
/datum/orbit_map_turn/proc/centre_name()
	switch (centre)
		if ("tile")
			return "the pod where it is drawn, taking the camera to stand on its rider's tile"
		if ("eye")
			return "the pod, taking the camera to follow its rider's offset"
		if ("scroll")
			return "the pod, taking the camera to scroll the turned planes by its rider's offset"
	return "the middle of the view"

/// Returns the state of the grown view in words.
/datum/orbit_map_turn/proc/view_name()
	if (!grow)
		return "never grown"
	if (grown_view)
		return "[base_view] grown to [grown_view][hold ? " for the ride" : ""], zoom [zoom]"
	return "not grown now[zoom ? ", zoom [zoom]" : ""]"

/// Returns the screen objects in things that make the client add a border east or north of view (orbit_sky_spill()), as a list of lines. An object bound to its tile (TILE_BOUND, which nearly every screen object is) counts as one tile whatever its icon, but its own tile past the view is a border all the same; a strip is read at its far end.
/proc/orbit_map_turn_borders(list/things, view)
	var/list/out = list()
	for (var/obj/screen/S in things)
		if (!istext(S.screen_loc))
			continue
		var/list/px = S.hud_icon_px()
		var/loc = S.screen_loc
		var/strip = findtext(loc, " to ")
		if (strip)
			loc = copytext(loc, strip + 4)
		if (strip || (S.appearance_flags & TILE_BOUND))
			px = list(ORBIT_MAP_TURN_TILE, ORBIT_MAP_TURN_TILE)
		var/list/spill = orbit_sky_spill(loc, px[1], px[2], view)
		if (spill[1] || spill[2])
			out += "[S.name ? S.name : S.type] at [S.screen_loc] ([px[1]]x[px[2]] px): [spill[1]] east, [spill[2]] north"
	return out

/// Tells the owner how the map pane stands: its size, the size the map is drawn at, the zoom, and whatever makes the map larger than the view.
/datum/orbit_map_turn/proc/tell_pane()
	if (owner)
		owner.orbit_map_turn_tell_pane()

/// Tells this client how its map pane stands, with a map turn or without one, after wait deciseconds.
/client/proc/orbit_map_turn_tell_pane(wait = 0)
	set waitfor = FALSE
	if (wait > 0)
		sleep(wait)
	var/client/C = src
	var/list/got = params2list(winget(C, "mapwindow.map", "size;view-size;zoom;icon-size;letterbox"))
	if (!C)
		return
	var/list/V = getviewsize(C.view)
	var/list/D = istext(got["view-size"]) ? splittext(got["view-size"], "x") : list()
	var/shape = "unknown"
	if (D.len == 2 && text2num(D[1]) > 0 && text2num(D[2]) > 0)
		// The view alone, drawn as tall as the map is drawn, would be this wide.
		var/wide = text2num(D[2]) * V[1] / V[2]
		shape = abs(wide - text2num(D[1])) <= V[1] ? "the view's own shape" : "not the view's shape (the view alone would be [round(wide)] wide): something adds a border"
	var/list/borders = orbit_map_turn_borders(C.screen, C.view)
	to_chat(C, "<span class='notice'>Map pane [got["size"]], map drawn at [got["view-size"]] ([shape]), zoom [got["zoom"]], icon size [got["icon-size"]], letterbox [got["letterbox"]]. View [V[1]]x[V[2]][C.view_shown ? ", shown [C.view_shown]" : ""]; [C.orbit_map_turn ? C.orbit_map_turn.view_name() : "no map turn"][C.view_zoom_held ? ", zoom held" : ""]. Screen objects past the view: [borders.len ? jointext(borders, "; ") : "none found"].</span>")

// ---------------------------------------------------------------- hooks

/// Brings this client's turned map up to date with its sky (called from orbit_sky_update()).
/client/proc/orbit_map_turn_update(time = 0)
	if (orbit_map_turn)
		orbit_map_turn.update(time)

/// Returns the heading the prototype's test setting gives M to pretend a pod has, or null.
/proc/orbit_map_turn_test_heading(mob/M)
	if (!M || !M.client || !M.client.orbit_map_turn)
		return null
	return M.client.orbit_map_turn.test_heading

/// Gives M's client the map turn while M is clamped to a pod on an orbit world, and drops a turn made this way once they let go. A turn made by the debug verb is left alone. Clicks are left to the client, which resolves them on the turned picture (click test, 2026-12-16).
/proc/orbit_map_turn_rider(mob/M)
	var/client/C = M ? M.client : null
	if (!C || !orbit_world())
		return
	var/datum/orbit_map_turn/T = C.orbit_map_turn
	var/riding = isliving(M) && istype(M.buckled, /obj/structure/orbit_pod)
	if (riding && !T)
		T = new /datum/orbit_map_turn(C)
		T.auto = TRUE
		T.clicks = "client"
		T.tell = FALSE
		C.orbit_map_turn = T
	else if (!riding && T && T.auto)
		C.orbit_map_turn = null
		qdel(T)

/// Sets rider M's turned map, and the sky with it when turned is set, to the pod as it is drawn this tick (called by the pod as it turns and drifts).
/proc/orbit_map_turn_follow(mob/M, turned = FALSE)
	orbit_map_turn_rider(M)
	var/client/C = M ? M.client : null
	if (!C || !C.orbit_map_turn)
		return
	if (turned)
		C.orbit_sky_update(orbit_sunlit(), 0)
	else
		C.orbit_map_turn.update(0)

// ---------------------------------------------------------------- the switch

/client/proc/orbit_map_turn_debug()
	set category = "Debug"
	set name = "Orbit Map Turn (prototype)"
	set desc = "Turn the nearby map around you in orbit, for yourself only, and check where clicks land."
	if (!check_rights(R_DEBUG))
		return
	if (!orbit_world())
		to_chat(src, "<span class='warning'>The map only turns on an orbit world.</span>")
		return
	var/list/choices = list("Follow the pod I am clamped to", "Test heading", "Clicks: auto", "Clicks: client", "Clicks: server", "Turn about: the pod (camera on its tile)", "Turn about: the pod (camera follows offsets)", "Turn about: the pod (camera scrolls turned planes)", "Turn about: the middle of the view", "Grow the view while turned: on/off", "Upright pod: image", "Upright pod: image with its own offsets", "Upright pod: off", "Upright rider: on/off", "Say what each click did: on/off", "Report click counts", "Report the map pane", "Off")
	var/choice = player_input(src, "[orbit_map_turn ? orbit_map_turn.report() : "The map turn is off."]", "Orbit map turn (prototype)", null, "anything", choices, TRUE)
	if (!choice)
		return
	var/command = orbit_map_turn_choice_command(choice)
	if (choice == "Test heading")
		var/heading = player_input(src, "Pretend to ride a pod at this heading (degrees clockwise from north). The map is drawn turned the other way.", "Orbit map turn (prototype)", 30, "num", null, TRUE)
		if (isnull(heading))
			return
		command = "heading [heading]"
	orbit_map_turn_run(command)

/// Returns the typed command (orbit_map_turn_run()) that a choice of the debug verb's list stands for.
/proc/orbit_map_turn_choice_command(choice)
	var/static/list/commands = null
	if (!commands)
		commands = list("Follow the pod I am clamped to" = "follow", "Test heading" = "heading 30", "Clicks: auto" = "clicks auto", "Clicks: client" = "clicks client", "Clicks: server" = "clicks server", "Turn about: the pod (camera on its tile)" = "about tile", "Turn about: the pod (camera follows offsets)" = "about eye", "Turn about: the pod (camera scrolls turned planes)" = "about scroll", "Turn about: the middle of the view" = "about middle", "Grow the view while turned: on/off" = "grow", "Upright pod: image" = "pod image", "Upright pod: image with its own offsets" = "pod offset", "Upright pod: off" = "pod off", "Upright rider: on/off" = "rider", "Say what each click did: on/off" = "tell", "Report click counts" = "report", "Report the map pane" = "pane", "Off" = "off")
	return commands[choice]

// The same switch with no dialogs, for the command line (".orbit-map-turn heading 30"), an observer, a
// macro, or the operator API (call_proc orbit_map_turn_run on the client).
/client/proc/orbit_map_turn_command(command as text)
	set category = "Debug"
	set name = "orbit-map-turn"
	set desc = "Map turn prototype without dialogs: on, off, follow, heading N, clicks auto|client|server, about tile|eye|scroll|middle, grow, pod image|offset|off, rider, tell, report, pane."
	if (!check_rights(R_DEBUG))
		return
	orbit_map_turn_run(command)

/// Carries out a map turn command (see orbit_map_turn_command()) for this client, tells them the outcome, and returns it.
/client/proc/orbit_map_turn_run(command)
	if (!orbit_world())
		to_chat(src, "<span class='warning'>The map only turns on an orbit world.</span>")
		return "not an orbit world"
	var/list/words = splittext(lowertext(trim("[command]")), " ")
	var/word = words.len ? words[1] : ""
	var/arg = words.len > 1 ? words[2] : ""
	if (word == "" || word == "help")
		. = "Commands: on, off, follow, heading N, clicks auto|client|server, about tile|eye|scroll|middle, grow, pod image|offset|off, rider, tell, report, pane. [orbit_map_turn ? orbit_map_turn.report() : "The map turn is off."]"
		to_chat(src, "<span class='notice'>[.]</span>")
		return
	if (word == "off")
		. = orbit_map_turn ? orbit_map_turn.report() : "The map turn was already off."
		if (orbit_map_turn)
			qdel(orbit_map_turn)
			orbit_map_turn = null
		to_chat(src, "<span class='notice'>[.]</span>")
		orbit_sky_update(orbit_sunlit(), 0)
		// Once the zoom is let go and the pane refitted: how the pane stands, for the report.
		orbit_map_turn_tell_pane(15)
		return
	var/list/known = list("on", "follow", "heading", "clicks", "about", "grow", "pod", "rider", "tell", "report", "pane")
	if (!(word in known))
		. = "Unknown map turn command \"[command]\". Type orbit-map-turn help."
		to_chat(src, "<span class='warning'>[.]</span>")
		return
	if (!orbit_map_turn)
		orbit_map_turn = new /datum/orbit_map_turn(src)
	switch (word)
		if ("follow")
			orbit_map_turn.test_heading = null
		if ("heading")
			var/heading = text2num(arg)
			if (isnum(heading))
				orbit_map_turn.test_heading = orbit_heading_normal(heading)
		if ("clicks")
			if (arg in list("auto", "client", "server"))
				orbit_map_turn.clicks = arg
		if ("about")
			if (arg in list("tile", "eye", "scroll", "middle"))
				orbit_map_turn.centre = arg
		if ("grow")
			orbit_map_turn.grow = !orbit_map_turn.grow
		if ("pod")
			if (arg in list("image", "offset", "off"))
				orbit_map_turn.pod_mode = arg
		if ("rider")
			orbit_map_turn.rider_mode = !orbit_map_turn.rider_mode
		if ("tell")
			orbit_map_turn.tell = !orbit_map_turn.tell
		if ("pane")
			orbit_map_turn.tell_pane()
	. = "Map turn on[isnull(orbit_map_turn.test_heading) ? ", following the pod you are clamped to" : ", test heading [orbit_map_turn.test_heading]"]. [orbit_map_turn.report()]"
	to_chat(src, "<span class='notice'>[.]</span>")
	orbit_sky_update(orbit_sunlit(), 0)

#undef ORBIT_MAP_TURN_TILE
#undef ORBIT_MAP_TURN_SPLIT
#undef ORBIT_MAP_TURN_POD_REACH
#undef ORBIT_MAP_TURN_BLEND
#undef ORBIT_MAP_TURN_VIEW_MAX
#undef ORBIT_MAP_TURN_SWEEP
#undef ORBIT_MAP_TURN_SPARE
#undef ORBIT_MAP_TURN_SETTLE
#undef ORBIT_MAP_TURN_RIDER_DIR

/// Returns TRUE for a HUD object laid out in tile numbers that should keep its place in the view the player sees when the view grows for a map turn. Things written in tile numbers by the pointer are left alone.
/atom/movable/proc/hud_tile_pinned()
	return FALSE

/obj/screen/orbit_panel/hud_tile_pinned()
	return TRUE

