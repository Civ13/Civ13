// Side view: a small inset that shows the land and buildings round the player
// as if looked at from the side, so the height of a hill and the storeys of a
// house can be seen. Off unless the player turns it on in their preferences or
// with the Side View verb; while it is off nothing runs and nothing is sent.
//
// The picture starts at the player's own row of tiles and goes back from there
// the way it looks. Each tile's ground is drawn at its height
// (terrain_height.dm), walls stand one storey tall, and upper storeys and roofs
// are stacked on top. Nearer rows cover farther ones. Farther rows are drawn
// smaller, closing in on a point at the height of a person's eye, and fade
// smoothly into the sky.
//
// What it may show: only tiles in the player's own view, without those behind
// a hill or a loft wall. People and things are drawn only on storeys the player
// can see already. For other storeys only floors, walls and roofs are drawn.
//
// Cost: the ground, walls and roofs are worked out again only when the player
// has moved, turned the picture or sees other tiles, and every few seconds in
// case something was built. People and things are copied once a second. Nothing
// is redrawn for a player who has been away from the keyboard for a while. Like the squad camera
// (squad_camera.dm) the picture is a list of appearances in one screen object's
// overlays, never vis_contents.
//
// Pop-out: the picture can sit in a window of its own (side_view_window in
// interface/skin.dmf), as the squad camera's does.
// Sprites: tests/sprites/create_side_view.py. See docs/side-view.md.

// What this and the 2.5D view (tilted_view.dm) share is in code/__defines/side_view.dm.

// Tiles looked at each side of the player (farther rows are smaller, so more of
// them fit), rows behind them, and the picture's height.
#define SIDE_VIEW_REACH 10
#define SIDE_VIEW_DEPTH 7
#define SIDE_VIEW_HIGH 224
// Where the player's own ground is drawn, from the bottom.
#define SIDE_VIEW_GROUND 70
#define SIDE_VIEW_THINGS 120
// Deciseconds between looks at whether to redraw, between copies of the people
// and things, and between fresh looks at the ground and buildings.
#define SIDE_VIEW_CHECK 5
#define SIDE_VIEW_REDRAW 10
#define SIDE_VIEW_REBUILD 50
// Deciseconds the floor heights of buildings are kept, and the most tiles taken as one building.
#define SIDE_VIEW_LEVELS_KEPT 300
#define SIDE_VIEW_BUILDING 1000
// Someone who has touched nothing for this long gets no new pictures until they do.
#define SIDE_VIEW_AWAY 1200
#define SIDE_VIEW_HAZE 26
// Someone on a tile lit less than this is lost in the dark.
#define SIDE_VIEW_DARK 0.3
// How much smaller each farther row is, and the height everything closes in on.
#define SIDE_VIEW_SHRINK 0.05
#define SIDE_VIEW_EYE (SIDE_VIEW_GROUND + 60)
// The pop-out window and its map control in interface/skin.dmf.
#define SIDE_VIEW_WINDOW "side_view_window"
#define SIDE_VIEW_MAP "side_view_map"
#define SIDE_VIEW_KEY "SIDE_VIEW"

/datum/client_preference/side_view
	description = "Side view of the land and buildings"
	key = SIDE_VIEW_KEY
	enabled_by_default = FALSE
	enabled_description = "On"
	disabled_description = "Off"

