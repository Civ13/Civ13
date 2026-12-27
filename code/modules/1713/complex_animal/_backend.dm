// backend member functions for complex_animals, which call frontend hooks
/mob/living/simple_animal/complex_animal/New()
	..()
	resting_state = "[icon_state]_rest"
	dead_state = "[icon_state]_dead"
	icon_dead = dead_state

/mob/living/simple_animal/complex_animal/Life()
	..()
	if (QDELETED(src) || npc_lod_tier != NPC_LOD_TIER2)
		return
	onEveryLifeTick()

/mob/living/simple_animal/complex_animal/death(gibbed, deathmessage = "dies!")
	..(gibbed,deathmessage)
	if (hunting)
		hunting = FALSE
		walk(src, 0)
	icon_state = dead_state

/// Adds value to H's taming progress with this animal, if it can be tamed.
/mob/living/simple_animal/complex_animal/proc/taming(var/mob/living/human/H, var/value = 0)
	if (!can_be_tamed)
		return
	if (!tamed)
		var/found = FALSE
		if (value != 0)
			if (friendly_mobs[H.name] && friendly_mobs[H.name][1] == H)
				found = TRUE
				friendly_mobs[H.name][2] += value
				check_tame_stat(H)
				return
			if (found == FALSE)
				friendly_mobs += list("[H.name]" = list(H,value))
				check_tame_stat(H)
				return
	else
		return
/// Checks whether H has earned enough trust to tame this animal.
/mob/living/simple_animal/complex_animal/proc/check_tame_stat(var/mob/living/human/H)
	if (!can_be_tamed)
		return
	if (friendly_mobs[H.name] && friendly_mobs[H.name][1] == H)
		if (friendly_mobs[H.name][2] >= tameminimum && !owner && !tamed)
			SET_LAZY(owner, H)
			to_chat(H, "The [src] really likes you! It now sees you as it's owner!")
			SET_LAZY(owner, H)
			if (map.civilizations)
				faction = H.civilization
			else
				faction = H.faction_text
			tamed = TRUE
			accolade_meet_mob(H, "herder")
			if (findtext(name, "Wild"))
				name = replacetext(name,"Wild", "[H]'s")
		return
/mob/living/simple_animal/complex_animal/attack_hand(var/mob/living/human/H as mob)
	..(H)
	onTouchedBy(H, H.a_intent)

/mob/living/simple_animal/complex_animal/attackby(var/obj/item/weapon/W as obj, var/mob/living/human/H as mob)
	if (can_be_tamed)
		if (H.a_intent == I_HELP)
			if (istype(W, /obj/item/weapon/reagent_containers/food))
				if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/meat))
					var/obj/item/weapon/reagent_containers/food/snacks/meat/MT = W
					if (MT.rotten)
						to_chat(H, "The meat is rotten! \The [src] doesn't want it...")
						taming(H, -1)
						return
					else if (MT.reagents.has_reagent("protein",1))
						nutrition += 18*MT.reagents.get_reagent_amount("protein")
						to_chat(H, "\The [src] eats \the [MT] and wags it's tail in happiness!")
						taming(H, 5)
						H.drop_from_inventory(W)
						qdel(W)
						return
				else
					to_chat(H, "\The [src] sniffs the [W] but does not eat it.")
					return
	..(W, H)
	onAttackedBy(H, W)

// movement detection
/mob/living/simple_animal/complex_animal/Move()
	. = ..()
	if (!.)
		return .
	// I used to do a 'in range(30, src)' check here, it caused MASSIVE cpu usage
	for (var/mob/living/L in living_complex_animal_list)
		if (L == src || L.z != z)
			continue
		if (istype(L, /mob/living/simple_animal/complex_animal))
			var/mob/living/simple_animal/complex_animal/C = L
			// range() can get extremely expensive so do this insteads
			var/dist_x = abs(x - C.x)
			var/dist_y = abs(y - C.y)
			if (prob(90) && dist_x <= C.sightrange && dist_y <= C.sightrange)
				C.remember_mob(src)
			else if (prob(45) && dist_x <= C.hearrange && dist_y <= C.hearrange)
				C.remember_mob(src)
			else if (prob(22) && dist_x <= C.smellrange && dist_y <= C.smellrange)
				C.remember_mob(src)
			else if (base_type == C.base_type)
				if (dist_x <= 10 && dist_y <= 10)
					C.onEveryBaseTypeMovement(src)
			else
				if (dist_x <= 10 && dist_y <= 10)
					C.onEveryXMovement(type)