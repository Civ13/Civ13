// ============================================================
// Unified TGUI DesignPlanner backend (tgui/src/interfaces/DesignPlanner.tsx)
// ------------------------------------------------------------
// Serves structured JSON catalogs, state snapshots, figures, checks, part help,
// presets and typed ui_act() actions for all 14 ship_draught kinds plus
// /obj/item/blueprint/gun (C13GUN/1), modular furniture projects and modular
// computer slot previews.
//
// Zero eager global lists: open sessions live in lazy /proc/design_planner_sessions(),
// registered in designer_sessions.dm so Logout() and Destroy() clean them up.
// Classic HTML windows remain as fallback when a client has no modern UI or a
// legacy probe calls *_designer_html() / *_designer_page() directly.
// ============================================================

#define DESIGN_PLANNER_UI_KEY "design_planner"
#define DESIGN_PLANNER_TEMPLATE "design_planner.tmpl"
#define DESIGN_PLANNER_MAX_PAYLOAD 65536
#define DESIGN_PLANNER_PREVIEW_GAP 3
#define MECH_GRAPH_PAD_X 14
#define MECH_GRAPH_PAD_Y 12
#define MECH_GRAPH_STEP_X 52
#define MECH_GRAPH_STEP_Y 46

/// Returns the lazy static registry mapping drawing mob -> /datum/design_planner_session.
/proc/design_planner_sessions()
	var/static/list/open
	if (!open)
		open = list()
	return open

/// Returns TRUE when user can open the unified TGUI DesignPlanner window.
/proc/design_planner_tgui_enabled(mob/user)
	if (!nano_viewer_present(user) || !user.client)
		return FALSE
	return !user.client.modern_ui_failed

/obj/item/ship_draught
	var/tmp/force_classic_designer = FALSE

/// Returns non-sheet planner kinds supported by the unified DesignPlanner TGUI.
/proc/design_planner_extra_kinds()
	var/static/list/extra
	if (!extra)
		extra = list(
			"GUN" = list("name" = "gun blueprint", "title" = "Gun blueprint", "max" = 240, "read" = /proc/gun_design_from_code, "take" = null, "open" = "open_design_planner", "window" = "design_planner"),
			"FURNITURE" = list("name" = "modular furniture", "title" = "Furniture project", "max" = 240, "read" = null, "take" = null, "open" = null, "window" = "design_planner"),
			"COMPUTER" = list("name" = "modular computer", "title" = "Modular computer", "max" = 240, "read" = null, "take" = null, "open" = null, "window" = "design_planner"),
		)
	return extra

/// Looks up a planner kind row across both ship_draught kinds and DesignPlanner slot domains.
/proc/design_planner_kind_row(kind)
	kind = uppertext("[kind]")
	return draught_kinds[kind] || design_planner_extra_kinds()[kind]

/// Returns the DesignPlanner viewport plugin id for a planner kind.
/proc/design_planner_viewport_for_kind(kind)
	switch (uppertext("[kind]"))
		if ("TRAIN")
			return "consist"
		if ("ROCKET")
			return "stack"
		if ("MECH", "BUS")
			return "graph"
		if ("WATER", "HARBOR")
			return "route"
		if ("GUN", "FURNITURE", "COMPUTER", "MACHINE")
			return "slots"
	return "grid"

/// Returns the default layer toggle ids relevant to a planner kind.
/proc/design_planner_layers_for_kind(kind)
	switch (uppertext("[kind]"))
		if ("SHIP", "SUB", "CAR", "AIR", "HOUSE")
			return list("structure", "edges", "roof", "slots", "buses", "load")
		if ("TRAIN")
			return list("structure", "edges", "roof", "slots", "load")
		if ("STATION", "CRAFT", "SEABASE")
			return list("structure", "edges", "slots", "buses", "load")
		if ("RAIL")
			return list("structure", "load")
		if ("ROCKET")
			return list("structure", "slots", "load")
		if ("MECH", "BUS")
			return list("structure", "buses", "load")
		if ("WATER", "HARBOR")
			return list("structure", "buses", "load")
		if ("GUN", "FURNITURE", "COMPUTER", "MACHINE")
			return list("slots", "buses", "load")
	return list("structure", "slots", "load")

/// Returns the mark definitions serialized for PalettePanel badges.
/proc/design_planner_marks_json()
	var/list/out = list()
	var/list/rows = design_marks_data()
	var/order = 0
	for (var/list/M in rows)
		order++
		out += list(list(
			"id" = M[1],
			"name" = M[2],
			"order" = order,
		))
	return out

/// Returns a structured PalettePart entry normalized for DesignPlanner.
/proc/design_planner_part_entry(key, name, category = "Parts", layer = "structure", glyph = "", list/help_book = null, list/extra = null)
	var/list/entry = list(
		"key" = "[key]",
		"name" = "[name]",
		"category" = category,
		"layer" = layer,
	)
	if (length(glyph))
		entry["glyph"] = glyph
	if (islist(help_book) && islist(help_book[key]))
		entry["help"] = help_book[key]
	if (islist(extra))
		for (var/ek in extra)
			if (!isnull(extra[ek]))
				entry[ek] = extra[ek]
	return entry

/// Returns the design mark id list for a table row's "solid" / "marks" fields.
/proc/design_planner_row_marks(list/row)
	var/list/marks = list()
	if (!islist(row))
		return marks
	if (row["solid"])
		marks += "blocks"
	if (islist(row["marks"]))
		marks |= row["marks"]
	return marks

/// Returns the part book lookup table for a planner kind, or an empty list.
/proc/design_planner_help_for(kind)
	switch (uppertext("[kind]"))
		if ("SHIP")
			return design_part_help_for("ship")
		if ("SUB")
			return design_part_help_for("sub")
		if ("CAR")
			return design_part_help_for("vehicle_sheet")
		if ("AIR")
			return design_part_help_for("air_sheet")
		if ("TRAIN")
			return design_part_help_for("train_sheet")
		if ("HOUSE")
			return design_part_help_for("house_plan")
		if ("HARBOR")
			return design_part_help_for("harbor")
		if ("WATER")
			return design_part_help_for("waterworks")
		if ("ROCKET")
			return design_part_help_for("rocket_plan")
		if ("STATION")
			return design_part_help_for("station_plan")
		if ("CRAFT")
			return design_part_help_for("spacecraft_plan")
		if ("SEABASE")
			return design_part_help_for("seabase_plan")
	return list()

/// Returns a contraption tile's scaled X coordinate inside NodeGraphViewport's 460x340 SVG space.
/proc/design_planner_mech_x(gx)
	return MECH_GRAPH_PAD_X + (gx - 1) * MECH_GRAPH_STEP_X

/// Returns a contraption tile's scaled Y coordinate inside NodeGraphViewport's 460x340 SVG space.
/proc/design_planner_mech_y(gy)
	return MECH_GRAPH_PAD_Y + (gy - 1) * MECH_GRAPH_STEP_Y

/// Converts a NodeGraphViewport pixel position back into a contraption tile key "x,y".
/proc/design_planner_mech_cell(node_id, px, py)
	if (istext(node_id) && contraption_plan_cell_valid(node_id))
		return node_id
	var/gx = clamp(round((text2num(px) - MECH_GRAPH_PAD_X) / MECH_GRAPH_STEP_X) + 1, 1, CONTRAPTION_PLAN_SIDE)
	var/gy = clamp(round((text2num(py) - MECH_GRAPH_PAD_Y) / MECH_GRAPH_STEP_Y) + 1, 1, CONTRAPTION_PLAN_SIDE)
	return "[gx],[gy]"

/// Cleans a raw plan name using the domain's own cleaner, or falls back to the trimmed text.
/proc/design_planner_clean_plan_name(kind, raw_name)
	if (!istext(raw_name))
		return null
	switch (uppertext("[kind]"))
		if ("SHIP")
			return ship_draught_clean_name(raw_name)
		if ("SUB")
			return sub_draught_clean_name(raw_name)
		if ("CAR")
			return vehicle_draught_clean_name(raw_name)
		if ("AIR")
			return air_draught_clean_name(raw_name)
		if ("TRAIN")
			return train_draught_clean_name(raw_name)
		if ("RAIL")
			return rail_plan_clean_name(raw_name)
		if ("HOUSE")
			return house_plan_clean_name(raw_name)
		if ("WATER")
			return waterworks_name(raw_name)
		if ("ROCKET")
			return rocket_plan_clean_name(raw_name)
		if ("STATION")
			return station_plan_clean_name(raw_name)
		if ("CRAFT")
			return spacecraft_plan_clean_name(raw_name)
		if ("SEABASE")
			return seabase_plan_clean_name(raw_name)
		if ("MECH")
			var/cleaned = ""
			for (var/i = 1, i <= min(length(raw_name), 32), i++)
				var/c = copytext(raw_name, i, i + 1)
				if (findtextEx("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 _", c))
					cleaned += c
			cleaned = trim(cleaned)
			return length(cleaned) ? cleaned : "Contraption"
	return copytext(trim(raw_name), 1, 41)

/// Returns the single piece/fitting key painted on a GridCanvasViewport cell.
/proc/design_planner_cell_piece(list/c)
	if (!islist(c))
		return null
	if (c["piece"])
		return c["piece"]
	if (c["furniture"])
		return c["furniture"]
	if (islist(c["slots"]) && length(c["slots"]))
		return c["slots"][length(c["slots"])]
	return null

/// Decodes a DesignPlannerState JSON string or passes through a list; returns null on bad input.
/proc/design_planner_unpack_state(raw_state)
	if (islist(raw_state))
		return raw_state
	if (!istext(raw_state) || !length(raw_state) || length(raw_state) > DESIGN_PLANNER_MAX_PAYLOAD)
		return null
	var/list/decoded
	try
		decoded = json_decode(raw_state)
	catch
		return null
	return islist(decoded) ? decoded : null

