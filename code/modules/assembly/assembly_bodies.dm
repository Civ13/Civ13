// Civ13 Concrete Assembly Bodies and Cross-Domain Adapters (docs/assembly-core-civ13.md).
//
// Concrete /datum/assembly_body subtypes bridging Assembly Core to real Civ13 runtime systems:
//   - /datum/assembly_body/civ13_mobile_grid : arbitrary-polygon moving body bridging
//       craft_rigid_begin/settle, vehicle_offset, and turn_swing, with dirty-cached mass &
//       3D center-of-mass balance physics (turning tip factor, aircraft stall margin, ship
//       list angle and drag factor).
//   - /datum/assembly_body/civ13_static      : static building/fortification/rail/waterworks
//       body bridging C13HOUSE (/datum/house_plan) <-> C13ASM/2 blueprints, staged contractor
//       piece_plan compilation, structural load checks, and live blueprint-diff repair outlines.
//   - /datum/assembly_body/civ13_single_atom : 1-tile /datum/component/slot_host adapter
//       bridging modular furniture (/obj/structure/bed), modular computers
//       (/obj/structure/modular_computer), gun blueprints (C13GUN/1), and multi-part machines.

/// Factory returning the Civ13 concrete /datum/assembly_body matching body_kind.
/proc/civ13_assembly_body_for_kind(kind)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_body
#endif
	switch (kind)
		if (ASSEMBLY_BODY_MOBILE_GRID)
			return new /datum/assembly_body/civ13_mobile_grid
		if (ASSEMBLY_BODY_STATIC)
			return new /datum/assembly_body/civ13_static
		if (ASSEMBLY_BODY_SINGLE_ATOM)
			return new /datum/assembly_body/civ13_single_atom
	return assembly_body_for_kind(kind)

// ---------------------------------------------------------------------------
// Mobile Grid Body (arbitrary polygons, rigid moves, turn swings, 3D CoM balance physics)

/datum/assembly_body/civ13_mobile_grid
	parent_type = /datum/assembly_body/mobile_grid
	var/tmp/datum/vehicle_offset/offset_mover = null
	var/tmp/list/riders = null
	var/last_swing_time = 0
	var/moves_completed = 0
	var/turns_completed = 0

/datum/assembly_body/civ13_mobile_grid/Destroy(force = FALSE)
	if (offset_mover && !QDELETED(offset_mover))
		qdel(offset_mover)
	offset_mover = null
	riders = null
	return ..()

/// Attaches a /datum/vehicle_offset sub-tile mover bound to anchor atom A.
/datum/assembly_body/civ13_mobile_grid/proc/attach_vehicle_offset(atom/movable/anchor)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/vehicle_offset
#endif
	if (offset_mover && !QDELETED(offset_mover))
		qdel(offset_mover)
	if (!istype(anchor))
		offset_mover = null
		return null
	offset_mover = new /datum/vehicle_offset(anchor)
	if (islist(footprint_cells))
		for (var/ck in footprint_cells)
			var/atom/movable/M = footprint_cells[ck]
			if (istype(M) && !QDELETED(M))
				offset_mover.carry(M, TRUE)
	return offset_mover

/// Registers movable M to ride rigidly with this body during moves and turns.
/datum/assembly_body/civ13_mobile_grid/proc/add_rider(atom/movable/M)
	if (!istype(M) || QDELETED(M))
		return FALSE
	LAZYINITLIST(riders)
	if (!(M in riders))
		riders += M
	if (offset_mover && !QDELETED(offset_mover))
		offset_mover.carry(M, FALSE)
	return TRUE

/// Unregisters movable M from riding rigidly with this body.
/datum/assembly_body/civ13_mobile_grid/proc/remove_rider(atom/movable/M)
	if (riders)
		LAZYREMOVE(riders, M)

/datum/assembly_body/civ13_mobile_grid/rigid_carry(atom/movable/M)
	if (!istype(M) || QDELETED(M))
		return FALSE
	if (riders && (M in riders))
		return TRUE
	if (footprint_cells)
		for (var/ck in footprint_cells)
			if (footprint_cells[ck] == M)
				return TRUE
	return FALSE

