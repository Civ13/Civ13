/mob/living/human/var/stored_tally = 0
/mob/living/human/var/next_calculate_tally = -1

/mob/living/human/movement_delay()

	if (world.time <= next_calculate_tally)
		if (!isnull(riding_mob))
			return 0
		return stored_tally

	var/tally = 0

	if (species.slowdown)
		tally = species.slowdown

	if (embedded_flag)
		handle_embedded_objects() //Moving with objects stuck in you can cause bad times.

	var/health_deficiency = (maxHealth - health)
	if (health_deficiency >= 40) tally += (health_deficiency / 25)

	if (!(species && (species.flags & NO_PAIN)))
		if (halloss >= 30) tally += (halloss / 25) //halloss shouldn't slow you down if you can't even feel it

	tally += food_slowdown() // calories, malnourishment and a stuffed stomach (diet/calories.dm)

	switch (water)
		if (-INFINITY to 50)
			tally += 2.50
		if (50 to 75)
			tally += 2.25
		if (75 to 100)
			tally += 2.00
		if (100 to 150)
			tally += 1.75
		if (150 to 192)
			tally += 1.50
	tally += mood_movement_delay(mood)
	if (wear_suit)
		var/obj/item/clothing/WS = wear_suit
		tally += WS.slowdown
		if (WS.accessories && WS.accessories.len)
			for (var/obj/item/clothing/accessory/AC in WS.accessories)
				tally += AC.slowdown
	if (w_uniform)
		var/obj/item/clothing/WU = w_uniform
		tally += WU.slowdown
		if (WU.accessories.len)
			for (var/obj/item/clothing/accessory/AC in WU.accessories)
				tally += AC.slowdown
	if (shoes)
		tally += shoes.slowdown
	tally -= armour_fit_relief() // armourer.dm
	tally += wet_clothes_slowdown()
	tally += hold_it_in_slowdown()
	tally += outbreak_held() + outbreak_drag()
	tally += armor_plate_slowdown()
	tally += pilot_mobility_delay()
	if (istype(back, /obj/item/weapon/storage/backpack))
		var/obj/item/weapon/storage/backpack/BP = back
		tally += BP.carry_slowdown
	if (l_hand)
		if (istype(l_hand, /obj/item/weapon/shield))
			tally += l_hand.slowdown
	if (r_hand)
		if (istype(r_hand, /obj/item/weapon/shield))
			tally += r_hand.slowdown
	if (buckled && istype(buckled, /obj/structure/bed/chair/wheelchair))
		var/static/list/wheelchair_limbs
		if(!wheelchair_limbs)
			wheelchair_limbs = list("l_hand","r_hand","l_arm","r_arm")
		for (var/organ_name in wheelchair_limbs)
			var/obj/item/organ/external/E = get_organ(organ_name)
			if (!E || E.is_stump())
				tally += 2
			else if (E.status & ORGAN_SPLINTED)
				tally += 0.4
			else if (E.status & ORGAN_BROKEN)
				tally += 1
	else
		var/static/list/walking_limbs = list("l_foot","r_foot","l_leg","r_leg")
		for (var/organ_name in walking_limbs)
			var/obj/item/organ/external/E = get_organ(organ_name)
			if (!E || E.is_stump())
				tally += 4
			else if (E.status & ORGAN_SPLINTED)
				tally += 0.5
			else if (E.status & ORGAN_BROKEN)
				tally += 1.5

	var/obj/item/organ/external/E = get_organ("chest")
	if (!E || ((E.status & ORGAN_BROKEN) && !E.is_held_still() && E.brute_dam > E.min_broken_damage) || (E.status & ORGAN_MUTATED))
		tally += 3
	else if ((E.status & ORGAN_BROKEN) && E.brute_dam > E.min_broken_damage)
		tally += 1 // splinted or held ribs: still slow, but no longer crippling

	if (shock_stage >= 10) tally += 0.5

	if (aiming && aiming.aiming_at) tally += 5 // Iron sights make you slower, it's a well-known fact.

	/* this is removed until coats protect from the cold, instead of ignoring it.
	   also, I'm reasonably sure that in real life being cold does not make you vastly slower - Kachnov
	if (bodytemperature < 283.222)
		tally += (283.222 - bodytemperature) / 10 * 1.75*/

	handle_stance()
	tally += max(2 * stance_damage, FALSE) //damaged/missing feet or legs is slow

	if (chem_effects.Find(CE_SPEEDBOOST))
		tally -= 0.40

	if (werewolf)
		tally *= 0.7
	if (football)
		tally *= 1.35

	stored_tally = tally

	next_calculate_tally = world.time + 10
	if (!isnull(riding_mob))
		return 0
	else
		return tally

/mob/living/human/slip_chance(var/prob_slip = 5)
	if (!..())
		return FALSE

	//Check hands and mod slip
	if (!l_hand)	prob_slip -= 2
	else if (l_hand.w_class <= 2)	prob_slip -= 1
	if (!r_hand)	prob_slip -= 2
	else if (r_hand.w_class <= 2)	prob_slip -= 1

	return prob_slip

/mob/living/human/Check_Shoegrip()
	if (species.flags & NO_SLIP)
		return TRUE
	if (shoes && (shoes.item_flags & NOSLIP) && istype(shoes, /obj/item/clothing/shoes/magboots))  //magboots + dense_object = no floating
		return TRUE
	return FALSE
