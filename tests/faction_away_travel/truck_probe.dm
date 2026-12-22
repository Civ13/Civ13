// The way out: a member in bed gets the truck, loads the bales asked for and drives over the border
// (agent_control/faction_away_haulage.dm).
#include "truck_fixture.dm"

/proc/haul_checks()
	var/mob/living/human/W = haul_setup(20, 9)
	if (!W)
		return
	var/lock = haul_built.keyed_vehicle_id
	var/obj/craft_contract/abroad/walked = haul_contracts[3]
	haul_check(haul_contracts[1]:by_truck && !walked.by_truck, "two bales are asked for by truck and one on foot")
	walked.ordered_by = ""
	haul_check(!away_work_start(W), "nobody gets up while the truck has no fuel")
	var/obj/item/weapon/reagent_containers/glass/barrel/F = new(locate(19, 20, 1))
	F.reagents.clear_reagents()
	F.reagents.add_reagent("diesel", F.reagents.maximum_volume)
	shard_group.peers["europe"]["away_truck"] = FALSE
	haul_check(!away_work_start(W), "nor for a land that cannot take a truck trip on")
	shard_group.peers["europe"]["away_truck"] = TRUE
	var/datum/lock/L = new
	L.kind = LOCK_PADLOCK
	L.new_code()
	var/obj/structure/cargo_hold/hold = haul_hold(haul_built)
	host_set_lock(hold, L)
	new /obj/item/weapon/material/hatchet(hold.storage)
	W.next_move = 0
	haul_check(away_work_start(W), "with fuel in store they get up")
	W.stat = CONSCIOUS

	haul_check(haul_run("botanner", 80 SECONDS), "they fetch the key, fuel the truck, load it and drive over the border")
	var/obj/craft_contract/abroad/one = haul_contracts[1]
	var/obj/craft_contract/abroad/two = haul_contracts[2]
	haul_check(one.state == CONTRACT_TAKEN && two.state == CONTRACT_TAKEN && walked.state == CONTRACT_OPEN, "with both bales asked for by truck, and not the third")
	haul_check(!haul_truck(), "the truck left with them")
	if (!haul_bridge.sent)
		return
	var/mob/living/human/T = haul_arrive("europe", "botanner")
	var/obj/structure/vehicleparts/axis/A = haul_truck()
	haul_check(T && A && A.keyed_vehicle_id == lock && T.away_errand_riding(A) && length(T.away_errand_aboard(A)) == 2, "they come out on the far side in the truck with both bales")
	hold = haul_hold(A)
	haul_check(hold && host_lock(hold)?.code == L.code && !host_lock(hold).locked && (locate(/obj/item/weapon/material/hatchet) in hold.storage), "its cargo hold keeps its padlock and what was in it")
	haul_check(A && A.hand_built && isturf(A.loc) && A.vehicle_sheet_code, "it is still a truck built from a sheet")
	haul_check(away_work_start(T), "and they carry on without their player")
	haul_check(findtext(T.away_worker?.errand_text(), "2 bales for"), "a player who joins is told: [T.away_worker?.errand_text()]")