/// Computes exact bounding geometry of this body's arbitrary cell polygon.
/// Returns list("min_lx", "max_lx", "min_ly", "max_ly", "span_x", "span_y",
/// "geometric_x", "geometric_y", "cell_count", "is_rectangular").
/datum/assembly_body/civ13_mobile_grid/proc/polygon_bounds()
	if (!assembly || QDELETED(assembly) || !islist(assembly.cells) || !assembly.cells.len)
		return list(
			"min_lx" = 0, "max_lx" = 0, "min_ly" = 0, "max_ly" = 0,
			"span_x" = 0, "span_y" = 0, "geometric_x" = 0, "geometric_y" = 0,
			"cell_count" = 0, "is_rectangular" = TRUE,
		)
	var/first = TRUE
	var/min_x = 0
	var/max_x = 0
	var/min_y = 0
	var/max_y = 0
	var/list/xy_seen = list()
	for (var/ck in assembly.cells)
		var/datum/assembly_cell/C = assembly.cells[ck]
		if (!C || QDELETED(C))
			continue
		if (first)
			min_x = C.lx
			max_x = C.lx
			min_y = C.ly
			max_y = C.ly
			first = FALSE
		else
			min_x = min(min_x, C.lx)
			max_x = max(max_x, C.lx)
			min_y = min(min_y, C.ly)
			max_y = max(max_y, C.ly)
		xy_seen["[C.lx],[C.ly]"] = TRUE
	var/span_x = (max_x - min_x) + 1
	var/span_y = (max_y - min_y) + 1
	var/rect_area = span_x * span_y
	return list(
		"min_lx" = min_x,
		"max_lx" = max_x,
		"min_ly" = min_y,
		"max_ly" = max_y,
		"span_x" = span_x,
		"span_y" = span_y,
		"geometric_x" = (min_x + max_x) / 2,
		"geometric_y" = (min_y + max_y) / 2,
		"cell_count" = xy_seen.len,
		"is_rectangular" = (xy_seen.len == rect_area) ? TRUE : FALSE,
	)

/// Computes runtime balance physics driven by dirty-cached total_mass() and 3D center_of_mass():
///   - turning_tip_factor  : ground-vehicle rollover risk in turns (higher with lateral or high CoM)
///   - aircraft_stall_margin : remaining lift/stability margin (drops with fore/aft or lateral CoG shift)
///   - ship_list_deg       : steady hull heel/list angle in degrees from lateral weight offset
///   - ship_drag_factor    : hydrodynamic drag multiplier from trim offset and heel
/datum/assembly_body/civ13_mobile_grid/proc/balance_metrics()
	if (!assembly || QDELETED(assembly))
		return list()
	var/mass = assembly.total_mass()
	var/list/com = assembly.center_of_mass()
	var/list/geo = polygon_bounds()
	var/lat = com["lx"] - geo["geometric_x"]
	var/lon = com["ly"] - geo["geometric_y"]
	var/vert = com["storey"]
	var/half_x = max(0.5, geo["span_x"] * 0.5)

	var/tip = clamp((abs(lat) / half_x) * 0.8 + max(0, vert) * 0.3, 0, 2)
	var/lift = assembly.capability_total("lift")
	var/lift_ratio = mass > 0 ? (lift / mass) : 0
	var/stall_margin = clamp(lift_ratio - abs(lon) * 0.18 - abs(lat) * 0.12 - max(0, vert) * 0.1, -1, 2)
	var/list_deg = clamp(lat * 14, -45, 45)
	var/drag_factor = 1 + abs(lon) * 0.12 + abs(list_deg) * 0.015

	return list(
		"mass" = round(mass, 0.01),
		"com_x" = round(com["lx"], 0.001),
		"com_y" = round(com["ly"], 0.001),
		"com_storey" = round(vert, 0.001),
		"geometric_x" = round(geo["geometric_x"], 0.001),
		"geometric_y" = round(geo["geometric_y"], 0.001),
		"lateral_offset" = round(lat, 0.001),
		"longitudinal_offset" = round(lon, 0.001),
		"turning_tip_factor" = round(tip, 0.001),
		"aircraft_stall_margin" = round(stall_margin, 0.001),
		"ship_list_deg" = round(list_deg, 0.01),
		"ship_drag_factor" = round(drag_factor, 0.001),
		"is_rectangular" = geo["is_rectangular"],
	)

