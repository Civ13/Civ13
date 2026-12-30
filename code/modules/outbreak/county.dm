// The county of the Outbreak mode (docs/outbreak.md): one map of towns,
// villages, farms, woods and roads that is worked out from the seed a piece at
// a time and never as a whole.
//
//   county    cells_x x cells_y cells (26 x 21 at 19,968 x 16,128), one place in each (outbreak_cell)
//   cell      its roads, and in a town its street lines
//   plan      what one block or one farm looks like (block_plan.dm), kept while
//             ground near it is being made
//   square    32 x 32 tiles read off all of these, what the loader asks about
//
// Everything is picked with ground_hash() from the seed and its place on the
// map, so any piece comes out the same whichever is asked for first.

/area/caribbean/outbreak
	name = "The County"

/area/caribbean/outbreak/indoors
	name = "The County (indoors)"
	location = AREA_INSIDE

#define COUNTY_HIGHWAY 5
#define COUNTY_PLANS_KEPT 64
#define COUNTY_CELLS_KEPT 96
#define COUNTY_SQUARES_KEPT 6
/// Woods and lakes come in patches about this large. A whole number of squares.
#define COUNTY_PATCH 64
/// A road has room for one car on each side in every stretch of this many tiles.
#define COUNTY_SLOT 8

/// One place in the county and the roads that touch its cell.
/datum/outbreak_cell
	should_save = FALSE
	var/i
	var/j
	var/name
	/// "town", "village" or "country".
	var/kind = "country"
	/// The middle of its crossroads.
	var/x
	var/y
	/// The corners of its street grid, or 0 in open country.
	var/x1 = 0
	var/y1 = 0
	var/x2 = 0
	var/y2 = 0
	/// Street lines from west to east and from south to north, as list(first tile, width).
	var/list/columns = list()
	var/list/rows = list()
	/// Highway stretches, as list(x1, y1, x2, y2, TRUE when it runs west to east).
	var/list/roads = list()
	/// Farms and other places along the highways, as list(x1, y1, x2, y2, kind).
	var/list/lots = list()
	/// "column,row" of a street block -> the special building on it.
	var/list/specials = list()

/// One square's worth of the county: every list has a place for each of its tiles.
/datum/outbreak_square
	should_save = FALSE
	var/list/codes
	var/list/props
	/// The roof over a tile: OUTBREAK_OPEN and so on.
	var/list/roofs
	/// The loot table of the building a tile is in, or null.
	var/list/tables
	var/list/tiers
	/// Tile number as text -> list(table, tier) for things lying about.
	var/list/loose = list()
	/// Numbers of indoor tiles whose doors and trees need care: tile number as text -> way a seat there faces.
	var/list/facing = list()
	/// Tile number as text -> the light that hangs or stands there.
	var/list/lights = list()
	/// Tile number as text -> the part of a car that stands there (cars.dm).
	var/list/cars = list()
	/// Tile of the square as text -> TRUE where a canopy stands.
	var/list/tents = list()
	/// Tile of the square as text -> list(building, plan_x0, plan_y0) for marked buildings' outer openings.
	var/list/door_buildings = list()
	/// Tile of the square as text -> what is on the floor over it (upper_floors.dm).
	var/list/upstairs = list()

/datum/outbreak_square/New()
	codes = new /list(GROUND_SQUARE * GROUND_SQUARE)
	props = new /list(GROUND_SQUARE * GROUND_SQUARE)
	roofs = new /list(GROUND_SQUARE * GROUND_SQUARE)
	tables = new /list(GROUND_SQUARE * GROUND_SQUARE)
	tiers = new /list(GROUND_SQUARE * GROUND_SQUARE)

/datum/ground_source/outbreak
	/// "cx,cy" -> how many of the dead that square starts with (county_dead.dm).
	var/list/dead_counts = list()
	var/area/outdoors
	var/area/indoors
	/// Cells along the west-east and south-north sides of the county.
	var/cells_x
	var/cells_y
	/// Smaller side of the county in cells (kept for legacy callers).
	var/across
	/// "i,j" -> the cell, for every cell asked about so far.
	var/list/cells = list()
	/// Block or lot -> its plan, the longest kept first.
	var/list/plans = list()
	/// "cx,cy" -> its outbreak_square, the longest kept first.
	var/list/drawn = list()
	/// The square being asked about, and the tile before its first.
	var/datum/outbreak_square/here
	var/left = 0
	var/bottom = 0
	/// Cell code -> turf type.
	var/list/paths

/datum/ground_source/outbreak/New()
	..()
	cells_x = round(width / OUTBREAK_CELL)
	cells_y = round(height / OUTBREAK_CELL)
	across = min(cells_x, cells_y)
	outdoors = locate(/area/caribbean/outbreak)
	if (!outdoors || outdoors.type != /area/caribbean/outbreak)
		outdoors = new /area/caribbean/outbreak
	indoors = new /area/caribbean/outbreak/indoors
	var/datum/zombie_city_generator/G = new /datum/zombie_city_generator/block(1, 8, 8)
	paths = list()
	for (var/code in 1 to ZC_CODES)
		paths += G.turf_path(code)

/datum/ground_source/outbreak/release_caches()
	cells.Cut()
	plans.Cut()
	drawn.Cut()
	dead_counts.Cut()
	here = null

/// Computes the population-scaled street-block/lot plan cache cap.
/datum/ground_source/outbreak/proc/plans_cap(active_visitors = -1)
	var/v = active_visitors >= 0 ? active_visitors : (streamed_ground ? streamed_ground.active_visitor_count() : 1)
	return clamp(16 + v * 16, 16, 160)

/datum/ground_source/outbreak/trim_caches(active_visitors = 0)
	var/pcap = plans_cap(active_visitors)
	while (plans.len > pcap)
		plans.Cut(1, 2)
	var/ccap = clamp(24 + active_visitors * 16, 24, COUNTY_CELLS_KEPT)
	while (cells.len > ccap)
		cells.Cut(1, 2)

// ---------------------------------------------------------------- cells

/// Returns a whole number from low to high that is always the same for these.
/datum/ground_source/outbreak/proc/pick_between(low, high, a, b, salt)
	return low + ground_hash(seed, a, b, salt) % (high - low + 1)

