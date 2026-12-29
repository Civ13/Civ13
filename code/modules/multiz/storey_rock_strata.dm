// Strata beds in the rock storeys (phase 2d of the underground storeys plan,
// docs/rock-storeys.md "Strata beds").
//
// The rock under the cellars is not all one stone. Under every patch of land
// (ROCK_STRATA_CELL tiles square) the land's seed lays a stack of beds, so the
// same ground always holds the same layers:
// - soft sedimentary beds on top: clay, sandstone, limestone and shale, each
//   a few storeys thick;
// - marble where limestone met the heat of the basement below;
// - a crystalline basement under it all: granite, or basalt under hot ground
//   (geothermal_ground.dm).
//
// A bed changes what a rock face gives and holds: clay, sandstone and marble
// beds break out into their own stone; soft beds break faster and granite and
// basalt slower; shale holds the coal, limestone lead and zinc, granite the
// metals, salt lies only in sedimentary beds and obsidian only in basalt.
// Each face is tinted and named for its bed. The seismic survey set logs the
// beds under the ground, and the prospector's auger brings up the top one.

#define ROCK_STRATA_CELL 48
#define ROCK_STRATA_DEEPEST 33 // storeys down the column runs

// One bed: name, tint, stone it breaks into (null = plain stone), mining time factor, vein factors.
/// Returns the table of strata beds.
/proc/rock_strata_kinds()
	var/static/list/kinds = rock_strata_kinds_table()
	return kinds

/// Builds the table of strata beds.
/proc/rock_strata_kinds_table()
	return list(
		"clay" = list("clay", "#c89070", /obj/item/stack/material/clay, 0.6, list("*" = 0.3, "rocksalt" = 1)),
		"sandstone" = list("sandstone", "#e8cc90", /obj/item/stack/material/sandstone, 0.8, list("*" = 0.7, "rocksalt" = 1)),
		"limestone" = list("limestone", "#e0dccc", null, 1, list("lead" = 1.5, "zinc" = 1.5, "rocksalt" = 1)),
		"shale" = list("shale", "#80808c", null, 0.8, list("*" = 0.6, "coal" = 3, "rocksalt" = 1)),
		// Desert ground holds these two in place of limestone and shale: the same rock to work, but it breaks into sandstone.
		"hard sandstone" = list("hard sandstone", "#d8b478", /obj/item/stack/material/sandstone, 1, list("lead" = 1.5, "zinc" = 1.5, "rocksalt" = 1)),
		"dark sandstone" = list("dark sandstone", "#a08868", /obj/item/stack/material/sandstone, 0.8, list("*" = 0.6, "coal" = 3, "rocksalt" = 1)),
		"marble" = list("marble", "#f4f4f4", /obj/item/stack/material/marble, 1.3, list("*" = 0.8, "rocksalt" = 0)),
		"granite" = list("granite", "#c0a8a0", null, 1.5, list("copper" = 1.5, "tin" = 1.5, "silver" = 1.5, "gold" = 1.5, "uranium" = 1.5, "coal" = 0, "bauxite" = 0.5, "rocksalt" = 0)),
		"basalt" = list("basalt", "#686874", null, 1.4, list("copper" = 1.2, "coal" = 0, "bauxite" = 0, "rocksalt" = 0)),
	)

/// Returns a repeatable value from 0 to 1 for roll i of the strata cell cx, cy.
/proc/rock_strata_roll(cx, cy, i)
	var/hash = md5("[dug_underground_seed()]:strata:[cx]:[cy]:[i]")
	return text2num(copytext(hash, 1, 7), 16) / 16777216

/// Returns the beds of the strata cell cx, cy, indexed by storeys down (index 3 = storey -3; 1 and 2 are the cellars), cached.
/proc/rock_strata_column(cx, cy)
	var/static/list/cache
	if (!cache)
		cache = list()
	var/key = "[dug_underground_seed()]:[cx]:[cy]"
	var/list/column = cache[key]
	if (column)
		return column
	column = rock_strata_lay(cx, cy)
	if (cache.len > 512)
		cache.Cut()
	cache[key] = column
	return column

