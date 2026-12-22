// Squad camera: a small picture-in-picture inset in the corner of the screen
// that shows what a teammate's helmet camera sees. Anyone wearing a helmet
// camera can switch it on and off and step through the cameras on their side;
// the overwatch laptop (cmss13_overwatch.dm) stays the leaders' full-screen
// view.
//
// Cost: the inset never holds a turf, or anything else, in vis_contents (a
// turf shown that way is sent to the client again and again, see
// code/modules/multiz/open_air_view.dm). A few times a second the watched
// soldier's nine by seven tiles are copied as plain appearances into the
// overlays of one screen object, drawn at half scale. A picture that has not
// changed builds the same appearance and sends nothing.
//
// Layout: the holder's icon is the dark picture tube at full scale and every
// copied tile is inset into it (KEEP_TOGETHER with BLEND_INSET_OVERLAY), so a
// tall tree at the edge of the picture is cut off at the bezel. The bezel,
// the label bar and the buttons are separate screen objects at drawn size.
// Sprites: tests/sprites/create_squad_camera.py.
//
// Pop-out: the same screen objects can sit in a window of their own instead
// (the skin's squad_camera_window, whose map control is squad_camera_map), so
// the picture can live on another monitor as a multi-function display. There
// the picture is drawn at full scale and the window stretches it to its size.
// Nothing more is sent: it is the one picture, placed on another map control.

// Tiles shown each side of the watched soldier: nine wide, seven high.
#define SQUAD_CAMERA_HALF_W 4
#define SQUAD_CAMERA_HALF_H 3
// Deciseconds between pictures.
#define SQUAD_CAMERA_REFRESH 3
// The most things copied from one tile and into one picture.
#define SQUAD_CAMERA_TILE_CAP 10
#define SQUAD_CAMERA_PICTURE_CAP 220
// How black a fully dark tile is drawn (of 255): a camera still shows a little.
#define SQUAD_CAMERA_DARKEST 215
// A slightly washed-out, green-grey camera picture.
#define SQUAD_CAMERA_TINT list(0.74,0.10,0.08, 0.20,0.84,0.16, 0.06,0.08,0.70, 0.00,0.03,0.01)
// Characters of a name that fit the label bar beside the buttons: in the
// inset, and in the wider bar of the pop-out window.
#define SQUAD_CAMERA_LABEL_CHARS 16
#define SQUAD_CAMERA_WINDOW_LABEL_CHARS 30
// The pop-out window and its map control in interface/skin.dmf.
#define SQUAD_CAMERA_WINDOW "squad_camera_window"
#define SQUAD_CAMERA_MAP "squad_camera_map"

/mob/living/human/var/tmp/datum/squad_camera/squad_camera = null
// Whether this body last had the picture popped out into its own window, so
// the next time it is switched on it opens the same way.
/mob/living/human/var/tmp/squad_camera_popout = FALSE

/mob/living/human/persistence_runtime_var(key)
	return key == "squad_camera" || key == "squad_camera_popout" || ..()

//////////////////////////////////////////////////////////////////////////////
// WHO CAN WATCH WHOM
//////////////////////////////////////////////////////////////////////////////

/// Returns TRUE while somebody is playing this body and so has a screen for the inset.
/mob/living/human/proc/squad_camera_connected()
	return client != null

/// Returns TRUE when H can have the squad camera inset up: awake, in the body and wearing a helmet camera.
/proc/squad_camera_viewer_ok(mob/living/human/H)
	return istype(H) && !QDELETED(H) && H.squad_camera_connected() && H.stat == CONSCIOUS && H.has_helmet_camera()

// How close a teammate is to the viewer: their own fire team first, then their
// squad, then the rest of their side.
/// Returns the order group of teammate H for viewer: 1 fire team, 2 squad, 3 the rest of the side.
/proc/squad_camera_rank(mob/living/human/viewer, mob/living/human/H)
	if (viewer.same_fire_team(H))
		return 1
	if (team_round_active() && viewer.in_squad() && H.in_squad() && viewer.squad == H.squad)
		return 2
	return 3

