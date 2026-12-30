/mob/living/simple_animal/hostile/bear
	name = "black bear"
	desc = "Rawr Rawr!!"
	icon = 'icons/mob/animal.dmi'
	icon_state = "blackbear"
	icon_living = "blackbear"
	icon_dead = "blackbear_dead"
	icon_gib = "blackbear_gib"
	speak = list("RAWR!","Rawr!","GRR!","Growl!")
	speak_emote = list("growls", "roars")
	emote_hear = list("rawrs","grumbles","grawls")
	emote_see = list("stares ferociously", "stomps")
	speak_chance = TRUE
	move_to_delay = 5
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/bearmeat
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "pokes"
	stop_automated_movement_when_pulled = FALSE
	maxHealth = 160
	health = 160
	melee_damage_lower = 20
	melee_damage_upper = 30
	mob_size = MOB_LARGE
	predatory_carnivore = 1
	carnivore = 1
	scavenger = 1
	predator_territorial_exception = TRUE
	hostilesounds = list('sound/animals/bear/beargrowl.ogg')
	fat_extra = 3

	var/cub = FALSE
	var/tmp/growing = FALSE
	var/cub_growth_remaining_ds = 0

	var/btype = "black"
	var/female = FALSE
	faction = "neutral"
	var/pregnant = FALSE
	var/birthCountdown = 0
	var/overpopulationCountdown = 0

/mob/living/simple_animal/hostile/bear/boar
	name = "black bear boar"
	female = FALSE

/mob/living/simple_animal/hostile/bear/sow
	name = "black bear sow"
	female = TRUE

/mob/living/simple_animal/hostile/bear/death()
	bear_count -= src
	..()

/mob/living/simple_animal/hostile/bear/Destroy()
	bear_count -= src
	..()

/mob/living/simple_animal/hostile/bear/proc/apply_cub_appearance()
	growing = TRUE
	gait_stop()
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "[btype]bear_cub"
	icon_living = "[btype]bear_cub"
	icon_dead = "[btype]bear_cub_dead"
	meat_amount = 1
	mob_size = MOB_MEDIUM
	if (female)
		name = "female [btype] bear cub"
	else
		name = "male [btype] bear cub"

/mob/living/simple_animal/hostile/bear/proc/finish_cub_growth()
	cub = FALSE
	growing = FALSE
	cub_growth_remaining_ds = 0
	gait_stop()
	icon_state = "[btype]bear"
	icon_living = "[btype]bear"
	icon_dead = "[btype]bear_dead"
	meat_amount = initial(meat_amount)
	mob_size = MOB_LARGE
	if (female)
		name = "[btype] bear sow"
	else
		name = "[btype] bear boar"

/mob/living/simple_animal/hostile/bear/after_load()
	. = ..()
	if (cub)
		if (cub_growth_remaining_ds <= 0)
			cub_growth_remaining_ds = 4500
		apply_cub_appearance()

/mob/living/simple_animal/hostile/bear/Life()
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

	if (src.female && !src.pregnant && bear_count.len < 30) // global cap, like the other breeding animals
		if(!src.cub) //Cubs can't get pregnant
			var/nearbyObjects = range(1,src) //3x3 area around animal
			for(var/mob/living/simple_animal/hostile/bear/boar/M in nearbyObjects)
				if (M.stat == CONSCIOUS && !M.female && !M.cub && !animal_spot_crowded(src, 0)) //Failsafe, no misscheck for self-reproduction
					pregnant = TRUE
					birthCountdown = 1500 // life ticks once per 2 seconds, 300 == 10 minutes
	else if (src.female && src.pregnant)
		birthCountdown--
		if (birthCountdown <= 0)
			pregnant = FALSE
			if (prob(50))
				var/mob/living/simple_animal/hostile/bear/boar/C = new/mob/living/simple_animal/hostile/bear/boar(loc)
				C.cub = TRUE
				C.cub_growth_remaining_ds = 4500
				C.btype = btype
			else
				var/mob/living/simple_animal/hostile/bear/sow/B = new/mob/living/simple_animal/hostile/bear/sow(loc)
				B.cub = TRUE
				B.cub_growth_remaining_ds = 4500
				B.btype = btype
			visible_message("A bear cub has been born!")
	return .

/mob/living/simple_animal/hostile/bear/New() // register every bear, not only boars
	bear_count |= src
	..()

/mob/living/simple_animal/hostile/bear/boar/New()
	if (female)
		name = "[btype] bear sow"
	else
		name = "[btype] bear boar"
	..()

/mob/living/simple_animal/hostile/bear/boar/black
	name = "black bear boar"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "blackbear"
	icon_living = "blackbear"
	icon_dead = "blackbear_dead"
	icon_gib = "blackbear_gib"
	btype = "black"
	female = FALSE

/mob/living/simple_animal/hostile/bear/sow/black
	name = "black bear sow"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "blackbear"
	icon_living = "blackbear"
	icon_dead = "blackbear_dead"
	icon_gib = "blackbear_gib"
	btype = "black"
	female = TRUE

/mob/living/simple_animal/hostile/bear/boar/brown
	name = "brown bear boar"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "brownbear"
	icon_living = "brownbear"
	icon_dead = "brownbear_dead"
	icon_gib = "brownbear_gib"
	btype = "brown"

/mob/living/simple_animal/hostile/bear/sow/brown
	name = "brown bear sow"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "brownbear"
	icon_living = "brownbear"
	icon_dead = "brownbear_dead"
	icon_gib = "brownbear_gib"
	btype = "brown"
	female = TRUE

/mob/living/simple_animal/hostile/bear/boar/polar
	name = "polar bear boar"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "polarbear"
	icon_living = "polarbear"
	icon_dead = "polarbear_dead"
	icon_gib = "polarbear_gib"
	btype = "polar"

/mob/living/simple_animal/hostile/bear/sow/polar
	name = "polar bear sow"
	icon = 'icons/mob/animal_64.dmi'
	icon_state = "polarbear"
	icon_living = "polarbear"
	icon_dead = "polarbear_dead"
	icon_gib = "polarbear_gib"
	btype = "polar"
	female = TRUE

/* //Require more testing

/mob/living/simple_animal/hostile/bear/blonde
	name = "blonde brown bear"
	icon_state = "blondebear"
	icon_living = "blondebear"
	icon_dead = "blondebear_dead"
	icon_gib = "blondbear_gib"
	btype = "blonde"

/mob/living/simple_animal/hostile/bear/grey
	name = "grey bear"
	icon_state = "greybear"
	icon_living = "greybear"
	icon_dead = "greybear_dead"
	icon_gib = "greybear_gib"
	btype = "grey"

/mob/living/simple_animal/hostile/bear/darkbrown
	name = "darkbrown bear"
	icon_state = "darkbrownbear"
	icon_living = "darkbrownbear"
	icon_dead = "darkbrownbear_dead"
	icon_gib = "darkbrownbear_gib"
	btype = "darkbrown"
*/