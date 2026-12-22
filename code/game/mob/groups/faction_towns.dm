// Faction towns (docs/faction-towns.md). A faction names its towns and marks
// the ground and buildings that belong to them. A mark is a name and nothing
// else: it locks nothing, claims nothing, moves no province stake, and may lie
// over another faction's marks. Land is owned through the land registry
// (land_registry.dm) and held through provinces (modules/provinces/).
//
// - Marking: Towns (Faction tab), by the leader or an officer with the
//   "registry" power (faction_offices.dm). An area is the rectangle between two
//   corners, both walked to. A building is the roofed rooms around whoever
//   marks it with their walls, found from the tiles once and kept, so it is
//   marked again after rebuilding. An area grows later by standing outside it
//   and stretching it to that spot.
// - A mark covers its ground on every storey: a cellar and a loft belong to the
//   building over and under them.
// - Reading: walking onto a mark shows its name once in the Flavor chat tab,
//   for every faction that marks the spot. Look Around names them too, and
//   Towns can tint the borders near the viewer.
// - A town begins with its first mark and ends with its last.
//
// State lives in map.faction_recruitment["towns"] (durable, renamed with the
// faction in recruitment_rename_faction()):
//   faction -> list(list("name", "by", "at", "places" = list(
//                list("name", "kind", "x1", "y1", "x2", "y2", "z", "runs"), ...)), ...)
// "runs" is null for an area; for a building it is y, first x, last x for each
// run of its tiles, flat.
//
// A step is one lookup in faction_town_index, which holds the marks touching
// each TOWN_CELL square of ground.

#define TOWN_NAME_MAX 32
#define TOWNS_PER_FACTION 8
#define TOWN_PLACES_MAX 40
#define TOWN_AREA_MAX_SIDE 128
#define TOWN_BUILDING_MAX_TILES 900
#define TOWN_CELL 16
#define TOWN_BORDER_RANGE 30
#define TOWN_BORDER_TIME (60 SECONDS)
#define TOWN_BORDER_LAYER 9.05 // over walls and a loft's floor, as stockpile borders
#define TOWN_NOTICE_AGAIN (3 MINUTES)
#define TOWN_NEW "A new town"

// Lazy runtime index (never an eager global list, see civ13-global-init-limit).
/// Ground cell -> list(list(faction, town row, place row), ...).
var/global/list/faction_town_index = null
/// The saved towns list the index was built from: a world load replaces it.
var/global/list/faction_town_index_of = null

/// The first corner of an area this body is marking.
/mob/living/human/var/tmp/turf/town_corner
/// The marks this body stands on, as faction_towns_key(), when last told.
/mob/living/human/var/tmp/town_here
/// Mark key -> world.time its name was last shown to this body.
/mob/living/human/var/tmp/list/town_told

// --- State --------------------------------------------------------------------

/// faction -> its town rows, creating the store when missing.
/obj/map_metadata/proc/town_state()
	var/list/S = recruitment_state()
	if (!islist(S["towns"]))
		S["towns"] = list()
	return S["towns"]

/proc/faction_town_place_valid(list/place)
	if (!islist(place) || !istext(place["name"]) || !(place["kind"] in list("area", "building")))
		return FALSE
	for (var/key in list("x1", "y1", "x2", "y2", "z"))
		if (!isnum(place[key]))
			return FALSE
	var/list/runs = place["runs"]
	if (place["kind"] == "building" && (!islist(runs) || !runs.len || runs.len % 3))
		return FALSE
	return place["x1"] >= 1 && place["y1"] >= 1 && place["x2"] >= place["x1"] && place["y2"] >= place["y1"] && place["x2"] <= world.maxx && place["y2"] <= world.maxy