/// Computes target turfs for every cell in the arbitrary polygon if origin moves to dest facing new_dir.
/datum/assembly_body/civ13_mobile_grid/proc/projected_turfs(turf/dest, facing = null)
	if (!isturf(dest) || !assembly || QDELETED(assembly))
		return null
	var/use_dir = isnum(facing) ? facing : dir
	var/list/out = list()
	for (var/ck in assembly.sorted_cell_keys())
		var/datum/assembly_cell/C = assembly.cells[ck]
		if (!C || QDELETED(C))
			continue
		var/list/rot = assembly_rotate_local(C.lx, C.ly, use_dir)
		var/tx = dest.x + rot[1]
		var/ty = dest.y + rot[2]
		if (tx < 1 || ty < 1 || tx > world.maxx || ty > world.maxy)
			return null
		var/turf/T = locate(tx, ty, dest.z)
		if (!T)
			return null
		out[ck] = T
	return out

/datum/assembly_body/civ13_mobile_grid/can_move_to(turf/dest, new_dir = null)
	if (!..())
		return FALSE
	var/list/proj = projected_turfs(dest, new_dir)
	return islist(proj) && proj.len > 0

/datum/assembly_body/civ13_mobile_grid/move_to(turf/dest, new_dir = null)
	if (!can_move_to(dest, new_dir))
		return FALSE
	var/use_dir = isnum(new_dir) ? new_dir : dir
	var/list/proj = projected_turfs(dest, use_dir)
	var/list/movers = list()
	if (islist(footprint_cells))
		for (var/ck in footprint_cells)
			var/atom/movable/M = footprint_cells[ck]
			if (istype(M) && !QDELETED(M))
				movers |= M
	if (islist(riders))
		for (var/atom/movable/R in riders.Copy())
			if (!QDELETED(R))
				movers |= R
			else
				riders -= R

	var/datum/assembly/civ13/C13 = assembly
	var/turf/old_origin = istype(C13) ? C13.origin : null
	var/dx = isturf(old_origin) ? (dest.x - old_origin.x) : 0
	var/dy = isturf(old_origin) ? (dest.y - old_origin.y) : 0

	var/list/carry = craft_rigid_begin(movers)
	if (islist(footprint_cells))
		for (var/ck in proj)
			var/atom/target = footprint_cells[ck]
			if (istype(target, /atom/movable) && !QDELETED(target))
				var/atom/movable/AM = target
				AM.forceMove(proj[ck])
				AM.set_dir(use_dir)
			else
				footprint_cells[ck] = proj[ck]
	if (islist(riders) && isturf(old_origin) && (dx || dy || use_dir != dir))
		for (var/atom/movable/R in riders)
			if (!QDELETED(R) && isturf(R.loc))
				var/list/loc_pt = assembly_unrotate_local(R.x - old_origin.x, R.y - old_origin.y, dir)
				var/list/rot_off = assembly_rotate_local(loc_pt[1], loc_pt[2], use_dir)
				var/turf/RT = locate(clamp(dest.x + rot_off[1], 1, world.maxx), clamp(dest.y + rot_off[2], 1, world.maxy), dest.z)
				if (RT)
					R.forceMove(RT)
	if (offset_mover && !QDELETED(offset_mover))
		offset_mover.snap()
	craft_rigid_settle(carry)

	dir = use_dir
	if (istype(C13))
		C13.origin = dest
		C13.dir = use_dir
	moves_completed++
	return TRUE

