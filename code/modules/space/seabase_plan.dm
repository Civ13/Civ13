// ============================================================
// Underwater base plans (underwater bases step 3)
// ------------------------------------------------------------
// A ship's draught can carry an underwater base: her habitat modules on a
// grid of STATION_PLAN_SIDE slots each way, north to the top of the sheet,
// like a station plan (space/station_plan.dm). Side by side modules dock
// through a watertight hatch. There is no keel: instead the plan names the
// hull rating, the deepest sea zone the base is built for (habitat_water.dm),
// and every module is built to it. A deeper rating costs more steel.
//
// A base needs one command module (life support, the bilge pump and the
// supply crate) and a way in for divers: a moon pool or an airlock whose
// outer hatch faces the sea.
//
// A plan travels as a design code (design_codes.dm):
//   C13SEABASE/1/<name>/<rating>/<col,row,piece>;...
// The checks are design checks of kind "seabase_plan".
// ============================================================

#define SEABASE_PLAN_NAME_MAX 40
#define SEABASE_PLAN_BASE_STEEL 160
#define SEABASE_PLAN_EXTRA_STEEL 60
// Steel for each module per zone of hull rating past the shelf.
#define SEABASE_PLAN_DEPTH_STEEL 20
// A plan of up to this many modules costs the base steel.
#define SEABASE_PLAN_ALLOWANCE 4

// The modules a plan can hold. kit: the module kit whose recipe gates it.
/// Returns the static table of seabase piece types.
/proc/seabase_plan_pieces()
	var/static/list/table
	if (!table)
		table = list(
		"C" = list("name" = "command module", "kind" = "station", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/workshop),
		"Q" = list("name" = "quarters module", "kind" = "quarters", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit),
		"G" = list("name" = "greenhouse module", "kind" = "greenhouse", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/greenhouse),
		"W" = list("name" = "workshop module", "kind" = "workshop", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/workshop),
		"S" = list("name" = "storage module", "kind" = "storage", "core" = /obj/structure/habitat_core, "kit" = /obj/item/habitat_kit/storage),
		"M" = list("name" = "moon pool", "kind" = "moon pool", "core" = /obj/structure/habitat_core/moon_pool, "kit" = /obj/item/habitat_kit/moon_pool),
		"A" = list("name" = "airlock", "kind" = "airlock", "core" = /obj/structure/habitat_core/airlock, "kit" = /obj/item/habitat_kit/airlock),
		)
	return table

/datum/seabase_plan
	var/name = "underwater base"
	var/hull_rating = SEA_ZONE_SHELF
	// "col,row" = piece key. Column 1 is west, row 1 north.
	var/list/cells = list()

/// Returns the piece key at col and row of the plan, or null.
/datum/seabase_plan/proc/piece(col, row)
	return cells["[col],[row]"]

/// Returns TRUE when col and row are whole numbers inside the plan grid.
/datum/seabase_plan/proc/in_grid(col, row)
	return isnum(col) && isnum(row) && col == round(col) && row == round(row) && col >= 1 && row >= 1 && col <= STATION_PLAN_SIDE && row <= STATION_PLAN_SIDE

/// Sets or clears (empty key) the piece at col and row. Returns FALSE on a bad cell or key.
/datum/seabase_plan/proc/set_piece(col, row, key)
	if (!in_grid(col, row) || (key && !seabase_plan_pieces()[key]))
		return FALSE
	if (key)
		cells["[col],[row]"] = key
	else
		cells -= "[col],[row]"
	return TRUE

/// Sets the hull depth rating to zone. Returns FALSE when zone is not a valid sea zone.
/datum/seabase_plan/proc/set_rating(zone)
	if (!isnum(zone) || zone != round(zone) || zone < SEA_ZONE_SHELF || zone > SEA_ZONE_ABYSS)
		return FALSE
	hull_rating = zone
	return TRUE

/// Returns the list of cells holding the piece key.
/datum/seabase_plan/proc/piece_cells(key)
	. = list()
	for (var/at in cells)
		if (cells[at] == key)
			. += at

/// Returns the number of modules in the plan.
/datum/seabase_plan/proc/module_count()
	return cells.len

