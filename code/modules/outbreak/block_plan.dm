// One block of a town, or one farm, of the Outbreak county (county.dm). The
// zombie city's planner (zombie_city/generator.dm) does the work on a grid of
// just that size, with its own rooms, furniture and loot spots.

/datum/zombie_city_generator/block
	/// Tile -> the roof over it.
	var/list/roofs
	/// Tile -> the loot table and tier of its building.
	var/list/tables
	var/list/tiers
	/// Tile -> list(table, tier) for what lies about there.
	var/list/loose
	/// Tile -> the way a seat there faces.
	var/list/facing
	/// Tile number as text -> the light over it.
	var/list/lights = list()
	/// Tile number as text -> TRUE where a canopy stands over what is there.
	var/list/tents = list()
	/// Tile number as text -> the part of a car that stands there (cars.dm).
	var/list/cars = list()
	/// Front right corners of its cars, as list(x, y).
	var/list/parked = list()

/datum/zombie_city_generator/block/New(seed, new_w, new_h)
	..(seed, 1, 1, 0)
	w = new_w
	h = new_h
	layout.width = w
	layout.height = h
	var/size = w * h
	cells = new /list(size)
	props = new /list(size)
	blocked = new /list(size)
	owner = new /list(size)
	roofs = new /list(size)
	tables = new /list(size)
	tiers = new /list(size)
	loose = new /list(size)
	facing = new /list(size)

/datum/zombie_city_generator/block/turf_path(code)
	switch (code)
		if (ZC_COUNTRY)
			return /turf/floor/grass
		if (ZC_WATER)
			return /turf/floor/beach/water
		if (ZC_SHORE)
			return /turf/floor/beach/sand
		if (ZC_FIELD)
			return /turf/floor/dirt/ploughed
		if (ZC_GRAVEL)
			return /turf/floor/gravel
		if (ZC_ROAD_CENTER_UP)
			return /turf/floor/plating/road/yellowline_center/upright
	return ..()

/// Plans a street block of the given district, with a sidewalk all round. special is the one building on it, or null.
/datum/zombie_city_generator/block/proc/fill(district, special)
	fill_rect(1, 1, w, h, ZC_SIDEWALK)
	var/datum/zombie_city_block/B = new
	B.x1 = 1
	B.y1 = 1
	B.x2 = w
	B.y2 = h
	B.district = district
	B.special = special
	switch (district)
		if ("downtown")
			B.density = rng.chance(60) ? "dense" : "infested"
		if ("commercial")
			B.density = rng.chance(50) ? "normal" : "dense"
		else
			B.density = rng.chance(60) ? "sparse" : "normal"
	layout.blocks += B
	if (!special && rng.chance(district == "residential" ? 7 : 4))
		// A park or a car park.
		fill_open(2, 2, w - 1, h - 1, district)
	else
		fill_block(B)
	if (district == "downtown" || district == "commercial")
		lights["[index(1, 1)]"] = /obj/structure/light_fixture/electric/led/street_lamp/outbreak
	finish()

/// Homes stand apart, with a front lawn, a drive and a back garden. Everything else fills its lot.
/datum/zombie_city_generator/block/fill_row(datum/zombie_city_block/B, x1, y1, x2, y2, facing)
	if (B.district != "residential")
		return ..()
	fill_rect(x1, y1, x2, y2, ZC_YARD_GRASS)
	var/deep = y2 - y1 + 1
	var/x = x1
	while (x2 - x + 1 >= 14)
		var/wide = rng.between(14, 18)
		// What would be left over goes to this one.
		if (x2 - x + 1 - wide < 14)
			wide = min(x2 - x + 1, 20)
		home_lot(B, x, y1, x + wide - 1, y2, facing, wide, deep)
		x += wide
	for (var/n in 1 to 3)
		if (x <= x2)
			plant(rng.between(x, x2), rng.between(y1, y2))

