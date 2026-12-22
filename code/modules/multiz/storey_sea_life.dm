// Sea life down the water storeys (docs/rock-storeys.md, "Ocean depths").
//
// Animals of the open sea live in the water storeys under deep salt water
// (storey_sea_columns.dm). Each swims on a piece of water of its storey
// (sea_storey_piece, storey_sea_diving.dm), as a diver does, and keeps to the
// storeys of the depth zones its kind lives in (sea_zone_for_storey): the
// shelf near the surface, the open water, the deep and the abyss below. They
// never swim into a dived hull, rock or a gallery, and never leave the water.
//
// They share one small AI:
// - Senses: divers out in the water on their storey, lamps (a lit helmet or
//   hand lamp, a submarine's floodlights, a submersible's lamps) and noise (a
//   sonar ping or a ram, sea_noise()) a few storeys up or down.
// - Each kind picks a step from what it senses: shoals scatter and regroup,
//   the kelp turtle grazes and flees when hurt, the reef eel waits against the
//   rock and lunges at divers who swim close, the drift jelly drifts and stings
//   whatever it touches. Predators are in storey_sea_predators.dm.
//
// They exist only while someone is down in the sea to meet them: a diver in
// the water, or the crew of a dived submarine or submersible. Like cave
// animals (storey_cave_fauna.dm) they are an on-demand population: each
// ecology cycle places a few out of sight around each such visitor and
// removes those nobody is near, so an empty sea costs nothing. They are never
// saved, and they give off no light, since light would show on the surface.

// Seconds a frightened animal keeps fleeing.
#define SEA_FLEE_TIME (4 SECONDS)
// How long a noise is heard, how many are remembered and how many storeys up or down it carries.
#define SEA_NOISE_LIFE (6 SECONDS)
#define SEA_NOISES_MAX 32
#define SEA_NOISE_HEARD_STOREYS 3
// Percent of idle steps that go up or down a storey instead of across.
#define SEA_VERTICAL_CHANCE 15

// ---- Noise ----

// Recent noises in the water: list(x, y, z, storey, range, world.time). Made by the first noise.
var/global/list/sea_noises

/// Records a loud noise at T on storey: animals within range, a few storeys up or down, hear it for a few seconds.
/proc/sea_noise(turf/T, range, storey)
	T = get_turf(T)
	if (!T || range <= 0 || !isnum(storey))
		return
	var/list/keep = list()
	for (var/list/N in sea_noises)
		if (world.time - N[6] < SEA_NOISE_LIFE)
			keep[++keep.len] = N
	keep[++keep.len] = list(T.x, T.y, T.z, storey, range, world.time)
	while (keep.len > SEA_NOISES_MAX)
		keep.Cut(1, 2)
	sea_noises = keep

/// Returns the nearest recent noise that reaches T on storey as list(turf, storey), or null.
/proc/sea_noise_heard(turf/T, storey)
	if (!T || !length(sea_noises))
		return null
	var/best = 0
	. = null
	for (var/list/N in sea_noises)
		if (N[3] != T.z || world.time - N[6] >= SEA_NOISE_LIFE || abs(N[4] - storey) > SEA_NOISE_HEARD_STOREYS)
			continue
		var/dist = max(abs(N[1] - T.x), abs(N[2] - T.y))
		if (dist > N[5])
			continue
		if (!. || dist < best)
			best = dist
			. = list(locate(N[1], N[2], N[3]), N[4])

// ---- Shared senses ----

/// Returns TRUE when M is a person out in the water of the storeys, not aboard anything.
/proc/sea_diver(mob/living/M)
	if (!istype(M) || M.stat == DEAD || istype(M, /mob/living/simple_animal/sea))
		return FALSE
	return !!sea_storey_under(M)

/// Returns TRUE when M carries or wears a lit lamp.
/proc/sea_lamp_lit(mob/living/M)
	if (M.light_range > 0)
		return TRUE
	for (var/obj/item/I in M.contents)
		if (I.light_range > 0)
			return TRUE
	return FALSE

/// Returns the personal submersible out in the water on storey of T, or null.
/proc/sea_submersible_at(turf/T, storey)
	for (var/obj/structure/submersible/P in T) // any storey: the storey is checked below
		if (P.submerged() && P.storey_fitting == storey)
			return P
	return null

/// Returns TRUE when storey of T is open water an animal may swim in: no hull, submersible, floor or rock face holds it.
/proc/sea_life_open(turf/T, storey)
	if (!T || T.density || !sea_storey_is_water(T, storey) || !sea_column_salt(T))
		return FALSE // sea animals keep to salt water, never a lake or river
	var/obj/structure/loft/here = loft_at(T, storey)
	if (here && !istype(here, /obj/structure/loft/sea_water))
		return FALSE
	if (rock_face_at(T, storey) || sea_dived_holds_storey(T, storey) || sea_submersible_at(T, storey))
		return FALSE
	return TRUE

