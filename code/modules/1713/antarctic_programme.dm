// ============================================================
// Polar Analogue Programme (docs/antarctic-frontier-plan.md, part 3)
// ------------------------------------------------------------
// The subject that opens the space tech after 2026 can be studied only at a
// bench within reach of a working polar research station on Antarctica
// (antarctic_polar_station.dm). Unlike other big science there is no slower
// way without its facility: the location is the point. Once it is written in
// a book, the book travels like any other.
// Its first follow-on, Nuclear Thermal Propulsion, adds the nuclear thermal
// engine (piece "N") to the rocket planner (rocket_plan.dm), with an
// iridium-lined thrust chamber (antarctic_meteorite_working.dm).
// ============================================================

// Subjects that make no progress at all without their facility.
/proc/research_facility_required(node_id)
	return node_id == "polar_programme"

// Whether a facility structure counts right now (team_research.dm).
/proc/research_facility_working(obj/O)
	if (istype(O, /obj/structure/polar_station))
		var/obj/structure/polar_station/S = O
		return S.working()
	return TRUE

// Rocket pieces that need a research subject besides the rocket works' own.
/proc/rocket_piece_node(key)
	if (key == "N")
		return "nuclear_thermal"
	return null

// Why H cannot have plan D built, for pieces gated on a subject, or null.
/proc/rocket_plan_node_refusal(mob/living/human/H, datum/rocket_plan/D)
	if (!D)
		return null
	for (var/key in D.stack)
		var/node_id = rocket_piece_node(key)
		if (node_id && !research_node_known(H, node_id))
			var/datum/research_node/N = get_research_node(node_id)
			return "Building \a [rocket_plan_pieces()[key]["name"]] needs [N ? N.name : node_id] research."
	return null
