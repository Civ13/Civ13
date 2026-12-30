// The second floor of the towns' buildings.
//
// Once a block is planned (block_plan.dm), some of its buildings get another
// floor on top. Its walls and inside doors stand over those of the ground
// floor, and its rooms get furniture and loot of their own. The stairs take a
// free tile of the ground floor beside a wall. All of it is picked with a
// generator of its own, so the ground floor comes out as it did in worlds
// from before there were upper floors.
//
// Up there everything is a piece or a fitting of storey 1 on the same tiles
// (multiz/loft_storeys.dm), and is written down with them.

/datum/zombie_city_building
	/// Tile its stairs stand on, or 0.
	var/stairs_tile = 0

/datum/zombie_city_generator/block
	/// Tile number as text -> what is over it, as list(cell code, prop, way it faces, light, loot table, tier), and where a railing keeps people out of the stairwell also list(its type, the side it is along). Null when no building has an upper floor.
	var/list/upstairs = null

/// Returns the percent chance that a building of the given kind has an upper floor.
/datum/zombie_city_generator/block/proc/upper_chance(kind)
	switch (kind)
		if ("hospital", "police")
			return 100
		if ("apartment")
			return 80
		if ("office")
			return 70
		if ("house")
			return 35
	return 0

// The zombie city's own way of choosing would draw from the generator of the ground floor.
/datum/zombie_city_generator/block/two_storey_chance(kind)
	return 0

/datum/zombie_city_generator/block/passable(code)
	return code != ZC_SKY && ..()

/// Gives some of the buildings an upper floor, once the ground floor of all is done.
/datum/zombie_city_generator/block/proc/raise_buildings()
	var/datum/zombie_city_rng/below = rng
	rng = new(layout.seed + 7)
	for (var/datum/zombie_city_building/D in layout.buildings)
		if (!rng.chance(upper_chance(D.kind)))
			continue
		var/list/flight = find_flight(D)
		if (!flight)
			continue
		if (!upstairs)
			upstairs = list()
			layout.upper_z = 2
			other_cells = new /list(w * h)
			other_props = new /list(w * h)
			other_blocked = new /list(w * h)
		var/i = flight[1]
		var/list/floor = plan_over(D, i, flight[2])
		if (!floor)
			continue
		D.floors = 2
		D.stairs_tile = i
		props[i] = /obj/structure/loft_stairs/built
		facing[i] = flight[2]
		upstairs += floor
	rng = below
	other_cells = null
	other_props = null
	other_blocked = null
	other_loot_cells = null
	other_door_cells = null

/// Returns list(tile, way they climb) for stairs in building D that leave the way free to every room on both floors, or null.
/datum/zombie_city_generator/block/proc/find_flight(datum/zombie_city_building/D)
	var/list/places = list()
	for (var/x in D.x1 + 1 to D.x2 - 1)
		for (var/y in D.y1 + 1 to D.y2 - 1)
			var/i = index(x, y)
			if (!props[i] && !blocked[i] && !loose[i] && passable(cells[i]) && !is_door(cells[i]))
				places += list(list(x, y))
	rng.shuffle(places)
	// The hall first, then the room the front door opens on.
	var/list/first = list()
	var/list/other = list()
	for (var/list/place in places)
		if (abs(place[2] - depth_row(D, 0)) <= 3)
			first += list(place)
		else
			other += list(place)
	for (var/list/place in first + other)
		var/x = place[1]
		var/y = place[2]
		if (is_door(cell(x + 1, y)) || is_door(cell(x - 1, y)) || is_door(cell(x, y + 1)) || is_door(cell(x, y - 1)))
			continue
		for (var/way in list(NORTH, SOUTH, EAST, WEST))
			var/dx = (way == EAST) - (way == WEST)
			var/dy = (way == NORTH) - (way == SOUTH)
			if (passable(cell(x + dy, y + dx)) && passable(cell(x - dy, y - dx)))
				continue // in the middle of the room
			var/foot = index(x - dx, y - dy)
			var/top = index(x + dx, y + dy)
			if (x - dx <= D.x1 || x - dx >= D.x2 || y - dy <= D.y1 || y - dy >= D.y2 || x + dx <= D.x1 || x + dx >= D.x2 || y + dy <= D.y1 || y + dy >= D.y2)
				continue
			if (blocked[foot] || !passable(cells[foot]) || is_door(cells[foot]) || !passable(cells[top]) || is_door(cells[top]))
				continue
			// Stairs are no way through, on either floor.
			var/i = index(x, y)
			if (walk_from(D, foot, i, blocked) && walk_from(D, top, i, null))
				return list(i, way)
	return null

