// Native away vehicle probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_vehicles.dm: with more logs lying in a
// far woodlot than hands can carry, a worker designs a truck, lays it down at the
// workshop, pays for every piece from the stockpiles, rolls it out and records it.
#include "../faction_away_building/common.dm"

// The press's cable is there; what flows in it is the power grid's own test.
/obj/structure/car_workshop/probe/draw_cable_power()
	return TRUE

/proc/veh_p_logs(count)
	for (var/i in 1 to count)
		new /obj/item/stack/material/wood(locate(26 + (i % 4), 2 + (round(i / 4) % 6), 1), 20, FALSE) // apart, not merged into one stack

/proc/build_p_checks()
	// The design by itself: it must hold for loads and distances of every kind.
	map.ordinal_age = 6
	for (var/list/case in list(list(20, 40, 60), list(45, 100, 80), list(60, 400, 160), list(80, 1500, 200)))
		var/list/need = list("goods" = case[1], "far" = case[2], "weight" = case[3])
		var/datum/vehicle_draught/D = away_truck_design(need, list("gasoline", "diesel"))
		build_p_check(D && !length(D.problems()), "a truck is found for [json_encode(case)]: [D ? "[D.cc]cc [D.engine] on a [D.axis] axis, [D.costs()["steel"]] steel" : "none"]")
		if (!D)
			continue
		build_p_check(D.move_limit() >= away_truck_loaded(D, case[3]) * 1.25, "it pulls [round(D.move_limit())] against [round(away_truck_loaded(D, case[3]))] loaded")
		build_p_check(away_truck_range(D) >= case[2] * 6, "its tank lasts three trips: [round(away_truck_range(D))] tiles")
		build_p_check(D.count_parts("H") == min(3, max(1, -round(-case[1] / 20))), "it has a hold for every twenty loads, three at most")
	build_p_check(!away_truck_design(list("goods" = 20, "far" = 40, "weight" = 60), list("ethanol_x")), "no truck without a fuel to run it on")

	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = list("automobiles", "electricity")
	for (var/path in list(/obj/item/ship_draught, /obj/structure/vehicleparts/movement))
		var/node = get_recipe_node_req("[path]")
		if (node)
			W.known_recipe_nodes |= node
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_vehicle_probe/"
	var/datum/vehicle_draught/posted = vehicle_draught_from_rows("field car", "car", "gasoline", 2000, list("sWE sWT", "s.D s.C", "sW. sW."))
	var/posted_code = posted.to_code()
	map.set_faction_work_mode("Eagles", "hauling", "nobody") // only the truck is tried here
	map.add_faction_stockpile("Eagles", "Timber", "woodlot", 26, 2, 1, 4, 6)
	var/obj/structure/car_workshop/probe/press = new(locate(6, 22, 1))
	var/obj/structure/cable/C = new(locate(5, 23, 1))
	build_p_check(C && press, "a press with a cable stands in sight of the stockpile")
	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	for (var/x in 13 to 16)
		build_p_stock(/obj/item/stack/material/steel, 60, x, 21)
	build_p_stock(/obj/item/stack/cable_coil, 20, 14, 20)
	for (var/list/part in list(list(/obj/item/machine_part/shaft, 1), list(/obj/item/machine_part/gear, 1), list(/obj/item/machine_part/bearing, 2), list(/obj/item/machine_part/spring, 2)))
		for (var/i in 1 to part[2])
			var/path = part[1]
			new path(locate(15, 20, 1), "steel")

	veh_p_logs(10)
	build_p_check(!away_truck_need("Eagles", 1), "ten loads are carried by hand")
	veh_p_logs(30)
	if (processes?.away_work)
		processes.away_work.looked = list()
	var/list/need = away_truck_need("Eagles", 1)
	build_p_check(need, "forty loads far off want a truck: [json_encode(need)]")
	build_p_check(!away_work_start(W), "but nothing is laid down while there is no fuel for it")
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new(locate(16, 20, 1))
	B.reagents.clear_reagents()
	B.reagents.add_reagent("diesel", 150)
	map.set_faction_work_mode("Eagles", "vehicles", "nobody")
	build_p_check(!away_work_start(W), "nor when the work details say nobody builds vehicles")
	map.set_faction_work_mode("Eagles", "vehicles", "everybody")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker && worker.task == "vehicle" && worker.works_step == "sheet", "then a member gets up to draw one")
	if (worker)
		build_p_check(findtext(worker.works_code, "supply_truck"), "it is a truck of their own while nothing is posted")
		map.add_faction_plan("Eagles", "veh-paused", "field car", posted_code, press.x, press.y, 1)
		build_p_check(worker.wanted_design(press) == posted_code, "a vehicle plan posted for this workshop comes first")
		map.claim_faction_plan("Eagles", "veh-paused", "someoneelse", "Cy Weaver")
		build_p_check(worker.wanted_design(press) != posted_code, "but not one another member is building")
		var/list/rows = map.faction_plans("Eagles")
		rows.Cut()
		map.add_faction_plan("Eagles", "veh-truck", "supply truck", worker.works_code, press.x, press.y, 1)
	W.stat = CONSCIOUS
	if (!worker)
		return
	var/deadline = world.time + 240 SECONDS
	while (world.time < deadline && W.away_worker && !worker.vehicles_built)
		worker.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		sleep(2)
	if (!worker.vehicles_built)
		world.log << "stuck: step [worker.works_step] want [worker.works_want] stock [worker.stock] project [press.sheet_project] [press.project_done] [json_encode(press.project_needed())]"
	build_p_check(worker.vehicles_built == 1, "the truck rolls out")
	var/list/rows = map.faction_vehicles("Eagles")
	var/list/plan_row = map.faction_plan("Eagles", "veh-truck")
	build_p_check(plan_row && plan_row["built"] == 1 && !map.faction_open_plans("Eagles").len, "and the plan posted for it is finished")
	build_p_check(rows.len == 1 && rows[1]["builder"] == W.real_name, "it is in the faction's record: [json_encode(rows)]")
	if (!rows.len)
		return
	var/obj/structure/vehicleparts/axis/A = faction_vehicle_axis(rows[1], press)
	build_p_check(A && A.engine && A.wheel && A.engine.fueltank, "with an engine, a wheel to steer and a tank")
	build_p_check(away_truck_owned("Eagles", 1), "the faction owns a truck now")
	build_p_check(!press.sheet_project && !press.sheet_project_faction, "the bay is free again")
	build_p_until_idle(W, 40 SECONDS)
	var/obj/item/vehicle_key/K
	for (var/obj/item/vehicle_key/found in world)
		K = found
	build_p_check(K && K.matches(A) && isturf(K.loc) && map.faction_stockpile_stored_at("Eagles", K.loc, 0), "its key lies in a stockpile: [K ? "[K.loc] at [K.x],[K.y]" : "no key"]")
	build_p_check(!press.sheet_project, "and no second truck is started")
