// The attendant and the guest: the Backrooms creatures that hunt by sight. Each
// round has one creature (threat_type of its map): the Car Park has the attendant
// and the Birthday Party the guest. Art: tests/sprites/create_backrooms_creatures.py.

#define PROWLER_LIT 0.12 // a tile this bright shows what stands on it

/// Returns TRUE when it is light enough at A to see what is there.
/proc/liminal_lit(atom/A)
	var/turf/T = get_turf(A)
	return T && T.get_lumcount() >= PROWLER_LIT

/mob/living/simple_animal/hostile/prowler
	icon_gib = null
	maxHealth = 120
	health = 120
	melee_damage_lower = 15
	melee_damage_upper = 25
	move_to_delay = 3
	faction = "neutral"
	pixel_x = -8 // a 48-wide frame, centred on its tile
	var/sight_range = 9
	var/tmp/turf/heading = null // where it is going while it has nobody to hunt
	var/tmp/heading_until = 0 // world.time stamp: never saved
	var/tmp/hunting = FALSE // it has somebody in its senses

/mob/living/simple_animal/hostile/prowler/Destroy()
	heading = null
	return ..()

// It picks its prey in think(), not in the common hunting code.
/mob/living/simple_animal/hostile/prowler/FindTarget()
	return null

/// Returns TRUE when it can tell that H, who is in view, is there.
/mob/living/simple_animal/hostile/prowler/proc/notices(mob/living/human/H)
	return TRUE

/// Called when it starts hunting H.
/mob/living/simple_animal/hostile/prowler/proc/hunt_started(mob/living/human/H)
	return

/// Called when it loses its prey.
/mob/living/simple_animal/hostile/prowler/proc/hunt_ended()
	return

/mob/living/simple_animal/hostile/prowler/Life()
	..()
	if (stat == CONSCIOUS)
		think()

/// Returns the nearest living person it notices, or null.
/mob/living/simple_animal/hostile/prowler/proc/nearest_prey()
	var/mob/living/human/prey = null
	for (var/mob/living/human/H in hearers(sight_range, src))
		if (H.stat == DEAD || storey_out_of_reach(src, H) && get_dist(src, H) <= 1)
			continue
		if (get_dist(src, H) > 1 && !notices(H))
			continue
		if (!prey || get_dist(src, H) < get_dist(src, prey))
			prey = H
	return prey

/// Goes after the nearest person it notices, or walks the halls. With a player in it, it only shows that it has noticed somebody.
/mob/living/simple_animal/hostile/prowler/proc/think()
	var/mob/living/human/prey = nearest_prey()
	if (!prey != !hunting)
		hunting = !!prey
		if (prey)
			hunt_started(prey)
		else
			hunt_ended()
	if (player_held()) // playable_creatures.dm
		return
	if (prey)
		if (target_mob != prey)
			npc_set_combat_target(prey)
		stance = HOSTILE_STANCE_ATTACK
		// Where they were last noticed is where it looks for them next.
		set_heading(get_turf(prey))
		npc_subtile_species_walk("path", prey, move_to_delay, 0, 1)
		return
	if (target_mob)
		npc_set_combat_target(null)
		stance = HOSTILE_STANCE_IDLE
		npc_subtile_stop_continuous_walk()
	if (!heading || get_dist(src, heading) <= 1 || world.time > heading_until)
		set_heading(prowl_turf())
	if (heading)
		npc_subtile_species_walk("path", heading, move_to_delay, 0, 1)

/// Sends it to T for the next 15 seconds.
/mob/living/simple_animal/hostile/prowler/proc/set_heading(turf/T)
	if (heading != T && npc_subtile_pending_intent && npc_subtile_pending_intent.kind == "wild" && npc_subtile_pending_intent.target == heading)
		npc_subtile_cancel_pending("wild")
	heading = T
	heading_until = world.time + 150

/// Returns an open tile to walk to next, more often than not towards the nearest living person.
/mob/living/simple_animal/hostile/prowler/proc/prowl_turf()
	var/mob/living/human/nearest = null
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && H.z == z && (!nearest || get_dist(src, H) < get_dist(src, nearest)))
			nearest = H
	var/closer = nearest && prob(65)
	var/turf/best = null
	for (var/i = 1 to 12)
		var/turf/T = locate(x + rand(-10, 10), y + rand(-10, 10), z)
		if (!istype(T, /turf/floor) || T.density || get_dist(src, T) < 4)
			continue
		if (!closer)
			return T
		if (!best || get_dist(T, nearest) < get_dist(best, nearest))
			best = T
	return best

