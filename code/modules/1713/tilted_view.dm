// 2.5D VIEW
//
// The side view (side_view.dm) with the camera raised: the same land, buildings
// and people seen from above at an angle. Every tile keeps its width, each row
// of tiles stands a little higher in the picture than the one in front of it,
// and floors, roofs and the tops of walls show as flat faces. Nothing shrinks
// with distance, so tiles, walls and roofs line up exactly.
//
// The tilt button on the side view switches between the two. Sight, what may be
// shown, the people and things and when to redraw all come from the side view.
// See docs/side-view.md.

// How much higher each farther row stands, in pixels: the depth of a tile.
#define TILTED_DEPTH 20
// Rows in front of the player and behind them, and the picture's height.
#define TILTED_FRONT 3
#define TILTED_BACK 10
#define TILTED_HIGH 352
// Where the front edge of the player's own tile is drawn, from the bottom.
#define TILTED_GROUND 84
// How much of a wall is left where it is cut away in front of the player.
#define TILTED_STUB 8
#define TILTED_HAZE 6

/datum/side_view/tilted
	high = TILTED_HIGH
	backdrop = 'icons/mob/screen/side_view_backdrop_tall.dmi'
	edge = 'icons/mob/screen/side_view_frame_tall.dmi'
	/// The tile that names the building the player is in, or null.
	var/tmp/turf/own = null

/datum/side_view/tilted/lay_out()
	..()
	for (var/obj/screen/side_view/button/tilt/B in parts)
		B.name = "look straight from the side"

/datum/side_view/tilted/Destroy()
	own = null
	return ..()

/datum/side_view/tilted/draw_shell(turf/centre, list/seen, storey)
	. = list()
	tiles = list()
	zoom = 1
	daylight = clamp(daylight_lum(), 0.15, 1)
	var/base_level = building_level(centre)
	own = isnull(base_level) ? null : buildings[centre]
	if (isnull(base_level))
		base_level = terrain_height_at(centre)
	// The floor the player stands on stays at the same height in the picture.
	var/lift = TILTED_GROUND - storey * SIDE_VIEW_STOREY
	if (storey < 0)
		. += box(0, 0, SIDE_VIEW_WIDE, high, SIDE_VIEW_EARTH, -1, 255, 0, daylight)
	var/right = turn(look, -90)
	var/rx = (right == EAST) - (right == WEST)
	var/ry = (right == NORTH) - (right == SOUTH)
	var/bx = (look == EAST) - (look == WEST)
	var/by = (look == NORTH) - (look == SOUTH)
	// The buildings the player can see some part of, with the light on their darkest tile in sight.
	// The rest of such a building is drawn plain, with its roof in that light.
	var/list/shown = list()
	for (var/turf/T in seen)
		if (!isnull(building_level(T)))
			var/light = max(0.05, 1 - squad_camera_shade(T) / 255)
			var/known = shown[buildings[T]]
			shown[buildings[T]] = known ? min(known, light) : light
	// How high the nearer rows cover each column of tiles.
	var/list/hides = new /list(SIDE_VIEW_HALF * 2 + 1)
	for (var/column in 1 to hides.len)
		hides[column] = 0
	for (var/row in -TILTED_FRONT to TILTED_BACK)
		var/base = (TILTED_BACK - row) * SIDE_VIEW_ROW
		for (var/column in -SIDE_VIEW_HALF to SIDE_VIEW_HALF)
			var/turf/T = locate(centre.x + column * rx + row * bx, centre.y + column * ry + row * by, centre.z)
			var/covered = hides[column + SIDE_VIEW_HALF + 1]
			if (!T || covered >= high)
				continue
			var/level = building_level(T)
			var/built = !isnull(level)
			if (!built)
				level = terrain_height_at(T)
			var/rise = 0
			if (!built && !level_ground(T))
				var/h_west = height_of(locate(T.x - rx, T.y - ry, T.z), level)
				var/h_east = height_of(locate(T.x + rx, T.y + ry, T.z), level)
				rise = (h_east - h_west) / 2 * SIDE_VIEW_LEVEL
				level = (h_west + 2 * level + h_east) / 4
			var/x = (column + SIDE_VIEW_HALF) * 32
			var/y = round(lift + (level - base_level) * SIDE_VIEW_LEVEL + row * TILTED_DEPTH, 1)
			if (seen[T] || (own && storey >= 0 && buildings[T] == own && seen_corner(T, seen)))
				hides[column + SIDE_VIEW_HALF + 1] = max(covered, draw_tile(., T, x, y, rise, base, row, covered, storey))
			else if (storey >= 0)
				if (built && shown[buildings[T]])
					draw_unseen_building(., T, x, y, base, row, storey, shown[buildings[T]])
				else
					draw_ground(., x, y, rise, side_view_blend(SIDE_VIEW_UNSEEN, SIDE_VIEW_EARTH, 0.4), base, row, daylight)
		end_ground(.)
	if (storey < 0)
		return
	if (daylight < 1)
		. += box(0, 0, SIDE_VIEW_WIDE, high, SIDE_VIEW_SKY, -1, 255, 0, daylight)
	for (var/row in 1 to TILTED_BACK)
		. += box(0, 0, SIDE_VIEW_WIDE, high, SIDE_VIEW_SKY, (TILTED_BACK - row) * SIDE_VIEW_ROW + 9, TILTED_HAZE, 0, daylight)

