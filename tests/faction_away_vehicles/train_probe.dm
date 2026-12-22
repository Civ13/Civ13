// Native away train probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME: a worker proposes a rail works for a posted train, builds it beside the
// track once it is approved, fills it with only what the train costs and builds her,
// but not over somebody standing on the track.
#include "../faction_away_building/common.dm"

/proc/train_p_until(mob/living/human/W, seconds, datum/callback/done)
	var/deadline = world.time + seconds SECONDS
	while (world.time < deadline && !done.Invoke())
		if (!W.away_worker)
			away_work_start(W)
		var/datum/agent_character/disconnect/away/worker = W.away_worker
		if (worker)
			worker.think()
			if (!worker.busy)
				worker.next_works_look = 0
				worker.next_order_look = 0
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		W.stat = CONSCIOUS
		sleep(1)
	return done.Invoke()

/proc/train_p_works()
	for (var/obj/structure/rail_works/R in world)
		if (R.loc)
			return R
/proc/train_p_stands()
	return !!train_p_works()
/proc/train_p_built()
	return length(map.faction_vehicles("Eagles"))
/proc/train_p_waits(list/plan)
	return train_p_built() || findtext(plan["note"], "stands clear")
/proc/train_p_never()
	return FALSE

/proc/build_p_checks()
	for (var/y in 1 to 30)
		var/obj/structure/rails/R = new(locate(22, y, 1))
		R.dir = NORTH
	var/datum/train_draught/D = new
	D.name = "local"
	D.add_car("loco_steam")
	D.add_car("coach")
	build_p_check(!length(D.problems()), "the train passes its own checks: [json_encode(D.problems())], [D.total_tiles()] tiles")
	var/code = D.to_code()
	var/list/costs = D.costs()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = D.nodes()
	for (var/type in list(/obj/item/ship_draught, /obj/structure/rail_works))
		var/node = get_recipe_node_req("[type]")
		if (node)
			W.known_recipe_nodes |= node
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/list/plan = map.add_faction_plan("Eagles", "train-posted", "the local", code, 0, 0, 0)
	build_p_check(faction_works_for(code) == "rail", "a train is built at a rail works")
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	var/list/need = idle.works_needed()
	build_p_check(need && need[1] == "rail", "with none, one is wanted: [json_encode(need)]")
	var/list/order = map.order_faction_works("Eagles", "rail", 1, TRUE, "Ada Reeve", "adareeve")
	build_p_check(islist(order) && !idle.works_needed(), "ordered, no other is asked for")
	build_p_stock(/obj/item/stack/material/iron, 30, 14, 20)
	build_p_check(train_p_until(W, 60, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(train_p_stands))), "a member builds the rail works: [order["note"]]")
	var/obj/structure/rail_works/R = train_p_works()
	if (!R)
		return
	build_p_check(order["status"] == "done" && (R in idle.faction_rail_works()), "the order is done and the works is the faction's, at [R.x],[R.y] facing [dir2text(R.dir)]")
	build_p_check(R.centre().x == 22 && rail_works_heading(D, R), "the track runs past its front, one tile away")
	train_p_until(W, 4, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(train_p_never)))
	build_p_check(findtext(plan["note"], "Waiting for") && !R.stock["iron"], "nothing is stocked before all of it is there: [plan["note"]]")

	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	var/list/paths = list("iron" = /obj/item/stack/material/iron, "steel" = /obj/item/stack/material/steel, "wood" = /obj/item/stack/material/wood, "glass" = /obj/item/stack/material/glass, "cloth" = /obj/item/stack/material/cloth)
	var/n = 0
	for (var/key in costs)
		for (var/left = costs[key] + 15, left > 0, left -= 100)
			build_p_stock(paths[key], min(left, 100), 13 + n % 4, 21 + round(n / 4))
			n++
	// Somebody stands on the track where the train will be.
	var/mob/living/human/L = build_p_member("Cy Marsh", "cymarsh", 22, R.y)
	train_p_until(W, 150, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(train_p_waits), plan))
	build_p_check(!train_p_built() && findtext(plan["note"], "stands clear"), "it is not built over somebody: [plan["note"]]")
	var/exact = TRUE
	for (var/key in costs)
		exact = exact && R.stock[key] == costs[key]
	build_p_check(exact, "the works holds what the train costs and no more: [json_encode(R.stock)] of [json_encode(costs)]")
	L.forceMove(locate(2, 2, 1))
	train_p_until(W, 120, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(train_p_built)))
	var/list/rows = map.faction_vehicles("Eagles")
	if (!rows.len)
		var/datum/agent_character/disconnect/away/worker = W.away_worker
		world.log << "stuck: task [worker?.task] step [worker?.works_step] want [worker?.works_want] stock [worker?.stock] works [json_encode(R.stock)] note [plan["note"]] at [W.x],[W.y]"
		return
	build_p_check(rows[1]["train"] && rows[1]["builder"] == W.real_name && rows[1]["name"] == "local", "once they are clear the train is built and recorded: [json_encode(rows)]")
	var/obj/structure/trains/head = faction_train_car(rows[1])
	build_p_check(head && head.train_head() == head && length(train_consist_list(head)) >= 2 && head.x == 22, "it stands on the track, coupled up")
	build_p_check(plan["status"] == "done" && !R.busy && !R.laying_code && !R.stock["iron"], "its plan is done and the works is free")
	train_p_until(W, 6, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(train_p_never)))
	build_p_check(rows.len == 1 && !R.busy && !map.faction_works_ordered("Eagles", "rail"), "no second train or works is started")
