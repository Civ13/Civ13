//Dog
/mob/living/simple_animal/pet/dog
	name = "beagle"
	desc = "A cute beagle."
	icon_state = "beagle"
	item_state = "beagle"
	icon_living = "beagle"
	icon_dead = "beagle_dead"
	speak = list("Woof!","Wip!","rrr!","WOOF!")
	speak_emote = list("barks", "pants")
	emote_hear = list("barks","pants")
	emote_see = list("sniffs the floor", "wags it's tail")
	speak_chance = TRUE
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	flee_message = "Wip wip!"
	minbodytemp = 223		//Below -50 Degrees Celsius
	maxbodytemp = 323	//Above 50 Degrees Celsius
	mob_size = MOB_SMALL
	possession_candidate = TRUE
	carnivore = 1

/mob/living/simple_animal/pet/dog/Life()
	//MICE!
	if ((loc) && isturf(loc))
		if (!stat && !resting && !buckled)
			for (var/mob/living/simple_animal/mouse/M in storey_contents(loc, src))
				if (!M.stat && npc_subtile_contact_settled(M) && storey_same_actual_floor(src, M))
					M.splat()
					visible_emote(pick("bites \the [M]!","toys with \the [M].","chomps on \the [M]!"))
					M.apply_damage(1, BRUTE)
					npc_set_movement_target(null)
					stop_automated_movement = FALSE
					break

	..()

	if (incapacitated())
		return

	turns_since_scan++
	if (turns_since_scan > 5)
		if (!resting && !buckled)
			for (var/mob/living/simple_animal/A in oview(src, 7))
				if (A.stat >= DEAD || !same_storey(src, A))
					continue
				if (istype(A, /mob/living/simple_animal/mouse) && get_dist(src, A) <= 5)
					if (prob(15))
						audible_emote(pick("growls!", "barks fiercely at the [A]!", "eyes [A] and sniffs the floor!"))
						playsound(src.loc, 'sound/animals/dog/dogbark1.ogg', 100, TRUE, 3)
					break
				if (istype(A, /mob/living/simple_animal/pet/cat) && get_dist(src, A) <= 5)
					if (prob(35))
						audible_emote(pick("growls!", "barks fiercely at the [A]!", "eyes [A] attentively!"))
						playsound(src.loc, 'sound/animals/dog/dogbark1.ogg', 100, TRUE, 3)
					break
				if (istype(A, /mob/living/simple_animal/hostile))
					if (prob(35))
						audible_emote(pick("barks in fear!", "smells something!"))
						playsound(src.loc, 'sound/animals/dog/dogbark2.ogg', 100, TRUE, 3)
					break
		if (npc_subtile_enabled || npc_subtile_continuous_legacy_ready("pet"))
			if (npc_subtile_pet_enabled)
				npc_subtile_stop_pet_walk()
			walk(src, 0)
			turns_since_scan = FALSE

			if (flee_target) //fleeing takes precedence
				handle_flee_target()
			else
				handle_movement_target()
		else
			turns_since_scan = FALSE