/// The faction's town rows, dropping malformed marks and towns with none left.
/obj/map_metadata/proc/faction_towns(faction)
	if (!istext(faction) || !length(faction) || faction == "none")
		return list()
	var/list/S = town_state()
	var/list/rows = S[faction]
	if (!islist(rows))
		return list()
	for (var/list/town in rows.Copy())
		var/list/places = islist(town) ? town["places"] : null
		if (islist(places) && istext(town["name"]))
			for (var/list/place in places.Copy())
				if (!faction_town_place_valid(place))
					places -= list(place)
			if (places.len)
				continue
		rows -= list(town)
	return rows

/// The faction's town called name, or null.
/obj/map_metadata/proc/faction_town_named(faction, name)
	for (var/list/town in faction_towns(faction))
		if (lowertext(town["name"]) == lowertext(name))
			return town
	return null

/// Who may name the faction's towns and mark what belongs to them.
/obj/map_metadata/proc/can_manage_towns(mob/living/human/H, faction)
	return faction_power(H, faction, "registry")

/// Drops the index; the next lookup reads the marks again.
/proc/faction_towns_changed()
	faction_town_index = null
	faction_town_index_of = null

/proc/faction_town_cell(x, y, z)
	return "[round(x / TOWN_CELL)],[round(y / TOWN_CELL)],[z]"

/// Reads every town's marks into the index.
/obj/map_metadata/proc/index_faction_towns()
	var/list/S = town_state()
	faction_town_index = list()
	faction_town_index_of = S
	for (var/faction in S)
		for (var/list/town in faction_towns(faction))
			for (var/list/place in town["places"])
				var/list/entry = list(faction, town, place)
				for (var/cx in round(place["x1"] / TOWN_CELL) to round(place["x2"] / TOWN_CELL))
					for (var/cy in round(place["y1"] / TOWN_CELL) to round(place["y2"] / TOWN_CELL))
						var/key = "[cx],[cy],[place["z"]]"
						if (!faction_town_index[key])
							faction_town_index[key] = list()
						faction_town_index[key] += list(entry)

/// TRUE when the mark covers the ground at x, y.
/proc/faction_town_place_covers(list/place, x, y)
	if (x < place["x1"] || x > place["x2"] || y < place["y1"] || y > place["y2"])
		return FALSE
	var/list/runs = place["runs"]
	if (!runs)
		return TRUE
	for (var/i = 1, i < runs.len, i += 3)
		if (runs[i] == y && x >= runs[i + 1] && x <= runs[i + 2])
			return TRUE
	return FALSE

/// Every faction's marks on the ground at T: list(list(faction, town, place), ...).
/obj/map_metadata/proc/faction_towns_at(turf/T)
	. = list()
	if (!T)
		return
	var/list/S = faction_recruitment
	if (!islist(S) || !length(S["towns"]))
		return
	if (!faction_town_index || faction_town_index_of != S["towns"])
		index_faction_towns()
	for (var/list/entry in faction_town_index[faction_town_cell(T.x, T.y, T.z)])
		if (faction_town_place_covers(entry[3], T.x, T.y))
			. += list(entry)

/// The name of the faction's town at T, or null.
/obj/map_metadata/proc/faction_town_name_at(faction, turf/T)
	for (var/list/entry in faction_towns_at(T))
		if (entry[1] == faction)
			return entry[2]["name"]
	return null

