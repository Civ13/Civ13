// The rooms of Hotel Delphine and what stands in them. North and east are the walls the page shows; the other two are
// cut away, so tall things stand along those two.

/// Events a room keeps for pages that are behind. One further behind gets the whole room again.
#define HOTEL_EVENTS_KEPT 300

/// What a kind of furniture is: list(its picture in icons/effects/hotel_models.dmi, how it is used or null, tiles deep, further facts).
/// How it is used: "seat", "bed", "lamp", "drink", "read", "keys", "wardrobe", "bell" or "radio".
/proc/hotel_kinds()
	var/static/list/kinds = null
	if (!kinds)
		kinds = list(
			"sofa" = list("Sofa", "seat"),
			"sofa_left" = list("Sofa", "seat"),
			"sofa_right" = list("Sofa", "seat"),
			"sofa_one" = list("Armchair", "seat"),
			"armchair" = list("Armchair", "seat"),
			"dining_chair" = list("Dining chair", "seat"),
			"office_chair" = list("Desk chair", "seat"),
			"bar_stool" = list("Bar stool", "seat"),
			"piano" = list("Piano", "keys"),
			"water_cooler" = list("Water cooler", "drink"),
			"coffee_table" = list("Coffee table", null),
			"counter" = list("Counter", null),
			"counter_bell" = list("Front desk bell", "bell"),
			"bed" = list("Bed", "bed", 2),
			"nightstand" = list("Nightstand", null),
			"table_lamp" = list("Table lamp", "lamp"),
			"floor_lamp" = list("Floor lamp", "lamp"),
			"palm" = list("Palm", null),
			"fern" = list("Fern", null),
			"wardrobe" = list("Wardrobe", "wardrobe"),
			"minibar" = list("Minibar", "drink"),
			"bookshelf" = list("Bookshelf", "read"),
			"radio" = list("Radio", "radio"))
	return kinds

/// Room id = its plan. things are list(kind, x, y, way it faces); rugs list(x, y, width, depth, colour, edge colour);
/// walls list("n" or "e", tile along it, picture in icons/effects/hotel_walls.dmi).
/proc/hotel_plans()
	var/static/list/plans = null
	if (!plans)
		plans = list(
			"lobby" = list(
				"name" = "Lobby", "width" = 14, "depth" = 12, "floor" = "boards", "wall" = "#2f6468", "arrange" = FALSE,
				"door" = list(list(10, 11), list(9, 11), list(10, 10), list(9, 10), list(8, 11), list(8, 10)),
				"rugs" = list(list(5, 4, 5, 5, "#a8564a", "#d6a854"), list(11, 3, 3, 5, "#3a7276", "#e8dcc8")),
				"walls" = list(list("n", 9, "lift_left"), list("n", 10, "lift_right"), list("n", 4, "keys"), list("n", 5, "keys"), list("n", 13, "picture"),
					list("e", 2, "window"), list("e", 4, "window"), list("e", 6, "window"), list("e", 9, "mirror"), list("e", 10, "mirror")),
				"things" = list(
					list("counter", 3, 9, SOUTH), list("counter_bell", 4, 9, SOUTH), list("counter", 5, 9, SOUTH), list("counter", 6, 9, SOUTH),
					list("office_chair", 4, 11, SOUTH), list("bookshelf", 7, 12, SOUTH), list("palm", 1, 12, SOUTH), list("fern", 11, 12, SOUTH),
					list("sofa_left", 14, 6, WEST), list("sofa", 14, 5, WEST), list("sofa_right", 14, 4, WEST), list("coffee_table", 12, 5, WEST),
					list("armchair", 12, 3, NORTH), list("armchair", 12, 7, SOUTH), list("floor_lamp", 14, 7, WEST), list("palm", 14, 2, WEST),
					list("minibar", 14, 10, WEST), list("minibar", 14, 9, WEST), list("counter", 12, 9, WEST), list("counter", 12, 10, WEST),
					list("bar_stool", 11, 9, EAST), list("bar_stool", 11, 10, EAST), list("floor_lamp", 14, 12, WEST), list("water_cooler", 13, 12, SOUTH),
					list("piano", 3, 5, NORTH), list("radio", 12, 12, SOUTH), list("fern", 1, 7, EAST),
					list("sofa_left", 6, 1, NORTH), list("sofa", 7, 1, NORTH), list("sofa_right", 8, 1, NORTH), list("fern", 5, 1, NORTH), list("fern", 9, 1, NORTH))),
			"204" = list(
				"name" = "Room 204", "width" = 9, "depth" = 8, "floor" = "carpet", "wall" = "#8a5a52", "arrange" = TRUE,
				"door" = list(list(7, 7), list(7, 6), list(8, 7), list(6, 7)),
				"rugs" = list(list(4, 2, 4, 4, "#3a7276", "#e8dcc8")),
				"walls" = list(list("n", 7, "door"), list("n", 3, "picture"), list("e", 2, "window"), list("e", 3, "window"), list("e", 5, "mirror")),
				"things" = list(
					list("bed", 2, 7, SOUTH), list("table_lamp", 1, 8, SOUTH), list("nightstand", 3, 8, SOUTH), list("wardrobe", 4, 8, SOUTH), list("bookshelf", 5, 8, SOUTH),
					list("sofa_left", 9, 4, WEST), list("sofa_right", 9, 3, WEST), list("coffee_table", 7, 3, WEST), list("armchair", 5, 3, EAST),
					list("minibar", 9, 6, WEST), list("radio", 9, 7, WEST), list("floor_lamp", 9, 2, WEST), list("fern", 1, 1, NORTH), list("palm", 9, 8, SOUTH))))
	return plans