/// Returns the cell in column i and row j, or null off the map.
/datum/ground_source/outbreak/proc/cell_at(i, j)
	if (i < 0 || j < 0 || i >= cells_x || j >= cells_y)
		return null
	var/key = "[i],[j]"
	var/datum/outbreak_cell/C = cells[key]
	if (C)
		cells -= key
		cells[key] = C
		return C
	C = new
	C.i = i
	C.j = j
	cells[key] = C
	lay_out(C)
	while (cells.len > COUNTY_CELLS_KEPT)
		cells.Cut(1, 2)
	return C

/// Returns the kind of place cell i, j holds. The middle of the county is a town.
/datum/ground_source/outbreak/proc/cell_kind(i, j)
	var/mid_x = round((cells_x - 1) / 2)
	var/mid_y = round((cells_y - 1) / 2)
	if (i == mid_x && j == mid_y)
		return "town"
	var/roll = ground_hash(seed, i, j, 10) % 100
	return roll < 24 ? "town" : (roll < 58 ? "village" : "country")

/// Returns how far the streets of cell i, j reach from its crossroads, at most.
/datum/ground_source/outbreak/proc/cell_reach(i, j)
	switch (cell_kind(i, j))
		if ("town")
			return pick_between(190, 260, i, j, 11)
		if ("village")
			return pick_between(65, 110, i, j, 11)
	return 0

/// Returns where the crossroads of cell i, j are, as list(x, y).
/datum/ground_source/outbreak/proc/crossroads(i, j)
	var/sway = OUTBREAK_CELL / 2 - max(cell_reach(i, j), 60) - 70
	return list(
		round((i + 0.5) * OUTBREAK_CELL) + pick_between(-sway, sway, i, j, 12),
		round((j + 0.5) * OUTBREAK_CELL) + pick_between(-sway, sway, i, j, 13))

/datum/ground_source/outbreak/proc/lay_out(datum/outbreak_cell/C)
	var/i = C.i
	var/j = C.j
	C.kind = cell_kind(i, j)
	C.name = cell_name(i, j)
	var/list/middle = crossroads(i, j)
	C.x = middle[1]
	C.y = middle[2]
	var/reach = cell_reach(i, j)
	if (reach)
		C.columns = street_lines(C.x, reach, i, j, 20)
		C.rows = street_lines(C.y, reach, i, j, 40)
		var/list/last = C.columns[C.columns.len]
		C.x1 = C.columns[1][1]
		C.x2 = last[1] + last[2] - 1
		last = C.rows[C.rows.len]
		C.y1 = C.rows[1][1]
		C.y2 = last[1] + last[2] - 1
	// The road to the next cell each way, worked out alike from both ends.
	if (i < cells_x - 1)
		add_road(C, i, j, TRUE)
	if (i > 0)
		add_road(C, i - 1, j, TRUE)
	if (j < cells_y - 1)
		add_road(C, i, j, FALSE)
	if (j > 0)
		add_road(C, i, j - 1, FALSE)
	if (C.kind == "town")
		place_specials(C)
	place_lots(C)

/// Adds to C the highway from cell i, j to the one east of it, or north of it. It leaves one crossroads, turns near the border between them and comes straight in to the other.
/datum/ground_source/outbreak/proc/add_road(datum/outbreak_cell/C, i, j, east)
	var/list/from = crossroads(i, j)
	var/list/to_place = crossroads(i + (east ? 1 : 0), j + (east ? 0 : 1))
	var/half = (COUNTY_HIGHWAY - 1) / 2
	if (east)
		var/turn = (i + 1) * OUTBREAK_CELL + pick_between(-24, 24, i, j, 14)
		C.roads += list(list(from[1] - half, from[2] - half, turn + half, from[2] + half, TRUE))
		C.roads += list(list(turn - half, min(from[2], to_place[2]) - half, turn + half, max(from[2], to_place[2]) + half, FALSE))
		C.roads += list(list(turn - half, to_place[2] - half, to_place[1] + half, to_place[2] + half, TRUE))
	else
		var/turn = (j + 1) * OUTBREAK_CELL + pick_between(-24, 24, i, j, 15)
		C.roads += list(list(from[1] - half, from[2] - half, from[1] + half, turn + half, FALSE))
		C.roads += list(list(min(from[1], to_place[1]) - half, turn - half, max(from[1], to_place[1]) + half, turn + half, TRUE))
		C.roads += list(list(to_place[1] - half, turn - half, to_place[1] + half, to_place[2] + half, FALSE))

/// Returns the street lines of a town along one axis, in order: the highway through its middle and streets to both sides.
/datum/ground_source/outbreak/proc/street_lines(middle, reach, i, j, salt)
	var/half = (COUNTY_HIGHWAY - 1) / 2
	. = list(list(middle - half, COUNTY_HIGHWAY))
	var/start = middle + half + 1
	for (var/n in 1 to 20)
		var/gap = pick_between(27, 39, i * 32 + n, j, salt)
		var/width = ground_hash(seed, i * 32 + n, j, salt + 1) % 100 < 30 ? 3 : 2
		if (start + gap + width > middle + reach)
			break
		. += list(list(start + gap, width))
		start += gap + width
	var/end = middle - half - 1
	for (var/n in 1 to 20)
		var/gap = pick_between(27, 39, i * 32 + n, j, salt + 2)
		var/width = ground_hash(seed, i * 32 + n, j, salt + 3) % 100 < 30 ? 3 : 2
		if (end - gap - width < middle - reach)
			break
		. = list(list(end - gap - width + 1, width)) + .
		end -= gap + width

/// Returns the made-up name of cell i, j's place.
/datum/ground_source/outbreak/proc/cell_name(i, j)
	var/list/first = list(
		"Alder", "Briar", "Cutler", "Dunmore", "Elk", "Foster", "Garnet", "Holloway", "Ironwood", "Juniper", "Kettle", "Larkin",
		"Marsh", "Nolan", "Otter", "Piney", "Quarry", "Redbud", "Sutter", "Tanner", "Walnut", "Yarrow", "Copper", "Dogwood",
		"Ashby", "Benton", "Cedar", "Dover", "Flint", "Grayson", "Harlan", "Laurel", "Mercer", "Rowan", "Shelby", "Vernon")
	var/list/second = list(
		" Creek", " Falls", " Ridge", " Hollow", " Station", " Grove", " Crossing", " Landing", " Springs",
		" Bend", " Junction", " Gap", " Ford", " Mill", " Bluff", " Run", " Meadows", " Corners")
	// Every name is used once before any comes again.
	var/number = (i * cells_y + j + ground_hash(seed, 1, 1, 16)) % (first.len * second.len)
	return first[number % first.len + 1] + second[round(number / first.len) % second.len + 1]