/// Builds and validates a plan datum from structured DesignPlannerState JSON.
/// Falls back to base_plan settings for non-grid fields not carried in state.
/proc/design_planner_plan_from_state(kind, list/state, datum/base_plan = null, name_override = null)
	kind = uppertext("[kind]")
	var/list/K = draught_kinds[kind]
	if (!K || !islist(state))
		return null
	var/raw_name = istext(name_override) && length(name_override) ? name_override : (istext(state["name"]) ? state["name"] : null)
	var/list/grid = islist(state["grid"]) ? state["grid"] : null
	var/list/route = islist(state["route"]) ? state["route"] : null
	var/datum/D = null
	switch (kind)
		if ("SHIP")
			var/datum/ship_draught/S = new
			if (istype(base_plan, /datum/ship_draught))
				S.name = base_plan:name
			var/list/main_cells = null
			if (grid && islist(grid["decks"]) && islist(grid["decks"]["0"]))
				main_cells = grid["decks"]["0"]
			else if (grid && islist(grid["cells"]))
				main_cells = grid["cells"]
			else
				main_cells = list()
			for (var/at in main_cells)
				var/list/xy = splittext(at, ",")
				if (xy.len != 2)
					continue
				var/x = round(text2num(xy[1]) || 0)
				var/y = round(text2num(xy[2]) || 0)
				var/list/c = islist(main_cells[at]) ? main_cells[at] : null
				if (!c || !c["base"])
					continue
				var/ship_piece = design_planner_cell_piece(c)
				if (S.set_floor(x, y, c["base"]) && ship_piece)
					var/pdir = isnum(c["dir"]) && (c["dir"] in cardinal) ? c["dir"] : NORTH
					S.set_piece(x, y, ship_piece, pdir)
				if (c["roof"])
					S.set_deck(1, x, y, TRUE)
			if (grid && islist(grid["decks"]))
				// Apply decks outward from main deck (abs(lvl) ascending) so each deck finds its support.
				var/list/deck_levels = list()
				for (var/dkey in grid["decks"])
					var/lvl = round(text2num(dkey) || 0)
					if (!lvl)
						continue
					var/ins = 1
					while (ins <= deck_levels.len && abs(deck_levels[ins]) < abs(lvl))
						ins++
					deck_levels.Insert(ins, lvl)
				for (var/lvl in deck_levels)
					var/list/dcells = grid["decks"]["[lvl]"]
					if (!islist(dcells))
						continue
					for (var/at in dcells)
						var/list/xy = splittext(at, ",")
						var/list/c = islist(dcells[at]) ? dcells[at] : null
						if (xy.len != 2 || !c || (!c["base"] && !c["piece"]))
							continue
						var/x = round(text2num(xy[1]) || 0)
						var/y = round(text2num(xy[2]) || 0)
						S.set_deck(lvl, x, y, TRUE)
						var/dpiece = design_planner_cell_piece(c)
						if (dpiece)
							var/pdir = isnum(c["dir"]) && (c["dir"] in cardinal) ? c["dir"] : NORTH
							S.set_deck_piece(lvl, x, y, dpiece, pdir)
			D = S
		if ("SUB")
			var/sub_len = 5
			if (istype(base_plan, /datum/sub_draught))
				sub_len = base_plan:length
			if (grid && isnum(grid["height"]))
				sub_len = clamp(round(grid["height"]), 4, SUB_DRAUGHT_MAX_LENGTH)
			var/datum/sub_draught/S = new(sub_len)
			if (istype(base_plan, /datum/sub_draught))
				S.name = base_plan:name
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				if (xy.len != 2 || !c)
					continue
				var/col = round(text2num(xy[1]) || 0)
				var/row = round(text2num(xy[2]) || 0)
				if (c["base"])
					S.set_frame(col, row, c["base"])
				var/sub_fit = design_planner_cell_piece(c)
				if (sub_fit)
					S.set_fitting(col, row, sub_fit)
				if (islist(c["edges"]) && c["edges"]["N"])
					S.set_wall(col, row, c["edges"]["N"])
			D = S
		if ("CAR")
			var/datum/vehicle_draught/V = new
			if (istype(base_plan, /datum/vehicle_draught))
				var/datum/vehicle_draught/B = base_plan
				V.name = B.name
				V.set_axis(B.axis)
				V.set_size(B.width, B.length)
				V.set_engine(B.engine, B.cc)
			if (grid && isnum(grid["width"]) && isnum(grid["height"]))
				V.set_size(round(grid["width"]), round(grid["height"]))
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				if (xy.len != 2 || !c)
					continue
				var/col = round(text2num(xy[1]) || 0)
				var/row = round(text2num(xy[2]) || 0)
				if (c["base"])
					V.set_frame(col, row, c["base"])
				var/list/car_keys = list()
				if (islist(c["slots"]))
					for (var/sk in c["slots"])
						if (istext(sk) && length(sk) && !(sk in car_keys))
							car_keys += sk
				if (istext(c["furniture"]) && length(c["furniture"]) && !(c["furniture"] in car_keys))
					car_keys += c["furniture"]
				if (istext(c["piece"]) && length(c["piece"]) && !(c["piece"] in car_keys))
					car_keys += c["piece"]
				for (var/pk in car_keys)
					if (pk in vehicle_draught_movers)
						V.set_mover(col, row, pk)
					else
						V.set_part(col, row, pk)
			D = V
		if ("AIR")
			var/datum/air_draught/A = new
			if (istype(base_plan, /datum/air_draught))
				var/datum/air_draught/B = base_plan
				A.name = B.name
				A.set_size(B.width, B.length)
				A.set_engine(B.engine, B.cc)
				A.set_crew(B.crew)
			if (grid && isnum(grid["width"]) && isnum(grid["height"]))
				A.set_size(round(grid["width"]), round(grid["height"]))
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				if (xy.len != 2 || !c)
					continue
				var/col = round(text2num(xy[1]) || 0)
				var/row = round(text2num(xy[2]) || 0)
				if (c["base"])
					A.set_deck(col, row, c["base"])
				if (c["roof"])
					A.set_gas_cell(col, row, c["roof"])
				var/air_part = design_planner_cell_piece(c)
				if (air_part)
					A.set_part(col, row, air_part)
			D = A
		if ("TRAIN")
			var/datum/train_draught/T = new
			if (istype(base_plan, /datum/train_draught))
				T.name = base_plan:name
			var/list/consist = islist(state["consist"]) ? state["consist"] : null
			var/list/cars = consist && islist(consist["cars"]) ? consist["cars"] : list()
			for (var/list/car in cars)
				if (!islist(car))
					continue
				var/k = car["kind"]
				if (istext(k) && (train_draught_stock()[k] || islist(train_custom_car(k))))
					T.add_car(k)
			D = T
		if ("RAIL")
			var/datum/rail_plan/R = new
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				var/rk = c ? (c["piece"] || c["base"]) : null
				if (xy.len != 2 || !rk)
					continue
				var/x = round(text2num(xy[1]) || 0)
				var/y = round(text2num(xy[2]) || 0)
				if (R.set_track(x, y, TRUE))
					if (rk == "curve_4")
						R.set_curve(x, y, 4)
					else if (rk == "curve_8")
						R.set_curve(x, y, 8)
			D = R
		if ("HARBOR")
			var/datum/harbor_plan/H = new
			if (istype(base_plan, /datum/harbor_plan))
				var/datum/harbor_plan/B = base_plan
				H.site = B.site
				H.heading = B.heading
			if (route)
				if (route["mode"] in harbor_parts())
					H.use_part(route["mode"])
				if (route["hull"] in list("schooner", "freighter"))
					H.use_hull(route["hull"])
				if (isnum(route["length"]) && isnum(route["width"]))
					H.length = round(route["length"])
					H.width = round(route["width"])
				if (isnum(route["heading"]) && (route["heading"] in cardinal))
					H.heading = route["heading"]
			D = H
		if ("HOUSE")
			var/datum/house_plan/H = new
			var/list/lofts = islist(state["lofts"]) ? state["lofts"] : list()
			for (var/ls in lofts)
				var/snum = round(text2num(ls) || 0)
				if (snum > 1 && snum <= HOUSE_PLAN_STOREYS)
					H.set_loft(snum, TRUE)
			var/list/decks = grid && islist(grid["decks"]) ? grid["decks"] : null
			if (!decks && grid && islist(grid["cells"]))
				var/ad = isnum(state["active_deck"]) ? round(state["active_deck"]) : 1
				decks = list("[ad]" = grid["cells"])
			if (decks)
				for (var/dkey in decks)
					var/snum = round(text2num(dkey) || 0)
					var/list/dcells = decks[dkey]
					if (!islist(dcells))
						continue
					for (var/at in dcells)
						var/list/xy = splittext(at, ",")
						var/list/c = islist(dcells[at]) ? dcells[at] : null
						if (xy.len != 2 || !c)
							continue
						var/x = round(text2num(xy[1]) || 0)
						var/y = round(text2num(xy[2]) || 0)
						var/fl = istext(c["base"]) && length(c["base"]) ? replacetext(c["base"], "floor_", "") : null
						var/pc = istext(c["piece"]) && length(c["piece"]) ? c["piece"] : null
						var/rf = istext(c["roof"]) && length(c["roof"]) ? replacetext(c["roof"], "roof_", "") : null
						var/fu = istext(c["furniture"]) && length(c["furniture"]) ? replacetext(c["furniture"], "furn_", "") : null
						H.set_cell(snum, x, y, fl, pc, rf, fu)
			D = H
		if ("MECH")
			var/datum/contraption_plan/M = new
			var/list/graph = islist(state["graph"]) ? state["graph"] : null
			var/list/nodes = graph && islist(graph["nodes"]) ? graph["nodes"] : list()
			var/list/edges = graph && islist(graph["edges"]) ? graph["edges"] : list()
			var/list/id_to_cell = list()
			for (var/list/node in nodes)
				if (!islist(node) || !istext(node["key"]))
					continue
				var/cell = design_planner_mech_cell(node["id"], node["x"], node["y"])
				if (M.cells[cell])
					var/found = null
					for (var/gy = 1, gy <= CONTRAPTION_PLAN_SIDE && !found, gy++)
						for (var/gx = 1, gx <= CONTRAPTION_PLAN_SIDE, gx++)
							var/cand = "[gx],[gy]"
							if (!M.cells[cand])
								found = cand
								break
					cell = found
				if (cell && M.place(cell, node["key"]))
					id_to_cell["[node["id"]]"] = cell
			for (var/list/edge in edges)
				if (!islist(edge))
					continue
				var/src_cell = id_to_cell["[edge["from"]]"]
				var/dst_cell = id_to_cell["[edge["to"]]"]
				if (src_cell && dst_cell)
					M.tie(src_cell, dst_cell)
			D = M
		if ("WATER")
			var/datum/waterworks_plan/W = new
			if (route)
				W.mode = (route["mode"] in list("A", "S")) ? route["mode"] : "A"
				var/list/steps = islist(route["steps"]) ? route["steps"] : list()
				var/list/wparts = waterworks_parts()
				for (var/list/step in steps)
					if (!islist(step))
						continue
					var/x = round(text2num(step["x"]) || 0)
					var/y = round(text2num(step["y"]) || 0)
					var/part = step["part"]
					var/list/P = istext(part) ? wparts[part] : null
					if (x >= 1 && y >= 1 && x <= 7 && y <= 7 && P && P["mode"] == W.mode)
						W.route += list(list(x, y, part))
			D = W
		if ("ROCKET")
			var/datum/rocket_plan/R = new
			var/list/stack = islist(state["stack"]) ? state["stack"] : null
			if (stack)
				if (stack["frame"] in rocket_plan_frames())
					R.frame = stack["frame"]
				if (isnum(stack["boosters"]))
					R.boosters = clamp(round(stack["boosters"]), 0, 6)
				if (islist(stack["pieces"]))
					R.stack = list()
					var/list/rpieces = rocket_plan_pieces()
					for (var/pk in stack["pieces"])
						if (istext(pk) && rpieces[pk])
							R.stack += pk
			D = R
		if ("STATION")
			var/datum/station_plan/S = new
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				var/sk = c ? (c["piece"] || c["base"]) : null
				if (xy.len != 2 || !sk)
					continue
				S.set_piece(round(text2num(xy[1]) || 0), round(text2num(xy[2]) || 0), sk)
			D = S
		if ("CRAFT")
			var/datum/spacecraft_plan/C = new
			var/list/decks = grid && islist(grid["decks"]) ? grid["decks"] : null
			if (!decks && grid && islist(grid["cells"]))
				var/ad = isnum(state["active_deck"]) ? round(state["active_deck"]) : 1
				decks = list("[ad]" = grid["cells"])
			if (decks)
				for (var/dkey in decks)
					var/dnum = round(text2num(dkey) || 0)
					var/list/dcells = decks[dkey]
					if (!islist(dcells))
						continue
					for (var/at in dcells)
						var/list/xy = splittext(at, ",")
						var/list/c = islist(dcells[at]) ? dcells[at] : null
						var/ck = c ? (c["piece"] || c["base"]) : null
						if (xy.len != 2 || !ck)
							continue
						C.set_piece(dnum, round(text2num(xy[1]) || 0), round(text2num(xy[2]) || 0), ck)
			D = C
		if ("SEABASE")
			var/datum/seabase_plan/B = new
			if (istype(base_plan, /datum/seabase_plan))
				B.set_rating(base_plan:hull_rating)
			var/list/cells = grid && islist(grid["cells"]) ? grid["cells"] : list()
			for (var/at in cells)
				var/list/xy = splittext(at, ",")
				var/list/c = islist(cells[at]) ? cells[at] : null
				var/bk = c ? (c["piece"] || c["base"]) : null
				if (xy.len != 2 || !bk)
					continue
				B.set_piece(round(text2num(xy[1]) || 0), round(text2num(xy[2]) || 0), bk)
			D = B
	if (!D)
		return null
	if (raw_name)
		D.vars["name"] = design_planner_clean_plan_name(kind, raw_name)
	var/encoded = D:to_code()
	var/datum/validated = (istext(encoded) && length(encoded) <= K["max"]) ? call(K["read"])(encoded) : null
	if (!validated)
		qdel(D)
		return null
	if (kind == "HARBOR" && istype(D, /datum/harbor_plan) && istype(validated, /datum/harbor_plan))
		validated:site = D:site
		validated:heading = D:heading
	qdel(D)
	return validated

