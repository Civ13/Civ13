// ============================================================
// PROTOTYPE: the nearby map turns around the crew (docs/orbit-drift.md, plan step 6)
// ------------------------------------------------------------
// Off for everybody. Only the debug verb "Orbit Map Turn (prototype)" makes a
// /datum/orbit_map_turn for the client that used it; nothing is saved and no
// preference shows it. It is here to be judged by one rule: keep it only if a
// click still hits what the player sees under the pointer.
//
// What turns: somebody clamped to a module pod sees the pod upright and the
// rest of the map turned against the pod's heading, about the middle of the
// view. Aboard a station the map already is the station, so nothing turns
// there but the sky (orbit_sky.dm). The verb can also set a test heading,
// which stands in for a pod's heading anywhere on the orbit world.
//
// How it is drawn: every plane of the world scene is turned by the same
// matrix on its plane master - the HUD's own masters where it has them, the
// sky's vacuum mask for SPACE_PLANE, and masters made here for the planes
// that have none. Not turned: the HUD, the black backdrop, the sky's own
// plane (the stars already turn against the same heading, so turning their
// plane as well would turn them twice) and masters that are only ever hidden
// masks ("*" targets), which are used in the turned planes' own space.
// While the root tree compositor holds the game plane the map stays square.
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

/// Returns the transform of a plane turned angle degrees clockwise.
/proc/orbit_map_turn_matrix(angle)
	var/matrix/M = matrix()
	if (angle)
		M.Turn(angle)
	return M

/// Returns the planes of the world scene, which all turn together.
/proc/orbit_map_turn_planes()
	return list(SPACE_PLANE, OPENSPACE_PLANE, OVER_OPENSPACE_PLANE, UNDERFLOOR_PLANE, FLOOR_PLANE, GAME_PLANE, ROOF_PLANE, LIGHTING_PLANE, LIGHTING_MASK_PLANE, CHAT_PLANE)

/// Returns what lies under screen pixel (sx, sy) of a view whose map is drawn turned angle degrees clockwise about its middle, as list(tiles east of the eye, tiles north of it, icon-x, icon-y). Pixels count from 1 at the view's lower left; cam is the client's pixel_x and pixel_y.
/proc/orbit_map_turn_tile(sx, sy, view, angle = 0, cam_x = 0, cam_y = 0)
	var/list/V = getviewsize(view)
	var/w = V[1] * ORBIT_MAP_TURN_TILE
	var/h = V[2] * ORBIT_MAP_TURN_TILE
	// The middle of the pointed pixel, from the middle of the view.
	var/px = sx - 0.5 - w / 2
	var/py = sy - 0.5 - h / 2
	// The picture is the map turned clockwise, so the map point is the screen point turned back.
	var/c = cos(angle)
	var/s = sin(angle)
	var/wx = px * c - py * s
	var/wy = px * s + py * c
	// From the lower left of the eye's tile. The eye's tile is the middle one (in an even view, the one past the middle).
	wx += w / 2 - round(V[1] / 2) * ORBIT_MAP_TURN_TILE + cam_x
	wy += h / 2 - round(V[2] / 2) * ORBIT_MAP_TURN_TILE + cam_y
	var/tx = round(wx / ORBIT_MAP_TURN_TILE)
	var/ty = round(wy / ORBIT_MAP_TURN_TILE)
	return list(tx, ty, clamp(round(wx - tx * ORBIT_MAP_TURN_TILE) + 1, 1, ORBIT_MAP_TURN_TILE), clamp(round(wy - ty * ORBIT_MAP_TURN_TILE) + 1, 1, ORBIT_MAP_TURN_TILE))

/// Returns TRUE when the tile (dx, dy) from the eye is one the client is sent for view. The corners a turned picture leaves empty are not.
/proc/orbit_map_turn_sent(dx, dy, view)
	var/list/V = getviewsize(view)
	var/left = round(V[1] / 2)
	var/down = round(V[2] / 2)
	return dx >= -left && dx <= V[1] - left - 1 && dy >= -down && dy <= V[2] - down - 1

