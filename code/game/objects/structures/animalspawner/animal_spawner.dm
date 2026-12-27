/obj/structure/animalspawner
	name = "Empty Cave"
	icon = 'icons/obj/animal_spawner.dmi'
	desc = "That's an empty cave. It would look like a preferable place for animals to shelter."
	anchored = TRUE
	density = TRUE
	var/females = 0
	var/males = 0
	var/cubs = 0
	var/tmp/cub_growing = FALSE
	var/cub_growth_remaining_ds = 0
	var/total_population = 0
	var/tmp/ticking = FALSE
	var/t_climate = null
	var/tmp/aggroed = FALSE
	var/tmp/aggro_until = 0
	var/empty = TRUE
	var/procreate_holder = 27000 //45 minutes - TIMER TO PROCREATE
	var/tmp/procreate_cooldown = FALSE
	var/procreate_remaining_ds = 0
	var/wanderer_holder = 18000 //30 minutes to roll the chance for the wanderer to go out
	var/tmp/wanderer_cooldown = FALSE
	var/wanderer_remaining_ds = 0

// Runtime-only ownership of the yielding dismantling action.
/obj/structure/animalspawner/var/tmp/dismantling = FALSE

/obj/structure/animalspawner/persistence_runtime_var(key)
	// Runtime flags (cub_growing, ticking, aggroed, cooldowns) are var/tmp and excluded by persistence_declared_tmp().
	return key == "dismantling" || ..()

/// Clears the temporary aggro debounce flag after a cave disturbance.
/obj/structure/animalspawner/proc/clear_aggro()
	aggroed = FALSE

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
	if (procreate_remaining_ds > 0)
		procreate_cooldown = TRUE
		return
	procreate_cooldown = FALSE
	if (total_population >= 0 && total_population < 10)
		if (females && males)
			cubs++
			procreate_remaining_ds = procreate_holder
			procreate_cooldown = TRUE

/// Handles reproduction and cub growth for the cave population.
/obj/structure/animalspawner/proc/update_cave_population()
	var/step_ds = 50
	if (procreate_remaining_ds > 0)
		procreate_remaining_ds = max(0, procreate_remaining_ds - step_ds)
	procreate_cooldown = (procreate_remaining_ds > 0)
	if (males && females)
		reproduction()
	if (cubs > 0)
		if (cub_growth_remaining_ds <= 0 && !cub_growing)
			cub_growing = TRUE
			cub_growth_remaining_ds = 4500
		else
			cub_growing = TRUE
			cub_growth_remaining_ds = max(0, cub_growth_remaining_ds - step_ds)
			if (cub_growth_remaining_ds <= 0)
				cubs--
				cub_growing = FALSE
				if (prob(50))
					females++
				else
					males++
	else
		cub_growing = FALSE
		cub_growth_remaining_ds = 0
	if (!total_population && !empty)
		empty = TRUE
		icon_state = "cave_den-blocked" + pick("", "2")
	if (empty && total_population)
		empty = FALSE
		set_cavetype()
