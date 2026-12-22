// Side view: a small inset that shows the land and buildings round the player
// as if looked at from the side, so the height of a hill and the storeys of a
// house can be seen. Off unless the player turns it on in their preferences or
// with the Side View verb; while it is off nothing runs and nothing is sent.
//
// The picture starts at the player's own row of tiles and goes back from there
// the way it looks. Each tile's ground is drawn at its height
// (terrain_height.dm), walls stand one storey tall, and upper storeys and roofs
// are stacked on top. Nearer rows cover farther ones.
//
// What it may show: only tiles in the player's own view, without those behind
// a hill or a loft wall. People and things are drawn only on storeys the player
// can see already. For other storeys only floors, walls and roofs are drawn.
//
// Cost: the picture is redrawn when the player has moved or turned it, and
// otherwise once a second. Like the squad camera (squad_camera.dm) it is a list
// of appearances in one screen object's overlays, never vis_contents.

// Tiles each side of the player, rows behind them, and the picture's height.
#define SIDE_VIEW_HALF 7
#define SIDE_VIEW_DEPTH 7
#define SIDE_VIEW_HIGH 224
#define SIDE_VIEW_WIDE ((SIDE_VIEW_HALF * 2 + 1) * 32)
// Where the player's own ground is drawn, from the bottom.
#define SIDE_VIEW_GROUND 70
// Pixels from one storey's floor to the next, and to one height level.
#define SIDE_VIEW_STOREY 40
#define SIDE_VIEW_LEVEL (SIDE_VIEW_STOREY / STOREY_HEIGHT_LEVELS)
#define SIDE_VIEW_SLAB 5
// Layers kept for each row, so a nearer row always covers a farther one.
#define SIDE_VIEW_ROW 10
#define SIDE_VIEW_CAP 260
#define SIDE_VIEW_CHECK 3
#define SIDE_VIEW_REDRAW 10
#define SIDE_VIEW_SKY "#7f97a3"
#define SIDE_VIEW_EARTH "#5b4a3a"
#define SIDE_VIEW_HAZE 20

/datum/client_preference/side_view
	description = "Side view of the land and buildings"
	key = "SIDE_VIEW"
	enabled_by_default = FALSE
	enabled_description = "On"
	disabled_description = "Off"

