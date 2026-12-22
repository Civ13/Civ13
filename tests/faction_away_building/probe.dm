// Native away building probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_building.dm: a worker builds a small
// pegged house from the faction's stockpiles, from its floors to its furniture.
#include "common.dm"

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()

	// A hut of 4 by 3 tiles: a room of two, its door to the west.
	var/list/pieces = list("18,20" = "wall=timber wall", "19,20" = "wall=stone wall", "20,20" = "window=timber window", "21,20" = "wall=stone wall",
		"18,21" = "door=door", "21,21" = "wall=concrete wall",
		"18,22" = "wall=timber wall", "19,22" = "wall=stone wall", "20,22" = "wall=stone wall", "21,22" = "wall=stone wall")
	for (var/x in 18 to 21)
		for (var/y in 20 to 22)
			var/list/wants = list()
			if (pieces["[x],[y]"])
				wants += pieces["[x],[y]"]
			wants += x == 21 ? "floor=stone floor" : "floor=wood floor"
			wants += "roof=wood roof"
			if (x == 20 && y == 21)
				wants += "furniture_t=table"
			build_p_peg(x, y, wants)
	var/set_id = "house-adareeve-1-1"
	build_p_check(length(build_markers_of(set_id)) == 12, "the hut is pegged out")

	var/obj/item/logs = build_p_stock(/obj/item/stack/material/wood, 14, 13, 20)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 14, 20)
	build_p_stock(/obj/item/stack/material/stone, 50, 15, 20)
	build_p_stock(/obj/item/weapon/clay/advclaybricks/fired/cement, 2, 16, 20)
	build_p_stock(/obj/item/stack/material/clay, 5, 13, 21)
	var/obj/item/weapon/material/hatchet/axe = new(locate(14, 21, 1))
	build_p_check(faction_stockpile_kind_of(new /obj/item/weapon/roofbuilder(null)) == "wood", "wood roofing belongs in a wood stockpile")

	build_p_check(!away_work_start(W), "pegs nobody shared are not built")
	build_markers_share(set_id, "Hawks")
	build_p_check(!away_work_start(W), "nor are another faction's")
	build_markers_share(set_id, "Eagles")
	map.set_faction_work_mode("Eagles", "building", "nobody")
	build_p_check(!away_work_start(W), "nobody builds when the work details say so")
	map.set_faction_work_mode("Eagles", "building", "everybody")
	build_p_check(!away_work_start(W), "nor does a member who never studied any of it")
	build_p_teach(W)
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker && worker.task == "build" && build_marker_want_kind(worker.build_want) == "floor", "a member gets up to build, floors first")
	W.stat = CONSCIOUS
	if (!worker)
		return
	build_p_until_built(W, set_id, 330 SECONDS)
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		world.log << "left at [M.x],[M.y]: [M.wants]"
	build_p_check(!length(build_markers_of(set_id)), "the whole hut is built")
	build_p_check(locate(/obj/covers/cement_wall) in locate(21, 21, 1), "the concrete wall is concrete")
	build_p_check(locate(/obj/covers/wood) in locate(18, 20, 1), "a wall stands on the floor drawn under it")
	build_p_check(worker.built >= 34, "each part is counted: [worker.built]")
	build_p_until_idle(W, 60 SECONDS)
	var/obj/covers/wood_wall/log/wall = locate() in locate(18, 20, 1)
	build_p_check(wall && wall.notched && wall.chinked, "log walls are notched and chinked")
	build_p_check(!W.get_active_hand() && !W.get_inactive_hand() && isturf(axe.loc), "what is left goes back to the stockpile")
	build_p_check(logs && !QDELETED(logs) && logs.amount == 2, "two log walls and a table took 12 logs: [logs?.amount] left")
	build_p_check(islist(click_route_plan(W, get_turf(W), worker.home)), "the worker can still walk home")