/// Returns TRUE when storey of T is water with rock or the bottom beside it: somewhere for an eel to hide.
/proc/sea_crevice(turf/T, storey)
	if (!sea_life_open(T, storey))
		return FALSE
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N && !sea_storey_is_water(N, storey))
			return TRUE
	return FALSE

// ---- The animal ----

/mob/living/simple_animal/sea
	name = "sea animal"
	icon = 'icons/mob/sea_life.dmi'
	faction = "sea"
	behaviour = "sea"
	wander = FALSE
	starves = FALSE
	minbodytemp = 0
	maxbodytemp = 400
	speak_chance = 0
	has_fat = FALSE
	response_help = "strokes"
	response_disarm = "pushes aside"
	response_harm = "hits"
	stop_automated_movement_when_pulled = FALSE
	// Spawned on demand around visitors and removed after: never saved.
	should_save = FALSE
	// Set for an animal a round put there on purpose (a job's quarry, a nest's brood): it stays when nobody is near.
	var/sea_keep = FALSE
	// Depth zones it lives in (SEA_ZONE_*).
	var/zone_min = SEA_ZONE_SHELF
	var/zone_max = SEA_ZONE_ABYSS
	// Deciseconds its sprite takes to glide one tile, and AI ticks between steps when idle.
	var/swim_interval = 8
	var/idle_every = 1
	// What butchering gives, and how many.
	var/sea_meat = /obj/item/weapon/reagent_containers/food/snacks/rawfish
	var/sea_meat_amount = 1
	// Dead art when it lives in another icon file (the shoals).
	var/dead_icon = null
	var/tmp/swim_dir = 0
	var/tmp/idle_ticks = 0
	var/tmp/flee_until = 0
	var/tmp/turf/flee_from = null
	var/tmp/flee_storey = 0

/mob/living/simple_animal/sea/New()
	..()
	swim_dir = pick(alldirs)

/mob/living/simple_animal/sea/can_walk_seabed()
	return TRUE

/mob/living/simple_animal/sea/can_cross_deep_water()
	return TRUE

// It stays in the water where it died instead of sinking out of the world.
/mob/living/simple_animal/sea/floats_when_dead()
	return TRUE

/mob/living/simple_animal/sea/death(gibbed, deathmessage = "goes still.")
	flee_from = null
	if (dead_icon)
		icon = dead_icon
	return ..(gibbed, deathmessage)

// Butchering: its own catch instead of land meat, bones and hide.
/mob/living/simple_animal/sea/harvest_products(turf/site, skin)
	if (!sea_meat)
		return
	var/portions = harvest_skill_amount(sea_meat_amount, harvest_bonus)
	for (var/i = 1, i <= portions, i++)
		harvest_food(sea_meat, site)

// The land AI's reactions (attacked, scared) become a flight from whoever did it.
/mob/living/simple_animal/sea/do_behaviour(t_behaviour = null)
	if (stat != CONSCIOUS)
		return FALSE
	if (t_behaviour == "scared" || t_behaviour == "defends")
		sea_alarm(lastattacker)
	return FALSE

/mob/living/simple_animal/sea/handle_ai()
	if (stat != CONSCIOUS || client || !isturf(loc) || buckled || !canmove || !sea_storey_under(src))
		return
	if (!sea_in_waters() && sea_head_home())
		return
	sea_ai()

/// Returns the storey this animal swims on.
/mob/living/simple_animal/sea/proc/sea_level()
	return storey_of(src)

/// Returns TRUE when its storey lies in its depth zones.
/mob/living/simple_animal/sea/proc/sea_in_waters()
	var/zone = sea_zone_for_storey(sea_level())
	return zone >= zone_min && zone <= zone_max

/// Swims a storey toward its own depth zones, or across in search of a way there. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_head_home()
	var/zone = sea_zone_for_storey(sea_level())
	if (sea_vertical_step(zone < zone_min ? -1 : 1))
		return TRUE
	return sea_wander()

/// Takes amount of brute damage from attacker and reacts as to any harm.
/mob/living/simple_animal/sea/proc/sea_hurt_by(atom/attacker, amount)
	var/before = health
	adjustBruteLoss(amount)
	sea_harmed(attacker, before)

/// After an attack: reacts to attacker when it took harm (health fell from before) and is still awake.
/mob/living/simple_animal/sea/proc/sea_harmed(atom/attacker, before)
	if (health >= before || stat != CONSCIOUS)
		return
	if (attacker)
		lastattacker = attacker
	sea_alarm(attacker)

// Hands, weapons and shots that hurt it set off its reaction (sea_alarm); the land AI's behaviour does not cover "sea".
/mob/living/simple_animal/sea/attack_hand(mob/living/human/M as mob)
	var/before = health
	. = ..()
	sea_harmed(M, before)

