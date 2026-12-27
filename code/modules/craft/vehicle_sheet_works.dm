// ============================================================
// Building a vehicle sheet in a workshop (docs/vehicle-sheets.md)
// ------------------------------------------------------------
// A vehicle sheet can be built by hand around a clipped axis
// (vehicle_draught.dm), or handed to a press: use the sheet on the
// automobile workshop for a car, truck or tank drawn on a light or heavy
// axis, or on the aircraft hangar for a plane. The press reads the sheet's
// design checks and builds nothing from a sheet that fails them. It then
// makes every frame, wheel, track, engine, tank, seat, turret and hold the
// sheet draws from its stock and assembles them the way a hand builder
// would (vehicle_assembly.dm), front to the north, in the clear square
// northeast of the press. The vehicle leaves with empty tanks and a key,
// like every workshop vehicle, and can be taken apart like a hand-built one.
//
// What it costs is what the sheet's parts cost (vehicle_draught.dm costs()),
// with the corner wheels taken from the press's wheel stock in place of
// their steel, and 10 cable for the wiring. Only the corner movers are made:
// a vehicle fits no others.
// ============================================================

#define VEHICLE_SHEET_WORK_CABLE 10
// Steel a sheet press holds: a 5x5 tank with a big diesel and two turrets.
#define VEHICLE_SHEET_STOCK_STEEL 1000

// The axes of the sheets this press builds; none for presses with their own
// fixed models.
/// Returns the vehicle kinds this workshop can build from sheets.
/obj/structure/car_workshop/proc/sheet_axes()
	return list("car", "heavy")

/obj/structure/car_workshop/hangar/sheet_axes()
	return list("plane")

/obj/structure/car_workshop/shipyard/sheet_axes()
	return list()

/obj/structure/car_workshop/submarine_pen/sheet_axes()
	return list()

/obj/structure/car_workshop/rover_bay/sheet_axes()
	return list()

/obj/structure/car_workshop/extraction_private/sheet_axes()
	return list()

// The most of key a sheet press holds, so a big sheet can be paid for.
/// Returns the stock cap this workshop keeps for the material key.
/obj/structure/car_workshop/proc/sheet_stock_cap(key)
	if (!length(sheet_axes()))
		return 0
	return key == "steel" ? VEHICLE_SHEET_STOCK_STEEL : 0

// TRUE when I is a vehicle sheet this press should answer.
/// Returns TRUE when item I is a vehicle sheet this workshop can build from.
/obj/structure/car_workshop/proc/sheet_offered(obj/item/I)
	var/obj/item/ship_draught/S = I
	if (!istype(S))
		return FALSE
	// Submarine sheets are laid down piece by piece (vehicle_sheet_projects.dm).
	if (sub_sheets() && design_code_kind(S.draught_code) == "SUB")
		return TRUE
	return S.vehicle_draught_kind() && length(sheet_axes())

// What the press takes from its stock to build D.
/// Returns the material costs to build design D at this workshop.
/obj/structure/car_workshop/proc/sheet_costs(datum/vehicle_draught/D)
	. = D.costs()
	var/wheels = 0
	var/skipped_steel = 0
	for (var/key in D.cells)
		var/list/C = D.cells[key]
		if (!C[1] || !C[2])
			continue
		var/list/at = splittext(key, ",")
		var/list/M = vehicle_draught_movers[C[2]]
		var/list/M_cost = M ? M["cost"] : null
		var/steel = M_cost ? (M_cost["steel"] || 0) : 0
		if (!D.is_corner(text2num(at[1]), text2num(at[2])))
			skipped_steel += steel
		else if (C[2] == "W")
			wheels++
			skipped_steel += steel
	if (skipped_steel)
		.["steel"] = max(0, (.["steel"] || 0) - skipped_steel)
		if (!.["steel"])
			. -= "steel"
	if (wheels)
		.["wheels"] = wheels
	.["cable"] = (.["cable"] || 0) + VEHICLE_SHEET_WORK_CABLE