/// Plans one home on the lot from x1, y1 to x2, y2.
/datum/zombie_city_generator/block/proc/home_lot(datum/zombie_city_block/B, x1, y1, x2, y2, facing, wide, deep)
	var/lawn = min(3, deep - 11)
	var/house_wide = min(rng.between(10, 13), wide - 4)
	var/house_deep = min(rng.between(9, 11), deep - lawn - 1)
	var/drive_east = rng.chance(50)
	var/house_x = drive_east ? x1 + 1 : x2 - house_wide
	var/front = facing == NORTH ? y2 - lawn : y1 + lawn
	var/back = facing == NORTH ? front - house_deep + 1 : front + house_deep - 1
	// The drive runs from the street past the house, sometimes with a car on it.
	var/drive_x = drive_east ? x2 - 1 : x1
	var/drive_end = facing == NORTH ? front - 5 : front + 5
	fill_rect(drive_x, min(drive_end, facing == NORTH ? y2 : y1), drive_x + 1, max(drive_end, facing == NORTH ? y2 : y1), ZC_YARD_PAVED)
	if (rng.chance(45))
		var/low = facing == NORTH ? front - 4 : front + 1
		if (!rng.chance(60) || !park(drive_x, low, rng.chance(70) ? turn(facing, 180) : facing))
			set_prop(drive_x, low, /obj/structure/props/car_wreck/vertical)
	// A path to the front door is left as grass; the door is picked with the house.
	var/datum/zombie_city_building/D = new_building(B, house_x, min(front, back), house_x + house_wide - 1, max(front, back), "house")
	D.facing = facing
	paint_building(D, B)
	var/fence_y = facing == NORTH ? y1 : y2
	if (abs(fence_y - back) >= 3 && rng.chance(55))
		// A fence round the back garden, open beside the drive.
		for (var/x in x1 to x2)
			set_prop(x, fence_y, /obj/structure/grille/fence/picket)
		for (var/y in min(back, fence_y) to max(back, fence_y))
			set_prop(drive_east ? x1 : x2, y, /obj/structure/grille/fence/picket)
	for (var/n in 1 to rng.between(1, 4))
		plant(rng.between(x1, x2), rng.between(min(back, fence_y), max(back, fence_y)))
	if (rng.chance(40))
		plant(rng.between(x1, x2), facing == NORTH ? y2 : y1)
	if (abs(fence_y - back) >= 4 && rng.chance(22))
		garden(rng.between(x1 + 1, x2 - 3), facing == NORTH ? fence_y + 1 : fence_y - 2)

/// Homes have a back door as well.
/datum/zombie_city_generator/block/furnish_building(datum/zombie_city_building/D, datum/zombie_city_block/B)
	if (D.kind == "house" && !planning_upper && !fits_home(D.x2 - D.x1 - 1, D.y2 - D.y1 - 1))
		add_door(D, rng.between(D.x1 + 1, D.x2 - 1), D.facing == NORTH ? D.y1 : D.y2, ZC_DOOR_HOUSE)
	var/list/trade = D.kind == "workshop" && !planning_upper ? workshop_trade() : null
	if (trade)
		D.table = trade[1]
	if (!furnish_other(D, B))
		..()
	place_bench(D, trade?[2])
	place_mannequins(D)

/// Returns TRUE when a house with this much room inside gets the rooms of a home.
/datum/zombie_city_generator/block/proc/fits_home(width, depth)
	return width >= 8 && width <= 12 && depth >= 7 && depth <= 10

/datum/zombie_city_generator/block/layout_rooms(datum/zombie_city_building/D, datum/zombie_city_block/B, ix1, ix2, width, depth)
	if (D.kind == "house" && !planning_upper && fits_home(width, depth))
		return layout_home(D, ix1, ix2, width, depth)
	return ..()

