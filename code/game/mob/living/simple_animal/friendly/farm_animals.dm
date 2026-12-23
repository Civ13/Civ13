/mob/living/simple_animal/proc/try_milk(var/obj/item/O, var/mob/user, var/datum/reagents/udder)
	if (!udder)
		return FALSE
	var/obj/item/weapon/reagent_containers/glass/G = O
	if (stat == CONSCIOUS && istype(G))
		if (!G.is_open_container())
			if (user.a_intent == I_HARM)
				return FALSE
			to_chat(user, SPAN_WARNING("Open \the [G] before milking."))
			return TRUE
		if (livestock_juvenile())
			to_chat(user, SPAN_RED("\The [src] is too young to milk."))
			return TRUE
		if (is_upset())
			to_chat(user, SPAN_WARNING("\The [src] is too frightened to stand still. Pet it, or leave it in peace for a while."))
			return TRUE
		// Only ask for what the container can hold, so a full one leaves the udder alone (#6320).
		var/free = G.reagents.get_free_space()
		if (free <= 0)
			to_chat(user, SPAN_RED("The [O] is full."))
			return TRUE
		if (!udder.has_reagent("milk"))
			to_chat(user, SPAN_RED("The udder is dry. Wait a bit."))
			return TRUE
		user.visible_message("<span class='notice'>[user] milks [src] using \the [O].</span>")
		udder.trans_id_to(G, "milk", min(rand(5,10), free))
		if (G.reagents.get_free_space() <= 0)
			to_chat(user, SPAN_RED("The [O] is full."))
		return TRUE
	return FALSE

/// Applies the young animal's living and dead sprites when its delayed age setup runs.
/mob/living/simple_animal/proc/set_juvenile_sprites(living_state, dead_state)
	icon_living = living_state
	icon_dead = dead_state
	gait_stop()
	icon_state = stat == DEAD ? icon_dead : icon_living

/mob/living/simple_animal/cattle
	ruminant = TRUE
	defensive_retaliation = TRUE
	var/plough = FALSE
	var/plough_raised = TRUE		//Lets make people access the Cattle Pulled Plough menu at first to familiarize
	var/plough_material
	var/plough_road = FALSE
	var/cattle_gender = null			//Nice info to have about the cattle. Will make it easier to work with
	var/calf = FALSE  //Each gender was taking this var
	fat_penalty = 1 //For balance reasons
	icon_state = "cow_random"

/mob/living/simple_animal/cattle/uses_defensive_retaliation()
	return !calf && ..()

/mob/living/simple_animal/cattle/New()
	..()
	if (type != /mob/living/simple_animal/cattle)
		return
	// Only the generic map spawner picks a random animal.
	spawn(5)
		if (prob(55))
			var/mob/living/simple_animal/cattle/cow/C = new(loc)
			if (prob(20))
				C.calf = TRUE
			else if (prob(10))
				C.pregnant = TRUE
		else
			var/mob/living/simple_animal/cattle/bull/B = new(loc)
			if (prob(20))
				B.calf = TRUE
		qdel(src)

/mob/living/simple_animal/cattle/cow
	name = "cow"
	cattle_gender = "female"
	desc = "Known for their milk, just don't tip them over."
	icon_state = "cow"
	icon_living = "cow"
	icon_dead = "cow_dead"
	icon_gib = "cow_gib"
	speak = list("moo?","moo","MOOOOOO")
	speak_emote = list("moos","moos hauntingly")
	emote_hear = list("brays")
	emote_see = list("shakes its head")
	speak_chance = TRUE
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 6
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	attacktext = "kicked"
	health = 50
	maxHealth = 50
	var/datum/reagents/udder/udder = null
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0
	mob_size = MOB_LARGE
	herbivore = 1
	wandersounds = list('sound/animals/cow/cow_1.ogg','sound/animals/cow/cow_2.ogg','sound/animals/cow/cow_3.ogg')

/mob/living/simple_animal/cattle/bull
	name = "bull"
	cattle_gender = "male"
	desc = "Good for meat."
	icon_state = "bull"
	icon_living = "bull"
	icon_dead = "bull_dead"
	icon_gib = "cow_gib"
	speak = list("moo?","moo","MOOOOOO")
	speak_emote = list("moos","moos hauntingly")
	emote_hear = list("brays")
	emote_see = list("shakes its head")
	speak_chance = TRUE
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 6
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	attacktext = "kicked"
	health = 65
	maxHealth = 65
	mob_size = MOB_LARGE
	herbivore = 1
	wandersounds = list('sound/animals/cow/cow_1.ogg','sound/animals/cow/cow_2.ogg','sound/animals/cow/cow_3.ogg')

/mob/living/simple_animal/cattle/death()
	..()
	if (plough)											//Dropping items after it dies
		if(plough_material == "iron")					//I should probably make it modular, but I'm tired
			new/obj/item/weapon/plough/iron(src.loc)
			plough_material = null				//Dropping two after dying without it
		else if (plough_material == "wood")
			new/obj/item/weapon/plough(src.loc)
			plough_material = null
		new/obj/item/stack/material/rope(src.loc)
		new/obj/item/stack/material/rope(src.loc)
		plough = FALSE

/mob/living/simple_animal/cattle/cow/death()

	cow_count -= src
	..()
/mob/living/simple_animal/cattle/cow/Destroy()

	cow_count -= src
	..()
/mob/living/simple_animal/cattle/bull/death()

	cow_count -= src
	..()
