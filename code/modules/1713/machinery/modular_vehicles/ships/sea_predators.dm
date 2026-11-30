// Sea predators on the seabed (ocean phase 5).
//
// The second wave of sea-layer animals (sea_life.dm has the shared AI and the
// on-demand spawning). Like the rest they live only in the open water of their
// depth zones, exist only while someone is down in the sea, and are never
// saved.
//
// - Grey hunter sharks hunt open water in packs of two or three. They circle
//   divers and close in on one who is alone (no other diver within
//   SEA_PACK_COVER tiles) or bleeding; a bleeding diver is smelt twice as far.
//   A sonar ping draws them in to look.
// - The deep ray is rare and keeps a territory in the deep. It follows lights:
//   a submarine's floodlights or a diver's lamp. It rams a lit or noisy boat,
//   springing a leak, but loses interest once the boat goes dark and quiet,
//   and never rams more than SEA_RAM_PER_ENCOUNTER times before leaving it be
//   for a while, so it cannot sink a boat in one encounter.
// - The abyssal hunter lives only in the abyss and is rarer still. It hunts
//   divers on sight and rams boats the same way the deep ray does.
// - The bone crab scavenges the deep: it eats dead sea animals and nips divers
//   who stand still beside it. It never eats a person's body.

// Tiles around a diver in which another diver counts as cover from a pack.
#define SEA_PACK_COVER 3
#define SEA_SHARK_SENSE_RANGE 7
#define SEA_SHARK_BITE_GAP (4 SECONDS)
// Rams a large animal makes at one boat before it leaves her be.
#define SEA_RAM_PER_ENCOUNTER 2
#define SEA_RAM_GAP (20 SECONDS)
#define SEA_RAM_REST (5 MINUTES)
// Share of a built hull's bilge one ram lets in.
#define SEA_RAM_WATER 0.04
#define SEA_LIGHT_SENSE 12
#define SEA_CRAB_EAT_TIME (6 SECONDS)
#define SEA_CRAB_STILL_TICKS 3

// ---- Hulls in the water ----

// The submerged boat whose hull covers T, as the thing to hit: a submarine's
// axis or a dived built hull's craft. null when nothing dived covers T.
/proc/sea_hull_at(turf/T)
	if (!T || !sea_layer_cell(T))
		return null
	// A personal submersible out in the water (naval/personal_submersible.dm).
	for (var/obj/structure/submersible/P in T)
		if (P.submerged())
			return P
	if (!T.iscovered())
		return null
	for (var/obj/structure/vehicleparts/frame/F in T)
		var/obj/structure/vehicleparts/axis/ship/submarine/S = F.axis
		if (istype(S) && S.submerged)
			return S
	var/datum/craft/C = craft_at(T)
	if (C && C.ledger && C.ledger.dived)
		return C
	return null

// TRUE when a submerged boat shows a light: a submarine's floodlights.
/proc/sea_hull_lit(datum/H)
	var/obj/structure/submersible/P = H
	if (istype(P))
		return P.lamps_lit()
	var/obj/structure/vehicleparts/axis/ship/submarine/S = H
	return istype(S) && S.floodlights_lit()

// A blow from a large animal: one leak in a submarine, a slug of water in a
// built hull. TRUE when it landed.
/proc/sea_hull_ram(datum/H, turf/at, mob/living/attacker)
	var/obj/structure/submersible/P = H
	if (istype(P))
		P.take_ram()
		return TRUE
	var/obj/structure/vehicleparts/axis/ship/submarine/S = H
	if (istype(S))
		S.crew_message(SPAN_DANGER("Something huge slams into the hull! The whole boat shudders."))
		for (var/mob/M in S.transporting)
			shake_camera(M, 4, 3)
		S.spring_leaks(1)
		return TRUE
	var/datum/craft/C = H
	if (istype(C) && C.ledger)
		C.crew_message(SPAN_DANGER("Something huge slams into the [C.name]! Water spurts through her sprung plates."))
		C.ledger.add_water(max(1, round(C.ledger.capacity() * SEA_RAM_WATER)), null, at)
		return TRUE
	return FALSE