/// Lays out a home. The front door opens on the living room, with a bedroom beside it. Behind them are the kitchen, with the
/// back door, and the bathroom, and a second bedroom when there is room for one.
/datum/zombie_city_generator/block/proc/layout_home(datum/zombie_city_building/D, ix1, ix2, width, depth)
	// Counted from the side the living room is on, which is where the front door is.
	var/mirrored = D.front_door_x - ix1 + 1 > width - 4
	var/first = mirrored ? ix2 : ix1
	var/way = mirrored ? -1 : 1
	var/deep = depth >= 9 || (depth == 8 && rng.chance(50)) ? 4 : 3
	var/wall_y = depth_row(D, deep)
	for (var/x in ix1 to ix2)
		set_cell(x, wall_y, ZC_WALL_INNER)
	// The front.
	var/divide = width - 4 // tiles from the first to the wall beside the bedroom
	for (var/k in 0 to depth - 1)
		set_cell(first + way * divide, depth_row(D, k), ZC_WALL_INNER)
	add_room(D, first, depth_row(D, 0), first + way * (divide - 1), depth_row(D, deep - 1), "living")
	add_room(D, first + way * (divide + 1), depth_row(D, 0), first + way * (width - 1), depth_row(D, deep - 1), "bedroom")
	add_door(D, first + way * divide, depth_row(D, 1), ZC_DOOR_INNER)
	// The back.
	var/kitchen = divide
	if (width >= 11)
		kitchen = divide - 4
		for (var/k in deep + 1 to depth - 1)
			set_cell(first + way * kitchen, depth_row(D, k), ZC_WALL_INNER)
		add_room(D, first + way * (kitchen + 1), depth_row(D, deep + 1), first + way * (divide - 1), depth_row(D, depth - 1), "bathroom")
		add_door(D, first + way * (kitchen + 2), wall_y, ZC_DOOR_INNER)
	add_room(D, first, depth_row(D, deep + 1), first + way * (kitchen - 1), depth_row(D, depth - 1), "kitchen")
	add_door(D, first + way * (kitchen - 1), wall_y, ZC_DOOR_INNER)
	add_door(D, first, D.facing == NORTH ? D.y1 : D.y2, ZC_DOOR_HOUSE)
	add_room(D, first + way * (divide + 1), depth_row(D, deep + 1), first + way * (width - 1), depth_row(D, depth - 1), width >= 11 ? "bedroom" : "bathroom")
	add_door(D, first + way * (divide + 2), wall_y, ZC_DOOR_INNER)

/// Furniture a room is never without, most needed first, each as list(path, TRUE when it is in the way).
/datum/zombie_city_generator/block/proc/room_needs(kind)
	switch (kind)
		if ("living")
			return list(list(/obj/structure/bed/chair/sofa, FALSE), list(/obj/structure/bookcase, TRUE), list(/obj/structure/closet/cabinet, TRUE), list(/obj/structure/TV, TRUE))
		if ("kitchen")
			return list(list(/obj/structure/closet/fridge, TRUE), list(/obj/structure/props/stove, TRUE), list(/obj/structure/sink, FALSE), list(/obj/structure/closet/cabinet, TRUE), list(/obj/structure/closet/cabinet, TRUE))
		if ("bedroom")
			return list(list(/obj/structure/bed/padded, FALSE), list(/obj/structure/closet/wardrobe, TRUE), list(/obj/structure/table/nightstand, TRUE))
		if ("landing")
			return list(list(/obj/structure/bookcase, TRUE), list(/obj/structure/closet/cabinet, TRUE), list(/obj/structure/bed/chair/wood, FALSE))
		if ("bathroom")
			return list(list(/obj/structure/toilet, FALSE), list(/obj/structure/sink, FALSE), list(/obj/structure/closet/cabinet/first_aid, FALSE))
		if ("storage", "stockroom")
			return list(list(/obj/structure/closet/crate, TRUE), list(/obj/structure/closet, TRUE))
		if ("office")
			return list(list(/obj/structure/table/modern, TRUE), list(/obj/structure/closet/cabinet, TRUE))
		if ("ward", "surgery", "pharmacy")
			return list(list(/obj/structure/closet/cabinet/first_aid, FALSE), list(/obj/structure/closet/cabinet, TRUE))
		if ("armory", "locker")
			return list(list(/obj/structure/closet, TRUE), list(/obj/structure/closet, TRUE), list(/obj/structure/closet/safe, TRUE))
		if ("garage")
			return list(list(/obj/structure/closet/crate, TRUE), list(/obj/structure/closet, TRUE))
	return list()

