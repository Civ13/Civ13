// ============================================================
// Airship sheets (docs/airship-sheets.md)
// ------------------------------------------------------------
// A ship's draught can carry a crewed airship (air_hull.dm): her deck tile
// by tile, bow to the top of the sheet and her port side on the left. Each
// tile may have a tile of deck, a gas cell hung over it and one part
// standing on it. The sheet also names the engine her engines are drawn for,
// by kind and size, as the engine maker makes them, and the crew she is
// drawn to carry.
//
// An airship yard (airship_yard.dm) builds a sheet from its stock; "Draw her
// lines" at an airship's helm draws an airship on a blank sheet of paper.
//
// A sheet travels as a design code (design_codes.dm):
//   C13AIR/1/<name>/<engine>/<cc>/<crew>/<width>/<length>/<col,row,deck,cell,part>;...
// where deck, cell and part are "-" for none.
// The checks are design checks of kind "air_sheet" (air_draught_checks.dm).
// ============================================================

#define AIR_DRAUGHT_NAME_MAX 40

// What her deck is laid from: each tile weighs air_weight against her lift.
/// Returns the table of airship deck kinds with their names, types, costs and research nodes.
/proc/air_draught_decks()
	var/static/list/table
	if (!table)
		table = list(
		"p" = list("name" = "airship planks", "path" = /obj/covers/airship_deck, "cost" = list("wood" = 3), "node" = "lighter_than_air_flight"),
		"a" = list("name" = "aluminium airship frame", "path" = /obj/covers/airship_deck/aluminium, "cost" = list("aluminium" = 3), "node" = "powered_flight"),
		"s" = list("name" = "steel airship frame", "path" = /obj/covers/airship_deck/steel, "cost" = list("steel" = 3), "node" = "powered_flight"),
		)
	return table

// The gas cells hung over a tile of deck; each holds up max_lift when full.
/// Returns the table of airship gas cell kinds with their names, types, costs and research nodes.
/proc/air_draught_cells()
	var/static/list/table
	if (!table)
		table = list(
		"c" = list("name" = "gas cell", "path" = /obj/structure/airship_gas_cell, "cost" = list("cloth" = 20), "node" = "lighter_than_air_flight"),
		"r" = list("name" = "rubberised gas cell", "path" = /obj/structure/airship_gas_cell/rubber, "cost" = list("cloth" = 20, "plastic" = 5), "node" = "lighter_than_air_flight"),
		"k" = list("name" = "goldbeater's skin cell", "path" = /obj/structure/airship_gas_cell/skin, "cost" = list("cloth" = 20, "casings" = 6), "node" = "lighter_than_air_flight"),
		)
	return table