/// Returns the default blank/starter plan datum for a draught kind.
/proc/design_planner_default_plan(kind)
	switch (uppertext("[kind]"))
		if ("SHIP")
			return new /datum/ship_draught()
		if ("SUB")
			return new /datum/sub_draught(5)
		if ("CAR")
			var/list/ex = vehicle_draught_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("AIR")
			var/list/ex = air_draught_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("TRAIN")
			var/list/ex = train_draught_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("RAIL")
			return new /datum/rail_plan()
		if ("HARBOR")
			return new /datum/harbor_plan()
		if ("HOUSE")
			return new /datum/house_plan()
		if ("MECH")
			return new /datum/contraption_plan()
		if ("WATER")
			return new /datum/waterworks_plan()
		if ("ROCKET")
			var/list/ex = rocket_plan_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("STATION")
			var/list/ex = station_plan_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("CRAFT")
			var/list/ex = spacecraft_plan_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
		if ("SEABASE")
			var/list/ex = seabase_plan_examples()
			var/datum/D = ex[1]
			ex -= D
			for (var/datum/E in ex)
				qdel(E)
			return D
	return null

/// Returns preset rows (id, name, code, summary) for a planner kind.
/proc/design_planner_presets(kind)
	var/list/examples = null
	switch (uppertext("[kind]"))
		if ("SHIP")
			examples = ship_draught_examples()
		if ("CAR")
			examples = vehicle_draught_examples()
		if ("AIR")
			examples = air_draught_examples()
		if ("TRAIN")
			examples = train_draught_examples()
		if ("HOUSE")
			examples = house_plan_examples()
		if ("ROCKET")
			examples = rocket_plan_examples()
		if ("STATION")
			examples = station_plan_examples()
		if ("CRAFT")
			examples = spacecraft_plan_examples()
		if ("SEABASE")
			examples = seabase_plan_examples()
		if ("SUB")
			examples = sub_draught_examples()
	. = list()
	if (!islist(examples))
		return
	var/idx = 0
	for (var/datum/E in examples)
		idx++
		. += list(list(
			"id" = "preset_[idx]",
			"name" = E.vars["name"] ? "[E.vars["name"]]" : "Preset [idx]",
			"code" = E:to_code(),
		))
		qdel(E)

/// Returns the domain-specific toolbar actions offered by DesignPlanner for kind.
/proc/design_planner_domain_actions(kind, obj/item/ship_draught/sheet = null)
	. = list()
	switch (uppertext("[kind]"))
		if ("HOUSE", "RAIL", "WATER")
			. += list(list("id" = "peg_out", "label" = "Peg out", "title" = "Peg out this plan on the ground"))
		if ("HARBOR", "WATER")
			. += list(list("id" = "survey_site", "label" = "Survey site", "title" = "Preview the plan at your current position"))
		if ("SHIP", "SUB", "CAR", "AIR", "TRAIN", "CRAFT", "HOUSE")
			. += list(list("id" = "open_mfd", "label" = "Display preview", "title" = "Preview this drawing on your Display"))
	if (sheet)
		. += list(list("id" = "open_classic", "label" = "Classic editor", "title" = "Switch back to the classic designer window"))

