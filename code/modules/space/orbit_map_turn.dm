// ============================================================
// PROTOTYPE: the nearby map turns around the crew (docs/orbit-drift.md, plan step 6)
// ------------------------------------------------------------
// Off for everybody. Only the debug verb "Orbit Map Turn (prototype)" makes a
// /datum/orbit_map_turn for the client that used it; nothing is saved and no
// preference shows it. It is here to be judged by one rule: keep it only if a
// click still hits what the player sees under the pointer.
//
// What turns: somebody clamped to a module pod sees the pod upright and the
// rest of the map turned against the pod's heading, about the pod. Aboard a
// station the map already is the station, so nothing turns there but the sky
// (orbit_sky.dm). The verb can also set a test heading, which stands in for a
// pod's heading anywhere on the orbit world.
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
// The corners: a turned picture needs tiles past the view's rectangle. While
// the map is turned client.view is grown to a square that covers the view's
// diagonal (orbit_map_turn_view()), and dropped back when it is square again.
// So that the picture stays the size it was, the map control's zoom is first
// fixed at the zoom it stretched to (a larger map is then cut off at the
// control's edges, the middle staying put), and every screen object anchored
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
#define ORBIT_MAP_TURN_VIEW_MAX 35 // Tiles a side past which the view is not grown (a scope's view is already wide).
#define ORBIT_MAP_TURN_SWEEP 2     // Deciseconds between looks for new screen objects while the view is grown.

/client/var/tmp/datum/orbit_map_turn/orbit_map_turn = null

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

/// Returns where pod P is drawn from the middle of the view of an eye on turf eye, as list(pixels east, pixels north). eye_x and eye_y are the eye's own offset from its tile where the camera follows it.
/proc/orbit_map_turn_pod_offset(turf/eye, obj/structure/orbit_pod/P, eye_x = 0, eye_y = 0)
	var/turf/T = istype(P) ? get_turf(P) : null
	if (!istype(eye) || !T || T.z != eye.z)
		return list(0, 0)
	return list((T.x - eye.x) * ORBIT_MAP_TURN_TILE + P.step_x - eye_x, (T.y - eye.y) * ORBIT_MAP_TURN_TILE + P.step_y - eye_y)

/// Returns the view that covers view turned to any angle, as "WxH": a square of the view's diagonal and a tile to spare, each side as odd or even as the view's so the middle stays the middle. Null when that is past ORBIT_MAP_TURN_VIEW_MAX.
/proc/orbit_map_turn_view(view)
	var/list/V = getviewsize(view)
	var/need = sqrt(V[1] * V[1] + V[2] * V[2]) + 1
	var/list/out = list()
	for (var/i in 1 to 2)
		var/n = -round(-need)
		if ((n - V[i]) % 2)
			n++
		out += n
	if (max(out[1], out[2]) > ORBIT_MAP_TURN_VIEW_MAX)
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

/// Returns the planes of the world scene, which all turn together.
/proc/orbit_map_turn_planes()
	return list(SPACE_PLANE, OPENSPACE_PLANE, OVER_OPENSPACE_PLANE, UNDERFLOOR_PLANE, FLOOR_PLANE, GAME_PLANE, ROOF_PLANE, LIGHTING_PLANE, LIGHTING_MASK_PLANE, CHAT_PLANE)

/// Returns what lies under screen pixel (sx, sy) of a view whose map is drawn turned angle degrees clockwise about the point pivot pixels from its middle (orbit_map_turn_matrix()), as list(tiles east of the eye, tiles north of it, icon-x, icon-y). Pixels count from 1 at the lower left of view, which is the whole view the client is sent; cam is how far the camera stands from the eye's tile (the client's pixel_x and pixel_y, and the eye's own offset where the camera follows it).
/proc/orbit_map_turn_tile(sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0)
	var/list/V = getviewsize(view)
	var/w = V[1] * ORBIT_MAP_TURN_TILE
	var/h = V[2] * ORBIT_MAP_TURN_TILE
	// The middle of the pointed pixel, from the middle of the view.
	var/px = sx - 0.5 - w / 2
	var/py = sy - 0.5 - h / 2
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
/proc/orbit_map_turn_turf(turf/eye, sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0)
	if (!istype(eye))
		return null
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y)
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
/proc/orbit_map_turn_resolve(mob/viewer, turf/eye, view, angle, clicks, cam_x, cam_y, atom/object, sx, sy, pivot_x = 0, pivot_y = 0)
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y)
	var/turf/seen = orbit_map_turn_turf(eye, sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y)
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
	// "tile": the camera stands on the middle of the rider's tile, so the pod is drawn its offset from the middle;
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
	var/list/hud_shifts = list() // A moved screen_loc -> the one it stands for.
	var/list/hud_moved = list()  // The screen objects that were moved.
	var/sweep_timer = null

