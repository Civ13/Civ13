#define COMMAND_LEVEL_1 4
#define COMMAND_LEVEL_2 3
#define COMMAND_LEVEL_3 2
#define COMMAND_LEVEL_4 1

/mob/living/simple_animal/complex_animal/dog
	icon_state = "corgi"
	resting_state = "corgi-lying"
	wander = FALSE
	can_be_tamed = TRUE

	// COMMANDS
	// format is "word;jobtitle&jobtitle;proc"
	// special values that are permitted for jobtitle are:
		//'master' - the dog's owner
		//'team' - anyone on the dog's faction
		//'everyone' - anyone at all
		//'default' - alias for "master"

	var/list/commands = list(
	"attack;default;attack", // attack armed enemies
	"kill;default;kill", // attack enemies, armed or unarmed
	"guard;default;guard", // attack people who come into our area
	"patrol;default;patrol", // wander around the base, overlaps with other cmds
	"stop patrolling;default;stop_patrol",
	"be passive;default;passive", // only attack in self-defense
	"stop everything;default;stop", // stop doing everything
	"follow;default;follow", // makes the dog follow you
	"stop following;default;stop_following", // makes the stop following who its following
	"prioritize following;default;prioritize_following",
	"prioritize attacking;default;prioritize_attacking"
	)

	faction = null

	var/attack_mode = "guard"
	var/patrolling = FALSE
	var/following = null

	var/prioritizes = "attacking"
	
	var/pounce_range = 3 // How far the mob can be away from a target in order for it to pounce
	var/tmp/bite_order_epoch = 0
	var/next_shred = -1 

	var/last_patrol_area = null

	var/command_levels = list() // "command" = COMMAND_LEVEL

	var/next_bork = -1

	var/atom/walking_to = null

	var/race = "corgi"
	maxHealth = 55
	health = 55
	mob_size = MOB_MEDIUM

/mob/living/simple_animal/complex_animal/dog/New()
	..()
	icon_state = "[race]"
	resting_state = "[race]_rest"
	dead_state = "[race]_dead"
	icon_living = icon_state
	icon_dead = dead_state
	dog_mob_list += src
	update_icons()


/mob/living/simple_animal/complex_animal/dog/Del()
	dog_mob_list -= src
	..()

/// Verb that lets the player give this animal a name.
/mob/living/simple_animal/verb/name_pet()
	set category = null
	set name = "Name"
	set desc = "Name this animal."

	set src in view(1)
	if (!istype(usr, /mob/living/human))
		return
	var/mob_factions = "none"
	if (istype(usr, /mob/living/human))
		var/mob/living/human/H = usr
		if (map.civilizations)
			mob_factions = H.civilization
		else if (map.ID == MAP_THE_ART_OF_THE_DEAL)
			mob_factions = H.civilization
		else
			mob_factions = H.faction_text
	if (istype(src, /mob/living/simple_animal/complex_animal))
		var/mob/living/simple_animal/complex_animal/CA = src
		if (CA.owner || (mob_factions == faction))
			var/yn = player_input(usr, "Name this [src]?", null, null, "anything", list("Yes", "No"), FALSE)
			if (yn == "Yes")
				var/_name = player_input(usr, "What name?", null, null, "text", null, FALSE)
				name = sanitize(_name, 50)
				return
		else
			to_chat(usr, "You can't name this [src], as it does not belong to you or your faction.")
			return
	else
		if (name == initial(name) && !istype(src, /mob/living/simple_animal/hostile) && !istype(src, /mob/living/simple_animal/mosquito))
			var/yn = player_input(usr, "Name this [src]?", null, null, "anything", list("Yes", "No"), FALSE)
			if (yn == "Yes")
				var/_name = player_input(usr, "What name?", null, null, "text", null, FALSE)
				name = sanitize(_name, 50)
				return
	return
/// Returns TRUE when H's rank is one of ranks and may command this dog.
/mob/living/simple_animal/complex_animal/dog/proc/check_can_command(var/list/ranks, var/mob/living/human/H)
	if (!islist(ranks))
		. = list()
		. += ranks
		ranks = .
	var/mob_faction = "none"
	if (map.civilizations)
		mob_faction = H.civilization
	else if (map.ID == MAP_THE_ART_OF_THE_DEAL)
		mob_faction = H.civilization
	else
		mob_faction = H.faction_text
	// no 'else's here, because we accept multiple ranks

	if (ranks.Find("master"))
		if (H == owner || (!owner && mob_faction == faction))
			return TRUE

	if (ranks.Find("team"))
		if (mob_faction == faction)
			return TRUE

	if (ranks.Find("everyone"))
		return TRUE
	return FALSE