/// Builds the full declarative DesignPlannerCatalog JSON for a planner kind.
/proc/design_planner_catalog(kind, mob/user = null, obj/item/ship_draught/sheet = null)
	kind = uppertext("[kind]")
	var/list/K = design_planner_kind_row(kind)
	var/list/help = design_planner_help_for(kind)
	var/list/parts = list()
	var/list/categories = list()
	var/list/catalog = list(
		"kind" = kind,
		"title" = K ? K["title"] : kind,
		"viewport" = design_planner_viewport_for_kind(kind),
		"code_prefix" = "C13[kind]/1",
		"code_max" = K ? K["max"] : 16000,
		"marks" = design_planner_marks_json(),
		"help" = help,
		"layers" = design_planner_layers_for_kind(kind),
		"presets" = design_planner_presets(kind),
		"domain_actions" = design_planner_domain_actions(kind, sheet),
	)
	switch (kind)
		if ("SHIP")
			catalog["width"] = SHIP_DRAUGHT_SIDE
			catalog["height"] = SHIP_DRAUGHT_SIDE
			var/list/ship_decks = list()
			for (var/lvl in ship_draught_levels())
				if (lvl < 0)
					ship_decks += list(list("id" = lvl, "label" = capitalize(ship_draught_level_name(lvl))))
			ship_decks += list(list("id" = 0, "label" = "Main deck"))
			for (var/lvl in ship_draught_levels())
				if (lvl > 0)
					ship_decks += list(list("id" = lvl, "label" = capitalize(ship_draught_level_name(lvl))))
			catalog["decks"] = ship_decks
			categories = list(list("id" = "floors", "label" = "Floors"), list("id" = "pieces", "label" = "Pieces"))
			var/list/floors = ship_draught_floors()
			for (var/fk in floors)
				var/list/F = floors[fk]
				var/fsprite = "shipd_floor_[fk].png"
				var/list/fextra = (fsprite in ship_designer_sprites) ? list("sprite" = fsprite) : null
				parts += list(design_planner_part_entry(fk, F["name"], "floors", "structure", fk, help, fextra))
			var/list/pieces = ship_draught_pieces()
			for (var/pk in pieces)
				var/list/P = pieces[pk]
				var/psprite = P["turns"] ? "shipd_piece_[pk]_1.png" : "shipd_piece_[pk].png"
				var/list/pextra = list(
					"turns" = P["turns"] ? TRUE : FALSE,
					"marks" = ship_draught_marks(P),
					"group" = ship_designer_group(pk),
				)
				if (psprite in ship_designer_sprites)
					pextra["sprite"] = psprite
				parts += list(design_planner_part_entry(pk, P["name"], "pieces", "structure", pk, help, pextra))
			catalog["grid"] = list(
				"supports_mirror" = TRUE,
				"supports_box" = TRUE,
				"supports_roof" = TRUE,
				"supports_ghost_below" = TRUE,
				"supports_rotate" = TRUE,
				"origin_one_based" = FALSE,
				"y_up" = TRUE,
				"centerline" = round(SHIP_DRAUGHT_SIDE / 2),
				"gunwale_min_tiles" = HULL_SMALL_MAX_TILES,
			)
		if ("SUB")
			catalog["width"] = SUB_DRAUGHT_BEAM
			catalog["height"] = SUB_DRAUGHT_MAX_LENGTH
			categories = list(list("id" = "frames", "label" = "Hull"), list("id" = "fittings", "label" = "Fittings"))
			var/list/frames = sub_draught_frames
			for (var/fk in frames)
				parts += list(design_planner_part_entry(fk, frames[fk]["name"], "frames", "structure", fk, help))
			var/list/fits = sub_draught_fittings
			for (var/pk in fits)
				parts += list(design_planner_part_entry(pk, fits[pk]["name"], "fittings", "slots", pk, help))
			catalog["grid"] = list("supports_edges" = TRUE, "origin_one_based" = TRUE)
		if ("CAR")
			catalog["width"] = VEHICLE_DRAUGHT_MAX
			catalog["height"] = VEHICLE_DRAUGHT_MAX
			categories = list(list("id" = "frames", "label" = "Frames"), list("id" = "movers", "label" = "Movers"), list("id" = "parts", "label" = "Parts"))
			var/list/frames = vehicle_draught_frames
			for (var/fk in frames)
				parts += list(design_planner_part_entry(fk, frames[fk]["name"], "frames", "structure", fk, help))
			var/list/movers = vehicle_draught_movers
			for (var/mk in movers)
				parts += list(design_planner_part_entry(mk, movers[mk]["name"], "movers", "slots", mk, help))
			var/list/vparts = vehicle_draught_parts
			for (var/pk in vparts)
				parts += list(design_planner_part_entry(pk, vparts[pk]["name"], "parts", "slots", pk, help))
			catalog["grid"] = list("supports_mirror" = TRUE, "supports_edges" = TRUE, "origin_one_based" = TRUE)
		if ("AIR")
			catalog["width"] = AIR_DRAUGHT_MAX
			catalog["height"] = AIR_DRAUGHT_MAX
			categories = list(list("id" = "decks", "label" = "Decks"), list("id" = "cells", "label" = "Gas cells"), list("id" = "parts", "label" = "Parts"))
			var/list/decks = air_draught_decks()
			for (var/dk in decks)
				parts += list(design_planner_part_entry(dk, decks[dk]["name"], "decks", "structure", dk, help))
			var/list/cells = air_draught_cells()
			for (var/ck in cells)
				parts += list(design_planner_part_entry(ck, cells[ck]["name"], "cells", "roof", ck, help))
			var/list/aparts = air_draught_parts()
			for (var/pk in aparts)
				parts += list(design_planner_part_entry(pk, aparts[pk]["name"], "parts", "slots", pk, help))
			catalog["grid"] = list("supports_mirror" = TRUE, "origin_one_based" = TRUE)
		if ("TRAIN")
			categories = list(list("id" = "floors", "label" = "Floors"), list("id" = "roofs", "label" = "Roofs"), list("id" = "edges", "label" = "Edges"), list("id" = "fittings", "label" = "Fittings"))
			var/list/stock_cars = list()
			var/list/stock = train_draught_stock()
			for (var/sk in stock)
				var/list/S = stock[sk]
				stock_cars += list(design_planner_part_entry(sk, S["name"], "stock", "structure", "C", help, list("length" = train_car_length(sk), "cost" = S["cost"])))
			var/list/tfloors = train_draught_floors()
			for (var/fk in tfloors)
				parts += list(design_planner_part_entry(fk, tfloors[fk]["name"], "floors", "structure", fk, help))
			var/list/troofs = train_draught_roofs()
			for (var/rk in troofs)
				parts += list(design_planner_part_entry(rk, troofs[rk]["name"], "roofs", "roof", rk, help))
			var/list/tedges = train_draught_edges()
			for (var/ek in tedges)
				parts += list(design_planner_part_entry(ek, tedges[ek]["name"], "edges", "edges", ek, help))
			var/list/tfits = train_draught_fittings()
			for (var/pk in tfits)
				parts += list(design_planner_part_entry(pk, tfits[pk]["name"], "fittings", "slots", pk, help))
			catalog["consist"] = list(
				"max_cars" = TRAIN_DRAUGHT_MAX_CARS,
				"max_tiles" = TRAIN_DRAUGHT_MAX_TILES,
				"custom_lengths" = list(TRAIN_CAR_LENGTH, TRAIN_LONG_CAR_LENGTH),
				"custom_width" = 3,
				"stock_cars" = stock_cars,
			)
		if ("RAIL")
			catalog["width"] = RAIL_PLAN_SIDE
			catalog["height"] = RAIL_PLAN_SIDE
			categories = list(list("id" = "track", "label" = "Track"))
			parts = list(
				design_planner_part_entry("track", "Rail track", "track", "structure", "#"),
				design_planner_part_entry("curve_4", "Radius 4 curve", "track", "structure", "4"),
				design_planner_part_entry("curve_8", "Radius 8 curve", "track", "structure", "8"),
			)
			catalog["grid"] = list("supports_box" = TRUE, "origin_one_based" = TRUE)
		if ("HARBOR")
			categories = list(list("id" = "parts", "label" = "Structures"))
			for (var/hk in harbor_parts())
				parts += list(design_planner_part_entry(hk, capitalize(hk), "parts", "structure", copytext(hk, 1, 2), help))
			catalog["route"] = list(
				"kind" = "harbor",
				"side" = 24,
				"max_steps" = 24,
				"hulls" = list(
					list("id" = "schooner", "label" = "Schooner", "length" = 16, "width" = 5),
					list("id" = "freighter", "label" = "Freighter", "length" = 20, "width" = 7),
				),
			)
		if ("HOUSE")
			catalog["width"] = HOUSE_PLAN_SIDE
			catalog["height"] = HOUSE_PLAN_SIDE
			var/list/decks = list(list("id" = 0, "label" = "Cellar"))
			for (var/s = 1, s <= HOUSE_PLAN_STOREYS, s++)
				decks += list(list("id" = s, "label" = "Storey [s]", "loftable" = s > 1))
			catalog["decks"] = decks
			categories = list(list("id" = "pieces", "label" = "Structure"), list("id" = "floors", "label" = "Floors"), list("id" = "roofs", "label" = "Roofs"), list("id" = "furniture", "label" = "Furniture"))
			var/list/hpieces = house_plan_pieces()
			for (var/pk in hpieces)
				var/list/P = hpieces[pk]
				parts += list(design_planner_part_entry(pk, P["name"], "pieces", "structure", pk, help, list("marks" = design_planner_row_marks(P), "cost" = P["cost"])))
			var/list/hfloors = house_plan_floors()
			for (var/fk in hfloors)
				parts += list(design_planner_part_entry("floor_[fk]", hfloors[fk]["name"], "floors", "structure", fk, help))
			var/list/hroofs = house_plan_roofs()
			for (var/rk in hroofs)
				parts += list(design_planner_part_entry("roof_[rk]", hroofs[rk]["name"], "roofs", "roof", rk, help))
			var/list/hfurn = house_plan_furniture()
			for (var/uk in hfurn)
				var/list/U = hfurn[uk]
				parts += list(design_planner_part_entry("furn_[uk]", U["name"], "furniture", "slots", uk, help, list("marks" = design_planner_row_marks(U))))
			catalog["grid"] = list("supports_mirror" = TRUE, "supports_box" = TRUE, "supports_roof" = TRUE, "supports_ghost_below" = TRUE, "origin_one_based" = TRUE)
		if ("MECH")
			categories = list(list("id" = "parts", "label" = "Contraption parts"))
			var/list/mparts = contraption_plan_parts()
			for (var/mk in mparts)
				var/list/M = mparts[mk]
				parts += list(design_planner_part_entry(mk, M["name"], "parts", "structure", mk, help, list("role" = M["role"])))
			catalog["graph"] = list(
				"mode" = "contraption",
				"side" = CONTRAPTION_PLAN_SIDE,
				"max_nodes" = CONTRAPTION_PLAN_PARTS,
				"max_edges" = CONTRAPTION_PLAN_CORDS,
				"max_reach" = 7,
				"can_forecast" = TRUE,
				"bus_types" = list(list("id" = "cord", "label" = "Cord", "color" = "#d7b56d")),
			)
		if ("WATER")
			categories = list(list("id" = "aqueduct", "label" = "Aqueduct"), list("id" = "sewer", "label" = "Sewer"))
			var/list/wparts = waterworks_parts()
			for (var/wk in wparts)
				var/list/W = wparts[wk]
				parts += list(design_planner_part_entry(wk, W["name"], W["mode"] == "A" ? "aqueduct" : "sewer", "structure", wk, help, list("role" = W["role"])))
			catalog["route"] = list(
				"kind" = "water",
				"side" = 7,
				"max_steps" = 24,
				"modes" = list(list("id" = "A", "label" = "Aqueduct"), list("id" = "S", "label" = "Sewer")),
			)
		if ("ROCKET")
			categories = list(list("id" = "pieces", "label" = "Rocket pieces"))
			var/list/rpieces = rocket_plan_pieces()
			for (var/rk in rpieces)
				var/list/R = rpieces[rk]
				parts += list(design_planner_part_entry(rk, R["name"], "pieces", "structure", rk, help, list("height" = R["height"], "age" = R["age"])))
			var/list/frames = list()
			var/list/rframes = rocket_plan_frames()
			for (var/fk in rframes)
				var/list/F = rframes[fk]
				frames += list(list("key" = fk, "name" = F["name"], "factor" = F["factor"], "age" = F["age"]))
			var/list/legs = list()
			var/list/rlegs = rocket_plan_leg_table()
			for (var/lid in rlegs)
				var/list/L = rlegs[lid]
				legs += list(list("id" = lid, "name" = L["name"], "dv" = L["dv"], "after" = L["after"]))
			catalog["stack"] = list(
				"max_pieces" = ROCKET_PLAN_MAX_PIECES,
				"max_sections" = ROCKET_PLAN_MAX_SECTIONS,
				"storey_sections" = ROCKET_STOREY_SECTIONS,
				"frames" = frames,
				"booster_options" = list(0, 2, 4, 6),
				"legs" = legs,
			)
		if ("STATION")
			catalog["width"] = STATION_PLAN_SIDE
			catalog["height"] = STATION_PLAN_SIDE
			categories = list(list("id" = "modules", "label" = "Modules"))
			var/list/spieces = station_plan_pieces()
			for (var/sk in spieces)
				parts += list(design_planner_part_entry(sk, spieces[sk]["name"], "modules", "structure", sk, help))
			catalog["grid"] = list("supports_mirror" = TRUE, "origin_one_based" = TRUE)
		if ("CRAFT")
			catalog["width"] = SPACECRAFT_PLAN_SIDE
			catalog["height"] = SPACECRAFT_PLAN_SIDE
			var/list/decks = list()
			for (var/d = 1, d <= SPACECRAFT_MAX_DECKS, d++)
				decks += list(list("id" = d, "label" = "Deck [d]"))
			catalog["decks"] = decks
			categories = list(list("id" = "modules", "label" = "Modules"))
			var/list/cpieces = spacecraft_plan_pieces()
			for (var/ck in cpieces)
				parts += list(design_planner_part_entry(ck, cpieces[ck]["name"], "modules", "structure", ck, help))
			catalog["grid"] = list("supports_mirror" = TRUE, "supports_ghost_below" = TRUE, "origin_one_based" = TRUE)
		if ("SEABASE")
			catalog["width"] = STATION_PLAN_SIDE
			catalog["height"] = STATION_PLAN_SIDE
			categories = list(list("id" = "modules", "label" = "Modules"))
			var/list/bpieces = seabase_plan_pieces()
			for (var/bk in bpieces)
				parts += list(design_planner_part_entry(bk, bpieces[bk]["name"], "modules", "structure", bk, help))
			catalog["grid"] = list("supports_mirror" = TRUE, "origin_one_based" = TRUE)
		if ("GUN")
			categories = list(list("id" = "slots", "label" = "Components"))
			catalog["slots"] = list(
				"root_label" = "Gun blueprint",
				"slot_defs" = list(
					list("id" = "stock", "label" = "Stock", "slot_type" = "stock", "required" = TRUE),
					list("id" = "receiver", "label" = "Receiver", "slot_type" = "receiver", "required" = TRUE),
					list("id" = "feeding", "label" = "Feeding system", "slot_type" = "feeding", "required" = TRUE),
					list("id" = "barrel", "label" = "Barrel", "slot_type" = "barrel", "required" = TRUE),
					list("id" = "caliber", "label" = "Caliber", "slot_type" = "caliber", "required" = TRUE),
					list("id" = "look", "label" = "Look", "slot_type" = "look", "required" = FALSE),
				),
			)
		if ("FURNITURE")
			categories = list(list("id" = "slots", "label" = "Components"))
			catalog["skins"] = list(
				list("id" = "Natural", "name" = "Natural", "color" = furniture_finish_color("Natural")),
				list("id" = "Honey", "name" = "Honey", "color" = furniture_finish_color("Honey")),
				list("id" = "Dark", "name" = "Dark", "color" = furniture_finish_color("Dark")),
			)
			catalog["slots"] = list(
				"root_label" = "Furniture project",
				"slot_defs" = list(
					list("id" = "frame", "label" = "Frame", "slot_type" = "frame", "required" = TRUE),
					list("id" = "finish", "label" = "Finish", "slot_type" = "finish", "required" = TRUE),
					list("id" = "upholstery_a", "label" = "Primary upholstery", "slot_type" = "upholstery", "required" = FALSE),
					list("id" = "upholstery_b", "label" = "Secondary upholstery", "slot_type" = "upholstery", "required" = FALSE),
				),
			)
		if ("COMPUTER")
			categories = list(list("id" = "slots", "label" = "Modules"))
			catalog["slots"] = list(
				"root_label" = "Modular computer",
				"slot_defs" = list(
					list("id" = COMPUTER_SLOT_CPU, "label" = "Processor", "slot_type" = COMPUTER_SLOT_CPU, "required" = TRUE),
					list("id" = COMPUTER_SLOT_DRIVE, "label" = "Storage", "slot_type" = COMPUTER_SLOT_DRIVE, "required" = FALSE),
					list("id" = COMPUTER_SLOT_MEDIA, "label" = "Diskette drive", "slot_type" = COMPUTER_SLOT_MEDIA, "required" = FALSE),
					list("id" = COMPUTER_SLOT_EXPANSION, "label" = "Expansion", "slot_type" = COMPUTER_SLOT_EXPANSION, "required" = FALSE),
					list("id" = COMPUTER_SLOT_NET, "label" = "Network", "slot_type" = COMPUTER_SLOT_NET, "required" = FALSE),
					list("id" = COMPUTER_SLOT_POWER, "label" = "Battery", "slot_type" = COMPUTER_SLOT_POWER, "required" = FALSE),
				),
			)
	catalog["categories"] = categories
	catalog["parts"] = parts
	return catalog