// ---- Predators ----

/mob/living/simple_animal/sea/predator
	name = "sea predator"
	attack_sound = 'sound/weapons/bite.ogg'
	// Below this share of its health it stops hunting and bolts.
	var/flee_below = 0.3
	var/tmp/mob/living/prey = null
	var/tmp/bite_next = 0

/mob/living/simple_animal/sea/predator/persistence_runtime_var(key)
	return (key in list("prey", "bite_next")) || ..(key)

/mob/living/simple_animal/sea/predator/death(gibbed, deathmessage)
	prey = null
	return ..(gibbed, deathmessage)

// Hurt: bites back at whoever did it while strong, bolts once badly hurt.
/mob/living/simple_animal/sea/predator/sea_alarm(atom/source)
	if (health < maxHealth * flee_below)
		prey = null
		sea_start_flee(source)
		return
	var/mob/living/L = source
	if (istype(L) && sea_diver(L))
		prey = L

// Bites its prey once it is alongside, at most once every bite gap.
/mob/living/simple_animal/sea/predator/proc/sea_strike(mob/living/L)
	if (world.time < bite_next || !Adjacent(L))
		return FALSE
	bite_next = world.time + SEA_SHARK_BITE_GAP
	return sea_bite(L, rand(melee_damage_lower, melee_damage_upper))

// TRUE when M is a diver who could be prey (still alive, out in the water).
/mob/living/simple_animal/sea/predator/proc/prey_ok(mob/living/M)
	return M && !QDELETED(M) && sea_diver(M) && M.z == z

// ---- Grey hunter shark ----

/mob/living/simple_animal/sea/predator/hunter_shark
	name = "grey hunter shark"
	desc = "A lean grey shark that hunts the open water with others of its kind. It circles before it strikes."
	icon = 'icons/mob/sea_predators.dmi'
	icon_state = "hunter_shark"
	icon_living = "hunter_shark"
	icon_dead = "hunter_shark_dead"
	mob_size = MOB_MEDIUM
	health = 90
	maxHealth = 90
	zone_min = SEA_ZONE_OPEN
	zone_max = SEA_ZONE_DEEP
	swim_interval = 5
	melee_damage_lower = 12
	melee_damage_upper = 18
	sea_meat_amount = 3

// TRUE when no other diver is within cover of M.
/proc/sea_diver_alone(mob/living/M)
	for (var/mob/living/O in range(SEA_PACK_COVER, M))
		if (O != M && sea_diver(O))
			return FALSE
	return TRUE

/proc/sea_diver_bleeding(mob/living/M)
	var/mob/living/human/H = M
	return istype(H) && H.is_bleeding_out()

// A diver worth closing on: alone or bleeding. Otherwise the nearest diver to
// circle. Returns list(diver, close_in) or null.
/mob/living/simple_animal/sea/predator/hunter_shark/proc/pick_prey()
	var/mob/living/circle = null
	var/circle_d = INFINITY
	var/mob/living/strike = null
	var/strike_d = INFINITY
	for (var/mob/living/M in range(SEA_SHARK_SENSE_RANGE * 2, src))
		if (!sea_diver(M))
			continue
		var/d = get_dist(src, M)
		var/bleeding = sea_diver_bleeding(M)
		if (d > (bleeding ? SEA_SHARK_SENSE_RANGE * 2 : SEA_SHARK_SENSE_RANGE))
			continue
		if ((bleeding || sea_diver_alone(M)) && d < strike_d)
			strike_d = d
			strike = M
		if (d < circle_d)
			circle_d = d
			circle = M
	if (strike)
		return list(strike, TRUE)
	if (circle)
		return list(circle, FALSE)
	return null

// Keeps two or three tiles off M, swimming round it.
/mob/living/simple_animal/sea/predator/hunter_shark/proc/circle_step(mob/living/M)
	var/d = get_dist(src, M)
	if (d > 3)
		return sea_step_toward(M)
	if (d < 2)
		return sea_step_away(M)
	return sea_step_near(turn(get_dir(M, src), 90))

