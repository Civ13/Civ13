/mob/living/simple_animal/hostile/fox
	name = "fox"
	desc = "A small fox."
	icon_state = "fox"
	icon_living = "fox"
	icon_dead = "fox_dead"
	icon_gib = "fox_gib"
	speak = list("GRRR!","Wooh!","Wuuh!")
	speak_emote = list("growls")
	emote_hear = list("growls","whimps")
	emote_see = list("stares alertly", "sniffs the ground")
	speak_chance = TRUE
	move_to_delay = 3
	see_in_dark = 6
	meat_type = /obj/item/weapon/reagent_containers/food/snacks/meat
	response_help  = "pets"
	response_disarm = "gently pushes aside"
	response_harm   = "pokes"
	stop_automated_movement_when_pulled = FALSE
	maxHealth = 25
	health = 25
	melee_damage_lower = 8
	melee_damage_upper = 14
	mob_size = MOB_SMALL
	carnivore = 1
	scavenger = 1
	behaviour = "defends"

/mob/living/simple_animal/hostile/fox/arctic
	name = "arctic fox"
	desc = "A small white fox from the northern tundra and taiga. It hunts hares and mice when hungry."
	icon_state = "arcticfox"
	icon_living = "arcticfox"
	icon_dead = "arcticfox_dead"
	icon_gib = "arcticfox_gib"

// Stay defensive around people, even while hungry. Normal provocation still
// uses the parent combat routine; the idle hunt only selects small wild prey.
/mob/living/simple_animal/hostile/fox/arctic/handle_combat_behaviour(t_behaviour)
	if (t_behaviour == "defends" && seek_hunting_food())
		return t_behaviour
	return ..(t_behaviour)

/mob/living/simple_animal/hostile/fox/arctic/proc/is_small_prey(mob/living/simple_animal/prey)
	return istype(prey, /mob/living/simple_animal/rabbit) || istype(prey, /mob/living/simple_animal/mouse)

/mob/living/simple_animal/hostile/fox/arctic/LostTarget()
	var/lost_prey = is_small_prey(target_mob)
	..()
	if (lost_prey)
		// The generic LostTarget leaves a target for reacquisition. Don't let
		// that switch a food hunt into the generic hostile target scan.
		npc_set_combat_target(null)

/mob/living/simple_animal/hostile/fox/arctic/check_food()
	if (stance == HOSTILE_STANCE_TIRED && target_mob)
		do_behaviour()
		turns_since_move = 0
		return
	return ..()

/mob/living/simple_animal/hostile/fox/arctic/seek_hunting_food()
	if (stance != HOSTILE_STANCE_IDLE || target_mob || feeding_on || is_food_distracted())
		return FALSE
	if (stat != CONSCIOUS || !ecology_wild_animal(src) || !starves || simplehunger >= predator_hunting_hunger)
		return FALSE
	if (!isturf(loc) || anchored || resting || buckled || !canmove)
		return FALSE

	var/mob/living/simple_animal/nearest
	var/nearest_distance = idle_vision_range + 1
	for (var/mob/living/simple_animal/prey in view(idle_vision_range, src))
		if (!is_small_prey(prey) || chase_cooling_down(prey))
			continue
		if (!isturf(prey.loc) || !ecology_wild_animal(prey) || !can_reach_tree_climber(prey))
			continue
		var/distance = get_dist(src, prey)
		if (distance < nearest_distance && !los_terrain_ray_blocked(src, prey))
			nearest = prey
			nearest_distance = distance
	if (nearest)
		npc_set_combat_target(nearest)
		stance = HOSTILE_STANCE_ATTACK
		stance_step = 0
		return TRUE

	// A failed food scan should use a legal wandering step, not freeze in place.
	var/list/directions = get_valid_move_dirs()
	while (length(directions))
		var/direction = pick(directions)
		directions -= direction
		if (ai_step(get_step(src, direction), move_to_delay))
			turns_since_move = 0
			return TRUE
	return FALSE