/// Returns the occupied cells next to cell at.
/datum/seabase_plan/proc/neighbours(at)
	. = list()
	var/list/xy = splittext(at, ",")
	var/col = text2num(xy[1])
	var/row = text2num(xy[2])
	for (var/list/step in list(list(0, -1), list(0, 1), list(1, 0), list(-1, 0)))
		var/key = "[col + step[1]],[row + step[2]]"
		if (cells[key])
			. += key

// How many hatches each module joined to the command module is from it.
/// Returns the cells reached walking out from the command piece, with hop counts.
/datum/seabase_plan/proc/hops()
	. = list()
	var/list/start = piece_cells("C")
	if (!start.len)
		return
	.[start[1]] = 0
	var/list/queue = list(start[1])
	var/i = 1
	while (i <= queue.len)
		var/at = queue[i]
		for (var/key in neighbours(at))
			if (isnull(.[key]))
				.[key] = .[at] + 1
				queue += key
		i++

// The way an airlock's outer hatch faces (away from the one module it docks
// to), or 0 when it docks to none or more than one.
/// Returns the outward direction of a single-docked module at cell at, or 0 when it is not.
/datum/seabase_plan/proc/outer_dir(at)
	var/list/docked = neighbours(at)
	if (docked.len != 1)
		return 0
	var/list/a = splittext(at, ",")
	var/list/b = splittext(docked[1], ",")
	var/dc = text2num(a[1]) - text2num(b[1])
	var/dr = text2num(a[2]) - text2num(b[2])
	if (dc > 0)
		return EAST
	if (dc < 0)
		return WEST
	return dr > 0 ? SOUTH : NORTH

/// Returns the material cost list of the plan, scaled by module count and hull rating.
/datum/seabase_plan/proc/costs()
	var/steel = SEABASE_PLAN_BASE_STEEL + max(0, module_count() - SEABASE_PLAN_ALLOWANCE) * SEABASE_PLAN_EXTRA_STEEL
	steel += module_count() * (hull_rating - SEA_ZONE_SHELF) * SEABASE_PLAN_DEPTH_STEEL
	return list("steel" = steel, "glass" = 20, "copper" = 30, "electronics" = 40)

/// Returns the plan cost as readable text.
/datum/seabase_plan/proc/costs_text()
	var/list/C = costs()
	var/list/parts = list()
	for (var/material in C)
		parts += "[C[material]] [material]"
	return english_list(parts)

// The research nodes it needs: its kits' recipes and the life support.
/// Returns the list of service nodes the plan provides.
/datum/seabase_plan/proc/nodes()
	. = list("life_support")
	for (var/at in cells)
		var/list/P = seabase_plan_pieces()[cells[at]]
		var/node_id = P ? get_recipe_node_req("[P["kit"]]") : null
		if (node_id)
			. |= node_id

/// Returns the list of design errors in the plan.
/datum/seabase_plan/proc/problems()
	return design_errors("seabase_plan", src)

/// Runs the design checks and returns the design report for the plan.
/datum/seabase_plan/proc/check_design()
	return design_report("seabase_plan", src)

/// Returns the plan described as readable text.
/datum/seabase_plan/proc/summary_text()
	var/list/lines = list()
	lines += "<b>[name]</b>: an underwater base of [module_count()] module\s, north to the top of the sheet, her hull built for [sea_zone_name(hull_rating)]."
	lines += "It costs [costs_text()] to build."
	var/datum/design_report/R = check_design()
	lines += R.blocked() ? "<span class='warning'>Not ready to build:</span>" : "As drawn she can be built on the seabed."
	lines += R.chat_lines()
	qdel(R)
	return jointext(lines, "<br>")

// ---- Design codes ----

/// Encodes the plan as a shareable design code string.
/datum/seabase_plan/proc/to_code()
	var/list/slots = list()
	for (var/row = 1, row <= STATION_PLAN_SIDE, row++)
		for (var/col = 1, col <= STATION_PLAN_SIDE, col++)
			var/key = piece(col, row)
			if (key)
				slots += "[col],[row],[key]"
	return "C13SEABASE/1/[ship_draught_code_name(name)]/[hull_rating]/[jointext(slots, ";")]"

