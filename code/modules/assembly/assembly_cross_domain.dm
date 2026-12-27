// Civ13 Assembly Core cross-domain hooks (docs/assembly-core-civ13.md,
// docs/house-plans.md, docs/piece-projects.md, docs/craft-core.md).
//
// Wires the older domain codecs onto the Assembly Core without changing how they
// save:
//   - C13HOUSE/1 house plans: a staged contractor /datum/piece_plan with real house
//     part costs, one canonical survey code, and blueprint-diff repair outlines.
//   - Modular furniture and modular computers: state read back from, and applied to,
//     the civ13_single_atom slot host (the codecs and saved vars stay as they were).
//
// No tables are copied: house part costs come straight from house_plan_pieces(),
// house_plan_floors(), house_plan_roofs() and house_plan_furniture().

/// Rounds a per-part cost list up to whole materials (a piece plan pays in whole stacks).
/proc/assembly_house_whole_cost(list/cost)
	var/list/out = list()
	if (!islist(cost))
		return out
	for (var/material in cost)
		var/n = CEILING(cost[material], 1)
		if (n > 0)
			out[material] = n
	return out

/// Cost entries for every house part, keyed by assembly layer exactly as
/// assembly_blueprint_from_house_plan() names its parts.
/proc/assembly_house_cost_catalog()
	var/static/list/catalog
	if (catalog)
		return catalog
	catalog = list()
	var/list/floors = house_plan_floors()
	for (var/key in floors)
		var/list/cost = assembly_house_whole_cost(floors[key]["cost"])
		if (cost.len)
			catalog["base:house_floor:[key]"] = cost
	var/list/pieces = house_plan_pieces()
	for (var/key in pieces)
		var/list/cost = assembly_house_whole_cost(pieces[key]["cost"])
		if (cost.len)
			catalog["edge:house_piece:[key]"] = cost
	var/list/roofs = house_plan_roofs()
	for (var/key in roofs)
		var/list/cost = assembly_house_whole_cost(roofs[key]["cost"])
		if (cost.len)
			catalog["roof:house_roof:[key]"] = cost
	var/list/furniture = house_plan_furniture()
	for (var/key in furniture)
		var/list/cost = assembly_house_whole_cost(furniture[key]["cost"])
		if (cost.len)
			catalog["slot:house_furniture:[key]"] = cost
	return catalog

/// The vehicle and machine catalog plus the house part costs.
/proc/assembly_house_staged_catalog()
	var/static/list/merged
	if (merged)
		return merged
	merged = list()
	var/list/base = assembly_cost_catalog()
	for (var/key in base)
		merged[key] = base[key]
	var/list/houses = assembly_house_cost_catalog()
	for (var/key in houses)
		merged[key] = houses[key]
	return merged

/// Returns this plan as a canonical C13ASM/2 blueprint, or null.
/datum/house_plan/proc/to_assembly_blueprint()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly_blueprint
#endif
	return assembly_blueprint_from_house_plan(src)

/// Returns the staged contractor /datum/piece_plan for this plan (floors, walls and
/// pieces, roofs, furnishings), costed from the house part tables.
/datum/house_plan/proc/staged_piece_plan()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/piece_plan
#endif
	var/datum/assembly_blueprint/BP = assembly_blueprint_from_house_plan(src)
	if (!BP)
		return null
	var/datum/piece_plan/P = BP.to_piece_plan(assembly_house_staged_catalog())
	qdel(BP)
	return P

/// Returns the canonical C13ASM/2 survey code of this plan. A house built by a
/// contractor in one go and one raised piece by piece give the same code once they
/// draw the same plan, because both pass through this one survey.
/datum/house_plan/proc/survey_code()
	var/datum/assembly_blueprint/BP = assembly_blueprint_from_house_plan(src)
	if (!BP)
		return null
	var/datum/assembly/civ13/A = civ13_assembly_instantiate(BP)
	qdel(BP)
	if (!A)
		return null
	var/datum/assembly_blueprint/S = assembly_survey(A)
	var/code = assembly_codec_encode(S)
	qdel(S)
	qdel(A)
	return code

/// Returns a plan holding only storey s of D, so a trace of one storey can be judged
/// against the matching storey of the design.
/proc/house_plan_storey_slice(datum/house_plan/D, s)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/house_plan
#endif
	if (!istype(D))
		return null
	var/datum/house_plan/slice = new
	slice.name = D.name
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (!D.cell(s, x, y))
				continue
			slice.set_cell(s, x, y, D.floor_key(s, x, y), D.piece_key(s, x, y), D.roof_key(s, x, y), D.furniture_key(s, x, y))
	return slice