/// Returns the helmet cameras viewer can watch, nearest teammates first and by name within each group.
/proc/squad_camera_feeds(mob/living/human/viewer)
	var/list/groups = list(list(), list(), list())
	for (var/mob/living/human/H in overwatch_feeds(viewer))
		var/list/group = groups[squad_camera_rank(viewer, H)]
		var/at = 1
		while (at <= group.len)
			var/mob/living/human/other = group[at]
			if (sorttext("[H.real_name]", "[other.real_name]") > 0)
				break
			at++
		group.Insert(at, H)
	return groups[1] + groups[2] + groups[3]

/// Returns the label text for the watched soldier: their name, cut to fit the bar.
/proc/squad_camera_label(mob/living/human/H, chars = SQUAD_CAMERA_LABEL_CHARS)
	var/label = "[H.real_name]"
	if (length(label) > chars)
		label = copytext(label, 1, chars + 1)
	return uppertext(label)

/// Returns the colour of the watched soldier's label: fire team yellow, squad colour, or plain.
/proc/squad_camera_label_colour(mob/living/human/viewer, mob/living/human/H)
	switch (squad_camera_rank(viewer, H))
		if (1)
			return "#ffd24a"
		if (2)
			return squad_colour_hex(H.squad) || "#d6e2d8"
	return "#d6e2d8"

//////////////////////////////////////////////////////////////////////////////
// THE PICTURE
//////////////////////////////////////////////////////////////////////////////

// A lighting overlay's colour matrix holds its four corners' light in rows 1,
// 5, 9 and 13 (red, green, blue each). Daylight is added on the client when
// the day and night tint is drawn there, so it is added back here.
/// Returns how black (0 to SQUAD_CAMERA_DARKEST) the camera draws turf T for its light.
/proc/squad_camera_shade(turf/T)
	var/atom/movable/lighting_overlay/O = T.lighting_overlay
	if (!O)
		return 0
	var/list/M = O.color
	if (!islist(M) || M.len < 15)
		return 0
	var/light = 0
	for (var/row in list(1, 5, 9, 13))
		light += max(M[row], M[row + 1], M[row + 2])
	light /= 4
	if (daylight_on_client())
		light += daylight_lum(T.get_window_coeff())
	return round((1 - min(1, max(0, light))) * SQUAD_CAMERA_DARKEST)

// Everything copied sits on the holder's own plane and keeps the layer it had
// on the map, so the parts of a person (clothes and held things carry layers
// of their own) still stack as they do there. Floors are layer 2 and what
// stands on them is higher, which is the order the map's planes give anyway.
/// Returns the layer a copy of A takes inside the picture, or 0 when A is not shown (roofs, weather, HUD).
/proc/squad_camera_layer(atom/A)
	if (A.plane != UNDERFLOOR_PLANE && A.plane != FLOOR_PLANE && A.plane != GAME_PLANE)
		return 0
	return max(0.01, creature_depth_true_layer(A))

/// Shows copy M of A although a limb rig (dancing.dm) hides A under pieces that a copy doesn't have.
/proc/squad_camera_show_body(mutable_appearance/M, atom/A)
	var/mob/living/human/H = A
	if (istype(H) && H.dance_rig)
		M.alpha = H.dance_rig.kept_alpha

/// Returns a copy of A's look for the picture, ox and oy pixels from the picture's bottom left corner.
/proc/squad_camera_copy(atom/A, ox, oy, layer)
	// An overlay forgets the way A faces and faces south, as the holder does, unless image() is given the direction.
	var/mutable_appearance/M = new(A.dir == SOUTH ? A : image(A, dir = A.dir))
	// A creature drawn through depth images (creature_depth.dm) must still draw in the picture.
	if (ismob(A) && A:creature_depth_hidden)
		M.render_target = null
	squad_camera_show_body(M, A)
	M.plane = FLOAT_PLANE
	M.invisibility = 0 // things on a storey carry its hide level
	M.layer = layer
	M.pixel_x += ox
	M.pixel_y += oy
	M.blend_mode = BLEND_INSET_OVERLAY
	M.appearance_flags &= ~KEEP_APART
	return M