/// Decodes a design code into a new seabase plan. Returns null when the code is invalid.
/proc/seabase_plan_from_code(code)
	var/list/F = design_code_fields(code, "SEABASE", DESIGN_CODE_SEABASE_MAX)
	if (!F || F.len != 3)
		return null
	var/datum/seabase_plan/D = new
	D.name = seabase_plan_clean_name(replacetext(F[1], "_", " "))
	if (!D.set_rating(text2num(F[2])))
		qdel(D)
		return null
	var/list/slots = length(F[3]) ? splittext(F[3], ";") : list()
	if (slots.len > STATION_PLAN_MAX_MODULES)
		qdel(D)
		return null
	for (var/slot in slots)
		var/list/T = splittext(slot, ",")
		if (T.len != 3)
			qdel(D)
			return null
		var/col = text2num(T[1])
		var/row = text2num(T[2])
		if (D.piece(col, row) || !T[3] || !D.set_piece(col, row, T[3]))
			qdel(D)
			return null
	return D

/// Returns text cleaned into a safe plan name, with separators removed.
/proc/seabase_plan_clean_name(text)
	if (!istext(text))
		return "underwater base"
	text = replacetext(replacetext(replacetext(text, "/", " "), ";", " "), ",", " ")
	text = trim(sanitize(copytext(text, 1, SEABASE_PLAN_NAME_MAX + 1)))
	return length(text) ? text : "underwater base"

// ---- Ready-made plans ----

// A plan from rows of piece keys, north row first; "." is an empty slot.
/// Builds a seabase plan named new_name with the given rating from rows of piece keys.
/proc/seabase_plan_from_rows(new_name, rating, list/rows)
	var/datum/seabase_plan/D = new
	D.name = new_name
	D.set_rating(rating)
	var/top = round((STATION_PLAN_SIDE - rows.len) / 2)
	for (var/r = 1, r <= rows.len, r++)
		var/text = rows[r]
		var/left = round((STATION_PLAN_SIDE - length(text)) / 2)
		for (var/c = 1, c <= length(text), c++)
			var/key = copytext(text, c, c + 1)
			if (key != ".")
				D.set_piece(left + c, top + r, key)
	return D

// Each one can be built as drawn (the probe checks).
/// Returns a list of example seabase plans.
/proc/seabase_plan_examples()
	. = list()
	// A shelf habitat: command, quarters and a moon pool.
	. += seabase_plan_from_rows("shelf habitat", SEA_ZONE_SHELF, list(
		"QCM",
	))
	// A working base in open water, with a lock-out and a workshop.
	. += seabase_plan_from_rows("open water station", SEA_ZONE_OPEN, list(
		".Q.",
		"WCM",
		".S.",
		".A.",
	))
	// A deep research base.
	. += seabase_plan_from_rows("deep research base", SEA_ZONE_DEEP, list(
		"QQG",
		"WCS",
		".M.",
		".A.",
	))

// ---- The sheet ----

/// Returns the seabase plan drawn on this sheet, or null.
/obj/item/ship_draught/proc/seabase_plan()
	return draught_code ? seabase_plan_from_code(draught_code) : null

/// Returns TRUE when this sheet holds a seabase drawing.
/obj/item/ship_draught/proc/seabase_plan_kind()
	return draught_code && design_code_kind(draught_code) == "SEABASE"

/// Stores the seabase plan D on this sheet and renames it, or clears it when D is null.
/obj/item/ship_draught/proc/take_seabase(datum/seabase_plan/D)
	draught_code = D ? D.to_code() : ""
	name = D ? "base plan ([D.name])" : initial(name)

/// Shows H the sheet's menu to draw on it, export it or import a plan.
/obj/item/ship_draught/proc/seabase_sheet_menu(mob/living/human/H, datum/seabase_plan/D)
	var/choice = WWinput(H, D.summary_text(), name, "Cancel", list("Draw on the sheet", DRAUGHT_EXPORT_LABEL, DRAUGHT_IMPORT_LABEL, "Cancel"))
	if (choice == "Draw on the sheet")
		open_seabase_designer(H)
	else if (choice == DRAUGHT_EXPORT_LABEL)
		draught_export(H, D.name)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		draught_import(H)

// open_seabase_designer(), the window the plan is drawn in, is in
// seabase_designer.dm.

#undef SEABASE_PLAN_NAME_MAX
#undef SEABASE_PLAN_BASE_STEEL
#undef SEABASE_PLAN_EXTRA_STEEL
#undef SEABASE_PLAN_DEPTH_STEEL
#undef SEABASE_PLAN_ALLOWANCE