// What can stand on a tile of deck. "E" is the sheet's own engine; the fuel
// tanks are the vehicle sheet's (craft/vehicle_draught.dm).
/// Returns the table of placeable airship parts such as helm, engine, fuel tanks and bomb hatch.
/proc/air_draught_parts()
	var/static/list/table
	if (!table)
		table = list(
		"W" = list("name" = "airship helm", "path" = /obj/structure/airship_helm, "cost" = list("wood" = 10), "node" = "lighter_than_air_flight"),
		"E" = list("name" = "engine", "path" = /obj/structure/engine/internal, "node" = "combustion"),
		"Y" = list("name" = "small fuel tank (120u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small, "cost" = list("steel" = 10), "tank" = TRUE, "node" = "combustion"),
		"M" = list("name" = "medium fuel tank (180u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank, "cost" = list("steel" = 15), "tank" = TRUE, "node" = "combustion"),
		"T" = list("name" = "large fuel tank (250u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank, "cost" = list("steel" = 20), "tank" = TRUE, "node" = "combustion"),
		"X" = list("name" = "huge fuel tank (450u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank, "cost" = list("steel" = 36), "tank" = TRUE, "node" = "combustion"),
		"B" = list("name" = "bomb hatch", "path" = /obj/structure/airship_bomb_hatch, "cost" = list("steel" = 6), "node" = "powered_flight"),
		)
	return table

/datum/air_draught
	var/name = "airship"
	var/engine = "gasoline"
	var/cc = 2000
	var/crew = 4
	var/width = 3
	var/length = 5
	// "col,row" = list(deck key or null, cell key or null, part key or null).
	// Column 1 is her port side, row 1 her bow.
	var/list/cells = list()

/datum/air_draught/New(new_width = 3, new_length = 5)
	..()
	if (!set_size(new_width, new_length))
		set_size(3, 5)

/// Returns the cell data for the given column and row of the sheet.
/datum/air_draught/proc/cell(col, row)
	return cells["[col],[row]"]

/// Returns TRUE when w and l are whole numbers within the allowed airship sheet size.
/datum/air_draught/proc/size_allowed(w, l)
	if (!isnum(w) || !isnum(l) || w != round(w) || l != round(l))
		return FALSE
	return w >= AIR_DRAUGHT_MIN && w <= AIR_DRAUGHT_MAX && l >= AIR_DRAUGHT_MIN && l <= AIR_DRAUGHT_MAX

// Resizes the sheet, keeping what is drawn on the tiles it keeps. New tiles
// are empty air.
/// Resizes the sheet to w by l, keeping existing cells. Returns FALSE if the size is not allowed.
/datum/air_draught/proc/set_size(w, l)
	if (!size_allowed(w, l))
		return FALSE
	width = w
	length = l
	var/list/kept = cells
	cells = list()
	for (var/row = 1, row <= length, row++)
		for (var/col = 1, col <= width, col++)
			var/list/old = kept["[col],[row]"]
			cells["[col],[row]"] = old ? old.Copy() : list(null, null, null)
	return TRUE

/// Sets the engine kind and displacement. Returns FALSE if the engine or its cc is out of range.
/datum/air_draught/proc/set_engine(new_engine, new_cc)
	var/list/E = vehicle_draught_engines[new_engine]
	if (!E || E["marine"] || !isnum(new_cc) || new_cc != round(new_cc) || new_cc < E["min"] || new_cc > E["max"])
		return FALSE
	engine = new_engine
	cc = new_cc
	return TRUE

/// Sets the crew count. Returns FALSE if it is not a valid whole number in range.
/datum/air_draught/proc/set_crew(new_crew)
	if (!isnum(new_crew) || new_crew != round(new_crew) || new_crew < 0 || new_crew > AIR_DRAUGHT_MAX_DECK)
		return FALSE
	crew = new_crew
	return TRUE

// A deck key, or null to leave the tile open air (taking its cell and part).
/// Sets or clears the deck kind of a cell. Returns FALSE if the cell or deck kind is invalid.
/datum/air_draught/proc/set_deck(col, row, deck)
	var/list/C = cell(col, row)
	if (!C || (deck && !air_draught_decks()[deck]))
		return FALSE
	C[1] = deck
	if (!deck)
		C[2] = null
		C[3] = null
	return TRUE

/// Sets or clears the gas cell of a cell. Returns FALSE if invalid or the cell has no deck.
/datum/air_draught/proc/set_gas_cell(col, row, gas_cell)
	var/list/C = cell(col, row)
	if (!C || (gas_cell && (!air_draught_cells()[gas_cell] || !C[1])))
		return FALSE
	C[2] = gas_cell
	return TRUE

/// Sets or clears the part of a cell. Returns FALSE if invalid or the cell has no deck.
/datum/air_draught/proc/set_part(col, row, part)
	var/list/C = cell(col, row)
	if (!C || (part && (!air_draught_parts()[part] || !C[1])))
		return FALSE
	C[3] = part
	return TRUE

// The "col,row" keys of the tiles with this part key.
/// Returns the keys of all cells holding the given part.
/datum/air_draught/proc/part_cells(part)
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[3] == part)
			. += key

// One list(engine path, cc) per engine drawn, for engine_parts_total() (engines.dm).
/// Returns the engines the sheet builds, each as list(path, cc).
/datum/air_draught/proc/engine_builds()
	. = list()
	var/path = part_path("E")
	if (!ispath(path, /obj/structure/engine/internal))
		return
	for (var/i in 1 to count_parts("E"))
		. += list(list(path, cc))

/// Returns how many cells hold the given part.
/datum/air_draught/proc/count_parts(part)
	var/list/L = part_cells(part)
	return L.len

/// Returns the keys of all cells holding a fuel tank.
/datum/air_draught/proc/tank_cells()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/P = C[3] ? air_draught_parts()[C[3]] : null
		if (P && P["tank"])
			. += key

/// Returns the keys of all cells that have a deck.
/datum/air_draught/proc/deck_cells()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[1])
			. += key

/// Returns the keys of all cells that have a gas cell.
/datum/air_draught/proc/gas_cells()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2])
			. += key