// types of dogs

/mob/living/simple_animal/complex_animal/dog/german_shepherd
	name = "Wild German Shepherd"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "german_shepherd"
	race = "german_shepherd"
	tameminimum = 100

/mob/living/simple_animal/complex_animal/dog/samoyed
	name = "Wild Samoyed"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "samoyed"
	race = "samoyed"
	tameminimum = 125

/mob/living/simple_animal/complex_animal/dog/samoyed/russian
	faction = RUSSIAN
	tamed = 200
	name = "Samoyed guard dog"
	starves = FALSE

/mob/living/simple_animal/complex_animal/dog/wolf
	name = "Wild Wolf"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "greywolf"
	race = "greywolf"
	tameminimum = 200
	maxHealth = 65
	health = 65

/mob/living/simple_animal/complex_animal/dog/beagle
	name = "Wild Beagle"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "beagle"
	race = "beagle"
	tameminimum = 75
	mob_size = MOB_SMALL
	maxHealth = 50
	health = 50

/mob/living/simple_animal/complex_animal/dog/pug
	name = "Wild Pug"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "pug"
	race = "pug"
	tameminimum = 70
	maxHealth = 45
	health = 45
	mob_size = MOB_SMALL

/mob/living/simple_animal/complex_animal/dog/bullterrier
	name = "Wild Bull Terrier"
	faction = null
	allow_moving_outside_home = TRUE
	attack_mode = -1
	icon_state = "bullterrier"
	race = "bullterrier"
	tameminimum = 100
	maxHealth = 100
	health = 100
	mob_size = MOB_SMALL

// "Backend" procs

// parse messages that people say (WIP)
	// needs faction, friendly, etc support
	// commands list needs to be filled
/// Handles message spoken by H as a command to the dog when it ends with an exclamation mark.
/mob/living/simple_animal/complex_animal/dog/proc/hear_command(var/message, var/mob/living/human/H)
	if (!faction)
		return
	if (!dd_hassuffix(message, "!"))
		return
	message = copytext(message, TRUE, length(message))
//	to_chat(world, "1. [message]")
	// parse message into a command
	if (stat == CONSCIOUS)
	//	to_chat(world, "2. [src]")
		for (var/command in commands)
			var/list/parts = splittext(command, ";")
			var/req_word = lowertext(parts[1])
			var/list/req_ranks = splittext(parts[2], "&")
			if (!islist(req_ranks))
				. = list()
				. += req_ranks
				req_ranks = .

			for (var/RR in req_ranks)
			//	to_chat(world, "2.5: [RR]")
				req_ranks += lowertext(RR)
				req_ranks -= RR

			// DEBUG BLOCK
			var/d1 = ""
			for (var/RR in req_ranks)
				d1 += RR
				d1 += ";"
		//	to_chat(world, "2.6: [d1]")
			// END DEBUG BLOCK

			for (var/RR in req_ranks)
				if (RR == "default")
					req_ranks += "master"
					req_ranks -= RR

			// DEBUG BLOCK
			d1 = ""
			for (var/RR in req_ranks)
				d1 += RR
				d1 += ";"

			var/_call = parts[3]

			var/list/command_types = list(
				"attack_mode" = list("attack", "kill", "guard"),
				"patrol" = list("patrol", "stop patrolling"),
				"anything" = list("be passive", "stop everything",
					"follow", "stop following"))

			if (dd_hasprefix(lowertext(message), req_word) || lowertext(message) == req_word)
			//	to_chat(world, "4. [message] v. [req_word]")

				var/command_type_sublist = null
				for (var/key in command_types)
					if (locate(req_word) in command_types[key])
						command_type_sublist = key

				var/command_level_to_dog = COMMAND_LEVEL_4

				if (H == owner)
					command_level_to_dog = COMMAND_LEVEL_1
				else if (H.civilization == faction && map.civilizations)
					command_level_to_dog = COMMAND_LEVEL_3
				else if (map.ID == MAP_THE_ART_OF_THE_DEAL && H.civilization == faction)
					command_level_to_dog = COMMAND_LEVEL_3
				else if (H.faction_text == faction && !map.civilizations)
					command_level_to_dog = COMMAND_LEVEL_3
				else if (!owner && !faction)
					command_level_to_dog = COMMAND_LEVEL_4

				// daga kotowaru
				if (command_level_to_dog == COMMAND_LEVEL_4)
					visible_message("<span class = 'warning'>\The [name] refuses to listen.</span>")
					continue

				if (command_levels[command_type_sublist] > command_level_to_dog)
					visible_message("<span class = 'warning'>\The [name] refuses to listen, because it already has a contradicting order from its owner.</span>")
					continue
				else if (hascall(src, _call))
					call(src, _call)(H)

					switch (req_word)
						if ("attack", "kill", "guard")
							command_levels["attack_mode"] = command_level_to_dog
							command_levels["anything"] = command_level_to_dog
						if ("patrol", "stop patrolling", "follow")
							command_levels["patrol"] = command_level_to_dog
							command_levels["anything"] = command_level_to_dog