/// Returns "country" for a block at the edge of town nobody built on, or its district.
/datum/ground_source/outbreak/proc/district_at(datum/outbreak_cell/C, column, row)
	. = planned_district(C, column, row)
	if (. != "residential" || C.specials["[column],[row]"])
		return
	var/out_x = abs(column + 0.5 - (C.columns.len + 1) / 2) / C.columns.len
	var/out_y = abs(row + 0.5 - (C.rows.len + 1) / 2) / C.rows.len
	// None in the middle, three in four at the corners.
	var/far = (out_x * out_x + out_y * out_y) * 200 - 25
	if (ground_hash(seed, C.i * 64 + column, C.j * 64 + row, 18) % 100 < far)
		return "country"

/// Returns the district a block belongs to, by how far out of the middle of town it is.
/datum/ground_source/outbreak/proc/planned_district(datum/outbreak_cell/C, column, row)
	var/list/A = C.columns[column]
	var/list/B = C.columns[column + 1]
	var/list/D = C.rows[row]
	var/list/E = C.rows[row + 1]
	var/away_x = (A[1] + B[1]) / 2 - C.x
	var/away_y = (D[1] + E[1]) / 2 - C.y
	var/far = max(abs(away_x) / (C.x2 - C.x1), abs(away_y) / (C.y2 - C.y1)) * 2
	if (C.kind == "village")
		return far < 0.35 ? "commercial" : "residential"
	if (far < 0.22)
		return "downtown"
	if (far < 0.45)
		return "commercial"
	// Works and warehouses line one side of town.
	var/list/side = list(away_x, -away_x, away_y, -away_y)
	if (side[ground_hash(seed, C.i, C.j, 17) % 4 + 1] > 0.33 * (C.x2 - C.x1))
		return "industrial"
	return "residential"

/// Picks the blocks of the buildings a town has one of.
/datum/ground_source/outbreak/proc/place_specials(datum/outbreak_cell/C)
	var/list/wanted = list("hospital" = "downtown", "police" = "commercial", "hardware" = "commercial", "firestation" = "commercial", "garage" = "industrial", "storage" = "industrial", "church" = "residential")
	var/salt = 60
	for (var/kind in wanted)
		var/list/fitting = list()
		for (var/column in 1 to C.columns.len - 1)
			for (var/row in 1 to C.rows.len - 1)
				if (!C.specials["[column],[row]"] && district_at(C, column, row) == wanted[kind])
					fitting += "[column],[row]"
		if (fitting.len)
			C.specials[fitting[ground_hash(seed, C.i, C.j, ++salt) % fitting.len + 1]] = kind

/// Puts farms and roadside places along the highways of C.
/datum/ground_source/outbreak/proc/place_lots(datum/outbreak_cell/C)
	// Only the stretches this cell's own ground holds; the neighbours do theirs.
	var/x_low = C.i * OUTBREAK_CELL + 1
	var/y_low = C.j * OUTBREAK_CELL + 1
	var/x_high = x_low + OUTBREAK_CELL - 1
	var/y_high = y_low + OUTBREAK_CELL - 1
	var/stretch = 0
	for (var/list/road in C.roads)
		stretch++
		var/along = road[5]
		var/at = (along ? max(road[1], x_low) : max(road[2], y_low)) + 20
		var/until = (along ? min(road[3], x_high) : min(road[4], y_high)) - 20
		var/number = 0
		while (at < until)
			number++
			var/roll = ground_hash(seed, C.i * 512 + stretch * 32 + number, C.j, 70) % 1000
			var/kind = roll < 330 ? "farm" : (roll < 480 ? "house" : (roll < 540 ? "station" : (roll < 580 ? "camp" : (roll < 600 ? "scrapyard" : (roll < 620 ? "church" : (roll < 635 ? "storage" : null))))))
			var/wide = kind == "farm" ? 46 : (kind == "house" ? 22 : 26)
			var/deep = kind == "farm" ? 40 : (kind == "house" ? 20 : 22)
			var/other_side = ground_hash(seed, C.i * 512 + stretch * 32 + number, C.j, 71) % 2
			var/list/lot
			if (along)
				var/bottom_y = other_side ? road[4] + 2 : road[2] - 1 - deep
				lot = list(at, bottom_y, at + wide - 1, bottom_y + deep - 1)
			else
				var/left_x = other_side ? road[3] + 2 : road[1] - 1 - wide
				lot = list(left_x, at, left_x + wide - 1, at + deep - 1)
			at += (along ? wide : deep) + 30 + ground_hash(seed, C.i * 512 + stretch * 32 + number, C.j, 72) % 70
			if (!kind || lot[1] < x_low || lot[2] < y_low || lot[3] > x_high || lot[4] > y_high || lot_blocked(C, lot))
				continue
			// Its front is to the road where the road lies south or north of it.
			lot += kind
			lot += along && !other_side ? NORTH : SOUTH
			C.lots += list(lot)

/// Returns TRUE when lot runs into the town, a road or another lot of C.
/datum/ground_source/outbreak/proc/lot_blocked(datum/outbreak_cell/C, list/lot)
	if (C.x1 && lot[1] <= C.x2 + 4 && lot[3] >= C.x1 - 4 && lot[2] <= C.y2 + 4 && lot[4] >= C.y1 - 4)
		return TRUE
	for (var/list/other in C.roads + C.lots)
		if (lot[1] <= other[3] && lot[3] >= other[1] && lot[2] <= other[4] && lot[4] >= other[2])
			return TRUE
	return FALSE

// ---------------------------------------------------------------- plans

/// Returns the plan kept under key, making it with the callback's proc on a miss.
/datum/ground_source/outbreak/proc/keep_plan(key, datum/zombie_city_generator/block/plan)
	plans[key] = plan
	var/pcap = plans_cap()
	while (plans.len > pcap)
		plans.Cut(1, 2)
	return plan

/// Returns the plan of the block between street lines column and column + 1, row and row + 1.
/datum/ground_source/outbreak/proc/block_plan(datum/outbreak_cell/C, column, row)
	var/key = "[C.i],[C.j],[column],[row]"
	var/datum/zombie_city_generator/block/cached = plans[key]
	if (cached)
		plans -= key
		plans[key] = cached
		return cached
	var/list/A = C.columns[column]
	var/list/B = C.columns[column + 1]
	var/list/D = C.rows[row]
	var/list/E = C.rows[row + 1]
	var/datum/zombie_city_generator/block/G = new(
		ground_hash(seed, C.i * 64 + column, C.j * 64 + row, 80) + 1,
		B[1] - A[1] - A[2], E[1] - D[1] - D[2])
	G.fill(district_at(C, column, row), C.specials["[column],[row]"])
	return keep_plan(key, G)

