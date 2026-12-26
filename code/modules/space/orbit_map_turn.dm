// ============================================================
// The nearby map turns around the crew (docs/orbit-drift.md, plan step 6)
// ------------------------------------------------------------
// Subtypes shared core /datum/map_turn (core/core/modules/free_view/map_turn.dm)
// for orbit-world pod riders and debug inspection, keeping pure orbit_map_turn_*
// helpers as thin wrappers over map_turn_* for existing callers and probes.
// ============================================================

#define ORBIT_MAP_TURN_TILE 32
#define ORBIT_MAP_TURN_POD_REACH 3 // Tiles a pod's 160 px sprite and its drift offset can lie from its own tile.
#define ORBIT_MAP_TURN_BLEND 15    // Degrees of turn over which the pod is brought to the middle of the view.
#define ORBIT_MAP_TURN_SWEEP 2     // Deciseconds between rider appearance checks.
#define ORBIT_MAP_TURN_SETTLE 1    // Deciseconds a grown view is given to reach the client before turning.
#define ORBIT_MAP_TURN_RIDER_DIR NORTH // The way the upright rider faces: the pod's forward, which is up the screen.

/client/var/tmp/datum/map_turn/orbit_map_turn = null
// The turn that was last made for this client, until it is deleted. Whoever nulls orbit_map_turn without deleting
// the datum (an operator setting the var) leaves a turn that still holds the view grown and the zoom fixed; the
// next sky update finds it here and deletes it (orbit_map_turn_tidy()).
/client/var/tmp/datum/map_turn/orbit_map_turn_made = null

// ---------------------------------------------------------------- pure geometry wrappers (core/modules/free_view/map_turn.dm)

/// Returns angle as whole degrees from -179 to 180.
/proc/orbit_map_turn_fold(angle)
	return map_turn_fold(angle)

/// Returns how far the map is drawn turned, in degrees clockwise, for a sky reference (orbit_sky_reference()).
/proc/orbit_map_turn_angle(list/ref)
	if (!islist(ref) || ref["mode"] != "pod")
		return 0
	return map_turn_fold(-ref["heading"])