/datum/zombie_city_generator/block/furnish_room(datum/zombie_city_room/R, datum/zombie_city_building/D, datum/zombie_city_block/B)
	if (R.x2 - R.x1 >= 2 && R.y2 - R.y1 >= 2)
		var/list/places = list()
		for (var/x in R.x1 to R.x2)
			for (var/y in R.y1 to R.y2)
				if ((x == R.x1 || x == R.x2 || y == R.y1 || y == R.y2) && !props[index(x, y)] && !beside_door(x, y))
					places += list(list(x, y))
		rng.shuffle(places)
		var/n = 0
		for (var/list/need in room_needs(R.kind))
			if (++n > places.len - 1)
				break
			set_prop(places[n][1], places[n][2], need[1], need[2])
	..()

/// Homes are not as crammed as the zombie city's.
/datum/zombie_city_generator/block/room_fill(kind)
	. = ..()
	switch (kind)
		if ("living", "kitchen", "bedroom", "bathroom", "landing")
			return round(. / 3)

/// Plans a lone place by the highway. way is the side the road is on, when that is south or north.
/datum/zombie_city_generator/block/proc/fill_lot(kind, way)
	var/datum/zombie_city_block/B = new
	B.x1 = 1
	B.y1 = 1
	B.x2 = w
	B.y2 = h
	B.district = "residential"
	B.density = "sparse"
	layout.blocks += B
	fill_rect(1, 1, w, h, ZC_YARD_GRASS)
	if (fill_other_lot(B, kind, way))
		finish()
		return
	switch (kind)
		if ("house")
			add_lone(B, 5, 5, 5 + rng.between(9, 12), 5 + rng.between(8, 10), "house", way)
			for (var/n in 1 to 5)
				plant(rng.between(1, w), rng.between(1, h))
		if ("station")
			fill_rect(1, 1, w, h, ZC_PARKING)
			B.district = "commercial"
			if (way == SOUTH)
				add_lone(B, 7, 10, 20, h - 1, "garage", way)
			else
				add_lone(B, 7, 2, 20, h - 9, "garage", way)
		if ("farm")
			// The house and the barn stand by the road, the field lies behind.
			var/front = way == SOUTH ? 3 : h - 14
			add_lone(B, 4, front, 4 + rng.between(9, 12), front + rng.between(8, 10), "house", way)
			fill_rect(21, front, w - 2, front + 11, ZC_YARD_DIRT)
			add_lone(B, 24, front + 1, w - 4, front + 10, "warehouse", way)
			var/field = way == SOUTH ? 18 : 3
			fill_rect(3, field, w - 2, field + h - 21, ZC_FIELD)
			sow(4, field + 1, w - 3, field + h - 22)
			set_prop(18, front + 6, /obj/structure/sink/well)
			if (rng.chance(35))
				set_prop(22, front + 8, /obj/structure/closet/crate/rover_trailer/goods)
			// Most farms keep animals, in a pen at the barn's end of the field.
			if (rng.chance(75))
				var/near = way == SOUTH ? 17 : 13
				if (rng.chance(45))
					set_prop(22, front + 4, /obj/structure/closet/crate/rover_trailer/goods/livestock)
				pen(28, way == SOUTH ? near : near - 9, w - 2, way == SOUTH ? near + 9 : near, 34, way)
	finish()

/// Adds a building of a kind that does not stand in a row.
/datum/zombie_city_generator/block/proc/add_lone(datum/zombie_city_block/B, x1, y1, x2, y2, kind, way)
	var/datum/zombie_city_building/D = new_building(B, x1, y1, x2, y2, kind)
	D.facing = way
	paint_building(D, B)
	return D

/// Puts a tree at x, y when it is grass away from every door.
/datum/zombie_city_generator/block/proc/plant(x, y)
	if (cell(x, y) == ZC_YARD_GRASS && !props[index(x, y)] && !no_tree_at(x, y))
		set_prop(x, y, /obj/structure/wild/tree/live_tree)

