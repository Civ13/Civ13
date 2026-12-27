// Guns that fire with nobody holding them (docs: the Space Engineers-style
// vehicle plan, automatic guns): a spring gun on a cord, a turret worked by a
// lever board, cam board, relay panel or circuit.
//
// Gun.Fire() needs a shooter for aim, recoil and messages, so an unattended
// shot takes its own short path: the gun's parts and next-shot time still
// apply, the round is used up and the casing thrown as usual, the shot wears
// the gun, and the bullet flies from the gun's tile with no firer. It aims
// worse than a person would. A gun on a protected tile (barracks, a grace
// wall zone, or before the grace period ends) never fires, and every shot is
// logged with whoever set the gun.

#define UNATTENDED_FIRE_RANGE 7
#define UNATTENDED_EXTRA_SPREAD 10

/// Returns why an unattended gun on T may not fire, or null when it may.
/proc/unattended_fire_refusal(turf/T)
	if (!istype(T))
		return "it is not set on the ground"
	var/area/A = get_area(T)
	if (istype(A, /area/caribbean/barracks))
		return "nothing fires here"
	if (map)
		if (A && map.caribbean_blocking_area_types && map.caribbean_blocking_area_types.Find(A.type))
			return "nothing fires here"
		if (!real_life_parity_world() && processes && processes.ticker && !map.game_really_started())
			return "the battle has not started yet"
	return null

/// Returns the tile range tiles from origin in direction dir, stopping at the map edge.
/proc/unattended_fire_line_end(turf/origin, dir, range = UNATTENDED_FIRE_RANGE)
	var/turf/T = origin
	for (var/i in 1 to range)
		var/turf/next = get_step(T, dir)
		if (!next)
			break
		T = next
	return T

/// Fires one round at target with nobody holding the gun. source is what holds it (a stand, a turret); setter names who set it, for the log. Returns TRUE when a round left the barrel.
/obj/item/weapon/gun/proc/fire_unattended(atom/target, atom/source, setter = "unknown")
	var/turf/from = get_turf(source || src)
	if (!target || !from || unattended_fire_refusal(from))
		return FALSE
	if (world.time < next_fire_time || firearm_fire_block())
		return FALSE
	// A belt feed on the mount reloads a dry magazine from the stores (ammo_feed.dm).
	if (istype(src, /obj/item/weapon/gun/projectile))
		ammo_feed_reload(source, src)
	if (firearm_stoppage(null))
		return FALSE
	var/obj/item/projectile/P = consume_next_projectile()
	if (!istype(P))
		if (P)
			qdel(P)
		playsound(from, 'sound/weapons/empty.ogg', 60, TRUE)
		unattended_click_empty()
		return FALSE
	if (firearm_family)
		firearm_wear()
	else
		health -= 0.1
	P.damage = (P.damage + damage_modifier) * effective_firearm_damage_mult()
	if (istype(src, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = src
		P.KD_chance = G.KD_chance
	P.dispersion = clamp(rand(-accuracy, accuracy) + rand(-UNATTENDED_EXTRA_SPREAD, UNATTENDED_EXTRA_SPREAD), -40, 40)
	P.forceMove(from)
	P.launch_unattended(target, src, storey_of(source || src))
	if (silencer)
		playsound(from, silencer_fire_sound, 100 - silencer.reduction, TRUE, 100 - silencer.reduction)
	else
		playsound(from, fire_sound, 100, TRUE, 100)
	if (zombie_horde)
		zombie_horde_noise(from, silencer ? 6 : 20)
	outbreak_noise(from, silencer ? 9 : 60)
	unattended_after_shot()
	update_icon()
	var/datum/firemode/F = firemodes[sel_mode]
	next_fire_time = world.time + (isnull(F.fire_delay) ? fire_delay : F.fire_delay)
	log_attack("[source || src] ([from.x],[from.y],[from.z]) set by [setter] fired [src] with nobody holding it.")
	return TRUE

/// Called after an unattended shot to deal with the spent round. Does nothing here.
/obj/item/weapon/gun/proc/unattended_after_shot()
	return

/// Called when an unattended gun is fired empty. Does nothing here.
/obj/item/weapon/gun/proc/unattended_click_empty()
	return

/obj/item/weapon/gun/projectile/unattended_after_shot()
	if (chambered)
		chambered.expend()
		process_chambered()

/obj/item/weapon/gun/projectile/unattended_click_empty()
	process_chambered()

/// Launches the projectile from its own tile toward target with no firer: launcher is the gun, source_storey the storey it sits on. Returns TRUE when it was used up at once.
/obj/item/projectile/proc/launch_unattended(atom/target, obj/item/launcher, source_storey = 0)
	loft_storey = source_storey
	var/turf/curloc = get_turf(src)
	var/turf/targloc = get_turf(target)
	if (!istype(targloc) || !istype(curloc))
		qdel(src)
		return TRUE
	if (!persistence_movement_allowed(src, curloc))
		return TRUE
	firer = null
	firedfrom = launcher
	shot_from = launcher
	def_zone = "chest"
	silenced = FALSE
	var/obj/item/weapon/gun/G = launcher
	if (istype(G) && G.silencer)
		silenced = TRUE
	if (targloc == curloc)
		do_bullet_act(target, "chest")
		on_impact(target)
		qdel(src)
		return FALSE
	original = target
	if (!persistence_set_loc(curloc))
		return TRUE
	starting = curloc
	current = curloc
	yo = targloc.y - curloc.y
	xo = targloc.x - curloc.x
	projectile_list += src
	return FALSE

#undef UNATTENDED_EXTRA_SPREAD
#undef UNATTENDED_FIRE_RANGE