// What the wearer can see from where they stand: view() leaves out what is
// behind walls and what is too dark for them, so the camera shows no more than
// its wearer could.
/// Returns the picture of the tiles round center as a list of appearances.
/proc/squad_camera_picture(atom/center)
	var/list/L = list()
	var/turf/C = get_turf(center)
	if (!C)
		return L
	var/atom/from = isturf(center.loc) ? center : C
	var/copied = 0
	var/mutable_appearance/shade_base = new
	shade_base.icon = 'icons/mob/screen/squad_camera_tile.dmi'
	shade_base.icon_state = "shade"
	// A wearer upstairs or in a cellar: their own storey, as they see it (storey_sight_filter.dm).
	var/storey = ismovable(center) ? storey_of(center) : 0
	var/see_level = 0
	var/list/hidden = null
	var/list/walled = null
	if (storey)
		see_level = storey_eye_see_level(center)
		hidden = storey_view_hidden(null, C, storey, storey_eye_earth_bound(center), SQUAD_CAMERA_HALF_W, see_level)
		if (ishuman(center))
			var/mob/living/human/H = center
			walled = H.loft_walls_hidden_turfs(SQUAD_CAMERA_HALF_W, SQUAD_CAMERA_HALF_H)
	for (var/turf/T in view(SQUAD_CAMERA_HALF_W, from))
		if (walled && (T in walled))
			continue
		var/dy = T.y - C.y
		if (dy < -SQUAD_CAMERA_HALF_H || dy > SQUAD_CAMERA_HALF_H)
			continue
		var/ox = (T.x - C.x + SQUAD_CAMERA_HALF_W) * world.icon_size
		var/oy = (dy + SQUAD_CAMERA_HALF_H) * world.icon_size
		var/turf_layer = squad_camera_layer(T)
		if (turf_layer)
			L += squad_camera_copy(T, ox, oy, turf_layer)
		var/here = 0
		for (var/atom/movable/A in T) // any storey: see_level and the hidden list leave out other storeys
			if (A.invisibility > see_level || (hidden && hidden[A]) || A.loc != T || (!A.icon && !length(A.overlays)))
				continue
			var/layer = squad_camera_layer(A)
			if (!layer)
				continue
			if (++here > SQUAD_CAMERA_TILE_CAP || ++copied > SQUAD_CAMERA_PICTURE_CAP)
				break
			L += squad_camera_copy(A, ox + A.step_x, oy + A.step_y, layer)
		var/dark = squad_camera_shade(T)
		if (dark)
			var/mutable_appearance/S = new(shade_base)
			S.alpha = dark
			S.pixel_x = ox
			S.pixel_y = oy
			S.layer = 900
			S.blend_mode = BLEND_INSET_OVERLAY
			L += S
	return L

//////////////////////////////////////////////////////////////////////////////
// THE INSET'S SCREEN OBJECTS. The view is fifteen tiles; the inset keeps four
// pixels from the top and right edges whatever the view's size.
//////////////////////////////////////////////////////////////////////////////

/obj/screen/squad_camera
	icon = 'icons/mob/screen/squad_camera.dmi'
	var/tmp/datum/squad_camera/camera = null

/obj/screen/squad_camera/Destroy()
	camera = null
	return ..()

// The picture: the tube at full scale (288x224), drawn at half scale about
// its centre, which leaves it 144x112 with its corner 72,56 in.
/obj/screen/squad_camera/feed
	name = "squad camera"
	icon = 'icons/mob/screen/squad_camera_backdrop.dmi'
	icon_state = "backdrop"
	screen_loc = "EAST-6:4,NORTH-5:20"
	appearance_flags = KEEP_TOGETHER
	color = SQUAD_CAMERA_TINT
	mouse_opacity = 0
	// Under every layer a copied tile can have, so the tube is the bottom of
	// its own picture. Full-screen effects (pain, blacking out) draw over it.
	layer = 0.005

/obj/screen/squad_camera/feed/New()
	..()
	transform = matrix(0.5, 0, 0, 0, 0.5, 0)

// The bezel and label bar. Clicking the picture steps to the next camera.
/obj/screen/squad_camera/frame
	name = "squad camera"
	icon_state = "frame"
	screen_loc = "EAST-4:12,NORTH-4:28"
	layer = 20.1
	mouse_opacity = 2
	maptext_x = 4
	maptext_y = 3
	maptext_width = 72
	maptext_height = 12

