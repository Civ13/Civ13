// ============================================================
// Building a sheet piece by piece in a press bay (docs/piece-projects.md,
// "From a sheet")
// ------------------------------------------------------------
// The slipway builds a ship's draught one real piece at a time
// (naval/slipway_draught.dm). The automobile workshop, the aircraft hangar
// and the submarine pen do the same with their sheets: hand a vehicle sheet
// or a submarine sheet to the press, choose "piece by piece", and a jig marks
// every tile of it in the bay. Anyone then brings the materials for the next
// piece to the press or to the jig; as soon as a piece is paid the press
// makes it and sets it in its place, so the bay holds the real frames,
// wheels, engine, seats or hull sections built so far.
//
// A car or plane goes frames first (back row to front), then its axis with
// the sheet clipped to it, then the corner wheels or tracks, the engine and
// its wiring, then every other part kind by kind and last its stores. A
// submarine goes hull sections first (stern to bow), then her controls with
// the sheet clipped and her stern tank, her diesel, then her fittings.
//
// When every piece is in, "Roll out" (or "Launch" at the pen) draws power
// like any assembly and assembles what stands in the bay the way a hand
// builder would (vehicle_assembly.dm, submarine_assembly.dm). If a piece has
// gone missing the assembly says what is wrong, and the builders can fit it
// by hand and try again. Abandoning gives back only what was paid towards the
// next piece, as at the slipway: what is built stays in the bay.
//
// The press saves the sheet's code (sheet_project) with the usual
// project_done and project_paid; the pieces are ordinary objects that save
// on their own, and the jig is rebuilt from the code after a load.
// ============================================================

#define SHEET_PROJECT_CABLE 10       // wiring, as a one-go sheet build
#define SUB_PEN_DIESEL_STEEL 20      // the pen's marine diesel
#define SUB_PEN_DIESEL_CABLE 10

/obj/structure/car_workshop
	var/sheet_project = null    // design code of the sheet being built piece by piece
	var/sheet_project_faction = null // the faction it is being built for, when away workers may build it
	var/tmp/datum/piece_plan/sheet/sheet_plan_cache

// A sheet as a piece plan. order[i] is the i-th piece: list(what, col, row,
// key), what being "frame", "axis", "mover", "part", "store", "wiring",
// "section", "controls", "diesel" or "fitting".
/datum/piece_plan/sheet
	var/code = ""
	var/kind = "car"            // "car" (any vehicle sheet) or "sub"
	var/size = 0                // the side of the bay square
	var/datum/draught           // the decoded sheet, kept for its parts
	var/list/order = list()
	var/list/frame_index = list() // "col,row" -> piece index of its frame or section
	var/axis_cell = null          // "col,row" of the axis or the controls

/datum/piece_plan/sheet/Destroy()
	if (draught)
		qdel(draught)
		draught = null
	return ..()

/datum/piece_plan/sheet/progress_text(done, list/paid)
	var/list/next = next_piece(done)
	if (!next)
		return null
	var/list/stage = stages[next[1]]
	return "Building the [name] from her sheet: [done] of [total_pieces()] pieces fitted. Stage [next[1]] of [stages.len], [stage["name"]]: the next [stage["verb"]] ([next[2]] of [stage["pieces"]]) needs [piece_cost_text(still_needed(done, paid))]."

/// Adds one stage of n pieces to plan P.
/datum/piece_plan/sheet/proc/add_stage(stage_name, n, list/cost, part, verb)
	if (n > 0)
		stages += list(list("name" = stage_name, "pieces" = n, "cost" = cost, "part" = part, "verb" = verb))

// ---- Plans ----