/// A piece of furniture in a room.
/datum/hotel_thing
	var/id
	var/kind
	var/datum/hotel_room/room
	/// Its own tile. One that is two tiles deep has the other behind it.
	var/x
	var/y
	var/dir
	/// Whether a lamp or a radio is on.
	var/on = FALSE
	/// Who sits on it, lies in it or plays it.
	var/datum/hotel_guest/user = null

/datum/hotel_thing/proc/row()
	return list("id" = id, "kind" = kind, "x" = x, "y" = y, "dir" = dir, "on" = on)

/// How it is used, or null.
/datum/hotel_thing/proc/use()
	return hotel_kinds()[kind][2]

/// The tiles it stands on, for a place it may be put.
/datum/hotel_thing/proc/tiles(at_x = x, at_y = y, way = dir)
	. = list(list(at_x, at_y))
	var/list/facts = hotel_kinds()[kind]
	if (facts.len > 2)
		. += list(list(at_x - hotel_dx(way), at_y - hotel_dy(way)))

/proc/hotel_dx(way)
	return way & EAST ? 1 : (way & WEST ? -1 : 0)

/proc/hotel_dy(way)
	return way & NORTH ? 1 : (way & SOUTH ? -1 : 0)

/// The side of it people use it from. The keys of a piano are at its left end.
/datum/hotel_thing/proc/front()
	return use() == "keys" ? turn(dir, 90) : dir

