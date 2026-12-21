// Sea predators down the water storeys (docs/rock-storeys.md, "Ocean depths").
//
// The hunters of the open sea. storey_sea_life.dm has the shared AI and the
// on-demand spawning: like the rest they swim the water storeys of their
// depth zones, exist only while someone is down in the sea and are never
// saved.
//
// - Grey hunter sharks hunt open water in packs of two or three. They circle
//   divers and close in on one who is alone (no other diver within
//   SEA_PACK_COVER tiles on their storey) or bleeding; a bleeding diver is
//   smelt twice as far. A sonar ping draws them in to look.
// - The deep ray is rare and keeps a territory in the deep. It follows lights:
//   a submarine's floodlights, a submersible's lamps or a diver's lamp. It
//   rams a lit or noisy boat, but loses interest once she goes dark and quiet,
//   and never rams more than SEA_RAM_PER_ENCOUNTER times before leaving her be
//   for a while, so it cannot sink a boat in one encounter.
// - The abyssal hunter lives only in the abyss and is rarer still. It hunts
//   divers on sight and rams boats the way the deep ray does.
// - The bone crab scavenges the deep: it eats dead sea animals and nips divers
//   who keep still beside it. It never eats a person's body.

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
// Storeys up or down a large animal senses a boat over.
#define SEA_HULL_SENSE_STOREYS 3
#define SEA_CRAB_EAT_TIME (6 SECONDS)
#define SEA_CRAB_STILL_TICKS 3

// ---- Hulls in the water ----

/// Returns the boat down the water storeys on T as list(hull, storey): a submersible, a frame submarine's axis or a dived built hull's craft, at the storey of her main deck. Null when none is there.
/proc/sea_hull_any_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/submersible/P in T) // any storey: the storey is checked below
		if (P.submerged())
			return list(P, P.storey_fitting)
	var/obj/structure/vehicleparts/axis/ship/submarine/B = sea_frame_sub_at(T)
	if (B)
		return list(B, B.dive_storey)
	var/datum/hull_ledger/L = sea_dived_ledger_at(T)
	if (L && L.craft)
		return list(L.craft, L.dive_storey)
	return null

/// Returns TRUE when boat H shows a light: a submarine's floodlights or a submersible's lamps.
/proc/sea_hull_lit(datum/H)
	var/obj/structure/submersible/P = H
	if (istype(P))
		return P.lamps_lit()
	var/obj/structure/vehicleparts/axis/ship/submarine/S = H
	return istype(S) && S.floodlights_lit()

/// Lands a blow from a large animal on boat H at turf at: a dent in a submersible, one leak in a submarine, a slug of water in a built hull. Returns TRUE when it landed.
/proc/sea_hull_ram(datum/H, turf/at, mob/living/attacker, breach_chance = 33)
	var/obj/structure/submersible/P = H
	if (istype(P))
		P.take_ram()
		return TRUE
	var/obj/structure/vehicleparts/axis/ship/submarine/S = H
	if (istype(S))
		S.crew_message(SPAN_DANGER("Something huge slams into the hull and the whole boat shudders!"))
		for (var/mob/M in S.transporting)
			shake_camera(M, 4, 3)
		S.spring_leaks(1)
		return TRUE
	var/datum/craft/C = H
	if (istype(C) && C.ledger)
		// One ram in three (by default) tears a breach in the room it strikes (hull_storey_breaches.dm).
		if (attacker && prob(breach_chance) && C.ledger.open_storey_breach(at, C.ledger.strike_deck(storey_of(attacker)), "Something huge"))
			return TRUE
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

/// Bites L once it is alongside, at most once every bite gap. Returns TRUE when it bit.
/mob/living/simple_animal/sea/predator/proc/sea_strike(mob/living/L)
	if (world.time < bite_next || !sea_reach(L))
		return FALSE
	bite_next = world.time + SEA_SHARK_BITE_GAP
	return sea_bite(L, rand(melee_damage_lower, melee_damage_upper))

/// Returns TRUE when M could still be prey: alive, out in the water, and no more than a storey away.
/mob/living/simple_animal/sea/predator/proc/prey_ok(mob/living/M)
	return M && !QDELETED(M) && sea_diver(M) && M.z == z && abs(storey_of(M) - sea_level()) <= 1