/// Adds the flat top of something at height y to L, as deep as its tile.
/datum/side_view/tilted/proc/draw_face(list/L, x, y, colour, layer, light, w = 32)
	L += box(x, y, w, TILTED_DEPTH, colour, layer, 255, 0, light)

/// Adds A's own sprite as a flat 2.5D top face at height y, falling back to a plain box.
/datum/side_view/tilted/proc/draw_sprite_face(list/L, atom/A, x, y, layer, light, rise = 0, shade = 1)
	if (!A || !A.icon)
		draw_face(L, x, y, side_view_colour(A), layer, light * shade)
		return
	var/mutable_appearance/M = new(image(A, dir = facing(A.dir)))
	fit(M, layer, light * shade)
	stretch(M, x, y, 32, TILTED_DEPTH, 32, 32, rise)
	L += M

/// Draws wall W cleanly with its actual sprite (no opaque colour washout) for the 2.5D PiP view.
/datum/side_view/tilted/draw_wall(list/L, atom/W, x, y, layer, light, atom/around)
	var/window = istype(W, /obj/structure/window)
	if (window && around && around.icon)
		var/mutable_appearance/BG = new(image(around, dir = around.dir))
		fit(BG, layer, light)
		stretch(BG, x, y, 32, SIDE_VIEW_STOREY)
		L += BG
	if (W && W.icon)
		var/mutable_appearance/M = new(image(W, dir = W.dir))
		fit(M, layer + (window ? 0.05 : 0), light)
		stretch(M, x, y, 32, SIDE_VIEW_STOREY)
		L += M
	else if (window)
		var/mutable_appearance/M = new
		M.icon = 'icons/mob/screen/side_view.dmi'
		M.icon_state = "window"
		fit(M, layer + 0.06, light)
		stretch(M, x, y, 32, SIDE_VIEW_STOREY, 32, SIDE_VIEW_STOREY)
		L += M
	else
		L += box(x, y, 32, SIDE_VIEW_STOREY, side_view_colour(around || W), layer, 255, 0, light)

/datum/side_view/tilted/draw_tile(list/L, turf/T, x, y, rise, base, row, covered, storey)
	. = y - abs(rise) / 2
	var/light = 1 - squad_camera_shade(T) / 255
	tiles[++tiles.len] = list(T, x, y + TILTED_DEPTH / 2, base, covered, light, zoom)
	var/list/parts = tile_parts(T, storey)
	var/list/walls = parts[1]
	var/list/openings = parts[2]
	var/list/floors = parts[3]
	var/top = parts[4]
	var/obj/roof/roof = parts[5]
	var/atom/ground = parts[6]
	if (storey < 0)
		// The cellar is dug out of the earth: its floor, and a dark back behind every row.
		if (floors["[storey]"])
			var/floor_y = y + storey * SIDE_VIEW_STOREY
			L += box(x, floor_y + TILTED_DEPTH, 32, SIDE_VIEW_STOREY, SIDE_VIEW_UNSEEN, -0.5, 255, 0, light)
			draw_sprite_face(L, floors["[storey]"], x, floor_y, base + 0.7, light)
		return 0
	// A door or window cut away in front of the player leaves the floor showing, not the wall.
	var/gap = row < 0 && openings["0"] && !(storey > 0 && own && buildings[T] == own)
	var/atom/surface = gap ? ground : (walls["0"] || openings["0"] || ground)
	draw_ground(L, x, y, rise, side_view_colour(surface), base, row, light)
	if (ground && ground.icon && !walls["0"] && abs(rise) <= 8)
		draw_sprite_face(L, ground, x, y, base + 0.55, light, rise)
	// The building the player is in is open above their storey, and whatever stands in front of them is cut low.
	var/inside = own && buildings[T] == own
	if (inside)
		top = min(top, storey)
		roof = null
	var/cut = inside ? min(top, storey) : 0
	if (row < 0)
		top = min(top, cut)
		roof = null
	var/atom/last_wall = null
	var/height = 0
	for (var/s in 0 to top)
		var/at = y + s * SIDE_VIEW_STOREY
		var/atom/around = walls["[s]"]
		var/atom/wall = openings["[s]"] || around
		var/stub = row < 0 && s == cut
		if (s && floors["[s]"])
			var/slab = side_view_colour(floors["[s]"])
			L += box(x, at - SIDE_VIEW_SLAB, 32, SIDE_VIEW_SLAB, side_view_blend(slab, "#000000", 0.25), base + 0.9 + s * 0.1, 255, 0, light)
			if (!wall)
				draw_sprite_face(L, floors["[s]"], x, at, base + 0.9 + s * 0.1, light)
			height = at
		last_wall = null
		if (!wall)
			continue
		if (stub)
			// A cut door or window leaves a gap.
			if (!openings["[s]"])
				if (wall.icon)
					var/mutable_appearance/SM = new(image(wall, dir = wall.dir))
					fit(SM, base + 1 + s * 0.1, light)
					stretch(SM, x, at, 32, TILTED_STUB)
					L += SM
				else
					L += box(x, at, 32, TILTED_STUB, side_view_colour(wall), base + 1 + s * 0.1, 255, 0, light)
				last_wall = wall
				height = at + TILTED_STUB
		else
			draw_wall(L, wall, x, at, base + 1 + s * 0.1, light, around)
			last_wall = around || wall
			height = at + SIDE_VIEW_STOREY
			if (. >= at - SIDE_VIEW_SLAB - 1)
				. = height
	if (roof)
		draw_roof(L, roof, x, y + (top + 1) * SIDE_VIEW_STOREY, base, light)
	else if (last_wall)
		draw_sprite_face(L, last_wall, x, height, base + 2.9, light, 0, 0.72)