/// Marks a place as part of the faction's town, beginning the town when it is new. runs is null for an area. Returns the place, or why not.
/obj/map_metadata/proc/add_faction_town_place(faction, town_name, place_name, x1, y1, x2, y2, z, list/runs = null, by = "")
	if (!istext(faction) || !length(faction) || faction == "none")
		return "You belong to no faction."
	town_name = room_description_clean(town_name, TOWN_NAME_MAX)
	if (!length(town_name))
		return "A town needs a name."
	if (!runs && (abs(x2 - x1) >= TOWN_AREA_MAX_SIDE || abs(y2 - y1) >= TOWN_AREA_MAX_SIDE))
		return "An area can be at most [TOWN_AREA_MAX_SIDE] tiles on a side. Mark a large town as several areas."
	place_name = room_description_clean(place_name, TOWN_NAME_MAX)
	if (!length(place_name))
		place_name = town_name
	var/list/place = list("name" = place_name, "kind" = runs ? "building" : "area", "x1" = min(x1, x2), "y1" = min(y1, y2),
		"x2" = max(x1, x2), "y2" = max(y1, y2), "z" = z, "runs" = runs)
	if (!faction_town_place_valid(place))
		return "That ground cannot be marked."
	var/list/town = faction_town_named(faction, town_name)
	if (!town)
		var/list/rows = faction_towns(faction)
		if (rows.len >= TOWNS_PER_FACTION)
			return "[faction] already has [TOWNS_PER_FACTION] towns."
		town = list("name" = town_name, "by" = by, "at" = recruitment_now(), "places" = list())
		var/list/S = town_state()
		if (!islist(S[faction]))
			S[faction] = list()
		var/list/kept = S[faction]
		kept[++kept.len] = town
	var/list/places = town["places"]
	for (var/list/other in places)
		if (lowertext(other["name"]) != lowertext(place_name))
			continue
		// A building rebuilt on its ground is marked again under its name.
		if (runs && other["runs"] && other["z"] == z && other["x1"] <= place["x2"] && place["x1"] <= other["x2"] && other["y1"] <= place["y2"] && place["y1"] <= other["y2"])
			places -= list(other)
			break
		return "[town["name"]] already has a place called [other["name"]]."
	if (places.len >= TOWN_PLACES_MAX)
		return "[town["name"]] already has [TOWN_PLACES_MAX] areas and buildings."
	places[++places.len] = place
	faction_towns_changed()
	return place

/// Stretches an area so its rectangle takes in x, y. Returns null, or why not.
/proc/expand_faction_town_area(list/place, x, y)
	var/x1 = min(place["x1"], x)
	var/y1 = min(place["y1"], y)
	var/x2 = max(place["x2"], x)
	var/y2 = max(place["y2"], y)
	if (x2 - x1 >= TOWN_AREA_MAX_SIDE || y2 - y1 >= TOWN_AREA_MAX_SIDE)
		return "An area can be at most [TOWN_AREA_MAX_SIDE] tiles on a side. Mark the new ground as another area of the town."
	place["x1"] = x1
	place["y1"] = y1
	place["x2"] = x2
	place["y2"] = y2
	faction_towns_changed()
	return null

/// Takes a mark away, and its town with it when it was the last.
/obj/map_metadata/proc/remove_faction_town_place(faction, list/town, list/place)
	var/list/places = town["places"]
	places -= list(place)
	if (!places.len)
		var/list/S = town_state()
		var/list/rows = S[faction]
		if (islist(rows))
			rows -= list(town)
			if (!rows.len)
				S -= faction
	faction_towns_changed()

/// Renames a town. Returns null, or why not.
/obj/map_metadata/proc/rename_faction_town(faction, list/town, name)
	name = room_description_clean(name, TOWN_NAME_MAX)
	if (!length(name))
		return "A town needs a name."
	var/list/other = faction_town_named(faction, name)
	if (other && other != town)
		return "[faction] already has a town called [other["name"]]."
	// An area named after its town keeps its town's name.
	for (var/list/place in town["places"])
		if (place["name"] == town["name"] && !faction_town_place_named(town, name))
			place["name"] = name
	town["name"] = name
	return null

/proc/faction_town_place_named(list/town, name)
	for (var/list/place in town["places"])
		if (lowertext(place["name"]) == lowertext(name))
			return place
	return null

/// Renames a mark. Returns null, or why not.
/proc/rename_faction_town_place(list/town, list/place, name)
	name = room_description_clean(name, TOWN_NAME_MAX)
	if (!length(name))
		return "A place needs a name."
	var/list/other = faction_town_place_named(town, name)
	if (other && other != place)
		return "[town["name"]] already has a place called [other["name"]]."
	place["name"] = name
	return null

// --- Buildings ----------------------------------------------------------------