/// Returns the piece plan for vehicle sheet D, or null when D cannot be read. The plan keeps D.
/proc/vehicle_sheet_project_plan(datum/vehicle_draught/D, code)
	if (!D)
		return null
	var/datum/piece_plan/sheet/P = new
	P.name = D.name
	P.code = code
	P.kind = "car"
	P.draught = D
	P.size = vehicle_sheet_bay_size(D)
	// Every drawn cell from the back row to the front, left to right.
	var/list/keys = list()
	for (var/row = D.length, row >= 1, row--)
		for (var/col = 1, col <= D.width, col++)
			var/list/C = D.cell(col, row)
			if (C && C[1])
				keys += "[col],[row]"
	// The axis stands where a one-go build puts it: the first frame from the front.
	for (var/row = 1, row <= D.length && !P.axis_cell, row++)
		for (var/col = 1, col <= D.width, col++)
			var/list/C = D.cell(col, row)
			if (C && C[1])
				P.axis_cell = "[col],[row]"
				break
	for (var/frame in vehicle_draught_frames)
		var/list/F = vehicle_draught_frames[frame]
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[1] == frame)
				var/list/at = splittext(key, ",")
				P.order += list(list("frame", text2num(at[1]), text2num(at[2]), frame))
				P.frame_index[key] = P.order.len
				n++
		P.add_stage(slipway_draught_plural(F["name"]), n, F["cost"], "frames", F["name"])
	var/list/A = vehicle_draught_axes[D.axis]
	if (P.axis_cell)
		var/list/at = splittext(P.axis_cell, ",")
		P.order += list(list("axis", text2num(at[1]), text2num(at[2]), D.axis))
		P.add_stage(capitalize(A["name"]), 1, A["cost"], "axis", A["name"])
	// Only the corner movers are fitted; wheels come as wheels, as the
	// one-go build takes them from the wheel stock.
	for (var/mover in vehicle_draught_movers)
		var/list/M = vehicle_draught_movers[mover]
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			var/list/at = splittext(key, ",")
			if (C[2] == mover && D.is_corner(text2num(at[1]), text2num(at[2])))
				P.order += list(list("mover", text2num(at[1]), text2num(at[2]), mover))
				n++
		P.add_stage(slipway_draught_plural(M["name"]), n, mover == "W" ? list("wheels" = 1) : M["cost"], "wheels", M["name"])
	var/list/stores = list()
	for (var/part in vehicle_draught_parts)
		var/list/S = vehicle_draught_parts[part]
		var/store = S["hung"] || S["fitted"]
		if (store)
			stores += part
			continue
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[3] == part)
				var/list/at = splittext(key, ",")
				P.order += list(list("part", text2num(at[1]), text2num(at[2]), part))
				n++
		if (part == "E")
			P.add_stage("Engine", n, list("steel" = D.engine_steel()), "engine", D.part_name("E"))
			if (n)
				P.order += list(list("wiring", 0, 0, null))
				P.add_stage("Wiring", 1, list("cable" = SHEET_PROJECT_CABLE), "wiring", "wiring")
		else
			P.add_stage(slipway_draught_plural(S["name"]), n, S["cost"], "parts", S["name"])
	for (var/part in stores)
		var/list/S = vehicle_draught_parts[part]
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[3] == part)
				var/list/at = splittext(key, ",")
				P.order += list(list("store", text2num(at[1]), text2num(at[2]), part))
				n++
		P.add_stage(slipway_draught_plural(S["name"]), n, S["cost"], "stores", S["name"])
	if (length(D.edges))
		var/list/sides = list("front", "back", "left", "right")
		var/list/edge_groups = list(
			list("Body panels and doors", list("w", "d"), list("steel" = 1), "body", "body panel"),
			list("Glazed doors", list("x"), list("steel" = 1, "glass" = 1), "body", "glazed door"),
			list("Windows and windshields", list("g", "s"), list("glass" = 1), "windows", "window"),
			list("Armour plates", list("a", "f"), list("steel" = 2), "body", "armour plate"),
		)
		for (var/list/G in edge_groups)
			var/list/codes = G[2]
			var/n = 0
			for (var/key in keys)
				var/spec = D.edges[key]
				if (!spec)
					continue
				var/list/at = splittext(key, ",")
				for (var/i in 1 to 4)
					var/ch = copytext(spec, i, i + 1)
					if (ch in codes)
						P.order += list(list("edge", text2num(at[1]), text2num(at[2]), list(sides[i], ch)))
						n++
			P.add_stage(G[1], n, G[3], G[4], G[5])
	return P