/// Somebody has walked up to it.
/datum/hotel_thing/proc/used_by(datum/hotel_guest/G)
	var/how = use()
	if (how in list("seat", "bed", "keys"))
		if (user && user != G)
			G.do_this(null)
			return
		user = G
		G.using = src
		G.dir = how == "keys" ? turn(front(), 180) : dir
		G.do_this(how == "seat" ? "sit" : (how == "bed" ? "lie" : "keys"))
		return
	G.dir = hotel_way(x - G.x, y - G.y) || G.dir
	if (!(how in list("lamp", "bell")) && at_front(G))
		G.dir = turn(dir, 180) // furniture is faced squarely
	G.do_this(null)
	switch (how)
		if ("lamp", "radio")
			G.act(movement(G, "turn knob"))
			on = !on
			room.tell("thing", row())
		if ("bell")
			G.act("press")
			room.tell("ring", id)
		if ("drink")
			G.act(movement(G, kind == "water_cooler" ? "press" : "open door"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 8)
		if ("read")
			G.act(movement(G, "browse"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 12)
		if ("wardrobe")
			G.act(movement(G, "open door"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 6)

/// Whether somebody stands at its front, a corner of it included, as with the game's furniture (furniture_use.dm).
/// Lamps and bells have none and are used the same way from every side.
/datum/hotel_thing/proc/at_front(datum/hotel_guest/G)
	return (use() in list("lamp", "bell")) || (hotel_way(G.x - x, G.y - y) & dir)

/// Returns the movement somebody makes at it: its own from the front, a plain reach from anywhere else.
/datum/hotel_thing/proc/movement(datum/hotel_guest/G, act)
	return at_front(G) ? act : "reach"

/// The hand has reached it: what a guest gets from it.
/datum/hotel_thing/proc/give(datum/hotel_guest/G, how)
	if (G.room != room)
		return
	switch (how)
		if ("drink")
			G.take_drink()
		if ("read")
			if (!G.path && !G.doing)
				G.do_this("read")
		if ("wardrobe")
			G.act("pull on")
			G.change()

/datum/hotel_room
	var/id
	var/list/plan
	/// Thing id = /datum/hotel_thing.
	var/list/things = list()
	var/list/guests = list()
	/// "x,y" = the thing that stands there.
	var/list/taken = list()
	/// The last events, and the number of the newest. An event is list(number, what, ...).
	var/list/events = list()
	var/number = 0

/datum/hotel_room/New(room_id, list/new_plan)
	id = room_id
	plan = new_plan
	if (!plan)
		return
	for (var/list/spot in plan["things"])
		var/datum/hotel_thing/T = new
		T.id = "[things.len + 1]"
		T.room = src
		T.kind = spot[1]
		T.x = spot[2]
		T.y = spot[3]
		T.dir = spot[4]
		T.on = T.use() == "lamp"
		things[T.id] = T
	note_taken()

/// Notes afresh which tiles things stand on.
/datum/hotel_room/proc/note_taken()
	taken = list()
	for (var/thing_id in things)
		var/datum/hotel_thing/T = things[thing_id]
		for (var/list/at in T.tiles())
			taken["[at[1]],[at[2]]"] = T

/// Tells everybody in the room of something that happened.
/datum/hotel_room/proc/tell(what, ...)
	var/list/event = args.Copy()
	event.Insert(1, ++number)
	events += list(event)
	if (events.len > HOTEL_EVENTS_KEPT)
		events.Cut(1, events.len - HOTEL_EVENTS_KEPT + 1)

/// Returns what a page that has every event up to after needs: the events since, or the whole room.
/datum/hotel_room/proc/news(after)
	. = list("room" = id, "number" = number, "now" = world.time)
	if (isnum(after) && after > 0 && after <= number && after >= number - events.len)
		.["events"] = events.Copy(events.len - (number - after) + 1)
		return
	var/list/furniture = list()
	for (var/thing_id in things)
		var/datum/hotel_thing/T = things[thing_id]
		furniture += list(T.row())
	var/list/people = list()
	for (var/datum/hotel_guest/G in guests)
		people += list(G.row())
	.["whole"] = list("name" = plan["name"], "width" = plan["width"], "depth" = plan["depth"], "floor" = plan["floor"], "wall" = plan["wall"], "arrange" = plan["arrange"],
		"rugs" = plan["rugs"], "walls" = plan["walls"], "things" = furniture, "guests" = people)

/// Returns the first tile inside the door that nobody stands on.
/datum/hotel_room/proc/free_door()
	var/list/doors = plan["door"]
	for (var/list/at in doors)
		if (!standing_at(at[1], at[2]))
			return at
	return pick(doors)

/// Returns who stands or will stand on a tile, or null.
/datum/hotel_room/proc/standing_at(x, y, datum/hotel_guest/but = null)
	for (var/datum/hotel_guest/G in guests)
		if (G == but)
			continue
		var/list/end = length(G.path) ? G.path[G.path.len] : list(G.x, G.y)
		if (end[1] == x && end[2] == y)
			return G
	return null

/datum/hotel_room/proc/inside(x, y)
	return x >= 1 && y >= 1 && x <= plan["width"] && y <= plan["depth"] && x == round(x) && y == round(y)

/// Returns the tiles from one to another as list(x, y) each, the first one left out, or null when there is no way.
/// People walk through each other but don't stop on each other. For a thing the way ends on it or beside it.
/datum/hotel_room/proc/way(from_x, from_y, to_x, to_y, datum/hotel_thing/thing, datum/hotel_guest/who)
	if (!inside(to_x, to_y))
		return null
	/// "x,y" = how good it is to end there: 1 is best.
	var/list/ends = list()
	var/onto = thing && (thing.use() in list("seat", "bed"))
	if (onto)
		ends["[thing.x],[thing.y]"] = 1
	else if (thing)
		var/front = thing.front()
		for (var/way in list(front, turn(front, 90), turn(front, -90), turn(front, 45), turn(front, -45), turn(front, 180)))
			if (thing.use() == "keys" && ends.len)
				break // only from the side the keys are on
			var/x = thing.x + hotel_dx(way)
			var/y = thing.y + hotel_dy(way)
			if (inside(x, y) && !taken["[x],[y]"] && !standing_at(x, y, who))
				ends["[x],[y]"] = ends.len + 1
	else if (!taken["[to_x],[to_y]"] && !standing_at(to_x, to_y, who))
		ends["[to_x],[to_y]"] = 1
	if (!ends.len)
		return null
	// Outwards from where they are, ring by ring. Straight steps first, so nobody zigzags.
	var/start = "[from_x],[from_y]"
	var/list/came = list()
	came[start] = start
	var/list/open = list(list(from_x, from_y))
	var/found = null
	for (var/i = 1, i <= open.len, i++)
		var/list/at = open[i]
		var/key = "[at[1]],[at[2]]"
		if (ends[key] && (!found || ends[key] < ends[found]))
			found = key
			if (ends[key] == 1)
				break
		for (var/way in list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST))
			var/dx = hotel_dx(way)
			var/dy = hotel_dy(way)
			var/x = at[1] + dx
			var/y = at[2] + dy
			var/next = "[x],[y]"
			if (came[next] || !inside(x, y))
				continue
			if (taken[next] && !(onto && ends[next]))
				continue
			if (dx && dy && (taken["[at[1]],[y]"] || taken["[x],[at[2]]"]))
				continue // no cutting corners
			came[next] = key
			open += list(list(x, y))
	if (!found)
		return null
	. = list()
	while (found != start)
		var/list/at = splittext(found, ",")
		. = list(list(text2num(at[1]), text2num(at[2]))) + .
		found = came[found]

/// Moves or turns a thing. Returns why that can't be done, or null.
/datum/hotel_room/proc/place(datum/hotel_thing/T, x, y, way)
	if (!plan["arrange"])
		return "Nothing can be moved in this room."
	if (!(way in list(NORTH, SOUTH, EAST, WEST)))
		return "It can't face that way."
	if (T.user)
		return "Somebody is using it."
	for (var/list/at in T.tiles(x, y, way))
		var/datum/hotel_thing/other = taken["[at[1]],[at[2]]"]
		if (!inside(at[1], at[2]) || (other && other != T))
			return "There is no room for it there."
		if (standing_at(at[1], at[2]))
			return "Somebody is standing there."
		for (var/list/door in plan["door"])
			if (door[1] == at[1] && door[2] == at[2])
				return "That would block the door."
	if (T.use() == "seat" && !inside(x + hotel_dx(way), y + hotel_dy(way)))
		return "A seat can't face the wall it stands at."
	T.x = x
	T.y = y
	T.dir = way
	note_taken()
	tell("thing", T.row())
	return null

#undef HOTEL_EVENTS_KEPT
