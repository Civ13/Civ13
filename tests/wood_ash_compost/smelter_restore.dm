#include "bloomery_restore.dm"

/proc/nitrary_check_smelting_restore(mob/living/human/H, obj/structure/machinery/factory/furnace)
	var/turf/furnace_site = locate(7,4,1)
	var/turf/coin_site = locate(8,4,1)
	var/obj/structure/machinery/factory/restored_furnace = nitrary_load(furnace, furnace_site, "active_furnace.sav")
	var/obj/structure/machinery/factory/coinsmelter/smelter = new(locate(9,3,1))
	var/obj/item/stack/material/wood/W = new(H, 1, FALSE)
	W.amount = 4
	smelter.attackby(W,H)
	var/obj/item/stack/money/coppercoin/coins = new(H)
	coins.amount = 10
	smelter.attackby(coins,H)
	smelter.attack_hand(H)
	var/obj/structure/machinery/factory/coinsmelter/restored_smelter = nitrary_load(smelter, coin_site, "active_coin_smelter.sav")
	check_nitrary(restored_furnace.on && restored_furnace.iron == 2 && restored_furnace.fuel == 1 && restored_furnace.light_range == 4 && restored_furnace.light, "active furnace restores its paid batch and light")
	check_nitrary(restored_smelter.on && restored_smelter.copper == 1 && restored_smelter.fuel == 2 && restored_smelter.light_range == 4 && restored_smelter.light, "active coin smelter restores its paid batch and light")

	var/deadline = world.time + 13 SECONDS
	while ((restored_furnace.on || restored_smelter.on) && world.time < deadline)
		sleep(world.tick_lag)
		SStimer.state = SS_RUNNING
		SStimer.fire()
	sleep(world.tick_lag) // Timer callbacks run asynchronously.

	var/obj/item/stack/ore/iron_pig/iron = locate() in furnace_site
	var/obj/item/stack/material/copper/copper = locate() in coin_site
	check_nitrary(!restored_furnace.on && !restored_furnace.light_range && !restored_furnace.light && iron?.amount == 2 && !restored_furnace.iron, "restored furnace finishes the batch and extinguishes")
	check_nitrary(!restored_smelter.on && !restored_smelter.light_range && !restored_smelter.light && copper?.amount == 1 && !restored_smelter.copper, "restored coin smelter finishes the batch and extinguishes")
	check_nitrary(restored_furnace.fuel == 1 && restored_smelter.fuel == 2 && !ash_count(furnace_site) && !ash_count(coin_site), "resumed smelting does not charge fuel or produce ash again")
	restored_smelter.attack_hand(H)
	check_nitrary(restored_smelter.on && !restored_smelter.fuel, "restored coin smelter accepts a new cycle after completion")
	nitrary_check_bloomery_restore(H)