/// Returns the piece plan for submarine sheet D, or null when D cannot be read. The plan keeps D.
/proc/sub_sheet_project_plan(datum/sub_draught/D, code)
	if (!D)
		return null
	var/datum/piece_plan/sheet/P = new
	P.name = D.name
	P.code = code
	P.kind = "sub"
	P.draught = D
	P.size = max(SUB_DRAUGHT_BEAM, D.length)
	// Her sections from the stern to the bow; the controls and the diesel
	// stand in the middle of her stern, as her plan puts the engine.
	var/list/keys = list()
	for (var/row = D.length, row >= 1, row--)
		for (var/col = 1, col <= SUB_DRAUGHT_BEAM, col++)
			keys += "[col],[row]"
	for (var/key in keys)
		var/list/at = splittext(key, ",")
		P.order += list(list("section", text2num(at[1]), text2num(at[2]), null))
		P.frame_index[key] = P.order.len
	P.add_stage("Hull sections", keys.len, list("steel" = 6), "frames", "hull section") // SUB_DRAUGHT_SECTION_STEEL
	var/stern_col = round((SUB_DRAUGHT_BEAM + 1) / 2)
	P.axis_cell = "[stern_col],[D.length]"
	P.order += list(list("controls", stern_col, D.length, null))
	P.add_stage("Controls", 1, sub_draught_fixed_cost.Copy(), "axis", "set of controls and stern tank")
	P.order += list(list("diesel", stern_col, D.length, null))
	P.add_stage("Diesel", 1, list("steel" = SUB_PEN_DIESEL_STEEL, "cable" = SUB_PEN_DIESEL_CABLE), "engine", "marine diesel")
	var/list/fittings = sub_draught_fittings_table()
	for (var/fitting in fittings)
		var/list/F = fittings[fitting]
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C && C[2] == fitting)
				var/list/at = splittext(key, ",")
				P.order += list(list("fitting", text2num(at[1]), text2num(at[2]), fitting))
				n++
		P.add_stage(slipway_draught_plural(F["name"]), n, F["cost"], "parts", F["name"])
	return P

/// Returns the piece plan for sheet code, or null when no press builds it.
/proc/sheet_project_plan_for(code)
	switch (design_code_kind(code))
		if ("CAR")
			return vehicle_sheet_project_plan(vehicle_draught_from_code(code), code)
		if ("SUB")
			return sub_sheet_project_plan(sub_draught_from_code(code), code)
	return null

// ---- The press ----

// TRUE when the press builds submarine sheets: the submarine pen.
/// Returns TRUE when this press builds submarine sheets.
/obj/structure/car_workshop/proc/sub_sheets()
	return FALSE

/obj/structure/car_workshop/submarine_pen/sub_sheets()
	return TRUE

// The ready-made sheets the press offers to lay down piece by piece:
// name -> design code. The pen's are the Scout and the Explorer.
/// Returns the ready-made sheets this press builds piece by piece, as name to design code.
/obj/structure/car_workshop/proc/sheet_project_examples()
	. = list()
	if (!sub_sheets())
		return
	for (var/datum/sub_draught/D in sub_draught_examples())
		.[D.name] = D.to_code()
		qdel(D)

/// Returns the plan of the sheet being built in the bay, or null.
/obj/structure/car_workshop/proc/sheet_project_plan()
	if (!sheet_project)
		return null
	if (sheet_plan_cache && sheet_plan_cache.code == sheet_project)
		return sheet_plan_cache
	if (sheet_plan_cache)
		qdel(sheet_plan_cache)
	sheet_plan_cache = sheet_project_plan_for(sheet_project)
	return sheet_plan_cache

// Where the sheet's cell lies in the bay. A vehicle stands front to the
// north with its left column at the west, as a one-go build; a submarine
// bow to the north, column 1 (her starboard side) to the east.
/// Returns the bay turf of sheet cell col, row for plan P.
/obj/structure/car_workshop/proc/sheet_cell_turf(datum/piece_plan/sheet/P, col, row)
	if (!P || !isturf(loc))
		return null
	if (P.kind == "sub")
		return locate(x + SUB_DRAUGHT_BEAM - col + 1, y + P.size - row + 1, z)
	return locate(x + col, y + P.size - row + 1, z)

