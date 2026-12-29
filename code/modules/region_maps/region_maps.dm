// Lands that share one build (scripts/shard-group/region_maps.py). A land's own build holds its
// map compiled in. A shared build has a one-cell map and every land's map as generated code: its
// kinds of cell (/datum/region_maps/built) and a run-length grid. The world then lays the land
// that REGION_MAP in config.txt names at the start of world/New(), in the order BYOND lays a
// compiled map: areas, ground from the last cell back, then objects from the first cell on.
/datum/region_maps

/// The land's kinds of cell: lists of an area, a turf and what stands on it. Null: no such land.
/datum/region_maps/proc/models(land)
	return null

/// The file with the land's width, height and then pairs of kind and count, along the rows from the lower left.
/datum/region_maps/proc/grid(land)
	return null

/// Lays this world's land in a shared build. FALSE when it can't: such a world must not run.
/proc/lay_region_map()
	var/built = text2path("/datum/region_maps/built")
	if (!built)
		return TRUE // the land is compiled in
	var/datum/region_maps/maps = new built
	return maps.lay(config ? config.region_map : null)

/datum/region_maps/proc/lay(land)
	var/started = world.timeofday
	var/list/models = models(land)
	if (!models)
		world.log << "This shared build has no map for \"[land]\" (REGION_MAP in config.txt)."
		return FALSE
	var/list/runs = json_decode(file2text(grid(land)))
	var/width = runs[1]
	var/height = runs[2]
	world.maxx = width
	world.maxy = height
	var/list/areas = list()
	for (var/list/model in models)
		var/kind = model[1]
		if (!areas[kind])
			areas[kind] = new kind(null)
	var/list/furnished = list() // first cell and run of each run with objects, last run first
	var/index = width * height
	for (var/r = length(runs) - 1, r >= 3, r -= 2)
		var/list/model = models[runs[r]]
		var/first = index - runs[r + 1] + 1
		while (index >= first)
			var/y = round((index - 1) / width) + 1
			var/before = (y - 1) * width
			var/x1 = max(1, first - before)
			lay_row(areas[model[1]], model[2], y, x1, index - before)
			index = before + x1 - 1
		if (length(model) > 2)
			furnished += first
			furnished += r
	for (var/f = length(furnished) - 1, f >= 1, f -= 2)
		var/r = furnished[f + 1]
		lay_objects(models[runs[r]], furnished[f], runs[r + 1], width)
	drop_unused_area(areas)
	world.log << "Map: laid [land], [width] by [height], in [round((world.timeofday - started) / 10, 0.1)] s."
	return TRUE

// The rows and runs have procs of their own: BYOND takes a proc whose loops turn a million times
// for a hung one and lets the world run on beside it.
/datum/region_maps/proc/lay_row(area/place, kind, y, x1, x2)
	place.contents += block(locate(x1, y, 1), locate(x2, y, 1))
	for (var/x = x2, x >= x1, x--)
		new kind(locate(x, y, 1))

/datum/region_maps/proc/lay_objects(list/model, first, count, width)
	for (var/cell = first - 1 to first + count - 2)
		var/turf/T = locate(cell % width + 1, round(cell / width) + 1, 1)
		for (var/m = 3 to length(model))
			var/kind = model[m]
			new kind(T)

/// The one-cell map and the growing grid use the world's default area; a land without it doesn't keep it.
// BYOND holds a reference of its own to every area that has had ground, so this del() logs "BUG: Finished
// erasure with refcount=1" once per start. Nothing else points at the area, and a level added later gets a
// fresh one of this kind.
/datum/region_maps/proc/drop_unused_area(list/areas)
	if (areas[world.area])
		return
	for (var/area/spare in area_list)
		if (spare.type == world.area && !length(spare.contents))
			persistence_unregister_area(spare)
			del(spare) // qdel() leaves areas in the world, where a new roof of this kind would take the unregistered one
			return
