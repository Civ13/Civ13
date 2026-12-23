// Shared by the rover and servicing probes, never in the game DME.
#include "../faction_away_building/common.dm"

/// Lets W work until done holds or time runs out. Returns whether it held.
/proc/until_p(mob/living/human/W, seconds, datum/callback/done)
	var/deadline = world.time + seconds SECONDS
	while (world.time < deadline && !(done && done.Invoke()))
		if (!W.away_worker)
			W.last_played_realtime = 0
			away_work_start(W)
		var/datum/agent_character/disconnect/away/worker = W.away_worker
		if (worker)
			worker.think()
			if (!worker.busy)
				worker.next_works_look = 0
				worker.next_order_look = 0
				worker.next_repair_look = 0
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		W.stat = CONSCIOUS
		sleep(1)
	return done && done.Invoke()

/// What W is at, for a check that failed.
/proc/until_p_state(mob/living/human/W)
	var/datum/agent_character/disconnect/away/worker = W.away_worker
	var/list/failed = list()
	for (var/thing in worker?.failed_targets)
		var/datum/D = locate(thing) || thing
		failed += "[D] [istype(D) ? D.type : null]"
	return "at [W.x],[W.y] task [worker?.task] job [json_encode(worker?.repair_job)] step [worker?.works_step] want [worker?.works_want] stock [worker?.stock] tool [worker?.tool] load [worker?.haul_load] held [W.get_active_hand()], [W.get_inactive_hand()] failed [json_encode(failed)]"

/// A look at the work with nobody up, for what would be found.
/proc/until_p_idle(mob/living/human/W)
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	return idle
