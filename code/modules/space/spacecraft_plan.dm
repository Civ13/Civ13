// ============================================================
// Spacecraft plans (docs/spacecraft-plans.md)
// ------------------------------------------------------------
// A ship's draught can carry a spacecraft: her habitat modules on up to
// SPACECRAFT_MAX_DECKS decks, each a grid of SPACECRAFT_PLAN_SIDE slots each
// way, north to the top of the sheet, deck 1 the lowest. Side by side modules
// on one deck dock, a hatch in the wall they share. A node module on a deck
// and a node in the same slot on the deck above or below make a shaft: the
// two decks are joined there (orbit_decks.dm). The plan names one bridge
// module, where her orbital helm stands (spacecraft.dm).
//
// The shipyard is the helm itself: holding the plan at an orbital helm that
// stands in a module, "Build her to plan" unfolds every planned module that
// is not built yet from the module kits aboard her (in hand, on her floors
// or in crates aboard), the bridge being the module the helm stands in.
// Decks above or below go on the planes linked there or on berth planes lent
// for them, as when a node kit grows a deck. Blank paper used on the helm
// draws the plan of the ship she is.
//
// A plan travels as a design code (design_codes.dm):
//   C13CRAFT/1/<name>/<deck,col,row,piece>;...
// The checks are design checks of kind "spacecraft_plan"
// (spacecraft_plan_checks.dm), and the spacecraft designer
// (spacecraft_designer.dm) is the window a plan is drawn in.
// ============================================================

#define SPACECRAFT_PLAN_NAME_MAX 40
#define SPACECRAFT_BUILD_DELAY 100

// The modules a plan can hold. kit: the module kit that builds it.
/// Returns the static table of spacecraft piece types.
/proc/spacecraft_plan_pieces()
	var/static/list/table
	if (!table)
		table = list(
		"H" = list("name" = "bridge module", "kind" = "quarters", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit),
		"Q" = list("name" = "quarters module", "kind" = "quarters", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit),
		"G" = list("name" = "greenhouse module", "kind" = "greenhouse", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/greenhouse),
		"W" = list("name" = "workshop module", "kind" = "workshop", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/workshop),
		"S" = list("name" = "storage module", "kind" = "storage", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/storage),
		"N" = list("name" = "node module", "kind" = "node", "core" = /obj/structure/habitat_core/node, "kit" = /obj/item/habitat_kit/node),
		"A" = list("name" = "airlock", "kind" = "airlock", "core" = /obj/structure/habitat_core/airlock, "kit" = /obj/item/habitat_kit/airlock),
		)
	return table

/datum/spacecraft_plan
	var/name = "spacecraft"
	// "deck,col,row" = piece key. Deck 1 is the lowest, column 1 west, row 1 north.
	var/list/cells = list()

/// Returns the cell key text for the given deck, col and row.
/proc/spacecraft_plan_key(deck, col, row)
	return "[deck],[col],[row]"

// list(deck, col, row) of a cell key.
/// Returns the list of deck, column and row numbers parsed from cell key at.
/proc/spacecraft_plan_where(at)
	var/list/parts = splittext(at, ",")
	return list(text2num(parts[1]), text2num(parts[2]), text2num(parts[3]))

/// Returns the piece key at the given deck, col and row, or null.
/datum/spacecraft_plan/proc/piece(deck, col, row)
	return cells[spacecraft_plan_key(deck, col, row)]

/// Returns TRUE when deck, col and row are whole numbers inside the plan grid.
/datum/spacecraft_plan/proc/in_grid(deck, col, row)
	for (var/n in list(deck, col, row))
		if (!isnum(n) || n != round(n) || n < 1)
			return FALSE
	return deck <= SPACECRAFT_MAX_DECKS && col <= SPACECRAFT_PLAN_SIDE && row <= SPACECRAFT_PLAN_SIDE

