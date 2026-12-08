// ============================================================
// Dolphins and sharks at the surface (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 4. Surface sea life is an on-demand population
// (ecology/on_demand_spawning.dm): it exists only around players out on the
// open sea, aboard a ship under way or swimming, and is removed once nobody
// is near. Nothing here is saved.
//
// - Dolphins come to a ship under way and ride alongside her. Seeing them
//   lifts the mood of those aboard, at most once in SEA_DOLPHIN_MOOD_GAP.
//   Hurt, they flee.
// - Sharks circle. A swimmer in the open sea within SEA_SHARK_SENSE draws
//   one in, and it bites when it reaches them; a bleeding swimmer is sensed
//   twice as far. Nobody on a deck is ever bitten.
// Seabirds are already shown over fish as signs (fishing_grounds.dm).
// ============================================================

#define SEA_SURFACE_SWIM 6
#define SEA_DOLPHIN_RANGE 8
#define SEA_DOLPHIN_MOOD 3
#define SEA_DOLPHIN_MOOD_GAP 18000
#define SEA_SHARK_SENSE 6
#define SEA_SHARK_BITE 15
#define SEA_SHARK_BITE_GAP (5 SECONDS)
#define SEA_SURFACE_FLEE (4 SECONDS)

/mob/living/simple_animal/sea_surface
	name = "sea animal"
	icon = 'icons/mob/sea_surface.dmi'
	faction = "sea"
	behaviour = "sea"
	wander = FALSE
	starves = FALSE
	minbodytemp = 0
	maxbodytemp = 400
	speak_chance = 0
	has_fat = FALSE
	stop_automated_movement_when_pulled = FALSE
	should_save = FALSE
	var/sea_meat = /obj/item/weapon/reagent_containers/food/snacks/rawfish
	var/sea_meat_amount = 2
	var/tmp/swim_dir = 0
	var/tmp/flee_until = 0
	var/tmp/turf/flee_from = null

/mob/living/simple_animal/sea_surface/New()
	..()
	swim_dir = pick(alldirs)

/mob/living/simple_animal/sea_surface/can_cross_deep_water()
	return TRUE

/mob/living/simple_animal/sea_surface/death(gibbed, deathmessage = "goes still.")
	flee_from = null
	return ..(gibbed, deathmessage)

/mob/living/simple_animal/sea_surface/harvest_products(turf/site, skin)
	if (!sea_meat)
		return
	var/portions = harvest_skill_amount(sea_meat_amount, harvest_bonus)
	for (var/i = 1, i <= portions, i++)
		harvest_food(sea_meat, site)

/mob/living/simple_animal/sea_surface/do_behaviour(t_behaviour = null)
	if (stat != CONSCIOUS)
		return FALSE
	if (t_behaviour == "scared" || t_behaviour == "defends")
		surface_alarm(lastattacker)
	return FALSE

/mob/living/simple_animal/sea_surface/handle_ai()
	if (stat != CONSCIOUS || client || !isturf(loc) || buckled || !canmove)
		return
	if (flee_from && world.time < flee_until)
		surface_step_near(flee_from == loc ? pick(alldirs) : get_dir(flee_from, src))
		return
	flee_from = null
	surface_ai()

/// Makes the animal flee from source for a while.
/mob/living/simple_animal/sea_surface/proc/surface_alarm(atom/source)
	if (!source)
		return
	flee_from = get_turf(source)
	flee_until = world.time + SEA_SURFACE_FLEE

/// Runs one tick of the animal's behaviour. Wanders by default.
/mob/living/simple_animal/sea_surface/proc/surface_ai()
	surface_wander()

// ---- Movement: open sea only, never under a hull ----

/// Returns TRUE when the animal may swim into turf T.
/mob/living/simple_animal/sea_surface/proc/surface_can_enter(turf/T)
	return T && !T.density && is_open_sea(T) && !T.iscovered() && !craft_at(T)

/// Tries to swim one step in direction d. Returns TRUE when it moved.
/mob/living/simple_animal/sea_surface/proc/surface_step(d)
	if (!d)
		return FALSE
	var/turf/T = get_step(src, d)
	if (!surface_can_enter(T))
		return FALSE
	set_dir(d)
	if (ai_step(T, SEA_SURFACE_SWIM))
		swim_dir = d
		return TRUE
	return FALSE

/// Tries to swim in direction d, or a nearby direction. Returns TRUE when it moved.
/mob/living/simple_animal/sea_surface/proc/surface_step_near(d)
	if (surface_step(d))
		return TRUE
	for (var/s in shuffle(list(turn(d, 45), turn(d, -45))))
		if (surface_step(s))
			return TRUE
	for (var/s in shuffle(list(turn(d, 90), turn(d, -90))))
		if (surface_step(s))
			return TRUE
	return FALSE

/// Swims in a random direction. Returns TRUE when it moved.
/mob/living/simple_animal/sea_surface/proc/surface_wander()
	if (!swim_dir || prob(20))
		swim_dir = pick(alldirs)
	if (surface_step(swim_dir))
		return TRUE
	swim_dir = pick(alldirs)
	return surface_step_near(swim_dir)

// ---- Dolphin ----

/mob/living/simple_animal/sea_surface/dolphin
	name = "dolphin"
	desc = "A grey dolphin, quick and curious, riding the swell."
	icon_state = "dolphin"
	icon_living = "dolphin"
	icon_dead = "dolphin_dead"
	maxHealth = 60
	health = 60
	sea_meat_amount = 3

