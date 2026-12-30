
/mob/living/simple_animal/hostile/wolf
	name = "grey wolf"
	desc = "Better start running..."
	icon_state = "greywolf"
	icon_living = "greywolf"
	icon_dead = "greywolf_dead"
	icon_gib = "greywolf_gib"
	speak = list("GRRR!","Wooh!","Wuuh!","HUUUUU!")
	speak_emote = list("growls", "howls")
	emote_hear = list("growls","howls","whimps")
	emote_see = list("stares ferociously", "sniffs the ground")
	speak_chance = TRUE
	move_to_delay = 3
	see_in_dark = 1
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "pokes"
	stop_automated_movement_when_pulled = FALSE
	maxHealth = 80
	health = 80
	melee_damage_lower = 6
	melee_damage_upper = 12
	mob_size = MOB_MEDIUM
	predatory_carnivore = 1
	carnivore = 1
	hostilesounds = list('sound/animals/wolf/wolfgrowl.ogg', 'sound/animals/wolf/wolfsnarl.ogg', 'sound/animals/wolf/wolfsnarl2.ogg')
	fat_penalty = 1


	var/btype = "grey"
	var/cub = FALSE
	var/tmp/growing = FALSE
	var/cub_growth_remaining_ds = 0
	var/female = FALSE
	faction = "neutral"
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0

/mob/living/simple_animal/hostile/wolf/female
	name = "grey she-wolf"
	female = TRUE

/mob/living/simple_animal/hostile/wolf/death()

	wolf_count -= src
	..()
/mob/living/simple_animal/hostile/wolf/Destroy()

	wolf_count -= src
	..()
/mob/living/simple_animal/hostile/wolf/New()
	wolf_count |= src
	if (female)
		name = "[btype] she-wolf"
	else
		name = "[btype] wolf"
	..()

/mob/living/simple_animal/hostile/wolf/proc/apply_cub_appearance()
	growing = TRUE
	gait_stop()
	icon_state = "[btype]wolf_cub"
	icon_living = "[btype]wolf_cub"
	icon_dead = "[btype]wolf_dead"
	meat_amount = 1
	mob_size = MOB_SMALL
	if (female)
		name = "female [btype] wolf cub"
	else
		name = "male [btype] wolf cub"

/mob/living/simple_animal/hostile/wolf/proc/finish_cub_growth()
	cub = FALSE
	growing = FALSE
	cub_growth_remaining_ds = 0
	gait_stop()
	icon_state = "[btype]wolf"
	icon_living = "[btype]wolf"
	icon_dead = "[btype]wolf_dead"
	meat_amount = initial(meat_amount)
	mob_size = MOB_MEDIUM
	if (female)
		name = "[btype] she-wolf"
	else
		name = "[btype] wolf"

/mob/living/simple_animal/hostile/wolf/after_load()
	. = ..()
	if (cub)
		if (cub_growth_remaining_ds <= 0)
			cub_growth_remaining_ds = 4500
		apply_cub_appearance()

/mob/living/simple_animal/hostile/wolf/Life()
	. = ..()
	if (stat != CONSCIOUS)
		return .
	if (src.cub)
		if (!src.growing)
			if (cub_growth_remaining_ds <= 0)
				cub_growth_remaining_ds = 4500
			apply_cub_appearance()
		cub_growth_remaining_ds -= 10
		if (cub_growth_remaining_ds <= 0)
			finish_cub_growth()

	if (src.female && !src.pregnant && wolf_count.len < 50) // global cap, like the other breeding animals
		if(!src.cub) //Cubs can't get pregnant
			var/nearbyObjects = range(1,src) //3x3 area around animal
			for(var/mob/living/simple_animal/hostile/wolf/M in nearbyObjects)
				if (M.stat == CONSCIOUS && !M.female && !M.cub && !animal_spot_crowded(src, 0)) // only a grown male sires
					pregnant = TRUE
					birthCountdown = 900 // life ticks once per 2 seconds, 300 == 10 minutes
	else if (src.female && src.pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/hostile/wolf/C = new/mob/living/simple_animal/hostile/wolf(loc)
				C.cub = TRUE
				C.cub_growth_remaining_ds = 4500
				C.btype = btype
			else
				var/mob/living/simple_animal/hostile/wolf/female/B = new/mob/living/simple_animal/hostile/wolf/female(loc)
				B.cub = TRUE
				B.cub_growth_remaining_ds = 4500
				B.btype = btype
			visible_message("A wolf cub has been born!")
	return .

/mob/living/simple_animal/hostile/wolf/white
	name = "white wolf"
	icon_state = "whitewolf"
	icon_living = "whitewolf"
	icon_dead = "whitewolf_dead"
	icon_gib = "whitewolf_gib"
	btype = "white"

/mob/living/simple_animal/hostile/wolf/white/female
	name = "white she-wolf"
	female = TRUE