/mob/living/simple_animal/sea/hit_with_weapon(obj/item/O, mob/living/user, effective_force, hit_zone)
	var/before = health
	. = ..()
	sea_harmed(user, before)

/mob/living/simple_animal/sea/bullet_act(obj/item/projectile/proj)
	var/before = health
	. = ..()
	sea_harmed(proj ? proj.firer : null, before)

/// Hurt or frightened: what it does about it. Most kinds flee.
/mob/living/simple_animal/sea/proc/sea_alarm(atom/source)
	sea_start_flee(source)

/// Starts fleeing from source for a few seconds.
/mob/living/simple_animal/sea/proc/sea_start_flee(atom/source, storey = null)
	if (!source)
		return
	flee_from = get_turf(source)
	flee_storey = isnum(storey) ? storey : (ismovable(source) ? storey_of(source) : sea_level())
	flee_until = world.time + SEA_FLEE_TIME

/// One AI tick. Kinds override this; the base just flees or wanders.
/mob/living/simple_animal/sea/proc/sea_ai()
	if (sea_fleeing())
		return
	sea_idle_step()

/// Takes a fleeing step while frightened. Returns TRUE while fleeing.
/mob/living/simple_animal/sea/proc/sea_fleeing()
	if (!flee_from || world.time >= flee_until)
		flee_from = null
		return FALSE
	sea_step_away(flee_from, flee_storey)
	return TRUE

/// Takes a wandering step every idle_every ticks.
/mob/living/simple_animal/sea/proc/sea_idle_step()
	if (++idle_ticks < idle_every)
		return
	idle_ticks = 0
	sea_wander()

// ---- Movement ----

/// Returns TRUE when it may swim into storey of T: open water of its zones, or nearer them when it is out of them.
/mob/living/simple_animal/sea/proc/sea_can_enter(turf/T, storey)
	if (!sea_life_open(T, storey))
		return FALSE
	var/zone = sea_zone_for_storey(storey)
	if (zone >= zone_min && zone <= zone_max)
		return TRUE
	// Out of its waters (spawned or chased there): never farther out.
	var/here = sea_zone_for_storey(sea_level())
	if (here >= zone_min && here <= zone_max)
		return FALSE
	var/target = here < zone_min ? zone_min : zone_max
	return abs(zone - target) <= abs(here - target)

/// Puts it on piece W of the water, gliding there when W is on another tile.
/mob/living/simple_animal/sea/proc/sea_move_onto(obj/structure/loft/sea_water/W)
	var/obj/structure/loft/sea_water/was_on = sea_storey_under(src)
	var/turf/dest = get_turf(W)
	loft_floor = W
	npc_loft_moved_at = world.time
	invisibility = W.hide_level
	if (dest != loc)
		npc_loft_glide(dest, swim_interval)
	if (was_on && was_on != W)
		sea_storey_piece_linger(was_on)

/// Swims one tile in direction d on its storey. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_step(d)
	var/turf/here = loc
	if (!d || !isturf(here))
		return FALSE
	var/storey = sea_level()
	var/turf/T = get_step(here, d)
	if (!sea_can_enter(T, storey))
		return FALSE
	if ((d in cornerdirs) && (!sea_can_enter(get_step(here, d & (NORTH|SOUTH)), storey) || !sea_can_enter(get_step(here, d & (EAST|WEST)), storey)))
		return FALSE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, storey)
	if (!W)
		return FALSE
	set_dir(d)
	sea_move_onto(W)
	swim_dir = d
	return TRUE

/// Swims one storey up (1) or down (-1) on its tile. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_vertical_step(up)
	var/storey = sea_level() + (up > 0 ? 1 : -1)
	if (storey >= 0 || !sea_can_enter(loc, storey))
		return FALSE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(loc, storey)
	if (!W)
		return FALSE
	sea_move_onto(W)
	return TRUE

// A push or a land AI step goes across the water, never onto the surface.
/mob/living/simple_animal/sea/npc_loft_step(direct)
	if (!sea_storey_under(src))
		return ..()
	return sea_step(direct)

/// Swims in d, or the nearest direction either side of it. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_step_near(d)
	if (sea_step(d))
		return TRUE
	for (var/s in shuffle(list(turn(d, 45), turn(d, -45))))
		if (sea_step(s))
			return TRUE
	for (var/s in shuffle(list(turn(d, 90), turn(d, -90))))
		if (sea_step(s))
			return TRUE
	return FALSE

/// Swims toward A (on storey, or A's own storey): up or down when it is above or below, otherwise across, or aside when the way up or down is shut. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_step_toward(atom/A, storey = null)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	if (!isnum(storey))
		storey = ismovable(A) ? storey_of(A) : sea_level()
	var/here = sea_level()
	if (storey != here && (T == loc || prob(50)) && sea_vertical_step(storey > here ? 1 : -1))
		return TRUE
	// Right over or under it with the way up or down shut: off to one side to come at it from there.
	if (T == loc)
		return storey != here && sea_step_near(pick(alldirs))
	return sea_step_near(get_dir(src, T))

