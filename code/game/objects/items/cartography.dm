// Player cartography: a blank map that players fill in by surveying.
//
// A map charts one level of one world, chosen the first time it records
// anything. Nothing is drawn while walking: the holder stops and sketches
// (stands still for CARTOGRAPHY_SKETCH_TIME, in ample light), and only the
// tiles they can see at that moment, in line of sight and light enough to make
// out (moonlight will do), go onto the map. The chart is one character per
// cell of CARTOGRAPHY_CELL x CARTOGRAPHY_CELL tiles (a few kilobytes of text
// for a whole level), so maps stay cheap to keep, save and restore. Reading the map draws the chart
// client-side on a canvas.

#define CARTOGRAPHY_CELL 4 // smallest cell edge, in tiles
#define CARTOGRAPHY_MAX_CELLS 160 // largest chart edge, in cells
#define CARTOGRAPHY_SKETCH_TIME 40 // deciseconds standing still per sketch
#define CARTOGRAPHY_MIN_LIGHT 0.05 // darker tiles cannot be made out beyond arm's reach (moonlight is enough)
#define CARTOGRAPHY_SKETCH_LIGHT 0.3 // light needed where the sketcher stands to draw at all
#define CARTOGRAPHY_UNKNOWN "0"

/obj/item/weapon/cartography_map
	name = "blank map"
	desc = "A sheet of paper ruled for map-making. Stop and use it in hand to sketch the land you can see; read it with Read Map. Use a pen on it to draw and write notes, or a blank map on it to copy it."
	icon = 'icons/obj/decals.dmi'
	icon_state = "portable_areamap"
	item_state = "map"
	throwforce = WEAPON_FORCE_HARMLESS
	force = WEAPON_FORCE_HARMLESS
	w_class = ITEM_SIZE_TINY
	flags = FALSE
	// Saved: the chart and the land it belongs to.
	var/chart = "" // one character per cell, row by row from the south
	var/chart_land = "" // world and level the chart belongs to, see cartography_land_key()
	var/chart_label = "" // readable name of that land, for examine
	var/chart_cell = 0 // tiles per cell edge
	var/chart_cols = 0
	var/chart_rows = 0
	var/chart_x = 0 // tiles west and south of the chart's first cell
	var/chart_y = 0

/// Returns the part of a map too large for one chart that a chart begun at T shows, as list(tiles west of it, tiles south of it, tiles along a side, tiles per cell), or null for the whole level.
/obj/map_metadata/proc/chart_window(turf/T)
	return null

// The land a turf belongs to: this world (its region in a shard group, else
// the map) and the level. Charts never mix two lands.
/// Returns a key naming the world and level of T for map records.
/proc/cartography_land_key(turf/T)
	var/world_id = shard_group && shard_group.enabled && shard_group.region ? shard_group.region : (map ? map.ID : "world")
	var/list/window = map?.chart_window(T)
	if (window)
		return "[world_id]:[T.z]:[window[1]],[window[2]]"
	return "[world_id]:[T.z]"

/// Returns what a map drawn at T calls the land there, or null for the map's own title.
/obj/map_metadata/proc/chart_place(turf/T)
	return null

// A readable name for the land at T, such as "Gaia" or "the Gaia caves".
/// Returns the readable name of the land T belongs to.
/proc/cartography_land_label(turf/T)
	var/world_name = shard_group && shard_group.enabled && shard_group.name ? shard_group.name : null
	if (!world_name && map)
		world_name = map.chart_place(T) || map.title || map.ID
		// "Nomads (Gaia)" reads as "Gaia".
		var/open = findtext(world_name, "(")
		var/close = findtext(world_name, ")", open + 1)
		if (open && close > open + 1)
			world_name = copytext(world_name, open + 1, close)
	if (!world_name)
		world_name = "these lands"
	if (istype(get_area(T), /area/caribbean/void/caves))
		return "the [world_name] caves"
	return world_name

