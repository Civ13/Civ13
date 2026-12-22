// Home again: a member back with the receipts drives to the depot, gets the deposits back, parks the truck where it
// stood and puts its key away (agent_control/faction_away_haulage.dm).
#include "truck_fixture.dm"

/proc/haul_checks()
	var/mob/living/human/W = haul_setup(30, 8, FALSE)
	if (!W)
		return
	haul_under_way(W)
	haul_land("europe")
	var/obj/structure/cargo_hold/hold = haul_hold(haul_built)
	var/silver = 0
	for (var/obj/item/freight_bale/B in W.away_errand_aboard(haul_built))
		W.forceMove(get_step(haul_far_board, SOUTH))
		W.put_in_active_hand(B)
		haul_far_board.hand_in_bale(W, B)
		for (var/obj/item/weapon/paper/freight_receipt/R in W)
			W.unEquip(R)
			R.forceMove(hold.storage)
		// Out of the way: the way home is about the deposits.
		for (var/obj/item/stack/money/silvercoin/S in list(W.l_hand, W.r_hand) + storey_contents(W.loc, W))
			silver += S.amount
			qdel(S)
	W.forceMove(hold.loc)
	haul_land("gaia")
	haul_check(silver == 42, "the pay for both is [silver] silver coins")
	haul_check(length(haul_far_board.bales_waiting()) == 2 && length(W.away_errand_aboard(haul_built)) == 2, "both receipts are in the hold")
	W.away_errand["home"] = list(20, 13)
	haul_check(away_work_start(W), "they carry on at home")
	haul_run("botanner", 80 SECONDS)
	haul_check(QDELETED(haul_contracts[1]) && QDELETED(haul_contracts[2]) && !W.away_errand, "both receipts are handed in and the trip is over")
	var/gold_back = 0
	for (var/obj/item/stack/money/goldcoin/S in W.GetAllContents())
		gold_back += S.amount
	haul_check(gold_back == 20, "they have both deposits back: [gold_back] gold coins")
	haul_check(!haul_built.driver && !haul_built.engine.on, "the truck stands at [haul_built.x],[haul_built.y] with its engine off")
	haul_check(isturf(haul_key.loc) && map.faction_stockpile_stored_at("Eagles", haul_key.loc, 0), "its key is back in the stockpile")
	var/list/row = map.faction_vehicles("Eagles")[1]
	haul_check(faction_vehicle_axis(row) == haul_built, "and the faction's record knows where it stands")
