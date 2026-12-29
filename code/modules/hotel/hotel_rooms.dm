// The rooms of Hotel Delphine and what stands in them. North and east are the walls the page shows; the other two are
// cut away, so tall things stand along those two.

/// Events a room keeps for pages that are behind. One further behind gets the whole room again.
#define HOTEL_EVENTS_KEPT 300
#define HOTEL_ROOM_MAX_THINGS 60
#define HOTEL_PLAYER_MAX_ROOMS 2
/// How many looks the light desk of a hall goes through.
#define HOTEL_LIGHT_LOOKS 4

/// What a kind of furniture is: list(its name, how it is used or null, tiles deep, tiles wide). Its picture has the kind's name in
/// icons/effects/hotel_models.dmi. The Rave Hall has more of them, which nobody can put in a room: hotel_hall_kinds().
/// How it is used: "seat", "bed", "lamp", "drink", "read", "keys", "wardrobe", "bell", "radio", "game", or "jukebox".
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
			"pool_lounger" = list("Pool lounger", "seat"),
			"piano" = list("Piano", "keys"),
			"water_cooler" = list("Water cooler", "drink"),
			"coffee_table" = list("Coffee table", null),
			"cafe_table" = list("Cafe table", null),
			"counter" = list("Counter", null),
			"bar_counter" = list("Bar counter", "drink"),
			"espresso_bar" = list("Espresso bar", "drink"),
			"counter_bell" = list("Front desk bell", "bell"),
			"bed" = list("Bed", "bed", 2),
			"nightstand" = list("Nightstand", null),
			"table_lamp" = list("Table lamp", "lamp"),
			"floor_lamp" = list("Floor lamp", "lamp"),
			"fireplace" = list("Fireplace", "lamp"),
			"palm" = list("Palm", null),
			"fern" = list("Fern", null),
			"wardrobe" = list("Wardrobe", "wardrobe"),
			"minibar" = list("Minibar", "drink"),
			"bookshelf" = list("Bookshelf", "read"),
			"radio" = list("Radio", "radio"),
			"game_table" = list("Game table", "game"),
			"jukebox" = list("Jukebox", "jukebox"),
			"trophy_case" = list("Trophy case", null),
			"dance_speaker" = list("Dance speaker", null))
	return kinds

/// Available floor styles for personal rooms.
/proc/hotel_floors()
	var/static/list/floors = null
	if (!floors)
		floors = list(
			list("id" = "boards", "name" = "Wood Boards"),
			list("id" = "carpet", "name" = "Plush Carpet"),
			list("id" = "tile", "name" = "Cafe Tile"),
			list("id" = "marble", "name" = "Lobby Marble"),
			list("id" = "deck", "name" = "Rooftop Deck"))
	return floors

/proc/hotel_floor_ids()
	var/static/list/ids = null
	if (!ids)
		ids = list("boards", "carpet", "tile", "marble", "deck")
	return ids

/// Available wall colours for personal rooms.
/proc/hotel_wall_colours()
	var/static/list/cols = null
	if (!cols)
		cols = list(
			list("hex" = "#2f6468", "name" = "Delphine Teal"),
			list("hex" = "#8a5a52", "name" = "Terracotta Rose"),
			list("hex" = "#23364d", "name" = "Midnight Navy"),
			list("hex" = "#3b234a", "name" = "Velvet Plum"),
			list("hex" = "#4d5943", "name" = "Sage Library"),
			list("hex" = "#6b5842", "name" = "Warm Walnut"),
			list("hex" = "#4a5d6e", "name" = "Slate Blue"))
	return cols

/proc/hotel_wall_hexes()
	var/static/list/hexes = null
	if (!hexes)
		hexes = list("#2f6468", "#8a5a52", "#23364d", "#3b234a", "#4d5943", "#6b5842", "#4a5d6e")
	return hexes