/// Returns the size in tiles of one map cell.
/proc/cartography_cell_size()
	return max(CARTOGRAPHY_CELL, CEILING(max(world.maxx, world.maxy) / CARTOGRAPHY_MAX_CELLS, 1))

// What a map shows under a ship or vehicle: the ground or sea she stands on,
// as a turf type, or null when nothing that moves is on T. Ships, boats and
// vehicles come and go, so a map never draws them.
/// Returns the ground type under a craft or vessel at T, or null when there is none.
/proc/cartography_craft_ground(turf/T)
	var/datum/vessel/V = vessel_at(T)
	if (V)
		var/datum/vessel_level/L = V.level_for_z(T.z)
		var/original = L ? L.originals["[T.x],[T.y]"] : null
		if (original && !ispath(original))
			original = text2path("[original]")
		return ispath(original, /turf) ? original : /turf/floor/beach/water/deep
	for (var/datum/craft/C in crafts)
		var/datum/craft_body/B = C.body
		if (!B || istype(B, /datum/craft_body/template))
			continue
		if (istype(B, /datum/craft_body/built) || istype(B, /datum/craft_body/turfs))
			if (!B.contains(T))
				continue
			var/datum/craft_body/turfs/TB = B
			if (istype(TB) && TB.open_turf)
				return TB.open_turf
			return T.type
	return null

// One map character for a turf.
/// Returns the terrain character used on a map for T.
/proc/cartography_terrain(turf/T)
	if (!T)
		return CARTOGRAPHY_UNKNOWN
	var/craft_ground = cartography_craft_ground(T)
	if (craft_ground)
		return cartography_ground_char(craft_ground)
	for (var/obj/covers/C in T)
		if (istype(C, /obj/covers/road) || istype(C, /obj/covers/roads) || istype(C, /obj/covers/romanroad) || istype(C, /obj/covers/cobblestone))
			return "r"
		return "b"
	for (var/obj/structure/wild/W in T) // any storey: trees only grow on the ground
		if (istype(W, /obj/structure/wild/tree) || istype(W, /obj/structure/wild/jungle) || istype(W, /obj/structure/wild/palm))
			return "f"
	return cartography_ground_char(T.type)

// The map character for a turf type, with nothing standing on it.
/// Returns the map terrain character for the ground type.
/proc/cartography_ground_char(ground)
	if (ispath(ground, /turf/wall))
		if (ispath(ground, /turf/wall/rockwall))
			return "m"
		return "b"
	if (ispath(ground, /turf/floor/beach/water))
		if (ispath(ground, /turf/floor/beach/water/ice))
			return "i"
		if (ispath(ground, /turf/floor/beach/water/deep))
			return "W"
		return "w"
	if (ispath(ground, /turf/floor/lava))
		return "l"
	if (ispath(ground, /turf/floor/beach/sand))
		return "s"
	if (ispath(ground, /turf/floor/winter))
		return "n"
	if (ispath(ground, /turf/floor/grass))
		return "g"
	if (ispath(ground, /turf/floor/plating/road) || ispath(ground, /turf/floor/plating/cobblestone))
		return "r"
	if (ispath(ground, /turf/floor/wood) || ispath(ground, /turf/floor/carpet) || ispath(ground, /turf/floor/plating))
		return "b"
	return "d"

// The turfs user can make out right now: inside their screen, in line of
// sight (view() respects opacity) and lit, except right beside them.
/// Returns the list of turfs user can currently see.
/proc/cartography_visible_turfs(mob/user)
	var/list/seen = list()
	var/turf/here = get_turf(user)
	if (!here)
		return seen
	var/half_x = world.view
	var/half_y = world.view
	if (user.client)
		var/client_view = user.client.view
		if (isnum(client_view))
			half_x = client_view
			half_y = client_view
		else if (istext(client_view))
			var/cross = findtext(client_view, "x")
			if (cross)
				half_x = round((text2num(copytext(client_view, 1, cross)) - 1) / 2)
				half_y = round((text2num(copytext(client_view, cross + 1)) - 1) / 2)
	for (var/turf/T in view(max(half_x, half_y), user))
		if (T.z != here.z || abs(T.x - here.x) > half_x || abs(T.y - here.y) > half_y)
			continue
		if (get_dist(T, here) > 1 && T.get_lumcount() < CARTOGRAPHY_MIN_LIGHT)
			continue
		seen += T
	return seen

