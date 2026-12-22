// Native away building probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME: a worker (faction_away_building.dm) never builds the last way
// home shut, nor what is left to players or out of reach.
#include "common.dm"

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	build_p_teach(W)
	build_p_stock(/obj/item/stack/material/stone, 50, 13, 20)
	build_p_stock(/obj/item/stack/material/stone, 50, 14, 20)
	var/list/left = list("dig=dug-out floor", "ladder=ladder", "brace_B=buttress", "furniture_s=stool")
	for (var/i in 1 to left.len)
		build_p_peg(4 + i, 5, list(left[i]), "house-adareeve-3-1")
	build_markers_share("house-adareeve-3-1", "Eagles")
	build_p_check(!away_work_start(W), "digging, ladders, buttresses and loose things are left to players")

	// A pen with no door, pegged round their own bed: the last side stays open.
	var/pen = "house-adareeve-2-1"
	for (var/turf/T in range(1, W.loc))
		if (T != W.loc)
			build_p_peg(T.x, T.y, list("wall=stone wall"), pen)
	build_markers_share(pen, "Eagles")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	W.stat = CONSCIOUS
	build_p_until_built(W, pen, 45 SECONDS)
	build_p_check(worker.built >= 5, "most of the pen goes up: [worker.built] sides")
	build_p_check(length(build_markers_of(pen)) >= 1 && W.away_worker && islist(click_route_plan(W, locate(10, 18, 1), locate(13, 20, 1))), "the last way out from their own bed is left open")