/datum/client_preference/side_view/toggled(mob/preference_mob, enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.side_view_sync()

/client/var/tmp/datum/side_view/side_view = null
// Whether the picture was last in its own window, so it opens the same way again.
/client/var/tmp/side_view_popout = FALSE
// Whether the picture is seen from above at an angle (the 2.5D view) and not from the side.
/client/var/tmp/side_view_tilted = FALSE

/// Starts or stops this client's side view to match their preference and the body they are in.
/client/proc/side_view_sync()
	var/on = isliving(mob) && is_preference_enabled(SIDE_VIEW_KEY)
	if (side_view && (!on || side_view.viewer != mob))
		qdel(side_view)
	if (on && !side_view)
		var/kind = side_view_tilted ? /datum/side_view/tilted : /datum/side_view
		side_view = new kind(mob, src)

/// Called at each login: the new body's screen starts empty, so the picture is made again.
/client/proc/side_view_login()
	if (side_view)
		qdel(side_view)
	side_view_sync()

/// Turns the side view preference on or off, which starts or stops the picture.
/client/proc/side_view_set(on)
	if (!prefs)
		return
	set_preference(SIDE_VIEW_KEY, on)
	side_view_sync()

/mob/living/human/verb/side_view_verb()
	set name = "Side View"
	set category = "OOC"
	set desc = "Turn the side view of the land and buildings around you on or off."
	if (!client)
		return
	var/on = !client.is_preference_enabled(SIDE_VIEW_KEY)
	client.side_view_set(on)
	to_chat(src, SPAN_NOTICE("Side view [on ? "on. Its arrow turns it to look another way, and its window button moves it into a window of its own" : "off"]."))

// The skin calls this when the player closes the pop-out window themselves.
/client/verb/side_view_window_closed()
	set hidden = TRUE
	set name = ".side_view_window_closed"
	if (side_view && side_view.popout)
		side_view_popout = FALSE
		side_view_set(FALSE)

//////////////////////////////////////////////////////////////////////////////
// THE SCREEN OBJECTS. The inset keeps four pixels from the top and left edges
// of the view, across from the squad camera.
//////////////////////////////////////////////////////////////////////////////

/obj/screen/side_view
	name = "side view"
	mouse_opacity = 0
	layer = 20.1
	var/tmp/datum/side_view/view = null

/obj/screen/side_view/Destroy()
	view = null
	return ..()

// The picture at full scale, drawn at half size in the inset. The whole of it
// must fit in the view before it is made smaller, or the game view grows.
/obj/screen/side_view/picture
	icon = 'icons/mob/screen/side_view_backdrop.dmi'
	icon_state = "backdrop"
	screen_loc = "WEST,NORTH-6"
	appearance_flags = KEEP_TOGETHER
	// Full-screen effects (pain, blacking out) draw over it, as over the squad camera.
	layer = 0.005

/obj/screen/side_view/frame
	icon = 'icons/mob/screen/side_view_frame.dmi'
	icon_state = "frame"
	screen_loc = "WEST:4,NORTH-3:12"
	maptext_x = 6
	maptext_y = 3
	maptext_width = 120
	maptext_height = 14

/obj/screen/side_view/button
	icon = 'icons/mob/screen/squad_camera_buttons.dmi'
	mouse_opacity = 1
	layer = 20.2

/obj/screen/side_view/button/turn
	name = "look from the next side"
	icon_state = "next"
	screen_loc = "WEST+6:2,NORTH:9"

/obj/screen/side_view/button/turn/Click()
	if (view && usr == view.viewer)
		view.turn_view()

/obj/screen/side_view/button/window
	name = "move the side view into its own window"
	icon_state = "popout"
	screen_loc = "WEST+6:18,NORTH:9"

/obj/screen/side_view/button/window/Click()
	if (view && usr == view.viewer)
		view.set_popout(!view.popout)

/obj/screen/side_view/button/tilt
	name = "look from above at an angle"
	icon = 'icons/mob/screen/side_view_buttons.dmi'
	icon_state = "tilt"
	screen_loc = "WEST+5:18,NORTH:9"

/obj/screen/side_view/button/tilt/Click()
	if (!view || usr != view.viewer || !usr.client)
		return
	var/client/C = usr.client
	var/look = view.look
	C.side_view_tilted = !C.side_view_tilted
	qdel(view)
	C.side_view_sync()
	if (C.side_view)
		C.side_view.look_to(look)

/obj/screen/side_view/button/close
	name = "turn the side view off"
	icon_state = "close"
	screen_loc = "WEST+7:2,NORTH:9"

/obj/screen/side_view/button/close/Click()
	if (view && usr == view.viewer && usr.client)
		usr.client.side_view_set(FALSE)

//////////////////////////////////////////////////////////////////////////////
// THE VIEW: one per client while they have it on.
//////////////////////////////////////////////////////////////////////////////

/datum/side_view
	var/mob/living/viewer = null // holder
	var/client/shown_to = null
	/// The way the picture looks: NORTH, SOUTH, EAST or WEST.
	var/look = NORTH
	var/popout = FALSE
	/// The picture's height in pixels, a whole number of tiles, and the sheets of its backdrop and of the inset's frame.
	var/high = SIDE_VIEW_HIGH
	var/backdrop = 'icons/mob/screen/side_view_backdrop.dmi'
	var/edge = 'icons/mob/screen/side_view_frame.dmi'
	var/obj/screen/side_view/picture/screen = null // owned
	var/obj/screen/side_view/frame/frame = null // owned
	var/obj/screen/side_view/button/window/window_button = null // owned
	var/list/parts = null
	var/timer = null
	var/tmp/drawn_at = 0
	var/tmp/drawn_key = null
	/// The ground and buildings as last worked out, and what they were worked out from.
	var/tmp/list/shell = null
	var/tmp/shell_key = null
	var/tmp/shell_at = 0
	var/tmp/list/shell_seen = null
	/// The tiles in the picture: list(turf, x, y, layer base, hidden below, light, zoom).
	var/tmp/list/tiles = null
	/// How large the row being drawn is, 1 for the player's own.
	var/tmp/zoom = 1
	/// How bright the day is, for the sky and for land out of sight.
	var/tmp/daylight = 1
	/// The height each building stands at: tile = level, or -1 for a tile with no building.
	var/tmp/list/levels = null
	var/tmp/levels_at = 0
	/// The building each tile belongs to: tile = the tile it was first met at.
	var/tmp/list/buildings = null
	/// Level ground gathered so far: list(x, width, y, colour, layer base, row, light, rise).
	var/tmp/list/ground_run = null
	/// People and things in the last picture.
	var/tmp/copied = 0

/datum/side_view/New(mob/living/M, client/C)
	// Built with nobody to show it to (a bare construction check): stay empty.
	if (!istype(M))
		return
	viewer = M
	screen = new
	frame = new
	window_button = new
	parts = list(screen, frame, new /obj/screen/side_view/button/tilt, new /obj/screen/side_view/button/turn, window_button, new /obj/screen/side_view/button/close)
	for (var/obj/screen/side_view/S in parts)
		S.view = src
		S.parentmob = M
	if (C)
		popout = C.side_view_popout
	lay_out()
	if (!C)
		return
	shown_to = C
	C.screen |= parts
	if (popout)
		winset(C, SIDE_VIEW_WINDOW, "is-visible=true")
	tick()
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), SIDE_VIEW_CHECK, TIMER_LOOP | TIMER_STOPPABLE)

/datum/side_view/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	if (shown_to)
		shown_to.screen -= parts
		if (popout)
			popout = FALSE
			winset(shown_to, SIDE_VIEW_WINDOW, "is-visible=false")
		if (shown_to.side_view == src)
			shown_to.side_view = null
		shown_to = null
	screen = null
	frame = null
	window_button = null
	for (var/obj/screen/side_view/S in parts)
		qdel(S)
	parts = null
	viewer = null
	shell = null
	shell_seen = null
	tiles = null
	levels = null
	buildings = null
	return ..()