/mob/living/simple_animal/complex_animal/dog/can_wander_specialcheck()
	if (faction && pulledby && check_can_command(list("master", "team"), pulledby))
		return FALSE
	return TRUE

/mob/living/simple_animal/complex_animal/dog/can_rest_specialcheck()
	if (!can_wander_specialcheck())
		return FALSE
	if (attack_mode != -1 || patrolling)
		return FALSE
	return TRUE

// "frontend" procs
/// Puts the dog in attack mode on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/attack(var/mob/living/human/H)
	if (!(attack_mode == "attack"))
		visible_message("<span class = 'warning'>\The [src] looks around aggressively.</span>")
	attack_mode = "attack"
	onModeChange()

/// Puts the dog in kill mode on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/kill(var/mob/living/human/H)
	if (!(attack_mode == "kill"))
		visible_message("<span class = 'warning'>\The [src] looks around murderously.</span>")
	attack_mode = "kill"
	onModeChange()

/// Puts the dog in guard mode on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/guard(var/mob/living/human/H)
	if (!(attack_mode == "guard"))
		visible_message("<span class = 'warning'>\The [src] starts guarding their domain.</span>")
	attack_mode = "guard"
	onModeChange()

/// Makes the dog start patrolling on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/patrol(var/mob/living/human/H)
	if (!patrolling)
		visible_message("<span class = 'warning'>\The [src] starts patrolling.</span>")
	patrolling = TRUE
	allow_moving_outside_home = TRUE
	wander_probability = 80
	onModeChange()

/// Makes the dog stop patrolling on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/stop_patrol(var/mob/living/human/H)
	if (patrolling)
		visible_message("<span class = 'warning'>\The [src] stops patrolling.</span>")
	patrolling = FALSE
	allow_moving_outside_home = FALSE
	wander_probability = 20
	onModeChange()

/mob/living/simple_animal/complex_animal/dog/persistence_runtime_var(key)
	return key == "bite_order_epoch" || ..()

/// Makes the dog calm and passive on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/passive(var/mob/living/human/H)
	if (attack_mode != -1)
		visible_message("<span class = 'notice'>\The [src] looks calm.</span>")
	attack_mode = -1
	bite_order_epoch++
	enemies = list()
	walking_to = following
	onModeChange()
	if (H && !following)
		follow(H)

/// Makes the dog stop everything it was doing on command from H.
/mob/living/simple_animal/complex_animal/dog/proc/stop(var/mob/living/human/H)
	passive()
	stop_patrol()
	visible_message("<span class = 'notice'>\The [src] stops doing everything they were doing.</span>")
	if (H && !following)
		follow(H)

/// Makes the dog follow H.
/mob/living/simple_animal/complex_animal/dog/proc/follow(var/mob/living/human/H)
	visible_message("<span class = 'notice'>\The [src] starts following [H].</span>")
	if (following)
		stop_following(H, FALSE)
	else
		walking_to = null
	walking_to = H
	following = H

/// Makes the dog stop following, optionally announcing it.
/mob/living/simple_animal/complex_animal/dog/proc/stop_following(var/mob/living/human/H, var/message = TRUE)
	if (following)
		if (message)
			visible_message("<span class = 'notice'>\The [src] stops following [following].</span>")
		walking_to = null
		following = null