/// Returns TRUE when one can walk from tile start to every free tile inside D without stepping on tile shut. in_way tells the tiles with furniture in the way, or is null to mind only the walls.
/datum/zombie_city_generator/block/proc/walk_from(datum/zombie_city_building/D, start, shut, list/in_way)
	var/list/reached = new /list(w * h)
	reached[start] = TRUE
	reached[shut] = TRUE
	var/list/queue = list(start)
	for (var/n = 1, n <= queue.len, n++)
		var/from = queue[n]
		for (var/i in list(from - 1, from + 1, from - w, from + w))
			if (reached[i] || in_way?[i] || !passable(cells[i]))
				continue
			var/x = (i - 1) % w + 1
			var/y = round((i - 1) / w) + 1
			if (x <= D.x1 || x >= D.x2 || y <= D.y1 || y >= D.y2)
				continue
			reached[i] = TRUE
			queue += i
	for (var/y in D.y1 + 1 to D.y2 - 1)
		for (var/x in D.x1 + 1 to D.x2 - 1)
			var/i = index(x, y)
			if (!reached[i] && !in_way?[i] && passable(cells[i]))
				return FALSE
	return TRUE

/// Returns what the room over one of the given kind is, in a building of kind building.
/datum/zombie_city_generator/block/proc/room_over(kind, building)
	if (building == "house")
		switch (kind)
			if ("living")
				return "landing"
			if ("kitchen")
				return "bedroom"
	switch (kind)
		if ("pharmacy")
			return "ward"
		if ("armory")
			return "locker"
		if ("cell")
			return "storage"
	return kind

/// Plans the floor over building D, whose stairs stand on tile flight and climb way. Returns what upstairs holds for it, or null when it can't be walked through.
/datum/zombie_city_generator/block/proc/plan_over(datum/zombie_city_building/D, flight, way)
	var/list/ground = cells
	var/list/below = D.rooms.Copy()
	var/outer = ground[index(D.x1, D.y1)]
	var/floor = floor_code(D.kind)
	var/top = index((flight - 1) % w + 1 + (way == EAST) - (way == WEST), round((flight - 1) / w) + 1 + (way == NORTH) - (way == SOUTH))
	use_level(TRUE)
	for (var/x in D.x1 to D.x2)
		for (var/y in D.y1 to D.y2)
			var/i = index(x, y)
			var/code = ground[i]
			switch (code)
				if (ZC_DOOR_HOUSE, ZC_DOOR_STORE)
					code = outer
				if (ZC_WINDOW_BROKEN)
					code = ZC_WINDOW
				if (ZC_DOOR_INNER)
					door_cells += i
				else
					if (passable(code))
						code = floor
			cells[i] = code
	stairs_cells += flight
	var/datum/zombie_city_block/B = layout.blocks[1]
	for (var/datum/zombie_city_room/R in below)
		var/datum/zombie_city_room/over = add_room(D, R.x1, R.y1, R.x2, R.y2, room_over(R.kind, D.kind))
		if (flight_in(over, flight) && D.kind == "house")
			over.kind = "landing"
		furnish_room(over, D, B)
	dress_interior(D, B)
	cells[flight] = ZC_SKY
	for (var/i in list(flight, top))
		props[i] = null
		blocked[i] = FALSE
	place_loot(D)
	loot_cells -= "[flight]"
	loot_cells -= "[top]"
	if (rng.chance(6))
		lay_dead(D, 1)
	var/list/covered = new /list(w * h)
	covered[flight] = TRUE
	covered[top] = TRUE
	fit_wide(D, covered)
	open_ways(D, covered, list(top))
	. = null
	if (walk_from(D, top, flight, blocked))
		. = list()
		for (var/x in D.x1 to D.x2)
			for (var/y in D.y1 to D.y2)
				var/i = index(x, y)
				var/path = props[i]
				var/list/spot = loot_cells["[i]"]
				.["[i]"] = list(cells[i], path, ispath(path, /obj/structure/bed/chair) ? away_from_wall(x, y) : 0, null, spot?[2], spot?[3])
		for (var/datum/zombie_city_room/R in D.rooms - below)
			var/i = index(round((R.x1 + R.x2) / 2), round((R.y1 + R.y2) / 2))
			if (passable(cells[i]) && !is_door(cells[i]))
				.["[i]"][4] = /obj/structure/light_fixture/electric/pendant
		// Railings round the stairwell, but not where one steps off the stairs.
		var/rail = D.kind == "house" || D.kind == "apartment" ? /obj/structure/railing/built : /obj/structure/railing/built/steel_pipe
		for (var/side in list(NORTH, SOUTH, EAST, WEST) - way)
			var/i = flight + (side == EAST) - (side == WEST) + w * ((side == NORTH) - (side == SOUTH))
			if (passable(cells[i]) && !is_door(cells[i]))
				.["[i]"] += list(list(rail, turn(side, 180)))
	else
		D.rooms = below
	use_level(FALSE)