/// Serializes any plan datum or slot preview object into DesignPlannerState JSON.
/proc/design_planner_state(kind, datum/D)
	kind = uppertext("[kind]")
	var/list/state = list(
		"name" = "",
		"code" = "",
		"saved_code" = "",
	)
	if (!D)
		return state
	switch (kind)
		if ("SHIP")
			var/datum/ship_draught/S = D
			state["name"] = S.name
			state["code"] = S.to_code()
			state["saved_code"] = state["code"]
			var/list/layout = ship_designer_layout(S)
			var/list/cells = list()
			for (var/list/row in layout[1])
				var/list/c = list("base" = row[3])
				if (length(row[4]))
					c["piece"] = row[4]
				if (row[5])
					c["dir"] = row[5]
				if (row[6])
					c["roof"] = "u"
				cells["[row[1]],[row[2]]"] = c
			var/list/decks = list("0" = cells)
			for (var/list/T in layout[2])
				var/lvl = T[1]
				var/dkey = "[lvl]"
				var/list/deck_meta = ship_draught_decks[dkey]
				var/list/dcells = decks[dkey]
				if (!dcells)
					dcells = list()
					decks[dkey] = dcells
				var/list/dc = list("base" = deck_meta ? deck_meta["floor"] : "w")
				if (length(T[4]))
					dc["piece"] = T[4]
				if (T[5])
					dc["dir"] = T[5]
				dcells["[T[2]],[T[3]]"] = dc
			state["active_deck"] = 0
			state["grid"] = list("width" = SHIP_DRAUGHT_SIDE, "height" = SHIP_DRAUGHT_SIDE, "cells" = cells, "decks" = decks)
		if ("SUB")
			var/datum/sub_draught/S = D
			state["name"] = S.name
			state["code"] = S.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in S.cells)
				var/list/row = S.cells[at]
				cells[at] = list("base" = row[1], "piece" = row[2] || "", "edges" = row[3] ? list("N" = row[3]) : list())
			state["grid"] = list("width" = SUB_DRAUGHT_BEAM, "height" = S.length, "cells" = cells)
		if ("CAR")
			var/datum/vehicle_draught/V = D
			state["name"] = V.name
			state["code"] = V.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in V.cells)
				var/list/row = V.cells[at]
				cells[at] = list("base" = row[1] || "", "piece" = row[3] || "")
			state["grid"] = list("width" = V.width, "height" = V.length, "cells" = cells)
		if ("AIR")
			var/datum/air_draught/A = D
			state["name"] = A.name
			state["code"] = A.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in A.cells)
				var/list/row = A.cells[at]
				cells[at] = list("base" = row[1] || "", "roof" = row[2] || "", "piece" = row[3] || "")
			state["grid"] = list("width" = A.width, "height" = A.length, "cells" = cells)
		if ("TRAIN")
			var/datum/train_draught/T = D
			state["name"] = T.name
			state["code"] = T.to_code()
			state["saved_code"] = state["code"]
			var/list/cars = list()
			var/idx = 0
			for (var/kind_str in T.cars)
				idx++
				var/list/custom = train_custom_car(kind_str)
				if (islist(custom))
					cars += list(list(
						"id" = "car_[idx]",
						"kind" = kind_str,
						"name" = custom["name"] || "Custom car",
						"custom" = TRUE,
						"length" = custom["length"],
						"floor" = custom["floor"],
						"roof" = custom["roof"],
					))
				else
					cars += list(list(
						"id" = "car_[idx]",
						"kind" = "[kind_str]",
						"name" = train_draught_car_name(kind_str),
						"custom" = FALSE,
						"length" = train_car_length(kind_str),
					))
			state["consist"] = list("cars" = cars, "selected_car" = cars.len ? 0 : -1)
		if ("RAIL")
			var/datum/rail_plan/R = D
			state["name"] = R.name
			state["code"] = R.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in R.track)
				var/rad = R.curves[at]
				cells[at] = list("base" = rad ? "curve_[rad]" : "track")
			state["grid"] = list("width" = RAIL_PLAN_SIDE, "height" = RAIL_PLAN_SIDE, "cells" = cells)
		if ("HARBOR")
			var/datum/harbor_plan/H = D
			state["name"] = H.name
			state["code"] = H.to_code()
			state["saved_code"] = state["code"]
			state["route"] = list(
				"mode" = H.part,
				"heading" = H.heading,
				"length" = H.length,
				"width" = H.width,
				"hull" = H.hull,
				"steps" = list(),
			)
		if ("HOUSE")
			var/datum/house_plan/H = D
			state["name"] = H.name
			state["code"] = H.to_code()
			state["saved_code"] = state["code"]
			state["active_deck"] = 1
			var/list/decks = list()
			for (var/s = 0, s <= H.top_storey(), s++)
				var/list/dcells = list()
				for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
					for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
						var/fl = H.floor_key(s, x, y)
						var/pc = H.piece_key(s, x, y)
						var/rf = H.has_roof(s, x, y)
						var/fu = H.furniture_key(s, x, y)
						if (fl || pc || rf || fu)
							dcells["[x],[y]"] = list(
								"base" = fl ? "floor_[fl]" : "",
								"piece" = pc || "",
								"roof" = rf ? "roof_[H.roof_key(s, x, y)]" : "",
								"furniture" = fu ? "furn_[fu]" : "",
							)
				if (dcells.len)
					decks["[s]"] = dcells
			state["grid"] = list("width" = HOUSE_PLAN_SIDE, "height" = HOUSE_PLAN_SIDE, "decks" = decks)
		if ("MECH")
			var/datum/contraption_plan/M = D
			state["name"] = M.name
			state["code"] = M.to_code()
			state["saved_code"] = state["code"]
			var/list/nodes = list()
			var/list/part_table = contraption_plan_parts()
			for (var/cell in M.cells)
				var/list/xy = splittext(cell, ",")
				var/pk = M.cells[cell]
				var/list/P = part_table[pk]
				var/gx = text2num(xy[1])
				var/gy = text2num(xy[2])
				nodes += list(list(
					"id" = cell,
					"key" = pk,
					"label" = P ? P["name"] : pk,
					"role" = P ? P["role"] : "",
					"x" = design_planner_mech_x(gx),
					"y" = design_planner_mech_y(gy),
				))
			var/list/edges = list()
			for (var/ckey in M.cords)
				var/list/ends = M.cords[ckey]
				edges += list(list("id" = ckey, "from" = ends[1], "to" = ends[2], "bus" = "cord"))
			state["graph"] = list("nodes" = nodes, "edges" = edges, "active_bus" = "cord")
		if ("WATER")
			var/datum/waterworks_plan/W = D
			state["name"] = W.name
			state["code"] = W.to_code()
			state["saved_code"] = state["code"]
			var/list/steps = list()
			for (var/list/step in W.route)
				steps += list(list("x" = step[1], "y" = step[2], "part" = step[3]))
			state["route"] = list("mode" = W.mode, "steps" = steps)
		if ("ROCKET")
			var/datum/rocket_plan/R = D
			state["name"] = R.name
			state["code"] = R.to_code()
			state["saved_code"] = state["code"]
			state["stack"] = list(
				"frame" = R.frame,
				"boosters" = R.boosters,
				"pieces" = R.stack.Copy(),
			)
		if ("STATION")
			var/datum/station_plan/S = D
			state["name"] = S.name
			state["code"] = S.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in S.cells)
				cells[at] = list("base" = S.cells[at])
			state["grid"] = list("width" = STATION_PLAN_SIDE, "height" = STATION_PLAN_SIDE, "cells" = cells)
		if ("CRAFT")
			var/datum/spacecraft_plan/C = D
			state["name"] = C.name
			state["code"] = C.to_code()
			state["saved_code"] = state["code"]
			state["active_deck"] = C.bridge_deck() || 1
			var/list/decks = list()
			for (var/d = 1, d <= SPACECRAFT_MAX_DECKS, d++)
				var/list/dcells = list()
				for (var/row = 1, row <= SPACECRAFT_PLAN_SIDE, row++)
					for (var/col = 1, col <= SPACECRAFT_PLAN_SIDE, col++)
						var/pk = C.piece(d, col, row)
						if (pk)
							dcells["[col],[row]"] = list("base" = pk)
				if (dcells.len)
					decks["[d]"] = dcells
			state["grid"] = list("width" = SPACECRAFT_PLAN_SIDE, "height" = SPACECRAFT_PLAN_SIDE, "decks" = decks)
		if ("SEABASE")
			var/datum/seabase_plan/B = D
			state["name"] = B.name
			state["code"] = B.to_code()
			state["saved_code"] = state["code"]
			var/list/cells = list()
			for (var/at in B.cells)
				cells[at] = list("base" = B.cells[at])
			state["grid"] = list("width" = STATION_PLAN_SIDE, "height" = STATION_PLAN_SIDE, "cells" = cells)
		if ("GUN")
			var/obj/item/blueprint/gun/B = D
			state["name"] = B.custom_name || "Custom gun"
			state["code"] = gun_blueprint_code(B) || ""
			state["saved_code"] = state["code"]
			state["slots"] = list(
				"root_name" = state["name"],
				"nodes" = list(
					list("id" = "stock", "label" = "Stock", "slot_type" = "stock", "required" = TRUE, "installed" = B.stock_type && B.stock_type != "none" ? list("key" = B.stock_type, "name" = B.stock_type) : null),
					list("id" = "receiver", "label" = "Receiver", "slot_type" = "receiver", "required" = TRUE, "installed" = B.receiver_type && B.receiver_type != "none" ? list("key" = B.receiver_type, "name" = B.receiver_type) : null),
					list("id" = "feeding", "label" = "Feeding system", "slot_type" = "feeding", "required" = TRUE, "installed" = B.feeding_type && B.feeding_type != "none" ? list("key" = B.feeding_type, "name" = B.feeding_type) : null),
					list("id" = "barrel", "label" = "Barrel", "slot_type" = "barrel", "required" = TRUE, "installed" = B.barrel_type && B.barrel_type != "none" ? list("key" = B.barrel_type, "name" = B.barrel_type) : null),
					list("id" = "caliber", "label" = "Caliber", "slot_type" = "caliber", "required" = TRUE, "installed" = B.caliber && B.caliber != "caliber" ? list("key" = B.caliber, "name" = B.caliber) : null),
					list("id" = "look", "label" = "Look", "slot_type" = "look", "required" = FALSE, "installed" = B.override_sprite ? list("key" = B.override_sprite, "name" = B.override_sprite) : null),
				),
				"capabilities" = list(),
				"faults" = state["code"] ? list() : list("Incomplete gun blueprint."),
			)
		if ("FURNITURE")
			var/obj/item/furniture_project/F = D
			state["name"] = F.design_shape
			state["skin"] = F.design_finish
			state["slots"] = list(
				"root_name" = "[F.design_finish] [lowertext(F.design_shape)]",
				"nodes" = list(
					list("id" = "frame", "label" = "Frame", "slot_type" = "frame", "required" = TRUE, "installed" = list("key" = F.design_shape, "name" = F.design_shape)),
					list("id" = "finish", "label" = "Finish", "slot_type" = "finish", "required" = TRUE, "installed" = list("key" = F.design_finish, "name" = F.design_finish)),
					list("id" = "upholstery_a", "label" = "Primary upholstery", "slot_type" = "upholstery", "required" = FALSE, "installed" = F.design_part_a ? list("key" = F.design_part_a, "name" = F.design_part_a) : null),
					list("id" = "upholstery_b", "label" = "Secondary upholstery", "slot_type" = "upholstery", "required" = FALSE, "installed" = F.design_part_b ? list("key" = F.design_part_b, "name" = F.design_part_b) : null),
				),
				"capabilities" = list(),
				"faults" = list(),
			)
		if ("COMPUTER")
			var/obj/structure/modular_computer/C = D
			state["name"] = C.name
			var/list/nodes = list()
			for (var/slot_id in list(COMPUTER_SLOT_CPU, COMPUTER_SLOT_DRIVE, COMPUTER_SLOT_MEDIA, COMPUTER_SLOT_EXPANSION, COMPUTER_SLOT_NET, COMPUTER_SLOT_POWER))
				var/obj/item/computer_module/M = C.module_in(slot_id)
				nodes += list(list(
					"id" = slot_id,
					"label" = C.slot_label(slot_id),
					"slot_type" = slot_id,
					"required" = slot_id == COMPUTER_SLOT_CPU,
					"installed" = M ? list("key" = "[M.type]", "name" = M.name, "capabilities" = M.capabilities ? M.capabilities : list()) : null,
				))
			state["slots"] = list(
				"root_name" = C.name,
				"nodes" = nodes,
				"capabilities" = C.capabilities(),
				"faults" = C.cpu_tier() ? list() : list("No processor installed."),
			)
	return state