/datum/orbit_map_turn/New(client/C)
	..()
	owner = C

/datum/orbit_map_turn/Destroy()
	for (var/obj/screen/P in turned)
		if (!QDELETED(P))
			animate(P, transform = matrix(), time = 0)
	turned.Cut()
	shrink_view()
	if (owner && zoom == "held")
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
	owner = null
	return ..()

/// Returns how far the map is drawn turned at this moment, part way through a turn.
/datum/orbit_map_turn/proc/angle_now()
	if (turn_time <= 0 || world.time >= turn_start + turn_time)
		return angle
	return angle_from + orbit_map_turn_fold(angle - angle_from) * (world.time - turn_start) / turn_time

/// Returns the plane masters that carry the turn for M's screen, making the missing ones.
/datum/orbit_map_turn/proc/masters(mob/M)
	var/list/out = list()
	var/datum/hud/HUD = M ? M.hud_used : null
	for (var/number in orbit_map_turn_planes())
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
	var/share = orbit_map_turn_blend(at)
	return orbit_map_turn_matrix(at, at_x * share, at_y * share, to_x * share, to_y * share)

/// Turns the map to want degrees clockwise about the point (at_x, at_y) pixels from the middle of the view, leaving that point (to_x, to_y) from the middle, over time deciseconds, for M's screen. Returns TRUE when anything changed.
/datum/orbit_map_turn/proc/draw(mob/M, want, time = 0, at_x = 0, at_y = 0, to_x = 0, to_y = 0)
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
	return list(at[1], at[2], 0, 0)

/// Brings the turned map up to date for the owner, turning over time deciseconds.
/datum/orbit_map_turn/proc/update(time = 0)
	if (!owner)
		return
	var/mob/M = owner.mob
	var/want = 0
	// The root tree compositor needs the game plane square and holds it by lease; the HUD editor reads the pointer in the view as it stands.
	var/datum/root_tree_presenter/trees = owner.root_tree_presenter
	if (M && !(trees && trees.scene_active) && !owner.hud_edit_mode)
		want = orbit_map_turn_angle(orbit_sky_reference(M))
	var/list/at = pod_at(M)
	draw(M, want, time, at[1], at[2], at[3], at[4])
	fit_view()

// ---------------------------------------------------------------- the grown view

/// Grows the owner's view while the map is turned and drops it back once it is square.
/datum/orbit_map_turn/proc/fit_view()
	if (!owner)
		return
	if (!grow || !(angle || angle_now()))
		shrink_view()
		return
	if (isnull(zoom))
		ask_zoom()
	else if (zoom == "held" || zoom == "fixed")
		grow_view()

/// Asks the client how large it draws a tile and fixes the map control's zoom there, so a larger view is cut off at the control's edges and not shrunk to fit. Grows the view when the answer is in.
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
	else
		var/factor = orbit_map_turn_zoom(C.shown_view(), got["size"], grown_view ? null : got["view-size"])
		if (!factor)
			zoom = "failed"
			to_chat(C, "<span class='warning'>Map turn: the map pane did not say how large it is, so the view is not grown and the corners stay empty.</span>")
			return
		winset(C, "mapwindow.map", "zoom=[factor]")
		C.view_zoom_held = TRUE
		zoom = "held"
	fit_view()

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

/// Sets the owner's view to the one that covers its view at any turn, and moves the HUD in to where it was.
/datum/orbit_map_turn/proc/grow_view()
	if (!owner || orbit_map_turn_same_view(owner.view, grown_view))
		return
	// Not grown yet, or somebody set another view since (a scope, a preference): that one is what the player sees now.
	var/was = grown_view
	if (was)
		restore_hud()
		base_view = null
		grown_view = null
		owner.view_shown = null
		pad_x = 0
		pad_y = 0
	var/target = orbit_map_turn_view(owner.view)
	if (!target)
		// Too wide already (a scope): the corners stay empty.
		if (was)
			lay_hud()
		return
	var/list/pad = orbit_map_turn_pad(owner.view, target)
	pad_x = pad[1]
	pad_y = pad[2]
	base_view = owner.view
	grown_view = target
	owner.view_shown = base_view
	owner.view = grown_view
	lay_hud()
	sweep()
	if (!sweep_timer)
		sweep_timer = addtimer(CALLBACK(src, PROC_REF(sweep)), ORBIT_MAP_TURN_SWEEP, TIMER_LOOP | TIMER_STOPPABLE)