/// Returns the costs list as readable text.
/proc/vehicle_sheet_costs_text(list/costs)
	var/list/parts = list()
	for (var/key in costs)
		parts += "[costs[key]] [key]"
	return english_list(parts)

// Research a sheet needs beyond the press's own: a turret or tracks are
// armoured vehicles, as the works vehicles' tanks and carriers; a twin's
// wings are the later all-metal planes.
/// Returns the research nodes that draught D needs.
/proc/vehicle_sheet_nodes(datum/vehicle_draught/D)
	. = list()
	if (!D)
		return
	if (D.count_parts("U") || length(D.part_cells("K")) || D.has_armour_edges())
		. += "mechanized_war"
	if (D.plane() && D.width >= 5)
		. += aircraft_model_node("Twin-engine plane")
	// A store or fitting waits for the research of its hand recipe.
	for (var/key in D.store_cells())
		var/list/C = D.cells[key]
		var/list/P = vehicle_draught_parts[C[3]]
		if (P["node"])
			. |= P["node"]

/// Returns the names of research H still lacks to build design D.
/obj/structure/car_workshop/proc/sheet_missing_research(mob/living/human/H, datum/vehicle_draught/D)
	. = list()
	if ((istype(src, /obj/structure/car_workshop/practice) || istype(src, /obj/structure/car_workshop/hangar/practice)) && tutorial_workshop_access(H, src))
		return
	for (var/node_id in vehicle_sheet_nodes(D))
		if (node_id in required_nodes())
			continue
		if (!H || !map || !research_node_known(H, node_id))
			var/datum/research_node/N = get_research_node(node_id)
			. += N ? N.name : node_id

// The side of the square bay a sheet needs: its turning square.
/// Returns the bay size needed to build draught D.
/proc/vehicle_sheet_bay_size(datum/vehicle_draught/D)
	return D ? max(D.width, D.length) : 0

// TRUE when the size x size square northeast of the press is dry, open floor
// with nothing physical standing in it.
/// Returns TRUE when the build bay of the given size is empty and floored.
/obj/structure/car_workshop/proc/bay_clear(size)
	if (!size || !isturf(loc))
		return FALSE
	for (var/dx = 1, dx <= size, dx++)
		for (var/dy = 1, dy <= size, dy++)
			var/turf/T = locate(x + dx, y + dy, z)
			if (!bay_floor(T))
				return FALSE
			for (var/atom/movable/M in storey_contents(T, src))
				if (M.simulated)
					return FALSE
	return TRUE

// Why this press will not build D for H now, or null.
/// Returns the reason H cannot build design D here, or null if they can.
/obj/structure/car_workshop/proc/sheet_refusal(mob/living/human/H, datum/vehicle_draught/D)
	if (!D)
		return "The sheet cannot be read."
	if (!(D.axis in sheet_axes()))
		return "The [D.name] is [D.plane() ? "a plane" : "a land vehicle"]; \the [src] does not build those. Take it to an [D.plane() ? "aircraft hangar" : "automobile workshop"]."
	var/list/errors = D.problems()
	if (errors.len)
		var/list/first = list()
		for (var/i = 1, i <= min(errors.len, 3), i++)
			var/t = errors[i]
			if (copytext(t, -1) == ".")
				t = copytext(t, 1, -1)
			first += t
		return "The sheet's checks fail, so the press will not build it: [jointext(first, "; ")][errors.len > 3 ? "; and [errors.len - 3] more" : ""]. Fix the drawing first."
	var/list/research = sheet_missing_research(H, D)
	if (research.len)
		return "[english_list(research)] research [research.len == 1 ? "is" : "are"] required to build the [D.name]."
	if (project || sheet_project)
		return "Something is being built piece by piece in the bay. Finish or clear it first."
	var/size = vehicle_sheet_bay_size(D)
	if (!bay_clear(size))
		return "The [D.name] needs the [size]x[size] square northeast of the press clear: dry, open floor with nothing in it."
	// Its engines take metal machine parts from the builder, as at the engine maker.
	var/parts_refusal = machine_parts_refusal(H, engine_parts_total(D.engine_builds()), "The [D.name]'s engine")
	if (parts_refusal)
		return parts_refusal
	var/list/costs = sheet_costs(D)
	var/list/short = list()
	for (var/key in costs)
		if ((stock[key] || 0) < costs[key])
			short += "[costs[key] - (stock[key] || 0)] more [key]"
	if (short.len)
		return "The [D.name] costs [vehicle_sheet_costs_text(costs)]. The press needs [english_list(short)]."
	return null

