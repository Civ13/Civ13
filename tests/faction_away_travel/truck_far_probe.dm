// In the other land: a member who has just come over the border drives to the depot, hands both bales in and drives
// back over with the receipts (agent_control/faction_away_haulage.dm).
#include "truck_fixture.dm"

/proc/haul_checks()
	var/mob/living/human/W = haul_setup(3, 7, FALSE)
	if (!W)
		return
	haul_under_way(W)
	// Rebuilt facing east, as it comes in: a crossing builds its turning square anew.
	haul_check(haul_built.do_matrix(NORTH, EAST, "right"), "the truck is turned to face inland")
	haul_built.dir = EAST
	haul_built.matrix = list()
	haul_built.check_corners()
	haul_built.check_matrix()
	var/list/cell = haul_built.matrix["2,1"]
	haul_check(cell[4] == "2,1", "its turning square reads the same facing east")
	// As an older save left it.
	cell[4] = "1,2"
	W.away_errand["at"] = list(haul_built.x, haul_built.y)
	haul_land("europe")
	haul_check(away_work_start(W), "they carry on in the far land")
	haul_check(haul_run("botanner", 80 SECONDS), "they drive to the depot, hand both bales in and drive back over")
	haul_check(length(haul_far_board.bales_waiting()) == 2, "both bales wait at the far depot")
	if (!haul_bridge.sent)
		return
	var/mob/living/human/T = haul_arrive("gaia", "botanner")
	var/obj/structure/vehicleparts/axis/A = haul_truck()
	haul_check(T && A && T.away_errand_riding(A) && length(T.away_errand_aboard(A)) + !!T.away_errand_goods() >= 2, "they are home again with the truck and both receipts")
