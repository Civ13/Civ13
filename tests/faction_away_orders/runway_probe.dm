// Native runway order probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. A runway is ordered on the work board with no place; a worker
// finds one, pegs it out and lays every tile from stone.
#include "../faction_away_building/common.dm"

/proc/runway_p_run(mob/living/human/H, list/row, time, finished = FALSE)
	var/deadline = world.time + time
	while (world.time < deadline && H.away_worker && (finished ? row["status"] != "done" : !row["z"]))
		H.away_worker.think()
		H.nutrition = H.max_nutrition
		H.water = H.max_water
		sleep(1)

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	W.known_recipe_nodes |= list("powered_flight")
	map.ordinal_age = 7
	for (var/path in list(/obj/item/ship_draught, /obj/covers/roads/modern/runway))
		var/node = get_recipe_node_req("[path]")
		if (node)
			W.known_recipe_nodes |= node
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/obj/structure/noticeboard/board = new(locate(8, 16, 1))
	board.work_order_faction = "Eagles"
	board.work_orders_register()
	var/mob/living/human/L = map.custom_civs["Eagles"][4]
	build_p_check(istext(board.plans_order_runway(L, "vast")), "no such size")
	build_p_check(!board.plans_order_runway(W, "small"), "a member asks for a runway")
	var/list/asked = map.faction_plans("Eagles")[1]
	build_p_check(asked["status"] == "proposed" && asked["total"] == 48 && findtext(faction_plan_text(asked), "48 stone") && !findtext(faction_plan_text(asked), "copy of the sheet"), "which waits: [faction_plan_text(asked)]")
	build_p_check(!faction_runway_size("C13RUNWAY/9x9") && faction_runway_size(asked["code"])[2] == 16, "only the sizes offered count")
	// A pond in the south-west, and a hangar in the south-east whose bay stays free.
	for (var/turf/T in block(locate(1, 1, 1), locate(20, 9, 1)))
		T.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	var/obj/structure/car_workshop/hangar/hangar = new(locate(22, 12, 1))
	faction_works_built(W, hangar)
	build_p_check(length(map.faction_works_standing("Eagles", /obj/structure/car_workshop/hangar)) == 1, "the faction has a hangar")
	build_p_stock(/obj/item/stack/material/woodplank, 5, 13, 20)
	for (var/i in 1 to 3)
		build_p_stock(/obj/item/stack/material/stone, 20, 13 + i, 21)
	map.set_faction_plan_status("Eagles", asked, "open")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker, "approved, it gets a member up")
	if (!worker)
		return
	W.stat = CONSCIOUS
	runway_p_run(W, asked, 60 SECONDS)
	var/list/pegs = build_markers_of(asked["id"])
	build_p_check(asked["z"] == 1 && pegs.len == 48, "a site is pegged out at [asked["x"]],[asked["y"]]: [pegs.len] pegs, [asked["note"]]")
	var/x1 = 99
	var/x2 = 0
	var/y1 = 99
	var/y2 = 0
	for (var/obj/effect/build_marker/M in pegs)
		x1 = min(x1, M.x)
		x2 = max(x2, M.x)
		y1 = min(y1, M.y)
		y2 = max(y2, M.y)
		if (istype(M.loc, /turf/floor/beach/water) || M.share_civ != "Eagles")
			build_p_check(FALSE, "a peg stands wrong at [M.x],[M.y]")
	build_p_check((x2 - x1 == 15 && y2 - y1 == 2) || (x2 - x1 == 2 && y2 - y1 == 15), "in one straight strip: [x1],[y1] to [x2],[y2]")
	build_p_check(x2 < 21 || y2 < 11 || y1 > 19, "clear of the hangar's bay")
	var/middle = get_dist(locate(round((x1 + x2) / 2), round((y1 + y2) / 2), 1), hangar)
	build_p_check(middle <= 14, "near the hangar: [middle]")
	build_p_check(faction_plan_can_move(asked), "the leader can still turn it down")
	runway_p_run(W, asked, 170 SECONDS, TRUE)
	var/laid = 0
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		if (aircraft_runway_at(T))
			laid++
	build_p_check(laid == 48 && asked["status"] == "done", "every tile is laid: [laid], [faction_plan_text(asked)]")
	var/spare = 0
	for (var/obj/item/stack/material/stone/S in world)
		spare += S.amount
	build_p_check(spare == 12, "for one stone each: [spare] left of 60")
	build_p_check(!length(build_markers_of(asked["id"])), "and the pegs are gone")