// The tiles of deck joined edge to edge to the first, as the helm's survey
// takes her deck; the rest would be left behind.
/// Returns the deck cells connected to the first deck cell by orthogonal steps.
/datum/air_draught/proc/joined_deck()
	var/list/deck = deck_cells()
	if (!deck.len)
		return list()
	var/list/found = list(deck[1])
	var/list/queue = list(deck[1])
	while (queue.len)
		var/list/at = splittext(queue[1], ",")
		queue.Cut(1, 2)
		var/col = text2num(at[1])
		var/row = text2num(at[2])
		for (var/list/step in list(list(0, 1), list(0, -1), list(1, 0), list(-1, 0)))
			var/key = "[col + step[1]],[row + step[2]]"
			var/list/N = cells[key]
			if (N && N[1] && !(key in found))
				found += key
				queue += key
	return found

/// Returns the type path built for the given part, using the chosen engine for the engine part.
/datum/air_draught/proc/part_path(part)
	if (part == "E")
		var/list/E = vehicle_draught_engines[engine]
		return E ? E["path"] : null
	var/list/P = air_draught_parts()[part]
	return P ? P["path"] : null

/// Returns the display name of the given part.
/datum/air_draught/proc/part_name(part)
	if (part == "E")
		return "[cc]cc [engine_name()]"
	var/list/P = air_draught_parts()[part]
	return P ? P["name"] : part

/// Returns the display name of the chosen engine kind.
/datum/air_draught/proc/engine_name()
	var/list/E = vehicle_draught_engines[engine]
	return E ? E["name"] : engine

// What she weighs against her lift, as the helm weighs her: each tile's
// air_weight, and her engines, full tanks and empty bomb hatches as air_load()
// weighs them (air_hull.dm). People aboard weigh one each.
/// Returns the total weight of her deck and parts, tanks full.
/datum/air_draught/proc/weight()
	. = 0
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/K = C[1] ? air_draught_decks()[C[1]] : null
		if (K)
			var/obj/covers/airship_deck/P = K["path"]
			. += initial(P.air_weight)
		if (C[3])
			. += part_air_load(C[3])

/// Returns what the part drawn as key weighs against her lift.
/datum/air_draught/proc/part_air_load(part)
	if (part == "E")
		return vehicle_weight_air_load(engine_vehicle_weight(cc))
	var/list/P = air_draught_parts()[part]
	if (!P || part == "W")
		return 0
	var/obj/O = P["path"]
	var/w = initial(O.w_class) * 2
	if (P["tank"])
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = O
		w += liquid_vehicle_weight(initial(K.volume))
	return vehicle_weight_air_load(w)

/// Returns the deck weight plus the crew count.
/datum/air_draught/proc/crewed_weight()
	return weight() + crew

// What her gas cells hold up full of hydrogen, whole. Helium lifts a tenth less.
/// Returns the total lift of all gas cells.
/datum/air_draught/proc/lift()
	. = 0
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/G = C[2] ? air_draught_cells()[C[2]] : null
		if (G)
			var/obj/structure/airship_gas_cell/P = G["path"]
			. += initial(P.max_lift)

// What her engines push: each one's power, against her tiles of deck.
/// Returns the engine power for the chosen engine kind and displacement.
/datum/air_draught/proc/engine_power()
	var/list/E = vehicle_draught_engines[engine]
	if (!E)
		return 0
	var/obj/structure/engine/internal/P = E["path"]
	return initial(P.maxpower) * cc / 1000

/// Returns the steel the chosen engine costs at its displacement.
/datum/air_draught/proc/engine_steel()
	var/list/E = vehicle_draught_engines[engine]
	return E ? -round(-E["steel"] * cc / 1000) : 0

/// Returns the combined material cost list of every deck, gas cell and part in the design.
/datum/air_draught/proc/costs()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[1])
			ship_draught_add_cost(., air_draught_decks()[C[1]]["cost"])
		if (C[2])
			ship_draught_add_cost(., air_draught_cells()[C[2]]["cost"])
		if (C[3] == "E")
			ship_draught_add_cost(., list("steel" = engine_steel()))
		else if (C[3])
			ship_draught_add_cost(., air_draught_parts()[C[3]]["cost"])

/// Returns the material cost of the design as readable text.
/datum/air_draught/proc/costs_text()
	var/list/C = costs()
	var/list/parts = list()
	for (var/material in C)
		parts += "[C[material]] [material == "casings" ? "sausage casings" : material]"
	return english_list(parts)