/// Room id = its plan. things are list(kind, x, y, way it faces); rugs list(x, y, width, depth, colour, edge colour);
/// walls list("n" or "e", tile along it, picture in icons/effects/hotel_walls.dmi).
/proc/hotel_plans()
	var/static/list/plans = null
	if (!plans)
		plans = list(
			"lobby" = list(
				"name" = "Lobby", "width" = 14, "depth" = 12, "floor" = "boards", "wall" = "#2f6468", "arrange" = FALSE, "max_guests" = 30,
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
				"name" = "Room 204", "width" = 9, "depth" = 8, "floor" = "carpet", "wall" = "#8a5a52", "arrange" = TRUE, "max_guests" = 16,
				"door" = list(list(7, 7), list(7, 6), list(8, 7), list(6, 7)),
				"rugs" = list(list(4, 2, 4, 4, "#3a7276", "#e8dcc8")),
				"walls" = list(list("n", 7, "door"), list("n", 3, "picture"), list("e", 2, "window"), list("e", 3, "window"), list("e", 5, "mirror")),
				"things" = list(
					list("bed", 2, 7, SOUTH), list("table_lamp", 1, 8, SOUTH), list("nightstand", 3, 8, SOUTH), list("wardrobe", 4, 8, SOUTH), list("bookshelf", 5, 8, SOUTH),
					list("sofa_left", 9, 4, WEST), list("sofa_right", 9, 3, WEST), list("coffee_table", 7, 3, WEST), list("armchair", 5, 3, EAST),
					list("minibar", 9, 6, WEST), list("radio", 9, 7, WEST), list("floor_lamp", 9, 2, WEST), list("fern", 1, 1, NORTH), list("palm", 9, 8, SOUTH))),
			"rooftop" = list(
				"name" = "Rooftop Bar", "width" = 12, "depth" = 10, "floor" = "deck", "wall" = "#23364d", "arrange" = FALSE, "max_guests" = 24,
				"door" = list(list(6, 9), list(5, 9), list(7, 9), list(6, 8)),
				"rugs" = list(list(2, 2, 4, 4, "#2d5f6e", "#d6a854"), list(8, 2, 4, 4, "#3b4f6b", "#e8dcc8")),
				"walls" = list(list("n", 6, "door"), list("n", 2, "bar_shelves"), list("n", 3, "bar_shelves"), list("n", 9, "neon_sign"), list("n", 11, "arch_window"),
					list("e", 3, "arch_window"), list("e", 5, "arch_window"), list("e", 7, "arch_window")),
				"things" = list(
					list("bar_counter", 2, 8, SOUTH), list("bar_counter", 3, 8, SOUTH), list("bar_counter", 4, 8, SOUTH),
					list("bar_stool", 2, 7, NORTH), list("bar_stool", 3, 7, NORTH), list("bar_stool", 4, 7, NORTH),
					list("minibar", 1, 10, SOUTH), list("palm", 1, 9, EAST),
					list("pool_lounger", 2, 2, NORTH), list("pool_lounger", 4, 2, NORTH), list("cafe_table", 3, 2, NORTH),
					list("palm", 1, 1, NORTH), list("floor_lamp", 1, 5, EAST),
					list("sofa_left", 12, 6, WEST), list("sofa", 12, 5, WEST), list("sofa_right", 12, 4, WEST), list("coffee_table", 10, 5, WEST),
					list("game_table", 9, 2, NORTH), list("dining_chair", 8, 2, EAST), list("dining_chair", 10, 2, WEST),
					list("jukebox", 9, 10, SOUTH), list("radio", 10, 10, SOUTH), list("palm", 12, 10, SOUTH), list("floor_lamp", 12, 8, WEST))),
			"dancehall" = list(
				"name" = "Dance Hall", "width" = 14, "depth" = 12, "floor" = "marble", "wall" = "#3b234a", "arrange" = FALSE, "max_guests" = 32,
				"door" = list(list(7, 11), list(8, 11), list(7, 10), list(8, 10)),
				"rugs" = list(list(4, 3, 7, 6, "#5c2a6e", "#e0b354")),
				"walls" = list(list("n", 7, "lift_left"), list("n", 8, "lift_right"), list("n", 3, "neon_sign"), list("n", 11, "neon_sign"),
					list("e", 3, "wall_art"), list("e", 6, "mirror"), list("e", 9, "wall_art")),
				"things" = list(
					list("dance_speaker", 2, 12, SOUTH), list("dance_speaker", 5, 12, SOUTH), list("jukebox", 10, 12, SOUTH), list("dance_speaker", 12, 12, SOUTH),
					list("radio", 4, 12, SOUTH), list("palm", 1, 12, SOUTH), list("palm", 14, 12, SOUTH),
					list("floor_lamp", 1, 6, EAST), list("floor_lamp", 14, 10, WEST),
					list("bar_counter", 13, 8, WEST), list("bar_counter", 13, 7, WEST),
					list("bar_stool", 12, 8, EAST), list("bar_stool", 12, 7, EAST),
					list("sofa_left", 14, 4, WEST), list("sofa_right", 14, 3, WEST), list("coffee_table", 12, 3, WEST),
					list("piano", 2, 2, NORTH),
					list("sofa_left", 6, 1, NORTH), list("sofa", 7, 1, NORTH), list("sofa_right", 8, 1, NORTH),
					list("dance_speaker", 1, 1, NORTH), list("dance_speaker", 14, 1, NORTH))),
			"cafe" = list(
				"name" = "Delphine Cafe & Library", "width" = 12, "depth" = 10, "floor" = "tile", "wall" = "#4d5943", "arrange" = FALSE, "max_guests" = 20,
				"door" = list(list(6, 9), list(5, 9), list(6, 8), list(5, 8)),
				"rugs" = list(list(2, 2, 4, 4, "#8a5a44", "#d6a854"), list(7, 2, 4, 4, "#3a5a4e", "#e8dcc8")),
				"walls" = list(list("n", 6, "door"), list("n", 2, "wall_art"), list("n", 10, "picture"),
					list("e", 3, "window"), list("e", 6, "window"), list("e", 8, "wall_art")),
				"things" = list(
					list("espresso_bar", 2, 10, SOUTH), list("espresso_bar", 3, 10, SOUTH), list("counter", 4, 10, SOUTH), list("water_cooler", 1, 10, SOUTH),
					list("bookshelf", 8, 10, SOUTH), list("bookshelf", 9, 10, SOUTH), list("fireplace", 10, 10, SOUTH), list("bookshelf", 11, 10, SOUTH),
					list("trophy_case", 12, 10, WEST),
					list("armchair", 12, 6, WEST), list("armchair", 12, 4, WEST), list("coffee_table", 10, 5, WEST),
					list("floor_lamp", 12, 7, WEST), list("fern", 12, 2, WEST),
					list("cafe_table", 3, 6, NORTH), list("dining_chair", 2, 6, EAST), list("dining_chair", 4, 6, WEST),
					list("cafe_table", 3, 3, NORTH), list("dining_chair", 2, 3, EAST), list("dining_chair", 4, 3, WEST),
					list("game_table", 7, 3, NORTH), list("dining_chair", 6, 3, EAST), list("dining_chair", 8, 3, WEST),
					list("radio", 12, 3, WEST), list("fern", 1, 2, NORTH))))
		plans["rave"] = hotel_hall_plan()
	return plans

