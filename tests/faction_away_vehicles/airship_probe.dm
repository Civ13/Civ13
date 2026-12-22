// Native away airship probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME: a worker fills the faction's airship yard for a posted airship, taking
// only what she costs, waits for power, and builds her.
#include "../faction_away_building/common.dm"

var/airship_p_power = FALSE
/obj/structure/car_workshop/airship_yard/probe/draw_cable_power()
	return airship_p_power

/proc/airship_p_until(mob/living/human/W, seconds, datum/callback/done)
	var/deadline = world.time + seconds SECONDS
	while (world.time < deadline && !done.Invoke())
		if (!W.away_worker)
			away_work_start(W)
		W.away_worker?.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		W.stat = CONSCIOUS
		sleep(1)
	return done.Invoke()

/proc/airship_p_built()
	return length(map.faction_vehicles("Eagles"))
/proc/airship_p_waits(list/plan)
	return airship_p_built() || findtext(plan["note"], "20 power")
/proc/airship_p_never()
	return FALSE
/proc/airship_p_filled(obj/structure/car_workshop/airship_yard/Y, datum/air_draught/D)
	var/list/costs = D.costs()
	for (var/key in costs)
		if ((Y.stock[key] || 0) < costs[key])
			return FALSE
	return TRUE
/proc/airship_p_count(type)
	. = 0
	for (var/obj/item/stack/S in world)
		if (istype(S, type) && isturf(S.loc))
			. += S.amount

/proc/build_p_checks()
	var/list/examples = air_draught_examples()
	var/datum/air_draught/D = examples[1]
	var/code = D.to_code()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = D.nodes()
	for (var/type in list(/obj/item/ship_draught, /obj/structure/car_workshop/airship_yard))
		var/node = get_recipe_node_req("[type]")
		if (node)
			W.known_recipe_nodes |= node
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/list/plan = map.add_faction_plan("Eagles", "air-posted", "the scout", code, 0, 0, 0)
	build_p_check(faction_works_for(code) == "airship", "an airship is built at the airship yard")
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	var/list/need = idle.works_needed()
	build_p_check(need && need[1] == "airship", "with no yard, one is wanted: [json_encode(need)]")
	build_p_check(idle.planned_bay_size("C13WORKS/airship") == max(D.width, D.length), "its site takes her length")

	var/obj/structure/car_workshop/airship_yard/probe/Y = new(locate(5, 6, 1))
	new /obj/structure/cable(locate(4, 6, 1))
	build_p_check(idle.works_needed(), "somebody else's yard does not count")
	faction_works_built(W, Y)
	build_p_check((Y in idle.faction_presses()) && !idle.works_needed(), "their own does")
	build_p_check(!away_work_start(W) && findtext(plan["note"], "Waiting for") && findtext(plan["note"], "cloth"), "nothing starts without the material: [plan["note"]]")

	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	build_p_stock(/obj/item/stack/material/wood, 60, 13, 22)
	build_p_stock(/obj/item/stack/material/cloth, 100, 16, 22)
	build_p_stock(/obj/item/stack/material/cloth, 100, 15, 22)
	build_p_stock(/obj/item/stack/material/steel, 100, 13, 21)
	var/list/parts = engine_parts_total(D.engine_builds())
	for (var/part in parts)
		for (var/i in 1 to parts[part])
			new part(locate(15, 20, 1), "steel")
	var/list/costs = D.costs()
	build_p_check(airship_p_until(W, 120, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(airship_p_filled), Y, D)), "a member fills the yard: [json_encode(Y.stock)] of [json_encode(costs)] [plan["note"]]")
	var/exact = TRUE
	for (var/key in costs)
		exact = exact && Y.stock[key] == costs[key]
	build_p_check(exact, "with what she costs and no more")
	airship_p_until(W, 150, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(airship_p_waits), plan))
	build_p_check(!airship_p_built() && findtext(plan["note"], "20 power"), "without power she waits: [plan["note"]]")

	airship_p_power = TRUE
	airship_p_until(W, 90, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(airship_p_built)))
	var/list/rows = map.faction_vehicles("Eagles")
	if (!rows.len)
		var/datum/agent_character/disconnect/away/worker = W.away_worker
		world.log << "stuck: task [worker?.task] step [worker?.works_step] want [worker?.works_want] stock [worker?.stock] yard [json_encode(Y.stock)] note [plan["note"]] at [W.x],[W.y]"
		return
	build_p_check(rows[1]["air"] && rows[1]["builder"] == W.real_name, "with power she is built and recorded: [json_encode(rows)]")
	var/obj/structure/airship_helm/helm = faction_airship_helm(rows[1])
	build_p_check(helm && helm.craft && helm.craft.anchored && helm.x > Y.x && helm.y > Y.y, "she lies in the yard's bay, held in place")
	build_p_check(plan["status"] == "done" && !Y.busy && !Y.laying_code, "her plan is done and the yard is free")
	var/left = 0
	for (var/obj/item/machine_part/P in world)
		if (P.loc)
			left++
	build_p_check(!left, "her engine took its parts ([left] left)")
	build_p_check(airship_p_count(/obj/item/stack/material/cloth) == 200 - costs["cloth"], "the rest of the cloth stays in the stockpiles ([airship_p_count(/obj/item/stack/material/cloth)])")
	airship_p_until(W, 6, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(airship_p_never)))
	build_p_check(rows.len == 1 && !Y.busy && !map.faction_works_ordered("Eagles", "airship"), "no second airship or yard is started")