// Using a vehicle sheet on the press: read it, say what it costs and build.
/// Has H build the vehicle on sheet S after confirming the cost. Returns the vehicle built, or null.
/obj/structure/car_workshop/proc/build_from_sheet(mob/living/human/H, obj/item/ship_draught/S)
	var/datum/vehicle_draught/D = S.vehicle_draught()
	var/refusal = sheet_refusal(H, D)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		qdel(D)
		return null
	var/size = vehicle_sheet_bay_size(D)
	var/choice = WWinput(H, "Build the [D.name], [D.width] by [D.length] tiles with its [D.cc]cc [D.engine_name()], for [vehicle_sheet_costs_text(sheet_costs(D))]? It will be built facing north in the clear [size]x[size] square northeast of the press, and leaves with empty tanks.", name, "Cancel", list("Build it", "Cancel"))
	if (choice != "Build it" || busy || !Adjacent(H) || !allowed(H) || S.loc != H)
		qdel(D)
		return null
	refusal = sheet_refusal(H, D)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		qdel(D)
		return null
	busy = TRUE
	powerneeded = 20
	if (!draw_cable_power())
		finish_work()
		to_chat(H, SPAN_WARNING("Connect an active cable supply with 20 available power."))
		qdel(D)
		return null
	var/completed = wait_for_assembly(H)
	if (QDELETED(src))
		qdel(D)
		return null
	var/obj/structure/vehicleparts/axis/A = null
	if (completed && Adjacent(H) && allowed(H) && draw_cable_power())
		refusal = sheet_refusal(H, D)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
		else
			var/result = build_sheet_vehicle(D)
			if (istext(result))
				to_chat(H, SPAN_WARNING("The press could not assemble the [D.name]: [result]."))
			else
				A = result
				take_machine_parts(H, engine_parts_total(D.engine_builds()))
				var/faction = faction_plan_finished_at(src, S.draught_code, H) // faction_plans.dm
				if (faction)
					map?.record_faction_vehicle(faction, A, H)
				to_chat(H, SPAN_NOTICE("The [D.name] is assembled in the bay. Fill its tank[length(D.tank_cells()) == 1 ? "" : "s"] with [english_list(vehicle_draught_engines[D.engine]["fuels"], and_text = " or ")] before [D.plane() ? "you fly it. Taxi it like a car; take off at full throttle along a runway, or press Climb first on open ground" : "you drive it"]."))
	finish_work()
	qdel(D)
	return A