// A piece key, or null to clear the slot.
/// Sets or clears (empty key) the piece at deck, col and row. Returns FALSE on a bad cell or key.
/datum/spacecraft_plan/proc/set_piece(deck, col, row, key)
	if (!in_grid(deck, col, row) || (key && !spacecraft_plan_pieces()[key]))
		return FALSE
	if (key)
		cells[spacecraft_plan_key(deck, col, row)] = key
	else
		cells -= spacecraft_plan_key(deck, col, row)
	return TRUE

/// Returns the list of cells holding the piece key.
/datum/spacecraft_plan/proc/piece_cells(key)
	. = list()
	for (var/at in cells)
		if (cells[at] == key)
			. += at

/// Returns the number of modules in the plan.
/datum/spacecraft_plan/proc/module_count()
	return cells.len

// The cells of one deck.
/// Returns the list of occupied cells on the given deck.
/datum/spacecraft_plan/proc/deck_cells(deck)
	. = list()
	for (var/at in cells)
		var/list/W = spacecraft_plan_where(at)
		if (W[1] == deck)
			. += at

// The decks that hold a module, lowest first.
/// Returns the list of deck numbers that hold at least one module.
/datum/spacecraft_plan/proc/used_decks()
	. = list()
	for (var/deck = 1, deck <= SPACECRAFT_MAX_DECKS, deck++)
		if (length(deck_cells(deck)))
			. += deck

// The deck the bridge is on, or 0.
/// Returns the deck holding the single bridge, or 0 when there is not exactly one bridge.
/datum/spacecraft_plan/proc/bridge_deck()
	var/list/at = piece_cells("H")
	if (at.len != 1)
		return 0
	var/list/W = spacecraft_plan_where(at[1])
	return W[1]

// The slots joined to at: beside it on its deck, and through a node shaft
// (a node over or under a node) on the decks either side.
/// Returns the occupied cells next to cell at on the same deck.
/datum/spacecraft_plan/proc/neighbours(at)
	. = list()
	var/list/W = spacecraft_plan_where(at)
	for (var/list/step in list(list(0, -1), list(0, 1), list(1, 0), list(-1, 0)))
		var/key = spacecraft_plan_key(W[1], W[2] + step[1], W[3] + step[2])
		if (cells[key])
			. += key
	if (cells[at] == "N")
		for (var/d in list(-1, 1))
			var/key = spacecraft_plan_key(W[1] + d, W[2], W[3])
			if (cells[key] == "N")
				. += key

// Every module joined to the bridge, nearest first.
/// Returns the cells joined to the bridge, found by walking outward from it.
/datum/spacecraft_plan/proc/joined()
	var/list/start = piece_cells("H")
	if (!start.len)
		return list()
	var/list/found = list(start[1])
	var/i = 1
	while (i <= found.len)
		for (var/key in neighbours(found[i]))
			if (!(key in found))
				found += key
		i++
	return found

// Node modules with no node over or under them: their deck hatch leads to
// open space until a deck is built there.
/// Returns the list of shaft cells that are not open to a deck above or below.
/datum/spacecraft_plan/proc/open_shafts()
	. = list()
	for (var/at in piece_cells("N"))
		var/list/W = spacecraft_plan_where(at)
		if (cells[spacecraft_plan_key(W[1] - 1, W[2], W[3])] != "N" && cells[spacecraft_plan_key(W[1] + 1, W[2], W[3])] != "N")
			. += at

// The way an airlock's outer hatch faces: away from the one module beside
// it, or south when it docks to none or more than one.
/// Returns the outward direction of a single-docked module at cell at, or 0 when it is not.
/datum/spacecraft_plan/proc/outer_dir(at)
	var/list/W = spacecraft_plan_where(at)
	var/list/beside = list()
	for (var/list/step in list(list(0, -1, NORTH), list(0, 1, SOUTH), list(1, 0, EAST), list(-1, 0, WEST)))
		if (cells[spacecraft_plan_key(W[1], W[2] + step[1], W[3] + step[2])])
			beside += step[3]
	return beside.len == 1 ? turn(beside[1], 180) : SOUTH

