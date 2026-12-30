// Cleanables are filed by 16-tile cell (cleanable.dm files them), so rain
// washes only the cells under a storm instead of asking every decal on the map.
#define CLEANABLE_CELL 16

// Lazy (global init limit): "z|cell x|cell y" -> list of decals.
var/global/list/cleanable_cells

/obj/effect/decal/cleanable
	var/tmp/cleanable_cell = null

/// Files this decal under the cell of the tile it lies on, replacing any older filing.
/obj/effect/decal/cleanable/proc/cleanable_cell_file()
	cleanable_cell_unfile()
	var/turf/T = get_turf(src)
	if (!T)
		return
	if (!cleanable_cells)
		cleanable_cells = list()
	var/key = "[T.z]|[round((T.x - 1) / CLEANABLE_CELL)]|[round((T.y - 1) / CLEANABLE_CELL)]"
	var/list/L = cleanable_cells[key]
	if (!L)
		L = list()
		cleanable_cells[key] = L
	L += src
	cleanable_cell = key

/// Takes this decal out of its cell.
/obj/effect/decal/cleanable/proc/cleanable_cell_unfile()
	if (!cleanable_cell)
		return
	var/list/L = cleanable_cells ? cleanable_cells[cleanable_cell] : null
	if (L)
		L -= src
		if (!L.len)
			cleanable_cells -= cleanable_cell
	cleanable_cell = null

// A decal moved to another tile is filed again under its new cell, and may
// start a pile there (cleanable_piles.dm).
/obj/effect/decal/cleanable/Move()
	. = ..()
	if (. && !QDELETED(src))
		if (cleanable_cell)
			cleanable_cell_file()
		cleanable_pile_note()

/obj/effect/decal/cleanable/forceMove(atom/destination, special_event)
	. = ..()
	if (. && !QDELETED(src))
		cleanable_cell_file()
		cleanable_pile_note()

/// Returns the decals filed in cells that a storm box touches, on every level, each once.
/proc/cleanables_under_storms()
	. = list()
	if (!cleanable_cells || !cleanable_cells.len)
		return
	var/list/boxes = weather_storm_boxes()
	if (!boxes.len)
		return
	var/list/seen = list()
	for (var/list/box in boxes)
		var/x1 = round((box[1] - 1) / CLEANABLE_CELL)
		var/y1 = round((box[2] - 1) / CLEANABLE_CELL)
		var/x2 = round((box[3] - 1) / CLEANABLE_CELL)
		var/y2 = round((box[4] - 1) / CLEANABLE_CELL)
		for (var/z = 1, z <= world.maxz, z++)
			for (var/cx = x1, cx <= x2, cx++)
				for (var/cy = y1, cy <= y2, cy++)
					var/key = "[z]|[cx]|[cy]"
					if (seen[key])
						continue
					seen[key] = TRUE
					var/list/L = cleanable_cells[key]
					if (L)
						. += L

/process/self_cleaning

/process/self_cleaning/setup()
	name = "self-cleaning decals"
	schedule_interval = 10 SECONDS
	start_delay = 2 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	priority = PROCESS_PRIORITY_MEDIUM
	processes.self_cleaning = src

/process/self_cleaning/fire()

	var/deleted = 0

	for (current in current_list)
		if (!isDeleted(current))
			if (sparse_atlas_should_tick_ambient(current) && weather_at(current) == WEATHER_WET)
				qdel(current)
				++deleted
				if (deleted >= 100)
					break
		else
			catchBadType(current)
			cleanables -= current

		PROCESS_LIST_CHECK
		PROCESS_TICK_CHECK

// Rain washes only where it falls: every decal while zone weather is wet,
// the cells under the storms otherwise, and nothing at all under a dry sky.
/process/self_cleaning/reset_current_list()
	if (weather_zones_wet())
		PROCESS_USE_FASTEST_LIST(cleanables)
	else if (weather_storm_count)
		current_list = cleanables_under_storms()
	else
		current_list = list()

#undef CLEANABLE_CELL
