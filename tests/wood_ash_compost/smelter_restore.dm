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

	var/obj/structure/furnace/bloomery = new(locate(10,3,1))
	bloomery.smelt_time = 10 SECONDS
	bloomery.bellows_until = world.time + 20 SECONDS
	W = new(H, 1, FALSE)
	W.amount = 6
	bloomery.attackby(W,H)
	var/obj/item/stack/ore/iron/ore = new(H)
	ore.amount = 2
	bloomery.attackby(ore,H)
	bloomery.attack_hand(H)
	var/turf/bloomery_site = locate(10,4,1)
	var/obj/structure/furnace/restored_bloomery = nitrary_load(bloomery, bloomery_site, "active_bloomery.sav")
	check_nitrary(restored_bloomery.on && restored_bloomery.iron == 2 && restored_bloomery.fuel == 2.5 && restored_bloomery.light_range == 4 && restored_bloomery.light, "active bloomery restores its paid batch and light")
	check_nitrary(restored_bloomery.blown_firing && !restored_bloomery.bellows_until && restored_bloomery.smelt_time == 10 SECONDS && restored_bloomery.paid_smelt_time == 75, "active bloomery restores the captured bellows mode and discounted duration")

	var/obj/structure/furnace/legacy = new(locate(11,3,1))
	legacy.on = TRUE // Old saves recorded the running flag but no paid duration.
	legacy.iron = 1
	legacy.smelt_time = 1 SECONDS
	var/turf/legacy_site = locate(11,4,1)
	var/obj/structure/furnace/restored_legacy = nitrary_load(legacy, legacy_site, "legacy_bloomery.sav")

	var/obj/structure/furnace/kiln/stone/campfire/campfire = new(locate(11,5,1))
	campfire.fuel = 3
	campfire.attack_hand(H)
	check_nitrary(campfire.on && campfire.fuel == 1, "campfire kiln pays for a separate firing cycle")
	var/obj/structure/furnace/kiln/stone/campfire/restored_campfire = nitrary_load(campfire, locate(11,6,1), "active_campfire_kiln.sav")
	check_nitrary(!restored_campfire.on && !restored_campfire.light_range && restored_campfire.fuel == 1, "campfire kiln still cancels its separate cycle on load")

	var/deadline = world.time + 13 SECONDS
	while ((restored_furnace.on || restored_smelter.on || restored_bloomery.on || restored_legacy.on) && world.time < deadline)
		sleep(world.tick_lag)
		SStimer.state = SS_RUNNING
		SStimer.fire()
	sleep(world.tick_lag) // Timer callbacks run asynchronously.

	var/obj/item/stack/ore/iron_pig/iron = locate() in furnace_site
	var/obj/item/stack/material/copper/copper = locate() in coin_site
	check_nitrary(!restored_furnace.on && !restored_furnace.light_range && !restored_furnace.light && iron?.amount == 2 && !restored_furnace.iron, "restored furnace finishes the batch and extinguishes")
	check_nitrary(!restored_smelter.on && !restored_smelter.light_range && !restored_smelter.light && copper?.amount == 1 && !restored_smelter.copper, "restored coin smelter finishes the batch and extinguishes")
	check_nitrary(restored_furnace.fuel == 1 && restored_smelter.fuel == 2 && !ash_count(furnace_site) && !ash_count(coin_site), "resumed smelting does not charge fuel or produce ash again")
	var/bloom_total = 0
	for (var/obj/item/stack/ore/iron_sponge/bloom in bloomery_site)
		bloom_total += bloom.amount
	var/obj/item/stack/ore/iron_sponge/legacy_bloom = locate() in legacy_site
	check_nitrary(!restored_bloomery.on && !restored_bloomery.light_range && !restored_bloomery.light && !restored_bloomery.iron && bloom_total == 2, "restored bloomery finishes the batch and extinguishes")
	check_nitrary(restored_bloomery.fuel == 2.5 && !ash_count(bloomery_site), "resumed bloomery does not charge fuel or produce ash again")
	check_nitrary(!restored_legacy.on && legacy_bloom?.amount == 1, "legacy bloomery restores using the regular firing duration")
	restored_smelter.attack_hand(H)
	check_nitrary(restored_smelter.on && !restored_smelter.fuel, "restored coin smelter accepts a new cycle after completion")
