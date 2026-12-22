// Native away ship probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME: a worker proposes a slipway for a posted ship, builds it once it is
// approved, turns it to the water, builds the ship on it and launches her.
#include "../faction_away_building/common.dm"

/obj/structure/slipway/pay(obj/item/stack/S, mob/living/human/builder)
	. = ..()
	ship_p_paid += .
var/ship_p_paid = 0

/proc/ship_p_until(mob/living/human/W, seconds, datum/callback/done)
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

/proc/ship_p_slipway()
	for (var/obj/structure/slipway/S in world)
		if (S.loc)
			return S
/proc/ship_p_built()
	return !!ship_p_slipway()
/proc/ship_p_afloat()
	return length(map.faction_vehicles("Eagles"))

/proc/build_p_checks()
	// Sea to the east, so the post has to be turned: it is built facing south.
	for (var/turf/T in block(locate(20, 1, 1), locate(30, 30, 1)))
		T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	W.known_recipe_nodes = list()
	for (var/type in list(/obj/structure/slipway, /obj/item/ship_draught))
		var/node = get_recipe_node_req("[type]")
		if (node)
			W.known_recipe_nodes |= node
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/datum/ship_draught/D = new
	D.name = "skiff"
	for (var/x in 0 to 2)
		for (var/y in 0 to 3)
			D.set_floor(x, y, "w")
	D.set_piece(1, 0, "O")
	D.set_piece(0, 2, "R", EAST)
	D.set_piece(2, 2, "R", WEST)
	D.set_piece(1, 3, "K")
	D.set_piece(1, 1, "P")
	build_p_check(!length(D.problems()), "the skiff passes her own checks: [json_encode(D.problems())]")
	var/code = D.to_code()
	var/list/plan = map.add_faction_plan("Eagles", "ship-posted", "the skiff", code, 0, 0, 0)
	build_p_check(faction_works_for(code) == "slipway", "a ship is built at a slipway")
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	var/list/need = idle.works_needed()
	build_p_check(need && need[1] == "slipway", "without one, a slipway is wanted: [json_encode(need)]")
	var/list/order = map.order_faction_works("Eagles", "slipway", 1, TRUE, "Ada Reeve", "adareeve")
	build_p_check(islist(order) && !idle.works_needed(), "ordered, no other is asked for")
	for (var/i in 1 to 4)
		build_p_stock(/obj/item/stack/material/wood, 60, 12 + i, 22)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 13, 20)
	build_p_stock(/obj/item/stack/material/iron, 40, 14, 20)
	build_p_stock(/obj/item/stack/material/rope, 20, 15, 20)
	build_p_stock(/obj/item/stack/material/cloth, 40, 16, 20)
	build_p_stock(/obj/item/stack/material/steel, 40, 13, 21)
	build_p_check(ship_p_until(W, 60, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(ship_p_built))), "a member builds the slipway: [order["note"]]")
	var/obj/structure/slipway/S = ship_p_slipway()
	if (!S)
		return
	build_p_check(order["status"] == "done" && (S in idle.faction_slipways()), "the order is done and the slipway is the faction's, at [S.x],[S.y]")
	build_p_check(S.dir == SOUTH && slipway_way(D, get_turf(S)) == EAST, "it stands facing [dir2text(S.dir)], with the sea to the [dir2text(slipway_way(D, get_turf(S)))]")
	ship_p_until(W, 5, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(ship_p_afloat)))
	build_p_check(S.dir == SOUTH && !S.design && findtext(plan["note"], "wrench"), "nothing is laid down until a wrench is there: [plan["note"]]")
	new /obj/item/weapon/wrench(locate(15, 21, 1))
	ship_p_until(W, 240, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(ship_p_afloat)))
	var/list/rows = map.faction_vehicles("Eagles")
	if (!rows.len)
		var/datum/agent_character/disconnect/away/worker = W.away_worker
		world.log << "stuck: task [worker?.task] step [worker?.works_step] want [worker?.works_want] stock [worker?.stock] dir [S.dir] design [S.design] [S.pieces_done] [json_encode(S.design ? S.still_needed() : null)] note [plan["note"]] at [W.x],[W.y]"
	build_p_check(S.dir == EAST && rows.len == 1 && rows[1]["builder"] == W.real_name && rows[1]["ship"], "turned with it, the ship is built, launched and recorded")
	build_p_check(plan["status"] == "done" && !S.design, "her plan is done and the slipway is free")
	var/obj/structure/hull_tiller/tiller = rows.len ? faction_ship_tiller(rows[1]) : null
	build_p_check(tiller && tiller.craft && istype(get_turf(tiller), /turf/floor) && tiller.x >= 20, "she lies afloat: [tiller?.x],[tiller?.y]")
	build_p_check(ship_p_paid > 12, "every piece was paid for: [ship_p_paid] units")
	ship_p_until(W, 5, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(ship_p_built_two)))
	build_p_check(!S.design && !map.faction_works_ordered("Eagles", "slipway"), "no second ship or slipway is started")

/proc/ship_p_built_two()
	return FALSE