/obj/screen/squad_camera/frame/Click()
	if (camera && usr == camera.viewer)
		camera.step_feed(1)

/obj/screen/squad_camera/button
	icon = 'icons/mob/screen/squad_camera_buttons.dmi'
	layer = 20.2
	var/turn = 0

/obj/screen/squad_camera/button/Click()
	if (!camera || usr != camera.viewer)
		return
	if (turn)
		camera.step_feed(turn)
	else
		camera.close("You switch the squad camera off.")

// Pops the picture out into its own window, or puts it back in the corner.
/obj/screen/squad_camera/button/window
	name = "pop the squad camera out into its own window"
	icon_state = "popout"
	screen_loc = "EAST-2:26,NORTH-4:28"

/obj/screen/squad_camera/button/window/Click()
	if (camera && usr == camera.viewer)
		camera.set_popout(!camera.popout)

// The floor of the pop-out window: nine tiles by eight, the bottom row being
// the label bar. It gives the window's map its size, and a click on the
// picture lands on it (the picture itself takes no clicks).
/obj/screen/squad_camera/pane
	name = "squad camera"
	icon = 'icons/mob/screen/squad_camera_tile.dmi'
	icon_state = "pane"
	screen_loc = null
	layer = 0.001
	mouse_opacity = 2

/obj/screen/squad_camera/pane/Click()
	if (camera && usr == camera.viewer)
		camera.step_feed(1)

/obj/screen/squad_camera/button/prev
	name = "previous camera"
	icon_state = "prev"
	screen_loc = "EAST-1:10,NORTH-4:28"
	turn = -1

/obj/screen/squad_camera/button/next
	name = "next camera"
	icon_state = "next"
	screen_loc = "EAST-1:26,NORTH-4:28"
	turn = 1

/obj/screen/squad_camera/button/close
	name = "switch the squad camera off"
	icon_state = "close"
	screen_loc = "EAST:10,NORTH-4:28"

//////////////////////////////////////////////////////////////////////////////
// THE CAMERA: one per viewer while their inset is up.
//////////////////////////////////////////////////////////////////////////////

/datum/squad_camera
	var/mob/living/human/viewer = null
	// Whose helmet camera is shown; null while there is no signal.
	var/mob/living/human/target = null
	var/obj/screen/squad_camera/feed/feed = null // owned
	var/obj/screen/squad_camera/frame/frame = null // owned
	var/obj/screen/squad_camera/pane/pane = null // owned
	var/obj/screen/squad_camera/button/window/window_button = null // owned
	var/list/parts = null
	// TRUE while the picture sits in its own window instead of the corner inset.
	var/popout = FALSE
	var/client/shown_to = null
	var/timer = null

/datum/squad_camera/New(mob/living/human/H)
	// Built with nobody to show it to (a bare construction check): stay empty.
	if (!istype(H))
		return
	viewer = H
	feed = new
	frame = new
	pane = new
	window_button = new
	parts = list(feed, frame, pane, window_button, new /obj/screen/squad_camera/button/prev, new /obj/screen/squad_camera/button/next, new /obj/screen/squad_camera/button/close)
	for (var/obj/screen/squad_camera/S in parts)
		S.camera = src
		S.parentmob = H
	H.squad_camera = src
	popout = H.squad_camera_popout
	lay_out()
	var/list/feeds = squad_camera_feeds(H)
	if (feeds.len)
		target = feeds[1]
	tick()
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), SQUAD_CAMERA_REFRESH, TIMER_LOOP | TIMER_STOPPABLE)

/datum/squad_camera/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	if (shown_to)
		shown_to.screen -= parts
		if (popout)
			popout = FALSE
			winset(shown_to, SQUAD_CAMERA_WINDOW, "is-visible=false")
		shown_to = null
	if (viewer && viewer.squad_camera == src)
		viewer.squad_camera = null
	viewer = null
	target = null
	feed = null
	frame = null
	pane = null
	window_button = null
	for (var/obj/screen/squad_camera/S in parts)
		qdel(S)
	parts = null
	return ..()

