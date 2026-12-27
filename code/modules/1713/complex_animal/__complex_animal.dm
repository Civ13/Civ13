/* complex_animals are based off of simple_animals. They have more complex
  AI, require food, and have stamina. */

/mob/living/simple_animal/complex_animal

	var/base_type = /mob/living/simple_animal/complex_animal
	var/stamina = 100
	var/nutrition = 500
	LAZY_VAR(/mob, owner)
	// from how far away can we detect others: must be below or = 30.
	// sight is more accurate than hearing, and hearing more than smelling.
	var/sightrange = 7
	var/hearrange = 10
	var/smellrange = 12
	var/tmp/list/knows_about_mobs = list() // /datum/weakref entries, capped by remember_mob()

	// who are we going to kill or not kill: by default we do NOT kill anyone
	var/friendly_to_base_type = TRUE
	var/list/unfriendly_types = list()

	// if a mob is in unfriendly_types() but friendly_factions(), faction wins
	// for example, guard dogs are unfriendly to humans, except those in their
	// faction
	var/list/friendly_factions = list()

	// any specific people we like or dislike: overrides everything else
	friends = list()
	var/list/enemies = list()

	// icons
	icon = 'icons/mob/animal.dmi'
	icon_state = null
	var/resting_state = null
	var/dead_state = null

	// can we move outside of the area we started in, or an area we were moved to
	var/allow_moving_outside_home = FALSE

	// how likely are we to try and wander each lifetick
	var/wander_probability = 20

	// simple_animal overrides
	response_help   = "pets"
	response_disarm = "pushes"
	response_harm   = "punches"

	//list of people trying to pet the animal
	var/list/friendly_mobs = list()
	var/tameminimum = 100 // minimum friendly value to tame an animal
	var/tamed = FALSE
	var/can_be_tamed = FALSE
	var/starving = FALSE
	var/tmp/hunting = FALSE // walking toward prey
// things we do every life tick: by default, wander every few seconds,
// rest every ~20 minutes. Deplete nutrition over ~30 minutes
/// Runs once per life tick for this animal. Returns FALSE when it is dead.
/mob/living/simple_animal/complex_animal/proc/onEveryLifeTick()

	if (stat == DEAD)
		return FALSE

	if (!client)
		if (prob(1) && prob(15) && !resting && can_rest_specialcheck())
			nap()
		else if (resting && prob(1))
			stop_napping()

	// todo: dehydration

	if (starves) //possible fix for subtypes that shouldn't be starving
		var/nutrition_loss = initial(nutrition)/900
		if (resting)
			nutrition_loss /= 2

		nutrition -= nutrition_loss

		if (nutrition <= initial(nutrition)*0.2)
			//start starving. Will attack animals for food
			starving = TRUE
		else
			starving = FALSE

		if (nutrition <= 0)
			adjustBruteLoss(1)
			nutrition = 5
			visible_message("\The [src] is starving!")

	if (stat == UNCONSCIOUS)
		return -1

	if (!client)
		// With nothing to hunt nearby, a starving animal wanders on.
		if (!starving || !hunt_for_food())
			if (hunting)
				hunting = FALSE
				walk(src, 0)
			if (prob(wander_probability) && !resting && can_wander_specialcheck())
				var/list/possible_wander_locations = list()
				for (var/turf/T in orange(1, src))
					if (!T.density && !istype(T, /turf/wall))
						var/blocked = FALSE
						for (var/atom/movable/AM in storey_contents(T, src))
							if (AM != src && AM.density)
								blocked = TRUE
								break
						if (blocked)
							continue
						if (get_area(T) != get_area(src))
							if (!allow_moving_outside_home)
								continue
						if (istype(src, /mob/living/simple_animal/complex_animal/dog))
							var/mob/living/simple_animal/complex_animal/dog/D = src
							if (D.last_patrol_area == get_area(T))
								continue

						possible_wander_locations += T

				// patrolling dogs will always exit their current area if possible
				var/list/possible_wander_areas = list()
				var/area/forced_wander_area = null

				for (var/turf/T in possible_wander_locations)
					possible_wander_areas |= get_area(T)

				// patrolling dogs will always try to exit their area.
				if (possible_wander_areas.len > 1)
					for (var/area/A in possible_wander_areas)
						if (istype(src, /mob/living/simple_animal/complex_animal/dog))
							var/mob/living/simple_animal/complex_animal/dog/D = src
							if (D.patrolling)
								if (A != get_area(src))
									forced_wander_area = A

				var/list/wander_candidates = list()
				for (var/turf/T in possible_wander_locations)
					if (!forced_wander_area || get_area(T) == forced_wander_area)
						if (forced_wander_area && istype(src, /mob/living/simple_animal/complex_animal/dog))
							var/mob/living/simple_animal/complex_animal/dog/D = src
							if (D.last_patrol_area == get_area(T))
								continue
						wander_candidates += T

				if (wander_candidates.len)
					var/turf/chosen = pick(wander_candidates)
					if (istype(src, /mob/living/simple_animal/complex_animal/dog))
						var/mob/living/simple_animal/complex_animal/dog/D = src
						D.last_patrol_area = get_area(get_turf(D))
					Move(chosen, get_dir(loc, chosen))

	return TRUE

	// todo: starvation