/// Swims away from A (on storey): across, or up or down away from it when it is right here. Returns TRUE when it moved.
/mob/living/simple_animal/sea/proc/sea_step_away(atom/A, storey = null)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	var/here = sea_level()
	if (!isnum(storey))
		storey = here
	if (T == loc)
		if (storey != here && sea_vertical_step(storey > here ? -1 : 1))
			return TRUE
		return sea_step_near(pick(alldirs))
	return sea_step_near(get_dir(T, src))

/// Keeps on in its heading most of the time, turning now and then, and now and then rising or sinking a storey.
/mob/living/simple_animal/sea/proc/sea_wander()
	if (prob(SEA_VERTICAL_CHANCE) && sea_vertical_step(pick(1, -1)))
		return TRUE
	if (!swim_dir || prob(20))
		swim_dir = pick(alldirs)
	if (sea_step(swim_dir))
		return TRUE
	swim_dir = pick(alldirs)
	return sea_step_near(swim_dir)

// ---- Senses ----

/// Returns TRUE when L is beside it on its storey, close enough to bite.
/mob/living/simple_animal/sea/proc/sea_reach(mob/living/L)
	return L && !QDELETED(L) && L.z == z && get_dist(src, L) <= 1 && storey_of(L) == sea_level()

/// Returns the nearest diver on its storey within range, or null.
/mob/living/simple_animal/sea/proc/sea_nearest_diver(range)
	var/best = range + 1
	var/storey = sea_level()
	. = null
	for (var/mob/living/M in range(range, src))
		if (!sea_diver(M) || storey_of(M) != storey)
			continue
		var/d = get_dist(src, M)
		if (d < best)
			best = d
			. = M

/// Returns what frightens a timid animal as list(turf, storey): a diver close by on its storey (farther with a lamp, a storey off too), a lit boat, or a fresh noise. Null when nothing does.
/mob/living/simple_animal/sea/proc/sea_scare(diver_range = 2, lamp_range = 4)
	var/storey = sea_level()
	for (var/mob/living/M in range(lamp_range, src))
		if (!sea_diver(M))
			continue
		var/s = storey_of(M)
		if (s == storey && get_dist(src, M) <= diver_range || abs(s - storey) <= 1 && sea_lamp_lit(M))
			return list(get_turf(M), s)
	for (var/obj/structure/submersible/P in range(lamp_range, src))
		if (P.submerged() && P.lamps_lit() && abs(P.storey_fitting - storey) <= 1)
			return list(get_turf(P), P.storey_fitting)
	for (var/obj/structure/vehicleparts/frame/F in range(lamp_range, src))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = F.axis
		if (istype(B) && B.storey_dived() && B.floodlights_lit() && abs(B.dive_storey - storey) <= 1)
			return list(get_turf(F), B.dive_storey)
	return sea_noise_heard(get_turf(src), storey)

/// Bites L on its storey: armour helps, and a diver's sealed suit is torn a little. Returns TRUE when it bit.
/mob/living/simple_animal/sea/proc/sea_bite(mob/living/L, damage, verb = "bites")
	if (!sea_reach(L))
		return FALSE
	set_dir(get_dir(src, L))
	visible_message(SPAN_DANGER("\The [src] [verb] [L]!"))
	playsound(loc, attack_sound, 40, TRUE)
	if (ishuman(L))
		var/mob/living/human/H = L
		var/obj/item/organ/external/affecting = H.get_organ(ran_zone(pick("l_leg", "r_leg", "l_arm", "r_arm", "chest")))
		H.apply_damage(damage, BRUTE, affecting, H.run_armor_check(affecting, HIT_PIERCE), sharp = 1)
		sea_tear_suit(H, damage / 2)
	else
		L.adjustBruteLoss(damage)
	return TRUE

/// Wears down H's sealed suit by amount, telling them how it holds.
/proc/sea_tear_suit(mob/living/human/H, amount)
	var/obj/item/clothing/suit/pressure_suit/S = H.wear_suit
	if (!istype(S) || amount <= 0)
		return
	if (S.wear_down(amount))
		to_chat(H, SPAN_DANGER("Your suit tears open! Water floods in!"))
	else
		to_chat(H, SPAN_WARNING("Your suit is scored. Integrity [round(S.integrity)]%."))

// ---- Shoals ----

/mob/living/simple_animal/sea/shoal
	name = "silverfin shoal"
	desc = "A tight shoal of small silver fish that turn together in the water."
	icon = 'icons/mob/fish.dmi'
	icon_state = "fish2"
	icon_living = "fish2"
	icon_dead = "shoal_dead"
	dead_icon = 'icons/mob/sea_life.dmi'
	density = FALSE
	mob_size = MOB_TINY
	health = 8
	maxHealth = 8
	zone_min = SEA_ZONE_SHELF
	zone_max = SEA_ZONE_OPEN
	swim_interval = 6
	sea_meat_amount = 2

