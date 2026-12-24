// Out by plane: a member in bed fuels the faction's plane, loads two bales, taxis to the runway, takes off and lets the
// autopilot fly to the other land's runway (agent_control/faction_away_flying.dm). plane_far_probe.dm has the rest.
#include "plane_fixture.dm"

/proc/haul_checks()
	plane_runway_laid()
	var/mob/living/human/W = haul_setup(44, 33)
	if (!W)
		return
	var/obj/structure/vehicleparts/axis/aircraft/A = haul_built
	var/lock = A.keyed_vehicle_id
	for (var/obj/craft_contract/abroad/C in haul_contracts)
		C.ordered_by = ""
	var/obj/craft_contract/abroad/one = haul_contracts[1]
	var/obj/craft_contract/abroad/two = haul_contracts[2]
	haul_check(!haul_home_board.order_abroad(haul_officer, one, by_plane = TRUE) && findtext(haul_home_board.freight_refusal, "no runway is known"), "nobody is asked to fly where no runway is known: [haul_home_board.freight_refusal]")
	plane_runway_known()
	haul_check(haul_home_board.order_abroad(haul_officer, one, by_plane = TRUE) && haul_home_board.order_abroad(haul_officer, two, by_plane = TRUE), "with one, two bales are asked for by plane: [haul_home_board.freight_refusal]")
	haul_check(findtext(one.describe(), "by plane") && !one.by_truck, "the board says so")
	plane_boards()
	haul_check(!away_work_start(W), "nobody gets up while the plane has no fuel")
	var/obj/item/weapon/reagent_containers/glass/barrel/F = new(locate(19, 20, 1))
	F.reagents.clear_reagents()
	F.reagents.add_reagent("gasoline", F.reagents.maximum_volume)
	shard_group.peers["europe"]["away_plane"] = FALSE
	haul_check(!away_work_start(W), "nor for a land that cannot take a plane trip on")
	shard_group.peers["europe"]["away_plane"] = TRUE
	haul_check(away_work_start(W), "with fuel in store they get up")
	W.stat = CONSCIOUS

	// ---- Out ----
	haul_check(haul_run("botanner", 130 SECONDS), "they fuel and load the plane, take off and fly over the border: [plane_out()]")
	if (!haul_bridge.sent)
		return
	haul_check(one.state == CONTRACT_TAKEN && two.state == CONTRACT_TAKEN, "with both bales")
	W = haul_arrive("europe", "botanner")
	A = haul_truck()
	haul_check(W && istype(A) && A.keyed_vehicle_id == lock && A.airborne() && A.driver == W && length(W.away_errand_aboard(A)) == 2, "they come in at the controls with both bales aboard: [plane_out()]")
	if (!A)
		return
	haul_check(A.flight_plan && A.flight_plan["to"] == "europe", "and the autopilot has her")
	haul_check(away_work_start(W), "they carry on without their player, still in the air")
	haul_check(findtext(W.away_worker?.errand_text(), "2 bales for"), "a player who joins is told: [W.away_worker?.errand_text()]")

	haul_check(plane_land("botanner", 60 SECONDS), "it comes down whole on the runway there: [plane_out()]")