// Binds a blank (or stale) map to the land at T.
/// Starts a blank chart grid sized to the world, recording the land at turf T.
/obj/item/weapon/cartography_map/proc/start_chart(turf/T)
	var/list/window = map?.chart_window(T)
	chart_x = window ? window[1] : 0
	chart_y = window ? window[2] : 0
	chart_cell = window ? window[4] : cartography_cell_size()
	chart_cols = CEILING((window ? window[3] : world.maxx) / chart_cell, 1)
	chart_rows = CEILING((window ? window[3] : world.maxy) / chart_cell, 1)
	var/list/row = list()
	for (var/i = 1 to chart_cols)
		row += CARTOGRAPHY_UNKNOWN
	var/row_text = jointext(row, "")
	var/list/rows = list()
	for (var/i = 1 to chart_rows)
		rows += row_text
	chart = jointext(rows, "")
	// Drawing and notes sit on the old grid; a new chart starts clean.
	chart_ink = ""
	chart_notes = null
	chart_land = cartography_land_key(T)
	chart_label = cartography_land_label(T)
	if (name == initial(name))
		name = "map of [chart_label]"

/// Returns TRUE when the chart grid dimensions are consistent with the stored chart data.
/obj/item/weapon/cartography_map/proc/chart_valid()
	return chart_cell > 0 && chart_cols > 0 && chart_rows > 0 && length(chart) == chart_cols * chart_rows

// Draws the seen turfs onto the chart. Each touched cell becomes the most
// common terrain among its seen tiles; built-up land and roads count double so
// narrow tracks and huts still show. Returns the number of cells redrawn, or
// -1 when the turfs belong to another land than this map.
/// Records the seen turfs around here onto the chart. Returns -1 when the map shows a different land.
/obj/item/weapon/cartography_map/proc/record_turfs(turf/here, list/seen)
	if (!chart_land)
		start_chart(here)
	else if (chart_land != cartography_land_key(here))
		return -1
	else if (!chart_valid())
		start_chart(here) // the world was resized since this map was drawn
	var/list/votes = list() // cell index = list(terrain = votes)
	var/off_x = here ? (here.x - sparse_atlas_world_x(here)) : 0
	var/off_y = here ? (here.y - sparse_atlas_world_y(here)) : 0
	for (var/turf/T in seen)
		var/column = CEILING((T.x - off_x - chart_x) / chart_cell, 1)
		var/row = CEILING((T.y - off_y - chart_y) / chart_cell, 1)
		if (column < 1 || row < 1 || column > chart_cols || row > chart_rows)
			continue // past the edge of the sheet
		var/i = (row - 1) * chart_cols + column
		var/c = cartography_terrain(T)
		var/list/cell_votes = votes["[i]"]
		if (!cell_votes)
			cell_votes = list()
			votes["[i]"] = cell_votes
		cell_votes[c] = (cell_votes[c] || 0) + ((c == "b" || c == "r") ? 2 : 1)
	var/changed = 0
	for (var/key in votes)
		var/list/cell_votes = votes[key]
		var/best = CARTOGRAPHY_UNKNOWN
		var/best_votes = 0
		for (var/c in cell_votes)
			if (cell_votes[c] > best_votes)
				best = c
				best_votes = cell_votes[c]
		var/i = text2num(key)
		if (copytext(chart, i, i + 1) != best)
			chart = copytext(chart, 1, i) + best + copytext(chart, i + 1)
			changed++
	return changed

/// Returns the percentage of the chart that has been explored.
/obj/item/weapon/cartography_map/proc/explored_percent()
	if (!chart_valid())
		return 0
	var/known = 0
	for (var/i = 1 to length(chart))
		if (text2ascii(chart, i) != 48) // "0"
			known++
	return round(100 * known / length(chart))