/// Returns the repair outlines (rebuild, clear, refit, build_edge, repair_roof, ...) that
/// turn the built plan into the expected plan, through the civ13_static body.
/proc/house_plan_repair_outlines(datum/house_plan/built, datum/house_plan/expected)
	var/list/outlines = list()
	if (!istype(built) || !istype(expected))
		return outlines
	var/datum/assembly_blueprint/EBP = assembly_blueprint_from_house_plan(expected)
	var/datum/assembly_blueprint/BBP = assembly_blueprint_from_house_plan(built)
	if (EBP && BBP)
		var/datum/assembly/civ13/A = civ13_assembly_instantiate(BBP)
		var/datum/assembly_body/civ13_static/SB = A?.body
		if (istype(SB))
			outlines = SB.repair_outlines(EBP)
		qdel(A)
	qdel(EBP)
	qdel(BBP)
	return outlines

/// Traces storey s of the building standing round start (house_plan_trace()) and returns
/// the repair outlines against the same storey of expected. origin_x, origin_y are the
/// plan's tile 0,0 on the map.
/proc/house_plan_world_repair_outlines(datum/house_plan/expected, s, turf/start, origin_x, origin_y)
	if (!istype(expected) || !start)
		return list()
	var/datum/house_plan/traced = new
	traced.name = expected.name
	house_plan_trace(traced, s, start, origin_x, origin_y)
	var/datum/house_plan/want = house_plan_storey_slice(expected, s)
	var/list/outlines = house_plan_repair_outlines(traced, want)
	qdel(traced)
	qdel(want)
	return outlines

// ---------------------------------------------------------------------------
// Modular furniture and modular computers (civ13_single_atom)

/// Reads the saved furniture vars back from a furniture assembly (from
/// assembly_from_modular_furniture(), or decoded from its C13ASM/2 code):
/// list("shape", "finish", "upholstery_a", "upholstery_b"), or null.
/proc/assembly_furniture_state(datum/assembly/A)
	if (!istype(A) || QDELETED(A) || A.domain != "furniture")
		return null
	var/datum/assembly_blueprint/BP = assembly_survey(A)
	if (!BP)
		return null
	var/list/state = list("shape" = null, "finish" = null, "upholstery_a" = null, "upholstery_b" = null)
	if (islist(BP.meta))
		state["shape"] = BP.meta["shape"]
		state["finish"] = BP.meta["finish"]
	var/datum/assembly_cell_spec/C = BP.cells ? BP.cells["0,0,0"] : null
	if (C && islist(C.slots))
		var/list/names = furniture_upholstery_slots(state["shape"] ? state["shape"] : "Chair")
		for (var/list/se in C.slots)
			if (!islist(se) || !islist(se["meta"]))
				continue
			var/rec = se["meta"]["record"]
			for (var/i in 1 to names.len)
				if (lowertext(names[i]) == se["slot"])
					state[i == 1 ? "upholstery_a" : "upholstery_b"] = rec
	qdel(BP)
	return state

/// Writes a state from assembly_furniture_state() onto F's saved vars and returns TRUE.
/// Only the vars a furniture project sets are touched, so saves keep their shape.
/proc/modular_furniture_apply_state(obj/structure/bed/F, list/state)
	if (!istype(F) || QDELETED(F) || !islist(state))
		return FALSE
	F.modular_furniture_shape = state["shape"]
	F.furniture_finish = state["finish"]
	F.furniture_upholstery_a = state["upholstery_a"]
	F.furniture_upholstery_b = state["upholstery_b"]
	return TRUE

/// Returns the sorted "slot|type" lines of the modules fitted to computer MC.
/proc/modular_computer_manifest(obj/structure/modular_computer/MC)
	var/list/lines = list()
	if (!istype(MC) || QDELETED(MC))
		return lines
	for (var/obj/item/computer_module/M in MC.modules())
		lines += "[M.slot]|[M.type]"
	return assembly_sort_texts(lines)

/// Returns the same manifest from a computer assembly (or its decoded code).
/proc/assembly_computer_manifest(datum/assembly/A)
	var/list/lines = list()
	if (!istype(A) || QDELETED(A) || A.domain != "computer")
		return lines
	var/datum/assembly_blueprint/BP = assembly_survey(A)
	var/datum/assembly_cell_spec/C = BP?.cells ? BP.cells["0,0,0"] : null
	if (C && islist(C.slots))
		for (var/list/se in C.slots)
			if (islist(se))
				lines += "[se["slot"]]|[se["part"]]"
	qdel(BP)
	return assembly_sort_texts(lines)
