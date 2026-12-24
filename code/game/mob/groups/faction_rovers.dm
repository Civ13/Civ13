// Rovers ordered on the faction's work board (faction_plans.dm). A rover is put
// together at a rover assembly bay (space/surface_rovers.dm) from one of the bay's own
// models, not from a sheet: its plan's code is "C13ROVER/<key>", its kind "vehicle".
// A rover a member builds counts for the faction's order of its model and becomes one of
// its recorded vehicles (faction_vehicles.dm). Members working while away build ordered
// ones too (agent_control/faction_away_rovers.dm).

/// The rovers that can be ordered: key -> list(the bay's model, what it is for).
/proc/faction_rover_models()
	var/static/list/models
	if (!models)
		models = list(
			"open" = list("Open rover", "two people and a cargo bed, for land with air or people in suits"),
			"sealed" = list("Sealed rover", "a cabin with its own air"),
			"lodge" = list("Lodge rover", "a living cabin, air for days and a haul tank"))
	return models

/// The rover assembly bay's model that a plan's code orders, or null.
/proc/faction_rover_model(code)
	if (design_code_kind(code) != "ROVER")
		return null
	var/list/M = faction_rover_models()[copytext(code, findtext(code, "/") + 1)]
	return M ? M[1] : null

/// The code of a plan for the rover assembly bay's model, or null.
/proc/faction_rover_code(model)
	for (var/key in faction_rover_models())
		if (faction_rover_models()[key][1] == model)
			return "C13ROVER/[key]"
	return null

/// Posts an order for wanted rovers. Returns why not, or null once posted.
/obj/structure/noticeboard/proc/plans_order_rover(mob/living/human/H, key, wanted)
	var/list/M = faction_rover_models()[key]
	if (!M)
		return "Choose a rover to order."
	var/list/row = map.add_faction_plan(work_order_faction, "rover-[H.ckey]-[world.realtime]-[rand(1000, 9999)]", lowertext(M[1]), "C13ROVER/[key]", 0, 0, 0, wanted, map.can_manage_plans(H, work_order_faction), H.real_name, H.persistence_owner_ckey)
	if (!islist(row))
		return row
	map.announce_faction_plan(work_order_faction, row)
	return null

/// The board's form that orders a rover.
/proc/faction_rover_form(manager)
	var/list/models = list()
	for (var/key in faction_rover_models())
		models += list(panel_option(key, "[lowertext(faction_rover_models()[key][1])]: [faction_rover_models()[key][2]]"))
	return panel_form("Order a rover", "plan_rover", 1, list(
		panel_field("rover", "Rover", "open", "select", models),
		panel_field("wanted", "How many", 1)), manager ? "Order" : "Propose")

/// Hook (surface_rovers.dm): H put the rover of A together from model at bay. Counts it for the order of it and records it for that faction.
/proc/faction_rover_built(obj/structure/car_workshop/bay, model, obj/structure/vehicleparts/axis/A, mob/living/human/H)
	var/faction = faction_plan_finished_at(bay, faction_rover_code(model), H)
	if (faction)
		// The bay leaves the controller inside the body until the first drive; the record looks for it on the ground.
		A.loc = get_turf(A)
		map.record_faction_vehicle(faction, A, H)