/// Places every part for the inset or for the pop-out window.
/datum/side_view/proc/lay_out()
	for (var/obj/screen/side_view/S in parts)
		S.screen_loc = initial(S.screen_loc)
	window_button.icon_state = popout ? "popin" : "popout"
	window_button.name = popout ? "put the side view back in the corner" : initial(window_button.name)
	screen.icon = backdrop
	frame.icon = popout ? null : edge
	if (popout)
		screen.transform = null
		screen.screen_loc = "[SIDE_VIEW_MAP]:1,1"
		frame.screen_loc = "[SIDE_VIEW_MAP]:1,1"
		var/at = -6
		for (var/obj/screen/side_view/button/B in parts)
			B.screen_loc = "[SIDE_VIEW_MAP]:14:[at],[high / 32]:12"
			at += 16
	else
		// The inset's top edge is four pixels under the view's.
		screen.screen_loc = "WEST,NORTH-[high / 32 - 1]"
		screen.transform = matrix(0.5, 0, 4 - SIDE_VIEW_WIDE / 4, 0, 0.5, high / 4 - 4)
		var/rows = ceil((high / 2 + 4) / 32)
		frame.screen_loc = "WEST:4,NORTH-[rows - 1]:[rows * 32 - high / 2 - 4]"
	label()

/// Writes which way the picture looks.
/datum/side_view/proc/label()
	frame.maptext = "<span style='color:#e6ece8;font-size:6pt;vertical-align:bottom'>Looking [dir2text(look)]</span>"

/// Moves the picture into its own window (TRUE) or back into the corner (FALSE).
/datum/side_view/proc/set_popout(on)
	on = on ? TRUE : FALSE
	if (popout == on)
		return
	popout = on
	lay_out()
	if (shown_to)
		shown_to.side_view_popout = on
		winset(shown_to, SIDE_VIEW_WINDOW, "is-visible=[on ? "true" : "false"]")

/// Turns the picture to look a quarter turn further round.
/datum/side_view/proc/turn_view()
	look_to(turn(look, -90))

/// Turns the picture to look the given way.
/datum/side_view/proc/look_to(direction)
	look = direction
	label()
	tick()

/// Returns TRUE while the viewer can see: awake, not blinded and standing in the open.
/datum/side_view/proc/can_see()
	return viewer.stat == CONSCIOUS && !viewer.blinded && !viewer.eye_blind && isturf(viewer.loc)

/// Redraws the picture when the player moved or turned it, or it is a second old.
/datum/side_view/proc/tick()
	if (QDELETED(src))
		return
	if (!shown_to || !viewer || QDELETED(viewer) || shown_to.mob != viewer)
		qdel(src)
		return
	if (!can_see())
		if (drawn_key)
			screen.overlays = null
			drawn_key = null
		return
	var/key = "[viewer.x],[viewer.y],[viewer.z],[look],[storey_of(viewer)]"
	if (key == drawn_key && (world.time < drawn_at + SIDE_VIEW_REDRAW || shown_to.inactivity > SIDE_VIEW_AWAY))
		return
	drawn_key = key
	drawn_at = world.time
	screen.overlays = picture()

/// BlendRGB(), remembering its answers: the same few colours are asked for again and again.
/proc/side_view_blend(one, two, amount)
	var/static/list/known
	LAZYINITLIST(known)
	var/key = "[one][two][amount]"
	. = known[key]
	if (!.)
		if (known.len > 4000)
			known.Cut()
		. = BlendRGB(one, two, amount)
		known[key] = .

/// Returns the one colour this is drawn in from the side, or null to go by its icon.
/atom/proc/side_colour()
	return null

/// Returns the colour A is drawn in from the side: its own (side_colour()), or the average of its icon, worked out once for each icon state.
/proc/side_view_colour(atom/A, state = A.icon_state)
	. = A.side_colour()
	if (.)
		return
	var/static/list/colours
	LAZYINITLIST(colours)
	var/key = "[A.icon]|[state]"
	. = colours[key]
	if (.)
		return
	var/red = 0
	var/green = 0
	var/blue = 0
	var/n = 0
	if (A.icon)
		var/icon/I = icon(A.icon, state, SOUTH, 1)
		for (var/px = 3 to 31 step 4)
			for (var/py = 3 to 31 step 4)
				var/c = I.GetPixel(px, py)
				if (!c)
					continue
				var/list/parts = rgb2num(c)
				red += parts[1]
				green += parts[2]
				blue += parts[3]
				n++
	. = n ? rgb(red / n, green / n, blue / n) : SIDE_VIEW_EARTH
	colours[key] = .

/// Returns how many tiles to each side to look at: no further than the player's own screen shows.
/datum/side_view/proc/reach()
	if (!shown_to)
		return SIDE_VIEW_REACH
	var/list/size = getviewsize(shown_to.view)
	return clamp(round((size[1] - 1) / 2), SIDE_VIEW_HALF, SIDE_VIEW_REACH)

/// Where x in the row being drawn comes in the picture.
/datum/side_view/proc/screen_x(x)
	return SIDE_VIEW_WIDE / 2 + (x - SIDE_VIEW_WIDE / 2) * zoom

/// Where height y in the row being drawn comes in the picture.
/datum/side_view/proc/screen_y(y)
	return SIDE_VIEW_EYE + (y - SIDE_VIEW_EYE) * zoom