/// The ground of the building around start, walls included, as a set of turfs; null when start is not under a roof; or text saying why not.
/proc/faction_town_building(turf/start)
	if (!room_description_turf_open(start))
		return null
	var/list/seen = list()
	seen[start] = TRUE
	var/list/queue = list(start)
	var/index = 1
	while (index <= queue.len)
		var/turf/T = queue[index++]
		for (var/dir in alldirs)
			var/turf/N = get_step(T, dir)
			if (!N || seen[N])
				continue
			// Walls join at the corners; people walk through the sides.
			var/open = room_description_turf_open(N)
			if (open && !(dir in cardinal))
				continue
			var/bounds = !open && room_description_turf_bounds(N)
			if (!open && !bounds)
				continue // out in the open
			seen[N] = TRUE
			if (seen.len > TOWN_BUILDING_MAX_TILES)
				return "This is too large to be one building. Mark it as an area instead."
			if (open)
				queue += N
				continue
			// Through an inner door into the next room, not out of the front door.
			if (!(dir in cardinal) || !(locate(/obj/structure/simple_door) in N)) // any storey: the far side is checked on the ground
				continue
			var/turf/beyond = get_step(N, dir)
			if (beyond && !seen[beyond] && room_description_turf_open(beyond))
				seen[beyond] = TRUE
				queue += beyond
	return seen

/// A set of turfs as list(x1, y1, x2, y2, runs).
/proc/faction_town_runs(list/turfs)
	var/x1 = world.maxx
	var/y1 = world.maxy
	var/x2 = 1
	var/y2 = 1
	var/z = 0
	for (var/turf/T as anything in turfs)
		x1 = min(x1, T.x)
		y1 = min(y1, T.y)
		x2 = max(x2, T.x)
		y2 = max(y2, T.y)
		z = T.z
	var/list/runs = list()
	for (var/y in y1 to y2)
		var/from = 0
		for (var/x in x1 to x2 + 1)
			var/turf/T = x <= x2 ? locate(x, y, z) : null
			if (T && turfs[T])
				if (!from)
					from = x
			else if (from)
				runs += list(y, from, x - 1)
				from = 0
	return list(x1, y1, x2, y2, runs)

// --- Reading ------------------------------------------------------------------

/// TRUE when a body on this storey is on the ground's own building: not flying over it or diving under it.
/proc/faction_town_storey(storey)
	return storey != AIRCRAFT_SKY_STOREY && storey != SEA_DIVED_STOREY

/// Marks grouped by town: list(list(faction, town, list(place name, ...)), ...).
/proc/faction_towns_grouped(list/entries)
	. = list()
	for (var/list/entry in entries)
		var/list/group = null
		for (var/list/G in .)
			if (G[1] == entry[1] && G[2] == entry[2])
				group = G
				break
		if (!group)
			group = list(entry[1], entry[2], list())
			. += list(group)
		var/list/names = group[3]
		if (entry[3]["name"] != entry[2]["name"])
			names += entry[3]["name"]

/proc/faction_town_entry_key(list/entry)
	return "[entry[1]]\n[entry[2]["name"]]\n[entry[3]["name"]]"

/// Called on every step (room_description_step()). Names the marks this body just walked onto.
/mob/living/human/proc/faction_town_step()
	if (!map || !ckey || !client)
		return
	var/list/line = faction_town_entering(map.faction_towns_at(get_turf(src)))
	if (length(line))
		to_chat(src, faction_town_chat_line(line))

/// The marks among here to name to this body now, remembering what it was told.
/mob/living/human/proc/faction_town_entering(list/here)
	. = list()
	if (!here.len || !faction_town_storey(storey_of(src)))
		town_here = null
		return
	var/list/keys = list()
	for (var/list/entry in here)
		keys += faction_town_entry_key(entry)
	var/now = jointext(keys, "\t")
	if (now == town_here)
		return
	// Someone who cannot see on the way in is told on a later step instead.
	if (!room_description_can_look(src))
		return
	town_here = now
	LAZYINITLIST(town_told)
	for (var/key in town_told.Copy())
		if (world.time - town_told[key] >= TOWN_NOTICE_AGAIN && !(key in keys))
			town_told -= key
	for (var/i in 1 to here.len)
		if (!(keys[i] in town_told))
			. += list(here[i])
		town_told[keys[i]] = world.time

