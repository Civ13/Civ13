// Trouble on the way: a truck that cannot go on is left where it stands and the trip ends on foot
// (agent_control/faction_away_haulage.dm).
#include "truck_fixture.dm"

/proc/haul_checks()
	var/mob/living/human/W = haul_setup(16, 11, FALSE)
	if (!W)
		return
	haul_under_way(W)
	haul_land("europe")
	haul_check(away_work_start(W), "they carry on in the far land")
	// Walls all round it, with a gap for a person.
	for (var/turf/T in range(6, haul_built))
		if (get_dist(T, haul_built) == 6 && T.x != 20)
			T.ChangeTurf(/turf/wall/wood, FALSE, FALSE)
	haul_run("botanner", 8 SECONDS)
	haul_check(W.away_worker?.haul_tries >= 1 && !W.away_errand["stuck"], "a drive that gets nowhere is noted")
	W.away_worker.haul_tries = 3
	W.away_worker.next_errand_at = 0
	var/turf/left = haul_built.loc
	haul_check(haul_run("botanner", 50 SECONDS), "after three they go on on foot and walk home over the border")
	haul_check(length(haul_far_board.bales_waiting()) == 2, "with both bales handed in")
	haul_check(!QDELETED(haul_built) && haul_built.loc == left, "the truck is left where it stood")