/mob/living/simple_animal/sea/predator/hunter_shark/sea_ai()
	if (sea_fleeing())
		return
	if (prey && !prey_ok(prey))
		prey = null
	var/close_in = FALSE
	var/list/found = pick_prey()
	if (found)
		if (!prey || get_dist(src, found[1]) < get_dist(src, prey))
			prey = found[1]
		close_in = prey == found[1] ? found[2] : (sea_diver_bleeding(prey) || sea_diver_alone(prey))
	if (prey)
		// The diver who hurt it is fair game whatever the company.
		if (close_in || prey == lastattacker)
			if (Adjacent(prey))
				sea_strike(prey)
			else
				sea_step_toward(prey)
		else
			circle_step(prey)
		return
	// Nobody to hunt: a fresh ping draws it in to look.
	var/turf/noise = sea_noise_heard(get_turf(src))
	if (noise && get_dist(src, noise) > 2)
		sea_step_toward(noise)
		return
	// Keep with the pack.
	for (var/mob/living/simple_animal/sea/predator/hunter_shark/S in range(6, src))
		if (S != src && S.stat == CONSCIOUS && get_dist(src, S) > 3)
			sea_step_toward(S)
			return
	sea_wander()

// ---- Large animals that ram boats ----

/mob/living/simple_animal/sea/predator/great
	icon = 'icons/mob/sea_predators_large.dmi'
	pixel_x = -16
	pixel_y = -16
	mob_size = MOB_LARGE
	flee_below = 0.2
	sea_meat = /obj/item/weapon/reagent_containers/food/snacks/meat
	// How far from home it keeps; 0 for no territory.
	var/territory = 0
	var/tmp/turf/home = null
	// The boat it is after (a submarine axis or a dived craft), the rams it
	// made at her and when it may ram next or take an interest again.
	var/tmp/datum/target_hull = null
	var/tmp/rams = 0
	var/tmp/ram_next = 0
	var/tmp/rest_until = 0

/mob/living/simple_animal/sea/predator/great/persistence_runtime_var(key)
	return (key in list("home", "target_hull", "rams", "ram_next", "rest_until")) || ..(key)

/mob/living/simple_animal/sea/predator/great/death(gibbed, deathmessage)
	target_hull = null
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea/predator/great/proc/in_territory(atom/A)
	return !territory || !home || get_dist(home, A) <= territory

// The nearest lit or noisy boat it can sense, as list(hull, turf), or null.
/mob/living/simple_animal/sea/predator/great/proc/sense_hull()
	var/turf/noise = sea_noise_heard(get_turf(src))
	var/list/best = null
	var/best_d = INFINITY
	for (var/turf/T in range(SEA_LIGHT_SENSE, src))
		var/datum/H = sea_hull_at(T)
		if (!H || !(sea_hull_lit(H) || noise && get_dist(noise, T) <= 3))
			continue
		var/d = get_dist(src, T)
		if (d < best_d && in_territory(T))
			best_d = d
			best = list(H, T)
	return best

// The hull cell of target_hull nearest to it, or null.
/mob/living/simple_animal/sea/predator/great/proc/hull_cell()
	var/turf/best = null
	var/best_d = INFINITY
	for (var/turf/T in range(SEA_LIGHT_SENSE, src))
		if (sea_hull_at(T) == target_hull)
			var/d = get_dist(src, T)
			if (d < best_d)
				best_d = d
				best = T
	return best

// Drops the boat it was after and leaves boats alone for a while.
/mob/living/simple_animal/sea/predator/great/proc/lose_interest()
	target_hull = null
	rams = 0
	rest_until = world.time + SEA_RAM_REST