/// Returns the turfs the player can see, as an assoc list (turf = TRUE).
/datum/side_view/proc/seen_turfs(turf/centre)
	. = list()
	var/reach = reach()
	for (var/turf/T in view(reach, viewer))
		.[T] = TRUE
	if (ishuman(viewer))
		var/mob/living/human/H = viewer
		for (var/turf/T in H.loft_walls_hidden_turfs(reach, reach))
			. -= T
	var/list/sight = los_terrain_for(viewer, reach)
	if (sight)
		var/datum/los_terrain_field/F = sight[1]
		for (var/turf/T in .)
			if (!F.visible(T.x - sight[2], T.y - sight[3], los_target_top(T)))
				. -= T
		.[centre] = TRUE

/// The ground height of T in levels, or the height at otherwise when T is off the map.
/datum/side_view/proc/height_of(turf/T, otherwise)
	return T ? terrain_height_at(T) : otherwise

/// TRUE when the ground at T is built level: a floor, a road or a wall.
/datum/side_view/proc/level_ground(turf/T)
	return T.density || (locate(/obj/covers) in T)

/// TRUE when T is part of a building: it has a roof or an upper storey.
/datum/side_view/proc/is_building(turf/T)
	if (locate(/obj/roof) in T)
		return TRUE
	for (var/obj/structure/loft/P in T)
		if (P.loc == T && P.storey > 0)
			return TRUE
	return FALSE

/// The height, in levels, of the ground floor of the building at T, or null when there is none. A building on a slope
/// stands level, at the height of the ground at its outer doors, or at its middle height when it has none.
/datum/side_view/proc/building_level(turf/T)
	if (!levels || world.time >= levels_at + SIDE_VIEW_LEVELS_KEPT)
		levels = list()
		buildings = list()
		levels_at = world.time
	. = levels[T]
	if (!isnull(.))
		return . < 0 ? null : .
	if (!is_building(T))
		levels[T] = -1
		return null
	var/list/found = list(T)
	found[T] = TRUE
	var/total = 0
	var/door_total = 0
	var/doors = 0
	for (var/i = 1, i <= found.len, i++)
		var/turf/F = found[i]
		var/height = terrain_height_at(F)
		total += height
		var/outer = FALSE
		for (var/d in cardinal)
			var/turf/N = get_step(F, d)
			if (!N || found[N])
				continue
			if (!is_building(N))
				levels[N] = -1
				outer = TRUE
			else if (found.len < SIDE_VIEW_BUILDING)
				found[N] = TRUE
		if (outer && storey_locate_at(/obj/structure/simple_door, F))
			door_total += height
			doors++
	. = doors ? door_total / doors : total / found.len
	for (var/turf/F in found)
		levels[F] = .
		buildings[F] = T

/// Returns the wall next to T on the given storey, for the wall that a door or window in T is set in.
/datum/side_view/proc/wall_beside(turf/T, storey)
	. = null
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		var/atom/found = wall_at(N, storey)
		if (!found)
			continue
		if (wall_goes_on(get_step(T, turn(d, 180)), storey))
			return found
		if (!.)
			. = found

/// Returns whether a wall, or a door or window in one, stands on T on the given storey.
/datum/side_view/proc/wall_goes_on(turf/T, storey)
	if (!T)
		return FALSE
	if (wall_at(T, storey))
		return TRUE
	for (var/obj/O in T) // any storey: the next line asks for the given one
		if (O.loc == T && is_opening(O) && storey_of(O) == storey)
			return TRUE
	return FALSE

/// Returns the wall that stands on T on the given storey, or null.
/datum/side_view/proc/wall_at(turf/T, storey)
	if (storey)
		for (var/obj/structure/loft/P in T)
			if (P.blocks && P.storey == storey && P.loc == T)
				return P
		return null
	if (T.density)
		return T
	for (var/obj/covers/C in T)
		if (C.density && C.loc == T && !storey_of(C))
			return C

/// TRUE when T, out of sight, is the corner of walls the player does see: a corner is hidden behind the walls that meet in it.
/datum/side_view/proc/seen_corner(turf/T, list/seen)
	if (!wall_at(T, 0))
		return FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N && seen[N] && wall_at(N, 0))
			return TRUE
	return FALSE

/// Returns the picture as a list of appearances, placed from its bottom left corner.
/datum/side_view/proc/picture()
	var/turf/centre = get_turf(viewer)
	if (!centre)
		return list()
	var/list/seen = seen_turfs(centre)
	var/storey = storey_of(viewer)
	var/key = "[centre.x],[centre.y],[centre.z],[look],[storey]"
	if (!shell || key != shell_key || world.time >= shell_at + SIDE_VIEW_REBUILD || !(seen ~= shell_seen))
		shell = draw_shell(centre, seen, storey)
		shell_key = key
		shell_at = world.time
		shell_seen = seen
	return shell + draw_things(centre, storey)