/mob/living/simple_animal/sea/shoal/darters
	name = "reef darters"
	desc = "A quick school of dark little fish that keep close to the rocks."
	icon_state = "fish1"
	icon_living = "fish1"
	zone_max = SEA_ZONE_SHELF
	swim_interval = 4

/mob/living/simple_animal/sea/shoal/sea_ai()
	var/list/scare = sea_scare()
	if (scare)
		sea_start_flee(scare[1], scare[2])
	if (sea_fleeing())
		return
	// Keep with the rest of the shoal: back towards the nearest one when apart.
	var/storey = sea_level()
	var/mob/living/simple_animal/sea/shoal/mate = null
	var/best = 7
	for (var/mob/living/simple_animal/sea/shoal/S in range(6, src))
		if (S == src || S.stat != CONSCIOUS || S.type != type || abs(storey_of(S) - storey) > 1)
			continue
		var/d = get_dist(src, S) + abs(storey_of(S) - storey)
		if (d < best)
			best = d
			mate = S
	if (mate && best > 2)
		sea_step_toward(mate)
		return
	if (mate && prob(50))
		swim_dir = mate.swim_dir || swim_dir
	sea_wander()

// ---- Kelp turtle ----

/mob/living/simple_animal/sea/kelp_turtle
	name = "kelp turtle"
	desc = "A slow green sea turtle that grazes along the shelf. It only hurries when it is hurt."
	icon_state = "kelp_turtle"
	icon_living = "kelp_turtle"
	icon_dead = "kelp_turtle_dead"
	mob_size = MOB_MEDIUM
	health = 60
	maxHealth = 60
	zone_min = SEA_ZONE_SHELF
	zone_max = SEA_ZONE_SHELF
	swim_interval = 12
	idle_every = 3
	sea_meat = /obj/item/weapon/reagent_containers/food/snacks/meat
	sea_meat_amount = 4

/mob/living/simple_animal/sea/kelp_turtle/sea_ai()
	var/list/noise = sea_noise_heard(get_turf(src), sea_level())
	if (noise)
		sea_start_flee(noise[1], noise[2])
	if (flee_from)
		// Hurrying away: a step every tick, at a swimmer's pace.
		swim_interval = 7
		if (sea_fleeing())
			return
	swim_interval = initial(swim_interval)
	sea_idle_step()

// ---- Reef eel ----

/mob/living/simple_animal/sea/reef_eel
	name = "reef eel"
	desc = "A long speckled eel that waits against the rock and snaps at whatever swims too close."
	icon_state = "reef_eel_hidden"
	icon_living = "reef_eel"
	icon_dead = "reef_eel_dead"
	density = FALSE
	mob_size = MOB_SMALL
	health = 35
	maxHealth = 35
	zone_min = SEA_ZONE_SHELF
	zone_max = SEA_ZONE_OPEN
	swim_interval = 4
	melee_damage_lower = 6
	melee_damage_upper = 10
	sea_meat_amount = 2
	// Its crevice: the water against the rock it lives in, on its storey.
	var/tmp/turf/den = null
	var/tmp/mob/living/prey = null
	var/tmp/rest_until = 0

#define EEL_LUNGE_RANGE 2
#define EEL_STRAY_LIMIT 4
#define EEL_REST_TIME (8 SECONDS)

/mob/living/simple_animal/sea/reef_eel/death(gibbed, deathmessage)
	SET_WEAK(prey, null)
	return ..(gibbed, deathmessage)

/// Shows it tucked into the rock.
/mob/living/simple_animal/sea/reef_eel/proc/hide()
	if (icon_state != "reef_eel_hidden")
		icon_state = "reef_eel_hidden"

/// Shows it out in the water.
/mob/living/simple_animal/sea/reef_eel/proc/unhide()
	if (icon_state != icon_living)
		icon_state = icon_living

/mob/living/simple_animal/sea/reef_eel/sea_alarm(atom/source)
	// Cornered: bite back once, then bolt for the crevice.
	var/mob/living/L = source
	if (istype(L) && sea_reach(L) && health > maxHealth * 0.4)
		sea_bite(L, rand(melee_damage_lower, melee_damage_upper))
	SET_WEAK(prey, null)
	rest_until = world.time + EEL_REST_TIME

