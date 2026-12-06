// Sea turtles come ashore on warm beaches (ecology_spawning.dm). They are slow
// on sand and harmless; the art is the shelf turtle from icons/mob/sea_life.dmi.

/mob/living/simple_animal/sea_turtle
	name = "sea turtle"
	desc = "A big green sea turtle, hauled up onto the sand. It is slow and clumsy out of the water."
	icon = 'icons/mob/sea_life.dmi'
	icon_state = "kelp_turtle"
	icon_living = "kelp_turtle"
	icon_dead = "kelp_turtle_dead"
	mob_size = MOB_MEDIUM
	maxHealth = 60
	health = 60
	move_to_delay = 12
	speak_chance = 0
	emote_see = list("pushes slowly through the sand", "blinks its heavy eyes")
	response_help = "pats the shell of"
	response_disarm = "gently pushes aside"
	response_harm = "kicks"
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