/// Returns the plan of lot number of cell C.
/datum/ground_source/outbreak/proc/lot_plan(datum/outbreak_cell/C, number)
	var/key = "[C.i],[C.j],lot[number]"
	var/datum/zombie_city_generator/block/cached = plans[key]
	if (cached)
		plans -= key
		plans[key] = cached
		return cached
	var/list/lot = C.lots[number]
	var/datum/zombie_city_generator/block/G = new(
		ground_hash(seed, C.i * 64 + number, C.j, 81) + 1, lot[3] - lot[1] + 1, lot[4] - lot[2] + 1)
	G.fill_lot(lot[5], lot[6])
	return keep_plan(key, G)

// ---------------------------------------------------------------- squares

/datum/ground_source/outbreak/prepare(datum/ground_square/S)
	left = S.world_left() - 1
	bottom = S.world_bottom() - 1
	note_age()
	var/skey = "[S.cx],[S.cy]"
	here = drawn[skey]
	if (here)
		drawn -= skey
		drawn[skey] = here
		return
	here = new
	var/datum/outbreak_cell/C = cell_at(round(left / OUTBREAK_CELL), round(bottom / OUTBREAK_CELL))
	draw_country(S)
	if (C)
		for (var/number in 1 to C.lots.len)
			var/list/lot = C.lots[number]
			if (lot[1] <= left + GROUND_SQUARE && lot[3] > left && lot[2] <= bottom + GROUND_SQUARE && lot[4] > bottom)
				draw_plan(lot_plan(C, number), lot[1], lot[2])
		for (var/list/road in C.roads)
			draw_road(road)
		for (var/list/road in C.roads)
			leave_cars(C, road)
		if (C.x1 && C.x1 <= left + GROUND_SQUARE && C.x2 > left && C.y1 <= bottom + GROUND_SQUARE && C.y2 > bottom)
			draw_town(C)
	drawn["[S.cx],[S.cy]"] = here
	while (drawn.len > COUNTY_SQUARES_KEPT)
		drawn.Cut(1, 2)

/// Returns how strong a patch is at a corner of the patch grid, from 0 to 99.
/datum/ground_source/outbreak/proc/patch(over, up, salt)
	return ground_hash(seed, over, up, salt) % 100

/// Cached flora typepath palette passed to byond:country_square so C writes exact BYOND path refs in-place.
var/global/list/outbreak_country_flora_palette = null

/proc/outbreak_flora_palette()
	if (!outbreak_country_flora_palette)
		outbreak_country_flora_palette = list(
			/obj/structure/wild/tree/live_tree,
			/obj/structure/wild/tree/live_tree/pine,
			/obj/structure/wild/bush,
			/obj/structure/wild/berrybush,
			/obj/structure/wild/tallgrass,
		)
		outbreak_country_flora_palette += outbreak_wild_plants()
	return outbreak_country_flora_palette

/// Draws woods, meadows and lakes over the whole square.
/datum/ground_source/outbreak/proc/draw_country(datum/ground_square/S, force_dm = FALSE)
	if (!force_dm && (outbreak_shim_has_v5 || (!outbreak_shim_checked && outbreak_shim_available() && outbreak_shim_has_v5)))
		if (outbreak_shim_country_square(seed, S.cx, S.cy, left, bottom, here.codes, here.props, outbreak_flora_palette()))
			return
	var/over = round(left / COUNTY_PATCH)
	var/up = round(bottom / COUNTY_PATCH)
	var/part_x = left % COUNTY_PATCH
	var/part_y = bottom % COUNTY_PATCH
	// How wooded it is at the four corners of its patch, and how wet.
	var/sw = patch(over, up, 90)
	var/se = patch(over + 1, up, 90)
	var/nw = patch(over, up + 1, 90)
	var/ne = patch(over + 1, up + 1, 90)
	var/wet_sw = patch(over, up, 91)
	var/wet_se = patch(over + 1, up, 91)
	var/wet_nw = patch(over, up + 1, 91)
	var/wet_ne = patch(over + 1, up + 1, 91)
	var/may_be_wet = max(wet_sw, wet_se, wet_nw, wet_ne) > 84
	var/roll = ground_hash(seed, S.cx, S.cy, 92)
	var/index = 0
	var/list/codes = here.codes
	var/list/props = here.props
	for (var/y in 1 to GROUND_SQUARE)
		var/share_y = (part_y + y) / COUNTY_PATCH
		var/west = sw + (nw - sw) * share_y
		var/slope = (se + (ne - se) * share_y - west) / COUNTY_PATCH
		var/wet_west = wet_sw + (wet_nw - wet_sw) * share_y
		var/wet_slope = (wet_se + (wet_ne - wet_se) * share_y - wet_west) / COUNTY_PATCH
		for (var/x in 1 to GROUND_SQUARE)
			index++
			roll = (roll * 241 + 17) % 65521
			if (may_be_wet)
				var/wet = wet_west + wet_slope * (part_x + x)
				if (wet > 81)
					codes[index] = wet > 84 ? ZC_WATER : ZC_SHORE
					continue
			codes[index] = ZC_COUNTRY
			var/woods = west + slope * (part_x + x)
			var/chance = roll % 1000
			if (woods > 48)
				// Deep woods are a tree on every fourth tile.
				var/trees = min(240, (woods - 48) * 8)
				if (chance < trees)
					props[index] = roll % 7 < 2 ? /obj/structure/wild/tree/live_tree/pine : /obj/structure/wild/tree/live_tree
				else if (chance < trees + 25)
					props[index] = /obj/structure/wild/bush
				else if (chance < trees + 31)
					props[index] = /obj/structure/wild/berrybush
				else if (chance < trees + 39)
					var/list/plants = outbreak_wild_plants()
					props[index] = plants[round(roll / 11) % plants.len + 1]
			else if (chance < 14)
				props[index] = /obj/structure/wild/tallgrass
			else if (chance < 20)
				props[index] = /obj/structure/wild/bush
			else if (chance < 23)
				props[index] = /obj/structure/wild/tree/live_tree