/// Returns the number of bunks the plan provides, two per quarters and bridge.
/datum/spacecraft_plan/proc/bunks()
	return (piece_cells("Q").len + piece_cells("H").len) * 2

// Module kit type = how many the plan needs; the bridge counts as the
// module the helm stands in, so it needs none.
/// Returns the list of build kits needed for the plan, by type with counts.
/datum/spacecraft_plan/proc/kits()
	. = list()
	for (var/at in cells)
		var/key = cells[at]
		if (key == "H")
			continue
		var/path = spacecraft_plan_pieces()[key]["kit"]
		.[path] = (.[path] || 0) + 1

/// Returns the kit list K (default the plan's kits) as readable text.
/datum/spacecraft_plan/proc/kits_text(list/K = null)
	if (!K)
		K = kits()
	var/list/parts = list()
	for (var/path in K)
		var/obj/item/habitat_kit/kit = path
		parts += "[K[path]] [initial(kit.name)]\s"
	return parts.len ? english_list(parts) : "nothing past the bridge"

// The steel her module kits take at the workbench.
/// Returns the total steel needed for the plan's kits.
/datum/spacecraft_plan/proc/steel()
	. = 0
	var/list/K = kits()
	for (var/path in K)
		. += K[path] * (path == /obj/item/habitat_kit/node ? 70 : (path == /obj/item/habitat_kit/airlock ? 50 : 60))
	// The bridge: a habitat module kit.
	if (piece_cells("H").len)
		. += 60

/// Returns the list of design errors in the plan.
/datum/spacecraft_plan/proc/problems()
	return design_errors("spacecraft_plan", src)

/// Runs the design checks and returns the design report for the plan.
/datum/spacecraft_plan/proc/check_design()
	return design_report("spacecraft_plan", src)

/// Returns the plan described as readable text.
/datum/spacecraft_plan/proc/summary_text()
	var/list/lines = list()
	var/decks = length(used_decks())
	lines += "<b>[name]</b>: a spacecraft of [module_count()] module\s on [decks] deck\s, north to the top of the sheet."
	lines += "Her helm builds her to plan from [kits_text()], with an orbital helm in the bridge module."
	var/datum/design_report/R = check_design()
	lines += R.blocked() ? "<span class='warning'>Not ready to build:</span>" : "As drawn she can be built at her helm."
	lines += R.chat_lines()
	qdel(R)
	lines += figure_lines()
	return jointext(lines, "<br>")

// ---- Design codes ----

/// Encodes the plan as a shareable design code string.
/datum/spacecraft_plan/proc/to_code()
	var/list/slots = list()
	for (var/deck = 1, deck <= SPACECRAFT_MAX_DECKS, deck++)
		for (var/row = 1, row <= SPACECRAFT_PLAN_SIDE, row++)
			for (var/col = 1, col <= SPACECRAFT_PLAN_SIDE, col++)
				var/key = piece(deck, col, row)
				if (key)
					slots += "[deck],[col],[row],[key]"
	return "C13CRAFT/1/[ship_draught_code_name(name)]/[jointext(slots, ";")]"

/// Decodes a design code into a new spacecraft plan. Returns null when the code is invalid.
/proc/spacecraft_plan_from_code(code)
	var/list/F = design_code_fields(code, "CRAFT", DESIGN_CODE_CRAFT_MAX)
	if (!F || F.len != 2)
		return null
	var/datum/spacecraft_plan/D = new
	D.name = spacecraft_plan_clean_name(replacetext(F[1], "_", " "))
	var/list/slots = length(F[2]) ? splittext(F[2], ";") : list()
	if (slots.len > SPACECRAFT_PLAN_MAX_CELLS)
		qdel(D)
		return null
	for (var/slot in slots)
		var/list/T = splittext(slot, ",")
		if (T.len != 4)
			qdel(D)
			return null
		var/deck = text2num(T[1])
		var/col = text2num(T[2])
		var/row = text2num(T[3])
		if (D.piece(deck, col, row) || !T[4] || !D.set_piece(deck, col, row, T[4]))
			qdel(D)
			return null
	return D