/// Adds a roof with its edge at height y to L.
/datum/side_view/tilted/proc/draw_roof(list/L, atom/roof, x, y, base, light)
	var/colour = side_view_colour(roof)
	L += box(x, y, 32, SIDE_VIEW_SLAB, side_view_blend(colour, "#000000", 0.3), base + 3, 255, 0, light)
	draw_sprite_face(L, roof, x, y + SIDE_VIEW_SLAB, base + 3, light)

/// Adds to L a tile out of sight, of a building that is partly in sight: its roof, or a dark room.
/datum/side_view/tilted/proc/draw_unseen_building(list/L, turf/T, x, y, base, row, storey, roof_light)
	draw_ground(L, x, y, 0, SIDE_VIEW_UNSEEN, base, row, daylight)
	var/inside = buildings[T] == own
	if (row < 0 || inside)
		if (inside && storey > 0)
			L += box(x, y, 32, storey * SIDE_VIEW_STOREY, SIDE_VIEW_UNSEEN, base + 0.6, 255, 0, daylight)
			draw_face(L, x, y + storey * SIDE_VIEW_STOREY, SIDE_VIEW_UNSEEN, base + 0.7, daylight)
		return
	var/top = 0
	for (var/obj/structure/loft/P in T)
		if (P.loc == T)
			top = max(top, P.storey)
	var/up = (top + 1) * SIDE_VIEW_STOREY
	L += box(x, y, 32, up, SIDE_VIEW_UNSEEN, base + 0.6, 255, 0, daylight)
	var/obj/roof/roof = locate() in T
	if (roof)
		draw_roof(L, roof, x, y + up, base, roof_light)

/// The ground is one face from the bottom of the picture up to the back edge of its tile.
/datum/side_view/tilted/end_ground(list/L)
	if (!ground_run)
		return
	var/rise = ground_run[8]
	var/foot = max(24, abs(rise))
	L += box(ground_run[1], -foot, ground_run[2], ground_run[3] + TILTED_DEPTH + foot, ground_run[4], ground_run[5], 255, rise, ground_run[7])
	ground_run = null

/// Applies 2.5D free_view 3D models when available, and softens trees in front of the player.
/datum/side_view/tilted/finish(mutable_appearance/M, atom/movable/A, list/tile)
	var/list/model = tilt_model(A)
	if (model)
		var/bearing = look == NORTH ? 0 : (look == EAST ? 90 : (look == SOUTH ? 180 : 270))
		var/turned = model[5] ? tilt_model_turned(A) : 0
		var/sides = tilt_model_sides(model[1], model[2])
		M.icon = model[1]
		M.icon_state = "[model[2]]-[tilt_model_side(bearing, turned, sides)]"
		M.dir = SOUTH
	if (tile[4] > TILTED_BACK * SIDE_VIEW_ROW && istype(A, /obj/structure/wild/tree) && abs(tile[2] - SIDE_VIEW_HALF * 32) <= 64)
		M.alpha = min(M.alpha, 110)

#undef TILTED_DEPTH
#undef TILTED_FRONT
#undef TILTED_BACK
#undef TILTED_HIGH
#undef TILTED_GROUND
#undef TILTED_STUB
#undef TILTED_HAZE