/// Lays code on one tile of the square, clearing it.
/datum/ground_source/outbreak/proc/lay(index, code)
	var/key = ground_index_keys()[index]
	here.codes[index] = code
	here.props[index] = null
	here.roofs[index] = OUTBREAK_OPEN
	here.tables[index] = null
	here.cars -= key
	here.tents -= key
	here.upstairs -= key

/// Draws the part of a highway that crosses the square, with a gravel edge.
/datum/ground_source/outbreak/proc/draw_road(list/road)
	var/first_x = max(road[1] - 1, left + 1) - left
	var/last_x = min(road[3] + 1, left + GROUND_SQUARE) - left
	var/first_y = max(road[2] - 1, bottom + 1) - bottom
	var/last_y = min(road[4] + 1, bottom + GROUND_SQUARE) - bottom
	if (first_x > last_x || first_y > last_y)
		return
	var/along = road[5]
	var/list/codes = here.codes
	for (var/y in first_y to last_y)
		for (var/x in first_x to last_x)
			var/index = (y - 1) * GROUND_SQUARE + x
			var/code = codes[index]
			if (code == ZC_ROAD || code == ZC_ROAD_CENTER || code == ZC_ROAD_CENTER_UP)
				// A junction has no lines and no wrecks.
				if (x + left >= road[1] && x + left <= road[3] && y + bottom >= road[2] && y + bottom <= road[4])
					lay(index, ZC_ROAD)
				continue
			var/lane = along ? y + bottom - road[2] : x + left - road[1]
			if (x + left < road[1] || x + left > road[3] || y + bottom < road[2] || y + bottom > road[4])
				lay(index, ZC_GRAVEL)
				continue
			lay(index, lane == (COUNTY_HIGHWAY - 1) / 2 ? (along ? ZC_ROAD_CENTER : ZC_ROAD_CENTER_UP) : ZC_ROAD)

/// Leaves cars and wrecks along road, a stretch of highway of C outside its town. Most stand half on the verge, which leaves the middle of the road open. Here and there a pile-up blocks it.
/datum/ground_source/outbreak/proc/leave_cars(datum/outbreak_cell/C, list/road)
	var/along = road[5]
	var/base = along ? road[2] : road[1]
	var/start = along ? left : bottom
	var/across_start = along ? bottom : left
	if (base + COUNTY_HIGHWAY < across_start || base - 2 > across_start + GROUND_SQUARE)
		return
	for (var/slot in round(start / COUNTY_SLOT) to round((start + GROUND_SQUARE) / COUNTY_SLOT))
		var/at = slot * COUNTY_SLOT + 2
		if (at < (along ? road[1] : road[2]) + 8 || at + 8 > (along ? road[3] : road[4]))
			continue
		var/pile = ground_hash(seed, round(slot / 12), base, 95) % 100 < 9 && ((slot % 12) in 4 to 7)
		for (var/side in 0 to 1)
			var/roll = ground_hash(seed, slot * 2 + side, base * 2 + along, 93) % 1000
			if (roll >= (pile ? 900 : 55))
				continue
			// One lane on the road and one on the verge; in a pile-up anywhere.
			var/lane = side ? COUNTY_HIGHWAY - 1 : -1
			if (pile && roll % 3)
				lane = side ? COUNTY_HIGHWAY - 2 : 0
			var/x = along ? at : base + lane
			var/y = along ? base + lane : at
			if (road_clear(C, x - 2, y - 2, x + 6, y + 6, road))
				leave_car(x, y, along ? (side ? WEST : EAST) : (side ? NORTH : SOUTH), roll % 100 < 40)

/// Leaves cars and wrecks on the streets of town C, all on one side of a street.
/datum/ground_source/outbreak/proc/leave_street_cars(datum/outbreak_cell/C)
	for (var/along in 0 to 1)
		var/list/lines = along ? C.rows : C.columns
		var/list/crossing = along ? C.columns : C.rows
		var/start = along ? left : bottom
		var/across_start = along ? bottom : left
		for (var/list/line in lines)
			var/base = line[1]
			if (base > across_start + GROUND_SQUARE || base + line[2] <= across_start)
				continue
			var/side = ground_hash(seed, base, C.i * 64 + C.j, 96) % 2
			for (var/slot in round(start / COUNTY_SLOT) to round((start + GROUND_SQUARE) / COUNTY_SLOT))
				var/at = slot * COUNTY_SLOT + 2
				if (at < crossing[1][1] + 8 || at + 8 > crossing[crossing.len][1])
					continue
				var/roll = ground_hash(seed, slot, base * 2 + along, 93) % 1000
				// On the narrow streets a wreck is something to go round on foot, not at every corner.
				if (roll >= (line[2] == COUNTY_HIGHWAY ? 200 : (line[2] == 3 && !along ? 60 : 12)))
					continue
				var/clear = TRUE
				for (var/list/other in crossing)
					if (at - 2 < other[1] + other[2] && at + 6 >= other[1])
						clear = FALSE
						break
				if (!clear)
					continue
				if (line[2] == COUNTY_HIGHWAY)
					var/lane = side ? COUNTY_HIGHWAY - 2 : 0
					leave_car(along ? at : base + lane, along ? base + lane : at, along ? (side ? WEST : EAST) : (side ? NORTH : SOUTH), roll % 100 < 45)
				else if (!along)
					put_prop(side ? base + line[2] - 1 : base, at, /obj/structure/props/car_wreck/vertical)
				else
					put_prop(at, base, /obj/structure/props/car_wreck)

/// Returns TRUE when nothing but road and the open country is between these corners, all of it in C's own ground.
/datum/ground_source/outbreak/proc/road_clear(datum/outbreak_cell/C, x1, y1, x2, y2, list/road)
	if (round((x1 - 1) / OUTBREAK_CELL) != C.i || round((x2 - 1) / OUTBREAK_CELL) != C.i || round((y1 - 1) / OUTBREAK_CELL) != C.j || round((y2 - 1) / OUTBREAK_CELL) != C.j)
		return FALSE
	if (C.x1 && x1 <= C.x2 + 2 && x2 >= C.x1 - 2 && y1 <= C.y2 + 2 && y2 >= C.y1 - 2)
		return FALSE
	for (var/list/other in C.roads)
		if (other != road && x1 <= other[3] + 1 && x2 >= other[1] - 1 && y1 <= other[4] + 1 && y2 >= other[2] - 1)
			return FALSE
	return TRUE