// ---- the attendant ----
// It sees whoever stands in the light, and nobody in the dark. A flashlight
// lights up the person who holds it.
/mob/living/simple_animal/hostile/prowler/attendant
	name = "attendant"
	desc = "A car park attendant's coat, buttoned to the floor. Under the cap there are two lamps and no face. It looks for people wherever there is light."
	icon = 'icons/mob/monsters/attendant.dmi'
	icon_state = "attendant"
	icon_living = "attendant"
	icon_dead = "attendant_dead"
	attack_verb = "grabs at"

/mob/living/simple_animal/hostile/prowler/attendant/notices(mob/living/human/H)
	return liminal_lit(H)

/mob/living/simple_animal/hostile/prowler/attendant/hunt_started(mob/living/human/H)
	icon_state = "attendant_lit"
	set_light(2, 1, "#FFE6A8")
	visible_message(SPAN_DANGER("The lamps under \the [src]'s cap come on and turn towards [H]."))

/mob/living/simple_animal/hostile/prowler/attendant/hunt_ended()
	icon_state = icon_living
	set_light(0)
	visible_message(SPAN_NOTICE("The lamps under \the [src]'s cap go out."))

/mob/living/simple_animal/hostile/prowler/attendant/death()
	set_light(0)
	..()

/mob/living/simple_animal/hostile/prowler/attendant/AttackingTarget()
	if (target_mob && Adjacent(target_mob) && !storey_out_of_reach(src, target_mob))
		set_dir(get_dir(src, target_mob))
		flick("attendant_attack", src)
	return ..()

// ---- the guest ----
// It comes for the nearest person, but it cannot move or strike while anyone is
// looking at it. Looking means facing it, awake, with it in sight and in the light.
/mob/living/simple_animal/hostile/prowler/guest
	name = "guest"
	desc = "Somebody wrapped from head to foot in red gift paper, with a ribbon and a party hat. It keeps perfectly still while you look at it."
	icon = 'icons/mob/monsters/guest.dmi'
	icon_state = "guest"
	icon_living = "guest"
	icon_dead = "guest_dead"
	attack_verb = "clutches at"

/// Returns TRUE when H, who has a clear line to it, is looking at it.
/mob/living/simple_animal/hostile/prowler/guest/proc/looked_at_by(mob/living/human/H)
	if (H.stat != CONSCIOUS || H.sleeping > 0 || H.blinded || H.eye_blind || (H.sdisabilities & BLIND))
		return FALSE
	if (get_dist(src, H) > 1 && !liminal_lit(src))
		return FALSE
	var/dx = x - H.x
	var/dy = y - H.y
	if (!dx && !dy)
		return TRUE
	return ((H.dir & NORTH) && dy > 0) || ((H.dir & SOUTH) && dy < 0) || ((H.dir & EAST) && dx > 0) || ((H.dir & WEST) && dx < 0)

/// Returns TRUE when anyone is looking at it.
/mob/living/simple_animal/hostile/prowler/guest/proc/watched()
	for (var/mob/living/human/H in hearers(sight_range, src))
		if (looked_at_by(H))
			return TRUE
	return FALSE

/mob/living/simple_animal/hostile/prowler/guest/Move()
	if (stat == CONSCIOUS && !pulledby && watched())
		return FALSE
	. = ..()
	if (. && stat == CONSCIOUS)
		// It stretches out its hands when it is close to somebody.
		var/mob/living/human/prey = player_held() ? nearest_prey() : target_mob
		icon_state = prey && get_dist(src, prey) <= 3 ? "guest_reach" : icon_living

/mob/living/simple_animal/hostile/prowler/guest/set_dir()
	if (stat == CONSCIOUS && watched())
		return FALSE
	return ..()

/mob/living/simple_animal/hostile/prowler/guest/AttackTarget()
	if (watched())
		return FALSE
	return ..()

/mob/living/simple_animal/hostile/prowler/guest/AttackingTarget()
	if (watched())
		return FALSE
	if (target_mob && Adjacent(target_mob) && !storey_out_of_reach(src, target_mob))
		set_dir(get_dir(src, target_mob))
		icon_state = "guest_reach"
		flick("guest_attack", src)
	return ..()

/mob/living/simple_animal/hostile/prowler/guest/hunt_ended()
	if (!watched())
		icon_state = icon_living

#undef PROWLER_LIT