// TRUE while it is busy with a boat this tick.
/mob/living/simple_animal/sea/predator/great/proc/hull_ai()
	if (world.time < rest_until)
		return FALSE
	var/list/sensed = sense_hull()
	if (!target_hull)
		if (!sensed)
			return FALSE
		target_hull = sensed[1]
		rams = 0
	// Dark and quiet: nothing left to follow.
	if (!sensed || sensed[1] != target_hull)
		lose_interest()
		return FALSE
	var/turf/T = hull_cell()
	if (!T)
		lose_interest()
		return FALSE
	if (get_dist(src, T) > 1)
		sea_step_toward(T)
		return TRUE
	if (world.time < ram_next)
		return TRUE
	set_dir(get_dir(src, T))
	visible_message(SPAN_DANGER("\The [src] rams the hull!"))
	sea_noise(T, 8)
	if (sea_hull_ram(target_hull, T, src))
		rams++
		ram_next = world.time + SEA_RAM_GAP
	if (rams >= SEA_RAM_PER_ENCOUNTER)
		lose_interest()
	return TRUE

// Goes back toward home when it has strayed past its territory.
/mob/living/simple_animal/sea/predator/great/proc/patrol()
	if (!home)
		home = get_turf(src)
	if (territory && get_dist(src, home) > territory)
		sea_step_toward(home)
		return
	sea_idle_step()

// ---- Deep ray ----

/mob/living/simple_animal/sea/predator/great/deep_ray
	name = "deep ray"
	desc = "A vast dark ray with faint lights along its wings. It keeps to its own stretch of the deep and follows anything that shines."
	icon_state = "deep_ray"
	icon_living = "deep_ray"
	icon_dead = "deep_ray_dead"
	health = 260
	maxHealth = 260
	zone_min = SEA_ZONE_DEEP
	zone_max = SEA_ZONE_ABYSS
	swim_interval = 7
	idle_every = 2
	melee_damage_lower = 10
	melee_damage_upper = 16
	sea_meat_amount = 6
	territory = 14

/mob/living/simple_animal/sea/predator/great/deep_ray/New()
	..()
	set_light(2, 1, "#7fd8ff")

/mob/living/simple_animal/sea/predator/great/deep_ray/death(gibbed, deathmessage = "sinks slowly, its lights fading.")
	set_light(0)
	return ..(gibbed, deathmessage)

// A diver it would go after: one with a lit lamp, or one close to its home.
/mob/living/simple_animal/sea/predator/great/deep_ray/proc/lit_diver()
	var/best = INFINITY
	. = null
	for (var/mob/living/M in range(SEA_LIGHT_SENSE, src))
		if (!sea_diver(M) || !in_territory(M))
			continue
		if (!sea_lamp_lit(M) && !(home && get_dist(home, M) <= 3))
			continue
		var/d = get_dist(src, M)
		if (d < best)
			best = d
			. = M

/mob/living/simple_animal/sea/predator/great/deep_ray/sea_ai()
	if (sea_fleeing())
		return
	if (prey && (!prey_ok(prey) || !in_territory(prey)))
		prey = null
	if (prey || (prey = lit_diver()))
		if (Adjacent(prey))
			if (sea_strike(prey))
				visible_message(SPAN_DANGER("\The [src] lashes [prey] with its tail!"))
		else
			sea_step_toward(prey)
		return
	if (hull_ai())
		return
	patrol()

// ---- Abyssal hunter ----

/mob/living/simple_animal/sea/predator/great/abyssal_hunter
	name = "abyssal hunter"
	desc = "A long armoured hunter of the lightless abyss, its jaw lined with needle teeth and pale lures glowing along its head."
	icon_state = "abyssal_hunter"
	icon_living = "abyssal_hunter"
	icon_dead = "abyssal_hunter_dead"
	health = 400
	maxHealth = 400
	zone_min = SEA_ZONE_ABYSS
	zone_max = SEA_ZONE_ABYSS
	swim_interval = 5
	melee_damage_lower = 20
	melee_damage_upper = 28
	sea_meat_amount = 8
	flee_below = 0.15

/mob/living/simple_animal/sea/predator/great/abyssal_hunter/New()
	..()
	set_light(1, 1, "#c8f0ff")

/mob/living/simple_animal/sea/predator/great/abyssal_hunter/death(gibbed, deathmessage = "thrashes once and goes limp.")
	set_light(0)
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea/predator/great/abyssal_hunter/sea_ai()
	if (sea_fleeing())
		return
	if (prey && !prey_ok(prey))
		prey = null
	if (!prey)
		prey = sea_nearest_diver(8)
	if (prey)
		if (Adjacent(prey))
			sea_strike(prey)
		else
			sea_step_toward(prey)
		return
	if (hull_ai())
		return
	patrol()