/// The Flavor chat line naming marks, a line for each town.
/proc/faction_town_chat_line(list/entries)
	var/list/lines = list()
	for (var/list/group in faction_towns_grouped(entries))
		var/list/names = group[3]
		var/town = html_encode(group[2]["name"])
		if (names.len)
			lines += "<b>[html_encode(english_list(names))]</b> in [town], a town of [group[1]]"
		else
			lines += "<b>[town]</b>, a town of [group[1]]"
	return CHAT_TYPED(CHAT_FLAVOR, "<span class='room_description'>[jointext(lines, "<br>")]</span>")

/// The panel section naming the towns H stands in, or null for none.
/proc/faction_town_here_section(mob/living/human/H)
	if (!map || !faction_town_storey(storey_of(H)))
		return null
	var/list/items = list()
	for (var/list/group in faction_towns_grouped(map.faction_towns_at(get_turf(H))))
		var/list/names = group[3]
		items += list(panel_item(group[2]["name"], "Town of [group[1]][names.len ? ": [english_list(names)]" : ""]"))
	return items.len ? panel_section("Towns here", items = items) : null

/// The towns panel: where H stands, then the towns of H's own faction.
/obj/map_metadata/proc/faction_town_sections(faction, mob/living/human/H)
	. = list(faction_town_here_section(H) || panel_section("Towns here", empty = "No faction has marked a town here."))
	if (!faction || faction == "none")
		return
	for (var/list/town in faction_towns(faction))
		var/list/items = list()
		for (var/list/place in town["places"])
			items += list(panel_item(place["name"], "[capitalize(place["kind"])], [place["x2"] - place["x1"] + 1]x[place["y2"] - place["y1"] + 1] at [place["x1"]], [place["y1"]]"))
		. += list(panel_section(town["name"], notes = town["by"] ? list("Founded by [town["by"]] on [faction_seal_date(town["at"])].") : null, items = items))
	if (!length(faction_towns(faction)))
		. += list(panel_section("Towns of [faction]", empty = "[faction] has not named a town yet."))

/// Draws the edges of every town's marks near C's mob for C alone. Returns color name -> the town it stands for.
/proc/faction_town_show_borders(client/C)
	. = list()
	var/turf/at = get_turf(C?.mob)
	if (!at || !map)
		return
	var/list/colors = list("green" = "#40c060", "red" = "#e05040", "blue" = "#5080f0", "yellow" = "#e0c840", "purple" = "#b060d0", "orange" = "#f09030", "cyan" = "#40c8d0", "white" = "#ffffff")
	var/list/shown = list()
	var/list/S = map.town_state()
	for (var/faction in S)
		for (var/list/town in map.faction_towns(faction))
			var/color = colors[length(.) % colors.len + 1]
			var/drawn = FALSE
			for (var/list/place in town["places"])
				if (place["z"] != at.z)
					continue
				for (var/x in max(place["x1"], at.x - TOWN_BORDER_RANGE) to min(place["x2"], at.x + TOWN_BORDER_RANGE))
					for (var/y in max(place["y1"], at.y - TOWN_BORDER_RANGE) to min(place["y2"], at.y + TOWN_BORDER_RANGE))
						if (!faction_town_place_edge(place, x, y))
							continue
						var/image/I = image('icons/effects/effects.dmi', locate(x, y, at.z), "white", TOWN_BORDER_LAYER)
						I.color = colors[color]
						I.alpha = 70
						I.mouse_opacity = 0
						shown += I
						drawn = TRUE
			if (drawn)
				.["[town["name"]] ([faction])"] = color
	if (!shown.len)
		return
	C.images += shown
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(faction_town_hide_borders), C, shown), TOWN_BORDER_TIME)