/// Returns text cleaned into a safe plan name, with separators removed.
/proc/spacecraft_plan_clean_name(text)
	if (!istext(text))
		return "spacecraft"
	text = replacetext(replacetext(replacetext(text, "/", " "), ";", " "), ",", " ")
	text = trim(sanitize(copytext(text, 1, SPACECRAFT_PLAN_NAME_MAX + 1)))
	return length(text) ? text : "spacecraft"

// ---- Ready-made plans ----

// A plan from decks of rows of piece keys, lowest deck first, north row
// first; "." is an empty slot. Rows are centred on the grid.
/// Builds a spacecraft plan named new_name from lists of deck rows of piece keys.
/proc/spacecraft_plan_from_decks(new_name, list/decks)
	var/datum/spacecraft_plan/D = new
	D.name = new_name
	for (var/deck = 1, deck <= decks.len, deck++)
		var/list/rows = decks[deck]
		var/top = round((SPACECRAFT_PLAN_SIDE - rows.len) / 2)
		for (var/r = 1, r <= rows.len, r++)
			var/text = rows[r]
			var/left = round((SPACECRAFT_PLAN_SIDE - length(text)) / 2)
			for (var/c = 1, c <= length(text), c++)
				var/key = copytext(text, c, c + 1)
				if (key != ".")
					D.set_piece(deck, left + c, top + r, key)
	return D

// Each one can be built as drawn (the probe checks).
/// Returns a list of example spacecraft plans.
/proc/spacecraft_plan_examples()
	. = list()
	// A shuttle: the bridge and an airlock.
	. += spacecraft_plan_from_decks("shuttle", list(list(
		"HA",
	)))
	// A cutter: one deck, bunks, stores and a way out.
	. += spacecraft_plan_from_decks("cutter", list(list(
		".Q.",
		"SHA",
	)))
	// A freighter: a store deck under a living deck, joined by a shaft.
	. += spacecraft_plan_from_decks("freighter", list(
		list(
			"SNS",
			"...",
			"...",
		),
		list(
			"QNG",
			".H.",
			".A.",
		),
	))

// ---- The sheet ----

/// Returns the spacecraft plan stored on the sheet, or null if it holds none.
/obj/item/ship_draught/proc/spacecraft_plan()
	return draught_code ? spacecraft_plan_from_code(draught_code) : null

/// Returns TRUE when the sheet holds a spacecraft plan.
/obj/item/ship_draught/proc/spacecraft_plan_kind()
	return draught_code && design_code_kind(draught_code) == "CRAFT"

/// Stores plan D on the sheet and renames the sheet after it, or clears the sheet when D is null.
/obj/item/ship_draught/proc/take_spacecraft(datum/spacecraft_plan/D)
	draught_code = D ? D.to_code() : ""
	name = D ? "spacecraft plan ([D.name])" : initial(name)

/// Shows H the sheet menu for plan D: draw, export or import.
/obj/item/ship_draught/proc/spacecraft_sheet_menu(mob/living/human/H, datum/spacecraft_plan/D)
	var/choice = draught_pick_action(H, D.summary_text(), list("Draw on the sheet", DRAUGHT_EXPORT_LABEL, DRAUGHT_IMPORT_LABEL))
	if (choice == "Draw on the sheet")
		open_spacecraft_designer(H)
	else if (choice == DRAUGHT_EXPORT_LABEL)
		draught_export(H, D.name)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		draught_import(H)

// ---- Drawing a ship ----

/// Returns the plan piece key matching habitat core C.
/proc/spacecraft_plan_piece_of(obj/structure/habitat_core/C)
	if (istype(C, /obj/structure/habitat_core/airlock))
		return "A"
	if (istype(C, /obj/structure/habitat_core/node))
		return "N"
	switch (C.kind)
		if ("greenhouse")
			return "G"
		if ("workshop", "orbital workshop", "station")
			return "W"
		if ("storage")
			return "S"
	return "Q"

