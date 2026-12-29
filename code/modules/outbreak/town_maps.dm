// Maps of the Outbreak county. A sheet shows one cell of it (OUTBREAK_CELL tiles a side),
// and fills in as its owner sketches (game/objects/items/cartography.dm). A
// printed town map comes with the streets on it, and somebody may have marked
// a place where supplies are.

/// Tiles to one cell of a sheet: few enough cells that the chart fits the record of a thing.
#define TOWN_MAP_CELL 12

/obj/map_metadata/nomads/outbreak/chart_window(turf/T)
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	return list(round((wx - 1) / OUTBREAK_CELL) * OUTBREAK_CELL, round((wy - 1) / OUTBREAK_CELL) * OUTBREAK_CELL, OUTBREAK_CELL, TOWN_MAP_CELL)

/obj/map_metadata/nomads/outbreak/chart_place(turf/T)
	var/datum/ground_source/outbreak/county = streamed_ground?.source
	return county?.place_name(streamed_ground.world_x(T), streamed_ground.world_y(T))

/obj/item/weapon/cartography_map/town
	name = "town map"
	desc = "A printed street map. Use it in hand to add what you can see, or use a pen on it to write notes."
	/// The county cell it shows, or -1 while nobody has looked at it.
	var/town_i = -1
	var/town_j = -1
	/// TRUE when somebody marked a hiding place on it.
	var/marked = FALSE

/// Returns a town map as one would lie about at where: mostly of the nearest town, now and then with a mark on it.
/proc/outbreak_found_map(atom/where)
	var/obj/item/weapon/cartography_map/town/M = new(where)
	var/turf/T = get_turf(where)
	var/datum/ground_source/outbreak/county = streamed_ground?.source
	if (!T || !istype(county))
		return M
	var/list/near = list()
	var/i = round((streamed_ground.world_x(T) - 1) / OUTBREAK_CELL)
	var/j = round((streamed_ground.world_y(T) - 1) / OUTBREAK_CELL)
	for (var/over in -1 to 1)
		for (var/up in -1 to 1)
			if (i + over < 0 || j + up < 0 || i + over >= county.cells_x || j + up >= county.cells_y)
				continue
			if (county.cell_kind(i + over, j + up) != "country")
				near["[i + over],[j + up]"] = over || up ? 1 : 8
	if (!near.len)
		return M
	var/list/at = splittext(pickweight(near), ",")
	M.town_i = text2num(at[1])
	M.town_j = text2num(at[2])
	M.marked = prob(30)
	return M

/// Prints the streets on the sheet the first time somebody looks at it.
/obj/item/weapon/cartography_map/town/proc/unfold()
	var/datum/ground_source/outbreak/county = streamed_ground?.source
	if (chart_land || town_i < 0 || !istype(county))
		return
	var/datum/outbreak_cell/C = county.cell_at(town_i, town_j)
	if (!C)
		return
	var/turf/T = streamed_ground.turf_at(C.x, C.y, FALSE)
	if (T)
		start_chart(T)
	else
		chart_x = town_i * OUTBREAK_CELL
		chart_y = town_j * OUTBREAK_CELL
		chart_cell = TOWN_MAP_CELL
		chart_cols = CEILING(OUTBREAK_CELL / chart_cell, 1)
		chart_rows = CEILING(OUTBREAK_CELL / chart_cell, 1)
		chart_ink = ""
		chart_notes = null
		var/world_id = shard_group && shard_group.enabled && shard_group.region ? shard_group.region : (map ? map.ID : "world")
		chart_land = "[world_id]:[streamed_ground.z]:[chart_x],[chart_y]"
		chart_label = C.name
	name = "map of [C.name]"
	var/list/cells = new /list(chart_cols * chart_rows)
	for (var/n in 1 to cells.len)
		cells[n] = "0"
	if (C.x1)
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				var/district = county.district_at(C, column, row)
				if (district != "country")
					ink_in(cells, C.columns[column][1], C.rows[row][1], C.columns[column + 1][1], C.rows[row + 1][1], district == "residential" ? "g" : "b")
	for (var/list/lot in C.lots)
		ink_in(cells, lot[1], lot[2], lot[3], lot[4], "b")
	for (var/list/road in C.roads)
		ink_in(cells, road[1], road[2], road[3], road[4], "r")
	for (var/list/line in C.columns)
		ink_in(cells, line[1] + 1, C.y1, line[1] + 1, C.y2, "r")
	for (var/list/line in C.rows)
		ink_in(cells, C.x1, line[1] + 1, C.x2, line[1] + 1, "r")
	chart = jointext(cells, "")
	for (var/key in C.specials)
		var/list/at = splittext(key, ",")
		var/column = text2num(at[1])
		var/row = text2num(at[2])
		note_at((C.columns[column][1] + C.columns[column + 1][1]) / 2, (C.rows[row][1] + C.rows[row + 1][1]) / 2, outbreak_place_title(C.specials[key]))
	if (marked)
		var/list/spot = county.survivor_house(C)
		if (spot)
			note_at(spot[1], spot[2], pick("Food and water in here", "We left the rest here", "Boarded up. Guns inside", "Come here if we get split up", "Supplies. Knock first"))

/// Fills the chart cells from tile x1, y1 to x2, y2 of the county with one kind of ground.
/obj/item/weapon/cartography_map/town/proc/ink_in(list/cells, x1, y1, x2, y2, what)
	for (var/column in max(1, CEILING((x1 - chart_x) / chart_cell, 1)) to min(chart_cols, CEILING((x2 - chart_x) / chart_cell, 1)))
		for (var/row in max(1, CEILING((y1 - chart_y) / chart_cell, 1)) to min(chart_rows, CEILING((y2 - chart_y) / chart_cell, 1)))
			cells[(row - 1) * chart_cols + column] = what

/// Writes a note at tile x, y of the county.
/obj/item/weapon/cartography_map/town/proc/note_at(x, y, text)
	add_note(CEILING((x - chart_x) / chart_cell, 1), CEILING((y - chart_y) / chart_cell, 1), text)

/obj/item/weapon/cartography_map/town/examine(mob/user)
	unfold()
	return ..()

/obj/item/weapon/cartography_map/town/read_map(mob/user)
	unfold()
	return ..()

/obj/item/weapon/cartography_map/town/sketch(mob/user)
	unfold()
	return ..()

/obj/item/weapon/cartography_map/town/attackby(obj/item/I, mob/user)
	unfold()
	return ..()

/// Returns what a map calls a special building of this kind.
/proc/outbreak_place_title(kind)
	switch (kind)
		if ("hospital")
			return "Hospital"
		if ("police")
			return "Police station"
		if ("hardware")
			return "Hardware store"
		if ("garage")
			return "Garage"
		if ("firestation")
			return "Fire station"
		if ("church")
			return "Church"
		if ("storage")
			return "Storage units"
	return capitalize(kind)

#undef TOWN_MAP_CELL