/// Puts the owner's view back and the HUD with it.
/datum/orbit_map_turn/proc/shrink_view()
	if (sweep_timer)
		deltimer(sweep_timer)
		sweep_timer = null
	if (!grown_view)
		return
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
		// Only a word that names an edge moves (WEST, EAST, NORTH, SOUTH), and a moved one is left alone: an item takes its slot's.
		if (!istext(loc) || hud_shifts[loc] || !(findtextEx(loc, "ST") || findtextEx(loc, "TH")))
			continue
		var/moved = orbit_map_turn_loc_shift(loc, pad_x, pad_y)
		if (moved == loc)
			continue
		A.screen_loc = moved
		hud_shifts[moved] = loc
		hud_moved |= A
		.++

/// Puts every moved screen object, and any of also that took a moved one's place, back where the smaller view has it.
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
	hud_shifts = list()
	hud_moved = list()

/// Lets go of a zoom the map turn fixed for client C, back to stretching to fit.
/proc/orbit_map_turn_zoom_back(client/C)
	if (!C || (C.orbit_map_turn && C.orbit_map_turn.zoom == "held"))
		return
	C.view_zoom_held = FALSE
	winset(C, "mapwindow.map", "zoom=0")
	C.fit_viewport_soon()

// ---------------------------------------------------------------- clicks

/// Works out what the owner's pointer at screen pixel (sx, sy) is over, the client having reported object. Returns orbit_map_turn_resolve()'s list, or null when the map is square or object is not on the map.
/datum/orbit_map_turn/proc/pointer(atom/object, sx, sy)
	if (!owner || !isatom(object) || !isnum(sx) || !isnum(sy))
		return null
	// Screen objects (loc null) are not turned.
	if (!isturf(object) && !isturf(object.loc))
		return null
	var/now = angle_now()
	if (!now)
		return null
	var/turf/eye = get_turf(owner.eye)
	if (!eye)
		return null
	var/list/cam = camera()
	var/share = orbit_map_turn_blend(now)
	return orbit_map_turn_resolve(owner.mob, eye, owner.view, now, clicks, cam[1], cam[2], object, sx, sy, pivot_x * share, pivot_y * share)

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
	return "Clicks checked while turned: [counts["client"]] followed the turned picture, [counts["flat"]] read a square one, [counts["same"]] could be either, [counts["neither"]] matched neither; [counts["moved"]] were sent somewhere else. Mode: [clicks]. Turning about: [centre_name()]. View: [view_name()]."

/// Returns the point the map turns about in words.
/datum/orbit_map_turn/proc/centre_name()
	switch (centre)
		if ("tile")
			return "the pod, taking the camera to stand on its rider's tile"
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
		return "[base_view] grown to [grown_view], zoom [zoom]"
	return "not grown now[zoom ? ", zoom [zoom]" : ""]"

/// Returns the screen objects in things that make the client add a border east or north of view (orbit_sky_spill()), as a list of lines.
/proc/orbit_map_turn_borders(list/things, view)
	var/list/out = list()
	for (var/obj/screen/S in things)
		if (!istext(S.screen_loc) || findtext(S.screen_loc, " to ") || (S.appearance_flags & TILE_BOUND))
			continue
		var/list/px = S.hud_icon_px()
		var/list/spill = orbit_sky_spill(S.screen_loc, px[1], px[2], view)
		if (spill[1] || spill[2])
			out += "[S.name ? S.name : S.type] at [S.screen_loc] ([px[1]]x[px[2]] px): [spill[1]] east, [spill[2]] north"
	return out