/// Makes the dog prefer following over attacking enemies.
/mob/living/simple_animal/complex_animal/dog/proc/prioritize_following(var/mob/living/human/H)
	var/o_prioritizes = prioritizes
	prioritizes = "following"
	if (o_prioritizes != prioritizes)
		visible_message("<span class = 'notice'>\The [src] will no longer attack enemies when it is following somebody.</span>")

/// Makes the dog prefer attacking over following.
/mob/living/simple_animal/complex_animal/dog/proc/prioritize_attacking(var/mob/living/human/H)
	var/o_prioritizes = prioritizes
	prioritizes = "attacking"
	if (o_prioritizes != prioritizes)
		visible_message("<span class = 'notice'>\The [src] will no longer follow you when it is attacking somebody.</span>")

/// Makes the dog reassess the humans in view after its attack mode changed.
/mob/living/simple_animal/complex_animal/dog/proc/onModeChange()
	for (var/mob/living/human/H in view(10, src))
		onHumanMovement(H)

// dog life
/mob/living/simple_animal/complex_animal/dog/onEveryLifeTick()
	. = ..()
	if (. == TRUE && faction)
		for (var/mob/living/human/H in player_list)

			var/area/H_area = get_area(H)
			var/area/src_area = get_area(src)

			var/H_area_check = H_area
			if (H_area_check)
				H_area_check = istype(H_area_check, /area/caribbean)
			var/mob_faction = "none"
			if (map.civilizations)
				mob_faction = H.civilization
			else if (map.ID == MAP_THE_ART_OF_THE_DEAL)
				mob_faction = H.civilization
			else
				mob_faction = H.faction_text

			if (H.loc && H.z == z && H_area_check && H.client && H.stat == CONSCIOUS && mob_faction != faction)

				if (H_area.is_void_area && H_area != src_area)
					continue

				var/dist = abs_dist(H, src)
				var/maxdist = 13
				if (!(H in view(7, src)) && dist <= maxdist)
					if (prob(5) && world.time >= next_bork)
						visible_message("<span class = 'danger'>\The [src] starts barking! It smells an enemy!</span>")
						if (prob(50))
							playsound(src.loc, 'sound/animals/dog/dogbark1.ogg', 100, TRUE, 3)
						else
							playsound(src.loc, 'sound/animals/dog/dogbark2.ogg', 100, TRUE, 3)
						next_bork = world.time + 500 // shut the fuck up dogs - kachnov
						return
		if (map.ID == MAP_THE_ART_OF_THE_DEAL)
			for(var/obj/item/I in range(7, src))
				var/area/I_area = get_area(I)
				var/area/src_area = get_area(src)
				if (!istype(I_area, /area/caribbean/prison/jail) && I_area == src_area)
					CheckForContraband(I)
			for(var/mob/living/human/H in range(7, src))
				if (H.civilization != "Sheriff Office" && H.civilization != "Government")
					for(var/obj/item/I in H.contents)
						CheckForContraband(I)
					var/obj/item/weapon/storage/B
					for(B in H.contents)
						for(var/obj/item/I in B.contents)
							CheckForContraband(I)
					var/obj/item/clothing/suit/storage/S
					for(S in H.contents)
						for(var/obj/item/I in S.pockets.contents)
							CheckForContraband(I)
			for(var/obj/structure/closet/C in range(7, src))
				for(var/obj/item/I in C.contents)
					CheckForContraband(I)
			var/obj/item/clothing/suit/storage/SG
			for(SG in range(7, src))
				for(var/obj/item/I in SG.pockets.contents)
					CheckForContraband(I)
			for(var/obj/item/weapon/storage/B in range(7, src))
				for(var/obj/item/I in B.contents)
					CheckForContraband(I)
		if (map.ID == MAP_GROZNY || map.ID == MAP_KANDAHAR || map.ID == MAP_MAGISTRAL)
			for(var/obj/item/mine/M in range(3, src))
				if (M.anchored)
					CheckForExplosives()
// Contraband checking

