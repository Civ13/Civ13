/obj/structure/animalspawner/bearcave
	name = "Bear Cave"
	icon = 'icons/obj/animal_spawner.dmi'
	icon_state = "cave_den"
	desc = "That's a bearcave. You probably want to stay away from it. "

/obj/structure/animalspawner/bearcave/New()
	src.males = pick(1, 2, 3) //Initialize with some random amount of bears, from 2 to 6
	src.females = pick(1, 2, 3)
	src.total_population = src.males + src.females + src.cubs //Initializes the local population
	empty = FALSE
	src.set_cavetype()
	Tick()
	..()

/obj/structure/animalspawner/bearcave/Destroy()
	ticking = FALSE
	return ..()

/obj/structure/animalspawner/bearcave/persistence_runtime_var(key)
	// Constructors own their timer; saved flags must not stop or duplicate it.
	return key == "ticking" || ..()

/obj/structure/animalspawner/bearcave/set_cavetype()
	var/area/A = get_area(src)
	var/current_climate = A.climate
	if(current_climate == "jungle")
		icon_state += "-bamboo" + pick("", "2")
		src.t_climate = "black"
	if(current_climate == "tundra" || current_climate == "taiga")
		icon_state += "-ice" + pick("", "2")
		src.t_climate = "polar"
	if(current_climate == "temperate")
		icon_state += "-foliage" + pick("", "2")
		src.t_climate = "brown"
	if(current_climate == "desert" || current_climate == "semiarid" || current_climate == "savanna")
		icon_state += "-tree" + pick("", "2")
		src.t_climate = "brown"
	if(current_climate == "sea") // default icon state
		src.t_climate = "black"
	if (istype(get_area(src), /area/caribbean/void/caves/special))
		src.t_climate = "brown"

/// Runs one tick of the bear cave, guarded against overlapping ticks.
/obj/structure/animalspawner/bearcave/proc/Tick()
	if(ticking || gcDestroyed || gc_destroyed)
		return
	ticking = TRUE
	// Each cave owns one chain and services only itself. The old single chain
	// scanned every object in the world every five seconds to find the caves.
	spawn while(src && ticking && !gcDestroyed && !gc_destroyed)
		total_population = males + females + cubs
		Ticker()
		sleep(50)

/obj/structure/animalspawner/bearcave/after_load()
	. = ..()
	if (!ticking)
		Tick()

/// Updates the cave description and occasionally sends out a wandering bear.
/obj/structure/animalspawner/bearcave/proc/Ticker()
	update_population_description("That's a bearcave. You probably want to stay away from it.")
	if (wanderer_remaining_ds > 0)
		wanderer_remaining_ds = max(0, wanderer_remaining_ds - 50)
	wanderer_cooldown = (wanderer_remaining_ds > 0)
	if(!wanderer_cooldown) //Configurations for wanderer bears
		if(prob(18))
			bear_out()
		wanderer_cooldown = TRUE
		wanderer_remaining_ds = wanderer_holder
	update_cave_population()

/// Marks bear C as a cub when is_cub is set.
/obj/structure/animalspawner/bearcave/proc/process_cub(var/is_cub = FALSE, var/mob/living/simple_animal/hostile/bear/C)
	if(is_cub)
		C.cub = TRUE
	return

/// Releases a bear from the cave, removing it from the population.
/obj/structure/animalspawner/bearcave/proc/bear_out()
	var/B = /mob/living/simple_animal/hostile/bear
	var/type_roll = null
	var/is_cub = FALSE
	if(src.total_population)
		if(src.males > 0 && src.males >= src.females)
			type_roll = "boar"
		else if (src.females > 0)
			type_roll = "sow"
		else if(src.cubs) //No females or males(grown), only cubs
			is_cub = TRUE
			if(prob(50))	//Rolls to define the cub's sex
				type_roll = "boar"
			else
				type_roll = "sow"
		switch(src.t_climate)
			if("brown")
				if(type_roll == "boar")
					B = new/mob/living/simple_animal/hostile/bear/boar/brown/(loc)
				else
					B = new/mob/living/simple_animal/hostile/bear/sow/brown/(loc)

			if("polar")
				if(type_roll == "boar")
					B = new/mob/living/simple_animal/hostile/bear/boar/polar/(loc)
				else
					B = new/mob/living/simple_animal/hostile/bear/sow/polar/(loc)

			if("black")
				if(type_roll == "boar")
					B = new/mob/living/simple_animal/hostile/bear/boar/black/(loc)
				else
					B = new/mob/living/simple_animal/hostile/bear/sow/black/(loc)
		if(!is_cub)
			if(type_roll == "boar")
				src.males--
			else
				src.females--
		else
			process_cub(is_cub, B)
			src.cubs--
	else
		return

/// Makes the cave's bears attack nearby targets when the population is large enough.
/obj/structure/animalspawner/bearcave/proc/aggro()
	if (aggroed || world.time < aggro_until)
		return
	if(src.total_population > 0)
		if(src.total_population > 5)
			var/pick = pick(1, 2, 3)
			for(var/i=0, i<pick, i++)
				bear_out()
		else if (src.total_population > 1) // two to five bears (#6930)
			var/pick = pick(1, 2)
			for(var/i=0, i<pick, i++)
				bear_out()
		else if(src.total_population == 1)
			bear_out()
		aggroed = TRUE
		aggro_until = world.time + 50
		addtimer(CALLBACK(src, PROC_REF(clear_aggro)), 50, TIMER_UNIQUE)

/obj/structure/animalspawner/bearcave/attackby(obj/W as obj, mob/user as mob)
	if(!aggroed)
		src.aggro()
	return ..()

/obj/structure/animalspawner/bearcave/attack_hand(mob/living/human/M as mob)
	if(!aggroed && world.time >= aggro_until)
		src.aggro()
	..()

/obj/structure/animalspawner/bearcave/Crossed(mob/living/human/M as mob)
	if(istype(M, /mob/living/human))
		if(!aggroed && world.time >= aggro_until)
			src.aggro()
	..()

/obj/structure/animalspawner/bearcave/full

/obj/structure/animalspawner/bearcave/full/New()
	src.males = 5
	src.females = 5
	src.total_population = src.males + src.females + src.cubs //Initializes the local population
	empty = FALSE
	..()
