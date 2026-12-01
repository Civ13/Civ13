/proc/meal_bowl_checks(mob/living/human/meal_tester/U)
	var/turf/site = locate(5,5,1)
	U.loc = site
	var/obj/structure/pot/pot = new(site)
	pot.state = STATE_STEWING
	pot.bowls = 2
	var/obj/item/kitchen/snack_bowl/unheld = new(site)
	pot.attackby(unheld, U)
	meal_assert(pot.bowls == 2 && unheld.loc == site, "ordinary stew does not consume an unheld bowl")
	U.equip_to_slot(unheld, slot_l_hand)
	pot.attackby(unheld, U)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/held = U.l_hand
	meal_assert(istype(held) && held.trash == /obj/item/kitchen/snack_bowl && pot.bowls == 1, "ordinary stew keeps served bowl type")
	U.ingested.clear_reagents()
	held.take_food_bite(U, held.reagents.total_volume)
	meal_assert(!held.reagents.total_volume, "last bite empties the held bowl")
	held.On_Consume(U)
	var/obj/item/kitchen/snack_bowl/returned = U.l_hand
	if (!istype(returned))
		returned = U.r_hand
	meal_assert(istype(returned) && returned.loc == U, "finished held stew returns an empty bowl")

	var/turf/floor_site = locate(6,5,1)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/floor_stew = new(floor_site)
	floor_stew.pixel_x = 7
	floor_stew.pixel_y = -4
	floor_stew.expire_food()
	var/obj/item/kitchen/wood_bowl/empty = locate(/obj/item/kitchen/wood_bowl) in floor_site
	meal_assert(QDELETED(floor_stew) && empty && empty.pixel_x == 7 && empty.pixel_y == -4, "expired wooden stew leaves its bowl at its floor position")

	var/obj/structure/closet/stored_at = new(locate(7,5,1))
	var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/stored = new(stored_at)
	stored.trash = /obj/item/kitchen/snack_bowl
	stored.expire_food()
	var/obj/item/kitchen/snack_bowl/kept = locate(/obj/item/kitchen/snack_bowl) in stored_at
	meal_assert(QDELETED(stored) && kept && stored_at.contents.len == 1, "expired meal leaves the right empty bowl in storage")

	var/turf/finished_site = locate(8,5,1)
	var/obj/item/weapon/reagent_containers/food/snacks/stew/finished = new(finished_site)
	finished.reagents.clear_reagents()
	finished.On_Consume(U)
	var/obj/item/kitchen/snack_bowl/finished_bowl = locate(/obj/item/kitchen/snack_bowl) in finished_site
	meal_assert(QDELETED(finished) && finished_bowl && finished_site.contents.len == 1, "finishing bowl food without a player action still leaves its bowl")

	var/turf/gnawed_site = locate(8,6,1)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/gnawed = new(gnawed_site)
	rodent_eat(gnawed)
	var/obj/item/kitchen/wood_bowl/gnawed_bowl = locate(/obj/item/kitchen/wood_bowl) in gnawed_site
	meal_assert(QDELETED(gnawed) && gnawed_bowl && gnawed_site.contents.len == 1, "rodents eat the food, not the bowl")