/// Tells the owner how the map pane stands: its size, the size the map is drawn at, the zoom, and whatever makes the map larger than the view.
/datum/orbit_map_turn/proc/tell_pane()
	set waitfor = FALSE
	if (!owner)
		return
	var/client/C = owner
	var/list/got = params2list(winget(C, "mapwindow.map", "size;view-size;zoom;icon-size;letterbox"))
	if (QDELETED(src) || !C || owner != C)
		return
	var/list/V = getviewsize(C.view)
	var/list/D = istext(got["view-size"]) ? splittext(got["view-size"], "x") : list()
	var/shape = "unknown"
	if (D.len == 2 && text2num(D[1]) > 0 && text2num(D[2]) > 0)
		// The view alone, drawn as tall as the map is drawn, would be this wide.
		var/wide = text2num(D[2]) * V[1] / V[2]
		shape = abs(wide - text2num(D[1])) <= V[1] ? "the view's own shape" : "not the view's shape (the view alone would be [round(wide)] wide): something adds a border"
	var/list/borders = orbit_map_turn_borders(C.screen, C.view)
	to_chat(C, "<span class='notice'>Map pane [got["size"]], map drawn at [got["view-size"]] ([shape]), zoom [got["zoom"]], icon size [got["icon-size"]], letterbox [got["letterbox"]]. View [V[1]]x[V[2]][C.view_shown ? ", shown [C.view_shown]" : ""]; [view_name()]. Screen objects past the view: [borders.len ? jointext(borders, "; ") : "none found"].</span>")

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

/// Sets rider M's turned map, and the sky with it when turned is set, to the pod as it is drawn this tick (called by the pod as it turns and drifts).
/proc/orbit_map_turn_follow(mob/M, turned = FALSE)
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
	var/list/choices = list("Follow the pod I am clamped to", "Test heading", "Clicks: auto", "Clicks: client", "Clicks: server", "Turn about: the pod (camera on its tile)", "Turn about: the pod (camera follows offsets)", "Turn about: the pod (camera scrolls turned planes)", "Turn about: the middle of the view", "Grow the view while turned: on/off", "Say what each click did: on/off", "Report click counts", "Report the map pane", "Off")
	var/choice = player_input(src, "[orbit_map_turn ? orbit_map_turn.report() : "The map turn is off."]", "Orbit map turn (prototype)", null, "anything", choices, TRUE)
	if (!choice)
		return
	if (choice == "Off")
		if (orbit_map_turn)
			to_chat(src, "<span class='notice'>[orbit_map_turn.report()]</span>")
			qdel(orbit_map_turn)
			orbit_map_turn = null
		orbit_sky_update(orbit_sunlit(), 0)
		return
	if (!orbit_map_turn)
		orbit_map_turn = new /datum/orbit_map_turn(src)
	switch (choice)
		if ("Follow the pod I am clamped to")
			orbit_map_turn.test_heading = null
		if ("Test heading")
			var/heading = player_input(src, "Pretend to ride a pod at this heading (degrees clockwise from north). The map is drawn turned the other way.", "Orbit map turn (prototype)", 30, "num", null, TRUE)
			if (!isnull(heading))
				orbit_map_turn.test_heading = orbit_heading_normal(heading)
		if ("Clicks: auto")
			orbit_map_turn.clicks = "auto"
		if ("Clicks: client")
			orbit_map_turn.clicks = "client"
		if ("Clicks: server")
			orbit_map_turn.clicks = "server"
		if ("Turn about: the pod (camera on its tile)")
			orbit_map_turn.centre = "tile"
		if ("Turn about: the pod (camera follows offsets)")
			orbit_map_turn.centre = "eye"
		if ("Turn about: the pod (camera scrolls turned planes)")
			orbit_map_turn.centre = "scroll"
		if ("Turn about: the middle of the view")
			orbit_map_turn.centre = "middle"
		if ("Grow the view while turned: on/off")
			orbit_map_turn.grow = !orbit_map_turn.grow
		if ("Say what each click did: on/off")
			orbit_map_turn.tell = !orbit_map_turn.tell
		if ("Report the map pane")
			orbit_map_turn.tell_pane()
	to_chat(src, "<span class='notice'>Map turn on[isnull(orbit_map_turn.test_heading) ? ", following the pod you are clamped to" : ", test heading [orbit_map_turn.test_heading]"]. [orbit_map_turn.report()]</span>")
	orbit_sky_update(orbit_sunlit(), 0)

#undef ORBIT_MAP_TURN_TILE
#undef ORBIT_MAP_TURN_SPLIT
#undef ORBIT_MAP_TURN_POD_REACH
#undef ORBIT_MAP_TURN_BLEND
#undef ORBIT_MAP_TURN_VIEW_MAX
#undef ORBIT_MAP_TURN_SWEEP
