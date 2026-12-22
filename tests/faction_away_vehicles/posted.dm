// Shared by plane_probe.dm and submarine_probe.dm: a worker builds one posted sheet
// at a workshop their faction built, out of sight of the stockpiles.
#include "../faction_away_building/common.dm"

/obj/structure/car_workshop/hangar/probe/draw_cable_power()
	return TRUE
/obj/structure/car_workshop/submarine_pen/probe/draw_cable_power()
	return TRUE
// A submarine has too many pieces to wait for each one here; the hangar keeps the real time.
/obj/structure/car_workshop/submarine_pen/probe/wait_for_piece(mob/living/human/H, atom/target)
	sleep(2)
	return Adjacent(H)

/proc/posted_p_run(code, path, key, list/nodes)
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = nodes.Copy()
	for (var/type in list(/obj/item/ship_draught, /obj/structure/vehicleparts/movement))
		var/node = get_recipe_node_req("[type]")
		if (node)
			W.known_recipe_nodes |= node
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_[key]_probe/"
	map.set_faction_work_mode("Eagles", "hauling", "nobody")

	// The plan has no workshop: one is asked for, not built.
	var/list/plan = map.add_faction_plan("Eagles", "veh-posted", "the posted one", code, 0, 0, 0)
	build_p_check(faction_works_for(code) == key, "the sheet is built at the [key] works")
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	var/list/need = idle.works_needed()
	build_p_check(need && need[1] == key && findtext(need[2], "the posted one"), "with no workshop for it, one is wanted: [json_encode(need)]")

	var/datum/piece_plan/sheet/sheet = sheet_project_plan_for(code)
	build_p_check(sheet && idle.planned_bay_size("C13WORKS/[key]") == sheet.size && !idle.planned_bay_size("C13WORKS/car"), "its bay would take a [sheet?.size]x[sheet?.size] vehicle")

	// Out of sight behind a wall, but built by the faction.
	var/obj/structure/car_workshop/press = new path(locate(5, 6, 1))
	new /obj/structure/cable(locate(4, 6, 1))
	build_p_check(!(press in idle.faction_presses()) && idle.works_needed(), "somebody else's workshop does not count")
	faction_works_built(W, press)
	build_p_check((press in idle.faction_presses()) && !idle.works_needed(), "their own does, wherever it stands")
	build_p_check(!away_work_start(W) && findtext(plan["note"], "Waiting for"), "nothing starts without the material: [plan["note"]]")
	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	for (var/list/pile in list(list(/obj/item/stack/material/steel, 13), list(/obj/item/stack/material/steel, 14), list(/obj/item/stack/material/steel, 15), list(/obj/item/stack/material/steel, 16)))
		build_p_stock(pile[1], 100, pile[2], 21)
	build_p_stock(/obj/item/stack/material/wood, 60, 13, 22)
	build_p_stock(/obj/item/stack/material/aluminium, 60, 14, 22)
	build_p_stock(/obj/item/stack/material/glass, 40, 15, 22)
	build_p_stock(/obj/item/stack/material/cloth, 40, 16, 22)
	build_p_stock(/obj/item/stack/cable_coil, 30, 14, 20)
	build_p_stock(/obj/item/stack/cable_coil, 30, 16, 20)
	build_p_stock(/obj/item/stack/material/iron, 40, 13, 21)
	for (var/i in 1 to 8)
		for (var/part in list(/obj/item/machine_part/shaft, /obj/item/machine_part/gear, /obj/item/machine_part/bearing, /obj/item/machine_part/spring))
			new part(locate(15, 20, 1), "steel")
	// Her engine takes many parts, one a trip: all but three of them lie where the worker stands at the pen.
	if (key == "submarine")
		for (var/i in 1 to 6)
			new /obj/item/machine_part/bearing(locate(5, 7, 1), "steel")
			if (i < 6)
				new /obj/item/machine_part/spring(locate(5, 7, 1), "steel")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker && worker.task == "vehicle", "with it, a member gets up to build: [plan["note"]]")
	if (!worker)
		return
	W.stat = CONSCIOUS
	var/deadline = world.time + 260 SECONDS
	while (world.time < deadline && W.away_worker && !worker.vehicles_built)
		worker.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		sleep(1)
	if (!worker.vehicles_built)
		world.log << "stuck: step [worker.works_step] want [worker.works_want] stock [worker.stock] project [press.sheet_project ? "on" : "off"] [press.project_done] [json_encode(press.project_needed())] note [plan["note"]]"
	build_p_check(worker.vehicles_built == 1 && plan["status"] == "done", "it is finished, and so is the plan")
	var/list/rows = map.faction_vehicles("Eagles")
	build_p_check(rows.len == 1 && rows[1]["builder"] == W.real_name, "it is in the faction's record")
	for (var/i in 1 to 20)
		worker.think()
		sleep(2)
	build_p_check(!press.sheet_project, "no second one is started")