/// Leaves a car headed way, or a wreck, with its lowest tile on x, y of the map. Only what lies on the square is noted.
/datum/ground_source/outbreak/proc/leave_car(x, y, way, sound)
	if (sound)
		var/kind = outbreak_car_kind(ground_hash(seed, x, y, 94))
		var/long = outbreak_car_kinds()[kind][2]
		var/list/corner = outbreak_car_corner(x, y, way, long)
		for (var/a in 0 to 1)
			for (var/b in 0 to long - 1)
				var/list/at = outbreak_car_place(corner[1], corner[2], way, a, b)
				var/over = at[1] - left
				var/up = at[2] - bottom
				if (over >= 1 && up >= 1 && over <= GROUND_SQUARE && up <= GROUND_SQUARE)
					here.cars[ground_index_keys()[(up - 1) * GROUND_SQUARE + over]] = list(kind, a, b, way, corner[1], corner[2])
		return
	if (way == NORTH || way == SOUTH)
		put_prop(x + ground_hash(seed, x, y, 94) % 2, y, /obj/structure/props/car_wreck/vertical)
		return
	switch (ground_hash(seed, x, y, 94) % 10)
		if (0, 1)
			put_prop(x, y, /obj/structure/props/car_wreck/van)
		if (2)
			put_prop(x, y, /obj/structure/props/car_wreck/truck)
		if (3, 4, 5)
			put_prop(x, y, /obj/structure/props/car_wreck/alt)
		else
			put_prop(x, y, /obj/structure/props/car_wreck)

/// Puts path on x, y of the map when that is on the square.
/datum/ground_source/outbreak/proc/put_prop(x, y, path)
	x -= left
	y -= bottom
	if (x >= 1 && y >= 1 && x <= GROUND_SQUARE && y <= GROUND_SQUARE)
		here.props[(y - 1) * GROUND_SQUARE + x] = path

/// Draws the streets and blocks of town C that lie on the square.
/datum/ground_source/outbreak/proc/draw_town(datum/outbreak_cell/C)
	// The street line or block each column and row of tiles belongs to: a number, minus for a street.
	var/list/columns = line_of(C.columns, left)
	var/list/rows = line_of(C.rows, bottom)
	for (var/y in 1 to GROUND_SQUARE)
		var/row = rows[y]
		if (!row)
			continue
		for (var/x in 1 to GROUND_SQUARE)
			var/column = columns[x]
			if (!column || (row > 0 && column > 0))
				continue
			var/code = ZC_ROAD
			if (!(row < 0 && column < 0))
				var/list/line = row < 0 ? C.rows[-row] : C.columns[-column]
				if (line[2] != 2 && (row < 0 ? y + bottom : x + left) - line[1] == (line[2] - 1) / 2)
					code = row < 0 ? ZC_ROAD_CENTER : ZC_ROAD_CENTER_UP
			var/index = (y - 1) * GROUND_SQUARE + x
			lay(index, code)
	leave_street_cars(C)
	var/list/done_columns = list()
	for (var/column in columns)
		if (column > 0 && !(column in done_columns))
			done_columns += column
	var/list/done_rows = list()
	for (var/row in rows)
		if (row > 0 && !(row in done_rows))
			done_rows += row
	for (var/column in done_columns)
		var/list/A = C.columns[column]
		for (var/row in done_rows)
			if (district_at(C, column, row) == "country")
				continue
			var/list/D = C.rows[row]
			draw_plan(block_plan(C, column, row), A[1] + A[2], D[1] + D[2])

/// Returns for each of the square's 32 tiles after start which line it lies on (minus its number), which gap after a line (its number), or 0 outside them all.
/datum/ground_source/outbreak/proc/line_of(list/lines, start)
	. = new /list(GROUND_SQUARE)
	var/number = 0
	for (var/n in 1 to GROUND_SQUARE)
		var/at = start + n
		while (number < lines.len && lines[number + 1][1] <= at)
			number++
		if (!number)
			.[n] = 0
		else if (at < lines[number][1] + lines[number][2])
			.[n] = -number
		else
			.[n] = number < lines.len ? number : 0

/// Draws the part of plan G, whose first tile is x0, y0 of the map, that lies on the square.
/datum/ground_source/outbreak/proc/draw_plan(datum/zombie_city_generator/block/G, x0, y0)
	var/first_x = max(x0, left + 1)
	var/last_x = min(x0 + G.w - 1, left + GROUND_SQUARE)
	var/first_y = max(y0, bottom + 1)
	var/last_y = min(y0 + G.h - 1, bottom + GROUND_SQUARE)
	if (first_x > last_x || first_y > last_y)
		return
	var/list/codes = here.codes
	var/list/props = here.props
	var/list/h_roofs = here.roofs
	var/list/h_tables = here.tables
	var/list/h_tiers = here.tiers
	var/list/g_cells = G.cells
	var/list/g_props = G.props
	var/list/g_roofs = G.roofs
	var/list/g_tables = G.tables
	var/list/g_tiers = G.tiers
	var/list/g_loose = G.loose
	var/list/g_facing = G.facing
	var/list/idx_keys = ground_index_keys()
	for (var/y in first_y to last_y)
		var/from = (y - y0) * G.w - x0 + 1
		var/onto = (y - bottom - 1) * GROUND_SQUARE - left
		for (var/x in first_x to last_x)
			var/i = from + x
			var/index = onto + x
			codes[index] = g_cells[i]
			props[index] = g_props[i]
			h_roofs[index] = g_roofs[i]
			h_tables[index] = g_tables[i]
			h_tiers[index] = g_tiers[i]
			if (g_loose[i])
				here.loose[idx_keys[index]] = g_loose[i]
			if (g_facing[i])
				here.facing[idx_keys[index]] = g_facing[i]
	if (G.lights.len)
		for (var/key in G.lights)
			var/i = text2num(key) - 1
			var/mx = x0 + (i % G.w)
			var/my = y0 + round(i / G.w)
			if (mx >= first_x && mx <= last_x && my >= first_y && my <= last_y)
				here.lights[idx_keys[(my - bottom - 1) * GROUND_SQUARE + mx - left]] = G.lights[key]
	if (G.tents.len)
		for (var/key in G.tents)
			var/i = text2num(key) - 1
			var/mx = x0 + (i % G.w)
			var/my = y0 + round(i / G.w)
			if (mx >= first_x && mx <= last_x && my >= first_y && my <= last_y)
				here.tents[idx_keys[(my - bottom - 1) * GROUND_SQUARE + mx - left]] = TRUE
	if (G.cars.len)
		for (var/key in G.cars)
			var/i = text2num(key) - 1
			var/mx = x0 + (i % G.w)
			var/my = y0 + round(i / G.w)
			if (mx >= first_x && mx <= last_x && my >= first_y && my <= last_y)
				var/list/part = G.cars[key]
				here.cars[idx_keys[(my - bottom - 1) * GROUND_SQUARE + mx - left]] = list(part[1], part[2], part[3], part[4], part[5] + x0 - 1, part[6] + y0 - 1)
	for (var/datum/zombie_city_building/D in G.layout.buildings)
		if (D.floors > 1)
			draw_upstairs(G, D, x0, y0)
		if (!D.marks)
			continue
		var/cx1 = max(x0 + D.x1 - 1, first_x)
		var/cx2 = min(x0 + D.x2 - 1, last_x)
		var/cy1 = max(y0 + D.y1 - 1, first_y)
		var/cy2 = min(y0 + D.y2 - 1, last_y)
		if (cx1 > cx2 || cy1 > cy2)
			continue
		var/list/entry = list(D, x0, y0)
		for (var/y in cy1 to cy2)
			var/onto = (y - bottom - 1) * GROUND_SQUARE - left
			for (var/x in cx1 to cx2)
				var/index = onto + x
				switch (codes[index])
					if (ZC_DOOR_HOUSE, ZC_DOOR_STORE, ZC_WINDOW, ZC_WINDOW_BROKEN)
						here.door_buildings[idx_keys[index]] = entry