// The research nodes what is drawn needs.
/// Returns the research nodes the design needs.
/datum/air_draught/proc/nodes()
	. = list("lighter_than_air_flight")
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[1])
			. |= air_draught_decks()[C[1]]["node"]
		if (C[2])
			. |= air_draught_cells()[C[2]]["node"]
		if (C[3])
			. |= air_draught_parts()[C[3]]["node"]

// Why she could not be built and flown as drawn; an empty list when she could.
/// Returns the list of problems found in the design by the airship sheet checks.
/datum/air_draught/proc/problems()
	return design_errors("air_sheet", src)

// Everything the checks find. The caller owns the report.
/// Runs the airship sheet checks and returns the design report.
/datum/air_draught/proc/check_design()
	return design_report("air_sheet", src)

/// Returns an HTML summary of the design: size, cost, weight, lift and whether it can be built.
/datum/air_draught/proc/summary_text()
	var/list/lines = list()
	var/list/deck = deck_cells()
	lines += "<b>[name]</b>: an airship of [deck.len] tile\s of deck in a [width] by [length] rectangle, bow to the top of the sheet."
	lines += "Building her takes [costs_text()]. Her engines are drawn as [cc]cc [engine_name()]s."
	lines += "With full tanks she weighs [round(weight(), 0.1)] and [round(crewed_weight(), 0.1)] with a crew of [crew]; her gas cells hold up [lift()] full of hydrogen."
	// What she will do on full tanks (air_figures.dm).
	lines += figure_lines()
	var/datum/design_report/R = check_design()
	lines += R.blocked() ? "<span class='warning'>Not ready to build:</span>" : "As drawn she can be built at an airship yard."
	lines += R.chat_lines()
	qdel(R)
	return jointext(lines, "<br>")

// ---- Design codes ----

/// Returns the design encoded as a shareable text code.
/datum/air_draught/proc/to_code()
	var/list/tiles = list()
	for (var/row = 1, row <= length, row++)
		for (var/col = 1, col <= width, col++)
			var/list/C = cell(col, row)
			if (!C[1])
				continue
			tiles += "[col],[row],[C[1]],[C[2] ? C[2] : "-"],[C[3] ? C[3] : "-"]"
	return "C13AIR/1/[ship_draught_code_name(name)]/[engine]/[cc]/[crew]/[width]/[length]/[jointext(tiles, ";")]"

// A sheet from a code, or null when the code is not a working airship code.
// Only tiles with deck are written; the rest are open air.
/// Decodes a shared design code into an airship draught. Returns null when the code is invalid.
/proc/air_draught_from_code(code)
	var/list/F = design_code_fields(code, "AIR", DESIGN_CODE_AIR_MAX)
	if (!F || F.len != 7)
		return null
	var/w = text2num(F[5])
	var/l = text2num(F[6])
	var/datum/air_draught/D = new(w, l)
	if (D.width != w || D.length != l || !D.set_engine(F[2], text2num(F[3])) || !D.set_crew(text2num(F[4])))
		qdel(D)
		return null
	D.name = air_draught_clean_name(replacetext(F[1], "_", " "))
	var/list/tiles = length(F[7]) ? splittext(F[7], ";") : list()
	if (tiles.len > w * l)
		qdel(D)
		return null
	var/list/seen = list()
	for (var/tile in tiles)
		var/list/T = splittext(tile, ",")
		if (T.len != 5)
			qdel(D)
			return null
		var/col = text2num(T[1])
		var/row = text2num(T[2])
		if (seen["[col],[row]"] || !D.cell(col, row) || T[3] == "-")
			qdel(D)
			return null
		seen["[col],[row]"] = TRUE
		if (!D.set_deck(col, row, T[3]) || !D.set_gas_cell(col, row, T[4] == "-" ? null : T[4]) || !D.set_part(col, row, T[5] == "-" ? null : T[5]))
			qdel(D)
			return null
	return D

/// Returns a cleaned, length-limited name for an airship, or a default if text is not usable.
/proc/air_draught_clean_name(text)
	if (!istext(text))
		return "airship"
	text = replacetext(replacetext(replacetext(text, "/", " "), ";", " "), ",", " ")
	text = trim(sanitize(copytext(text, 1, AIR_DRAUGHT_NAME_MAX + 1)))
	return length(text) ? text : "airship"

// ---- Ready-made sheets ----