// Makes D's parts in the bay and assembles them front to the north: the
// axis, or why it could not be done. Spends the stock only on success.
/// Builds the vehicle for design D in the bay. Returns a refusal text on failure.
/obj/structure/car_workshop/proc/build_sheet_vehicle(datum/vehicle_draught/D)
	var/size = vehicle_sheet_bay_size(D)
	if (!bay_clear(size))
		return "the bay is not clear"
	var/list/made = list()
	// Stores and fittings (key, turf) go inside the airframe once it stands.
	var/list/stores = list()
	var/turf/seat_turf = null
	var/list/A_spec = vehicle_draught_axes[D.axis]
	var/axis_path = A_spec["path"]
	var/obj/structure/vehicleparts/axis/A = null
	// Front row at the north edge of the bay, the left column at its west.
	for (var/row = 1, row <= D.length, row++)
		for (var/col = 1, col <= D.width, col++)
			var/list/C = D.cell(col, row)
			if (!C || !C[1])
				continue
			var/turf/T = locate(x + col, y + size - row + 1, z)
			if (!T)
				for (var/obj/O in made)
					qdel(O)
				return "the bay runs off the map"
			var/list/F = vehicle_draught_frames[C[1]]
			var/frame_path = F["path"]
			var/obj/structure/vehicleparts/frame/built_frame = new frame_path(T)
			if (D.edges && D.edges["[col],[row]"])
				vehicle_draught_apply_frame_edges(built_frame, D.edges["[col],[row]"], D.axis)
			made += built_frame
			if (!A)
				A = new axis_path(T)
				made += A
			if (C[2] && D.is_corner(col, row))
				var/list/M = vehicle_draught_movers[C[2]]
				var/mover_path = M["path"]
				made += new mover_path(T)
			var/list/part = C[3] ? vehicle_draught_parts[C[3]] : null
			if (part && (part["hung"] || part["fitted"]))
				stores += list(list(C[3], T))
			else if (C[3])
				made += make_sheet_part(D, C[3], T)
				if (C[3] == "D")
					seat_turf = T
	if (!A)
		return "the sheet has no frames"
	A.name = D.name
	A.vehicle_sheet_code = D.to_code()
	if (D.body_skin)
		A.body_make = D.body_skin
	A.new_number()
	for (var/obj/O in made)
		O.dir = NORTH
	var/result = A.assemble(NORTH)
	if (result)
		for (var/obj/O in made)
			if (!QDELETED(O))
				qdel(O)
		return result
	fit_sheet_stores(stores, seat_turf)
	if (!vehicle_key_service.issue_constructed(A, get_turf(src)))
		A.destroy_assembled_vehicle()
		return "could not issue a key for the vehicle"
	var/list/costs = sheet_costs(D)
	for (var/key in costs)
		stock[key] -= costs[key]
	stock["woolcloth"] = min(stock["woolcloth"] || 0, stock["cloth"])
	return A

// Hangs each store under its wing and fits each fitting inside its section,
// as a hand does who uses it on the section (fitting_attackby()). The
// ejection seat goes under the pilot. One with nowhere to go is left on its
// tile for the crew to fit.
/// Fits the stores (lists of part key and turf) of a newly assembled plane into its airframe.
/obj/structure/car_workshop/proc/fit_sheet_stores(list/stores, turf/seat_turf)
	for (var/list/entry in stores)
		var/list/spec = vehicle_draught_parts[entry[1]]
		var/turf/T = entry[2]
		var/path = spec["path"]
		var/turf/into = (entry[1] == "J" && seat_turf) ? seat_turf : T
		var/obj/structure/vehicleparts/frame/car/aircraft/F = locate() in into
		if (!F || (spec["hung"] && (!F.is_hardpoint() || length(F.hung_stores()))) || (locate(path) in F))
			new path(T)
			continue
		new path(F)

// The objects for part key on T, made as their makers make them.
/// Creates the part of design D at turf T. Returns a list of the objects made.
/obj/structure/car_workshop/proc/make_sheet_part(datum/vehicle_draught/D, part, turf/T)
	. = list()
	var/path = D.part_path(part)
	if (!path)
		return
	var/atom/movable/P = new path(T)
	. += P
	if (part == "E")
		var/obj/structure/engine/internal/E = P
		if (istype(E))
			E.enginesize = D.cc
			E.maxpower = initial(E.maxpower) * D.cc / 1000
			E.fuelefficiency = initial(E.fuelefficiency) * D.cc / 1000
			E.weight = 20 * D.cc / 1000
			E.name = "[D.cc]cc [initial(E.name)]"
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = P
	if (istype(tank) && tank.reagents)
		tank.reagents.clear_reagents()
	var/list/spec = vehicle_draught_parts[part]
	if (spec && spec["with"])
		for (var/with in spec["with"])
			. += new with(T)

#undef VEHICLE_SHEET_WORK_CABLE
#undef VEHICLE_SHEET_STOCK_STEEL