/mob/living/simple_animal/sea/reef_eel/sea_ai()
	var/turf/here = get_turf(src)
	var/storey = sea_level()
	if (!den)
		den = sea_crevice(here, storey) ? here : null
		if (!den)
			for (var/turf/T in orange(3, here))
				if (sea_crevice(T, storey))
					den = T
					break
		if (!den)
			den = here
	if (prey && (!sea_diver(prey) || storey_of(prey) != storey || get_dist(prey, den) > EEL_STRAY_LIMIT))
		SET_WEAK(prey, null)
	if (!prey && world.time >= rest_until)
		var/mob/living/M = null
		var/best = EEL_LUNGE_RANGE + 1
		for (var/mob/living/D in range(EEL_LUNGE_RANGE, den))
			if (sea_diver(D) && storey_of(D) == storey && get_dist(den, D) < best)
				best = get_dist(den, D)
				M = D
		SET_WEAK(prey, M)
	if (prey)
		unhide()
		if (sea_reach(prey))
			sea_bite(prey, rand(melee_damage_lower, melee_damage_upper))
			SET_WEAK(prey, null)
			rest_until = world.time + EEL_REST_TIME
			return
		if (get_dist(src, den) < EEL_STRAY_LIMIT)
			sea_step_toward(prey)
		else
			SET_WEAK(prey, null)
		return
	// Back to the crevice and out of sight.
	if (here != den)
		unhide()
		if (!sea_step_toward(den, storey) && get_dist(src, den) > EEL_STRAY_LIMIT)
			den = null
		return
	hide()

#undef EEL_LUNGE_RANGE
#undef EEL_STRAY_LIMIT
#undef EEL_REST_TIME

// ---- Drift jelly ----

/mob/living/simple_animal/sea/drift_jelly
	name = "drift jelly"
	desc = "A pale jellyfish that glows softly as it drifts, trailing threads that sting."
	icon_state = "drift_jelly"
	icon_living = "drift_jelly"
	icon_dead = "drift_jelly_dead"
	density = FALSE
	mob_size = MOB_TINY
	health = 12
	maxHealth = 12
	zone_min = SEA_ZONE_OPEN
	zone_max = SEA_ZONE_DEEP
	swim_interval = 20
	idle_every = 3
	sea_meat = null
	melee_damage_lower = 3
	melee_damage_upper = 5

/mob/living/simple_animal/sea/drift_jelly/death(gibbed, deathmessage = "dims and folds up.")
	return ..(gibbed, deathmessage)

// Drifting cannot flee.
/mob/living/simple_animal/sea/drift_jelly/sea_alarm(atom/source)
	return

/mob/living/simple_animal/sea/drift_jelly/sea_ai()
	var/storey = sea_level()
	for (var/mob/living/M in range(1, src))
		if (sea_diver(M) && storey_of(M) == storey && (M.loc == loc || prob(40)))
			sting(M)
	sea_idle_step()

/mob/living/simple_animal/sea/drift_jelly/Crossed(atom/movable/AM)
	..()
	if (stat == CONSCIOUS && isliving(AM) && sea_diver(AM) && storey_of(AM) == sea_level())
		sting(AM)

/// Stings M; a hard dive suit is too thick for the threads. Returns TRUE when it stung.
/mob/living/simple_animal/sea/drift_jelly/proc/sting(mob/living/M)
	if (ishuman(M))
		var/mob/living/human/H = M
		if (istype(H.wear_suit, /obj/item/clothing/suit/pressure_suit/diving/hard))
			return FALSE
		H.apply_damage(rand(melee_damage_lower, melee_damage_upper), BURN, H.get_organ(ran_zone("chest")), H.run_armor_check(null, "bio"))
		to_chat(H, SPAN_DANGER("Threads of \the [src] sting you!"))
		return TRUE
	M.adjustBurnLoss(rand(melee_damage_lower, melee_damage_upper))
	return TRUE

// ---- Spawning ----

#define SEA_LIFE_SHARE 8        // sea animals kept around each visitor
#define SEA_LIFE_LOCAL 16       // tiles within which they count toward that share
#define SEA_LIFE_KEEP 28        // farther than this from every visitor, they go
#define SEA_LIFE_STOREYS 4      // and farther than this many storeys up or down
#define SEA_LIFE_NEAREST 6      // new animals appear at least this far from the visitor (out of sight in the water)...
#define SEA_LIFE_FARTHEST 14    // ...and no farther
#define SEA_LIFE_SPREAD 2       // storeys up or down from the visitor's a new animal may appear on
#define SEA_LIFE_CAP 120        // most sea animals alive at once on the map
#define SEA_LIFE_SITE_TRIES 40  // random tiles tried for one site

/// A kind of sea animal: an on-demand kind kept to its depth zones.
/datum/on_demand_kind/sea
	var/zone_min
	var/zone_max
	var/needs_crevice = FALSE
	// Percent chance it is tried around a visitor in a cycle: rare kinds turn up only now and then.
	var/rarity = 100

/datum/on_demand_kind/sea/New(_name, _path, _zmin, _zmax, _max, _hmin = 1, _hmax = 1, _crevice = FALSE, _rarity = 100)
	..()
	name = _name
	path = _path
	zone_min = _zmin
	zone_max = _zmax
	max_target = _max
	herd_min = _hmin
	herd_max = _hmax
	needs_crevice = _crevice
	rarity = _rarity