/// Notes roofs, loot and which way seats face, once everything stands.
/datum/zombie_city_generator/block/proc/finish()
	mark_buildings()
	// Tiles something wider than one tile lies over.
	var/list/covered = new /list(w * h)
	for (var/datum/zombie_city_building/D in layout.buildings)
		if (D.kind == "garage")
			place_pumps(D)
		var/roof = D.kind == "house" ? OUTBREAK_WOOD_ROOF : OUTBREAK_CONCRETE_ROOF
		for (var/x in D.x1 to D.x2)
			for (var/y in D.y1 to D.y2)
				var/i = index(x, y)
				tables[i] = D.table
				tiers[i] = D.tier
				// Outer walls stand in daylight.
				if (x == D.x1 || x == D.x2 || y == D.y1 || y == D.y2)
					if (is_wall(cells[i]))
						continue
				roofs[i] = roof
		for (var/datum/zombie_city_room/R in D.rooms)
			if (R.level != 1)
				continue
			var/x = round((R.x1 + R.x2) / 2)
			var/y = round((R.y1 + R.y2) / 2)
			if (passable(cell(x, y)) && !is_door(cell(x, y)))
				lights["[index(x, y)]"] = /obj/structure/light_fixture/electric/pendant
		fit_wide(D, covered)
		if (!open_ways(D, covered))
			fit_wide(D, covered, TRUE)
			open_ways(D, covered)
	for (var/key in loot_cells)
		var/list/spot = loot_cells[key]
		loose[text2num(key)] = list(spot[2], spot[3])
	stock_shelves()
	for (var/y in 1 to h)
		for (var/x in 1 to w)
			var/i = index(x, y)
			var/path = props[i]
			if (!path)
				continue
			if (ispath(path, /obj/structure/bed/chair))
				if (!facing[i])
					facing[i] = away_from_wall(x, y)
			else if (ispath(path, /obj/structure/props/car_wreck) && !roofs[i])
				if (!room_for(path, x, y, covered))
					props[i] = null
				else if (!ispath(path, /obj/structure/props/car_wreck/vertical) && cells[i] == ZC_PARKING && rng.chance(30))
					// Not every car in a car park is a wreck.
					props[i] = null
					park(x, y, rng.chance(50) ? EAST : WEST, covered)
			// Doors are planned after the trees of a park.
			else if (tree_clearance_type(path) && no_tree_at(x, y))
				props[i] = null
	raise_buildings()
	// Free planning-only grids once the cached block plan is finalized (blocked stays for probe ways_out).
	owner = null
	loot_cells = null
	door_cells = null
	stairs_cells = null

/// Takes away the fuel tanks and wrecks in building D that lie over a wall or something else, and notes the tiles of the others in covered. With gone, takes all of them away again.
/datum/zombie_city_generator/block/proc/fit_wide(datum/zombie_city_building/D, list/covered, gone = FALSE)
	for (var/x in D.x1 to D.x2)
		for (var/y in D.y1 to D.y2)
			var/i = index(x, y)
			var/obj/path = props[i]
			if (!path || (initial(path.bound_width) <= world.icon_size && initial(path.bound_height) <= world.icon_size))
				continue
			if (gone || !room_for(path, x, y, covered))
				props[i] = null
				blocked[i] = FALSE
				if (!gone)
					continue
			for (var/over_x in x to x + round(initial(path.bound_width) / world.icon_size) - 1)
				for (var/over_y in y to y + round(initial(path.bound_height) / world.icon_size) - 1)
					blocked[index(over_x, over_y)] = !gone
					covered[index(over_x, over_y)] = !gone

/// Takes away furniture that shuts off a part of building D, so that nobody starts or gets stuck behind it. One comes in by the tiles from, or by its doors. Returns FALSE when that was not enough.
/datum/zombie_city_generator/block/proc/open_ways(datum/zombie_city_building/D, list/covered, list/from = null)
	var/list/reached = new /list(w * h)
	var/list/queue = list()
	for (var/i in from || D.door_cells)
		reached[i] = TRUE
		queue += i
	spread_ways(D, reached, queue)
	// Twice, for corners two tiles deep.
	for (var/pass in 1 to 2)
		for (var/y in D.y1 + 1 to D.y2 - 1)
			for (var/x in D.x1 + 1 to D.x2 - 1)
				var/here = index(x, y)
				if (reached[here] || blocked[here] || !passable(cells[here]))
					continue
				for (var/i in list(here - 1, here + 1, here - w, here + w))
					if (blocked[i] && !covered[i] && passable(cells[i]) && (reached[i - 1] || reached[i + 1] || reached[i - w] || reached[i + w]))
						props[i] = null
						blocked[i] = FALSE
						reached[i] = TRUE
						spread_ways(D, reached, list(i))
						break
	for (var/y in D.y1 + 1 to D.y2 - 1)
		for (var/x in D.x1 + 1 to D.x2 - 1)
			var/here = index(x, y)
			if (!reached[here] && !blocked[here] && passable(cells[here]))
				return FALSE
	return TRUE

