// Great hull hunters and their nests, for crew submarine rounds only (Deep Crew,
// code/game/objects/map_metadata/deep_crew.dm). A map turns them on with the
// "sea_hunters" part family; nothing here spawns on its own, so Persistence never
// sees them. They use the predator AI in storey_sea_predators.dm.
//
// - The plate leech fastens on a dived boat and rasps at her plating, opening a
//   breach in the room it works at every SEA_LEECH_TEAR_GAP. Divers must kill it
//   or drive it off; it lets go when hurt, when she surfaces, or when she pulls
//   away faster than it can follow.
// - The trench brute rams like the deep ray, but keeps at it longer and tears
//   breaches more often.
// - A leech nest on the bottom sends out leeches while a boat or a diver is near,
//   a few at a time, until divers break it up.

#define SEA_LEECH_TEAR_GAP (30 SECONDS)
#define SEA_LEECH_SHAKE_OFF 3
#define SEA_LEECH_SENSE 10
#define SEA_NEST_SPAWN_GAP (90 SECONDS)
#define SEA_NEST_BROOD_MAX 3
#define SEA_NEST_WAKE_RANGE 10
#define SEA_NEST_WAKE_STOREYS 4

/// Returns TRUE when this map lets the great hull hunters out.
/proc/sea_hunters_on()
	return map_part_family_on("sea_hunters")

/// Tears at boat H at turf at: a breach in a built hull's room, a dent or a leak otherwise. Returns TRUE when it landed.
/proc/sea_hull_tear(datum/H, turf/at, mob/living/attacker, cause = "Something")
	var/datum/craft/C = H
	if (istype(C) && C.ledger)
		if (C.ledger.open_storey_breach(at, C.ledger.strike_deck(storey_of(attacker)), cause))
			return TRUE
	return sea_hull_ram(H, at, attacker, 0)

// ---- Plate leech ----

/mob/living/simple_animal/sea/predator/great/plate_leech
	name = "plate leech"
	desc = "A long grey eel-like hunter with a round mouth of hooked teeth. It fastens on a boat's hull and rasps through her plating."
	icon_state = "abyssal_hunter"
	icon_living = "abyssal_hunter"
	icon_dead = "abyssal_hunter_dead"
	color = "#8c9a7e"
	health = 160
	maxHealth = 160
	zone_min = SEA_ZONE_OPEN
	zone_max = SEA_ZONE_ABYSS
	swim_interval = 4
	melee_damage_lower = 8
	melee_damage_upper = 14
	sea_meat_amount = 4
	flee_below = 0.4
	sea_keep = TRUE
	var/tmp/datum/latched = null
	var/tmp/latched_storey = 0
	var/tmp/tear_next = 0

/mob/living/simple_animal/sea/predator/great/plate_leech/New()
	..()
	transform = matrix() * 0.75

/mob/living/simple_animal/sea/predator/great/plate_leech/death(gibbed, deathmessage = "lets go and drifts away, limp.")
	latched = null
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea/predator/great/plate_leech/sea_alarm(atom/source)
	if (latched && health < maxHealth * flee_below)
		let_go("tears itself free and flees")
	return ..()

/// Lets go of the boat it is fastened on, with how it went.
/mob/living/simple_animal/sea/predator/great/plate_leech/proc/let_go(how = "lets go of the hull")
	if (!latched)
		return
	var/datum/craft/C = latched
	if (istype(C))
		C.crew_message(SPAN_NOTICE("The grinding on the hull stops."))
	visible_message(SPAN_NOTICE("\The [src] [how]."))
	latched = null
	lose_interest()

/// Fastens on boat H at storey.
/mob/living/simple_animal/sea/predator/great/plate_leech/proc/fasten(datum/H, storey)
	latched = H
	latched_storey = storey
	target_hull = H
	tear_next = world.time + SEA_LEECH_TEAR_GAP
	var/datum/craft/C = H
	if (istype(C))
		C.crew_message(SPAN_DANGER("Something fastens onto the hull with a grinding scrape."))
	visible_message(SPAN_DANGER("\The [src] fastens its mouth on the hull!"))