/// Returns TRUE when tile i is in room R.
/datum/zombie_city_generator/block/proc/flight_in(datum/zombie_city_room/R, i)
	var/x = (i - 1) % w + 1
	var/y = round((i - 1) / w) + 1
	return x >= R.x1 && x <= R.x2 && y >= R.y1 && y <= R.y2

// ---------------------------------------------------------------- building it

// Lofts that are a floor of a house. They look like the floors downstairs.
/obj/structure/loft/built/upstairs
	name = "wooden floor"
	desc = "Boards laid on the joists of the room below."
	label_text = "Upstairs - take the stairs to go down"
	climb_text = "You go upstairs."
	edge_text = "The floor ends here. Take the stairs down."
	reach_out_text = "You can't reach down there from upstairs."

/// A house of the town stands on joists that span its rooms, as its roof does (zombie_city/levels.dm): the middle of a room is further from a wall than loose boards reach, and came down when a window or door nearby broke.
/obj/structure/loft/built/upstairs/storey_supported()
	return TRUE

/obj/structure/loft/built/upstairs/tiled
	name = "tiled floor"
	desc = "Tiles laid on the joists of the room below."
	icon = 'icons/turf/floors.dmi'
	icon_state = "wooden_floor_s1"

/obj/structure/loft/built/upstairs/concrete
	name = "concrete floor"
	desc = "A slab of concrete over the room below."
	icon = 'icons/turf/floors.dmi'
	icon_state = "concrete6"
	wooden = FALSE
	flammable = FALSE

/obj/structure/loft/built/upstairs/concrete/marble
	name = "marble tile floor"
	icon_state = "marble_tile0"

/obj/structure/loft/built/upstairs/concrete/white
	name = "white plated floor"
	icon_state = "white"

/// Returns what the floor or wall of cell code is made of on an upper floor.
/proc/outbreak_upper_piece(code)
	switch (code)
		if (ZC_WALL_CEMENT, ZC_WALL_BLOCKS)
			return /obj/structure/loft/wall/built/stone
		if (ZC_WALL_INNER)
			return /obj/structure/loft/wall/built
		if (ZC_FLOOR_TILE)
			return /obj/structure/loft/built/upstairs/tiled
		if (ZC_FLOOR_CONCRETE)
			return /obj/structure/loft/built/upstairs/concrete
		if (ZC_FLOOR_MARBLE)
			return /obj/structure/loft/built/upstairs/concrete/marble
		if (ZC_FLOOR_WHITE)
			return /obj/structure/loft/built/upstairs/concrete/white
	return /obj/structure/loft/built/upstairs