/// Makes the dog react to item I when it smells contraband.
/mob/living/simple_animal/complex_animal/dog/proc/CheckForContraband(var/obj/item/I)
	var/message = "It smells contraband nearby"
	if (!I)
		return
	if (item_sniffable(I, get_turf(src))) // faction_substances.dm
		if (prob(20) && world.time >= next_bork)
			visible_message("<span class='warning'>\The [src] starts barking! [message]!</span>")
			playsound(src.loc, 'sound/animals/dog/dogbark3.ogg', 95, TRUE, 3)
			next_bork = world.time + 500
			return

/// Makes the dog bark when it detects an armed explosive nearby.
/mob/living/simple_animal/complex_animal/dog/proc/CheckForExplosives()
	if (prob(20) && world.time >= next_bork)
		visible_message ("<span class = 'warning'>\The [src] starts barking! It detects an armed explosive in the near 3 tiles!</span>")
		playsound(src.loc, 'sound/animals/dog/dogbark3.ogg', 95, TRUE, 3)
		next_bork = world.time + 500
		return

// dog combat


// Timers belong to the attack order in force when they were scheduled.
/// Queues a bite on H after delay, only if the dog's orders have not changed since.
/mob/living/simple_animal/complex_animal/dog/proc/queue_bite(mob/living/human/H, delay, autonomous_only = FALSE)
	addtimer(CALLBACK(src, PROC_REF(bite_if_current), H, bite_order_epoch, autonomous_only), delay)

/// Bites H if the dog is still under the order epoch it was queued in.
/mob/living/simple_animal/complex_animal/dog/proc/bite_if_current(mob/living/human/H, order_epoch, autonomous_only)
	if (QDELETED(src) || QDELETED(H) || order_epoch != bite_order_epoch || (autonomous_only && client))
		return
	shred(H)

/// Makes the dog bite H when in range, subject to a cooldown.
/mob/living/simple_animal/complex_animal/dog/proc/shred(var/mob/living/human/H)
	if (stat == CONSCIOUS && !resting && H.stat != DEAD && H.getBruteLoss() <= 500)
		if (world.time >= next_shred)
			if (H in range(1, src))
				dir = get_dir(src, H)
				visible_message("<span class='warning'>\The [src] shreds [H] with their teeth!</span>")
				var/limb = rand(1, 3)
				switch(limb)
					if(1)
						H.apply_damage((rand(8,12)/H.getStatCoeff("strength")), BRUTE, "l_leg", FALSE, sharp = TRUE, used_weapon = "Teeth")
					if(2)
						H.apply_damage((rand(8,12)/H.getStatCoeff("strength")), BRUTE, "r_leg", FALSE, sharp = TRUE, used_weapon = "Teeth")
					if(3)
						H.apply_damage((rand(8,12)/H.getStatCoeff("strength")), BRUTE, "groin", FALSE, sharp = TRUE, used_weapon = "Teeth")
				playsound(get_turf(src), 'sound/weapons/bite.ogg', rand(70, 80))
				next_shred = world.time + 20
				queue_bite(H, 20, TRUE)

/*
/// Makes the dog leap at H after a short wind-up.
/mob/living/simple_animal/complex_animal/dog/proc/pounce(var/mob/living/human/H)
	// Prepare to leap.
	visible_message(SPAN_WARNING("\The [src] prepares to pounce on [H]!"))
	step_to(src, H) // Face the victim.
	anchored = TRUE
	if (do_after(src, 3 SECONDS))
		anchored = FALSE
		if (get_dist(src, H) > pounce_range)
			visible_message(SPAN_NOTICE("\The [src] stops trying to pounce."))
			return
		
		throw_at(H, 5, 0.5, src)
		visible_message(SPAN_DANGER("\The [src] pounces on [H]!"))

		if (H && (get_turf(src) == get_turf(H))) // Apply the weakening effect to the target.
			H.Weaken(20)
			H.lying = TRUE
			set_dir(EAST) //face the victim
			H.set_dir(SOUTH) //face up
		return
	else
		anchored = FALSE
		visible_message(SPAN_NOTICE("\The [src] stops trying to pounce."))
		return
*/

// things we do when someone touches us
/mob/living/simple_animal/complex_animal/dog/onTouchedBy(var/mob/living/human/H, var/intent = I_HELP)
	if (..(H, intent) && stat == CONSCIOUS && !resting)
		switch (intent)
			if (I_HARM)

				enemies |= H

				queue_bite(H, rand(2,3))

				// make other dogs go after them too
				for (var/mob/living/simple_animal/complex_animal/dog/D in view(7, H))
					if (D.faction == faction)
						D.enemies |= H
						D.onHumanMovement(H)