// A sheet from rows of "deck cell part" triples, bow row first, port tile
// first; "." is none, and a tile whose deck is "." is open air.
/// Builds an airship draught named new_name from rows of tile codes, with the given engine, cc and crew.
/proc/air_draught_from_rows(new_name, new_engine, new_cc, new_crew, list/rows)
	var/list/first = splittext(rows[1], " ")
	var/datum/air_draught/D = new(first.len, rows.len)
	D.name = new_name
	D.set_engine(new_engine, new_cc)
	D.set_crew(new_crew)
	for (var/row = 1, row <= rows.len, row++)
		var/list/tiles = splittext(rows[row], " ")
		for (var/col = 1, col <= tiles.len, col++)
			var/t = tiles[col]
			if (copytext(t, 1, 2) == ".")
				continue
			D.set_deck(col, row, copytext(t, 1, 2))
			D.set_gas_cell(col, row, copytext(t, 2, 3) == "." ? null : copytext(t, 2, 3))
			D.set_part(col, row, copytext(t, 3, 4) == "." ? null : copytext(t, 3, 4))
	return D

// Each one can be built as drawn (the probe checks). Their engines are sized
// for full ahead with push to spare and no more: an engine burns in
// proportion to its size, so a bigger one only shortens her range
// (air_figures.dm).
/// Returns the list of example airship draughts.
/proc/air_draught_examples()
	. = list()
	// A wooden scout gondola with a small engine aft.
	. += air_draught_from_rows("scout airship", "gasoline", 300, 3, list(
		".. pcW ..",
		"pc. pc. pc.",
		"pc. pcE pcY",
		".. pc. ..",
	))
	// An aluminium cargo ship with two engines and her tanks.
	. += air_draught_from_rows("cargo airship", "diesel", 600, 6, list(
		"ac. arW ac.",
		"ac. ar. ac.",
		"ac. ar. ac.",
		"acE ar. acE",
		"acT ac. acT",
	))
	// A steel-framed bomber with skin cells and bomb hatches.
	. += air_draught_from_rows("airship bomber", "gasoline", 500, 6, list(
		"sk. skW sk.",
		"skB sk. skB",
		"sk. skB sk.",
		"sk. sk. sk.",
		"skE sk. skE",
		"skT sk. skT",
	))

// ---- The sheet ----

/// Returns the airship design stored on this sheet, or null if it is blank.
/obj/item/ship_draught/proc/air_draught()
	return draught_code ? air_draught_from_code(draught_code) : null

/// Returns TRUE when the sheet holds an airship design.
/obj/item/ship_draught/proc/air_draught_kind()
	return draught_code && design_code_kind(draught_code) == "AIR"

/// Stores airship design D on the sheet and renames the sheet after it.
/obj/item/ship_draught/proc/take_air(datum/air_draught/D)
	draught_code = D ? D.to_code() : ""
	name = D ? "airship sheet ([D.name])" : initial(name)

/// Shows H a menu to draw on, export or import the sheet's airship design D.
/obj/item/ship_draught/proc/air_sheet_menu(mob/living/human/H, datum/air_draught/D)
	var/choice = draught_pick_action(H, D.summary_text(), list("Draw on the sheet", DRAUGHT_EXPORT_LABEL, DRAUGHT_IMPORT_LABEL))
	if (choice == "Draw on the sheet")
		open_air_designer(H)
	else if (choice == DRAUGHT_EXPORT_LABEL)
		draught_export(H, D.name)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		draught_import(H)

// ---- Drawing an airship ----

