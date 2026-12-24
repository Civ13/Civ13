// Native away building probe for lofts, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. A worker builds a pegged house with loft stairs, boards the
// loft from below, and builds a wall and a bed up there (faction_away_building.dm).
#include "common.dm"

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	var/set_id = "house-adareeve-1-1"
	// A house of 5 by 4 tiles, its door to the west and its stairs climbing east.
	for (var/x in 18 to 22)
		for (var/y in 20 to 23)
			var/list/wants = list()
			if (x == 18 && y == 21)
				wants += "door=door"
			else if (x == 18 || x == 22 || y == 20 || y == 23)
				wants += "wall=stone wall"
			else if (x == 20 && y == 21)
				wants += "loftstairs=loft stairs"
			wants += "floor=wood floor"
			wants += "roof=wood roof"
			build_p_peg(x, y, wants)
	var/list/loft = list("21,21" = list("loftfloor=loft floor"), "21,22" = list("loftfloor=loft floor"),
		"20,22" = list("loftfloor=loft floor", "furniture_d=bed"), "19,22" = list("loftfloor=loft floor", "wall=timber wall"))
	for (var/key in loft)
		var/list/at = splittext(key, ",")
		build_marker_place(locate(text2num(at[1]), text2num(at[2]), 1), loft[key], set_id, "Hut", null, 1)
	build_markers_share(set_id, "Eagles")
	build_p_stock(/obj/item/stack/material/wood, 60, 13, 20)
	build_p_stock(/obj/item/stack/material/wood, 60, 13, 21)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 14, 20)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 14, 21)
	build_p_stock(/obj/item/stack/material/stone, 60, 15, 20)
	build_p_stock(/obj/item/stack/material/stone, 60, 16, 20)
	build_p_teach(W)
	for (var/path in list(/obj/structure/loft/built, /obj/structure/loft/wall/built, /obj/structure/loft_stairs/built, /obj/structure/bed/wood))
		var/node = get_recipe_node_req("[path]")
		if (node)
			W.known_recipe_nodes |= node
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker && worker.task == "build", "a member gets up to build")
	W.stat = CONSCIOUS
	if (!worker)
		return
	build_p_until_built(W, set_id, 400 SECONDS)
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		world.log << "left at [M.x],[M.y] storey [M.storey]: [M.wants]"
	for (var/obj/item/stack/material/I in world)
		world.log << "stock: [I.amount] [I.type] at [I.x],[I.y]"
	build_p_check(!length(build_markers_of(set_id)), "the house and its loft are built")
	var/obj/structure/loft_stairs/S = locate() in locate(20, 21, 1)
	build_p_check(S && S.dir == EAST && S.storey == 1, "the stairs climb toward the loft")
	var/obj/structure/loft/wall/built/wall = locate() in locate(19, 22, 1)
	build_p_check(wall && wall.storey == 1 && wall.wooden, "a timber wall drawn on the loft is a wooden loft wall")
	var/obj/structure/bed/B = locate() in locate(20, 22, 1)
	build_p_check(B && storey_of(B) == 1, "the bed stands in the loft")
	build_p_until_idle(W, 90 SECONDS)
	build_p_check(!W.get_active_hand() && !W.get_inactive_hand(), "what is left goes back to the stockpile")
	time_of_day = "Night"
	for (var/i in 1 to 300)
		if (!W.away_worker)
			break
		W.away_worker.think()
		sleep(2)
	build_p_check(W.inducedSSD && !storey_of(W) && W.x == 10 && W.y == 18, "at night they are back in their own bed")