/// TRUE when x, y is covered by the mark and lies at its edge.
/proc/faction_town_place_edge(list/place, x, y)
	if (!faction_town_place_covers(place, x, y))
		return FALSE
	return !faction_town_place_covers(place, x - 1, y) || !faction_town_place_covers(place, x + 1, y) || !faction_town_place_covers(place, x, y - 1) || !faction_town_place_covers(place, x, y + 1)

/proc/faction_town_hide_borders(client/C, list/shown)
	if (C)
		C.images -= shown

// --- Verb ---------------------------------------------------------------------

/// Verb: read about the towns here, and name and mark the faction's own.
/mob/living/human/proc/faction_towns_menu()
	set name = "Towns"
	set category = "Faction"
	set desc = "See the towns around you, and name and mark your faction's own."
	if (!map)
		return
	var/faction = civilization
	var/list/choices = list(
		picker_option("See the towns", "The towns you stand in, and everything your faction has marked.", /obj/item/weapon/paper),
		picker_option("Show the borders", "Tint the edges of every faction's towns near you for a minute.", /obj/structure/boundary_stone))
	if (map.can_manage_towns(src, faction))
		choices += faction_town_mark_options(town_corner)
	var/choice = pick_option(src, "Towns", "Towns", choices, "See the towns")
	if (!choice || civilization != faction || stat != CONSCIOUS)
		return
	switch (choice)
		if ("See the towns")
			open_panel(src, "Towns", 480, 520, map.faction_town_sections(faction, src), ui_key = "faction_towns")
		if ("Show the borders")
			var/list/legend = faction_town_show_borders(client)
			if (!legend.len)
				to_chat(src, SPAN_NOTICE("No faction has marked a town near here."))
			for (var/town in legend)
				to_chat(src, SPAN_NOTICE("[capitalize(legend[town])]: [html_encode(town)]"))
		if ("Start an area here")
			if (!faction_town_storey(storey_of(src)))
				to_chat(src, SPAN_WARNING("Stand on the ground first."))
				return
			town_corner = get_turf(src)
			to_chat(src, SPAN_NOTICE("This is the first corner. Walk to the opposite corner and choose Finish the area here."))
		if ("Finish the area here")
			faction_town_mark_area(faction)
		if ("Expand an area to here")
			faction_town_expand(faction)
		if ("Name this building")
			faction_town_mark_building(faction)
		if ("Change a name or mark here")
			faction_town_change(faction)

/// The Towns menu rows for someone who may mark towns.
/proc/faction_town_mark_options(turf/corner)
	. = list(picker_option("Start an area here", "You stand at one corner. Areas may overlap another faction's.", /obj/item/flashlight/torch))
	if (corner)
		. += list(picker_option("Finish the area here", "You stand at the corner opposite [corner.x], [corner.y].", /obj/item/flashlight/torch))
	. += list(
		picker_option("Expand an area to here", "Stretch one of your faction's areas to take in the spot where you stand.", /obj/structure/boundary_stone),
		picker_option("Name this building", "The rooms and walls around you become part of a town. Name it again after rebuilding.", /obj/structure/simple_door/key_door/custom),
		picker_option("Change a name or mark here", "Rename or remove what your faction has marked where you stand.", /obj/item/weapon/pen))

/// TRUE when src may still mark towns for faction after a prompt; says why not.
/mob/living/human/proc/faction_town_recheck(faction)
	if (!map || civilization != faction || stat != CONSCIOUS || !map.can_manage_towns(src, faction))
		return FALSE
	if (persistence_admission_blocked())
		to_chat(src, SPAN_WARNING("The world is saving. Try again in a moment."))
		return FALSE
	return TRUE

