// ============================================================
// Ready rooms: "Plan a room" (docs/house-plans.md)
// ------------------------------------------------------------
// The house designer can draw a furnished room or small house from a few
// choices: what it is for, how big, which way its door faces and what it is
// built of. The drawings are in room_plans.json, laid out by the room
// generator of byond-devtools (scripts/house-catalogue.js there) and kept to
// what this planner's checks pass without a warning; tests/house_plans reads
// every one. Do not edit the file by hand.
//
// Every drawing has its door to the south and timber walls. The rest is made
// from it here: turned to face the door another way, mirrored for another
// layout, and with other parts put in for stone walls or wooden furniture.
// What holds a roof up is the same whichever way a house is turned, and stone
// reaches as far as timber and carries more.
// ============================================================

/// The ready rooms: "kinds" list(list("id", "name", "storeys"), ...), "sizes"
/// list(list("id", "name", "width", "height"), ...) and "plans" kind -> size -> drawings.
/proc/room_plans()
	var/static/list/decoded
	if (!decoded)
		var/text = file2text('code/game/objects/room_plans.json')
		decoded = text ? json_decode(text) : null
		if (!islist(decoded))
			decoded = list("kinds" = list(), "sizes" = list(), "plans" = list())
	return decoded

/// How many layouts a kind of room has in a size: each drawing, and each mirrored.
/proc/room_plan_layouts(kind, size)
	var/list/sizes = room_plans()["plans"][kind]
	var/list/drawings = sizes ? sizes[size] : null
	return length(drawings) * 2

/// Whether a kind of room is in the list, by its id.
/proc/room_plan_kind(id)
	for (var/list/K in room_plans()["kinds"])
		if (K["id"] == id)
			return K
	return null

/// A ready room as a house plan, or null when there is none like it.
///   layout  counts from 0 and goes round when it runs past the last
///   side    "S", "N", "E" or "W": the wall the door is in
///   stone   stone walls, windows and ground floor instead of timber ones
///   wooden  a campfire for the stove and wooden shelves for the racks; a smithy keeps its anvil
/proc/room_plan(kind, size, layout = 0, side = "S", stone = FALSE, wooden = FALSE)
	var/layouts = istext(kind) && istext(size) ? room_plan_layouts(kind, size) : 0
	if (!layouts || !isnum(layout) || layout < 0 || layout != round(layout) || !(side in list("S", "N", "E", "W")))
		return null
	layout %= layouts
	var/mirrored = layout % 2
	var/list/drawings = room_plans()["plans"][kind][size]
	var/datum/house_plan/drawn = house_plan_from_code("C13HOUSE/1/room/[drawings[round(layout / 2) + 1]]/")
	if (!drawn)
		return null
	var/list/K = room_plan_kind(kind)
	var/datum/house_plan/D = new
	D.name = house_plan_clean_name(lowertext(K["name"]))
	var/far = HOUSE_PLAN_SIDE + 1
	for (var/s = 1, s <= K["storeys"], s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!drawn.cell(s, x, y))
					continue
				var/floor = drawn.floor_key(s, x, y)
				var/piece = drawn.piece_key(s, x, y)
				var/furniture = drawn.furniture_key(s, x, y)
				if (stone)
					if (floor == "w")
						floor = "s"
					if (piece == "T")
						piece = "S"
					else if (piece == "N")
						piece = "M"
				if (wooden)
					if (furniture == "v")
						furniture = "h"
					else if (furniture == "r")
						furniture = "f"
				var/across = mirrored ? far - x : x
				var/nx = across
				var/ny = y
				switch (side)
					if ("N")
						nx = far - across
						ny = far - y
					if ("W")
						nx = far - y
						ny = across
					if ("E")
						nx = y
						ny = far - across
				D.set_cell(s, nx, ny, floor, piece, drawn.roof_key(s, x, y), furniture)
	qdel(drawn)
	return D

/// The choices for the window: list("kinds" = list(list(id, name, storeys), ...), "sizes" = list(list(id, name, width, height), ...)).
/// The width and height are the floor inside the walls with the door to the south.
/proc/room_plan_choices()
	var/list/kinds = list()
	for (var/list/K in room_plans()["kinds"])
		kinds += list(list(K["id"], K["name"], K["storeys"]))
	var/list/sizes = list()
	for (var/list/S in room_plans()["sizes"])
		sizes += list(list(S["id"], S["name"], S["width"], S["height"]))
	return list("kinds" = kinds, "sizes" = sizes)