/// Puts what the plan has over T on the storey there.
/datum/ground_source/outbreak/proc/raise(turf/T, list/over)
	var/code = over[1]
	if (code == ZC_SKY)
		return // the stairwell
	var/piece = outbreak_upper_piece(code)
	new piece(T)
	if (ispath(piece, /obj/structure/loft/wall))
		return
	switch (code)
		if (ZC_DOOR_INNER)
			put_up(new /obj/structure/simple_door/key_door/anyone/singledoor/privacy(T))
		if (ZC_WINDOW)
			put_up(new /obj/structure/window/classic/metal(T))
			var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
			var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
			if (here.roofs[(wy - bottom - 1) * GROUND_SQUARE + wx - left] == OUTBREAK_WOOD_ROOF)
				put_up(hang_curtain(T, 97))
	if (over.len > 6)
		var/list/rail = over[7]
		var/rail_type = rail[1]
		var/obj/structure/railing/built/R = new rail_type(T)
		R.set_dir(rail[2])
		put_up(R)
		R.update_icon()
	if (over[4])
		put_up(hang_light(T, over[4], 137))
	var/path = over[2]
	if (path == /obj/structure/props/stove)
		var/obj/structure/oven/stove/S = new(T)
		S.fuel = 0
		put_up(S)
	else if (path)
		var/atom/movable/AM = new path(T)
		put_up(AM)
		if (over[3])
			AM.set_dir(over[3])
		if (istype(AM, /obj/structure/outbreak_body))
			var/obj/structure/outbreak_body/B = AM
			B.from_before(src)
		else if (istype(AM, /obj/structure/closet) || istype(AM, /obj/item/weapon/storage))
			stock_first(AM)
	if (over[5])
		for (var/atom/movable/AM as anything in outbreak_roll_loot(T, over[5], over[6]))
			put_up(AM)

/// Puts AM, just made on its tile, on the upper floor there.
/datum/ground_source/outbreak/proc/put_up(atom/movable/AM)
	if (AM && !QDELETED(AM))
		storey_put_new(AM, 1)

// ---------------------------------------------------------------- worlds from before

/datum/streamed_ground
	/// TRUE for a map that was begun before its buildings had upper floors.
	var/begun_low = FALSE
	/// In such a map: "x,y" of a building's first tile -> whether it has its upper floor.
	var/list/raised = list()
	var/raised_dirty = FALSE

/// Returns TRUE when building D of the plan that begins at x0, y0 has its upper floor. In a map from before there were any, a building somebody changed or lives in goes without for good.
/datum/ground_source/outbreak/proc/has_upstairs(datum/zombie_city_building/D, x0, y0)
	if (D.floors < 2)
		return FALSE
	var/datum/streamed_ground/ground = streamed_ground
	if (!ground?.begun_low)
		return TRUE
	var/x1 = x0 + D.x1 - 1
	var/y1 = y0 + D.y1 - 1
	var/key = "[x1],[y1]"
	if (isnull(ground.raised[key]))
		ground.raised[key] = !ground.changed_within(x1, y1, x0 + D.x2 - 1, y0 + D.y2 - 1)
		ground.raised_dirty = TRUE
	return ground.raised[key]

/// Returns TRUE when a home is claimed or something is written down between these corners.
/datum/streamed_ground/proc/changed_within(x1, y1, x2, y2)
	for (var/name in homes)
		var/datum/ground_home/H = homes[name]
		if (H.x1 <= x2 && H.x2 >= x1 && H.y1 <= y2 && H.y2 >= y1)
			return TRUE
	for (var/cx in round((x1 - 1) / GROUND_SQUARE) to round((x2 - 1) / GROUND_SQUARE))
		for (var/cy in round((y1 - 1) / GROUND_SQUARE) to round((y2 - 1) / GROUND_SQUARE))
			var/datum/ground_square/S = squares["[cx],[cy]"]
			var/list/saved = S?.saved || read_square(new /datum/ground_square(cx, cy))
			for (var/key in saved)
				var/index = text2num(key) - 1
				var/x = cx * GROUND_SQUARE + 1 + index % GROUND_SQUARE
				var/y = cy * GROUND_SQUARE + 1 + round(index / GROUND_SQUARE)
				if (x >= x1 && x <= x2 && y >= y1 && y <= y2)
					return TRUE
	return FALSE

/// Writes down which buildings have their upper floor. It goes to disk before any square does, so that a changed building is never taken for one from before.
/datum/streamed_ground/proc/write_raised()
	if (!raised_dirty)
		return TRUE
	var/path = "[folder]floors.json"
	fdel("[path].new")
	if (!text2file(json_encode(raised), "[path].new") || !fcopy("[path].new", path))
		log_game("Streamed ground: [path] could not be written.")
		return FALSE
	fdel("[path].new")
	raised_dirty = FALSE
	return TRUE

/// Reads which buildings have their upper floor.
/datum/streamed_ground/proc/read_raised()
	var/path = "[folder]floors.json"
	for (var/name in list(path, "[path].new"))
		if (!fexists(name))
			continue
		var/list/data = null
		try
			data = json_decode(file2text(name))
		catch
			data = null
		if (islist(data))
			raised = data
			return
		log_game("Streamed ground: [name] cannot be read.")