/// Returns the ground, walls, floors and roofs, and notes in tiles where each tile was drawn.
/datum/side_view/proc/draw_shell(turf/centre, list/seen, storey)
	. = list()
	tiles = list()
	daylight = clamp(daylight_lum(), 0.15, 1)
	var/own_building = building_level(centre)
	var/base_level = own_building
	if (isnull(base_level))
		base_level = terrain_height_at(centre)
	// The floor the player stands on stays at the same height in the picture when they go up or down past the edge of it.
	var/lift = SIDE_VIEW_GROUND
	if (storey < 0)
		// Down in a cellar there is earth all round, not sky.
		. += box(0, 0, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH, SIDE_VIEW_EARTH, -1, 255, 0, daylight)
	if (storey < 0)
		lift -= storey * SIDE_VIEW_STOREY
	else if (storey > 1)
		lift -= (storey - 1) * SIDE_VIEW_STOREY
	var/right = turn(look, -90)
	var/rx = (right == EAST) - (right == WEST)
	var/ry = (right == NORTH) - (right == SOUTH)
	var/bx = (look == EAST) - (look == WEST)
	var/by = (look == NORTH) - (look == SOUTH)
	// How much of each 32 pixel strip of the picture the nearer rows hide, from the bottom up.
	var/strips = SIDE_VIEW_HALF * 2 + 1
	var/list/hides = new /list(strips)
	for (var/strip in 1 to strips)
		hides[strip] = 0
	var/reach = reach()
	for (var/row in 0 to SIDE_VIEW_DEPTH)
		zoom = 1 / (1 + row * SIDE_VIEW_SHRINK)
		var/base = (SIDE_VIEW_DEPTH - row) * SIDE_VIEW_ROW
		var/list/tops = new /list(strips) // what this row hides of each strip: its lowest tile there
		for (var/column in -reach to reach)
			var/x = (column + SIDE_VIEW_HALF) * 32
			// The strips this tile touches.
			var/first = max(1, floor(screen_x(x) / 32) + 1)
			var/last = min(strips, ceil(screen_x(x + 32) / 32))
			if (first > last)
				continue
			var/covered = INFINITY
			for (var/strip in first to last)
				covered = min(covered, hides[strip])
			var/height = 0
			var/turf/T = locate(centre.x + column * rx + row * bx, centre.y + column * ry + row * by, centre.z)
			var/level = T && covered < SIDE_VIEW_HIGH ? building_level(T) : null
			var/built = !isnull(level)
			var/visible = T && (seen[T] || (built && storey >= 0 && level == own_building && seen_corner(T, seen)))
			if (T && !visible && built && storey >= 0 && level == own_building)
				// A room out of sight is only dark.
				draw_unseen_room(., T, x, round(lift + (level - base_level) * SIDE_VIEW_LEVEL, 1), base)
			else if (T && covered < SIDE_VIEW_HIGH && (visible || (!row && storey >= 0)))
				if (!built)
					level = terrain_height_at(T)
				var/rise = 0
				if (!built && !level_ground(T))
					var/turf/west = locate(T.x - rx, T.y - ry, T.z)
					var/turf/east = locate(T.x + rx, T.y + ry, T.z)
					var/h_west = height_of(west, level)
					var/h_east = height_of(east, level)
					rise = (h_east - h_west) / 2 * SIDE_VIEW_LEVEL
					level = (h_west + 2 * level + h_east) / 4
				var/y = round(lift + (level - base_level) * SIDE_VIEW_LEVEL, 1)
				if (visible)
					height = screen_y(draw_tile(., T, x, y, rise, base, row, covered, storey))
				else
					// Out of sight in the player's own row, the earth goes on.
					draw_ground(., x, y, rise, SIDE_VIEW_EARTH, base, row, daylight)
			else if (T && covered >= SIDE_VIEW_HIGH)
				height = covered
			for (var/strip in first to last)
				tops[strip] = isnull(tops[strip]) ? height : min(tops[strip], height)
		end_ground(.)
		for (var/strip in 1 to strips)
			hides[strip] = max(hides[strip], tops[strip])
	zoom = 1
	if (storey < 0)
		return
	// The sky darkens with the evening, and so does the haze.
	if (daylight < 1)
		. += box(0, 0, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH, SIDE_VIEW_SKY, -1, 255, 0, daylight)
	// Distance: a thin veil of sky over each farther row.
	for (var/row in 1 to SIDE_VIEW_DEPTH)
		. += box(0, 0, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH, SIDE_VIEW_SKY, (SIDE_VIEW_DEPTH - row) * SIDE_VIEW_ROW + 9, SIDE_VIEW_HAZE, 0, daylight)

/// Returns TRUE when this stands up as a wall in the views that show height.
/obj/covers/proc/raised_wall()
	return density

/// Returns what stands on T: list(walls, openings, floors, top storey, roof, ground). The first three are by storey.
/datum/side_view/proc/tile_parts(turf/T, storey)
	var/atom/ground = T
	var/list/walls = list() // storey -> what walls it
	var/list/openings = list() // storey -> the door or window in that wall
	var/list/floors = list()
	var/top = 0
	var/obj/roof/roof = null
	var/decked = FALSE // whether it is a ship's upper deck, which lies on that roof
	for (var/atom/movable/A in T) // any storey
		if (A.loc != T)
			continue
		if (istype(A, /obj/roof/canopy))
			continue // a cloth on poles, drawn by the canopy itself
		if (istype(A, /obj/roof))
			roof = A
			continue
		if (istype(A, /obj/structure/loft))
			var/obj/structure/loft/P = A
			if (P.storey > 0 && storey >= 0)
				top = max(top, P.storey)
				if (istype(P, /obj/structure/loft/upper_deck))
					decked = TRUE
				if (P.blocks)
					walls["[P.storey]"] = P
				else
					floors["[P.storey]"] = P
			else if (P.storey == storey)
				floors["[P.storey]"] = P
			continue
		if (istype(A, /obj/covers) && !storey_of(A))
			var/obj/covers/C = A
			if (C.raised_wall())
				walls["0"] = C
			else if (!C.density)
				ground = C
			continue
		if (is_opening(A))
			openings["[storey_of(A)]"] = A
	if (T.density)
		walls["0"] = T
	for (var/s in openings)
		if (!walls[s])
			walls[s] = wall_beside(T, text2num(s))
	return list(walls, openings, floors, top, decked ? null : roof, ground)