/// Switches the inset off, telling the viewer why.
/datum/squad_camera/proc/close(message)
	if (message && viewer)
		to_chat(viewer, SPAN_NOTICE(message))
	qdel(src)

/// Puts the inset on the viewer's screen, again after their client changed.
/datum/squad_camera/proc/show()
	var/client/C = viewer.client
	if (shown_to == C)
		return
	if (shown_to)
		shown_to.screen -= parts
		if (popout)
			winset(shown_to, SQUAD_CAMERA_WINDOW, "is-visible=false")
	shown_to = C
	if (C)
		C.screen |= parts
		if (popout)
			winset(C, SQUAD_CAMERA_WINDOW, "is-visible=true")

// Inset: the half-scale picture, bezel and buttons in the corner of the main
// map. Window: the picture at full scale from the second row up, with the
// label and buttons on the bottom row; the window's map stretches to fit.
/// Places every part for the inset or for the pop-out window.
/datum/squad_camera/proc/lay_out()
	for (var/obj/screen/squad_camera/S in parts)
		S.screen_loc = initial(S.screen_loc)
	window_button.icon_state = popout ? "popin" : "popout"
	window_button.name = popout ? "put the squad camera back in the corner" : initial(window_button.name)
	if (!popout)
		feed.transform = matrix(0.5, 0, 0, 0, 0.5, 0)
		frame.icon = initial(frame.icon)
		frame.mouse_opacity = initial(frame.mouse_opacity)
		frame.maptext_x = initial(frame.maptext_x)
		frame.maptext_y = initial(frame.maptext_y)
		frame.maptext_width = initial(frame.maptext_width)
		return
	feed.transform = null
	feed.screen_loc = "[SQUAD_CAMERA_MAP]:1,2"
	pane.screen_loc = "[SQUAD_CAMERA_MAP]:1,1 to 9,8"
	// The bezel is drawn for the half-scale inset; the window is its own frame.
	frame.icon = null
	frame.mouse_opacity = 0
	frame.screen_loc = "[SQUAD_CAMERA_MAP]:1,1"
	frame.maptext_x = 6
	frame.maptext_y = 9
	frame.maptext_width = 200
	var/at = 220
	for (var/obj/screen/squad_camera/button/B in parts)
		B.screen_loc = "[SQUAD_CAMERA_MAP]:[1 + round(at / 32)]:[at % 32],1:8"
		at += 16

/// Moves the picture into its own window (TRUE) or back into the corner inset (FALSE).
/datum/squad_camera/proc/set_popout(on)
	on = on ? TRUE : FALSE
	if (popout == on)
		return
	popout = on
	if (viewer)
		viewer.squad_camera_popout = on
	lay_out()
	if (shown_to)
		winset(shown_to, SQUAD_CAMERA_WINDOW, "is-visible=[on ? "true" : "false"]")
	draw()

/// Steps to the next (1) or previous (-1) helmet camera, wrapping round.
/datum/squad_camera/proc/step_feed(turn = 1)
	var/list/feeds = squad_camera_feeds(viewer)
	if (!feeds.len)
		target = null
	else
		var/at = feeds.Find(target)
		if (!at)
			target = feeds[turn < 0 ? feeds.len : 1]
		else
			at += turn
			if (at > feeds.len)
				at = 1
			else if (at < 1)
				at = feeds.len
			target = feeds[at]
	draw()
	return target

// Each picture: the inset goes away with its viewer's camera or senses; a
// camera that stops answering hands over to the next one, or to static.
/// Refreshes the inset, or closes it when its viewer can no longer watch.
/datum/squad_camera/proc/tick()
	if (QDELETED(src))
		return
	if (!viewer || QDELETED(viewer) || !viewer.squad_camera_connected())
		close()
		return
	if (!squad_camera_viewer_ok(viewer))
		close("The squad camera goes dark.")
		return
	show()
	if (!overwatch_feed_ok(viewer, target))
		var/list/feeds = squad_camera_feeds(viewer)
		target = feeds.len ? feeds[1] : null
	draw()