// ---- Grey hunter shark ----

/mob/living/simple_animal/sea/predator/hunter_shark
	name = "grey hunter shark"
	desc = "A lean grey shark that hunts the open water with others of its kind, circling before it strikes."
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

/// Returns TRUE when no other diver is within cover of M on M's storey.
/proc/sea_diver_alone(mob/living/M)
	var/storey = storey_of(M)
	for (var/mob/living/O in range(SEA_PACK_COVER, M))
		if (O != M && sea_diver(O) && storey_of(O) == storey)
			return FALSE
	return TRUE

/// Returns TRUE when diver M is bleeding.
/proc/sea_diver_bleeding(mob/living/M)
	var/mob/living/human/H = M
	return istype(H) && H.is_bleeding_out()

/// Returns a diver worth closing on (alone or bleeding) as list(diver, TRUE), otherwise the nearest diver to circle as list(diver, FALSE), or null.
/mob/living/simple_animal/sea/predator/hunter_shark/proc/pick_prey()
	var/mob/living/circle = null
	var/circle_d = INFINITY
	var/mob/living/strike = null
	var/strike_d = INFINITY
	var/storey = sea_level()
	for (var/mob/living/M in range(SEA_SHARK_SENSE_RANGE * 2, src))
		if (!sea_diver(M) || abs(storey_of(M) - storey) > 1)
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

/// Keeps two or three tiles off M, swimming round it.
/mob/living/simple_animal/sea/predator/hunter_shark/proc/circle_step(mob/living/M)
	var/d = get_dist(src, M)
	if (d > 3)
		return sea_step_toward(M)
	if (d < 2)
		return sea_step_away(M, storey_of(M))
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
			if (sea_reach(prey))
				sea_strike(prey)
			else
				sea_step_toward(prey)
		else
			circle_step(prey)
		return
	// Nobody to hunt: a fresh ping draws it in to look.
	var/list/noise = sea_noise_heard(get_turf(src), sea_level())
	if (noise && (get_dist(src, noise[1]) > 2 || noise[2] != sea_level()))
		sea_step_toward(noise[1], noise[2])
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
	// The boat it is after (a submersible, a submarine axis or a dived craft),
	// her storey, the rams it made at her and when it may ram next or take an
	// interest again.
	// Rams it makes at one boat before leaving her be, and the chance in a hundred that a ram tears a breach.
	var/ram_limit = SEA_RAM_PER_ENCOUNTER
	var/ram_breach_chance = 33
	var/tmp/datum/target_hull = null
	var/tmp/target_storey = 0
	var/tmp/rams = 0
	var/tmp/ram_next = 0
	var/tmp/rest_until = 0

/mob/living/simple_animal/sea/predator/great/death(gibbed, deathmessage)
	target_hull = null
	return ..(gibbed, deathmessage)

/// Returns TRUE when A lies within its territory, or it keeps none.
/mob/living/simple_animal/sea/predator/great/proc/in_territory(atom/A)
	return !territory || !home || get_dist(home, A) <= territory

/// Returns the nearest lit or noisy boat it can sense as list(hull, turf, storey), or null.
/mob/living/simple_animal/sea/predator/great/proc/sense_hull()
	var/storey = sea_level()
	var/list/noise = sea_noise_heard(get_turf(src), storey)
	var/list/best = null
	var/best_d = INFINITY
	for (var/turf/T in range(SEA_LIGHT_SENSE, src))
		var/list/found = sea_hull_any_at(T)
		if (!found || abs(found[2] - storey) > SEA_HULL_SENSE_STOREYS)
			continue
		var/datum/H = found[1]
		if (!sea_hull_lit(H) && !(noise && get_dist(noise[1], T) <= 3))
			continue
		var/d = get_dist(src, T)
		if (d < best_d && in_territory(T))
			best_d = d
			best = list(H, T, found[2])
	return best

/// Returns the tile of target_hull nearest to it, or null.
/mob/living/simple_animal/sea/predator/great/proc/hull_cell()
	var/turf/best = null
	var/best_d = INFINITY
	for (var/turf/T in range(SEA_LIGHT_SENSE, src))
		var/list/found = sea_hull_any_at(T)
		if (found && found[1] == target_hull)
			var/d = get_dist(src, T)
			if (d < best_d)
				best_d = d
				best = T
	return best