/mob/living/simple_animal/cattle/bull/Destroy()

	cow_count -= src
	..()
/mob/living/simple_animal/cattle/bull/New()
	cow_count |= src
	..()
	spawn(1)
		if (calf)
			set_juvenile_sprites("calf", "calf_dead")
			meat_amount = 2
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				calf = FALSE
				gait_stop()
				icon_state = "bull"
				icon_living = "bull"
				icon_dead = "bull_dead"
				mob_size = MOB_LARGE

/mob/living/simple_animal/cattle/cow/New()
	cow_count |= src
	udder = new(50)
	udder.my_atom = src
	..()
	spawn(1)
		if (calf)
			set_juvenile_sprites("calf", "calf_dead")
			meat_amount = 2
			udder.remove_reagent("milk")
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				calf = FALSE
				gait_stop()
				icon_state = "cow"
				icon_living = "cow"
				icon_dead = "cow_dead"
				mob_size = MOB_LARGE

/mob/living/simple_animal/cattle/cow/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (!try_milk(O, user, udder))
		..()
									// \/ port the ploughting for the whole cattle family
/mob/living/simple_animal/cattle/attackby(obj/item/weapon/plough/O as obj, var/mob/user as mob)
	if(calf)
		return
	if ((istype(O,/obj/item/weapon/plough) && !plough) && user.a_intent == I_HELP)	//makes sure that you'll bash your cow
		if(istype(user.l_hand, /obj/item/stack/material/rope/) || istype(user.r_hand, /obj/item/stack/material/rope/))
			if( user.a_intent == I_HELP )
				if(plough)
					return
				var/obj/item/stack/material/rope/NR
				to_chat(user, "You try to attach the plough to the cattle.")
				if(istype(user.l_hand, /obj/item/stack/material/rope/))	//Check in which hand is the rope to not mess up
					NR = user.l_hand
					if (NR.amount < 2)
						to_chat(user, SPAN_WARNING("You need at least a stack of 2 ropes on one of your hands in order to do this."))
						return
				else if(istype(user.r_hand, /obj/item/stack/material/rope/))
					NR = user.r_hand
					if (NR.amount < 2)
						to_chat(user, SPAN_WARNING("You need at least a stack of 2 ropes on one of your hands in order to do this."))
						return
				if (do_after(user,35,src))
					if (plough || stat == DEAD || QDELETED(O) || O.loc != user || QDELETED(NR) || NR.amount < 2)
						return
					if (NR.loc != user || (NR != user.l_hand && NR != user.r_hand))
						to_chat(user, SPAN_WARNING("Keep the rope in your other hand while fitting the plough."))
						return
					// Set only on success, so a refused second attach keeps the fitted plough's material.
					plough_material = istype(O, /obj/item/weapon/plough/iron) ? "iron" : "wood"
					NR.amount -= 2
					if (NR.amount <= 0)
						qdel(NR)			//When dealing with stack amount, it could stay as object with 0 amount
					qdel(O)
					gait_stop()
					if(cattle_gender == "female")
						icon_state = "cow_plough"
					else if(cattle_gender == "male")
						icon_state = "bull_plough"
					plough = TRUE
		else
			to_chat(user, "You need a rope to attach the plough to the cattle.")
	else
		..()						//If its not set here as new action, just assume the previous one for attackby

/mob/living/simple_animal/cattle/attack_hand(var/mob/user as mob)
	..()
	if(calf)
		return
	if ( user.a_intent == I_HELP && plough )
		var/plough_status
		if (plough_raised)
			plough_status = "Lower Plough"
		else							//Interactive menu vars
			plough_status = "Raise Plough"
		var/road_status
		if(plough_road)
			road_status = "Adjust to stop making Roads"
		else
			road_status = "Adjust to make Roads"
		var/choice1 = WWinput(usr, "What would you like to do with the cow's plough?", "Cattle Pulled Plough", "Remove", list("Remove", road_status, plough_status, "Cancel"))
		if (choice1 == "Remove")
			detach_plough(user)
		else if (choice1 == "Raise Plough")
			plough_raised = TRUE
		else if (choice1 == "Lower Plough")
			plough_raised = FALSE
		else if (choice1 == "Adjust to make Roads")
			plough_road = TRUE
		else if (choice1 == "Adjust to stop making Roads")
			plough_road = FALSE
		else
			return

// Two handlers can wait at once, and death drops the harness, so recheck after the wait.
/mob/living/simple_animal/cattle/proc/detach_plough(mob/user)
	to_chat(user, "You try to detach the plough from the cow.")
	if (!do_after(user, 35, src))
		return FALSE
	if (!plough || stat == DEAD)
		return FALSE
	plough = FALSE
	gait_stop()
	if (cattle_gender == "female")
		icon_state = "cow"
	else if (cattle_gender == "male")
		icon_state = "bull"
	new /obj/item/stack/material/rope(user.loc)
	new /obj/item/stack/material/rope(user.loc)
	if (plough_material == "iron")
		new /obj/item/weapon/plough/iron(user.loc)
	else if (plough_material == "wood")
		new /obj/item/weapon/plough(user.loc)
	plough_material = null
	return TRUE