/// Returns structured DesignPlanner Figure rows for any plan datum or slot object.
/proc/design_planner_figures(kind, datum/D, mob/user = null)
	kind = uppertext("[kind]")
	. = list()
	if (!D)
		return
	var/list/raw_figs = null
	switch (kind)
		if ("SHIP")
			var/datum/ship_draught/S = D
			raw_figs = S.figures()
		if ("SUB")
			var/datum/sub_draught/S = D
			raw_figs = S.figures()
		if ("CAR")
			var/datum/vehicle_draught/V = D
			raw_figs = V.figures(ismob(user) ? user : null)
		if ("AIR")
			var/datum/air_draught/A = D
			raw_figs = A.figures()
		if ("TRAIN")
			var/datum/train_draught/T = D
			raw_figs = T.figures()
		if ("CRAFT")
			var/datum/spacecraft_plan/C = D
			raw_figs = C.figures()
			. += list(list("label" = "Modules", "value" = C.module_count(), "unit" = "of [SPACECRAFT_MAX_TOTAL_MODULES]"))
		if ("STATION")
			var/datum/station_plan/S = D
			. += list(list("label" = "Modules", "value" = S.module_count(), "unit" = "of [STATION_PLAN_MAX_MODULES]"))
			. += list(list("label" = "Bunks", "value" = S.bunks()))
		if ("SEABASE")
			var/datum/seabase_plan/B = D
			. += list(list("label" = "Modules", "value" = B.module_count(), "unit" = "of [STATION_PLAN_MAX_MODULES]"))
			. += list(list("label" = "Hull rating", "value" = sea_zone_name(B.hull_rating)))
		if ("HOUSE")
			var/datum/house_plan/H = D
			. += list(list("label" = "Storeys", "value" = H.top_storey()))
			. += list(list("label" = "Cellar", "value" = H.has_cellar() ? "Yes" : "No"))
		if ("RAIL")
			var/datum/rail_plan/R = D
			. += list(list("label" = "Track tiles", "value" = R.tile_count()))
			. += list(list("label" = "Curves", "value" = R.curves.len))
		if ("WATER")
			var/datum/waterworks_plan/W = D
			. += list(list("label" = "Route tiles", "value" = W.route.len, "unit" = "of 24"))
			. += list(list("label" = "Network", "value" = W.mode == "A" ? "Aqueduct" : "Sewer"))
		if ("HARBOR")
			var/datum/harbor_plan/H = D
			. += list(list("label" = "Part", "value" = capitalize(H.part)))
			. += list(list("label" = "Size", "value" = "[H.length] x [H.width]"))
		if ("MECH")
			var/datum/contraption_plan/M = D
			. += list(list("label" = "Parts", "value" = M.cells.len, "unit" = "of [CONTRAPTION_PLAN_PARTS]"))
			. += list(list("label" = "Cords", "value" = M.cords.len, "unit" = "of [CONTRAPTION_PLAN_CORDS]"))
		if ("ROCKET")
			var/datum/rocket_plan/R = D
			. += list(list("label" = "Pieces", "value" = R.stack.len, "unit" = "of [ROCKET_PLAN_MAX_PIECES]"))
			. += list(list("label" = "Boosters", "value" = R.boosters))
		if ("COMPUTER")
			var/obj/structure/modular_computer/C = D
			. += list(list("label" = "CPU tier", "value" = C.cpu_tier()))
			. += list(list("label" = "Power need", "value" = C.powerneeded))
		if ("FURNITURE")
			var/obj/item/furniture_project/F = D
			. += list(list("label" = "Shape", "value" = F.design_shape))
			. += list(list("label" = "Finish", "value" = F.design_finish))
		if ("GUN")
			var/obj/item/blueprint/gun/B = D
			. += list(list("label" = "Caliber", "value" = B.caliber || "unset"))
	if (islist(raw_figs))
		for (var/list/row in raw_figs)
			if (row.len >= 2)
				. += list(list(
					"label" = "[row[1]]",
					"value" = "[row[2]]",
					"detail" = row.len >= 3 ? "[row[3]]" : "",
				))

