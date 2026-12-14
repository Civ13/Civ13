/obj/structure/animalspawner
	name = "Empty Cave"
	icon = 'icons/obj/animal_spawner.dmi'
	desc = "That's an empty cave. It would look like a preferable place for animals to shelter."
	anchored = TRUE
	density = TRUE
	var/females = 0
	var/males = 0
	var/cubs = 0
	var/cub_growing = FALSE
	var/total_population = 0
	var/ticking = FALSE
	var/t_climate = null
	var/aggroed = FALSE
	var/empty = TRUE
	var/procreate_holder = 27000 //45 minutes - TIMER TO PROCREATE
	var/procreate_cooldown = FALSE
	var/wanderer_holder = 18000 //30 minutes to roll the chance for the wanderer to go out
	var/wanderer_cooldown = FALSE

// Runtime-only ownership of the yielding dismantling action.
/obj/structure/animalspawner/var/tmp/dismantling = FALSE

/obj/structure/animalspawner/persistence_runtime_var(key)
	return key == "dismantling" || ..()

/// Updates the description from the current population, using empty_description when there are none.
/obj/structure/animalspawner/proc/update_population_description(empty_description)
	desc = empty_description
	var/number_flavor = 0
	if(total_population > 0)
		if(prob(35))
			number_flavor = total_population + pick(1, 2)
		else if(prob(35))
			number_flavor = total_population - pick(1, 2)
		if(number_flavor <= 0)
			number_flavor = total_population
		desc = "You can see [number_flavor] eyes"
		desc += " staring at you in the darkness."
	else
		desc += pick("You maybe have seen one pair of eyes, but it looks empty.", "You dont see anything inside it.")

/// Returns TRUE when the spawner is empty and can be dismantled.
/obj/structure/animalspawner/proc/can_dismantle()
	return !QDELETED(src) && empty && !total_population && !males && !females && !cubs

/obj/structure/animalspawner/attackby(obj/W as obj, mob/user as mob)
	if(!istype(W, /obj/item/weapon/material/pickaxe) || !can_dismantle())
		return ..()
	if(dismantling)
		return
	dismantling = TRUE
	var/completed = do_after(user, 65, src)
	if(QDELETED(src))
		return
	if(!completed || !can_dismantle())
		dismantling = FALSE
		return
	// Keep ownership until deletion: another miner cannot award a second yield.
	to_chat(user, "<span class='notice'>You break apart \the [src].</span>")
	for(var/i = 1, i <= 10, i++)
		new /obj/item/stack/material/stone(loc)
	qdel(src)

/// Hook to set the cave type. Does nothing by default.
/obj/structure/animalspawner/proc/set_cavetype()
	return

/// Adds a cub when there is a breeding pair and the population is small enough.
/obj/structure/animalspawner/proc/reproduction()
	if(total_population >= 0 && total_population < 10)
		if((females && males) && !procreate_cooldown)
			cubs++
			procreate_cooldown = TRUE
			spawn(procreate_holder)
				procreate_cooldown = FALSE

/// Handles reproduction and cub growth for the cave population.
/obj/structure/animalspawner/proc/update_cave_population()
	if(males && females)
		reproduction()
	if(cubs && !cub_growing)
		cub_growing = TRUE
		spawn(4500)
			cubs--
			cub_growing = FALSE
			if(prob(50))
				females++
			else
				males++
	if(!total_population && !empty)
		empty = TRUE
		icon_state = "cave_den-blocked" + pick("", "2")
	if(empty && total_population)
		empty = FALSE
		set_cavetype()
