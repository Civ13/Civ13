// Native away rover probe, included by tests/ecology_spawning/run_linux.py, never by the
// game DME: a worker asks for a rover assembly bay for an ordered rover, builds the bay once
// it is ordered, fills it with what the rover costs, wheels included, and assembles it.
#include "until.dm"

var/rover_p_power = FALSE
/obj/structure/car_workshop/rover_bay/draw_cable_power()
	return rover_p_power
var/rover_p_bay
/obj/structure/car_workshop/rover_bay/New()
	..()
	if (loc)
		rover_p_bay = src

/proc/rover_p_bay_built()
	return !!rover_p_bay
/proc/rover_p_built()
	return length(map.faction_vehicles("Eagles"))
/proc/rover_p_waits(list/plan, text)
	return rover_p_built() || findtext(plan["note"], text)

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = list("surface_vehicles")
	for (var/type in list(/obj/structure/car_workshop/rover_bay, /obj/structure/vehicleparts/movement))
		var/node = get_recipe_node_req("[type]")
		if (node)
			W.known_recipe_nodes |= node
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_rover_probe/"
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/obj/structure/noticeboard/board = new(null)
	board.work_order_faction = "Eagles"
	var/mob/living/human/leader = map.custom_civs["Eagles"][4]
	build_p_check(!isnull(board.plans_order_rover(leader, "hover", 1)), "there is no such rover")
	build_p_check(isnull(board.plans_order_rover(leader, "sealed", 1)), "a leader orders a sealed rover")
	var/list/plan = map.faction_open_plans("Eagles")[1]
	build_p_check(plan["kind"] == "vehicle" && plan["name"] == "sealed rover" && faction_plan_sheet_name(plan) == "rover" && faction_works_for(plan["code"]) == "rover", "it stands on the board: [json_encode(plan)]")
	build_p_check(faction_plan_row_valid(plan) && !faction_plan_kind("C13ROVER/hover"), "and only a rover the bay builds is a plan")
	build_p_check(json_encode(faction_order_forms(TRUE)) && findtext(json_encode(faction_order_forms(TRUE)), "plan_rover"), "the board has a form for it")
	var/datum/agent_character/disconnect/away/idle = until_p_idle(W)
	var/list/need = idle.works_needed()
	build_p_check(need && need[1] == "rover", "with no bay, one is wanted: [json_encode(need)]")
	var/list/order = map.order_faction_works("Eagles", "rover", 1, TRUE, "Ada Reeve", "adareeve")
	build_p_check(islist(order) && !idle.works_needed(), "ordered, no other is asked for")
	for (var/x in 17 to 20)
		new /obj/structure/cable(locate(x, 12, 1))
	build_p_stock(/obj/item/stack/material/steel, 40, 14, 20)
	build_p_check(until_p(W, 60, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(rover_p_bay_built))), "a member builds the bay: [order["note"]] [until_p_state(W)]")
	var/obj/structure/car_workshop/rover_bay/R = rover_p_bay
	if (!R)
		return
	build_p_check(order["status"] == "done" && (R in idle.faction_presses()), "the order is done and the bay is the faction's, at [R.x],[R.y]")
	until_p(W, 30, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(rover_p_waits), plan, "Waiting for"))
	build_p_check(findtext(plan["note"], "74 steel") && !R.stock["steel"], "nothing is stocked before all of it is there, a steel for each wheel: [plan["note"]]")

	build_p_stock(/obj/item/stack/material/steel, 90, 13, 21)
	build_p_stock(/obj/item/stack/material/glass, 20, 14, 21)
	build_p_stock(/obj/item/stack/material/cloth, 20, 15, 21)
	build_p_stock(/obj/item/stack/cable_coil, 30, 16, 21)
	until_p(W, 150, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(rover_p_waits), plan, "20 power"))
	build_p_check(!rover_p_built() && findtext(plan["note"], "20 power"), "without power it waits: [plan["note"]] [until_p_state(W)]")
	var/list/costs = R.costs("Sealed rover")
	var/exact = TRUE
	for (var/key in costs)
		exact = exact && R.stock[key] == costs[key]
	build_p_check(exact, "the bay holds what it costs and no more: [json_encode(R.stock)] of [json_encode(costs)]")
	rover_p_power = TRUE
	until_p(W, 60, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(rover_p_built)))
	var/list/rows = map.faction_vehicles("Eagles")
	if (!rows.len)
		build_p_check(FALSE, "the rover is assembled: note [plan["note"]] [until_p_state(W)]")
		return
	var/obj/structure/vehicleparts/axis/car/rover_sealed/A = faction_vehicle_axis(rows[1])
	build_p_check(istype(A) && rows[1]["builder"] == W.real_name && A.battery_charge() > 400, "the rover is assembled with a charged battery and recorded: [json_encode(rows)]")
	if (!A)
		return
	build_p_check(plan["status"] == "done" && !R.busy && !R.stock["steel"], "its plan is done and the bay is free")
	until_p(W, 15, null)
	var/obj/item/vehicle_key/key
	for (var/obj/item/vehicle_key/K in world)
		if (K.vehicle_id == A.keyed_vehicle_id)
			key = K
	build_p_check(key && map.faction_stockpile_stored_at("Eagles", key.loc, 0), "its key lies in a stockpile: [key?.x],[key?.y]")
	build_p_check(rows.len == 1 && !map.faction_works_ordered("Eagles", "rover"), "no second rover or bay is started")