// The plan of the ship the helm steers, or the reason it cannot be drawn.
/// Surveys the ship's modules into a new spacecraft plan. Returns the plan, or a refusal text.
/obj/structure/chart_helm/orbit/proc/survey_plan()
	var/datum/craft/S = helm_craft()
	if (!S)
		return fault
	var/datum/craft_body/turfs/spacecraft/B = S.body
	var/obj/structure/habitat_core/bridge = spacecraft_core_at(get_turf(src), storey_of(src))
	var/s = HABITAT_MODULE_SPACING
	var/list/found = list()
	var/min_c = 0
	var/max_c = 0
	var/min_r = 0
	var/max_r = 0
	var/min_d = 0
	var/max_d = 0
	for (var/obj/structure/habitat_core/C in B.cores)
		var/dx = C.x - bridge.x
		var/dy = C.y - bridge.y
		if (dx % s || dy % s)
			continue
		var/dc = dx / s
		var/dr = -dy / s
		var/dd = B.core_decks[C] || 0
		found += list(list(dd, dc, dr, C == bridge ? "H" : spacecraft_plan_piece_of(C)))
		min_c = min(min_c, dc)
		max_c = max(max_c, dc)
		min_r = min(min_r, dr)
		max_r = max(max_r, dr)
		min_d = min(min_d, dd)
		max_d = max(max_d, dd)
	if (max_c - min_c >= SPACECRAFT_PLAN_SIDE || max_r - min_r >= SPACECRAFT_PLAN_SIDE)
		return "She is [max_c - min_c + 1] by [max_r - min_r + 1] modules; a plan holds [SPACECRAFT_PLAN_SIDE] each way."
	if (max_d - min_d >= SPACECRAFT_MAX_DECKS)
		return "She has [max_d - min_d + 1] decks; a plan holds [SPACECRAFT_MAX_DECKS]."
	var/left = 1 - min_c + round((SPACECRAFT_PLAN_SIDE - (max_c - min_c + 1)) / 2)
	var/top = 1 - min_r + round((SPACECRAFT_PLAN_SIDE - (max_r - min_r + 1)) / 2)
	var/datum/spacecraft_plan/D = new
	D.name = spacecraft_plan_clean_name(S.name)
	for (var/list/F in found)
		D.set_piece(F[1] - min_d + 1, F[2] + left, F[3] + top, F[4])
	return D

// The turf of a plan cell when the bridge is core bridge. Her other decks
// are storeys of the same tiles (spacecraft_plan_storey()).
/// Returns the turf for plan cell at, relative to the bridge core and its cell, following deck levels.
/proc/spacecraft_plan_turf(obj/structure/habitat_core/bridge, list/bridge_at, list/at)
	return locate(bridge.x + (at[2] - bridge_at[2]) * HABITAT_MODULE_SPACING, bridge.y - (at[3] - bridge_at[3]) * HABITAT_MODULE_SPACING, bridge.z)

// The storey of a plan cell when the bridge is core bridge (orbit_decks.dm).
/// Returns the storey plan cell at lies on, relative to the bridge core and its cell.
/proc/spacecraft_plan_storey(obj/structure/habitat_core/bridge, list/bridge_at, list/at)
	return bridge.storey_fitting + at[1] - bridge_at[1]

// TRUE when plan D has a module under (or over) the cell where on the deck
// toward her main deck, so a deck module there will have something to stand on.
/// Returns TRUE when plan D holds a module at the same spot as where on the deck toward the main deck.
/proc/spacecraft_plan_supported(datum/spacecraft_plan/D, list/where, list/bridge_at, bridge_storey = 0)
	var/storey = bridge_storey + where[1] - bridge_at[1]
	if (!storey)
		return TRUE
	var/toward = where[1] + (storey > 0 ? -1 : 1)
	return !!D.piece(toward, where[2], where[3])

