// Native away building probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME: a worker (faction_away_building.dm) follows the order of the
// faction's plans (faction_plans.dm), and leaves alone those not to be worked on.
#include "common.dm"

/// The set of the peg the worker picks now, or null.
/proc/build_p_picked(datum/agent_character/disconnect/away/worker)
	worker.find_building()
	var/obj/effect/build_marker/M = worker.work_spot
	return istype(M) ? M.set_id : null

/proc/build_p_plan(set_id, status)
	var/list/row = list("id" = set_id, "kind" = "building", "name" = set_id, "code" = "", "status" = status)
	var/list/rows = map.faction_plans("Eagles")
	rows += list(row)
	map.set_faction_plan_status("Eagles", row, status)
	return row

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	build_p_teach(W)
	build_p_stock(/obj/item/stack/material/woodplank, 40, 14, 20)
	// The nearer a set is, the later it comes on the board.
	var/unposted = "house-adareeve-1-1"
	var/second = "house-adareeve-2-1"
	var/first = "house-adareeve-3-1"
	build_p_peg(11, 16, list("floor=wood floor"), unposted)
	build_p_peg(12, 14, list("floor=wood floor"), second)
	for (var/x in 5 to 20)
		build_p_peg(x, 8, list("floor=wood floor"), first)
	build_markers_share(unposted, "Eagles")
	var/list/top = build_p_plan(first, "open")
	var/list/next = build_p_plan(second, "open")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker && build_p_picked(worker) == first, "the plan at the top of the board comes first, though it is furthest")
	if (!worker)
		return
	build_p_check(worker.building_wanted(), "and its peg is wanted")
	map.set_faction_plan_status("Eagles", top, "paused")
	build_p_check(!worker.building_wanted(), "work stops when the plan is paused")
	build_p_check(build_p_picked(worker) == second, "a paused plan is passed over for the next")
	map.set_faction_plan_status("Eagles", top, "open")
	map.raise_faction_plan("Eagles", next)
	build_p_check(build_p_picked(worker) == second, "a plan moved up the board comes first")
	map.raise_faction_plan("Eagles", top)
	var/mob/living/human/player = build_p_member("Cy Ward", "cyward", 12, 8)
	for (var/x in 5 to 20)
		new /obj/structure/table/wood(locate(x, 8, 1))
	build_p_check(build_p_picked(worker) == second, "a plan with every tile blocked does not hold up the next: [build_p_picked(worker)]")
	qdel(player)
	map.set_faction_plan_status("Eagles", top, "paused")
	map.set_faction_plan_status("Eagles", next, "proposed")
	build_p_check(build_p_picked(worker) == unposted, "pegs shared without a plan are built after the plans")