/// A piece of furniture in a room.
/datum/hotel_thing
	var/id
	var/kind
	var/datum/hotel_room/room
	/// Its own tile and storey, 0 on the ground. One that is two tiles deep has the other tile behind it.
	var/x
	var/y
	var/z = 0
	var/dir
	/// Whether a lamp, fireplace, or a radio is on.
	var/on = FALSE
	/// Who sits on it, lies in it or plays it.
	var/datum/hotel_guest/user = null
	/// The last card game begun at this table: list(its id at the card game's server, the names of its players), and who they are.
	var/list/cards = null
	var/list/card_players = null

/datum/hotel_thing/proc/row()
	return list("id" = id, "kind" = kind, "x" = x, "y" = y, "z" = z, "dir" = dir, "on" = on)

/// How it is used, or null.
/datum/hotel_thing/proc/use()
	var/list/facts = hotel_kind(kind)
	return facts ? facts[2] : null

/// The tiles it stands on, for a place it may be put.
/datum/hotel_thing/proc/tiles(at_x = x, at_y = y, way = dir)
	. = list(list(at_x, at_y))
	var/list/facts = hotel_kind(kind)
	if (facts && facts.len > 2 && facts[3] > 1)
		. += list(list(at_x - hotel_dx(way), at_y - hotel_dy(way)))

/proc/hotel_dx(way)
	return way & EAST ? 1 : (way & WEST ? -1 : 0)

/proc/hotel_dy(way)
	return way & NORTH ? 1 : (way & SOUTH ? -1 : 0)

/// The side of it people use it from. The keys of a piano are at its left end, and a band stands behind what it plays.
/datum/hotel_thing/proc/front()
	if (kind == "piano")
		return turn(dir, 90)
	return (use() in list("keys", "drums", "decks", "mic")) ? turn(dir, 180) : dir

/// Whether whoever uses it stays at it until they walk away, one at a time.
/datum/hotel_thing/proc/held()
	return use() in list("seat", "bed", "keys", "drums", "decks", "mic", "arcade")