/// Returns the kinds of sea animal, with the most of each alive at once.
/proc/sea_life_species()
	return list(
		new /datum/on_demand_kind/sea("silverfin shoal", /mob/living/simple_animal/sea/shoal, SEA_ZONE_SHELF, SEA_ZONE_OPEN, 30, 2, 3),
		new /datum/on_demand_kind/sea("reef darters", /mob/living/simple_animal/sea/shoal/darters, SEA_ZONE_SHELF, SEA_ZONE_SHELF, 15, 2, 3),
		new /datum/on_demand_kind/sea("kelp turtle", /mob/living/simple_animal/sea/kelp_turtle, SEA_ZONE_SHELF, SEA_ZONE_SHELF, 10, 1, 2),
		new /datum/on_demand_kind/sea("reef eel", /mob/living/simple_animal/sea/reef_eel, SEA_ZONE_SHELF, SEA_ZONE_OPEN, 12, 1, 1, TRUE),
		new /datum/on_demand_kind/sea("drift jelly", /mob/living/simple_animal/sea/drift_jelly, SEA_ZONE_OPEN, SEA_ZONE_DEEP, 25, 1, 3),
		// Predators (storey_sea_predators.dm).
		new /datum/on_demand_kind/sea("grey hunter shark", /mob/living/simple_animal/sea/predator/hunter_shark, SEA_ZONE_OPEN, SEA_ZONE_DEEP, 12, 2, 3, FALSE, 40),
		new /datum/on_demand_kind/sea("bone crab", /mob/living/simple_animal/sea/predator/bone_crab, SEA_ZONE_DEEP, SEA_ZONE_ABYSS, 12, 1, 2),
		new /datum/on_demand_kind/sea("deep ray", /mob/living/simple_animal/sea/predator/great/deep_ray, SEA_ZONE_DEEP, SEA_ZONE_ABYSS, 3, 1, 1, FALSE, 15),
		new /datum/on_demand_kind/sea("abyssal hunter", /mob/living/simple_animal/sea/predator/great/abyssal_hunter, SEA_ZONE_ABYSS, SEA_ZONE_ABYSS, 2, 1, 1, FALSE, 10),
	)

/datum/on_demand_population/sea_life
	name = "sea animals"
	mob_root = /mob/living/simple_animal/sea
	keep_range = SEA_LIFE_KEEP
	local_range = SEA_LIFE_LOCAL
	local_share = SEA_LIFE_SHARE
	budget = 10
	// The most alive at once; tests lower it.
	var/cap_limit = SEA_LIFE_CAP
	var/list/sea_kinds = null

/datum/on_demand_population/sea_life/ready()
	return sea_storey_diving_on()

/datum/on_demand_population/sea_life/cap()
	return cap_limit

/datum/on_demand_population/sea_life/kinds()
	if (!sea_kinds)
		sea_kinds = sea_life_species()
	return sea_kinds

/// Returns the storey M is down at in the sea: swimming in the water, or aboard a dived submarine or submersible. Null when M is not down in the sea.
/proc/sea_life_visitor_storey(mob/living/M)
	var/obj/structure/loft/sea_water/W = sea_storey_under(M)
	if (W)
		return W.storey
	var/obj/structure/submersible/P = M.loc
	if (istype(P) && P.submerged())
		return P.storey_fitting
	if (sea_dived_hidden(M))
		var/obj/structure/vehicleparts/axis/ship/submarine/B = M.aloft_in
		if (istype(B))
			return B.dive_storey
		var/datum/craft/K = M.aloft_in
		if (istype(K) && K.ledger)
			return K.ledger.dive_storey
	return null

/// Returns the players down in the sea as list(turf, storey) each.
/datum/on_demand_population/sea_life/proc/sea_visitors()
	. = list()
	for (var/client/C in clients)
		var/mob/living/M = C.mob
		if (!istype(M) || M.stat == DEAD || istype(M, /mob/living/simple_animal))
			continue
		var/storey = sea_life_visitor_storey(M)
		var/turf/T = get_turf(M)
		if (isnum(storey) && T)
			. += list(list(T, storey))

/// Returns TRUE when a visitor is near T and a few storeys from storey at most, so an animal there stays.
/datum/on_demand_population/sea_life/proc/sea_watched(turf/T, storey, list/visitors)
	if (!T)
		return FALSE
	for (var/list/visit in visitors)
		var/turf/V = visit[1]
		if (V.z == T.z && get_dist(V, T) <= keep_range && abs(visit[2] - storey) <= SEA_LIFE_STOREYS)
			return TRUE
	return FALSE