/// Asks which town a mark is for. Returns its name, or null.
/mob/living/human/proc/faction_town_ask(faction)
	var/list/options = list()
	for (var/list/town in map.faction_towns(faction))
		options += list(picker_option(town["name"], "[length(town["places"])] marked.", /obj/structure/boundary_stone))
	if (options.len)
		options += list(picker_option(TOWN_NEW, "Name another town.", /obj/item/weapon/paper))
		var/picked = pick_option(src, "Which town is it part of?", "Towns", options)
		if (picked != TOWN_NEW)
			return picked
	return player_input(src, "Name the town (up to [TOWN_NAME_MAX] letters).", "New town", "", "text", null, TRUE)

/// Asks for the town and name of a mark, checks again and adds it.
/mob/living/human/proc/faction_town_mark(faction, x1, y1, x2, y2, z, list/runs)
	var/town = faction_town_ask(faction)
	if (!length(town))
		return
	var/name = player_input(src, runs ? "Name the building, such as Town Hall or Red Lion Inn." : "Name the area, such as Harbour or Market Square. Leave it empty to use the town's name.", town, "", "text", null, TRUE)
	if (isnull(name))
		return
	if (runs && !length(room_description_clean(name, TOWN_NAME_MAX)))
		to_chat(src, SPAN_WARNING("A building needs a name."))
		return
	if (!faction_town_recheck(faction))
		return
	var/result = map.add_faction_town_place(faction, town, name, x1, y1, x2, y2, z, runs, real_name)
	if (istext(result))
		to_chat(src, SPAN_WARNING(html_encode(result)))
		return
	var/list/place = result
	log_game("[key_name(src)] marked [place["name"]] ([place["kind"]]) in the town [town] of [faction] at ([place["x1"]],[place["y1"]])-([place["x2"]],[place["y2"]],[z]).")
	to_chat(src, SPAN_NOTICE("You mark [html_encode(place["name"])] as part of [html_encode(room_description_clean(town, TOWN_NAME_MAX))]."))
	faction_town_show_borders(client)
	return TRUE

/mob/living/human/proc/faction_town_mark_area(faction)
	var/turf/from = town_corner
	var/turf/T = get_turf(src)
	if (!from || !T || from.z != T.z || !faction_town_storey(storey_of(src)))
		to_chat(src, SPAN_WARNING("The first corner is on another level. Start the area again."))
		town_corner = null
		return
	if (abs(from.x - T.x) >= TOWN_AREA_MAX_SIDE || abs(from.y - T.y) >= TOWN_AREA_MAX_SIDE)
		to_chat(src, SPAN_WARNING("An area can be at most [TOWN_AREA_MAX_SIDE] tiles on a side. Mark a large town as several areas."))
		return
	if (faction_town_mark(faction, from.x, from.y, T.x, T.y, T.z, null))
		town_corner = null

/mob/living/human/proc/faction_town_mark_building(faction)
	var/turf/T = get_turf(src)
	var/list/found = faction_town_storey(storey_of(src)) ? faction_town_building(T) : null
	if (!islist(found))
		to_chat(src, SPAN_WARNING(istext(found) ? found : "Stand inside a building, under its roof."))
		return
	var/list/box = faction_town_runs(found)
	faction_town_mark(faction, box[1], box[2], box[3], box[4], T.z, box[5])