/datum/assembly_body/civ13_mobile_grid/turn_to(new_dir)
	if (!mobile || !isnum(new_dir) || !(new_dir in list(NORTH, SOUTH, EAST, WEST)))
		return FALSE
	var/datum/assembly/civ13/C13 = assembly
	var/list/geo = polygon_bounds()
	var/span = max(geo["span_x"], geo["span_y"], 1)
	last_swing_time = turn_swing_time(span)
	if (istype(C13) && isturf(C13.origin))
		if (!move_to(C13.origin, new_dir))
			return FALSE
	else
		dir = new_dir
		if (istype(C13))
			C13.dir = new_dir
	turns_completed++
	return TRUE

/datum/assembly_body/civ13_mobile_grid/describe()
	var/list/D = ..()
	D["polygon"] = polygon_bounds()
	D["balance"] = balance_metrics()
	D["moves"] = moves_completed
	D["turns"] = turns_completed
	D["last_swing_time"] = last_swing_time
	return D

// ---------------------------------------------------------------------------
// Static Building / Infrastructure Body (C13HOUSE bridge, staged piece_plan, load & diff)

/datum/assembly_body/civ13_static
	parent_type = /datum/assembly_body/static_body

/// Compiles this static assembly's blueprint into a Civ13 /datum/piece_plan for staged
/// contractor construction (compatible with piece_pay(), stage_progress(), and spent()).
/datum/assembly_body/civ13_static/proc/compile_contractor_piece_plan(list/cost_catalog = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/piece_plan
#endif
	if (!assembly || QDELETED(assembly))
		return null
	var/datum/assembly_blueprint/BP = assembly.survey_blueprint()
	if (!BP)
		return null
	var/datum/piece_plan/P = BP.to_piece_plan(islist(cost_catalog) ? cost_catalog : assembly_cost_catalog())
	qdel(BP)
	return P

/// Checks structural load across the static assembly: evaluates ASSEMBLY_BUS_LOAD balance AND
/// detects upper-storey cells (storey > 0) lacking a supporting cell directly beneath them.
/datum/assembly_body/civ13_static/proc/structural_load_report()
	var/list/unsupported = list()
	var/list/faults = list()
	if (!assembly || QDELETED(assembly))
		return list("supported" = TRUE, "overloaded" = FALSE, "unsupported_cells" = unsupported, "faults" = faults)
	for (var/ck in assembly.sorted_cell_keys())
		var/datum/assembly_cell/C = assembly.cells[ck]
		if (!C || QDELETED(C))
			continue
		if (C.storey > 0)
			var/below = assembly_cell_key(C.lx, C.ly, C.storey - 1)
			if (!assembly.cells[below])
				unsupported += ck
				faults += "unsupported_overhang:[ck]"
	var/overloaded = FALSE
	if (assembly.bus_graph && !QDELETED(assembly.bus_graph))
		var/list/lb = assembly.bus_graph.bus_balance(ASSEMBLY_BUS_LOAD)
		if (lb["total_demand"] > 0 && lb["served_demand"] < lb["total_demand"])
			overloaded = TRUE
			faults += "load_bus_deficit"
	return list(
		"supported" = (!unsupported.len && !overloaded) ? TRUE : FALSE,
		"overloaded" = overloaded,
		"unsupported_cells" = unsupported,
		"faults" = faults,
	)

/// Produces actionable contractor/repair outline entries from assembly.diff_against_blueprint().
/datum/assembly_body/civ13_static/proc/repair_outlines(datum/assembly_blueprint/expected = null)
	var/list/outlines = list()
	if (!assembly || QDELETED(assembly))
		return outlines
	var/list/diff = assembly.diff_against_blueprint(expected)
	var/list/summary = islist(diff) && islist(diff["summary"]) ? diff["summary"] : null
	if (!islist(diff) || (summary && summary["total"] == 0))
		return outlines
	for (var/ck in diff["missing_cells"])
		outlines += list(list("cell" = ck, "layer" = "cell", "action" = "rebuild"))
	for (var/ck in diff["extra_cells"])
		outlines += list(list("cell" = ck, "layer" = "cell", "action" = "clear"))
	for (var/list/d in diff["changed_bases"])
		outlines += list(list("cell" = d["cell"], "layer" = "base", "action" = "refit"))
	for (var/list/d in diff["missing_edges"])
		outlines += list(list("cell" = d["cell"], "layer" = "edge:[d["side"]]", "action" = "build_edge"))
	for (var/list/d in diff["changed_edges"])
		outlines += list(list("cell" = d["cell"], "layer" = "edge:[d["side"]]", "action" = "repair_edge"))
	for (var/list/d in diff["changed_roofs"])
		outlines += list(list("cell" = d["cell"], "layer" = "roof", "action" = "repair_roof"))
	for (var/list/d in diff["missing_slots"])
		outlines += list(list("cell" = d["cell"], "layer" = "slot:[d["slot"]]", "action" = "install_slot"))
	for (var/list/d in diff["extra_slots"])
		outlines += list(list("cell" = d["cell"], "layer" = "slot:[d["slot"]]", "action" = "remove_slot"))
	for (var/list/d in diff["damaged_buses"])
		outlines += list(list("cell" = d["id"], "layer" = "bus:[d["bus"]]", "action" = "repair_bus"))
	return outlines

/// Converts a Civ13 /datum/house_plan (C13HOUSE/1) into a canonical 3D /datum/assembly_blueprint.
/// Storey mapping: house cellar (s = 0) -> storey -1; ground floor (s = 1) -> storey 0; upper s -> s - 1.
/proc/assembly_blueprint_from_house_plan(datum/house_plan/H)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	if (!istype(H) || QDELETED(H))
		return null
	var/datum/assembly_blueprint/BP = assembly_blueprint_new(H.name, "building", ASSEMBLY_BODY_STATIC)
	BP.meta = list("source_format" = "C13HOUSE/1")
	if (islist(H.lofts) && H.lofts.len)
		BP.meta["lofts"] = H.lofts.Copy()
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		var/st = s - 1
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				var/raw = H.cell(s, x, y)
				if (!raw)
					continue
				var/fk = H.floor_key(s, x, y)
				var/pk = H.piece_key(s, x, y)
				var/rk = H.roof_key(s, x, y)
				var/furn = H.furniture_key(s, x, y)
				var/datum/assembly_cell_spec/C = BP.set_cell(x, y, st, fk ? "house_floor:[fk]" : "house_open", null, null, fk ? 40 : 10)
				C.meta = list("house_cell" = raw)
				if (pk)
					C.set_edge("N", "house_piece:[pk]", null, null, 10, 100, 20)
				if (rk)
					C.set_roof("house_roof:[rk]", null, null, 1, 20)
				if (furn)
					C.add_slot_part("furniture", "house_furniture:[furn]", null, null, 12, list("furnishing" = 1))
				var/ck = C.coord_key()
				if (st == 0)
					BP.add_bus_node(ASSEMBLY_BUS_LOAD, "col_[x]_[y]_0", 120, 0, ck)
				else if (st > 0)
					var/below_ck = assembly_cell_key(x, y, st - 1)
					BP.add_bus_node(ASSEMBLY_BUS_LOAD, "col_[x]_[y]_[st]", 0, 40, ck)
					if (BP.cells && BP.cells[below_ck])
						BP.add_bus_edge(ASSEMBLY_BUS_LOAD, "col_[x]_[y]_[st - 1]", "col_[x]_[y]_[st]", TRUE, 120, 0, list(below_ck, ck))
	return BP

/// Reconstructs a Civ13 /datum/house_plan from a static building /datum/assembly_blueprint
/// created by assembly_blueprint_from_house_plan().
/proc/house_plan_from_assembly_blueprint(datum/assembly_blueprint/BP)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/house_plan
#endif
	if (!istype(BP) || QDELETED(BP))
		return null
	var/datum/house_plan/H = new
	H.name = BP.name
	if (islist(BP.meta) && islist(BP.meta["lofts"]))
		for (var/ls in BP.meta["lofts"])
			H.set_loft(ls, TRUE)
	for (var/ck in BP.sorted_cell_keys())
		var/datum/assembly_cell_spec/C = BP.cells[ck]
		if (!C)
			continue
		var/s = C.storey + 1
		if (!H.in_grid(s, C.lx, C.ly))
			continue
		var/fk = null
		var/pk = null
		var/rk = null
		var/furn = null
		if (islist(C.meta) && istext(C.meta["house_cell"]))
			var/raw = C.meta["house_cell"]
			var/c1 = copytext(raw, 1, 2)
			var/c2 = copytext(raw, 2, 3)
			var/c3 = copytext(raw, 3, 4)
			var/c4 = length(raw) > 3 ? copytext(raw, 4, 5) : null
			fk = (c1 == "-") ? null : c1
			pk = (c2 == "-") ? null : c2
			rk = (c3 == "-") ? null : c3
			furn = c4
		H.set_cell(s, C.lx, C.ly, fk, pk, rk, furn)
	return H

// ---------------------------------------------------------------------------
// Single-Atom Slot Host Body (furniture, modular computers, gun blueprints, machines)

/datum/assembly_body/civ13_single_atom
	parent_type = /datum/assembly_body/single_atom

/// Attaches a /datum/component/slot_host directly to atom A and binds A as this body's host.
/datum/assembly_body/civ13_single_atom/proc/bind_host_slot_container(atom/A, list/caps = null, list/required = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/component/slot_host
#endif
	if (!istype(A) || QDELETED(A))
		return null
	bind_host(A)
	bind_cell("0,0,0", A)
	var/datum/component/slot_host/sh = A.GetComponent(/datum/component/slot_host)
	if (!sh || QDELETED(sh))
		sh = A.AddComponent(/datum/component/slot_host, caps, required)
	else
		if (islist(caps))
			for (var/st in caps)
				sh.set_slot_capacity(st, max(sh.slot_capacity(st), caps[st]))
		if (islist(required))
			for (var/st in required)
				sh.set_required_slot(st, required[st])
	return sh

/// Adapts a Civ13 modular furniture structure (/obj/structure/bed or chair/stool subtype) into
/// a 1-tile /datum/assembly/civ13 with typed upholstery slots.
/proc/assembly_from_modular_furniture(obj/structure/bed/F)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (!istype(F) || QDELETED(F))
		return null
	var/shape = F.modular_furniture_shape ? F.modular_furniture_shape : "Chair"
	var/datum/assembly_blueprint/BP = assembly_blueprint_new(F.name, "furniture", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.skin = F.furniture_finish ? F.furniture_finish : "Natural"
	BP.meta = list("shape" = shape, "finish" = BP.skin)
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "furniture_frame", "wood", BP.skin, 14)
	var/list/slot_names = furniture_upholstery_slots(shape)
	for (var/i in 1 to slot_names.len)
		var/sname = lowertext(slot_names[i])
		C.set_slot_capacity(sname, 1)
		var/rec = (i == 1) ? F.furniture_upholstery_a : F.furniture_upholstery_b
		if (rec)
			var/kind = furniture_upholstery_kind(rec)
			var/dye = furniture_upholstery_dye(rec)
			C.add_slot_part(sname, "upholstery_[sname]", kind, dye, 2, list("comfort" = 1), list("record" = rec))
	var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP)
	qdel(BP)
	var/datum/assembly_body/civ13_single_atom/SB = A?.body
	if (istype(SB))
		SB.bind_host(F)
		SB.bind_cell("0,0,0", F)
	return A

/// Adapts a Civ13 /obj/structure/modular_computer into a 1-tile /datum/assembly/civ13 mirroring
/// its slot capacities, installed /obj/item/computer_module parts, capabilities, and buses.
/proc/assembly_from_modular_computer(obj/structure/modular_computer/MC)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (!istype(MC) || QDELETED(MC))
		return null
	var/datum/assembly_blueprint/BP = assembly_blueprint_new(MC.name, "computer", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.skin = MC.base_icon
	BP.meta = list("os_id" = MC.os_id, "chassis_age" = MC.chassis_age)
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "computer_chassis", "steel", MC.base_icon, 28)
	var/list/slots = list(COMPUTER_SLOT_CPU, COMPUTER_SLOT_DRIVE, COMPUTER_SLOT_MEDIA, COMPUTER_SLOT_NET, COMPUTER_SLOT_EXPANSION, COMPUTER_SLOT_POWER)
	for (var/sl in slots)
		var/cap = MC.slot_capacity(sl)
		if (cap > 0)
			C.set_slot_capacity(sl, cap)
	for (var/obj/item/computer_module/M in MC.modules())
		var/list/mcaps = list()
		if (islist(M.capabilities))
			for (var/cap_k in M.capabilities)
				mcaps[cap_k] = 1
		C.add_slot_part(M.slot, "[M.type]", "electronics", null, 2, mcaps, list("name" = M.name))
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "chassis_psu", max(1, MC.powerneeded), 0, "0,0,0")
	BP.add_bus_node(ASSEMBLY_BUS_POWER, "chassis_board", 0, max(1, MC.powerneeded), "0,0,0")
	BP.add_bus_edge(ASSEMBLY_BUS_POWER, "chassis_psu", "chassis_board", TRUE, max(1, MC.powerneeded), 0, list("0,0,0"))
	var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP)
	qdel(BP)
	var/datum/assembly_body/civ13_single_atom/SB = A?.body
	if (istype(SB))
		SB.bind_host(MC)
		SB.bind_cell("0,0,0", MC)
	return A