// Module kits user can build with: in hand, on her floors and in crates aboard.
/// Returns the habitat kits in user's hands and aboard the ship.
/obj/structure/chart_helm/orbit/proc/kits_aboard(mob/user)
	. = list()
	if (user)
		for (var/obj/item/habitat_kit/K in list(user.l_hand, user.r_hand))
			. += K
	var/datum/craft/S = helm_craft()
	if (!S)
		return
	for (var/turf/T in S.body.cells())
		for (var/obj/item/habitat_kit/K in T) // any storey: a kit may lie on any of her decks
			. |= K
		for (var/obj/structure/closet/C in T) // any storey: a kit may lie on any of her decks
			for (var/obj/item/habitat_kit/K in C)
				. |= K

// Why she cannot be built to plan D now, or null. Fills todo with the cells
// still to build (in build order) and use with the kits they take.
/// Returns the reason the ship cannot be built to plan D now, or null. Fills todo and use with the work and kits needed.
/obj/structure/chart_helm/orbit/proc/plan_build_refusal(datum/spacecraft_plan/D, mob/user, list/todo, list/use)
	if (!D)
		return "There is no spacecraft plan on the sheet."
	if (length(D.problems()))
		return "The plan is not ready to build: read its checks on the sheet."
	var/datum/craft/S = helm_craft()
	if (!S)
		return fault
	if (in_lanes())
		return "Build her while she lies off a station or the arrival beacon."
	if (thrust_left > 0 || autodock_running())
		return "Wait until her thrusters stop."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	var/obj/structure/habitat_core/bridge = spacecraft_core_at(get_turf(src), storey_of(src))
	var/list/bridge_at = spacecraft_plan_where(D.piece_cells("H")[1])
	var/list/pool = kits_aboard(user)
	for (var/at in D.joined())
		var/key = D.cells[at]
		if (key == "H")
			continue
		var/list/where = spacecraft_plan_where(at)
		var/list/P = spacecraft_plan_pieces()[key]
		var/turf/T = spacecraft_plan_turf(bridge, bridge_at, where)
		var/storey = spacecraft_plan_storey(bridge, bridge_at, where)
		var/obj/structure/habitat_core/C = orbit_deck_core_on(T, storey)
		if (C)
			if (spacecraft_plan_piece_of(C) != key)
				return "A [C.kind] module stands where her plan has a [P["name"]] (deck [where[1]], [where[2]],[where[3]])."
			continue
		var/why = storey ? orbit_deck_refusal_at(T, storey, P["kind"], null, spacecraft_plan_supported(D, where, bridge_at, bridge.storey_fitting)) : habitat_module_refusal(T, null)
		if (why)
			return "Her [P["name"]] on deck [where[1]] cannot go where the plan puts it: [lowertext(copytext(why, 1, 2))][copytext(why, 2)]"
		var/obj/item/habitat_kit/kit = null
		for (var/obj/item/habitat_kit/K in pool)
			if (K.type == P["kit"])
				kit = K
				break
		todo += at
		if (kit)
			pool -= kit
			use[at] = kit
	var/list/missing = list()
	for (var/at in todo)
		if (!use[at])
			var/path = spacecraft_plan_pieces()[D.cells[at]]["kit"]
			missing[path] = (missing[path] || 0) + 1
	if (missing.len)
		return "She needs [D.kits_text(missing)] more, in hand, on her floors or in crates aboard."
	if (!todo.len)
		return "She is already built to plan."
	return null