/mob/living/simple_animal/cattle/proc/do_plough(atom/movable/O)
	if(plough && !plough_raised)
		var/plough_time = 48 //25% faster than the iron hand plough
		if (plough_material == "iron")
			plough_time /= 2 //Iron Plough is 2x faster
		if (simplehunger >= 500 && simplehunger <= 700)
			plough_time += plough_time * 0.25		//Hunger between 50% and 70%, receives a 25% penalty
		else if (simplehunger >= 200 && simplehunger < 500)
			plough_time += plough_time * 0.50		//Hunger between 20% and 50%, receives a 50% penalty
		else if (simplehunger >= 0 && simplehunger < 200)
			plough_time += plough_time * 0.75		//Hunger between 0% and 20%, receives a 75% penalty
		var/mob/living/simple_animal/cattle/L = O
		var/mob/living/L2 = L.pulledby
		var/turf/T = get_turf(src)
		var/road_mode = plough_road
		if (istype(T, /turf/floor/dirt/flooded) && !locate(/obj/covers/roads/dirt) in get_turf(O))
			if(do_after(L2, plough_time, src))				//ape double code to not let it build infinite roads over the other
				if (L.stat == CONSCIOUS && plough && !plough_raised && L.pulledby == L2 && plough_road == road_mode)		//no memes for dead cattle  working
					if (!road_mode)							//dirt/flooded needs to be away from other dirts because it's ploughted field
						T.till_into_field(/turf/floor/dirt/ploughed/flooded)	//returns a different ploughted field than the regular dirt
					else
						new/obj/covers/roads/dirt(O.loc)
					simplehunger -= 65		//The hunger rates regenerates after doing brute damage, that's why it can take more than 1000 simplehunger
					visible_message("[src] [pick("ploughs the field","runs the plough into the field","begins ploughing the field.","plows.")]")
		else if (istype(T, /turf/floor/dirt/underground) || locate(/obj/covers/roads/dirt) in get_turf(O))
			return										//I hate these double checks and same looking code
		else											//But its needed unless we rework the ploughing or turf
			if(do_after(L2, plough_time, src))
				if (L.stat == CONSCIOUS && plough && !plough_raised && L.pulledby == L2 && plough_road == road_mode)
					if (!road_mode)
						T.till_into_field(/turf/floor/dirt/ploughed)
					else
						new/obj/covers/roads/dirt(O.loc)
					simplehunger -= 65
					visible_message("[src] [pick("ploughs the field","runs the plough into the field","begins ploughing the field.","plows.")]")

/mob/living/simple_animal/cattle/Life()
	. = ..()
	if (stat == CONSCIOUS)
		if ( plough && pulledby)
			var/turf/plough_turf = get_turf(src)
			if ( istype(plough_turf, /turf/floor/grass/jungle) )
			else if ( istype(plough_turf, /turf/floor/dirt/burned) )			//Not very modular, since the plough process isn't
			else if ( istype(plough_turf, /turf/floor/dirt/jungledirt) )		//We can module all the checks if the soil is ploughtable
			else if (istype(plough_turf, /turf/floor/grass) && !istype(plough_turf, /turf/floor/grass/jungle))
				do_plough(src)			//Maybe add a Turf var or proc is_ploughtable?
			else if (istype(plough_turf, /turf/floor/dirt) && !(istype(plough_turf, /turf/floor/dirt/ploughed)) && !(istype(plough_turf, /turf/floor/dirt/dust)))
				do_plough(src)