/// Adds tile T to L with its ground at y. Returns the height up to which it hides the rows behind it.
/datum/side_view/proc/draw_tile(list/L, turf/T, x, y, rise, base, row, covered, storey)
	. = y - abs(rise) / 2
	var/light = 1 - squad_camera_shade(T) / 255
	tiles[++tiles.len] = list(T, x, y, base, covered, light, zoom)
	var/list/parts = tile_parts(T, storey)
	var/list/walls = parts[1]
	var/list/openings = parts[2]
	var/list/floors = parts[3]
	var/top = parts[4]
	var/obj/roof/roof = parts[5]
	var/atom/ground = parts[6]
	// Down in a cellar, the room is cut out of the earth. Its dark back is behind every row, so the rows show in front of it.
	if (storey < 0)
		if (!floors["[storey]"])
			L += box(x, -SIDE_VIEW_EYE, 32, SIDE_VIEW_HIGH * 2, SIDE_VIEW_EARTH, base, 255, 0, daylight)
			return SIDE_VIEW_HIGH * 2
		var/floor_y = y + storey * SIDE_VIEW_STOREY
		L += box(x, floor_y, 32, SIDE_VIEW_STOREY - SIDE_VIEW_SLAB, SIDE_VIEW_UNSEEN, -0.5, 255, 0, light)
		L += box(x, floor_y - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, side_view_colour(floors["[storey]"]), base + 0.7, 255, 0, light)
		if (!row)
			L += box(x, y - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, side_view_colour(ground), base + 0.7, 255, 0, light)
		return 0
	// The ground: a face down to the bottom of the picture and a band of its surface.
	if (screen_y(y + abs(rise) / 2) > covered)
		// Under a wall it is the foot of the wall, so no strip of grass shows indoors.
		draw_ground(L, x, y, rise, side_view_colour(walls["0"] || openings["0"] || ground), base, row, light)
	for (var/s in 0 to top)
		var/at = y + s * SIDE_VIEW_STOREY
		var/atom/wall = openings["[s]"] || walls["[s]"]
		if (wall)
			if (screen_y(at + SIDE_VIEW_STOREY) > covered)
				draw_wall(L, wall, x, at, base + 1 + s * 0.1, light, walls["[s]"])
			if (. >= at - SIDE_VIEW_SLAB - 1)
				. = at + SIDE_VIEW_STOREY
		if (s && floors["[s]"] && screen_y(at) > covered)
			// Soft against the wall it shows in front of.
			var/slab = side_view_colour(floors["[s]"])
			if (wall)
				slab = side_view_blend(slab, side_view_colour(walls["[s]"] || wall), 0.6)
			L += box(x, at - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, slab, base + 2 + s * 0.1, 255, 0, light)
	if (roof)
		var/at = y + (top + 1) * SIDE_VIEW_STOREY
		if (screen_y(at + SIDE_VIEW_SLAB) > covered)
			L += box(x, at, 32, SIDE_VIEW_SLAB, side_view_colour(roof), base + 3, 255, 0, light)

/// Adds a room of a building at T that the player can't see into, with its floor at y, to L.
/datum/side_view/proc/draw_unseen_room(list/L, turf/T, x, y, base)
	var/top = 0
	for (var/obj/structure/loft/P in T)
		if (P.loc == T)
			top = max(top, P.storey)
	var/foot = y + SIDE_VIEW_EYE / 2
	L += box(x, y - foot, 32, foot, SIDE_VIEW_EARTH, base, 255, 0, daylight)
	L += box(x, y, 32, (top + 1) * SIDE_VIEW_STOREY, SIDE_VIEW_UNSEEN, base + 0.6, 255, 0, daylight)

/// Adds a tile's ground to L. Level tiles alike and side by side are drawn as one.
/datum/side_view/proc/draw_ground(list/L, x, y, rise, colour, base, row, light)
	if (!rise && ground_run && ground_run[1] + ground_run[2] == x && ground_run[3] == y && ground_run[4] == colour && ground_run[7] == light)
		ground_run[2] += 32
		return
	end_ground(L)
	ground_run = list(x, 32, y, colour, base, row, light, rise)
	if (rise)
		end_ground(L)

/// Adds the ground gathered by draw_ground() to L.
/datum/side_view/proc/end_ground(list/L)
	if (!ground_run)
		return
	var/x = ground_run[1]
	var/w = ground_run[2]
	var/y = ground_run[3]
	var/colour = ground_run[4]
	var/base = ground_run[5]
	var/row = ground_run[6]
	var/light = ground_run[7]
	var/rise = ground_run[8]
	ground_run = null
	// It reaches below the picture's edge, so a sloping foot leaves no gap there.
	var/foot = max(24, abs(rise)) + (row ? SIDE_VIEW_EYE / 2 : 0)
	// The player's own row is cut through, so its earth shows under the surface.
	L += box(x, -foot, w, y + foot, side_view_blend(colour, row ? "#000000" : SIDE_VIEW_EARTH, row ? 0.1 : 0.8), base, 255, rise, light)
	if (!row)
		L += box(x, y - SIDE_VIEW_SLAB, w, SIDE_VIEW_SLAB, colour, base + 0.5, 255, rise, light)