/// Draws the upper floor of building D that lies on the square, or takes its stairs away when it has none in this map.
/datum/ground_source/outbreak/proc/draw_upstairs(datum/zombie_city_generator/block/G, datum/zombie_city_building/D, x0, y0)
	var/first_x = max(x0 + D.x1 - 1, left + 1)
	var/last_x = min(x0 + D.x2 - 1, left + GROUND_SQUARE)
	var/first_y = max(y0 + D.y1 - 1, bottom + 1)
	var/last_y = min(y0 + D.y2 - 1, bottom + GROUND_SQUARE)
	if (first_x > last_x || first_y > last_y)
		return
	var/up = has_upstairs(D, x0, y0)
	var/list/idx_keys = ground_index_keys()
	for (var/y in first_y to last_y)
		for (var/x in first_x to last_x)
			var/i = (y - y0) * G.w + x - x0 + 1
			var/index = (y - bottom - 1) * GROUND_SQUARE + x - left
			if (up)
				here.upstairs[idx_keys[index]] = G.upstairs["[i]"]
			else if (i == D.stairs_tile)
				here.props[index] = null
				here.facing -= idx_keys[index]

// ---------------------------------------------------------------- what the loader asks

/datum/ground_source/outbreak/turf_path(x, y)
	return paths[here.codes[(y - bottom - 1) * GROUND_SQUARE + x - left]]

/datum/ground_source/outbreak/area_at(x, y)
	return here.roofs[(y - bottom - 1) * GROUND_SQUARE + x - left] ? indoors : outdoors

/datum/ground_source/outbreak/furnish(turf/T)
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/index = (wy - bottom - 1) * GROUND_SQUARE + wx - left
	switch (here.codes[index])
		if (ZC_DOOR_HOUSE)
			close_up(T, new /obj/structure/simple_door/key_door/anyone/singledoor/housedoor(T))
		if (ZC_DOOR_STORE)
			close_up(T, new /obj/structure/simple_door/key_door/anyone/doubledoor/steel/store_door(T))
		if (ZC_DOOR_INNER)
			new /obj/structure/simple_door/key_door/anyone/singledoor/privacy(T)
		if (ZC_WINDOW)
			// The pane holds its own frame, which stays when it breaks.
			new /obj/structure/window/classic/metal(T)
			close_up(T)
			if (here.roofs[index] == OUTBREAK_WOOD_ROOF)
				hang_curtain(T)
		if (ZC_WINDOW_BROKEN)
			var/obj/structure/window_frame/metal/frame = new(T)
			frame.jagged = TRUE
			close_up(T)
	switch (here.roofs[index])
		if (OUTBREAK_WOOD_ROOF)
			if (streamed_ground)
				streamed_ground.spawn_roof(/obj/roof/wood/zombie_city, T)
			else
				new /obj/roof/wood/zombie_city(T)
		if (OUTBREAK_CONCRETE_ROOF)
			if (streamed_ground)
				streamed_ground.spawn_roof(/obj/roof/concrete/zombie_city, T)
			else
				new /obj/roof/concrete/zombie_city(T)
	var/key = ground_index_keys()[index]
	var/light = here.lights.len ? here.lights[key] : null
	if (light)
		hang_light(T, light)
	var/path = here.props[index]
	var/list/part = here.cars.len ? here.cars[key] : null
	if (path == /obj/structure/props/stove)
		// One that cooks, with no wood in it.
		var/obj/structure/oven/stove/S = new(T)
		S.fuel = 0
		path = null
	else if (ispath(path, /mob/living/simple_animal))
		if (animal_left(T))
			new path(T)
		path = null
	else if (!path && !here.roofs[index] && !light && !part)
		overgrow(T, here.codes[index])
	if (path)
		var/atom/movable/AM = (path == /obj/structure/wild/tree/live_tree && streamed_ground) ? streamed_ground.spawn_live_tree(T) : new path(T)
		var/way = here.facing.len ? here.facing[key] : null
		if (way)
			AM.set_dir(way)
		if (istype(AM, /obj/structure/outbreak_body))
			var/obj/structure/outbreak_body/B = AM
			B.from_before(src)
		else if (istype(AM, /obj/structure/wild/tree))
			outbreak_season_tree(AM)
		else if (istype(AM, /obj/structure/farming/plant))
			outbreak_ripen(AM, ground_hash(seed, wx, wy, 135))
		else if (here.tables[index] && (istype(AM, /obj/structure/closet) || istype(AM, /obj/item/weapon/storage)))
			stock_first(AM)
	if (here.tents.len && here.tents[key])
		new /obj/structure/tent(T)
	if (part)
		new /obj/structure/outbreak_car(T, part)
	var/list/lying = here.loose.len ? here.loose[key] : null
	if (lying)
		outbreak_roll_loot(T, lying[1], lying[2])
	var/list/over = here.upstairs.len ? here.upstairs[key] : null
	if (over)
		raise(T, over)