/// Returns structured DesignPlanner Check finding rows for any plan datum.
/proc/design_planner_checks(kind, datum/D)
	kind = uppertext("[kind]")
	. = list()
	if (!D || !(kind in draught_kinds))
		return
	var/datum/ship_draught/shown = null
	var/datum/design_report/R = null
	if (kind == "SHIP" && istype(D, /datum/ship_draught))
		shown = ship_designer_shown(D)
		R = shown.check_design()
	else
		R = D:check_design()
	if (R)
		for (var/list/item in R.data())
			. += list(item)
		qdel(R)
	if (shown)
		qdel(shown)

/// Builds the complete DesignPlannerData JSON snapshot for TGUI and Discord Activity.
/proc/design_planner_snapshot(kind, datum/D, mob/user = null, revision = 1, status_text = "", read_only_reason = "", obj/item/ship_draught/sheet = null)
	kind = uppertext("[kind]")
	return list(
		"revision" = revision,
		"catalog" = design_planner_catalog(kind, user, sheet),
		"state" = design_planner_state(kind, D),
		"figures" = design_planner_figures(kind, D, user),
		"checks" = design_planner_checks(kind, D),
		"status_text" = status_text,
		"read_only_reason" = read_only_reason,
	)

/datum/topic_state/design_planner
	should_save = FALSE

/datum/topic_state/design_planner/can_use_topic(src_object, mob/user)
	var/datum/design_planner_session/S = src_object
	var/mob/living/human/H = user
	if (!istype(S) || !istype(H) || H != S.drawer || design_planner_sessions()[H] != S)
		return STATUS_CLOSE
	if (!H.client || H.stat != CONSCIOUS)
		return STATUS_CLOSE
	if (S.sheet)
		if (QDELETED(S.sheet) || !S.sheet.in_reach(H))
			return STATUS_CLOSE
		return S.can_edit_sheet(H) ? STATUS_INTERACTIVE : STATUS_UPDATE
	var/atom/target = S.target_datum()
	if (!target || QDELETED(target))
		return STATUS_CLOSE
	if (istype(target, /obj/item))
		var/obj/item/I = target
		if (!(I in H.get_contents()) && !I.Adjacent(H))
			return STATUS_CLOSE
	else if (!target.Adjacent(H) && !(target in view(4, H)))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE

/datum/nanoui/tgui/design_planner
	should_save = FALSE
	on_close_logic = FALSE

/datum/nanoui/tgui/design_planner/close()
	var/datum/design_planner_session/S = src_object
	. = ..()
	if (istype(S) && !QDELETED(S) && S.ui == src)
		S.ui = null
		qdel(S)

/datum/design_planner_session
	LAZY_VAR(/mob/living/human, drawer)
	LAZY_VAR(/obj/item/ship_draught, sheet)
	LAZY_VAR(/obj/item/blueprint/gun, gun_bp)
	LAZY_VAR(/obj/item/furniture_project, furn_proj)
	LAZY_VAR(/obj/structure/modular_computer, computer_obj)
	var/kind = ""
	var/revision = 1
	var/last_preview = null
	var/last_forecast = null
	var/status_text = ""
	var/datum/cached_plan = null
	var/datum/nanoui/tgui/ui = null

/datum/design_planner_session/Destroy()
	var/list/open = design_planner_sessions()
	if (drawer && open[drawer] == src)
		open -= drawer
	if (cached_plan && !isatom(cached_plan))
		qdel(cached_plan)
	cached_plan = null
	SET_LAZY(drawer, null)
	SET_LAZY(sheet, null)
	SET_LAZY(gun_bp, null)
	SET_LAZY(furn_proj, null)
	SET_LAZY(computer_obj, null)
	last_forecast = null
	ui = null
	return ..()

/datum/design_planner_session/ui_max_payload_length(ui_key)
	return DESIGN_PLANNER_MAX_PAYLOAD

/datum/design_planner_session/ui_max_params(ui_key)
	return 12

/datum/design_planner_session/ui_actions(ui_key)
	return list("update_state", "preview", "save", "import_code", "export_code", "load_preset", "domain_action", "forecast")

/datum/design_planner_session/ui_action_fields(ui_key, action)
	return list("kind", "name", "code", "state", "preset", "domain_action", "trigger", "back")

/datum/design_planner_session/proc/open_window(mob/user, title, width, height, list/data)
	var/datum/nanoui/tgui/design_planner/W = new(user, src, DESIGN_PLANNER_UI_KEY, DESIGN_PLANNER_TEMPLATE, title, width, height, _state = new /datum/topic_state/design_planner())
	W.use_on_close_logic(FALSE)
	W.set_initial_data(data)
	W.open()
	ui = W
	return W

/datum/design_planner_session/ui_interact(mob/user, ui_key = DESIGN_PLANNER_UI_KEY, datum/nanoui/ui = null, force_open = TRUE, datum/nanoui/master_ui = null, datum/topic_state/state = null)
	if (ui && ui == src.ui)
		ui.push_data(build_data(user), TRUE)

/datum/design_planner_session/proc/target_datum()
	if (sheet)
		return cached_plan
	if (gun_bp)
		return gun_bp
	if (furn_proj)
		return furn_proj
	if (computer_obj)
		return computer_obj
	return cached_plan

/datum/design_planner_session/proc/build_data(mob/user)
	var/ro = ""
	if (!sheet && (gun_bp || furn_proj || computer_obj))
		ro = "Read-only preview. Use the item or bench to change fitted parts."
	var/list/snap = design_planner_snapshot(kind, target_datum(), user, revision, status_text, ro, sheet)
	if (kind == "MECH" && islist(last_forecast) && islist(snap["state"]) && islist(snap["state"]["graph"]))
		snap["state"]["graph"]["forecast"] = last_forecast
	return snap

/datum/design_planner_session/proc/can_edit_sheet(mob/living/human/H)
	if (!sheet || QDELETED(sheet) || persistence_admission_blocked())
		return FALSE
	if (kind == "HARBOR")
		return harbor_can_draw(H, sheet)
	return ship_designer_can_draw(H, sheet)

/datum/design_planner_session/proc/decode_submitted_plan(list/params)
	var/list/K = draught_kinds[kind]
	if (!K)
		return null
	var/list/state_data = design_planner_unpack_state(params["state"])
	if (state_data)
		return design_planner_plan_from_state(kind, state_data, cached_plan, params["name"])
	var/code = params["code"]
	if (!istext(code) || !length(code) || length(code) > K["max"])
		return null
	return call(K["read"])(code)