/obj/item/weapon/cartography_map/examine(mob/user)
	..()
	if (length(sea_routes))
		to_chat(user, "It records [length(sea_routes)] sea route\s. Use Study Sea Route to memorize one.")
	else if (!chart_land)
		to_chat(user, "It is still blank.")
	else
		to_chat(user, "It charts [chart_label]; about [explored_percent()]% of it is drawn in.")
	if (chart_ink)
		to_chat(user, "Someone has drawn on it in ink.")
	if (length(chart_notes))
		to_chat(user, "It has [length(chart_notes)] note\s written on it.")

// Using the map in hand sketches what the holder can see, then shows it.
/obj/item/weapon/cartography_map/attack_self(mob/user)
	if (length(sea_routes))
		read_map(user)
		return
	sketch(user)

/// Charts the surroundings of user onto this map, refusing if it shows a different land.
/obj/item/weapon/cartography_map/proc/sketch(mob/user)
	var/turf/here = get_turf(user)
	if (!user || !here || loc != user)
		return
	if (chart_land && chart_land != cartography_land_key(here))
		to_chat(user, SPAN_WARNING("This map shows [chart_label], not the land you are in."))
		return
	if (here.storey_lumcount(user) < CARTOGRAPHY_SKETCH_LIGHT)
		to_chat(user, SPAN_WARNING("It is too dark to draw. Find some light first."))
		return
	to_chat(user, SPAN_NOTICE("You stop and start sketching the land around you..."))
	if (!do_after(user, CARTOGRAPHY_SKETCH_TIME, src))
		to_chat(user, SPAN_WARNING("You stop sketching."))
		return
	here = get_turf(user)
	if (!here || QDELETED(src) || loc != user)
		return
	if (here.storey_lumcount(user) < CARTOGRAPHY_SKETCH_LIGHT)
		to_chat(user, SPAN_WARNING("It grew too dark to draw."))
		return
	var/list/seen = cartography_visible_turfs(user)
	if (length(seen) <= 9)
		to_chat(user, SPAN_WARNING("You can hardly see anything here to draw."))
		if (!chart_land)
			return
	var/changed = record_turfs(here, seen)
	if (changed < 0)
		to_chat(user, SPAN_WARNING("This map shows [chart_label], not the land you are in."))
		return
	to_chat(user, SPAN_NOTICE(changed ? "You sketch what you can see onto the map." : "The map already shows everything you can see from here."))
	read_map(user)

/obj/item/weapon/cartography_map/verb/read_map_verb()
	set name = "Read Map"
	set category = null
	set src in usr
	read_map(usr)

/obj/item/weapon/cartography_map/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/weapon/cartography_map))
		hand_copy_into(I, user)
		return
	if (istype(I, /obj/item/weapon/pen) || istype(I, /obj/item/pigment))
		var/choice = WWinput(user, "What would you like to do with the map?", "Map", "Cancel", istype(I, /obj/item/weapon/pen) ? list("Draw and write notes", "Title", "Cancel") : list("Draw and write notes", "Cancel"))
		if (choice == "Draw and write notes")
			open_editor(user)
			return
		if (choice != "Title" || QDELETED(src) || !user.Adjacent(src))
			return
		var/title = player_input(user, "What should this map be called?", "Title the map", html_decode(name), "text", null, TRUE)
		title = sanitize(title, MAX_NAME_LEN)
		if (!title || QDELETED(src) || !user.Adjacent(src))
			return
		name = title
		to_chat(user, SPAN_NOTICE("You title the map \"[title]\"."))
		return
	return ..()