/// Drops the boat it was after and leaves boats alone for a while.
/mob/living/simple_animal/sea/predator/great/proc/lose_interest()
	target_hull = null
	rams = 0
	rest_until = world.time + SEA_RAM_REST

/// Follows and rams a lit or noisy boat. Returns TRUE while it is busy with one this tick.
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
	target_storey = sensed[3]
	var/turf/T = hull_cell()
	if (!T)
		lose_interest()
		return FALSE
	if (get_dist(src, T) > 1 || sea_level() != target_storey)
		sea_step_toward(T, target_storey)
		return TRUE
	if (world.time < ram_next)
		return TRUE
	set_dir(get_dir(src, T))
	visible_message(SPAN_DANGER("\The [src] rams the hull!"))
	sea_noise(T, 8, target_storey)
	if (sea_hull_ram(target_hull, T, src, ram_breach_chance))
		rams++
		ram_next = world.time + SEA_RAM_GAP
	if (rams >= ram_limit)
		lose_interest()
	return TRUE

/// Goes back toward home when it has strayed past its territory, otherwise idles.
/mob/living/simple_animal/sea/predator/great/proc/patrol()
	if (!home)
		home = get_turf(src)
	if (territory && get_dist(src, home) > territory)
		sea_step_toward(home, sea_level())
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

/mob/living/simple_animal/sea/predator/great/deep_ray/death(gibbed, deathmessage = "sinks slowly, its lights fading.")
	return ..(gibbed, deathmessage)

/// Returns a diver it would go after, within a storey of it: one with a lit lamp, or one close to its home. Null when none.
/mob/living/simple_animal/sea/predator/great/deep_ray/proc/lit_diver()
	var/best = INFINITY
	var/storey = sea_level()
	. = null
	for (var/mob/living/M in range(SEA_LIGHT_SENSE, src))
		if (!sea_diver(M) || abs(storey_of(M) - storey) > 1 || !in_territory(M))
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
		if (sea_reach(prey))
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

/mob/living/simple_animal/sea/predator/great/abyssal_hunter/death(gibbed, deathmessage = "thrashes once and goes limp.")
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea/predator/great/abyssal_hunter/sea_ai()
	if (sea_fleeing())
		return
	if (prey && !prey_ok(prey))
		prey = null
	if (!prey)
		prey = sea_nearest_diver(8)
	if (prey)
		if (sea_reach(prey))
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

/mob/living/simple_animal/sea/predator/bone_crab/death(gibbed, deathmessage)
	meal = null
	still = null
	return ..(gibbed, deathmessage)

/// Returns the nearest dead sea animal within a storey of it, or null. A person's body is never eaten.
/mob/living/simple_animal/sea/predator/bone_crab/proc/find_meal()
	var/best = INFINITY
	var/storey = sea_level()
	. = null
	for (var/mob/living/simple_animal/sea/A in range(6, src))
		if (A == src || A.stat != DEAD || istype(A, /mob/living/simple_animal/sea/predator/bone_crab) || abs(storey_of(A) - storey) > 1)
			continue
		var/d = get_dist(src, A)
		if (d < best)
			best = d
			. = A

/// Counts how long each diver beside it on its storey has kept still; returns one to nip, or null.
/mob/living/simple_animal/sea/predator/bone_crab/proc/still_diver()
	var/list/now = list()
	var/storey = sea_level()
	. = null
	for (var/mob/living/M in range(1, src))
		if (!sea_diver(M) || storey_of(M) != storey)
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
	// A diver beside it: it waits to see whether they keep still.
	if (still)
		return
	if (meal && (QDELETED(meal) || meal.stat != DEAD))
		meal = null
		eat_until = 0
	if (!meal)
		meal = find_meal()
	if (meal)
		if (get_dist(src, meal) > 1 || storey_of(meal) != sea_level())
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
#undef SEA_HULL_SENSE_STOREYS
#undef SEA_CRAB_EAT_TIME
#undef SEA_CRAB_STILL_TICKS
