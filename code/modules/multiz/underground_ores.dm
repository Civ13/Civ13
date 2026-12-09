// Deeper underground ores (docs/underground-level.md, "What each depth
// holds"). Each underground level has its own table: the cave under the
// surface keeps today's rates, the second level is the iron, copper, tin and
// coal level, the third holds the silver, gold, gems, sulphur and saltpetre,
// and the fourth the richest precious veins, diamonds, uranium and the heavy
// alloy ores. Shallow ores thin out with depth: bauxite is weathered surface
// rock and flint is chalk that only the upper two levels reach.
//
// The factor multiplies a resource's chance alongside the continent's own
// (continent_ore_factor in continent_resources.dm), so era gates stay as they
// are: depth makes an ore richer where it is already found, never earlier.
//
// Depths 5 to 8 lie below every land's own levels and are reached only in a
// deep mine (docs/multi-depth-mining.md, "Depth and ore"): the bulk ores stay
// at 1, the precious and alloy ores keep rising, bauxite and flint are gone.

// Factors for depths 2 to 8; depth 1 and the surface are always 1.
/// Returns the table of ore factors by depth.
/proc/underground_ore_depth_table()
	var/static/list/table = underground_ores_table_table()
	return table

/// Builds the table of ore factors by depth.
/proc/underground_ores_table_table()
	return list(
		"copper" = list(1.5, 1.25, 1, 1, 1, 1, 1),
		"tin" = list(1.5, 1.25, 1, 1, 1, 1, 1),
		"iron" = list(1.5, 1.25, 1, 1, 1, 1, 1),
		"zinc" = list(1.5, 1.25, 1, 1, 1, 1, 1),
		"lead" = list(1.5, 1.5, 1.25, 1.25, 1.25, 1.25, 1.25),
		"coal" = list(2, 1.5, 1, 1, 1, 1, 1),
		"saltpeter" = list(1.25, 2, 1.5, 1.5, 1.5, 1.5, 1.5),
		"sulphur" = list(1.25, 2, 2.5, 2.5, 2.5, 2.5, 2.5),
		"silver" = list(1.5, 2.5, 3, 3.25, 3.5, 3.75, 4),
		"gold" = list(1.5, 2.5, 3, 3.25, 3.5, 3.75, 4),
		"diamond" = list(1.5, 2.5, 4, 4.25, 4.5, 4.75, 5),
		"uranium" = list(1.5, 2, 3, 3.25, 3.5, 3.75, 4),
		"gems" = list(1.5, 2, 3, 3.25, 3.5, 3.75, 4),
		"nickel" = list(1.5, 2, 2, 2.25, 2.5, 2.75, 3),
		"cobalt" = list(1.25, 1.5, 2, 2.25, 2.5, 2.75, 3),
		"chromite" = list(1.25, 1.5, 2, 2.25, 2.5, 2.75, 3),
		"bauxite" = list(0.5, 0.25, 0.25, 0, 0, 0, 0),
		"flint" = list(0.5, 0, 0, 0, 0, 0, 0),
		"obsidian" = list(1, 1.5, 2, 2.25, 2.5, 2.75, 3),
		"cinnabar" = list(1, 1.5, 2, 2.25, 2.5, 2.75, 3),
	)

// How deep below the surface a level at underground depth lies. On a land the
// two are the same; a mine's first floor lies at its top depth (mine_world.dm).
/// Returns the true depth for the given depth on this map. Unchanged by default.
/obj/map_metadata/proc/underground_true_depth(depth)
	return depth

// What resource's chance is multiplied by at turf T for its depth.
// A rock storey (storey_rock.dm) passes the depth of its band, as it lies under
// its surface turf rather than on a level of its own.
/// Returns the factor applied to resource at turf T, based on its underground depth (or depth when given).
/proc/underground_ore_factor(resource, turf/T, depth = null)
	if (isnull(depth))
		if (!T)
			return 1
		depth = underground_depth_of(T.z)
	if (depth && map)
		depth = map.underground_true_depth(depth)
	if (depth < 2)
		return 1
	var/list/table = underground_ore_depth_table()
	var/list/row = table[resource]
	if (!row)
		return 1
	return row[min(depth, row.len + 1) - 1]

// The surface tile over an underground cell, for checks that look at the
// land above (volcanoes); null when T is not underground.
/// Returns the surface turf above underground turf T, or null.
/proc/underground_surface_over(turf/T)
	if (!T || !underground_depth_of(T.z))
		return null
	return locate(T.x, T.y, underground_surface_z())