/// Shows the map to user, offering any recorded sea routes.
/obj/item/weapon/cartography_map/proc/read_map(mob/user)
	if (!user || !user.client)
		return
	if (length(sea_routes) && sea_routes_valid(sea_routes))
		var/list/labels = list()
		for (var/key in sea_routes)
			labels += sea_route_label(key)
		to_chat(user, SPAN_NOTICE("Sea routes: [english_list(labels)]."))
		return
	if (!chart_valid())
		to_chat(user, SPAN_NOTICE("The map is still blank. Stop somewhere with a view and use it in hand to sketch."))
		return
	show_browse(user, map_html(get_turf(user)), "window=cartography_map;size=[min(900, chart_cols * map_scale() + 60)]x[min(900, chart_rows * map_scale() + 190 + 20 * length(chart_notes))]")

/// Returns the pixel scale used to draw the chart, clamped between 2 and 8.
/obj/item/weapon/cartography_map/proc/map_scale()
	return clamp(round(640 / max(chart_cols, chart_rows)), 2, 8)

/// Builds the HTML page showing the chart, marking the position of T when it is on this land.
/obj/item/weapon/cartography_map/proc/map_html(turf/T, editing = FALSE)
	var/px = 0
	var/py = 0
	var/here = "You cannot place yourself on this map."
	if (T && chart_land == cartography_land_key(T))
		px = CEILING((T.x - chart_x) / chart_cell, 1)
		py = CEILING((T.y - chart_y) / chart_cell, 1)
		here = "The red mark is where you stand."
	var/scale = map_scale()
	var/display_title = html_encode(html_decode(name))
	var/list/html = list("<html><head><meta charset='utf-8'><title>[display_title]</title><style>")
	html += "body{background:#3b2f22;color:#e8dcc0;font-family:Georgia,serif;margin:12px}canvas{border:3px solid #6b4f2e;image-rendering:pixelated;display:block}"
	html += ".k{display:inline-block;width:10px;height:10px;margin:0 3px 0 8px;border:1px solid #222}</style></head><body>"
	html += "<b>[display_title]</b> - [html_encode(chart_label)], [explored_percent()]% drawn. [here] North is up.<br><br>"
	if (editing)
		html += map_toolbar_html()
	html += "<canvas id='m' width='[chart_cols * scale]' height='[chart_rows * scale]'></canvas><div style='margin-top:8px;font-size:12px'>"
	var/list/legend = list("g" = "grass", "f" = "woods", "d" = "bare earth", "s" = "sand", "n" = "snow", "w" = "water", "W" = "deep water", "i" = "ice", "m" = "rock", "l" = "lava", "r" = "road", "b" = "buildings")
	var/list/colors = cartography_colors()
	for (var/c in legend)
		html += "<span class='k' style='background:[colors[c]]'></span>[legend[c]]"
	html += "</div>"
	html += map_notes_html(editing)
	html += "<script>"
	var/list/js_colors = list()
	for (var/c in colors)
		js_colors += "'[c]':'[colors[c]]'"
	html += "var C={[jointext(js_colors, ",")]},s='[chart]',w=[chart_cols],h=[chart_rows],k=[scale],px=[px],py=[py];"
	html += map_marks_js(editing)
	html += "</script></body></html>"
	return jointext(html, "")

/// Returns the table of map colours by terrain character.
/proc/cartography_colors()
	var/static/list/colors = cartography_colors_table()
	return colors

/// Builds the table of map colours by terrain character.
/proc/cartography_colors_table()
	return list(
		"0" = "#d9c9a3", "g" = "#7fa65a", "f" = "#3f6b35", "d" = "#a88b60", "s" = "#e3cf8f",
		"n" = "#f2f4f6", "w" = "#4f86b8", "W" = "#2d5482", "i" = "#bfe0ef", "m" = "#7a756d",
		"l" = "#c4421a", "r" = "#5c4a3a", "b" = "#8e3b2f")

#undef CARTOGRAPHY_CELL
#undef CARTOGRAPHY_MAX_CELLS
#undef CARTOGRAPHY_SKETCH_TIME
#undef CARTOGRAPHY_MIN_LIGHT
#undef CARTOGRAPHY_SKETCH_LIGHT
#undef CARTOGRAPHY_UNKNOWN