/// Somebody has walked up to it.
/datum/hotel_thing/proc/used_by(datum/hotel_guest/G)
	var/how = use()
	if (held())
		if (user && user != G)
			G.do_this(null)
			return
		user = G
		G.using = src
		G.dir = (how in list("seat", "bed")) ? dir : turn(front(), 180)
		G.do_this(how == "seat" ? "sit" : (how == "bed" ? "lie" : how))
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
		if ("lights")
			G.act(movement(G, "turn knob"))
			room.lights = (room.lights + 1) % HOTEL_LIGHT_LOOKS
			room.tell("lights", room.lights)
		if ("bell")
			G.act("press")
			room.tell("ring", id)
		if ("drink")
			G.act(movement(G, (kind in list("water_cooler", "espresso_bar", "drinks_machine", "coffee_machine")) ? "press" : "open door"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 8)
		if ("snack")
			G.act(movement(G, "press"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 12)
		if ("wash")
			G.act(movement(G, "wash"))
		if ("read")
			G.act(movement(G, "browse"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 12)
		if ("wardrobe")
			G.act(movement(G, "open door"))
			addtimer(CALLBACK(src, PROC_REF(give), G, how), 6)
		if ("game", "jukebox")
			G.act(movement(G, "press"))

/// Whether somebody stands at its front, a corner of it included, as with the game's furniture (furniture_use.dm).
/// Lamps and bells have none and are used the same way from every side.
/datum/hotel_thing/proc/at_front(datum/hotel_guest/G)
	return (use() in list("lamp", "bell")) || (hotel_way(G.x - x, G.y - y) & dir)

/// Returns the movement somebody makes at it: its own from the front, a plain reach from anywhere else.
/datum/hotel_thing/proc/movement(datum/hotel_guest/G, act)
	return at_front(G) ? act : "reach"

/// Chooses the drink kind dispensed by this fixture.
/datum/hotel_thing/proc/pick_drink_kind(requested)
	switch (kind)
		if ("water_cooler")
			return (requested in list("water", "coffee")) ? requested : "water"
		if ("espresso_bar")
			return (requested in list("coffee", "tea")) ? requested : "coffee"
		if ("coffee_machine")
			return (requested in list("coffee", "tea")) ? requested : "coffee"
		if ("drinks_machine")
			return (requested in list("soda", "water")) ? requested : "soda"
		if ("bar_counter")
			return (requested in list("cocktail", "soda", "water")) ? requested : "cocktail"
		else
			if (requested in list("coffee", "cocktail", "soda", "tea"))
				return requested
			return pick("coffee", "cocktail", "soda", "tea")

/// The hand has reached it: what a guest gets from it.
/datum/hotel_thing/proc/give(datum/hotel_guest/G, how)
	if (G.room != room)
		return
	switch (how)
		if ("drink")
			var/chosen = pick_drink_kind(G.want_drink)
			G.want_drink = null
			G.take_drink(chosen)
		if ("read")
			if (!G.path && !G.doing)
				G.do_this("read")
		if ("snack")
			if (!G.path && !G.doing)
				G.act("eat")
		if ("wardrobe")
			G.act("pull on")
			G.change()

/datum/hotel_room
	var/id
	var/list/plan
	/// Thing id = /datum/hotel_thing.
	var/list/things = list()
	var/list/guests = list()
	/// How many tiles it is wide and deep, and how many storeys it has.
	var/width = 1
	var/depth = 1
	var/storeys = 1
	/// By the number of a tile (tile_number()): the thing that stands there, or what the building has there: "wall" for a wall,
	/// "gap" for open air and other places nobody walks on.
	var/list/taken = list()
	/// By the number of a tile, or of a flight of stairs after those: the numbers a step leads to, once anybody has asked.
	var/list/steps = list()
	/// The last events, and the number of the newest. An event is list(number, what, ...).
	var/list/events = list()
	var/number = 0
	var/next_thing_id = 1
	/// Ownership, access, and capacity.
	var/is_public = TRUE
	var/owner = null
	var/access = "open"
	var/max_guests = 20
	/// Room audio and minigames.
	var/radio_station = "lounge"
	/// Which of the light desk's looks a hall is lit with.
	var/lights = 0
	var/list/ttt = null
	var/list/jukebox = null
	var/list/dance_prompt = null
	/// Doorbell requests (player -> list(player, name, time)) and approved players.
	var/list/doorbells = list()
	var/list/approved = list()

/datum/hotel_room/New(room_id, list/new_plan)
	id = room_id
	plan = new_plan
	if (!plan)
		return
	width = plan["width"]
	depth = plan["depth"]
	storeys = plan["storeys"] || 1
	if (plan["station"])
		radio_station = plan["station"]
	for (var/list/spot in plan["things"])
		if (!hotel_kind(spot[1]))
			continue
		var/datum/hotel_thing/T = new
		T.id = "[next_thing_id++]"
		T.room = src
		T.kind = spot[1]
		T.x = spot[2]
		T.y = spot[3]
		T.dir = spot[4]
		T.z = spot.len > 4 ? spot[5] : 0
		T.on = T.use() == "lamp" || T.kind == "sound_desk"
		things[T.id] = T
	note_taken()

/// The number of a tile, storey by storey and row by row.
/datum/hotel_room/proc/tile_number(x, y, z = 0)
	return x + (y - 1) * width + z * width * depth

/// Notes afresh which tiles things stand on.
/datum/hotel_room/proc/note_taken()
	var/list/solid = plan["solid"]
	taken = solid ? solid.Copy() : new /list(width * depth * storeys)
	steps = new /list(taken.len + length(plan["flights"]))
	for (var/thing_id in things)
		var/datum/hotel_thing/T = things[thing_id]
		for (var/list/at in T.tiles())
			if (inside(at[1], at[2], T.z))
				taken[tile_number(at[1], at[2], T.z)] = T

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
		if (storeys > 1) // so many things that they go kind by kind
			if (!furniture[T.kind])
				furniture[T.kind] = list()
			furniture[T.kind] += list(list(T.id, T.x, T.y, T.z, T.dir, T.on))
		else
			furniture += list(T.row())
	var/list/people = list()
	for (var/datum/hotel_guest/G in guests)
		people += list(G.row())
	var/list/active_prompt = null
	if (islist(dance_prompt) && world.time <= dance_prompt["ends"])
		active_prompt = list("dance" = dance_prompt["dance"], "ends" = dance_prompt["ends"])
	.["whole"] = list(
		"name" = plan["name"],
		"width" = plan["width"],
		"depth" = plan["depth"],
		"floor" = plan["floor"],
		"wall" = plan["wall"],
		"arrange" = !!plan["arrange"],
		"owner" = owner,
		"access" = access,
		"max_guests" = max_guests,
		"public" = is_public,
		"radio_station" = radio_station,
		"jukebox" = ensure_jukebox(),
		"game" = list("ttt" = ensure_ttt(), "cards" = card_games()),
		"dance_prompt" = active_prompt,
		"rugs" = plan["rugs"],
		"walls" = plan["walls"],
		"things" = furniture,
		"guests" = people)
	if (storeys > 1)
		var/list/whole = .["whole"]
		whole += list("storeys" = storeys, "flights" = plan["flights"], "look" = plan["look"], "paint" = plan["paint"], "rig" = plan["rig"], "lights" = lights)

/// Returns whether a player can arrange/add/remove furniture in this room.
/datum/hotel_room/proc/can_edit(player, is_mod = FALSE)
	if (storeys > 1)
		return FALSE // a hall stays as it was built
	if (is_mod)
		return TRUE
	if (!is_public && owner == "[player]")
		return TRUE
	return !!plan["arrange"]

/// Returns whether a player can change room settings or kick guests from this room.
/datum/hotel_room/proc/can_manage(player, is_mod = FALSE)
	if (is_mod)
		return TRUE
	return !is_public && owner == "[player]"

/// Serializes this room's layout and settings for rooms.json.
/datum/hotel_room/proc/serialize_plan()
	var/list/saved_things = list()
	for (var/thing_id in things)
		var/datum/hotel_thing/T = things[thing_id]
		saved_things += list(list(T.kind, T.x, T.y, T.dir))
	return list(
		"name" = plan["name"],
		"width" = plan["width"],
		"depth" = plan["depth"],
		"floor" = plan["floor"],
		"wall" = plan["wall"],
		"arrange" = !!plan["arrange"],
		"owner" = owner,
		"access" = access,
		"max_guests" = max_guests,
		"radio_station" = radio_station,
		"door" = plan["door"],
		"rugs" = plan["rugs"],
		"walls" = plan["walls"],
		"things" = saved_things)

/// Returns the first tile inside the door that nobody stands on.
/datum/hotel_room/proc/free_door()
	var/list/doors = plan["door"]
	for (var/list/at in doors)
		if (!standing_at(at[1], at[2]))
			return at
	return pick(doors)

/// Returns who stands or will stand on a tile, or null.
/datum/hotel_room/proc/standing_at(x, y, z = 0, datum/hotel_guest/but = null)
	for (var/datum/hotel_guest/G in guests)
		if (G == but)
			continue
		var/list/end = length(G.path) ? G.path[G.path.len] : list(G.x, G.y, G.z)
		if (end[1] == x && end[2] == y && end[3] == z)
			return G
	return null

/datum/hotel_room/proc/inside(x, y, z = 0)
	return x >= 1 && y >= 1 && z >= 0 && x <= width && y <= depth && z < storeys && x == round(x) && y == round(y) && z == round(z)

/// Returns the number of the flight of stairs on a tile that climbs from a storey, or 0.
/datum/hotel_room/proc/flight_at(x, y, z)
	var/list/flights = plan["flights"]
	for (var/i = 1 to length(flights))
		var/list/F = flights[i]
		if (F[1] == x && F[2] == y && F[3] == z)
			return i
	return 0

/// Returns the tile or flight of a number as list(x, y, storey). Somebody on a flight is half a storey up.
/datum/hotel_room/proc/tile_of(number)
	if (number > taken.len)
		var/list/F = plan["flights"][number - taken.len]
		return list(F[1], F[2], F[3] + 0.5)
	number--
	return list(number % width + 1, round(number / width) % depth + 1, round(number / (width * depth)))

/// Returns the numbers one step from a tile leads to: straight steps first, so that nobody zigzags, and none that cuts a
/// corner. A flight of stairs is one step from its foot, and its head one step from it.
/datum/hotel_room/proc/steps_from(number)
	var/list/found = steps[number]
	if (found)
		return found
	found = list()
	steps[number] = found
	var/list/flights = plan["flights"]
	if (number > taken.len)
		var/list/F = flights[number - taken.len]
		found += tile_number(F[1] - hotel_dx(F[4]), F[2] - hotel_dy(F[4]), F[3])
		found += tile_number(F[1] + hotel_dx(F[4]), F[2] + hotel_dy(F[4]), F[3] + 1)
		return found
	var/list/at = tile_of(number)
	var/list/past = list()
	for (var/way in list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST))
		var/dx = hotel_dx(way)
		var/dy = hotel_dy(way)
		if (!inside(at[1] + dx, at[2] + dy, at[3]) || taken[number + dx + dy * width])
			continue
		if (dx && dy && (taken[number + dx] || taken[number + dy * width]))
			if (in_reach(at[1], at[2], at[3], way))
				past += number + dx + dy * width
			continue
		found += number + dx + dy * width
	if (!found.len && taken[number])
		found += past // up from a seat between others: past the arm of the next one
	for (var/i = 1 to length(flights))
		var/list/F = flights[i]
		var/up = at[3] == F[3] ? -1 : (at[3] == F[3] + 1 ? 1 : 0)
		if (up && at[1] == F[1] + up * hotel_dx(F[4]) && at[2] == F[2] + up * hotel_dy(F[4]))
			found += taken.len + i
	return found

/// Whether an arm gets from a tile to the one beside it in some direction: not round the corner of a wall.
/datum/hotel_room/proc/in_reach(x, y, z, way)
	var/dx = hotel_dx(way)
	var/dy = hotel_dy(way)
	if (!dx || !dy)
		return TRUE
	return taken[tile_number(x + dx, y, z)] != "wall" || taken[tile_number(x, y + dy, z)] != "wall"

/// Returns the tiles from one to another as list(x, y, storey) each, the first one left out, or null when there is no way.
/// People walk through each other but don't stop on each other. For a thing the way ends on it or beside it.
/datum/hotel_room/proc/way(from_x, from_y, from_z, to_x, to_y, to_z, datum/hotel_thing/thing, datum/hotel_guest/who)
	if (!inside(to_x, to_y, to_z))
		return null
	/// By the number of a tile: how good it is to end there. 1 is best.
	var/list/ends = new /list(steps.len)
	var/ways = 0
	/// The tile of a seat or bed, which is got onto from the ones beside it.
	var/onto = thing && (thing.use() in list("seat", "bed")) ? tile_number(thing.x, thing.y, thing.z) : 0
	if (onto)
		for (var/way in list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST))
			var/x = thing.x + hotel_dx(way)
			var/y = thing.y + hotel_dy(way)
			if (!inside(x, y, thing.z) || taken[tile_number(x, y, thing.z)] || !in_reach(thing.x, thing.y, thing.z, way))
				continue
			// Past the arm of the next seat only where there is no other way.
			var/past = hotel_dx(way) && hotel_dy(way) && (taken[tile_number(x, thing.y, thing.z)] || taken[tile_number(thing.x, y, thing.z)])
			ends[tile_number(x, y, thing.z)] = past ? 2 : 1
			ways++
	else if (thing)
		var/front = thing.front()
		for (var/way in list(front, turn(front, 90), turn(front, -90), turn(front, 45), turn(front, -45), turn(front, 180), turn(front, 135), turn(front, -135)))
			if (ways && thing.held())
				break // only from the side the keys are on
			var/x = thing.x + hotel_dx(way)
			var/y = thing.y + hotel_dy(way)
			if (inside(x, y, thing.z) && !taken[tile_number(x, y, thing.z)] && !standing_at(x, y, thing.z, who) && in_reach(thing.x, thing.y, thing.z, way))
				ends[tile_number(x, y, thing.z)] = ++ways
	else if (!taken[tile_number(to_x, to_y, to_z)] && !standing_at(to_x, to_y, to_z, who))
		ends[tile_number(to_x, to_y, to_z)] = 1
		ways++
	var/start = from_z == round(from_z) ? tile_number(from_x, from_y, from_z) : taken.len + flight_at(from_x, from_y, round(from_z))
	if (onto && start == onto)
		return list()
	if (!ways)
		return null
	// Outwards from where they are, ring by ring.
	var/list/came = new /list(steps.len)
	came[start] = start
	var/list/open = list(start)
	var/found = 0
	for (var/i = 1, i <= open.len, i++)
		var/at = open[i]
		if (ends[at] && (!found || ends[at] < ends[found]))
			found = at
			if (ends[at] == 1)
				break
		for (var/next in (steps[at] || steps_from(at)))
			if (!came[next])
				came[next] = at
				open += next
	if (!found)
		return null
	. = onto ? list(list(thing.x, thing.y, thing.z)) : list()
	while (found != start)
		. = list(tile_of(found)) + .
		found = came[found]

/// Moves or turns a thing. Returns why that can't be done, or null.
/datum/hotel_room/proc/place(datum/hotel_thing/T, x, y, way, player = null, is_mod = FALSE)
	if (!can_edit(player, is_mod))
		return "Nothing can be moved in this room."
	if (!(way in list(NORTH, SOUTH, EAST, WEST)))
		return "It can't face that way."
	if (T.user)
		return "Somebody is using it."
	for (var/list/at in T.tiles(x, y, way))
		var/datum/hotel_thing/other = inside(at[1], at[2]) ? taken[tile_number(at[1], at[2])] : null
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
	if (!is_public)
		if (player)
			hotel.grant_badge(player, "decorator")
		hotel.save_rooms()
	return null

/// Places a new furniture piece from the catalogue into this room. Returns error text or null.
/datum/hotel_room/proc/add_thing(kind, x, y, way, player, is_mod = FALSE)
	if (!can_edit(player, is_mod))
		return "You can't add furniture in this room."
	var/list/known = hotel_kinds()
	if (!istext(kind) || !known[kind])
		return "That furniture is not in the catalogue."
	if (things.len >= HOTEL_ROOM_MAX_THINGS)
		return "This room has reached its furniture limit."
	if (kind == "trophy_case" && !is_mod)
		var/list/P = hotel.profile_of(player)
		if (!("trophy_case" in P["unlocks"]) && !("architect" in P["badges_earned"]))
			return "Unlock the Master Builder badge to place a trophy case."
	if (!(way in list(NORTH, SOUTH, EAST, WEST)))
		return "It can't face that way."
	var/datum/hotel_thing/T = new
	T.id = "[next_thing_id++]"
	T.room = src
	T.kind = kind
	T.x = x
	T.y = y
	T.dir = way
	T.on = T.use() == "lamp"
	for (var/list/at in T.tiles(x, y, way))
		if (!inside(at[1], at[2]) || taken[tile_number(at[1], at[2])])
			return "There is no room for it there."
		if (standing_at(at[1], at[2]))
			return "Somebody is standing there."
		for (var/list/door in plan["door"])
			if (door[1] == at[1] && door[2] == at[2])
				return "That would block the door."
	if (T.use() == "seat" && !inside(x + hotel_dx(way), y + hotel_dy(way)))
		return "A seat can't face the wall it stands at."
	things[T.id] = T
	note_taken()
	tell("thing_add", T.row())
	if (!is_public)
		hotel.grant_badge(player, "decorator")
		hotel.save_rooms()
	return null

/// Removes a furniture piece from this room. Returns error text or null.
/datum/hotel_room/proc/remove_thing(thing_id, player, is_mod = FALSE)
	if (!can_edit(player, is_mod))
		return "You can't remove furniture in this room."
	var/datum/hotel_thing/T = things["[thing_id]"]
	if (!T)
		return "That piece of furniture is not here."
	if (T.user)
		return "Somebody is using it."
	things -= T.id
	note_taken()
	tell("thing_remove", T.id)
	if (!is_public)
		hotel.save_rooms()
	return null

/// Creates a personal room owned by guest G. Returns the new /datum/hotel_room or error text.
/datum/hotel/proc/create_personal_room(datum/hotel_guest/G, name, size = "medium", wall = "#2f6468", floor = "carpet")
	name = trim(hotel_plain_text(name, 28))
	if (length(name) < 2)
		return "Choose a room name of 2 to 28 letters."
	var/owned_count = 0
	for (var/rid in rooms)
		var/datum/hotel_room/existing = rooms[rid]
		if (!existing.is_public && existing.owner == G.player)
			owned_count++
	if (owned_count >= HOTEL_PLAYER_MAX_ROOMS)
		return "You already own the maximum number of rooms."
	var/w = 10
	var/d = 9
	switch (size)
		if ("small")
			w = 8
			d = 7
		if ("large")
			w = 12
			d = 10
	if (!(floor in hotel_floor_ids()))
		floor = "carpet"
	if (!(wall in hotel_wall_hexes()))
		wall = "#2f6468"
	var/door_x = round(w / 2) + 1
	var/new_id = "p_[G.player]_[next_room_num++]"
	while (rooms[new_id])
		new_id = "p_[G.player]_[next_room_num++]"
	var/list/new_plan = list(
		"name" = name,
		"width" = w,
		"depth" = d,
		"floor" = floor,
		"wall" = wall,
		"arrange" = FALSE,
		"door" = list(list(door_x, d - 1), list(door_x - 1, d - 1), list(door_x, d - 2)),
		"rugs" = list(list(3, 2, 4, 4, "#3a7276", "#e8dcc8")),
		"walls" = list(list("n", door_x, "door"), list("n", 3, "picture"), list("e", 2, "window"), list("e", 4, "mirror")),
		"things" = list(
			list("bed", 2, d - 1, SOUTH),
			list("table_lamp", 1, d, SOUTH),
			list("wardrobe", 4, d, SOUTH),
			list("sofa_left", w, 4, WEST),
			list("sofa_right", w, 3, WEST),
			list("coffee_table", w - 2, 3, WEST),
			list("radio", w, d - 1, WEST),
			list("fern", 1, 1, NORTH)))
	var/datum/hotel_room/R = new /datum/hotel_room(new_id, new_plan)
	R.is_public = FALSE
	R.owner = G.player
	R.access = "open"
	R.max_guests = 16
	rooms[new_id] = R
	grant_badge(G.player, "host")
	save_rooms()
	return R

/// Deletes a personal room and returns any guests inside to the lobby.
/datum/hotel/proc/delete_personal_room(room_id, player, is_mod = FALSE)
	var/datum/hotel_room/R = rooms["[room_id]"]
	if (!R)
		return "There is no such room."
	if (R.is_public)
		return "Public rooms cannot be deleted."
	if (!R.can_manage(player, is_mod))
		return "Only the room owner can delete this room."
	var/datum/hotel_room/lobby = rooms["lobby"]
	for (var/datum/hotel_guest/guest in R.guests.Copy())
		if (lobby)
			guest.move_to(lobby)
		else
			leave(guest)
	rooms -= R.id
	save_rooms()
	return null

/// Updates settings on a personal room.
/datum/hotel/proc/update_room_settings(datum/hotel_room/R, list/req, player, is_mod = FALSE)
	if (!R || R.is_public)
		return "Public room settings cannot be changed."
	if (!R.can_manage(player, is_mod))
		return "Only the room owner can change these settings."
	if (istext(req["name"]))
		var/n = trim(hotel_plain_text(req["name"], 28))
		if (length(n) < 2)
			return "Choose a room name of 2 to 28 letters."
		R.plan["name"] = n
	if (istext(req["wall"]) && (req["wall"] in hotel_wall_hexes()))
		R.plan["wall"] = req["wall"]
	if (istext(req["floor"]) && (req["floor"] in hotel_floor_ids()))
		R.plan["floor"] = req["floor"]
	if (istext(req["access"]) && (req["access"] in list("open", "doorbell", "locked")))
		R.access = req["access"]
	if ("arrange" in req)
		R.plan["arrange"] = !!req["arrange"]
	if (isnum(req["max_guests"]))
		R.max_guests = clamp(round(req["max_guests"]), 2, 32)
	if (islist(req["rugs"]))
		var/list/clean_rugs = list()
		for (var/list/rg in req["rugs"])
			if (islist(rg) && rg.len >= 6 && isnum(rg[1]) && isnum(rg[2]) && isnum(rg[3]) && isnum(rg[4]) && istext(rg[5]) && istext(rg[6]))
				clean_rugs += list(list(clamp(round(rg[1]), 1, R.plan["width"]), clamp(round(rg[2]), 1, R.plan["depth"]), clamp(round(rg[3]), 1, R.plan["width"]), clamp(round(rg[4]), 1, R.plan["depth"]), hotel_plain_text(rg[5], 12), hotel_plain_text(rg[6], 12)))
			if (clean_rugs.len >= 4)
				break
		R.plan["rugs"] = clean_rugs
	R.tell("room_meta", list(
		"name" = R.plan["name"],
		"wall" = R.plan["wall"],
		"floor" = R.plan["floor"],
		"access" = R.access,
		"arrange" = !!R.plan["arrange"],
		"max_guests" = R.max_guests,
		"rugs" = R.plan["rugs"]))
	save_rooms()
	return null

#undef HOTEL_EVENTS_KEPT
#undef HOTEL_ROOM_MAX_THINGS
#undef HOTEL_PLAYER_MAX_ROOMS
#undef HOTEL_LIGHT_LOOKS