// The nearest ship under way in reach, as one of her hull turfs, or null.
/// Returns the ledger of a moving ship within range of the dolphin, or null.
/mob/living/simple_animal/sea_surface/dolphin/proc/ship_near()
	for (var/datum/hull_ledger/L in hull_ledgers)
		var/datum/craft/C = L.craft
		if (!C || !C.body || !C.body.placed() || !L.under_way())
			continue
		var/turf/O = C.body.origin()
		if (O && O.z == z && get_dist(O, src) <= SEA_DOLPHIN_RANGE + 6)
			return L
	return null

/mob/living/simple_animal/sea_surface/dolphin/surface_ai()
	var/datum/hull_ledger/L = ship_near()
	if (!L)
		return surface_wander()
	var/turf/O = L.craft.body.origin()
	// Ride alongside: close in to a couple of tiles off her, then keep pace.
	if (get_dist(src, O) > 3)
		surface_step_near(get_dir(src, O))
	else
		surface_wander()
	for (var/mob/living/human/H in L.craft.body.aboard())
		if (H.client && get_dist(H, src) <= 7)
			if (H.mood_leisure("dolphins alongside", SEA_DOLPHIN_MOOD, SEA_DOLPHIN_MOOD_GAP))
				to_chat(H, SPAN_NOTICE("Dolphins are riding alongside!"))

// ---- Shark ----

/mob/living/simple_animal/sea_surface/shark
	name = "shark"
	desc = "A dark fin cutting the water. Stay out of the sea."
	icon_state = "shark"
	icon_living = "shark"
	icon_dead = "shark_dead"
	maxHealth = 90
	health = 90
	attack_sound = 'sound/weapons/bite.ogg'
	sea_meat_amount = 3
	var/tmp/bite_next = 0

// TRUE for a living person in the open sea, not on a deck or in a boat.
/// Returns TRUE when M is a living human swimming in open sea.
/proc/sea_swimmer(mob/living/M)
	if (!ishuman(M) || M.stat == DEAD || M.buckled)
		return FALSE
	var/turf/T = M.loc
	return istype(T) && is_open_sea(T) && !T.iscovered() && !craft_at(T)

/// Returns the closest swimmer the shark can sense, or null.
/mob/living/simple_animal/sea_surface/shark/proc/prey()
	var/best = INFINITY
	. = null
	for (var/mob/living/human/H in range(SEA_SHARK_SENSE * 2, src))
		if (!sea_swimmer(H))
			continue
		var/d = get_dist(src, H)
		var/sense = H.is_bleeding_out() ? SEA_SHARK_SENSE * 2 : SEA_SHARK_SENSE
		if (d <= sense && d < best)
			best = d
			. = H

/mob/living/simple_animal/sea_surface/shark/surface_ai()
	var/mob/living/human/H = prey()
	if (!H)
		return surface_wander()
	if (!within_reach(src, H))
		surface_step_near(get_dir(src, H))
		return
	if (world.time < bite_next)
		return
	bite_next = world.time + SEA_SHARK_BITE_GAP
	shark_bite(H)

/// Makes the shark bite swimmer H if adjacent. Returns TRUE when it bit.
/mob/living/simple_animal/sea_surface/shark/proc/shark_bite(mob/living/human/H)
	if (!sea_swimmer(H) || !Adjacent(H))
		return FALSE
	set_dir(get_dir(src, H))
	visible_message(SPAN_DANGER("\The [src] bites [H]!"))
	playsound(loc, attack_sound, 40, TRUE)
	var/obj/item/organ/external/affecting = H.get_organ(ran_zone(pick("l_leg", "r_leg", "l_arm", "r_arm", "chest")))
	H.apply_damage(SEA_SHARK_BITE, BRUTE, affecting, H.run_armor_check(affecting, HIT_PIERCE), sharp = 1)
	return TRUE

// ---- The on-demand population ----

/datum/on_demand_population/sea_surface
	name = "surface sea life"
	mob_root = /mob/living/simple_animal/sea_surface
	local_range = 20
	local_share = 4
	ring_min = 10
	ring_max = 16
	keep_range = 30
	budget = 6
	var/list/table = null

/datum/on_demand_population/sea_surface/ready()
	return map != null

// Aboard a ship under way, or swimming in the open sea.
/datum/on_demand_population/sea_surface/visitor_at(mob/living/M)
	var/turf/T = get_turf(M)
	if (!T)
		return null
	if (ishuman(M) && sea_swimmer(M))
		return T
	var/datum/craft/C = craft_at(T)
	if (C && C.ledger && C.ledger.under_way() && !C.ledger.dived)
		return T
	return null

/datum/on_demand_population/sea_surface/kinds()
	if (!table)
		var/datum/on_demand_kind/D = new
		D.name = "dolphin"
		D.path = /mob/living/simple_animal/sea_surface/dolphin
		D.herd_min = 2
		D.herd_max = 4
		D.max_target = 16
		var/datum/on_demand_kind/S = new
		S.name = "shark"
		S.path = /mob/living/simple_animal/sea_surface/shark
		S.herd_min = 1
		S.herd_max = 1
		S.max_target = 4
		table = list(D, S)
	return table

/datum/on_demand_population/sea_surface/cap()
	return 24

/datum/on_demand_population/sea_surface/site_ok(turf/T, datum/on_demand_kind/K)
	return T && !T.density && is_open_sea(T) && !T.iscovered() && !craft_at(T)

#undef SEA_SURFACE_SWIM
#undef SEA_DOLPHIN_RANGE
#undef SEA_DOLPHIN_MOOD
#undef SEA_DOLPHIN_MOOD_GAP
#undef SEA_SHARK_SENSE
#undef SEA_SHARK_BITE
#undef SEA_SHARK_BITE_GAP
#undef SEA_SURFACE_FLEE