/* things we do when someone attacks us */
/mob/living/simple_animal/complex_animal/dog/onAttackedBy(var/mob/living/human/H, var/obj/item/weapon/W)
	if (..(H, W) && stat == CONSCIOUS && !resting)
		if (W.force > resistance)

			enemies |= H
			queue_bite(H, 2)

			// make other dogs go after them too
			for (var/mob/living/simple_animal/complex_animal/dog/D in view(7, H))
				if (D.faction == faction)
					D.enemies |= H
					D.onHumanMovement(H)

/// Returns TRUE when H should be treated as hostile by this dog.
/mob/living/simple_animal/complex_animal/dog/proc/hostileCheck(var/mob/living/human/H)
	if (!H.original_job)
		return TRUE
	if (map.civilizations)
		if (faction != H.civilization)
			. = ((istype(H.l_hand, /obj/item/weapon/gun) || istype(H.r_hand, /obj/item/weapon/gun)) || (istype(H.l_hand, /obj/item/weapon/material) || istype(H.r_hand, /obj/item/weapon/material)))
	else if (map.ID == MAP_THE_ART_OF_THE_DEAL)
		if (faction != H.civilization)
			. = ((istype(H.l_hand, /obj/item/weapon/gun) || istype(H.r_hand, /obj/item/weapon/gun)) || (istype(H.l_hand, /obj/item/weapon/material) || istype(H.r_hand, /obj/item/weapon/material)))
	else
		if (H.original_job.base_type_flag() == CIVILIAN)
			. = (istype(H.l_hand, /obj/item/weapon/gun) || istype(H.r_hand, /obj/item/weapon/gun))
		if (H.original_job.base_type_flag() == CIVILIAN)
			. = (. || istype(H.l_hand, /obj/item/weapon/material) || istype(H.r_hand, /obj/item/weapon/material))
		else
			. = faction != H.original_job.base_type_flag()

/* check if we should go after an enemy */
/// Returns TRUE when the dog should attack H, an enemy who entered its area.
/mob/living/simple_animal/complex_animal/dog/proc/shouldGoAfter(var/mob/living/human/H)
	. = FALSE // when can we attack random enemies who enter our area
	if (attack_mode == "kill")
		if (map.ID == MAP_THE_ART_OF_THE_DEAL)
			if (faction != H.civilization)
				if (faction == "Sheriff Office" && (H.civilization == "Government" || H.civilization == "Paramedics"))
					. = FALSE
				else
					. = TRUE
		else
			. = TRUE
	else if (attack_mode == "attack")
		if (hostileCheck(H))
			. = TRUE
	else if (attack_mode == "guard")
		if (get_area(H) == get_area(src) && hostileCheck(H))
			. = TRUE

/* called after H added to knows_about_mobs() */
/mob/living/simple_animal/complex_animal/dog/onHumanMovement(var/mob/living/human/H)
	if (..(H) && stat == CONSCIOUS && !resting && (!following || prioritizes == "attacking"))
		if (shouldGoAfter(H) || enemies.Find(H))
			if (assess_hostility(H) || ((!H.original_job || H.original_job.base_type_flag() != faction)))
				enemies |= H
				if (get_dist(src, H) > 1 && H.stat != DEAD)
					if (prioritizes == "attacking" && following)
						stop_following()
					walking_to = H
					
					/*
					if (get_dist(src, H) <= pounce_range)
						if (prob(60))
							pounce(H)
					*/
					
				else
					shred(H)
	else if (following)
		walking_to = following
	else if (stat != CONSCIOUS || resting)
		walking_to = null

/mob/living/simple_animal/complex_animal/dog/Move()
	. = ..()
	if (stat == CONSCIOUS && !resting)
		for (var/mob/living/human/H in get_step(src, dir))
			if (assess_hostility(H) && shouldGoAfter(H) && !client)
				shred(H)
			else if (client)
				walking_to = null

/mob/living/simple_animal/complex_animal/dog/onEveryBaseTypeMovement(var/mob/living/simple_animal/complex_animal/C)
	return

/mob/living/simple_animal/complex_animal/dog/onEveryXMovement(var/mob/X)
	return