/// Returns the transform of a plane turned angle degrees clockwise about (pivot_x, pivot_y), then moved (back_x, back_y).
/proc/orbit_map_turn_matrix(angle, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	return map_turn_matrix(angle, pivot_x, pivot_y, back_x, back_y)

/// Returns how much of a pod's offset from the middle the map is shifted by at angle.
/proc/orbit_map_turn_blend(angle)
	return map_turn_blend(angle, ORBIT_MAP_TURN_BLEND)

/// Returns the share of its pivot a map turned to angle is shifted by.
/proc/orbit_map_turn_share(angle, at_x, at_y, to_x, to_y)
	return map_turn_share(angle, at_x, at_y, to_x, to_y, ORBIT_MAP_TURN_BLEND)

/// Returns TRUE when a rider of a pod at heading, whose map is turned to angle and from degrees on the way there, is shown the pod upright.
/proc/orbit_map_turn_shows_upright(angle, from, heading)
	return angle == from && angle == map_turn_fold(-heading)

/// Returns where pod P is drawn from the middle of the view of an eye on turf eye, as list(pixels east, pixels north).
/proc/orbit_map_turn_pod_offset(turf/eye, obj/structure/orbit_pod/P, eye_x = 0, eye_y = 0)
	var/turf/T = istype(P) ? get_turf(P) : null
	if (!istype(eye) || !T || T.z != eye.z)
		return list(0, 0)
	return list((T.x - eye.x) * ORBIT_MAP_TURN_TILE + P.step_x - eye_x, (T.y - eye.y) * ORBIT_MAP_TURN_TILE + P.step_y - eye_y)

/// Returns the view that covers view turned to any angle, as "WxH", or null when past max.
/proc/orbit_map_turn_view(view, list/pane = null, squash = 1)
	return map_turn_grown_view(view, pane, squash)

/// Returns TRUE when views a and b are the same size, however each is written (7 is "15x15").
/proc/orbit_map_turn_same_view(a, b)
	return map_turn_same_view(a, b)

/// Returns the pixels a grown view adds on each side of view, as list(left and right, bottom and top).
/proc/orbit_map_turn_pad(view, grown)
	return map_turn_pad(view, grown)

/// Returns the zoom at which the map control shows view stretched to fit.
/proc/orbit_map_turn_zoom(view, size, drawn)
	return map_turn_zoom(view, size, drawn)

/// Returns the tiles the map pane of size ("WxH" pixels) shows when a tile is tile_px pixels wide.
/proc/orbit_map_turn_pane(size, tile_px)
	return map_turn_pane(size, tile_px)

/// Returns TRUE when view looks like one a map turn grew from seen.
/proc/orbit_map_turn_grown_from(view, seen)
	return map_turn_grown_from(view, seen)

/// Returns one word of a screen_loc moved in from its edge by pad pixels.
/proc/orbit_map_turn_loc_word(word, pad_x, pad_y)
	return map_turn_loc_word(word, pad_x, pad_y)

/// Returns screen_loc loc shifted in by (pad_x, pad_y) pixels for a grown view.
/proc/orbit_map_turn_loc_shift(loc, pad_x, pad_y)
	return map_turn_loc_shift(loc, pad_x, pad_y)

/// Returns screen_loc loc with its tile numbers moved by (dx, dy) tiles and kept inside view.
/proc/orbit_map_turn_loc_tiles(loc, dx, dy, view = null)
	return map_turn_loc_tiles(loc, dx, dy, view)

/// Returns the planes of the world scene, which all turn together.
/proc/orbit_map_turn_planes()
	return list(SPACE_PLANE, OPENSPACE_PLANE, OVER_OPENSPACE_PLANE, UNDERFLOOR_PLANE, FLOOR_PLANE, GAME_PLANE, ROOF_PLANE, LIGHTING_PLANE, LIGHTING_MASK_PLANE, STOREY_DARK_PLANE, CONCERT_LIGHT_PLANE, CHAT_PLANE)

/// Returns what lies under screen pixel (sx, sy) as list(dx, dy, icon_x, icon_y).
/proc/orbit_map_turn_tile(sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	return map_turn_tile(sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)

/// Returns TRUE when tile offset (dx, dy) from eye is sent for view.
/proc/orbit_map_turn_sent(dx, dy, view)
	return map_turn_sent(dx, dy, view)

/// Returns the turf under screen pixel (sx, sy) for an eye on turf eye, or null.
/proc/orbit_map_turn_turf(turf/eye, sx, sy, view, angle = 0, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	return map_turn_turf(eye, sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)

/// Returns TRUE when object, as the client reported it, can be what is drawn over turf T.
/proc/orbit_map_turn_near(atom/object, turf/T)
	if (!T || !object)
		return FALSE
	var/reach = istype(object, /obj/structure/orbit_pod) ? ORBIT_MAP_TURN_POD_REACH : 1
	return map_turn_near(object, T, reach)

/// Returns which picture the client resolved a click on: "client", "flat", "same", or "neither".
/proc/orbit_map_turn_verdict(atom/object, turf/seen, turf/flat)
	var/reach = istype(object, /obj/structure/orbit_pod) ? ORBIT_MAP_TURN_POD_REACH : 1
	return map_turn_verdict(object, seen, flat, reach)

/// Returns the top thing on T that viewer can point at.
/proc/orbit_map_turn_pick(mob/viewer, turf/T)
	var/obj/structure/orbit_pod/pod = istype(T) ? orbit_pod_hull_at(T) : null
	return map_turn_pick(viewer, T, pod ? list(pod) : null)

/// Works one pointer event out for a viewer whose eye is on turf eye.
/proc/orbit_map_turn_resolve(mob/viewer, turf/eye, view, angle, clicks, cam_x, cam_y, atom/object, sx, sy, pivot_x = 0, pivot_y = 0, back_x = 0, back_y = 0)
	var/turf/seen = map_turn_turf(eye, sx, sy, view, angle, cam_x, cam_y, pivot_x, pivot_y, back_x, back_y)
	var/obj/structure/orbit_pod/pod = seen ? orbit_pod_hull_at(seen) : null
	var/reach = istype(object, /obj/structure/orbit_pod) ? ORBIT_MAP_TURN_POD_REACH : 1
	return map_turn_resolve(viewer, eye, view, angle, clicks, cam_x, cam_y, object, sx, sy, pivot_x, pivot_y, back_x, back_y, reach, pod ? list(pod) : null)

// ---------------------------------------------------------------- one client's orbit map turn

/datum/orbit_map_turn
	parent_type = /datum/map_turn
	var/test_heading = null  // A heading to pretend a pod has, or null to follow the real one.
	var/tell = TRUE          // Say in chat what each click did.
	var/swing_timer = null   // Runs out when the turn over time in hand ends, to show the pod upright from then.
	var/image/pod_image = null
	var/pod_mode = "image"
	var/image/rider_image = null
	var/rider_look = null    // The mob's appearance the image was last made from.
	var/rider_timer = null   // Looks for a new appearance while the image is shown.
	var/rider_mode = TRUE    // FALSE: the rider's own sprite, turned with the map, as before.
	var/auto = FALSE         // Made for a pod's rider (orbit_map_turn_rider()), not by the debug verb: dropped when they let go.

/datum/orbit_map_turn/New(client/C)
	if (C && C.orbit_map_turn_made && C.orbit_map_turn_made != src && !QDELETED(C.orbit_map_turn_made))
		qdel(C.orbit_map_turn_made)
	..()
	if (C)
		C.orbit_map_turn_made = src

/datum/orbit_map_turn/Destroy()
	show_pod(null)
	show_rider(null, null)
	if (swing_timer)
		deltimer(swing_timer)
		swing_timer = null
	var/client/C = owner
	. = ..()
	if (C)
		if (C.orbit_map_turn == src)
			C.orbit_map_turn = null
		if (C.orbit_map_turn_made == src)
			C.orbit_map_turn_made = null

/datum/orbit_map_turn/turned_planes()
	return orbit_map_turn_planes()

/datum/orbit_map_turn/existing_plane_master(mob/M, plane_num)
	var/datum/hud/HUD = M ? M.hud_used : null
	var/obj/screen/P = HUD ? HUD.plane_masters["[plane_num]"] : null
	if (!P && plane_num == SPACE_PLANE && owner && owner.orbit_sky && !QDELETED(owner.orbit_sky.space_mask))
		P = owner.orbit_sky.space_mask
	return P

/datum/orbit_map_turn/configure_own_plane(atom/movable/map_turn_plane/P, plane_num)
	if (plane_num == CONCERT_LIGHT_PLANE)
		P.blend_mode = BLEND_ADD

/datum/orbit_map_turn/on_view_changing()
	if (owner)
		owner.hover_name_view_changed()

/datum/orbit_map_turn/on_lay_hud()
	var/mob/living/human/H = owner ? owner.mob : null
	if (istype(H) && H.hud_used && owner.prefs)
		H.apply_hud_layout()

/proc/orbit_map_turn_zoom_failed(client/C)
	if (C)
		to_chat(C, "<span class='warning'>Map turn: the map pane did not say how large it is, so the view is not grown and the corners stay empty.</span>")

/datum/orbit_map_turn/on_zoom_failed()
	orbit_map_turn_zoom_failed(owner)

/datum/orbit_map_turn/is_hud_tile_pinned(atom/movable/A)
	return A.hud_tile_pinned()

/datum/orbit_map_turn/extra_click_targets(turf/T)
	var/obj/structure/orbit_pod/pod = istype(T) ? orbit_pod_hull_at(T) : null
	return pod ? list(pod) : null

/datum/orbit_map_turn/click_reach(atom/object)
	return istype(object, /obj/structure/orbit_pod) ? ORBIT_MAP_TURN_POD_REACH : 1

/datum/orbit_map_turn/click_exempt(atom/object)
	return (pod_image && object == pod_image.loc) || (rider_image && object == rider_image.loc)

/datum/orbit_map_turn/on_waited(time)
	update(isnum(time) ? time : 0)

/datum/orbit_map_turn/shrink_view()
	var/had = !!grown_view
	..()
	if (had && owner)
		var/list/borders = orbit_map_turn_borders(owner.screen, owner.view)
		if (borders.len)
			to_chat(owner, "<span class='warning'>Map turn: with the view back at [owner.view] these screen objects lie past it, and the map is drawn smaller for them: [jointext(borders, "; ")].</span>")

/// Returns where the pod M is clamped to is drawn from the middle of the view and where the turn leaves it, as list(pixels east, pixels north, east, north).
/datum/orbit_map_turn/proc/pod_at(mob/M)
	if (centre == "middle" || !owner || !M)
		return list(0, 0, 0, 0)
	var/list/E = eye_step()
	var/list/at = orbit_map_turn_pod_offset(get_turf(owner.eye), M.buckled, centre == "eye" ? E[1] : 0, centre == "eye" ? E[2] : 0)
	if (centre == "scroll" && istype(M.buckled, /obj/structure/orbit_pod))
		return list(at[1], at[2], E[1], E[2])
	if (centre == "tile")
		return list(at[1], at[2], at[1], at[2])
	return list(at[1], at[2], 0, 0)

/// Brings the turned map up to date for the owner, turning over time deciseconds.
/datum/orbit_map_turn/proc/update(time = 0)
	if (!owner)
		return
	var/mob/M = owner.mob
	var/want = 0
	var/list/ref = null
	var/datum/root_tree_presenter/trees = owner.root_tree_presenter
	if (M && !(trees && trees.scene_active) && !owner.hud_edit_mode)
		ref = orbit_sky_reference(M)
		want = orbit_map_turn_angle(ref)
	hold = (islist(ref) && ref["mode"] == "pod")
	fit_view()
	if (want && !angle && !angle_now() && view_pending())
		if (isnull(wait_time))
			wait_time = time
		if (!wait_timer && (zoom == "held" || zoom == "fixed"))
			wait_timer = addtimer(CALLBACK(src, TYPE_PROC_REF(/datum/map_turn, waited)), ORBIT_MAP_TURN_SETTLE, TIMER_STOPPABLE)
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
		if (!swing_timer && turn_time > 0 && world.time < turn_start + turn_time)
			swing_timer = addtimer(CALLBACK(src, PROC_REF(swung)), turn_start + turn_time - world.time + 1, TIMER_STOPPABLE)
		P = null
	show_pod(P)
	show_rider(M, P)

/// The turn over time in hand has ended.
/datum/orbit_map_turn/proc/swung()
	swing_timer = null
	update(0)

// ---------------------------------------------------------------- the pod, upright

/// Shows the owner pod P upright whatever its heading, or with a null P stops doing so.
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
		pod_image.icon_state = P.icon_state
	var/own_x = pod_mode == "offset" ? P.pixel_x : 0
	var/own_y = pod_mode == "offset" ? P.pixel_y : 0
	if (pod_image.pixel_x != own_x || pod_image.pixel_y != own_y)
		pod_image.pixel_x = own_x
		pod_image.pixel_y = own_y

/// Returns where the upright image of a rider must be drawn from the rider's own place to stand on the middle of pod P.
/proc/orbit_map_turn_rider_offset(mob/M, obj/structure/orbit_pod/P)
	var/turf/at = M ? get_turf(M) : null
	var/turf/onto = P ? get_turf(P) : null
	if (!at || !onto || at.z != onto.z)
		return list(0, 0)
	return list((onto.x - at.x) * ORBIT_MAP_TURN_TILE + P.step_x - M.step_x - M.pixel_x - M.pixel_w, (onto.y - at.y) * ORBIT_MAP_TURN_TILE + P.step_y - M.step_y - M.pixel_y - M.pixel_z)

/// Shows the owner their own mob M upright on the middle of pod P, facing the pod's forward.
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
		rider_look = M.appearance
		rider_image.appearance = rider_look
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

/// Takes the rider's look again if it is another one now.
/datum/orbit_map_turn/proc/rider_look_again()
	var/mob/M = rider_image ? rider_image.loc : null
	if (!owner || !istype(M) || owner.mob != M || !pod_image || M.buckled != pod_image.loc)
		show_rider(null, null)
		if (owner)
			update(0)
		return
	if (rider_look != M.appearance)
		show_rider(M, pod_image.loc)

// ---------------------------------------------------------------- zoom tidy & click reporting

/// Lets go of a zoom the map turn fixed for client C, back to stretching to fit.
/proc/orbit_map_turn_zoom_back(client/C)
	map_turn_zoom_back(C, "mapwindow.map")

/// Puts right what a map turn that is gone, or no longer this client's, left behind.
/client/proc/orbit_map_turn_tidy()
	var/datum/map_turn/T = orbit_map_turn_made || map_turn_made
	if (T && (QDELETED(T) || T.owner != src))
		orbit_map_turn_made = null
		map_turn_made = null
		T = null
	if (orbit_map_turn && QDELETED(orbit_map_turn))
		orbit_map_turn = null
	if (map_turn && QDELETED(map_turn))
		map_turn = null
	if (T && T != orbit_map_turn && T != map_turn)
		qdel(T)
		T = null
	if (T || !view_shown)
		return
	if (map_turn_grown_from(view, view_shown))
		view = view_shown
	view_shown = null
	hover_name_view_changed()
	var/mob/living/human/H = mob
	if (istype(H) && H.hud_used && prefs)
		H.apply_hud_layout()
	if (view_zoom_held)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(orbit_map_turn_zoom_back), src), 2)

/datum/orbit_map_turn/click(atom/object, params, count = TRUE)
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
	var/list/P = params2list(params)
	P["icon-x"] = "[found["icon_x"]]"
	P["icon-y"] = "[found["icon_y"]]"
	return list(target, list2params(P))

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

/// Returns the screen objects in things that make the client add a border east or north of view (orbit_sky_spill()), as a list of lines.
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

/// Tells the owner how the map pane stands.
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
		var/wide = text2num(D[2]) * V[1] / V[2]
		shape = abs(wide - text2num(D[1])) <= V[1] ? "the view's own shape" : "not the view's shape (the view alone would be [round(wide)] wide): something adds a border"
	var/list/borders = orbit_map_turn_borders(C.screen, C.view)
	var/datum/orbit_map_turn/OT = istype(C.orbit_map_turn, /datum/orbit_map_turn) ? C.orbit_map_turn : null
	to_chat(C, "<span class='notice'>Map pane [got["size"]], map drawn at [got["view-size"]] ([shape]), zoom [got["zoom"]], icon size [got["icon-size"]], letterbox [got["letterbox"]]. View [V[1]]x[V[2]][C.view_shown ? ", shown [C.view_shown]" : ""]; [OT ? OT.view_name() : (C.orbit_map_turn ? "free view turn" : "no map turn")][C.view_zoom_held ? ", zoom held" : ""]. Screen objects past the view: [borders.len ? jointext(borders, "; ") : "none found"].</span>")

// ---------------------------------------------------------------- hooks

/// Brings this client's turned map up to date with its sky (called from orbit_sky_update()).
/client/proc/orbit_map_turn_update(time = 0)
	if (istype(orbit_map_turn, /datum/orbit_map_turn))
		var/datum/orbit_map_turn/T = orbit_map_turn
		T.update(time)

/// Returns the heading the prototype's test setting gives M to pretend a pod has, or null.
/proc/orbit_map_turn_test_heading(mob/M)
	if (!M || !M.client || !istype(M.client.orbit_map_turn, /datum/orbit_map_turn))
		return null
	var/datum/orbit_map_turn/T = M.client.orbit_map_turn
	return T.test_heading

/// Gives M's client the map turn while M is clamped to a pod on an orbit world, and drops a turn made this way once they let go.
/proc/orbit_map_turn_rider(mob/M)
	var/client/C = M ? M.client : null
	if (!C || !orbit_world())
		return
	var/datum/orbit_map_turn/T = istype(C.orbit_map_turn, /datum/orbit_map_turn) ? C.orbit_map_turn : null
	var/riding = isliving(M) && istype(M.buckled, /obj/structure/orbit_pod)
	if (riding && !T)
		T = new /datum/orbit_map_turn(C)
		T.auto = TRUE
		T.clicks = "client"
		T.tell = FALSE
		C.orbit_map_turn = T
		C.map_turn = T
	else if (!riding && T && T.auto)
		C.orbit_map_turn = null
		if (C.map_turn == T)
			C.map_turn = null
		qdel(T)

/// Sets rider M's turned map, and the sky with it when turned is set, to the pod as it is drawn this tick.
/proc/orbit_map_turn_follow(mob/M, turned = FALSE)
	orbit_map_turn_rider(M)
	var/client/C = M ? M.client : null
	if (!C || !istype(C.orbit_map_turn, /datum/orbit_map_turn))
		return
	if (turned)
		C.orbit_sky_update(orbit_sunlit(), 0)
	else
		var/datum/orbit_map_turn/T = C.orbit_map_turn
		T.update(0)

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
	var/datum/orbit_map_turn/T = istype(orbit_map_turn, /datum/orbit_map_turn) ? orbit_map_turn : null
	var/list/choices = list("Follow the pod I am clamped to", "Test heading", "Clicks: auto", "Clicks: client", "Clicks: server", "Turn about: the pod (camera on its tile)", "Turn about: the pod (camera follows offsets)", "Turn about: the pod (camera scrolls turned planes)", "Turn about: the middle of the view", "Grow the view while turned: on/off", "Upright pod: image", "Upright pod: image with its own offsets", "Upright pod: off", "Upright rider: on/off", "Say what each click did: on/off", "Report click counts", "Report the map pane", "Off")
	var/choice = player_input(src, "[T ? T.report() : "The map turn is off."]", "Orbit map turn (prototype)", null, "anything", choices, TRUE)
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
	var/datum/orbit_map_turn/T = istype(orbit_map_turn, /datum/orbit_map_turn) ? orbit_map_turn : null
	var/list/words = splittext(lowertext(trim("[command]")), " ")
	var/word = words.len ? words[1] : ""
	var/arg = words.len > 1 ? words[2] : ""
	if (word == "" || word == "help")
		. = "Commands: on, off, follow, heading N, clicks auto|client|server, about tile|eye|scroll|middle, grow, pod image|offset|off, rider, tell, report, pane. [T ? T.report() : "The map turn is off."]"
		to_chat(src, "<span class='notice'>[.]</span>")
		return
	if (word == "off")
		. = T ? T.report() : "The map turn was already off."
		if (T)
			qdel(T)
			orbit_map_turn = null
			if (map_turn == T)
				map_turn = null
		to_chat(src, "<span class='notice'>[.]</span>")
		orbit_sky_update(orbit_sunlit(), 0)
		orbit_map_turn_tell_pane(15)
		return
	var/list/known = list("on", "follow", "heading", "clicks", "about", "grow", "pod", "rider", "tell", "report", "pane")
	if (!(word in known))
		. = "Unknown map turn command \"[command]\". Type orbit-map-turn help."
		to_chat(src, "<span class='warning'>[.]</span>")
		return
	if (!T)
		T = new /datum/orbit_map_turn(src)
		orbit_map_turn = T
		map_turn = T
	switch (word)
		if ("follow")
			T.test_heading = null
		if ("heading")
			var/heading = text2num(arg)
			if (isnum(heading))
				T.test_heading = orbit_heading_normal(heading)
		if ("clicks")
			if (arg in list("auto", "client", "server"))
				T.clicks = arg
		if ("about")
			if (arg in list("tile", "eye", "scroll", "middle"))
				T.centre = arg
		if ("grow")
			T.grow = !T.grow
		if ("pod")
			if (arg in list("image", "offset", "off"))
				T.pod_mode = arg
		if ("rider")
			T.rider_mode = !T.rider_mode
		if ("tell")
			T.tell = !T.tell
		if ("pane")
			T.tell_pane()
	. = "Map turn on[isnull(T.test_heading) ? ", following the pod you are clamped to" : ", test heading [T.test_heading]"]. [T.report()]"
	to_chat(src, "<span class='notice'>[.]</span>")
	orbit_sky_update(orbit_sunlit(), 0)

#undef ORBIT_MAP_TURN_TILE
#undef ORBIT_MAP_TURN_POD_REACH
#undef ORBIT_MAP_TURN_BLEND
#undef ORBIT_MAP_TURN_SWEEP
#undef ORBIT_MAP_TURN_SETTLE
#undef ORBIT_MAP_TURN_RIDER_DIR

/// Returns TRUE for a HUD object laid out in tile numbers that should keep its place in the view the player sees when the view grows for a map turn. Things written in tile numbers by the pointer are left alone.
/atom/movable/proc/hud_tile_pinned()
	return FALSE

/obj/screen/orbit_panel/hud_tile_pinned()
	return TRUE