/mob/living/simple_animal/cattle/cow/Life()
	. = ..()

	if (stat == CONSCIOUS)
		if (udder && prob(5) && !calf)
			udder.add_reagent("milk", livestock_yield(rand(5, 10)))
	else
		return

	if (overpopulationCountdown > 0) //don't do any checks while overpopulation is in effect
		overpopulationCountdown--
		return

	if (!pregnant && !livestock_juvenile() && cow_count.len < 39)
		var/nearbyObjects = range(1,src) //3x3 area around cow
		for(var/mob/living/simple_animal/cattle/bull/M in nearbyObjects)
			if (M.stat == CONSCIOUS && !M.livestock_juvenile())
				pregnant = TRUE
				birthCountdown = 600
				livestock_conceive(M) // the sire's line (livestock_genetics.dm)
				break

		if (pregnant)
			nearbyObjects = range(7,src) //15x15 area around cow

			var/cowCount = 0
			for(var/mob/living/simple_animal/cattle/cow/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					cowCount++

			for(var/mob/living/simple_animal/cattle/bull/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					cowCount++

			if (cowCount > livestock_crowd_cap(5) || animal_spot_crowded(src, 0)) // max 5 cows/bulls in a 15x15 area around cow
				overpopulationCountdown = 300
				pregnant = FALSE
	else if (pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/cattle/cow/C = new/mob/living/simple_animal/cattle/cow(loc)
				livestock_offspring(C) // the dam's and sire's lines (livestock_genetics.dm)
				C.calf = TRUE
			else
				var/mob/living/simple_animal/cattle/bull/B = new/mob/living/simple_animal/cattle/bull(loc)
				livestock_offspring(B) // the dam's and sire's lines (livestock_genetics.dm)
				B.calf = TRUE
			visible_message("A calf has been born!")

/mob/living/simple_animal/cattle/cow/attack_hand(mob/living/human/M as mob)
	if (!stat && M.a_intent == I_DISARM && icon_state != icon_dead)
		M.visible_message(SPAN_NOTICE("[M] tips over [src]."), SPAN_NOTICE("You tip over [src]."))
		Weaken(30)
		gait_stop()
		icon_state = icon_dead
		spawn(rand(20,50))
			if (!stat && M)
				gait_stop()
				if ( plough )
					icon_state = "cow_plough"
				else								//For some reason, updating the cow_work to icon_living doesn't work properly
					icon_state = icon_living
				var/list/responses = list(	"[src] looks at you imploringly.",
											"[src] looks at you pleadingly",
											"[src] looks at you with a resigned expression.",
											"[src] seems resigned to its fate.")
				to_chat(M, pick(responses))
	else
		..()

//pig
/mob/living/simple_animal/pig_boar
	defensive_retaliation = TRUE
	name = "pig boar"
	desc = "A small Mammal, with a stocky Body, Flat snout and small eyes they are a member of the Suidae Family."
	icon_state = "pig_boar"
	icon_living = "pig_boar"
	icon_dead = "pig_boar_dead"
	speak = list("OINK!","SQWEEEL!")
	emote_see = list("rolls on the ground", "lays with its belly up", "snorts")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 5
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	faction = list("neutral")
	attack_sound = 'sound/weapons/punch1.ogg'
	health = 60
	maxHealth = 60
	melee_damage_lower = 2
	melee_damage_upper = 6
	stop_automated_movement_when_pulled = 1
	mob_size = MOB_MEDIUM
	var/piglet = FALSE
	herbivore = 0 //if it eats grass of the floor (i.e. goats, cows)
	granivore = 1 //if it will be attracted to crops (i.e. rabbits, mice, birds)
	scavenger = 1 //if it will be attracted to trash, rotting meat, etc (mice, mosquitoes)
	carnivore = 1 //if it will be attracted to meat and dead bodies. Won't attack living animals by default.
	wandersounds = list('sound/animals/pig/pig_1.ogg','sound/animals/pig/pig_2.ogg')
	fat_extra = 2

/mob/living/simple_animal/pig_gilt
	defensive_retaliation = TRUE
	name = "pig gilt"
	desc = "A small Mammal, with a stocky Body, Flat snout and small eyes they are a member of the Suidae Family."
	icon_state = "pig_gilt"
	icon_living = "pig_gilt"
	icon_dead = "pig_gilt_dead"
	speak = list("OINK!","SQWEEEL!")
	emote_see = list("rolls on the ground", "lays with its belly up", "snorts")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 6
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	attacktext = "kicked"
	health = 60
	maxHealth = 60
	var/piglet = FALSE
	var/datum/reagents/udder/udder = null
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0
	mob_size = MOB_MEDIUM
	herbivore = 0 //if it eats grass of the floor (i.e. goats, cows)
	granivore = 1 //if it will be attracted to crops (i.e. rabbits, mice, birds)
	scavenger = 1 //if it will be attracted to trash, rotting meat, etc (mice, mosquitoes)
	carnivore = 1 //if it will be attracted to meat and dead bodies. Won't attack living animals by default.
	wandersounds = list('sound/animals/pig/pig_1.ogg','sound/animals/pig/pig_2.ogg')
	fat_extra = 2

/mob/living/simple_animal/pig_boar/uses_defensive_retaliation()
	return !piglet && ..()

/mob/living/simple_animal/pig_gilt/uses_defensive_retaliation()
	return !piglet && ..()

/mob/living/simple_animal/pig_gilt/death()

	pig_count -= src
	..()
/mob/living/simple_animal/pig_boar/death()

	pig_count -= src
	..()
/mob/living/simple_animal/pig_gilt/Destroy()

	pig_count -= src
	..()
/mob/living/simple_animal/pig_boar/Destroy()

	pig_count -= src
	..()
/mob/living/simple_animal/pig_boar/New()
	pig_count |= src
	..()
	spawn(1)
		if (piglet)
			set_juvenile_sprites("pig_piglet", "pig_piglet_dead")
			meat_amount = 2
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				piglet = FALSE
				gait_stop()
				icon_state = "pig_boar"
				icon_living = "pig_boar"
				icon_dead = "pig_boar_dead"
				mob_size = MOB_MEDIUM

/mob/living/simple_animal/pig_gilt/New()
	pig_count |= src
	udder = new(50)
	udder.my_atom = src
	..()
	spawn(1)
		if (piglet)
			set_juvenile_sprites("pig_piglet", "pig_piglet_dead")
			meat_amount = 2
			udder.remove_reagent("milk")
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				piglet = FALSE
				gait_stop()
				icon_state = "pig_gilt"
				icon_living = "pig_gilt"
				icon_dead = "pig_gilt_dead"
				mob_size = MOB_MEDIUM

/mob/living/simple_animal/pig_gilt/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (!try_milk(O, user, udder))
		..()

/mob/living/simple_animal/pig_gilt/Life()
	. = ..()
	if (stat == CONSCIOUS)
		if (udder && prob(5) && !piglet)
			udder.add_reagent("milk", livestock_yield(rand(5, 10)))
	else
		return

	if (overpopulationCountdown > 0) //don't do any checks while overpopulation is in effect
		overpopulationCountdown--
		return

	if (!pregnant && !livestock_juvenile() && pig_count.len < 32)
		var/nearbyObjects = range(1,src) //3x3 area around pig
		for(var/mob/living/simple_animal/pig_boar/M in nearbyObjects)
			if (M.stat == CONSCIOUS && !M.livestock_juvenile())
				pregnant = TRUE
				birthCountdown = 600
				livestock_conceive(M) // the sire's line (livestock_genetics.dm)
				break

		if (pregnant)
			nearbyObjects = range(7,src) //15x15 area around pig

			var/pigCount = 0
			for(var/mob/living/simple_animal/pig_gilt/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					pigCount++

			for(var/mob/living/simple_animal/pig_boar/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					pigCount++

			if (pigCount > livestock_crowd_cap(5) || animal_spot_crowded(src, 0)) // max 5 pig_boars/pig_gilts in a 15x15 area around pig gilt
				overpopulationCountdown = 300
				pregnant = FALSE
	else if (pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/pig_gilt/C = new/mob/living/simple_animal/pig_gilt(loc)
				livestock_offspring(C) // the dam's and sire's lines (livestock_genetics.dm)
				C.piglet = TRUE
			else
				var/mob/living/simple_animal/pig_boar/B = new/mob/living/simple_animal/pig_boar(loc)
				livestock_offspring(B) // the dam's and sire's lines (livestock_genetics.dm)
				B.piglet = TRUE
			visible_message("A piglet has been born!")

/mob/living/simple_animal/boar_boar
	name = "boar"
	desc = "A small, wooly mammal with a stocky body, long snout, and small eyes. They are a member of the Suidae family."
	icon_state = "boar_boar"
	icon_living = "boar_boar"
	icon_dead = "boar_dead"
	speak = list("Gweeeeiiirrr!","Ghhhhhhh!","Oeerrrrhhh!")
	emote_see = list("rolls on the ground", "lays with its belly up", "snorts")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 3
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	faction = list("neutral")
	attack_sound = 'sound/weapons/punch1.ogg'
	health = 150
	maxHealth = 150
	melee_damage_lower = 8
	melee_damage_upper = 15
	stop_automated_movement_when_pulled = 1
	mob_size = MOB_MEDIUM
	var/piglet = FALSE
	herbivore = 0 //if it eats grass of the floor (i.e. goats, cows)
	granivore = 1 //if it will be attracted to crops (i.e. rabbits, mice, birds)
	scavenger = 1 //if it will be attracted to trash, rotting meat, etc (mice, mosquitoes)
	carnivore = 1 //if it will be attracted to meat and dead bodies. Won't attack living animals by default.
	predatory_carnivore = 1
	behaviour = "defends"
	wandersounds = list('sound/animals/pig/pig_1.ogg','sound/animals/pig/pig_2.ogg')
	fat_extra = 2

/mob/living/simple_animal/boar_boar/proc/start_piglet_growth()
	if (stat == DEAD)
		return
	piglet = TRUE
	gait_stop()
	icon_state = "boar_piglet"
	icon_living = "boar_piglet"
	icon_dead = "pig_piglet_dead"
	meat_amount = 2
	mob_size = MOB_SMALL
	addtimer(CALLBACK(src, PROC_REF(finish_piglet_growth)), 3000, TIMER_UNIQUE)

/mob/living/simple_animal/boar_boar/proc/finish_piglet_growth()
	if (!piglet || stat == DEAD)
		return
	piglet = FALSE
	gait_stop()
	icon_state = initial(icon_state)
	icon_living = initial(icon_living)
	icon_dead = initial(icon_dead)
	meat_amount = initial(meat_amount)
	mob_size = initial(mob_size)

/mob/living/simple_animal/boar_boar/after_load()
	. = ..()
	if (piglet)
		start_piglet_growth()

/mob/living/simple_animal/boar_gilt
	name = "boar gilt"
	desc = "A small, wooly mammal with a stocky body, long snout, and small eyes. They are a member of the Suidae family."
	icon_state = "boar_gilt"
	icon_living = "boar_gilt"
	icon_dead = "boar_dead"
	speak = list("Gweeeeiiirrr!","Ghhhhhhh!","Oeerrrrhhh!")
	emote_see = list("rolls on the ground", "lays with its belly up", "snorts")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 3
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	attacktext = "kicked"
	health = 60
	maxHealth = 60
	var/piglet = FALSE
	var/datum/reagents/udder/udder = null
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0
	mob_size = MOB_MEDIUM
	herbivore = 0 //if it eats grass of the floor (i.e. goats, cows)
	granivore = 1 //if it will be attracted to crops (i.e. rabbits, mice, birds)
	scavenger = 1 //if it will be attracted to trash, rotting meat, etc (mice, mosquitoes)
	carnivore = 1 //if it will be attracted to meat and dead bodies. Won't attack living animals by default.
	behaviour = "defends"
	wandersounds = list('sound/animals/pig/pig_1.ogg','sound/animals/pig/pig_2.ogg')
	fat_extra = 2

/mob/living/simple_animal/boar_gilt/death()

	boar_count -= src
	..()
/mob/living/simple_animal/boar_boar/death()

	boar_count -= src
	..()
/mob/living/simple_animal/boar_gilt/Destroy()

	boar_count -= src
	..()
/mob/living/simple_animal/boar_gilt/New()
	boar_count |= src
	udder = new(50)
	udder.my_atom = src
	..()
	spawn(1)
		if (piglet)
			set_juvenile_sprites("boar_piglet", "pig_piglet_dead")
			meat_amount = 2
			udder.remove_reagent("milk")
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				piglet = FALSE
				gait_stop()
				icon_state = "boar_gilt"
				icon_living = "boar_gilt"
				icon_dead = "boar_dead"
				mob_size = MOB_MEDIUM

/mob/living/simple_animal/boar_gilt/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (!try_milk(O, user, udder))
		..()

/mob/living/simple_animal/boar_gilt/Life()
	. = ..()
	if (stat == CONSCIOUS)
		if (udder && prob(5) && !piglet)
			udder.add_reagent("milk", livestock_yield(rand(5, 10)))
	else
		return

	if (overpopulationCountdown > 0) //don't do any checks while overpopulation is in effect
		overpopulationCountdown--
		return

	if (!piglet && !pregnant && boar_count.len < 45)
		var/nearbyObjects = range(1,src) //3x3 area around pig
		for(var/mob/living/simple_animal/boar_boar/M in nearbyObjects)
			if (M.stat == CONSCIOUS && !M.piglet)
				pregnant = TRUE
				birthCountdown = 600
				livestock_conceive(M) // the sire's line (livestock_genetics.dm)
				break

		if (pregnant)
			nearbyObjects = range(7,src) //15x15 area around pig

			var/pigCount = 0
			for(var/mob/living/simple_animal/boar_gilt/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					pigCount++

			for(var/mob/living/simple_animal/boar_boar/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					pigCount++

			if (pigCount > livestock_crowd_cap(5) || animal_spot_crowded(src, 0)) // max 5 boar_boars/boar_gilt in a 15x15 area around boar gilt
				overpopulationCountdown = 300
				pregnant = FALSE
	else if (pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/boar_gilt/C = new/mob/living/simple_animal/boar_gilt(loc)
				livestock_offspring(C) // the dam's and sire's lines (livestock_genetics.dm)
				C.piglet = TRUE
			else
				var/mob/living/simple_animal/boar_boar/B = new/mob/living/simple_animal/boar_boar(loc)
				livestock_offspring(B) // the dam's and sire's lines (livestock_genetics.dm)
				B.start_piglet_growth()
			visible_message("A boar piglet has been born!")


//goat
/mob/living/simple_animal/goat
	ruminant = TRUE
	defensive_retaliation = TRUE
	name = "goat ram"
	desc = "A male goat. Not known for their pleasant disposition."
	icon_state = "goat_ram"
	icon_living = "goat_ram"
	icon_dead = "goat_ram_dead"
	speak = list("EHEHEHEHEH","eh?")
	speak_emote = list("brays")
	emote_hear = list("brays")
	emote_see = list("shakes its head", "stamps a foot", "glares around")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 3
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	faction = list("neutral")
	attacktext = "kicks"
	attack_sound = 'sound/weapons/punch1.ogg'
	health = 40
	maxHealth = 40
	melee_damage_lower = 2
	melee_damage_upper = 6
	stop_automated_movement_when_pulled = 1
	var/datum/reagents/udder/udder = null
	mob_size = MOB_MEDIUM
	var/lamb = FALSE
	herbivore = 1
	wandersounds = list('sound/animals/goat/goat_1.ogg','sound/animals/goat/goat_2.ogg','sound/animals/goat/goat_3.ogg')

/mob/living/simple_animal/goat/uses_defensive_retaliation()
	return !lamb && ..()

/mob/living/simple_animal/goat/New()
	goat_count |= src
	..()
	spawn(1)
		if (lamb)
			set_juvenile_sprites("goat_lamb", "goat_lamb_dead")
			wandersounds = list('sound/animals/goat/baby_goat_1.ogg','sound/animals/goat/baby_goat_2.ogg')
			meat_amount = 2
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				lamb = FALSE
				gait_stop()
				icon_state = "goat_ram"
				icon_living = "goat_ram"
				icon_dead = "goat_ram_dead"
				mob_size = MOB_MEDIUM
				wandersounds = list('sound/animals/goat/goat_1.ogg','sound/animals/goat/goat_2.ogg','sound/animals/goat/goat_3.ogg')

/mob/living/simple_animal/goat/female
	name = "goat ewe"
	desc = "A female goat. You can milk it."
	icon_state = "goat_ewe"
	icon_living = "goat_ewe"
	icon_dead = "goat_ewe_dead"
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0

/mob/living/simple_animal/goat/death()

	goat_count -= src
	..()
/mob/living/simple_animal/goat/Destroy()

	goat_count -= src
	..()
/mob/living/simple_animal/goat/female/New()
	udder = new(50)
	udder.my_atom = src
	..()
	spawn(1)
		if (lamb)
			set_juvenile_sprites("goat_lamb", "goat_lamb_dead")
			meat_amount = 2
			udder.remove_reagent("milk")
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				lamb = FALSE
				gait_stop()
				icon_state = "goat_ewe"
				icon_living = "goat_ewe"
				icon_dead = "goat_ewe_dead"
				mob_size = MOB_MEDIUM
/mob/living/simple_animal/goat/female/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (try_milk(O, user, udder))
		return
	..()

/mob/living/simple_animal/goat/female/Life()
	. = ..()
	if (stat == CONSCIOUS && !lamb)
		if (udder && prob(5))
			udder.add_reagent("milk", livestock_yield(rand(3, 5)))

	if (overpopulationCountdown > 0) //don't do any checks while overpopulation is in effect
		overpopulationCountdown--
		return

	if (!pregnant && !livestock_juvenile() && goat_count.len < 45)
		var/nearbyObjects = range(1,src) //3x3 area around animal
		for(var/mob/living/simple_animal/goat/M in nearbyObjects)
			if (M.stat == CONSCIOUS && !M.livestock_juvenile() && !istype(M, /mob/living/simple_animal/goat/female))
				pregnant = TRUE
				birthCountdown = 600 // life ticks once per 2 seconds, 300 == 10 minutes
				livestock_conceive(M) // the sire's line (livestock_genetics.dm)
				break

		if (pregnant)
			nearbyObjects = range(7,src) //15x15 area around animal

			var/goatCount = 0
			for(var/mob/living/simple_animal/goat/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					goatCount++


			if (goatCount > livestock_crowd_cap(5) || animal_spot_crowded(src, 0)) // max 5 cows/bulls in a 15x15 area around
				overpopulationCountdown = 300 // 5 minutes
				pregnant = FALSE
	else if (pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/goat/C = new/mob/living/simple_animal/goat(loc)
				livestock_offspring(C) // the dam's and sire's lines (livestock_genetics.dm)
				C.lamb = TRUE
			else
				var/mob/living/simple_animal/goat/female/B = new/mob/living/simple_animal/goat/female(loc)
				livestock_offspring(B) // the dam's and sire's lines (livestock_genetics.dm)
				B.lamb = TRUE
			visible_message("A goat lamb has been born!")

//sheep
/mob/living/simple_animal/sheep
	ruminant = TRUE
	defensive_retaliation = TRUE
	name = "sheep ram"
	desc = "A male sheep. Good for wool."
	icon_state = "sheep_ram"
	icon_living = "sheep_ram"
	icon_dead = "sheep_ram_dead"
	speak = list("EHEHEHEHEH","eh?")
	speak_emote = list("brays")
	emote_hear = list("brays")
	emote_see = list("shakes its head", "stamps a foot", "glares around")
	speak_chance = 1
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 3
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	faction = list("neutral")
	attacktext = "kicks"
	attack_sound = 'sound/weapons/punch1.ogg'
	health = 40
	maxHealth = 40
	melee_damage_lower = 2
	melee_damage_upper = 6
	stop_automated_movement_when_pulled = 1
	var/datum/reagents/udder/udder = null
	mob_size = MOB_MEDIUM
	var/lamb = FALSE
	herbivore = 1
	var/sheared = FALSE
	var/tmp/wool_regrowth_pending = FALSE
	wandersounds = list('sound/animals/sheep/sheep_1.ogg','sound/animals/sheep/sheep_2.ogg')

/mob/living/simple_animal/sheep/uses_defensive_retaliation()
	return !lamb && ..()

// Picks the body sprites, then lets the base proc show icon_dead on a corpse.
/mob/living/simple_animal/sheep/update_icons()
	// There is no separate shorn lamb sprite. Keep showing its age until it grows up.
	if (lamb)
		icon_living = "sheep_lamb"
	else if (sheared)
		icon_living = "[adult_sheep_state()]_sheared"
	else
		icon_living = adult_sheep_state()
	icon_dead = "[icon_living]_dead"
	if (stat != DEAD)
		gait_stop()
		icon_state = icon_living
	..()

/mob/living/simple_animal/sheep/proc/adult_sheep_state()
	return "sheep_ram"

/mob/living/simple_animal/sheep/female/adult_sheep_state()
	return "sheep_ewe"

/mob/living/simple_animal/sheep/female
	name = "sheep ewe"
	desc = "A female sheep. You can milk it."
	icon_state = "sheep_ewe"
	icon_living = "sheep_ewe"
	icon_dead = "sheep_ewe_dead"
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0
/mob/living/simple_animal/sheep/death()

	sheep_count -= src
	..()
/mob/living/simple_animal/sheep/Destroy()

	sheep_count -= src
	..()
/mob/living/simple_animal/sheep/New()
	sheep_count |= src
	..()
	spawn(1)
		if (lamb)
			set_juvenile_sprites("sheep_lamb", "sheep_lamb_dead")
			meat_amount = 2
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				lamb = FALSE
				mob_size = MOB_MEDIUM
				update_icons()
/mob/living/simple_animal/sheep/female/New()
	udder = new(50)
	udder.my_atom = src
	..()
	spawn(1)
		if (lamb)
			set_juvenile_sprites("sheep_lamb", "sheep_lamb_dead")
			meat_amount = 2
			udder.remove_reagent("milk")
			mob_size = MOB_SMALL
			spawn(3000)
				if (stat == DEAD) // a corpse keeps its sprite
					return
				lamb = FALSE
				mob_size = MOB_MEDIUM
				update_icons()

/mob/living/simple_animal/sheep/after_load()
	. = ..()
	// Refresh stale sprites from saved age and fleece without changing corpses.
	if (stat != DEAD)
		update_icons()
	// Saved sheep keep their fleece state; timers are rebuilt after restoration.
	regrowth()

/mob/living/simple_animal/sheep/proc/regrowth()
	if (stat == DEAD || !sheared || wool_regrowth_pending)
		return
	wool_regrowth_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(finish_wool_regrowth)), 4800)

/mob/living/simple_animal/sheep/proc/finish_wool_regrowth()
	wool_regrowth_pending = FALSE
	if (stat == DEAD || !sheared) // a corpse keeps its sprite
		return
	sheared = FALSE
	update_icons()

/mob/living/simple_animal/sheep/female/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (istype(O, /obj/item/weapon/reagent_containers/glass))
		if (try_milk(O, user, udder))
			return
	else if (istype(O, /obj/item/weapon/shears) && sheared == FALSE)
		to_chat(user, "You start shearing \the [src]...")
		if (do_after(user, 150, src) && sheared == FALSE)
			to_chat(user, "You finish shearing \the [src].")
			sheared = TRUE
			update_icons()
			regrowth()
			new/obj/item/stack/material/wool(get_turf(src), livestock_yield_count(1))
			return
	else
		..()
/mob/living/simple_animal/sheep/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (istype(O, /obj/item/weapon/shears) && sheared == FALSE)
		to_chat(user, "You start shearing \the [src]...")
		if (do_after(user, 150, src) && sheared == FALSE)
			to_chat(user, "You finish shearing \the [src].")
			sheared = TRUE
			update_icons()
			regrowth()
			new/obj/item/stack/material/wool(get_turf(src), livestock_yield_count(1))
			return
	else
		..()

/mob/living/simple_animal/sheep/female/Life()
	. = ..()
	if (stat == CONSCIOUS && !lamb)
		if (udder && prob(2))
			udder.add_reagent("milk", livestock_yield(rand(3, 5)))

	if (overpopulationCountdown > 0) //don't do any checks while overpopulation is in effect
		overpopulationCountdown--
		return

	// Lambs neither conceive nor sire until they mature.
	if (!pregnant && !lamb && sheep_count.len < 58)
		var/nearbyObjects = range(1,src) //3x3 area around animal
		for(var/mob/living/simple_animal/sheep/M in nearbyObjects)
			if (M.stat == CONSCIOUS && !M.lamb && !istype(M, /mob/living/simple_animal/sheep/female))
				pregnant = TRUE
				birthCountdown = 600 // life ticks once per 2 seconds, 300 == 10 minutes
				livestock_conceive(M) // the sire's line (livestock_genetics.dm)
				break

		if (pregnant)
			nearbyObjects = range(7,src) //15x15 area around animal

			var/sheepCount = 0
			for(var/mob/living/simple_animal/sheep/M in nearbyObjects)
				if (M.stat == CONSCIOUS)
					sheepCount++


			if (sheepCount > livestock_crowd_cap(5) || animal_spot_crowded(src, 0)) // max 5 cows/bulls in a 15x15 area around
				overpopulationCountdown = 300 // 5 minutes
				pregnant = FALSE
	else if (pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/sheep/C = new/mob/living/simple_animal/sheep(loc)
				livestock_offspring(C) // the dam's and sire's lines (livestock_genetics.dm)
				C.lamb = TRUE
			else
				var/mob/living/simple_animal/sheep/female/B = new/mob/living/simple_animal/sheep/female(loc)
				livestock_offspring(B) // the dam's and sire's lines (livestock_genetics.dm)
				B.lamb = TRUE
			visible_message("A sheep lamb has been born!")
/mob/living/simple_animal/camel
	ruminant = TRUE
	defensive_retaliation = TRUE
	name = "camel"
	desc = "Good for meat."
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "camel"
	icon_living = "camel"
	icon_dead = "camel_dead"
	icon_gib = "camel_dead"
	speak = list("MMMMMHM","brooo","BRBRBRBRR!")
	speak_emote = list("grunts")
	emote_hear = list("grunts")
	emote_see = list("shakes its head")
	speak_chance = TRUE
	move_to_delay = 8
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	meat_amount = 6
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "kicks"
	attacktext = "kicked"
	var/packed = FALSE
	health = 110
	maxHealth = 110
	mob_size = MOB_LARGE
	var/max_content_size = 35
	var/content_size = 0
	var/list/packed_items = list()
	herbivore = 1
	fat_extra = 3

/mob/living/simple_animal/camel/attackby(var/obj/item/O as obj, var/mob/user as mob)
	if (!stat && user.a_intent == I_HELP && icon_state != icon_dead && !istype(O, /obj/item/weapon/leash))
		if (content_size + O.w_class > max_content_size)
			to_chat(user, "The camel is too burdened already!")
			return
		else
			content_size += O.w_class
			visible_message("[user] places \the [O] on the camel's back.","You put \the [O] on the camel's back.")
			packed_items += O
			user.drop_from_inventory(O)
			O.forceMove(locate(0,0,0))
			packed = TRUE
			update_icons()
	else
		..()
/mob/living/simple_animal/camel/update_icons()
	if (stat != DEAD)
		gait_stop()
		icon_state = packed ? "pack_camel" : "camel"
	..() // a dead camel shows icon_dead

/mob/living/simple_animal/camel/verb/remove_from_storage()
	set category = null
	set name = "Remove Pack"
	set src in range(2)
	if (!content_size)
		to_chat(usr, "The camel is not carrying anything.")
		return
	else
		var/list/choicelist = list("Cancel")
		for (var/obj/item/IT in packed_items)
			choicelist += IT.name
		var/choice1 = WWinput(usr, "What do you want to remove from the camel's pack?", "Camel Pack", "Cancel", choicelist)
		if (!choice1 || choice1 == "Cancel")
			return
		// The menu waits on the player: the camel must still be within the verb's range.
		if (!usr || usr.stat || QDELETED(src) || usr.z != z || !within_reach(src, usr, 2))
			return
		else
			for (var/obj/item/ITS in packed_items)
				if (ITS.name == choice1)
					if (!ITS.persistence_set_loc(get_turf(usr))) return FALSE
					packed_items -= ITS
					visible_message("[usr] removes \the [ITS] from the camel's back.","You remove \the [ITS] from the camel's back.")
					content_size -= ITS.w_class
					if (!content_size)
						packed = FALSE
						update_icons()
					return
