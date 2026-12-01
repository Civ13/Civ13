// ============================================================
// The lands of the Earth on one layout (docs/ship-voyage.md)
// ------------------------------------------------------------
// Every continent of the region group has a place on one shared layout
// (continent_layout, in chart tiles) and the coasts of its map that face open
// sea. Ships and planes reach another continent by going off a map edge
// (ship_edge_crossing.dm, aircraft_edge.dm); the layout still says which
// coast a ship from a land across the sea makes landfall off, and where an
// airship comes in. Region ids are the host's (earth.json).
// ============================================================

// continent_layout (region id = list(x, y, coasts, flight)) is written from
// tools/world_links/world_links.json into code/modules/persistence/world_links.dm.

// This map's own open-sea edges, when they are not the layout's: a region's
// world can move to a new map (the Earth-shaped Europe) before the layout
// entry for its id changes.
/obj/map_metadata/var/list/sea_coasts = null

/// Returns the layout record of the continent place id, or null.
/proc/continent_place(id)
	if (!istext(id))
		return null
	var/list/place = continent_layout[id]
	return islist(place) && place.len == 4 ? place : null

// Map sides facing continent toward, nearest first: the main axis, then the
// other axis, then the two away from it.
/// Returns the sides of place here that face toward another place.
/proc/continent_sides_toward(here, toward)
	var/list/A = continent_place(here)
	var/list/B = continent_place(toward)
	if (!A || !B)
		return list()
	var/dx = B[1] - A[1]
	var/dy = B[2] - A[2]
	var/ew = dx >= 0 ? EAST : WEST
	var/ns = dy >= 0 ? NORTH : SOUTH
	return abs(dx) >= abs(dy) ? list(ew, ns, turn(ns, 180), turn(ew, 180)) : list(ns, ew, turn(ew, 180), turn(ns, 180))

// The sides of this map a ship from continent from makes landfall off, best
// first: its coasts facing from, its other coasts. Empty when from is unknown.
/// Returns the sides of this place's coast from which sea lanes lead to place from.
/proc/sea_lane_sides(from)
	. = list()
	var/list/here = continent_place(shard_group ? shard_group.region : null)
	if (!here || !continent_place(from))
		return
	var/list/coasts = list()
	for (var/side in ((map && length(map.sea_coasts)) ? map.sea_coasts : here[3]))
		coasts += text2dir_side(side)
	for (var/d in continent_sides_toward(shard_group.region, from))
		if (d in coasts)
			. += d
	for (var/d in coasts)
		if (!(d in .))
			. += d