// Why H could not lay down the sheet with code here now, or null.
/// Returns the reason H cannot start building the sheet with code here, or null.
/obj/structure/car_workshop/proc/sheet_project_refusal(mob/living/human/H, code)
	var/kind = design_code_kind(code)
	if (kind == "SUB" ? !sub_sheets() : (kind != "CAR" || !length(sheet_axes())))
		return "\The [src] does not build that sheet."
	if (project || sheet_project)
		return "Something is already being built in the bay. Finish or clear it first."
	if (H && !allowed(H))
		return requirement_text(H)
	var/datum/piece_plan/sheet/P = sheet_project_plan_for(code)
	if (!P)
		return "The sheet cannot be read."
	. = null
	if (P.kind == "sub")
		var/datum/sub_draught/S = P.draught
		var/list/errors = S.problems()
		if (errors.len)
			. = "The sheet's checks fail, so the press will not build her: [errors[1]]"
	else
		var/datum/vehicle_draught/D = P.draught
		if (!(D.axis in sheet_axes()))
			. = "The [D.name] is [D.plane() ? "a plane" : "a land vehicle"]; \the [src] does not build those. Take it to an [D.plane() ? "aircraft hangar" : "automobile workshop"]."
		else
			var/list/errors = D.problems()
			if (errors.len)
				. = "The sheet's checks fail, so the press will not build it: [errors[1]]"
			else
				var/list/research = sheet_missing_research(H, D)
				if (research.len)
					. = "[english_list(research)] research [research.len == 1 ? "is" : "are"] required to build the [D.name]."
	if (!. && !bay_clear(P.size))
		. = "The [P.name] needs the [P.size]x[P.size] square northeast of the press clear: [P.kind == "sub" ? "open deep sea" : "dry, open floor"] with nothing in it."
	qdel(P)

/// Has H lay down the sheet with code in the bay after confirming. Returns TRUE when it was laid down.
/obj/structure/car_workshop/proc/start_sheet_project(mob/living/human/H, code)
	var/refusal = sheet_project_refusal(H, code)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	var/datum/piece_plan/sheet/P = sheet_project_plan_for(code)
	var/text = "Lay down the [P.name] in the bay? It takes [P.total_pieces()] pieces: [piece_cost_text(P.total_cost())] in all. Anyone may bring them to \the [src] or to the jig[P.kind == "car" && P.total_cost()["wheels"] ? "; drag the wheels onto either" : ""]. Each piece is set in its place as soon as it is paid."
	qdel(P)
	if (WWinput(H, text, name, "No", list("Yes", "No")) != "Yes" || busy || !Adjacent(H))
		return FALSE
	refusal = sheet_project_refusal(H, code)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	lay_down_sheet(H, code)
	return TRUE