// ---- Bone crab ----

/mob/living/simple_animal/sea/predator/bone_crab
	name = "bone crab"
	desc = "A pale, bony crab of the deep that picks over whatever dies down here. It nips at anything that keeps still."
	icon = 'icons/mob/sea_predators.dmi'
	icon_state = "bone_crab"
	icon_living = "bone_crab"
	icon_dead = "bone_crab_dead"
	mob_size = MOB_SMALL
	health = 40
	maxHealth = 40
	zone_min = SEA_ZONE_DEEP
	zone_max = SEA_ZONE_ABYSS
	swim_interval = 10
	idle_every = 2
	melee_damage_lower = 3
	melee_damage_upper = 6
	sea_meat = /obj/item/weapon/reagent_containers/food/snacks/rawcrab
	sea_meat_amount = 2
	flee_below = 0.5
	var/tmp/mob/living/simple_animal/sea/meal = null
	var/tmp/eat_until = 0
	// Divers it has seen beside it, and how many ticks each has kept still.
	var/tmp/list/still = null

/mob/living/simple_animal/sea/predator/bone_crab/persistence_runtime_var(key)
	return (key in list("meal", "eat_until", "still")) || ..(key)

/mob/living/simple_animal/sea/predator/bone_crab/death(gibbed, deathmessage)
	meal = null
	still = null
	return ..(gibbed, deathmessage)

// Only ever dead sea animals: a person's body is never eaten.
/mob/living/simple_animal/sea/predator/bone_crab/proc/find_meal()
	var/best = INFINITY
	. = null
	for (var/mob/living/simple_animal/sea/A in range(6, src))
		if (A == src || A.stat != DEAD || istype(A, /mob/living/simple_animal/sea/predator/bone_crab))
			continue
		var/d = get_dist(src, A)
		if (d < best)
			best = d
			. = A

// Counts how long each adjacent diver has kept still; returns one to nip.
/mob/living/simple_animal/sea/predator/bone_crab/proc/still_diver()
	var/list/now = list()
	. = null
	for (var/mob/living/M in range(1, src))
		if (!sea_diver(M))
			continue
		var/key = "\ref[M]"
		var/list/seen = still ? still[key] : null
		var/ticks = 0
		if (seen && seen[1] == M.x && seen[2] == M.y)
			ticks = seen[3] + 1
		now[key] = list(M.x, M.y, ticks)
		if (ticks >= SEA_CRAB_STILL_TICKS && !.)
			. = M
	still = now.len ? now : null

/mob/living/simple_animal/sea/predator/bone_crab/sea_ai()
	if (sea_fleeing())
		return
	var/mob/living/M = still_diver()
	if (M)
		if (sea_strike(M))
			still -= "\ref[M]"
		return
	if (meal && (QDELETED(meal) || meal.stat != DEAD))
		meal = null
		eat_until = 0
	if (!meal)
		meal = find_meal()
	if (meal)
		if (!Adjacent(meal) && meal.loc != loc)
			eat_until = 0
			sea_step_toward(meal)
			return
		if (!eat_until)
			eat_until = world.time + SEA_CRAB_EAT_TIME
			visible_message(SPAN_NOTICE("\The [src] starts picking at \the [meal]."))
			return
		if (world.time >= eat_until)
			visible_message(SPAN_NOTICE("\The [src] picks \the [meal] clean."))
			qdel(meal)
			meal = null
			eat_until = 0
		return
	sea_idle_step()

#undef SEA_PACK_COVER
#undef SEA_SHARK_SENSE_RANGE
#undef SEA_SHARK_BITE_GAP
#undef SEA_RAM_PER_ENCOUNTER
#undef SEA_RAM_GAP
#undef SEA_RAM_REST
#undef SEA_RAM_WATER
#undef SEA_LIGHT_SENSE
#undef SEA_CRAB_EAT_TIME
#undef SEA_CRAB_STILL_TICKS