/// Lays the beds of the strata cell cx, cy: sedimentary beds over a basement, from the land's seed.
/proc/rock_strata_lay(cx, cy)
	var/list/column = list()
	var/basement = 12 + round(rock_strata_roll(cx, cy, 0) * 16, 1) // storeys down where the basement starts
	var/hot = FALSE
	var/turf/mid = locate(clamp(cx * ROCK_STRATA_CELL + ROCK_STRATA_CELL / 2 + 1, 1, world.maxx), clamp(cy * ROCK_STRATA_CELL + ROCK_STRATA_CELL / 2 + 1, 1, world.maxy), 1)
	if (mid && geothermal_heat_at(mid) >= 2)
		hot = TRUE
	var/i = 1
	var/bed = null
	var/thick = 0
	var/last = null
	for (var/depth = 1 to ROCK_STRATA_DEEPEST)
		if (depth < -ROCK_STOREY_TOP)
			column += "earth" // the cellars: dug with a shovel, no bed
			continue
		if (depth >= basement)
			column += (hot ? "basalt" : "granite")
			continue
		if (thick <= 0)
			var/roll = rock_strata_roll(cx, cy, i++)
			if (depth <= -ROCK_STOREY_TOP + 2 && roll < 0.35)
				bed = "clay"
			else if (depth >= basement - 3 && last == "limestone" && roll < 0.6)
				bed = "marble"
			else
				bed = pick_from_roll(list("sandstone", "limestone", "shale"), rock_strata_roll(cx, cy, i++), last)
			thick = 2 + round(rock_strata_roll(cx, cy, i++) * 4, 1)
			last = bed
		column += bed
		thick--
	return column

/// Picks one of options by roll (0 to 1), never the same as not_this when there is another.
/proc/pick_from_roll(list/options, roll, not_this)
	var/list/left = options.Copy()
	if (not_this && left.len > 1)
		left -= not_this
	return left[clamp(1 + round(roll * left.len - 0.5, 1), 1, left.len)]

/// Returns the bed of the rock of storey at T, or null above the rock.
/proc/rock_strata_at(turf/T, storey)
	if (!T || !rock_storey(storey))
		return null
	var/list/column = rock_strata_column(round((T.x - 1) / ROCK_STRATA_CELL), round((T.y - 1) / ROCK_STRATA_CELL))
	return rock_strata_desert_bed(column[min(-storey, column.len)], T)

/// Returns bed as it lies under T: under desert ground limestone and shale are sandstone beds.
/proc/rock_strata_desert_bed(bed, turf/T)
	switch (bed)
		if ("limestone")
			return desert_ground(T) ? "hard sandstone" : bed
		if ("shale")
			return desert_ground(T) ? "dark sandstone" : bed
	return bed

/// Returns the stone that blasting and step cutting leave on storey at T: sandstone in desert beds, plain stone elsewhere and in the basement.
/proc/rock_storey_spoil_type(turf/T, storey)
	return (rock_strata_at(T, storey) in list("granite", "basalt")) ? /obj/item/stack/material/stone : ground_stone_type(T)

/// Returns the bed's entry in the strata table for the rock of storey at T, or null.
/proc/rock_strata_kind(turf/T, storey)
	var/bed = rock_strata_at(T, storey)
	return bed ? rock_strata_kinds()[bed] : null

/// Scales the vein chances of a bed: each resource by its factor, else by "*", else unchanged.
/proc/rock_strata_vein_factors(list/chances, bed)
	var/list/kind = bed ? rock_strata_kinds()[bed] : null
	if (!kind)
		return chances
	var/list/factors = kind[5]
	for (var/resource in chances)
		var/f = (resource in factors) ? factors[resource] : (("*" in factors) ? factors["*"] : 1)
		chances[resource] = chances[resource] * f
	if (bed == "basalt")
		chances["obsidian"] = 6
	return chances

/// Returns the beds under T, top down, as "clay to storey -5, then ..." for a survey log.
/proc/rock_strata_log(turf/T)
	if (!T)
		return null
	var/list/column = rock_strata_column(round((T.x - 1) / ROCK_STRATA_CELL), round((T.y - 1) / ROCK_STRATA_CELL))
	var/list/parts = list()
	var/prev = null
	for (var/depth = -ROCK_STOREY_TOP to column.len)
		var/bed = rock_strata_desert_bed(column[depth], T)
		if (bed == prev)
			continue
		prev = bed
		parts += "[rock_strata_kinds()[bed][1]] from storey [-depth]"
	return english_list(parts, and_text = ", then ", comma_text = ", ")

#undef ROCK_STRATA_CELL
#undef ROCK_STRATA_DEEPEST