/// Sets up the jig for the sheet with code, for faction if given. The caller has checked sheet_project_refusal().
/obj/structure/car_workshop/proc/lay_down_sheet(mob/living/human/H, code, faction = null)
	sheet_project = code
	sheet_project_faction = faction
	project_done = 0
	project_paid = list()
	update_project_frames()
	if (faction_plan_laid_by(src, code, H)) // faction_plans.dm
		sheet_project_faction = H.civilization
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	log_game("[key_name(H)] laid down a [P?.name] from a sheet at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("The jig is set up for the [P?.name]. [project_status()]"))

// Using a sheet on the press: a vehicle sheet can still be built in one go
// from the stock; a submarine sheet is laid down piece by piece.
/// Has H choose how to build sheet S at this press.
/obj/structure/car_workshop/proc/offer_sheet(mob/living/human/H, obj/item/ship_draught/S)
	if (design_code_kind(S.draught_code) == "SUB")
		start_sheet_project(H, S.draught_code)
		return
	var/choice = WWinput(H, "Build this sheet now from the press's stock, or piece by piece in the bay, the way a slipway builds a ship?", name, "Cancel", list("Now, from the stock", "Piece by piece", "Cancel"))
	if (busy || !Adjacent(H) || S.loc != H)
		return
	if (choice == "Now, from the stock")
		build_from_sheet(H, S)
	else if (choice == "Piece by piece")
		start_sheet_project(H, S.draught_code)

// The engines piece number index of the sheet makes, each list(path, cc),
// for the machine parts its builder brings (engines.dm). Empty for any
// other piece.
/// Returns the engines piece index of the sheet being built makes.
/obj/structure/car_workshop/proc/sheet_piece_engines(index)
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	return P ? P.piece_engines(index) : list()

/// Returns the engines piece index makes, each list(path, cc).
/datum/piece_plan/sheet/proc/piece_engines(index)
	. = list()
	if (index < 1 || index > order.len)
		return
	var/list/entry = order[index]
	if (entry[1] == "diesel")
		var/obj/structure/engine/internal/E = /obj/structure/engine/internal/diesel/premade/submarine
		. += list(list(E, initial(E.enginesize)))
	else if ((entry[1] == "part" || entry[1] == "store") && entry[4] == "E")
		var/datum/vehicle_draught/D = draught
		if (istype(D))
			var/path = D.part_path("E")
			if (ispath(path, /obj/structure/engine/internal))
				. += list(list(path, D.cc))

// Sets piece number index of the sheet in its place in the bay.
/// Makes piece index of the sheet being built and sets it in the bay.
/obj/structure/car_workshop/proc/place_sheet_piece(index)
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	if (!P || index < 1 || index > P.order.len)
		return
	var/list/entry = P.order[index]
	var/what = entry[1]
	if (what == "wiring")
		return
	var/turf/T = sheet_cell_turf(P, entry[2], entry[3])
	if (!T)
		return
	var/list/made = list()
	switch (what)
		if ("frame")
			var/list/F = vehicle_draught_frames[entry[4]]
			var/path = F["path"]
			made += new path(T)
		if ("edge")
			var/obj/structure/vehicleparts/frame/built_frame = locate() in T
			var/datum/vehicle_draught/VD = P.draught
			var/list/edge_info = entry[4]
			if (built_frame && istype(VD) && islist(edge_info) && edge_info.len == 2)
				vehicle_draught_apply_frame_edge(built_frame, edge_info[1], edge_info[2], VD.axis)
				built_frame.update_icon()
		if ("axis")
			var/list/A = vehicle_draught_axes[entry[4]]
			var/path = A["path"]
			var/obj/structure/vehicleparts/axis/axis = new path(T)
			axis.vehicle_sheet_code = P.code
			axis.name = P.name
			var/datum/vehicle_draught/VD = P.draught
			if (istype(VD) && VD.body_skin)
				axis.body_make = VD.body_skin
			made += axis
		if ("mover")
			var/list/M = vehicle_draught_movers[entry[4]]
			var/path = M["path"]
			made += new path(T)
		if ("part", "store")
			made += make_sheet_part(P.draught, entry[4], T)
		if ("section")
			made += new /obj/structure/vehicleparts/frame/ship/steel/submarine/section(T)
		if ("controls")
			var/obj/structure/vehicleparts/axis/ship/submarine/controls/C = new(T)
			C.sheet_code = P.code
			C.name = P.name
			made += C
			var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank/tank = new(T)
			if (tank.reagents)
				tank.reagents.clear_reagents()
			made += tank
		if ("diesel")
			made += new /obj/structure/engine/internal/diesel/premade/submarine(T)
		if ("fitting")
			var/list/fittings = sub_draught_fittings_table()
			var/list/F = fittings[entry[4]]
			var/path = F["path"]
			made += new path(T)
	for (var/obj/O in made)
		O.dir = NORTH

// The axis or controls standing in the bay, or null when they are gone.
/// Returns the axis of the sheet being built, where the press set it, or null.
/obj/structure/car_workshop/proc/sheet_project_axis()
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	if (!P || !P.axis_cell)
		return null
	var/list/at = splittext(P.axis_cell, ",")
	var/turf/T = sheet_cell_turf(P, text2num(at[1]), text2num(at[2]))
	if (!T)
		return null
	for (var/obj/structure/vehicleparts/axis/A in T) // any storey: a hull or vehicle carries its whole tile
		if (P.kind == "sub" ? istype(A, /obj/structure/vehicleparts/axis/ship/submarine/controls) : A.vehicle_sheet_code == P.code)
			return A
	return null

// A plane's stores were set on their sections loose; once she stands they
// go inside, as a hand puts them (fit_sheet_stores()).
/// Fits the loose stores of the sheet just assembled into its airframe.
/obj/structure/car_workshop/proc/fit_sheet_project_stores(datum/piece_plan/sheet/P)
	var/datum/vehicle_draught/D = P.draught
	var/turf/seat_turf = null
	for (var/list/entry in P.order)
		if (entry[1] == "part" && entry[4] == "D")
			seat_turf = sheet_cell_turf(P, entry[2], entry[3])
	for (var/list/entry in P.order)
		if (entry[1] != "store")
			continue
		var/list/spec = vehicle_draught_parts[entry[4]]
		var/turf/T = sheet_cell_turf(P, entry[2], entry[3])
		var/path = D.part_path(entry[4])
		var/obj/item/store = T ? locate(path) in T : null // any storey: a hull or vehicle carries its whole tile
		if (!store)
			continue
		var/turf/into = (entry[4] == "J" && seat_turf) ? seat_turf : T
		var/obj/structure/vehicleparts/frame/car/aircraft/F = locate() in into
		if (!F || (spec["hung"] && (!F.is_hardpoint() || length(F.hung_stores()))) || (locate(path) in F))
			continue
		store.forceMove(F)

// The last piece is in: assemble what stands in the bay, as a hand builder
// would, and hand over the key.
/// Assembles the finished sheet in the bay for H. Returns the vehicle, or null.
/obj/structure/car_workshop/proc/roll_out_sheet_project(mob/living/human/H)
	if (busy || !project_finished())
		return null
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	var/code = sheet_project
	if (!sheet_project_axis())
		to_chat(H, SPAN_WARNING("The [P.kind == "sub" ? "controls" : "axis"] of the [P.name] [P.kind == "sub" ? "are" : "is"] gone from the bay. Set [P.kind == "sub" ? "them" : "it"] back on the frames, or build the rest by hand."))
		return null
	busy = TRUE
	powerneeded = 20
	if (!draw_cable_power())
		finish_work()
		update_project_frames()
		to_chat(H, SPAN_WARNING("Connect an active cable supply with 20 available power."))
		return null
	var/completed = wait_for_assembly(H)
	if (QDELETED(src))
		return null
	var/obj/structure/vehicleparts/axis/A = null
	if (completed && sheet_project == code && Adjacent(H) && allowed(H) && draw_cable_power())
		A = sheet_project_axis()
		if (A)
			A.name = P.name
			A.new_number()
			var/result = A.assemble(NORTH)
			if (result)
				to_chat(H, SPAN_WARNING("The press could not assemble the [P.name]: [result]. Fit what is missing by hand and try again."))
				A = null
			else
				if (P.kind == "car")
					fit_sheet_project_stores(P)
				faction_plan_finished_at(src, code, H)
				vehicle_key_service.issue_constructed(A, get_turf(src))
				map?.record_faction_vehicle(sheet_project_faction, A, H) // faction_vehicles.dm
				log_game("[key_name(H)] [P.kind == "sub" ? "launched" : "rolled out"] a [P.name] built piece by piece from a sheet at [x],[y],[z].")
				var/flies = FALSE
				if (P.kind == "car")
					var/datum/vehicle_draught/D = P.draught
					flies = D.plane()
				to_chat(H, SPAN_NOTICE(P.kind == "sub" ? "The [P.name] is launched. Fill her tank with diesel, then use the ballast and periscope station aboard to dive once you reach open ocean." : "The [P.name] is assembled in the bay. Fill its tank before you [flies ? "fly" : "drive"] it."))
				end_sheet_project()
	finish_work()
	if (!A && sheet_project)
		update_project_frames()
	return A

// Clears the sheet from the press; what is built stays in the bay.
/// Ends the sheet project and clears the jig.
/obj/structure/car_workshop/proc/end_sheet_project()
	sheet_project = null
	sheet_project_faction = null
	project_done = 0
	project_paid = list()
	if (sheet_plan_cache)
		qdel(sheet_plan_cache)
		sheet_plan_cache = null
	clear_project_frames()

// Gives up the sheet: what was paid towards the next piece is stacked by
// the press, and the pieces built stay standing in the bay. Returns what was
// given back.
/// Abandons the sheet being built and returns the refunded materials.
/obj/structure/car_workshop/proc/abandon_sheet_project()
	. = list()
	var/turf/refund_tile = get_turf(src)
	if (refund_tile && project_paid.len)
		var/list/paid = project_paid.Copy()
		var/wheels = paid["wheels"] || 0
		paid -= "wheels"
		. = piece_refund(paid, refund_tile)
		for (var/i in 1 to wheels)
			new /obj/structure/vehicleparts/movement(refund_tile)
		if (wheels)
			.["wheels"] = wheels
	end_sheet_project()

// The jig: a marker on every cell of the sheet whose frame or section is
// not in yet. It takes materials and wheels like the press.
/// Redraws the jig for the sheet being built.
/obj/structure/car_workshop/proc/update_sheet_frames()
	clear_project_frames()
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	if (!P || !isturf(loc))
		return
	for (var/key in P.frame_index)
		if (P.frame_index[key] <= project_done)
			continue
		var/list/at = splittext(key, ",")
		var/turf/T = sheet_cell_turf(P, text2num(at[1]), text2num(at[2]))
		if (!T)
			continue
		var/obj/structure/vehicle_project_part/F = new(T)
		SET_WEAK_ON(F, workshop, src)
		F.alpha = 110
		F.name = "jig of the [P.name]"
		project_frames += F

#undef SHEET_PROJECT_CABLE
#undef SUB_PEN_DIESEL_STEEL
#undef SUB_PEN_DIESEL_CABLE