/// Works at the boat it is fastened on. Returns TRUE while it is still fastened.
/mob/living/simple_animal/sea/predator/great/plate_leech/proc/leech_ai()
	var/turf/T = hull_cell()
	if (!T)
		let_go("is shaken loose")
		return FALSE
	var/list/found = sea_hull_any_at(T)
	if (!found || found[1] != latched)
		let_go("is shaken loose")
		return FALSE
	latched_storey = found[2]
	if (get_dist(src, T) > SEA_LEECH_SHAKE_OFF)
		let_go("is shaken loose as she pulls away")
		return FALSE
	if (get_dist(src, T) > 1 || sea_level() != latched_storey)
		sea_step_toward(T, latched_storey)
		return TRUE
	set_dir(get_dir(src, T))
	if (world.time >= tear_next)
		tear_next = world.time + SEA_LEECH_TEAR_GAP
		sea_noise(T, 6, latched_storey)
		visible_message(SPAN_DANGER("\The [src] rasps a hole through the plating!"))
		sea_hull_tear(latched, T, src, "A plate leech")
	return TRUE

/mob/living/simple_animal/sea/predator/great/plate_leech/sea_ai()
	if (sea_fleeing())
		return
	if (latched)
		if (leech_ai())
			return
	if (prey && !prey_ok(prey))
		prey = null
	if (prey)
		if (sea_reach(prey))
			sea_strike(prey)
		else
			sea_step_toward(prey)
		return
	if (world.time >= rest_until)
		var/list/sensed = sense_any_hull()
		if (sensed)
			target_hull = sensed[1]
			var/turf/T = sensed[2]
			if (get_dist(src, T) <= 1 && sea_level() == sensed[3])
				fasten(sensed[1], sensed[3])
			else
				sea_step_toward(T, sensed[3])
			return
	patrol()

/// Returns the nearest dived boat it can reach as list(hull, turf, storey), lit or dark, or null.
/mob/living/simple_animal/sea/predator/great/plate_leech/proc/sense_any_hull()
	var/storey = sea_level()
	var/best_d = INFINITY
	. = null
	for (var/turf/T in range(SEA_LEECH_SENSE, src))
		var/list/found = sea_hull_any_at(T)
		if (!found || abs(found[2] - storey) > 2 || !in_territory(T))
			continue
		var/d = get_dist(src, T)
		if (d < best_d)
			best_d = d
			. = list(found[1], T, found[2])

// ---- Trench brute ----

/mob/living/simple_animal/sea/predator/great/trench_brute
	name = "trench brute"
	desc = "A huge blunt-headed hunter armoured in grey plates. It batters anything that shines or makes noise in its trench."
	icon_state = "deep_ray"
	icon_living = "deep_ray"
	icon_dead = "deep_ray_dead"
	color = "#9a7d6a"
	health = 520
	maxHealth = 520
	zone_min = SEA_ZONE_OPEN
	zone_max = SEA_ZONE_ABYSS
	swim_interval = 6
	melee_damage_lower = 22
	melee_damage_upper = 30
	sea_meat_amount = 10
	flee_below = 0.1
	territory = 16
	ram_limit = 5
	ram_breach_chance = 60
	sea_keep = TRUE

/mob/living/simple_animal/sea/predator/great/trench_brute/death(gibbed, deathmessage = "shudders and sinks out of sight.")
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea/predator/great/trench_brute/sea_ai()
	if (sea_fleeing())
		return
	if (prey && (!prey_ok(prey) || !in_territory(prey)))
		prey = null
	if (!prey)
		prey = sea_nearest_diver(5)
	if (prey)
		if (sea_reach(prey))
			if (sea_strike(prey))
				visible_message(SPAN_DANGER("\The [src] slams into [prey]!"))
		else
			sea_step_toward(prey)
		return
	if (hull_ai())
		return
	patrol()