/datum/client_preference/side_view/toggled(mob/preference_mob, enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.side_view_sync()

/client/var/tmp/datum/side_view/side_view = null

/// Starts or stops this client's side view to match their preference.
/client/proc/side_view_sync()
	var/on = isliving(mob) && is_preference_enabled(/datum/client_preference/side_view)
	if (!on)
		if (side_view)
			qdel(side_view)
	else if (!side_view)
		side_view = new(mob, src)

/mob/living/human/Login()
	. = ..()
	if (client)
		client.side_view_sync()

/mob/living/human/verb/side_view_verb()
	set name = "Side View"
	set category = "IC"
	set desc = "Turn the side view of the land and buildings round you on or off."
	if (!client)
		return
	var/on = !client.is_preference_enabled(/datum/client_preference/side_view)
	client.set_preference(/datum/client_preference/side_view, on)
	client.side_view_sync()
	to_chat(src, SPAN_NOTICE("Side view [on ? "on" : "off"]."))

/mob/living/human/verb/side_view_turn_verb()
	set name = "Turn Side View"
	set category = "IC"
	set desc = "Look at the side view from the next side."
	if (client && client.side_view)
		client.side_view.turn_view()

/obj/screen/side_view
	name = "side view"
	// The anchor stays inside the view; the picture is drawn at half size from it.
	screen_loc = "WEST:4,NORTH-3:12"
	appearance_flags = KEEP_TOGETHER
	mouse_opacity = 0
	layer = 0.005

/datum/side_view
	var/mob/living/viewer = null
	var/client/shown_to = null
	/// The way the picture looks: NORTH, SOUTH, EAST or WEST.
	var/look = NORTH
	var/obj/screen/side_view/screen = null
	var/timer = null
	var/drawn_at = 0
	var/drawn_key = null
	var/tmp/copied = 0

/datum/side_view/New(mob/living/M, client/C)
	if (!M)
		return
	viewer = M
	screen = new
	screen.icon = side_view_icon("backdrop")
	screen.transform = matrix(0.5, 0, -SIDE_VIEW_WIDE / 4, 0, 0.5, -SIDE_VIEW_HIGH / 4)
	if (!C)
		return
	shown_to = C
	C.screen += screen
	tick()
	timer = addtimer(CALLBACK(src, PROC_REF(tick)), SIDE_VIEW_CHECK, TIMER_LOOP | TIMER_STOPPABLE)

/datum/side_view/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	if (shown_to)
		shown_to.screen -= screen
		if (shown_to.side_view == src)
			shown_to.side_view = null
		shown_to = null
	QDEL_NULL(screen)
	viewer = null
	return ..()

/// Turns the picture to look a quarter turn further round.
/datum/side_view/proc/turn_view()
	look = turn(look, -90)
	tick()

/// Redraws the picture when the player moved or turned it, or it is a second old.
/datum/side_view/proc/tick()
	if (QDELETED(src))
		return
	if (!shown_to || !viewer || QDELETED(viewer) || shown_to.mob != viewer)
		qdel(src)
		return
	if (viewer.stat != CONSCIOUS)
		screen.overlays = null
		drawn_key = null
		return
	var/key = "[viewer.x],[viewer.y],[viewer.z],[look],[storey_of(viewer)]"
	if (key == drawn_key && world.time < drawn_at + SIDE_VIEW_REDRAW)
		return
	drawn_key = key
	drawn_at = world.time
	screen.overlays = picture()

/// Returns the shared icon called name: a white tile, or the solid backdrop that crops the picture.
/proc/side_view_icon(name)
	var/static/list/icons
	LAZYINITLIST(icons)
	if (!icons[name])
		var/icon/I = icon('icons/mob/screen/squad_camera_tile.dmi', "shade")
		if (name == "backdrop")
			I.Scale(SIDE_VIEW_WIDE, SIDE_VIEW_HIGH)
			I.DrawBox(SIDE_VIEW_SKY, 1, 1, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH)
		else
			I.DrawBox("#ffffff", 1, 1, 32, 32)
		icons[name] = fcopy_rsc(I)
	return icons[name]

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

/// Returns the average colour of A's icon, worked out once for each icon state.
/proc/side_view_colour(atom/A)
	var/static/list/colours
	LAZYINITLIST(colours)
	var/key = "[A.icon]|[A.icon_state]"
	. = colours[key]
	if (.)
		return
	var/red = 0
	var/green = 0
	var/blue = 0
	var/n = 0
	if (A.icon)
		var/icon/I = icon(A.icon, A.icon_state, SOUTH, 1)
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

/// Returns the turfs the player can see, as an assoc list (turf = TRUE).
/datum/side_view/proc/seen_turfs(turf/centre)
	. = list()
	for (var/turf/T in view(SIDE_VIEW_HALF, viewer))
		.[T] = TRUE
	if (ishuman(viewer))
		var/mob/living/human/H = viewer
		for (var/turf/T in H.loft_walls_hidden_turfs(SIDE_VIEW_HALF, SIDE_VIEW_HALF))
			. -= T
	var/list/sight = los_terrain_for(viewer, SIDE_VIEW_HALF)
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

/// Returns the picture as a list of appearances, placed from its bottom left corner.
/datum/side_view/proc/picture()
	. = list()
	copied = 0
	var/turf/centre = get_turf(viewer)
	if (!centre)
		return
	var/list/seen = seen_turfs(centre)
	var/storey = storey_of(viewer)
	var/see_level = storey ? storey_eye_see_level(viewer) : viewer.see_invisible
	var/list/hidden = storey ? storey_view_hidden(null, centre, storey, storey_eye_earth_bound(viewer), SIDE_VIEW_HALF, see_level) : list()
	var/base_level = terrain_height_at(centre)
	// The floor the player stands on stays at the same height in the picture when they go up or down past the edge of it.
	var/lift = SIDE_VIEW_GROUND
	if (storey < 0)
		// Down in a cellar there is earth all round, not sky.
		. += box(0, 0, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH, SIDE_VIEW_EARTH, -1)
	if (storey < 0)
		lift -= storey * SIDE_VIEW_STOREY
	else if (storey > 1)
		lift -= (storey - 1) * SIDE_VIEW_STOREY
	var/right = turn(look, -90)
	var/rx = (right == EAST) - (right == WEST)
	var/ry = (right == NORTH) - (right == SOUTH)
	var/bx = (look == EAST) - (look == WEST)
	var/by = (look == NORTH) - (look == SOUTH)
	for (var/column in -SIDE_VIEW_HALF to SIDE_VIEW_HALF)
		var/covered = 0 // everything below this is behind a nearer row
		var/x = (column + SIDE_VIEW_HALF) * 32
		for (var/row in 0 to SIDE_VIEW_DEPTH)
			var/turf/T = locate(centre.x + column * rx + row * bx, centre.y + column * ry + row * by, centre.z)
			if (!T || !seen[T])
				continue
			var/base = (SIDE_VIEW_DEPTH - row) * SIDE_VIEW_ROW
			var/level = terrain_height_at(T)
			var/rise = 0
			if (!level_ground(T))
				var/turf/west = locate(T.x - rx, T.y - ry, T.z)
				var/turf/east = locate(T.x + rx, T.y + ry, T.z)
				var/h_west = height_of(west, level)
				var/h_east = height_of(east, level)
				rise = (h_east - h_west) / 2 * SIDE_VIEW_LEVEL
				level = (h_west + 2 * level + h_east) / 4
			var/y = round(lift + (level - base_level) * SIDE_VIEW_LEVEL, 1)
			covered = max(covered, draw_tile(., T, x, y, rise, base, row, covered, storey, see_level, hidden))
			if (covered >= SIDE_VIEW_HIGH)
				break
	if (storey < 0)
		return
	// Distance: a thin veil of sky over each farther row.
	for (var/row in 1 to SIDE_VIEW_DEPTH)
		. += box(0, 0, SIDE_VIEW_WIDE, SIDE_VIEW_HIGH, SIDE_VIEW_SKY, (SIDE_VIEW_DEPTH - row) * SIDE_VIEW_ROW + 9, SIDE_VIEW_HAZE)

/// Adds tile T to L with its ground at y. Returns the height up to which it hides the rows behind it.
/datum/side_view/proc/draw_tile(list/L, turf/T, x, y, rise, base, row, covered, storey, see_level, list/hidden)
	. = y - abs(rise) / 2
	var/light = 1 - squad_camera_shade(T) / 255
	var/atom/ground = T
	var/list/walls = list() // storey -> what walls it
	var/list/floors = list()
	var/list/things = list()
	var/top = 0
	var/obj/roof/roof = null
	for (var/atom/movable/A in T)
		if (A.loc != T)
			continue
		if (istype(A, /obj/roof))
			roof = A
			continue
		if (istype(A, /obj/structure/loft))
			var/obj/structure/loft/P = A
			if (P.storey > 0 && storey >= 0)
				top = max(top, P.storey)
				if (P.blocks)
					walls["[P.storey]"] = P
				else
					floors["[P.storey]"] = P
			else if (P.storey == storey)
				floors["[P.storey]"] = P
			continue
		if (istype(A, /obj/covers) && !storey_of(A))
			if (A.density)
				walls["0"] = A
			else
				ground = A
			continue
		if (istype(A, /obj/structure/simple_door) && A.density)
			walls["[storey_of(A)]"] = A
			continue
		things += A
	if (T.density)
		walls["0"] = T
	if (storey < 0)
		walls = list()
	// The ground: a face down to the bottom of the picture and a band of its surface.
	if (y + abs(rise) / 2 > covered)
		var/colour = side_view_colour(ground)
		// It reaches below the picture's edge, so a sloping foot leaves no gap there.
		var/foot = max(24, abs(rise))
		L += box(x, -foot, 32, y + foot, side_view_blend(colour, row ? "#000000" : SIDE_VIEW_EARTH, row ? 0.1 : 0.8), base, 255, rise, light)
		if (!row || rise == 0)
			L += box(x, y - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, colour, base + 0.5, 255, rise, light)
	// Down in a cellar, the room is cut out of the earth.
	if (storey < 0 && floors["[storey]"])
		var/floor_y = y + storey * SIDE_VIEW_STOREY
		L += box(x, floor_y, 32, SIDE_VIEW_STOREY - SIDE_VIEW_SLAB, "#2a2622", base + 0.6, 255, 0, 1)
		L += box(x, floor_y - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, side_view_colour(floors["[storey]"]), base + 0.7, 255, 0, 1)
	for (var/s in 0 to top)
		var/at = y + s * SIDE_VIEW_STOREY
		var/atom/wall = walls["[s]"]
		if (wall)
			if (at + SIDE_VIEW_STOREY > covered)
				draw_wall(L, wall, x, at, base + 1 + s * 0.1, light)
			if (. >= at - SIDE_VIEW_SLAB - 1)
				. = at + SIDE_VIEW_STOREY
		if (s && floors["[s]"] && at > covered)
			// Soft against the wall it shows in front of.
			var/slab = side_view_colour(floors["[s]"])
			if (wall)
				slab = side_view_blend(slab, side_view_colour(wall), 0.6)
			L += box(x, at - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, slab, base + 2 + s * 0.1, 255, 0, light)
	if (roof && storey >= 0)
		var/at = y + (top + 1) * SIDE_VIEW_STOREY
		if (at + SIDE_VIEW_SLAB > covered)
			L += box(x, at, 32, SIDE_VIEW_SLAB, side_view_colour(roof), base + 3, 255, 0, light)
	for (var/atom/movable/A in things)
		if (A.invisibility > see_level || hidden[A] || (!A.icon && !length(A.overlays)) || !squad_camera_layer(A))
			continue
		if (istype(A, /obj/effect) || istype(A, /atom/movable/lighting_overlay))
			continue
		var/at = y + storey_of(A) * SIDE_VIEW_STOREY
		if (at + 64 <= covered)
			continue
		if (copied >= SIDE_VIEW_CAP)
			break
		copied++
		// An overlay keeps the way A faces only when image() is given it.
		var/mutable_appearance/M = new(image(A, dir = facing(A.dir)))
		if (ismob(A) && A:creature_depth_hidden)
			M.render_target = null
		M.plane = FLOAT_PLANE
		M.invisibility = 0
		M.blend_mode = BLEND_INSET_OVERLAY
		M.appearance_flags = (M.appearance_flags | KEEP_TOGETHER) & ~KEEP_APART
		M.layer = base + 4 + min(0.99, max(0, creature_depth_true_layer(A)) / 100)
		M.pixel_x += x
		// Where a trunk stands inside its tile is not height.
		if (istype(A, /obj/structure/wild))
			M.pixel_y = 0
		M.pixel_y += at - 3
		if (light < 1 && !M.color)
			M.color = rgb(255 * light, 255 * light, 255 * light)
		L += M

/// Adds wall W to L, one storey tall, its pattern softened toward its own colour.
/datum/side_view/proc/draw_wall(list/L, atom/W, x, y, layer, light)
	copied++
	var/mutable_appearance/M = new(image(W, dir = W.dir))
	M.plane = FLOAT_PLANE
	M.invisibility = 0
	M.blend_mode = BLEND_INSET_OVERLAY
	M.appearance_flags = (M.appearance_flags | KEEP_TOGETHER) & ~KEEP_APART
	M.layer = layer
	M.transform = matrix(1, 0, 0, 0, SIDE_VIEW_STOREY / 32, 0)
	M.pixel_x = x
	M.pixel_y = y + (SIDE_VIEW_STOREY - 32) / 2
	L += M
	L += box(x, y, 32, SIDE_VIEW_STOREY, side_view_colour(W), layer + 0.05, istype(W, /obj/structure/simple_door) ? 0 : 225, 0, light)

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
		plain.icon = side_view_icon("white")
		plain.plane = FLOAT_PLANE
		plain.blend_mode = BLEND_INSET_OVERLAY
	var/mutable_appearance/M = new(plain)
	M.color = light < 1 ? side_view_blend("#000000", colour, round(light, 0.05)) : colour
	if (alpha < 255)
		M.alpha = alpha
	M.layer = layer
	M.transform = matrix(w / 32, 0, 0, rise / 32, h / 32, 0)
	M.pixel_x = round(x + w / 2 - 16, 1)
	M.pixel_y = round(y + h / 2 - 16, 1)
	return M

#undef SIDE_VIEW_HALF
#undef SIDE_VIEW_DEPTH
#undef SIDE_VIEW_HIGH
#undef SIDE_VIEW_WIDE
#undef SIDE_VIEW_GROUND
#undef SIDE_VIEW_STOREY
#undef SIDE_VIEW_LEVEL
#undef SIDE_VIEW_SLAB
#undef SIDE_VIEW_ROW
#undef SIDE_VIEW_CAP
#undef SIDE_VIEW_CHECK
#undef SIDE_VIEW_REDRAW
#undef SIDE_VIEW_SKY
#undef SIDE_VIEW_EARTH
#undef SIDE_VIEW_HAZE