/// Adapts a Civ13 gun blueprint code (C13GUN/1/...) into a 1-tile /datum/assembly/civ13.
/proc/assembly_from_gun_code(code)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	var/list/G = gun_design_from_code(code)
	if (!islist(G))
		return null
	var/datum/assembly_blueprint/BP = assembly_blueprint_new(G["name"], "gun", ASSEMBLY_BODY_SINGLE_ATOM)
	BP.skin = G["look"]
	BP.meta = list("caliber" = G["caliber"], "look" = G["look"], "source_format" = "C13GUN/1")
	var/datum/assembly_cell_spec/C = BP.set_cell(0, 0, 0, "gun_receiver_bed", "steel", G["look"], 3)
	C.set_slot_capacity("stock", 1)
	C.set_slot_capacity("receiver", 1)
	C.set_slot_capacity("feeding", 1)
	C.set_slot_capacity("barrel", 1)
	C.add_slot_part("stock", G["stock"], "wood", null, 1, list("stock" = 1))
	C.add_slot_part("receiver", G["receiver"], "steel", null, 1, list("receiver" = 1))
	C.add_slot_part("feeding", G["feeding"], "steel", null, 1, list("feeding" = 1))
	C.add_slot_part("barrel", G["barrel"], "steel", null, 1, list("barrel" = 1))
	var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP)
	qdel(BP)
	return A

/// Exports a gun-domain /datum/assembly back into a canonical Civ13 C13GUN/1/... design code.
/proc/gun_code_from_assembly(datum/assembly/A)
	if (!istype(A) || QDELETED(A) || A.domain != "gun")
		return null
	var/datum/assembly_cell/C = A.get_cell(0, 0, 0)
	if (!C || !C.slot_host || QDELETED(C.slot_host))
		return null
	var/list/want = list("stock", "receiver", "feeding", "barrel")
	var/list/fields = list(A.name ? A.name : "gun")
	for (var/st in want)
		var/list/parts = C.slot_host.parts_in(st)
		if (!islist(parts) || !parts.len)
			return null
		var/datum/P = parts[1]
		fields += P.assembly_part_id()
	var/cal = (islist(A.meta) && istext(A.meta["caliber"])) ? A.meta["caliber"] : null
	if (!cal)
		return null
	fields += cal
	var/look = (islist(A.meta) && istext(A.meta["look"])) ? A.meta["look"] : (A.skin ? A.skin : "-")
	fields += look
	var/list/out = list()
	for (var/f in fields)
		out += gun_code_field_out(f)
	return "C13GUN/1/[jointext(out, "/")]"