/// Returns TRUE when A fills an opening in a wall: a shut door, a window or an empty window frame.
/datum/side_view/proc/is_opening(atom/A)
	if (istype(A, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = A
		return D.door_looks_shut()
	return istype(A, /obj/structure/window_frame) || (istype(A, /obj/structure/window) && !istype(A, /obj/structure/window/barrier))

/// Returns the people and things the viewer can see on the tiles of the picture.
/datum/side_view/proc/draw_things(turf/centre, storey)
	. = list()
	copied = 0
	var/see_level = storey ? storey_eye_see_level(viewer) : viewer.see_invisible
	var/list/hidden = storey ? storey_view_hidden(null, centre, storey, storey_eye_earth_bound(viewer), reach(), see_level) : list()
	// The player's own line of sight, looked at once for the whole picture (los_context.dm).
	var/datum/los_context/sight = shown_to ? shown_to.los_context : null
	if (sight && !sight.eligible())
		sight = null
	var/datum/los_snapshot/seen = null
	for (var/list/tile in tiles)
		var/turf/T = tile[1]
		var/x = tile[2]
		var/y = tile[3]
		var/covered = tile[5]
		zoom = tile[7]
		for (var/atom/movable/A in T) // any storey: see_level and the hidden list leave out other storeys
			if (A.loc != T || A.invisibility > see_level || hidden[A] || (!A.icon && !length(A.overlays)) || !squad_camera_layer(A))
				continue
			if (istype(A, /obj/effect) || istype(A, /obj/roof) || istype(A, /obj/covers) || istype(A, /obj/structure/loft) || istype(A, /atom/movable/lighting_overlay) || is_opening(A))
				continue
			if (tile[6] < SIDE_VIEW_DARK && A != viewer && ismob(A))
				continue
			var/at = y + storey_of(A) * SIDE_VIEW_STOREY
			if (screen_y(at + 64) <= covered)
				continue
			if (sight && A != viewer && (ismob(A) || isitem(A)))
				if (!seen)
					seen = sight.capture()
				if (sight.decision_snapshot(A, seen, "visual") == LOS_DENY)
					continue
			if (copied >= SIDE_VIEW_THINGS)
				zoom = 1
				return
			copied++
			if (draw_climb(., A, x, y, tile[4], tile[6]))
				continue
			// An overlay keeps the way A faces only when image() is given it.
			var/mutable_appearance/M = new(image(A, dir = facing(A.dir)))
			if (ismob(A) && A:creature_depth_hidden)
				M.render_target = null
			squad_camera_show_body(M, A)
			fit(M, tile[4] + 4 + min(0.99, max(0, creature_depth_true_layer(A)) / 100), tile[6])
			// Where a trunk stands inside its tile is not height.
			if (istype(A, /obj/structure/wild))
				M.pixel_y = 0
			M.pixel_x += x
			M.pixel_y += at - 3
			shrink(M)
			finish(M, A, tile)
			. += length(A.overlays) ? hold(M, A.layer) : M
	zoom = 1

/// Last changes to M, the copy of A, which stands on the given tile of the picture.
/datum/side_view/proc/finish(mutable_appearance/M, atom/movable/A, list/tile)
	return

/// Adds A to L as a ladder or stairs from its floor to the next, seen from the side. Returns FALSE when it is neither.
/datum/side_view/proc/draw_climb(list/L, atom/A, x, y, base, light)
	var/bottom = storey_of(A)
	var/top = bottom + 1
	var/rungs = FALSE
	if (istype(A, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = A
		bottom = S.from_storey
		top = S.storey
		rungs = S.is_ladder()
		// From above, a way down is only a hatch in the floor.
		if (min(bottom, top) < 0 && storey_of(viewer) >= 0)
			L += box(x + 4, y - 3, 24, 3, SIDE_VIEW_UNSEEN, base + 2.9, 255, 0, light)
			return TRUE
	else if (istype(A, /obj/structure/multiz))
		var/obj/structure/multiz/Z = A
		if (Z.istop)
			return FALSE
		rungs = istype(A, /obj/structure/multiz/ladder)
	else
		return FALSE
	var/way = facing(A.dir) & (EAST|WEST)
	for (var/s in min(bottom, top) to max(bottom, top) - 1)
		var/mutable_appearance/M = new
		M.icon = 'icons/mob/screen/side_view.dmi'
		M.icon_state = rungs ? "ladder" : (way ? "stairs_side" : "stairs_end")
		fit(M, base + 3.5, light)
		stretch(M, x, y + s * SIDE_VIEW_STOREY, 32, SIDE_VIEW_STOREY, 32, SIDE_VIEW_STOREY, 0, !rungs && way == WEST)
		L += M
	return TRUE

/// Draws copy M, placed as in the player's own row, at the size of the row being drawn.
/datum/side_view/proc/shrink(mutable_appearance/M)
	if (zoom == 1)
		return
	var/static/list/sizes
	LAZYINITLIST(sizes)
	var/list/size = sizes["[M.icon]"]
	if (!size)
		var/icon/I = M.icon ? icon(M.icon) : null
		size = list(I ? I.Width() : 32, I ? I.Height() : 32)
		sizes["[M.icon]"] = size
	var/matrix/scaled = matrix(M.transform)
	M.transform = scaled.Scale(zoom)
	// A picture is scaled about its own middle.
	M.pixel_x = round(screen_x(M.pixel_x + size[1] / 2) - size[1] / 2, 1)
	M.pixel_y = round(screen_y(M.pixel_y + size[2] / 2) - size[2] / 2, 1)

/// Fits M, a picture of icon_w by icon_h, to the box w by h at x, y of the row being drawn, to whole pixels so that neighbours meet.
/datum/side_view/proc/stretch(mutable_appearance/M, x, y, w, h, icon_w = 32, icon_h = 32, rise = 0, flip = FALSE)
	var/left = round(screen_x(x), 1)
	var/wide = max(1, round(screen_x(x + w), 1) - left)
	var/low = round(screen_y(y), 1)
	var/tall = max(1, round(screen_y(y + h), 1) - low)
	var/move_x = left + (wide - icon_w) / 2
	var/move_y = low + (tall - icon_h) / 2
	M.pixel_x = floor(move_x)
	M.pixel_y = floor(move_y)
	M.transform = matrix((flip ? -wide : wide) / icon_w, 0, move_x - M.pixel_x, rise * zoom / icon_w, tall / icon_h, move_y - M.pixel_y)

/// Puts copy M, with clothes and held things of their own layers, on its map layer inside a holder that takes M's place in
/// the picture. On M's own high layer its clothes would be drawn behind it.
/datum/side_view/proc/hold(mutable_appearance/M, own_layer)
	var/mutable_appearance/H = new
	H.plane = FLOAT_PLANE
	H.layer = M.layer
	H.blend_mode = BLEND_INSET_OVERLAY
	H.appearance_flags = KEEP_TOGETHER
	M.layer = own_layer
	M.blend_mode = BLEND_OVERLAY
	H.overlays += M
	return H

/// Makes copy M part of the picture, on the given layer and as dark as its tile.
/datum/side_view/proc/fit(mutable_appearance/M, layer, light = 1)
	M.plane = FLOAT_PLANE
	M.invisibility = 0 // things on a storey carry its hide level
	M.blend_mode = BLEND_INSET_OVERLAY
	// Clothes and held things carry layers of their own: keep them inside this copy.
	M.appearance_flags = (M.appearance_flags | KEEP_TOGETHER) & ~KEEP_APART
	M.layer = layer
	if (light >= 1)
		return
	if (!M.color)
		M.color = rgb(255 * light, 255 * light, 255 * light)
	else if (!islist(M.color))
		M.color = side_view_blend("#000000", M.color, round(light, 0.05))
	else
		// A colour matrix, by rows of red, green, blue and (in the longer kinds) alpha, which stays.
		var/list/shades = M.color
		var/list/darker = shades.Copy()
		for (var/i in 1 to darker.len)
			if (darker.len < 16 || i % 4)
				darker[i] *= light
		M.color = darker

/// Adds wall W, or the door or window in the wall around it, to L, one storey tall.
/datum/side_view/proc/draw_wall(list/L, atom/W, x, y, layer, light, atom/around)
	var/window = istype(W, /obj/structure/window)
	var/framed = istype(W, /obj/structure/simple_door) || istype(W, /obj/structure/window_frame)
	if (!window)
		var/mutable_appearance/M = new(image(W, dir = W.dir))
		fit(M, layer, light)
		stretch(M, x, y, 32, SIDE_VIEW_STOREY)
		L += M
	if (framed)
		return
	// A wall's pattern is softened towards its own colour.
	L += box(x, y, 32, SIDE_VIEW_STOREY, side_view_colour(around || W), layer + 0.05, window ? 255 : 225, 0, light)
	if (window)
		var/mutable_appearance/M = new
		M.icon = 'icons/mob/screen/side_view.dmi'
		M.icon_state = "window"
		fit(M, layer + 0.06, light)
		stretch(M, x, y, 32, SIDE_VIEW_STOREY, 32, SIDE_VIEW_STOREY)
		L += M

/// A map direction as the picture shows it: NORTH faces away, EAST right.
/datum/side_view/proc/facing(direction)
	switch (look)
		if (EAST)
			return turn(direction, 90)
		if (SOUTH)
			return turn(direction, 180)
		if (WEST)
			return turn(direction, -90)
	return direction

/// Returns a plain box w by h pixels with its bottom left corner at x, y. Its right side stands rise pixels higher than its left.
/datum/side_view/proc/box(x, y, w, h, colour, layer, alpha = 255, rise = 0, light = 1)
	var/static/mutable_appearance/plain
	if (!plain)
		plain = new
		plain.icon = 'icons/effects/effects.dmi'
		plain.icon_state = "white"
		plain.plane = FLOAT_PLANE
		plain.blend_mode = BLEND_INSET_OVERLAY
	var/mutable_appearance/M = new(plain)
	M.color = light < 1 ? side_view_blend("#000000", colour, round(light, 0.05)) : colour
	if (alpha < 255)
		M.alpha = alpha
	M.layer = layer
	stretch(M, x, y, w, h, 32, 32, rise)
	return M

#undef SIDE_VIEW_REACH
#undef SIDE_VIEW_DARK
#undef SIDE_VIEW_LEVELS_KEPT
#undef SIDE_VIEW_BUILDING
#undef SIDE_VIEW_SHRINK
#undef SIDE_VIEW_EYE
#undef SIDE_VIEW_DEPTH
#undef SIDE_VIEW_HIGH
#undef SIDE_VIEW_GROUND
#undef SIDE_VIEW_THINGS
#undef SIDE_VIEW_CHECK
#undef SIDE_VIEW_REDRAW
#undef SIDE_VIEW_REBUILD
#undef SIDE_VIEW_AWAY
#undef SIDE_VIEW_WINDOW
#undef SIDE_VIEW_MAP
#undef SIDE_VIEW_KEY
#undef SIDE_VIEW_HAZE