/// Lets src stretch one of the faction's areas on this level to where they stand.
/mob/living/human/proc/faction_town_expand(faction)
	var/turf/T = get_turf(src)
	if (!T || !faction_town_storey(storey_of(src)))
		to_chat(src, SPAN_WARNING("Stand on the ground first."))
		return
	var/list/options = list()
	var/list/marks = list()
	for (var/list/town in map.faction_towns(faction))
		for (var/list/place in town["places"])
			if (place["kind"] != "area" || place["z"] != T.z || faction_town_place_covers(place, T.x, T.y))
				continue
			var/key = "[marks.len + 1]"
			marks[key] = list(town, place)
			options += list(picker_option("[place["name"]], [town["name"]]", "Now [place["x2"] - place["x1"] + 1]x[place["y2"] - place["y1"] + 1].", /obj/structure/boundary_stone, null, null, key))
	if (!options.len)
		to_chat(src, SPAN_WARNING("Stand outside one of [faction]'s areas, where its new edge should be."))
		return
	var/list/mark = marks[pick_option(src, "Expand which area to where you stand?", "Towns", options)]
	if (!mark)
		return
	var/list/town = mark[1]
	var/list/place = mark[2]
	// The prompt above blocks: they may have moved, or the mark may be gone.
	if (!faction_town_recheck(faction) || !(place in town["places"]))
		return
	if (get_turf(src) != T)
		to_chat(src, SPAN_WARNING("You moved, so the area stays as it was."))
		return
	var/problem = expand_faction_town_area(place, T.x, T.y)
	if (problem)
		to_chat(src, SPAN_WARNING(problem))
		return
	log_game("[key_name(src)] expanded [place["name"]] in the town [town["name"]] of [faction] to ([place["x1"]],[place["y1"]])-([place["x2"]],[place["y2"]],[T.z]).")
	to_chat(src, SPAN_NOTICE("[html_encode(place["name"])] now reaches here: [place["x2"] - place["x1"] + 1]x[place["y2"] - place["y1"] + 1]."))
	faction_town_show_borders(client)

/// Lets src rename or remove a mark here: their own faction's, or one left by a faction with nobody alive.
/mob/living/human/proc/faction_town_change(faction)
	var/list/options = list()
	var/list/marks = list()
	for (var/list/entry in map.faction_towns_at(get_turf(src)))
		var/own = entry[1] == faction
		if (!own && faction_is_extant(entry[1]))
			continue
		var/key = "[marks.len + 1]"
		marks[key] = entry
		options += list(picker_option("[entry[3]["name"]], [entry[2]["name"]]", own ? "Your faction's [entry[3]["kind"]]." : "Left by [entry[1]], who are gone.", /obj/structure/boundary_stone, null, null, key))
	if (!options.len)
		to_chat(src, SPAN_WARNING("[faction] has marked nothing where you stand."))
		return
	var/list/entry = marks[pick_option(src, "Which one?", "Towns", options)]
	if (!entry)
		return
	var/list/town = entry[2]
	var/list/place = entry[3]
	var/list/actions = list("Remove it")
	if (entry[1] == faction)
		actions = list("Rename it", "Rename the town", "Remove it")
	var/action = player_alert(src, "[place["name"]] in [town["name"]].", "Towns", actions + "Cancel")
	if (!(action in actions))
		return
	var/name = null
	if (action != "Remove it")
		name = player_input(src, "New name (up to [TOWN_NAME_MAX] letters).", "Towns", action == "Rename it" ? place["name"] : town["name"], "text", null, TRUE)
		if (isnull(name))
			return
	// The prompts above block: the mark may be gone, or its faction back.
	if (!faction_town_recheck(faction) || !(place in town["places"]) || (entry[1] != faction && faction_is_extant(entry[1])))
		return
	var/problem = null
	switch (action)
		if ("Rename it")
			problem = rename_faction_town_place(town, place, name)
		if ("Rename the town")
			problem = map.rename_faction_town(faction, town, name)
		if ("Remove it")
			map.remove_faction_town_place(entry[1], town, place)
	if (problem)
		to_chat(src, SPAN_WARNING(html_encode(problem)))
		return
	log_game("[key_name(src)] changed a town mark of [entry[1]] ([action]): now [place["name"]] in [town["name"]].")
	to_chat(src, SPAN_NOTICE(action == "Remove it" ? "[html_encode(place["name"])] is no longer marked." : "It is now [html_encode(place["name"])] in [html_encode(town["name"])]."))

#undef TOWN_NAME_MAX
#undef TOWNS_PER_FACTION
#undef TOWN_PLACES_MAX
#undef TOWN_AREA_MAX_SIDE
#undef TOWN_BUILDING_MAX_TILES
#undef TOWN_CELL
#undef TOWN_BORDER_RANGE
#undef TOWN_BORDER_TIME
#undef TOWN_BORDER_LAYER
#undef TOWN_NOTICE_AGAIN
#undef TOWN_NEW