/// Goes after the nearest animal this one can eat: walks to it, bites it, then eats it. Returns FALSE when there is none.
/mob/living/simple_animal/complex_animal/proc/hunt_for_food()
	if (!can_hunt_specialcheck())
		return FALSE
	var/mob/living/simple_animal/prey = null
	var/nearest = 10
	for (var/mob/living/simple_animal/SA in range(9, src))
		var/dist = get_dist(src, SA)
		if (dist < nearest && is_prey(SA))
			prey = SA
			nearest = dist
	if (!prey)
		return FALSE
	stop_napping()
	if (!within_reach(src, prey))
		hunting = TRUE
		walk_to(src, prey, 1, 4)
		return TRUE
	walk(src, 0)
	hunting = FALSE
	set_dir(get_dir(src, prey))
	if (prey.stat == DEAD)
		visible_message("\The [src] eats \the [prey]!")
		nutrition += prey.mob_size*12
		qdel(prey)
	else
		visible_message("\The [src] attacks \the [prey]!")
		do_attack_animation(prey)
		prey.adjustBruteLoss(rand(8,13))
	return TRUE

/// Returns TRUE when this animal would eat SA: an animal of another faction, no larger than itself, on its own storey.
/mob/living/simple_animal/complex_animal/proc/is_prey(mob/living/simple_animal/SA)
	if (SA == src || QDELETED(SA) || SA.mob_size > mob_size || SA.mob_size <= MOB_MINISCULE || SA.faction == faction)
		return FALSE
	if (istype(SA, /mob/living/simple_animal/hostile/human) || !same_storey(src, SA))
		return FALSE
	// A tame animal leaves people's animals alone.
	return !tamed || SA.stat == DEAD || ecology_wild_animal(SA)

/// Hook for subtypes to add extra conditions on hunting. Returns TRUE by default.
/mob/living/simple_animal/complex_animal/proc/can_hunt_specialcheck()
	return TRUE

/// Hook for subtypes to add extra conditions on wandering. Returns TRUE by default.
/mob/living/simple_animal/complex_animal/proc/can_wander_specialcheck()
	return TRUE

/// Hook for subtypes to add extra conditions on resting. Returns TRUE by default.
/mob/living/simple_animal/complex_animal/proc/can_rest_specialcheck()
	return TRUE

// things we do when someone touches us
/// Called when H touches this animal with the given intent. Returns FALSE when the animal is dead, unconscious or player-controlled.
/mob/living/simple_animal/complex_animal/proc/onTouchedBy(var/mob/living/human/H, var/intent = I_HELP)
	if (stat == DEAD || stat == UNCONSCIOUS || client)
		return FALSE
	return TRUE

// things we do when someone attacks us
/// Called when H attacks this animal with W. Returns FALSE when the animal is dead, unconscious or player-controlled.
/mob/living/simple_animal/complex_animal/proc/onAttackedBy(var/mob/living/human/H, var/obj/item/weapon/W)
	if (stat == DEAD || stat == UNCONSCIOUS || client)
		return FALSE
	return TRUE

/* things we do whenever a nearby human moves:
called after H added to knows_about_mobs() */
/// Called when human H moves near this animal. Returns FALSE when the animal is dead, unconscious or player-controlled.
/mob/living/simple_animal/complex_animal/proc/onHumanMovement(var/mob/living/human/H)
	if (stat == DEAD || stat == UNCONSCIOUS || client)
		return FALSE
	return TRUE

// things we do whenever a mob with our base_type moves
/// Called when another animal of the same base type moves. Returns FALSE when the animal is dead, unconscious or player-controlled.
/mob/living/simple_animal/complex_animal/proc/onEveryBaseTypeMovement(var/mob/living/simple_animal/complex_animal/C)
	if (stat == DEAD || stat == UNCONSCIOUS || client)
		return FALSE
	return TRUE

// things we do whenever a mob with type 'X' moves
/// Called when any mob X moves near this animal. Returns FALSE when the animal is dead, unconscious or player-controlled.
/mob/living/simple_animal/complex_animal/proc/onEveryXMovement(var/mob/X)
	if (stat == DEAD || stat == UNCONSCIOUS || client)
		return FALSE
	return TRUE


/mob/living/simple_animal/complex_animal/bullet_act(var/obj/item/projectile/P, var/def_zone)
	var/dmg = P.damage * random_decimal(0.7,1.3)
	if (prob(33))
		dmg /= rand(5,10)
		visible_message("<span class = 'warning'>The [P.name] just grazes \the [src].</span>")
	apply_damage(dmg)
	if (client)
		var/m_faction = P.firer.faction
		if (istype(P, /mob/living/human))
			var/mob/living/human/H = P
			if (map.civilizations)
				m_faction = H.civilization
			else
				m_faction = H.faction_text
		if (P.firer && (P.original == src || !P.firer.original_job || m_faction != faction))
			enemies |= P.firer
			onHumanMovement(P.firer)
			for (var/mob/living/simple_animal/complex_animal/C in oview(7, src))
				if (C.faction == faction && C.type == type)
					C.enemies |= P.firer
					C.onHumanMovement(P.firer)

/mob/living/simple_animal/complex_animal/proc/remember_mob(mob/M)
	if (QDELETED(M))
		return
	var/datum/weakref/W = WEAKREF(M)
	if (!W)
		return
	if (!islist(knows_about_mobs))
		knows_about_mobs = list()
	// Prune dead or collected weakrefs and keep the list bounded.
	for (var/datum/weakref/existing in knows_about_mobs.Copy())
		var/mob/resolved = istype(existing) ? existing.resolve() : null
		if (!resolved || QDELETED(resolved))
			knows_about_mobs -= existing
	knows_about_mobs |= W
	while (knows_about_mobs.len > 16)
		knows_about_mobs.Cut(1, 2)

/mob/living/simple_animal/complex_animal/Destroy()
	if (islist(knows_about_mobs))
		knows_about_mobs.Cut()
	return ..()

/mob/living/simple_animal/complex_animal/death(gibbed, deathmessage = "dies!")
	if (istype(src, /mob/living/simple_animal/complex_animal/dog))
		dog_mob_list -= src
	..(gibbed, deathmessage)
	walk(src, FALSE)
	lying = TRUE