/// Returns the turf under screen pixel (sx, sy) for an eye on turf eye, or null when that is no tile the client is sent.
/proc/orbit_map_turn_turf(turf/eye, sx, sy, view, angle = 0, cam_x = 0, cam_y = 0)
	if (!istype(eye))
		return null
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y)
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
/proc/orbit_map_turn_resolve(mob/viewer, turf/eye, view, angle, clicks, cam_x, cam_y, atom/object, sx, sy)
	var/list/at = orbit_map_turn_tile(sx, sy, view, angle, cam_x, cam_y)
	var/turf/seen = orbit_map_turn_turf(eye, sx, sy, view, angle, cam_x, cam_y)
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
	var/test_heading = null  // A heading to pretend a pod has, or null to follow the real one.
	var/tell = TRUE          // Say in chat what each click did.
	var/angle = 0            // Degrees clockwise the map is turned to.
	var/angle_from = 0       // Where the turn in hand began,
	var/turn_start = 0       // when,
	var/turn_time = 0        // and how long it takes.
	var/list/own = list()    // "[plane]" -> a master made here.
	var/list/turned = list() // Every master that carries the turn now.
	var/list/counts = list("client" = 0, "flat" = 0, "same" = 0, "neither" = 0, "moved" = 0)
	var/datum/weakref/pressed = null    // What the last mouse press was really over, for a drag,
	var/datum/weakref/pressed_as = null // and what the client reported it as.

/datum/orbit_map_turn/New(client/C)
	..()
	owner = C

/datum/orbit_map_turn/Destroy()
	for (var/obj/screen/P in turned)
		if (!QDELETED(P))
			animate(P, transform = matrix(), time = 0)
	turned.Cut()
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
		out += P
	return out

/// Turns the map to want degrees clockwise over time deciseconds for M's screen. Returns TRUE when the angle changed.
/datum/orbit_map_turn/proc/draw(mob/M, want, time = 0)
	want = orbit_map_turn_fold(want)
	var/from = angle_now()
	var/changed = (want != angle)
	var/list/now = masters(M)
	// The middle of a long turn, so the client never takes it for a flip.
	var/delta = orbit_map_turn_fold(want - from)
	var/matrix/mid = (time > 0 && abs(delta) > ORBIT_MAP_TURN_SPLIT) ? orbit_map_turn_matrix(from + delta / 2) : null
	for (var/obj/screen/P in now)
		if (!(P in turned))
			// A master met for the first time (a new HUD, the sky switched on) joins at once.
			animate(P, transform = orbit_map_turn_matrix(want), time = 0)
		else if (changed)
			if (time <= 0)
				animate(P, transform = orbit_map_turn_matrix(want), time = 0)
			else if (mid)
				animate(P, transform = mid, time = time / 2)
				animate(transform = orbit_map_turn_matrix(want), time = time / 2)
			else
				animate(P, transform = orbit_map_turn_matrix(want), time = time)
	// Masters no longer ours to turn (an old HUD's) go back square.
	for (var/obj/screen/P in turned)
		if (!(P in now) && !QDELETED(P))
			animate(P, transform = matrix(), time = 0)
	turned = now
	if (changed)
		angle_from = from
		angle = want
		turn_start = world.time
		turn_time = max(0, time)
	return changed

/// Brings the turned map up to date for the owner, turning over time deciseconds.
/datum/orbit_map_turn/proc/update(time = 0)
	if (!owner)
		return
	var/mob/M = owner.mob
	var/want = 0
	// The root tree compositor needs the game plane square and holds it by lease.
	var/datum/root_tree_presenter/trees = owner.root_tree_presenter
	if (M && !(trees && trees.scene_active))
		want = orbit_map_turn_angle(orbit_sky_reference(M))
	draw(M, want, time)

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
	return orbit_map_turn_resolve(owner.mob, eye, owner.view, now, clicks, owner.pixel_x, owner.pixel_y, object, sx, sy)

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
	return "Clicks checked while turned: [counts["client"]] followed the turned picture, [counts["flat"]] read a square one, [counts["same"]] could be either, [counts["neither"]] matched neither; [counts["moved"]] were sent somewhere else. Mode: [clicks]."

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
	var/list/choices = list("Follow the pod I am clamped to", "Test heading", "Clicks: auto", "Clicks: client", "Clicks: server", "Say what each click did: on/off", "Report click counts", "Off")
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
		if ("Say what each click did: on/off")
			orbit_map_turn.tell = !orbit_map_turn.tell
	to_chat(src, "<span class='notice'>Map turn on[isnull(orbit_map_turn.test_heading) ? ", following the pod you are clamped to" : ", test heading [orbit_map_turn.test_heading]"]. [orbit_map_turn.report()]</span>")
	orbit_sky_update(orbit_sunlit(), 0)

#undef ORBIT_MAP_TURN_TILE
#undef ORBIT_MAP_TURN_SPLIT
#undef ORBIT_MAP_TURN_POD_REACH