/datum/design_planner_session/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/mob/living/human/H = user
	if (!istype(H) || H != drawer || design_planner_sessions()[H] != src)
		return FALSE
	if (!sheet)
		if (action == "export_code" && gun_bp && !QDELETED(gun_bp))
			gun_bp.export_code(H)
			return TRUE
		return TRUE
	if (!can_edit_sheet(H))
		status_text = "Hold the sheet and a pen or pencil to draw on it."
		revision++
		return TRUE
	var/list/K = draught_kinds[kind]
	if (!K)
		return TRUE
	if (action == "import_code")
		var/typed = params["code"]
		if (istext(typed) && length(typed))
			var/imp_kind = design_code_kind(typed)
			var/list/IK = draught_kinds[imp_kind]
			if (!IK || length(typed) > IK["max"])
				status_text = design_code_refusal(typed, kind)
				revision++
				return TRUE
			if ((imp_kind == "HARBOR" || kind == "HARBOR") && !harbor_can_draw(H, sheet))
				status_text = "Hold the sheet and a writing tool to draw on it."
				revision++
				return TRUE
			if (IK["age"] && !draught_age_available(H, IK["age"]))
				status_text = "Nobody in this age could build [design_code_kind_name(imp_kind)]."
				revision++
				return TRUE
			var/datum/imp = call(IK["read"])(typed)
			if (!imp)
				status_text = design_code_refusal(typed, imp_kind)
				revision++
				return TRUE
			call(sheet, IK["take"])(imp)
			sheet.on_saved(H)
			design_code_log(H, IK["name"], sheet.name, typed)
			if (cached_plan && !isatom(cached_plan))
				qdel(cached_plan)
			kind = imp_kind
			cached_plan = imp
			last_forecast = null
			status_text = "Imported onto the sheet."
			revision++
			return TRUE
		sheet.draught_import_in_window(H, K["window"])
		return TRUE
	if (action == "export_code")
		if (sheet.draught_code)
			sheet.draught_export(H, cached_plan ? cached_plan.vars["name"] : sheet.name)
		return TRUE
	if (action == "forecast")
		if (kind != "MECH")
			return TRUE
		var/datum/contraption_plan/M = decode_submitted_plan(params)
		if (M)
			if (cached_plan && !isatom(cached_plan))
				qdel(cached_plan)
			cached_plan = M
		if (istype(cached_plan, /datum/contraption_plan))
			var/datum/contraption_plan/CM = cached_plan
			var/trig = params["trigger"]
			var/is_back = !!text2num(params["back"])
			var/list/lines = CM.forecast(trig, is_back)
			last_forecast = list("trigger_id" = trig, "lines" = lines)
			status_text = lines.len ? jointext(lines, " ") : "No cords run from that trigger."
		else
			status_text = "The drawing could not be read."
		revision++
		return TRUE
	if (action == "domain_action")
		var/da = params["domain_action"]
		if (da == "open_classic")
			var/obj/item/ship_draught/S = sheet
			var/open_proc = K["open"]
			if (ui)
				ui.close()
			if (!QDELETED(src))
				qdel(src)
			S.force_classic_designer = TRUE
			call(S, open_proc)(H)
			return TRUE
		if (da == "open_mfd" && sheet.draught_code)
			status_text = sheet.open_display(H)
			revision++
			return TRUE
		if (da == "survey_site")
			if (kind == "HARBOR" && istype(cached_plan, /datum/harbor_plan))
				var/datum/harbor_plan/HP = cached_plan
				HP.site = isturf(H.loc) ? H.loc : null
				HP.heading = (H.dir in cardinal) ? H.dir : NORTH
				status_text = "Site surveyed from where you stand."
				revision++
				return TRUE
			if (kind == "WATER" && istype(cached_plan, /datum/waterworks_plan))
				var/datum/waterworks_plan/WP = cached_plan
				var/list/seen = list()
				var/turf/origin = isturf(H.loc) ? H.loc : null
				if (origin)
					for (var/turf/T in view(7, H))
						seen[T] = TRUE
					var/datum/design_report/R = WP.check_design()
					WP.check_site(origin, R, seen, H)
					status_text = R.findings.len ? "[R.findings.len] finding(s) at this site." : "Site surveyed with no findings."
					qdel(R)
				else
					status_text = "Stand on open ground to survey the site."
				revision++
				return TRUE
		if (da == "peg_out" && cached_plan)
			status_text = "Use the sheet in your hand to peg this plan out on the ground."
			revision++
			return TRUE
		return TRUE
	if (action == "load_preset")
		var/pcode = params["code"]
		if (!istext(pcode) || length(pcode) > K["max"])
			return TRUE
		var/datum/preset_plan = call(K["read"])(pcode)
		if (!preset_plan)
			return TRUE
		if (cached_plan && !isatom(cached_plan))
			qdel(cached_plan)
		cached_plan = preset_plan
		last_forecast = null
		status_text = "Preset loaded."
		revision++
		return TRUE
	if (action in list("update_state", "preview", "save"))
		if (action != "save")
			if (!isnull(last_preview) && world.time < last_preview + DESIGN_PLANNER_PREVIEW_GAP)
				return TRUE
			last_preview = world.time
		if (K["age"] && !draught_age_available(H, K["age"]))
			status_text = "Nobody in this age could build [design_code_kind_name(kind)]."
			revision++
			return TRUE
		var/datum/D = decode_submitted_plan(params)
		if (!D)
			status_text = "The drawing could not be read."
			revision++
			return TRUE
		if (cached_plan && !isatom(cached_plan))
			qdel(cached_plan)
		cached_plan = D
		last_forecast = null
		if (action == "save")
			call(sheet, K["take"])(D)
			sheet.on_saved(H)
			status_text = "Saved on the sheet."
		else
			status_text = "Checked."
		revision++
		return TRUE
	return TRUE

/// Opens the unified TGUI DesignPlanner for sheet and kind. Returns TRUE when opened via TGUI.
/obj/item/ship_draught/proc/open_design_planner_tgui(mob/living/human/H, kind, datum/start_plan = null)
	if (force_classic_designer)
		force_classic_designer = FALSE
		return FALSE
	if (!design_planner_tgui_enabled(H))
		return FALSE
	kind = uppertext("[kind]")
	var/list/K = draught_kinds[kind]
	if (!K)
		return FALSE
	H.retire_designer_sessions()
	var/list/open = design_planner_sessions()
	var/datum/design_planner_session/S = new
	SET_LAZY_ON(S, drawer, H)
	SET_LAZY_ON(S, sheet, src)
	S.kind = kind
	var/datum/loaded = null
	if (start_plan)
		var/start_code = start_plan:to_code()
		if (istext(start_code) && length(start_code) <= K["max"])
			loaded = call(K["read"])(start_code)
	if (!loaded)
		loaded = design_planner_default_plan(kind)
	if (kind == "HARBOR" && istype(loaded, /datum/harbor_plan))
		var/datum/harbor_plan/HP = loaded
		if (istype(start_plan, /datum/harbor_plan))
			HP.site = start_plan:site
			HP.heading = start_plan:heading
		else
			HP.site = isturf(H.loc) ? H.loc : null
			HP.heading = (H.dir in cardinal) ? H.dir : NORTH
	S.cached_plan = loaded
	open[H] = S
	if (kind == "SHIP")
		for (var/sprite in ship_designer_sprites)
			H << browse_rsc(ship_designer_sprites[sprite], sprite)
	S.open_window(H, K["title"], 1140, 760, S.build_data(H))
	return TRUE

/// Opens a read-only DesignPlanner slot preview for a gun blueprint.
/proc/design_planner_tgui_preview_gun(mob/living/human/H, obj/item/blueprint/gun/B)
	if (!istype(B) || !design_planner_tgui_enabled(H))
		return FALSE
	var/list/open = design_planner_sessions()
	var/datum/design_planner_session/old = open[H]
	if (old)
		qdel(old)
	var/datum/design_planner_session/S = new
	SET_LAZY_ON(S, drawer, H)
	SET_LAZY_ON(S, gun_bp, B)
	S.kind = "GUN"
	open[H] = S
	S.open_window(H, "Gun blueprint", 960, 680, S.build_data(H))
	return TRUE

/// Opens a read-only DesignPlanner slot preview for a modular furniture project.
/proc/design_planner_tgui_preview_furniture(mob/living/human/H, obj/item/furniture_project/F)
	if (!istype(F) || !design_planner_tgui_enabled(H))
		return FALSE
	var/list/open = design_planner_sessions()
	var/datum/design_planner_session/old = open[H]
	if (old)
		qdel(old)
	var/datum/design_planner_session/S = new
	SET_LAZY_ON(S, drawer, H)
	SET_LAZY_ON(S, furn_proj, F)
	S.kind = "FURNITURE"
	open[H] = S
	S.open_window(H, "Furniture project", 960, 680, S.build_data(H))
	return TRUE

/// Opens a read-only DesignPlanner slot preview for a modular computer chassis.
/proc/design_planner_tgui_preview_computer(mob/living/human/H, obj/structure/modular_computer/C)
	if (!istype(C) || !design_planner_tgui_enabled(H))
		return FALSE
	var/list/open = design_planner_sessions()
	var/datum/design_planner_session/old = open[H]
	if (old)
		qdel(old)
	var/datum/design_planner_session/S = new
	SET_LAZY_ON(S, drawer, H)
	SET_LAZY_ON(S, computer_obj, C)
	S.kind = "COMPUTER"
	open[H] = S
	S.open_window(H, C.name, 960, 680, S.build_data(H))
	return TRUE

#undef DESIGN_PLANNER_UI_KEY
#undef DESIGN_PLANNER_TEMPLATE
#undef DESIGN_PLANNER_MAX_PAYLOAD
#undef DESIGN_PLANNER_PREVIEW_GAP
#undef MECH_GRAPH_PAD_X
#undef MECH_GRAPH_PAD_Y
#undef MECH_GRAPH_STEP_X
#undef MECH_GRAPH_STEP_Y