/// Draws the watched soldier's picture and name, or static when there is nobody to watch.
/datum/squad_camera/proc/draw()
	var/label
	if (target)
		feed.overlays = squad_camera_picture(target)
		frame.icon_state = "frame"
		label = "<span style='color:[squad_camera_label_colour(viewer, target)]'>[html_encode(squad_camera_label(target, popout ? SQUAD_CAMERA_WINDOW_LABEL_CHARS : SQUAD_CAMERA_LABEL_CHARS))]</span>"
	else
		feed.overlays = null
		frame.icon_state = "frame_static"
		label = "<span style='color:#d6e2d8'>NO CAMERAS</span>"
	label = "<span style='font-size:6pt;vertical-align:bottom'>[label]</span>"
	if (frame.maptext != label)
		frame.maptext = label

//////////////////////////////////////////////////////////////////////////////
// SWITCHING IT ON AND OFF
//////////////////////////////////////////////////////////////////////////////

/// Switches this mob's squad camera inset on or off. Returns TRUE when it is on afterwards.
/mob/living/human/proc/toggle_squad_camera()
	if (squad_camera)
		squad_camera.close("You switch the squad camera off.")
		return FALSE
	if (!has_helmet_camera())
		to_chat(src, SPAN_WARNING("You need a helmet camera on the hat or helmet you are wearing."))
		return FALSE
	if (!squad_camera_viewer_ok(src))
		return FALSE
	new /datum/squad_camera(src)
	if (squad_camera.target)
		to_chat(src, SPAN_NOTICE("Squad camera on: [squad_camera.target.real_name]. Click the picture or the arrows to change camera; the window button pops it out into its own window."))
	else
		to_chat(src, SPAN_NOTICE("Squad camera on. Nobody else on your side is wearing a helmet camera yet."))
	return TRUE

// Both verbs belong to the headgear with the camera, so they are only listed
// while it is carried (helmet_camera_verbs() in cmss13_overwatch.dm).
/// Verb that switches the wearer's squad camera inset on or off.
/obj/item/clothing/head/proc/squad_camera_verb()
	set name = "Squad Camera"
	set category = "IC"
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS)
		return
	if (H.head != src)
		to_chat(H, SPAN_WARNING("Put \the [src] on first."))
		return
	H.toggle_squad_camera()

/// Verb that steps the wearer's squad camera to the next teammate, switching it on first.
/obj/item/clothing/head/proc/squad_camera_next_verb()
	set name = "Next Squad Camera"
	set category = "IC"
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS)
		return
	if (H.head != src)
		to_chat(H, SPAN_WARNING("Put \the [src] on first."))
		return
	if (!H.squad_camera)
		H.toggle_squad_camera()
		return
	H.squad_camera.step_feed(1)

/// Verb that pops the wearer's squad camera out into its own window or puts it back, switching it on first.
/obj/item/clothing/head/proc/squad_camera_window_verb()
	set name = "Squad Camera Window"
	set category = "IC"
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS)
		return
	if (H.head != src)
		to_chat(H, SPAN_WARNING("Put \the [src] on first."))
		return
	if (!H.squad_camera)
		H.squad_camera_popout = TRUE
		H.toggle_squad_camera()
		return
	H.squad_camera.set_popout(!H.squad_camera.popout)

// The skin calls this when the player closes the pop-out window themselves.
/client/verb/squad_camera_window_closed()
	set hidden = TRUE
	set name = ".squad_camera_window_closed"
	var/mob/living/human/H = mob
	if (istype(H) && H.squad_camera && H.squad_camera.popout)
		H.squad_camera.close("You switch the squad camera off.")

#undef SQUAD_CAMERA_HALF_W
#undef SQUAD_CAMERA_HALF_H
#undef SQUAD_CAMERA_REFRESH
#undef SQUAD_CAMERA_TILE_CAP
#undef SQUAD_CAMERA_PICTURE_CAP
#undef SQUAD_CAMERA_DARKEST
#undef SQUAD_CAMERA_TINT
#undef SQUAD_CAMERA_LABEL_CHARS
#undef SQUAD_CAMERA_WINDOW_LABEL_CHARS
#undef SQUAD_CAMERA_WINDOW
#undef SQUAD_CAMERA_MAP