/// Returns a piece of open water on storey a little way from V for kind K, with nobody in it, or null.
/datum/on_demand_population/sea_life/proc/sea_site(turf/V, storey, datum/on_demand_kind/sea/K)
	for (var/n = 1 to SEA_LIFE_SITE_TRIES)
		var/turf/T = locate(V.x + rand(-SEA_LIFE_FARTHEST, SEA_LIFE_FARTHEST), V.y + rand(-SEA_LIFE_FARTHEST, SEA_LIFE_FARTHEST), V.z)
		if (!T || get_dist(T, V) < SEA_LIFE_NEAREST || !sea_life_open(T, storey))
			continue
		if (K.needs_crevice && !sea_crevice(T, storey))
			continue
		var/taken = FALSE
		for (var/mob/living/L in T) // any storey: the storey is checked below
			if (storey_of(L) == storey)
				taken = TRUE
				break
		if (taken)
			continue
		var/obj/structure/loft/sea_water/W = sea_storey_piece(T, storey)
		if (W)
			return W
	return null

/// Returns a storey near visitor storey vs that lies in kind K's zones, or 0 when none does.
/proc/sea_life_storey_for(datum/on_demand_kind/sea/K, vs)
	var/list/fits = list()
	for (var/s in (vs - SEA_LIFE_SPREAD) to min(-1, vs + SEA_LIFE_SPREAD))
		var/zone = sea_zone_for_storey(s)
		if (zone >= K.zone_min && zone <= K.zone_max)
			fits += s
	return length(fits) ? pick(fits) : 0

/// Makes an animal of kind K swimming on piece W. Returns it.
/datum/on_demand_population/sea_life/proc/make_on(datum/on_demand_kind/K, obj/structure/loft/sea_water/W)
	var/mob/living/simple_animal/sea/A = new K.path(get_turf(W))
	A.should_save = FALSE
	A.npc_loft_land_on(W)
	return A

// Its own cycle: storey by storey, like cave animals.
/datum/on_demand_population/sea_life/cycle(list/visitors = null)
	if (!ready())
		last_report = "no water storeys on this map"
		return 0
	if (isnull(visitors))
		visitors = sea_visitors()
	var/list/alive = list()
	var/list/counts = list()
	var/list/gone = list()
	for (var/mob/living/simple_animal/sea/A in mob_list)
		if (QDELETED(A) || A.client || A.pulledby)
			continue
		var/obj/structure/loft/sea_water/W = sea_storey_under(A)
		if (!A.sea_keep && (!W || !sea_watched(get_turf(A), W.storey, visitors)))
			gone += A
			continue
		if (A.stat == DEAD)
			continue
		alive += A
		counts["[A.type]"] += 1
	// Taken away after the walk: a mob leaves mob_list as it goes.
	var/removed = gone.len
	for (var/mob/living/simple_animal/sea/A in gone)
		qdel(A)
	var/total = alive.len
	var/limit = cap()
	var/left = budget
	var/placed = 0
	for (var/list/visit in shuffle(visitors.Copy()))
		var/turf/V = visit[1]
		var/vs = visit[2]
		var/near = 0
		for (var/mob/living/simple_animal/sea/A in alive)
			if (A.z == V.z && get_dist(A, V) <= local_range && abs(storey_of(A) - vs) <= SEA_LIFE_STOREYS)
				near++
		for (var/datum/on_demand_kind/sea/K in kinds())
			if (K.rarity < 100 && !prob(K.rarity))
				continue
			var/herd = min(rand(K.herd_min, K.herd_max), local_share - near, K.max_target - counts["[K.path]"], limit - total, left)
			if (herd <= 0)
				continue
			var/storey = sea_life_storey_for(K, vs)
			if (!storey)
				continue
			var/obj/structure/loft/sea_water/W = sea_site(V, storey, K)
			if (!W)
				continue
			for (var/n = 1 to herd)
				alive += make_on(K, W)
				counts["[K.path]"] += 1
				near++
				total++
				placed++
				left--
	last_report = "[total]/[limit] [name] around [visitors.len] visitor\s down in the sea, +[placed] -[removed]"
	return placed

/// Runs one sea life cycle; visitors defaults to the players down in the sea (tests pass list(turf, storey) pairs). Returns the animals placed.
/proc/sea_life_cycle(list/visitors = null)
	var/datum/on_demand_population/P = on_demand_population(/datum/on_demand_population/sea_life)
	return P ? P.cycle(visitors) : 0

#undef SEA_FLEE_TIME
#undef SEA_NOISE_LIFE
#undef SEA_NOISES_MAX
#undef SEA_NOISE_HEARD_STOREYS
#undef SEA_VERTICAL_CHANCE
#undef SEA_LIFE_SHARE
#undef SEA_LIFE_LOCAL
#undef SEA_LIFE_KEEP
#undef SEA_LIFE_STOREYS
#undef SEA_LIFE_NEAREST
#undef SEA_LIFE_FARTHEST
#undef SEA_LIFE_SPREAD
#undef SEA_LIFE_CAP
#undef SEA_LIFE_SITE_TRIES