/// Marks in reached every free tile inside building D that can be walked to from the tiles in queue.
/datum/zombie_city_generator/block/proc/spread_ways(datum/zombie_city_building/D, list/reached, list/queue)
	for (var/n = 1, n <= queue.len, n++)
		var/from = queue[n]
		for (var/i in list(from - 1, from + 1, from - w, from + w))
			if (i < 1 || i > cells.len || reached[i] || blocked[i] || !passable(cells[i]))
				continue
			var/x = (i - 1) % w + 1
			var/y = round((i - 1) / w) + 1
			if (x <= D.x1 || x >= D.x2 || y <= D.y1 || y >= D.y2)
				continue
			reached[i] = TRUE
			queue += i

/// Leaves a car facing way with its lowest tile on x, y. Returns FALSE when there is no room.
/datum/zombie_city_generator/block/proc/park(x, y, way, list/covered = null)
	var/kind = outbreak_car_kind(rng.between(0, 99))
	var/long = outbreak_car_kinds()[kind][2]
	var/list/corner = outbreak_car_corner(x, y, way, long)
	var/list/part = list()
	for (var/a in 0 to 1)
		for (var/b in 0 to long - 1)
			var/list/at = outbreak_car_place(corner[1], corner[2], way, a, b)
			if (at[1] < 1 || at[2] < 1 || at[1] > w || at[2] > h)
				return FALSE
			var/i = index(at[1], at[2])
			// What was put on a tile covered by the wreck this takes the place of is not in the way.
			if (!passable(cells[i]) || props[i] || cars["[i]"] || roofs[i] || is_door(cells[i]) || near_door(at[1], at[2], 1))
				return FALSE
			if (covered && covered[i] && (at[1] - x > 2 || at[2] - y > 1))
				return FALSE
			part["[i]"] = list(kind, a, b, way, corner[1], corner[2])
	cars += part
	parked += list(corner)
	for (var/key in part)
		var/i = text2num(key)
		blocked[i] = TRUE
		if (covered)
			covered[i] = TRUE
	return TRUE

/// Returns TRUE when the wide thing path fits on free tiles with its corner at x, y, away from doors, and notes the tiles as covered.
/datum/zombie_city_generator/block/proc/room_for(obj/path, x, y, list/covered)
	var/last_x = x + round(initial(path.bound_width) / world.icon_size) - 1
	var/last_y = y + round(initial(path.bound_height) / world.icon_size) - 1
	for (var/over_x in x to last_x)
		for (var/over_y in y to last_y)
			var/i = index(over_x, over_y)
			if (over_x > w || over_y > h || covered[i] || cars["[i]"] || !passable(cells[i]) || (props[i] && i != index(x, y)) || near_door(over_x, over_y, 1) || owner[i] != owner[index(x, y)])
				return FALSE
	for (var/over_x in x to last_x)
		for (var/over_y in y to last_y)
			covered[index(over_x, over_y)] = TRUE
	return TRUE

/// Returns the way that looks out into the room from beside a wall at x, y: a seat has its back to the wall.
/datum/zombie_city_generator/block/proc/away_from_wall(x, y)
	for (var/way in list(NORTH, SOUTH, EAST, WEST))
		var/dx = way == EAST ? 1 : (way == WEST ? -1 : 0)
		var/dy = way == NORTH ? 1 : (way == SOUTH ? -1 : 0)
		if (!passable(cell(x + dx, y + dy)) && passable(cell(x - dx, y - dy)))
			return turn(way, 180)
	return SOUTH
