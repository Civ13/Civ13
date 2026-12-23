// In the other land and home again: a member whose plane has come down there hands both bales in, flies home with the
// receipts, gets the deposits back and leaves the plane by the runway (agent_control/faction_away_flying.dm).
#include "plane_fixture.dm"

/proc/haul_checks()
	plane_runway_laid()
	var/mob/living/human/W = haul_setup(44, 33, FALSE)
	if (!W)
		return
	haul_under_way(W)
	W.away_errand["air"] = 1
	plane_boards()
	plane_runway_known()
	haul_land("europe")
	haul_check(length(flight_plan_route("europe", "gaia")) == 1, "a flight plan reaches an island land inside the ocean")
	var/obj/structure/vehicleparts/axis/aircraft/A = haul_built
	haul_check(away_work_start(W), "they carry on in the far land")
	haul_check(haul_run("botanner", 150 SECONDS), "they hand the bales in and fly back over: [plane_out()]")
	haul_check(length(haul_far_board.bales_waiting()) == 2, "both bales wait at the far depot")
	if (!haul_bridge.sent)
		return
	W = haul_arrive("gaia", "botanner")
	A = haul_truck()
	haul_check(W && istype(A) && A.airborne() && A.driver == W && away_work_start(W), "they are over home again: [plane_out()]")
	haul_check(plane_land("botanner", 60 SECONDS), "the plane comes down whole on the home runway: [plane_out()]")
	haul_run("botanner", 120 SECONDS) // the receipts first, then back to where it stood
	haul_check(QDELETED(haul_contracts[1]) && QDELETED(haul_contracts[2]) && !W.away_errand, "both receipts are handed in and the trip is over: [plane_out()]")
	haul_check(A && !A.driver && !A.engine.on, "the plane stands with its engine off")
	var/gold = 0
	for (var/obj/item/stack/money/goldcoin/S in W.GetAllContents())
		gold += S.amount
	haul_check(gold == 20, "they have both deposits back: [gold] gold coins")
	haul_check(haul_key.loc && map.faction_stockpile_stored_at("Eagles", get_turf(haul_key), 0), "its key is back in the stockpile")
	var/list/row = map.faction_vehicles("Eagles")[1]
	haul_check(A && faction_vehicle_axis(row) == A, "and the faction's record knows where it stands")