// ---- Leech nest ----

/obj/structure/sea_leech_nest
	name = "leech nest"
	desc = "A heap of grey slime and broken shell on the bottom, full of writhing young leeches."
	icon = 'icons/farming/wild_bees.dmi'
	icon_state = "nest"
	color = "#6f7d63"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE
	var/nest_health = 300
	var/brood_max = SEA_NEST_BROOD_MAX
	var/tmp/list/brood = null
	var/tmp/spawn_next = 0

/obj/structure/sea_leech_nest/New()
	..()
	processing_objects |= src

/obj/structure/sea_leech_nest/Destroy()
	processing_objects -= src
	brood = null
	return ..()

/obj/structure/sea_leech_nest/examine(mob/user, distance)
	. = ..()
	if (nest_health < initial(nest_health) / 2)
		to_chat(user, SPAN_NOTICE("It is torn half apart."))

/// Returns TRUE when a boat or a diver is near enough to stir it.
/obj/structure/sea_leech_nest/proc/stirred()
	var/turf/here = get_turf(src)
	var/storey = storey_of(src)
	for (var/mob/living/M in range(SEA_NEST_WAKE_RANGE, here))
		if (M.stat != DEAD && !istype(M, /mob/living/simple_animal) && abs(storey_of(M) - storey) <= SEA_NEST_WAKE_STOREYS && (sea_diver(M) || sea_life_visitor_storey(M) != null))
			return TRUE
	return FALSE

/// Sends out one young leech beside it, if it has room. Returns the leech, or null.
/obj/structure/sea_leech_nest/proc/brood_out()
	for (var/mob/living/simple_animal/sea/predator/great/plate_leech/old in brood)
		if (QDELETED(old) || old.stat == DEAD)
			LAZYREMOVE(brood, old)
	if (LAZYLEN(brood) >= brood_max)
		return null
	var/turf/here = get_turf(src)
	var/storey = storey_of(src)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(here, storey) || sea_storey_piece(here, storey + 1)
	if (!W)
		return null
	var/mob/living/simple_animal/sea/predator/great/plate_leech/P = new(here)
	P.npc_loft_land_on(W)
	P.home = here
	P.territory = SEA_NEST_WAKE_RANGE + 4
	LAZYADD(brood, P)
	visible_message(SPAN_WARNING("A young leech wriggles out of \the [src]."))
	return P

/obj/structure/sea_leech_nest/process()
	if (world.time < spawn_next || !stirred())
		return
	spawn_next = world.time + SEA_NEST_SPAWN_GAP
	brood_out()

/// Takes amount off what holds it together, and breaks it up at none.
/obj/structure/sea_leech_nest/proc/tear(amount, mob/user)
	nest_health -= amount
	if (nest_health > 0)
		return
	visible_message(SPAN_NOTICE("\The [src] breaks apart in a cloud of silt."))
	qdel(src)

/obj/structure/sea_leech_nest/attackby(obj/item/W, mob/living/user)
	if (!istype(W) || !W.force)
		return ..()
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	visible_message(SPAN_WARNING("[user] tears at \the [src] with \the [W]."))
	tear(W.force, user)
	return TRUE

/obj/structure/sea_leech_nest/bullet_act(obj/item/projectile/P)
	tear(P.damage, P.firer)
	return ..()

/obj/structure/sea_leech_nest/ex_act(severity)
	tear(severity == 1 ? 300 : (severity == 2 ? 150 : 60), null)

#undef SEA_LEECH_TEAR_GAP
#undef SEA_LEECH_SHAKE_OFF
#undef SEA_LEECH_SENSE
#undef SEA_NEST_SPAWN_GAP
#undef SEA_NEST_BROOD_MAX
#undef SEA_NEST_WAKE_RANGE
#undef SEA_NEST_WAKE_STOREYS