// The sheet of a commissioned airship, or the reason she cannot be drawn.
// Her bow is the way her helm faces.
/// Returns a text survey of the commissioned airship at helm, or a refusal message if it has no deck.
/proc/air_draught_survey(obj/structure/airship_helm/helm)
	if (!helm || !helm.craft || !helm.craft.body)
		return "Only a commissioned airship can have her lines drawn."
	var/datum/craft_body/built/air/B = helm.craft.body
	var/list/deck = B.cells()
	if (!deck.len)
		return "She has no deck to draw."
	var/turf/first = deck[1]
	var/min_x = first.x
	var/max_x = first.x
	var/min_y = first.y
	var/max_y = first.y
	for (var/turf/T in deck)
		min_x = min(min_x, T.x)
		max_x = max(max_x, T.x)
		min_y = min(min_y, T.y)
		max_y = max(max_y, T.y)
	var/facing = helm.dir
	if (!(facing in list(NORTH, SOUTH, EAST, WEST)))
		facing = NORTH
	var/w = (facing & (NORTH | SOUTH)) ? max_x - min_x + 1 : max_y - min_y + 1
	var/l = (facing & (NORTH | SOUTH)) ? max_y - min_y + 1 : max_x - min_x + 1
	var/datum/air_draught/D = new(w, l)
	if (D.width != w || D.length != l)
		qdel(D)
		return "She is [w] by [l] tiles; a sheet holds airships [AIR_DRAUGHT_MIN] to [AIR_DRAUGHT_MAX] tiles each way."
	D.name = air_draught_clean_name(helm.craft.name)
	for (var/turf/T in deck)
		var/col
		var/row
		switch (facing)
			if (NORTH)
				col = T.x - min_x + 1
				row = max_y - T.y + 1
			if (SOUTH)
				col = max_x - T.x + 1
				row = T.y - min_y + 1
			if (EAST)
				col = max_y - T.y + 1
				row = max_x - T.x + 1
			else
				col = T.y - min_y + 1
				row = T.x - min_x + 1
		D.set_deck(col, row, air_draught_deck_on(T))
		D.set_gas_cell(col, row, air_draught_cell_on(T))
		D.set_part(col, row, air_draught_part_on(D, T))
	for (var/turf/T in deck)
		var/obj/structure/engine/internal/E = null
		for (var/obj/structure/engine/internal/M in T) // any storey: cargo_rides() leaves out what is not aboard
			if (B.cargo_rides(M))
				E = M
				break
		if (!E)
			continue
		for (var/key in vehicle_draught_engines)
			var/list/K = vehicle_draught_engines[key]
			if (E.type == K["path"])
				D.set_engine(key, E.enginesize)
		break
	return D

/// Returns the draught deck key of the airship deck on T, or null if there is none.
/proc/air_draught_deck_on(turf/T)
	var/obj/covers/airship_deck/K = locate() in T
	if (!K)
		return null
	for (var/key in air_draught_decks())
		if (K.type == air_draught_decks()[key]["path"])
			return key
	return "p"

/// Returns the draught gas cell key of the gas cell on T, or null if there is none.
/proc/air_draught_cell_on(turf/T)
	var/obj/structure/airship_gas_cell/G = locate() in T // any storey: a hull or vehicle carries its whole tile
	if (!G)
		return null
	for (var/key in air_draught_cells())
		if (G.type == air_draught_cells()[key]["path"])
			return key
	return "c"

// The most telling part on T: the helm, an engine, a bomb hatch, a tank.
/// Returns the draught part key of the airship part on T, or null if there is none.
/proc/air_draught_part_on(datum/air_draught/D, turf/T)
	if (locate(/obj/structure/airship_helm) in T) // any storey: a hull or vehicle carries its whole tile
		return "W"
	if (locate(/obj/structure/engine/internal) in T) // any storey: a hull or vehicle carries its whole tile
		return "E"
	if (locate(/obj/structure/airship_bomb_hatch) in T) // any storey: a hull or vehicle carries its whole tile
		return "B"
	for (var/key in list("X", "T", "M", "Y"))
		var/path = air_draught_parts()[key]["path"]
		for (var/obj/O in T) // any storey: a hull or vehicle carries its whole tile
			if (O.type == path)
				return key
	return null

// "Draw her lines" at the helm: a blank sheet in hand becomes her sheet.
/// Has H draw the airship's lines onto a blank sheet of paper they hold.
/obj/structure/airship_helm/proc/draw_air_lines(mob/living/human/H)
	var/obj/item/weapon/paper/P = H.get_active_hand()
	if (!recipe_blank_paper(P))
		P = H.get_inactive_hand()
	if (!recipe_blank_paper(P))
		to_chat(H, SPAN_WARNING("Hold a blank sheet of paper to draw her lines on."))
		return
	var/survey = air_draught_survey(src)
	if (istext(survey))
		to_chat(H, SPAN_WARNING(survey))
		return
	var/datum/air_draught/D = survey
	if (!do_after(H, 50, src) || !recipe_blank_paper(P) || P.loc != H)
		qdel(D)
		return
	var/obj/item/ship_draught/S = new(get_turf(H))
	S.take_air(D)
	H.drop_from_inventory(P)
	qdel(P)
	H.put_in_hands(S)
	to_chat(H, SPAN_NOTICE("You draw the lines of the [D.name] on the sheet: [D.width] by [D.length] tiles, bow to the top."))
	qdel(D)

#undef AIR_DRAUGHT_NAME_MAX