// Builds the planned modules she lacks. Returns null, or why not.
/// Builds the ship out to match plan D using kits for user. Returns a refusal text on failure.
/obj/structure/chart_helm/orbit/proc/build_to_plan(datum/spacecraft_plan/D, mob/user)
	var/list/todo = list()
	var/list/use = list()
	. = plan_build_refusal(D, user, todo, use)
	if (.)
		return
	var/obj/structure/habitat_core/bridge = spacecraft_core_at(get_turf(src), storey_of(src))
	var/list/bridge_at = spacecraft_plan_where(D.piece_cells("H")[1])
	// The main deck first, then outward, so every deck module has what it stands on.
	var/list/order = list()
	for (var/step = 0, step <= SPACECRAFT_MAX_DECKS, step++)
		for (var/at in todo)
			if (abs(spacecraft_plan_storey(bridge, bridge_at, spacecraft_plan_where(at))) == step)
				order += at
	for (var/at in order)
		var/list/P = spacecraft_plan_pieces()[D.cells[at]]
		var/list/where = spacecraft_plan_where(at)
		var/turf/T = spacecraft_plan_turf(bridge, bridge_at, where)
		var/storey = spacecraft_plan_storey(bridge, bridge_at, where)
		var/obj/item/habitat_kit/kit = use[at]
		var/why = storey ? orbit_deck_refusal_at(T, storey, P["kind"], null) : habitat_module_refusal(T, null)
		if (why)
			continue
		var/obj/structure/habitat_core/made = storey ? orbit_deck_unfold(T, storey, P["kind"], P["core"], TRUE, user) : habitat_unfold(T, P["kind"], P["core"], D.outer_dir(at), builder = user)
		if (!made)
			continue
		if (kit)
			if (ismob(kit.loc))
				var/mob/M = kit.loc
				M.drop_from_inventory(kit)
			qdel(kit)
	if (user)
		log_game("Spacecraft: [key_name(user)] built the [ship ? ship.name : "spacecraft"] to plan ([todo.len] modules) at [x],[y],[z].")
	helm_craft()
	return null

/// Handles a sheet or paper W used on the helm by H, such as drawing the ship's plan on blank paper. Returns TRUE when handled.
/obj/structure/chart_helm/orbit/proc/plan_sheet_used(obj/item/W, mob/living/human/H)
	// Blank paper: draw the plan of the ship she is.
	if (recipe_blank_paper(W))
		var/survey = survey_plan()
		if (istext(survey))
			to_chat(H, SPAN_WARNING(survey))
			return TRUE
		var/datum/spacecraft_plan/D = survey
		if (!do_after(H, 50, src) || !recipe_blank_paper(W) || W.loc != H)
			qdel(D)
			return TRUE
		var/obj/item/ship_draught/sheet = new(get_turf(H))
		sheet.take_spacecraft(D)
		H.drop_from_inventory(W)
		qdel(W)
		H.put_in_hands(sheet)
		to_chat(H, SPAN_NOTICE("You draw the plan of the [D.name] on the sheet: [D.module_count()] module\s on [length(D.used_decks())] deck\s, north to the top."))
		qdel(D)
		return TRUE
	var/obj/item/ship_draught/sheet = W
	if (!istype(sheet) || !sheet.spacecraft_plan_kind())
		return FALSE
	var/datum/spacecraft_plan/D = sheet.spacecraft_plan()
	var/list/todo = list()
	var/list/use = list()
	var/why = plan_build_refusal(D, H, todo, use)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		qdel(D)
		return TRUE
	if (WWinput(H, "Build the [D.name] to plan? [todo.len] module\s unfold around her from the kits aboard.", name, "Cancel", list("Build her to plan", "Cancel")) != "Build her to plan")
		qdel(D)
		return TRUE
	to_chat(H, SPAN_NOTICE("You start bolting her new modules in place to the plan..."))
	if (!do_after(H, SPACECRAFT_BUILD_DELAY, src) || QDELETED(sheet) || sheet.loc != H)
		qdel(D)
		return TRUE
	why = build_to_plan(D, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
	else
		H.visible_message(SPAN_NOTICE("[H] builds the [ship ? ship.name : "spacecraft"] to the plan on \the [sheet]."))
	qdel(D)
	return TRUE

#undef SPACECRAFT_PLAN_NAME_MAX
#undef SPACECRAFT_BUILD_DELAY