/// Fills O by what kind of building it stands in, when it was placed and when it fills again.
/datum/ground_source/outbreak/stock(obj/O)
	var/wx = streamed_ground.world_x(O)
	var/wy = streamed_ground.world_y(O)
	var/datum/ground_square/S = streamed_ground.square_at(wx, wy)
	if (!S)
		return
	turn_to(S)
	var/index = (wy - bottom - 1) * GROUND_SQUARE + wx - left
	var/table = here.tables[index]
	if (!table)
		return
	// Whoever came before left one cupboard in three alone.
	if (looted_at(wx, wy) && prob(65))
		return
	outbreak_roll_loot(O, outbreak_loot_for(O, table), here.tiers[index])
	if (istype(O, /obj/structure/closet/fridge))
		spoil_stock(O)

/// Hangs a curtain in half of the windows of homes, some of them drawn. Returns it, or null.
/datum/ground_source/outbreak/proc/hang_curtain(turf/T, salt = 92)
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/roll = ground_hash(seed, wx, wy, salt) % 100
	if (roll < 20)
		return new /obj/structure/curtain(T)
	if (roll < 50)
		return new /obj/structure/curtain/open(T)
	return null

// ---------------------------------------------------------------- places

/// Returns the name of the place x, y is in or near.
/datum/ground_source/outbreak/proc/place_name(x, y)
	var/datum/outbreak_cell/C = cell_at(round((x - 1) / OUTBREAK_CELL), round((y - 1) / OUTBREAK_CELL))
	return C?.name

/// Returns the towns nearest the middle of the county, at most count.
/datum/ground_source/outbreak/proc/middle_towns(count)
	. = list()
	var/mid_x = round((cells_x - 1) / 2)
	var/mid_y = round((cells_y - 1) / 2)
	var/max_ring = max(mid_x, cells_x - 1 - mid_x, mid_y, cells_y - 1 - mid_y)
	for (var/ring in 0 to max_ring)
		for (var/i in max(0, mid_x - ring) to min(cells_x - 1, mid_x + ring))
			for (var/j in max(0, mid_y - ring) to min(cells_y - 1, mid_y + ring))
				if (max(abs(i - mid_x), abs(j - mid_y)) != ring || cell_kind(i, j) != "town")
					continue
				. += cell_at(i, j)
				if (length(.) >= count)
					return

/// Returns list(x, y) of a free tile in some building of town C that is one of kinds (loot tables or kinds of building), or null.
/datum/ground_source/outbreak/proc/work_spot(datum/outbreak_cell/C, list/kinds)
	if ("farm" in kinds)
		var/list/farms = list()
		for (var/number in 1 to C.lots.len)
			if (C.lots[number][5] == "farm")
				farms += number
		if (farms.len)
			var/number = pick(farms)
			var/list/free = free_floor(lot_plan(C, number), list("house"))
			if (free.len)
				var/list/at = pick(free)
				return list(C.lots[number][1] + at[1] - 1, C.lots[number][2] + at[2] - 1)
	var/static/list/special_kinds = list("hospital" = "medical", "police" = "police", "firestation" = "fire", "garage" = "garage")
	var/list/blocks = list()
	for (var/key in C.specials)
		if (special_kinds[C.specials[key]] in kinds)
			blocks += key
	var/list/shops = list()
	for (var/column in 1 to C.columns.len - 1)
		for (var/row in 1 to C.rows.len - 1)
			if (district_at(C, column, row) in list("commercial", "downtown"))
				shops += "[column],[row]"
	shops = shuffle(shops)
	blocks += shops.Copy(1, min(shops.len, 12) + 1)
	for (var/key in blocks)
		var/comma = findtext(key, ",")
		var/column = text2num(copytext(key, 1, comma))
		var/row = text2num(copytext(key, comma + 1))
		var/list/free = free_floor(block_plan(C, column, row), kinds)
		if (!free.len)
			continue
		var/list/at = pick(free)
		var/list/A = C.columns[column]
		var/list/D = C.rows[row]
		var/x = A[1] + A[2] + at[1] - 1
		var/y = D[1] + D[2] + at[2] - 1
		if (!streamed_ground.home_at(x, y))
			return list(x, y)
	return null

/// Returns the free floor tiles, as list(x, y) in plan G, of its buildings that are one of kinds.
/datum/ground_source/outbreak/proc/free_floor(datum/zombie_city_generator/block/G, list/kinds)
	. = list()
	for (var/datum/zombie_city_building/D in G.layout.buildings)
		if (!(D.table in kinds) && !(D.kind in kinds))
			continue
		for (var/x in D.x1 + 1 to D.x2 - 1)
			for (var/y in D.y1 + 1 to D.y2 - 1)
				if (!G.props[G.index(x, y)] && !G.is_door(G.cell(x, y)) && G.passable(G.cell(x, y)))
					. += list(list(x, y))

/// Returns list(x, y) of a free indoor tile in some house of town C, or null.
/datum/ground_source/outbreak/proc/house_spot(datum/outbreak_cell/C)
	for (var/attempt in 1 to 40)
		var/column = rand(1, C.columns.len - 1)
		var/row = rand(1, C.rows.len - 1)
		if (district_at(C, column, row) != "residential")
			continue
		var/datum/zombie_city_generator/block/G = block_plan(C, column, row)
		var/list/free = list()
		for (var/i in 1 to G.w * G.h)
			// Not in a house that others have boarded up.
			if (G.roofs[i] == OUTBREAK_WOOD_ROOF && G.tables[i] != "survivor" && !G.props[i] && !G.is_door(G.cells[i]) && G.passable(G.cells[i]) && G.cells[i] != ZC_WINDOW_BROKEN)
				free += i
		if (!free.len)
			continue
		var/at = pick(free) - 1
		var/list/A = C.columns[column]
		var/list/D = C.rows[row]
		var/x = A[1] + A[2] + at % G.w
		var/y = D[1] + D[2] + round(at / G.w)
		if (!streamed_ground.home_at(x, y))
			return list(x, y)
	return null

#undef COUNTY_HIGHWAY
#undef COUNTY_PLANS_KEPT
#undef COUNTY_CELLS_KEPT
#undef COUNTY_SQUARES_KEPT
#undef COUNTY_PATCH
#undef COUNTY_SLOT
