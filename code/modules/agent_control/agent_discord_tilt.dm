// The tilted view on the play-in-Discord page. The page draws it by itself (tools/discord_activity/public/tilt.js):
// the ground at an angle, walls raised, people and things standing up. The land tells it what of the picture stands,
// by the same rules as the tilted view of a game client (code/modules/free_view), and what each wall is built of.

#define DISCORD_TILT_ROWS 13 // a tilted tile is only 0.625 as deep and the character stands under the middle, so this many rows fit above them
#define DISCORD_TILT_STANDS 100 // a thing without a shape of its own that stands up

/datum/discord_watch/civ13
	var/tilted = FALSE
	var/rows = 7 // how many rows it shows up and down from the character
	var/across = 7 // and how many columns to each side
	var/sight = 7 // what view() takes for that
	var/level = 0 // the storey they look at
	var/level_told = 0
	var/list/new_kinds // thing number -> how it stands, for things the page has not been told of
	var/list/walls_told // turf -> what is raised on it, as last sent
	var/static/datum/side_view/reader // reads what is built on a tile

/// Goes over to the tilted view or back.
/datum/discord_watch/civ13/proc/tilt(on)
	if (tilted == on)
		return
	tilted = on
	rows = on ? DISCORD_TILT_ROWS : 7
	sight = span()
	start_over()

/datum/discord_watch/civ13/widen(on)
	if (wide == on)
		return
	..()
	across = discord_activity().reach_across(src)
	sight = span()

/// Returns what view() takes to reach every tile shown and more tiles around them.
/datum/discord_watch/civ13/proc/span(more = 0)
	return rows == across ? rows + more : "[(across + more) * 2 + 1]x[(rows + more) * 2 + 1]"

/// Returns what view() takes to reach every tile shown around eye. Around somebody standing between tiles view() is a
/// tile off to one side, so it reads one more all around, and look() leaves out what is past the edge.
/datum/discord_watch/civ13/proc/sight_from(atom/movable/eye)
	if (!ismovable(eye) || (!eye.step_x && !eye.step_y))
		return sight
	return span(1)

/// Returns how A stands on a tilted screen: one of the TILT_SHAPE_ numbers, DISCORD_TILT_STANDS, or 0 when it lies on the ground.
/proc/discord_tilt_kind(atom/movable/A)
	if (A.view_overhead() || istype(A, /obj/structure/vehicleparts/movement/sail))
		return 0 // the page has only its picture from above, which would stand on its nose
	return tilt_solid(A) || (A.view_stands() || tilt_model(A) ? DISCORD_TILT_STANDS : 0)

/// Returns what is raised on T at the storey they look at, as list(x, y, material, colour, the number of the door or window in it, whether that is a door), or null.
/datum/discord_watch/civ13/proc/raised(turf/T)
	if (!T)
		return null
	if (!reader)
		reader = new /datum/side_view(null, null)
	var/level_key = "[level]"
	var/list/built = reader.tile_parts(T, level)
	var/list/walls = built[1]
	var/list/openings = built[2]
	var/atom/movable/opening = openings[level_key]
	var/atom/wall = walls[level_key] || opening
	if (!wall)
		for (var/obj/structure/simple_door/D in T) // any storey: only the one on their storey counts
			if (!D.density && storey_of(D) == level)
				opening = D // open: the wall goes on over it
				wall = reader.wall_beside(T, level)
				break
		if (!wall)
			return null
	if (opening && !atom_to_id[REF(opening)])
		opening = null // out of their sight
	var/list/style = tilt_wall_style(T, wall)
	return list(T.x, T.y, style ? style[1] : wall.tilt_texture(), style ? style[2] : side_view_colour(wall), opening ? atom_to_id[REF(opening)] : 0, istype(opening, /obj/structure/simple_door) ? 1 : 0)

/// Adds to a frame what is new about what stands: changed are the rows of the tiles that look different now, gone those out of sight.
/datum/discord_watch/civ13/proc/tilt_news(list/out, list/changed)
	if (new_kinds && new_kinds.len)
		out["kinds"] = new_kinds
		new_kinds = list()
	if (!stood)
		return
	if (!walls_told)
		walls_told = list()
	var/list/tiles = changed
	if (level != level_told)
		level_told = level
		tiles = list()
		for (var/turf/T as anything in cells)
			tiles += list(cells[T])
	var/list/news = list()
	for (var/list/cell in tiles)
		var/turf/T = locate(cell[1], cell[2], stood.z)
		if (!T)
			continue
		var/list/now = raised(T)
		var/key = "[cell[1]],[cell[2]]"
		if (!(now ~= walls_told[key]))
			walls_told[key] = now
			news[key] = now || 0
	if (news.len)
		out["walls"] = news

#undef DISCORD_TILT_ROWS
#undef DISCORD_TILT_STANDS
