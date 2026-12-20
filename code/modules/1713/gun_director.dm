// Radar gun director (1940s, the Space Engineers-style vehicle plan, automatic
// guns): a plotting cabinet that takes aircraft tracks from a powered radar
// station (radar_station.dm) and lays the guns around it on them.
//
// Built with Powered Flight, like the radar. Set it up within
// GUN_DIRECTOR_RADAR_RANGE tiles of a radar station and switch it on. While
// the radar runs, every GUN_DIRECTOR_TICK it picks the nearest aircraft in the
// air whose ground point lies within GUN_DIRECTOR_REACH tiles and fires every
// gun rest (spring_gun.dm) and turret gun within GUN_DIRECTOR_GUN_RANGE tiles
// at its shadow, the tile under it (aircraft_damage.dm decides whether a
// round crossing the shadow hits). Flak guns are the ones that reach.
//
// Friend or foe follows the era: it holds fire on an aircraft whose
// transponder (aircraft_transponder.dm) is set to the director's own IFF
// code. Everything else in the air is a target. Shots go through
// fire_unattended() (unattended_fire.dm), so protected ground never fires and
// every shot is logged with whoever switched the director on.
//
// Only `on`, the code and the setter are saved; the tick restarts after a load.

#define GUN_DIRECTOR_RADAR_RANGE 10
#define GUN_DIRECTOR_REACH 20
#define GUN_DIRECTOR_GUN_RANGE 7
#define GUN_DIRECTOR_TICK 20
#define IFF_CODE_MAX 999

/obj/structure/gun_director
	name = "gun director"
	desc = "A plotting cabinet with a range clock and synchro cables to the guns around it. Set it within ten tiles of a radar station and switch it on: it lays every gun rest and turret gun near it on the nearest aircraft the radar sees and fires them. Set its IFF code to the code set in your own aircraft's transponders and it holds fire on them."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer-retro"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	flammable = FALSE
	var/on = FALSE
	var/iff_code = 0 // 0: none set
	var/setter = null // ckey of whoever switched it on, for the shot log
	var/tmp/director_timer = null

/obj/structure/gun_director/persistence_runtime_var(key)
	return key == "director_timer" || ..()


/obj/structure/gun_director/after_load()
	..()
	if (on)
		director_wake()

/obj/structure/gun_director/Destroy()
	on = FALSE
	if (director_timer)
		deltimer(director_timer)
		director_timer = null
	return ..()

/obj/structure/gun_director/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, "It is switched [on ? "on" : "off"]. Its IFF code is [iff_code ? iff_code : "not set"].")
	if (on && !director_radar())
		to_chat(user, SPAN_WARNING("No running radar station is within [GUN_DIRECTOR_RADAR_RANGE] tiles."))

/obj/structure/gun_director/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user))
		return ..()
	var/list/options = list()
	options += list(picker_option(on ? "Switch off" : "Switch on", on ? "Stop laying and firing the guns." : "Lay and fire the guns near it on aircraft the radar sees.", src, null, FALSE, "power"))
	options += list(picker_option("Set the IFF code", "Hold fire on aircraft whose transponder carries this code (1 to [IFF_CODE_MAX], 0 for none).", src, null, FALSE, "iff"))
	var/choice = pick_option(user, "The director is [on ? "on" : "off"]; IFF code [iff_code ? iff_code : "not set"].", name, options)
	if (!choice || QDELETED(src) || !Adjacent(user))
		return
	switch (choice)
		if ("power")
			if (on)
				switch_off()
				user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."))
			else
				switch_on(user.ckey)
				user.visible_message(SPAN_NOTICE("[user] switches \the [src] on."))
		if ("iff")
			var/code = player_input(user, "IFF code (1 to [IFF_CODE_MAX], 0 for none):", name, iff_code, "num", null, TRUE)
			if (isnull(code) || QDELETED(src) || !Adjacent(user))
				return
			iff_code = clamp(round(code), 0, IFF_CODE_MAX)
			to_chat(user, SPAN_NOTICE("You set \the [src]'s IFF code to [iff_code ? iff_code : "none"]."))

/// Switches the director on for setter_key. Returns TRUE when it was off.
/obj/structure/gun_director/proc/switch_on(setter_key)
	if (on)
		return FALSE
	on = TRUE
	setter = setter_key
	director_wake()
	return TRUE

/// Switches the director off.
/obj/structure/gun_director/proc/switch_off()
	on = FALSE
	if (director_timer)
		deltimer(director_timer)
		director_timer = null

/obj/structure/gun_director/proc/director_wake()
	if (director_timer || !on || QDELETED(src))
		return
	director_timer = addtimer(CALLBACK(src, PROC_REF(director_tick)), GUN_DIRECTOR_TICK, TIMER_STOPPABLE)

/obj/structure/gun_director/proc/director_tick()
	director_timer = null
	if (QDELETED(src) || !on)
		return
	director_fire()
	director_wake()

/// Returns the running radar station within range, or null.
/obj/structure/gun_director/proc/director_radar()
	for (var/obj/structure/radar_station/R in range(GUN_DIRECTOR_RADAR_RANGE, src))
		if (R.on)
			return R
	return null

/// Returns TRUE when aircraft A answers with the director's IFF code.
/obj/structure/gun_director/proc/is_friend(obj/structure/vehicleparts/axis/aircraft/A)
	if (!iff_code)
		return FALSE
	var/obj/item/aircraft_transponder/T = A.transponder()
	return T && T.iff_code == iff_code

/// Returns the tile under the nearest aircraft the radar sees within reach that is not a friend, or null.
/obj/structure/gun_director/proc/director_target()
	var/obj/structure/radar_station/R = director_radar()
	var/turf/here = get_turf(src)
	if (!R || !here)
		return null
	var/list/contacts = R.radar_contacts()
	var/turf/best = null
	var/best_distance = GUN_DIRECTOR_REACH + 1
	for (var/obj/structure/vehicleparts/axis/aircraft/A in contacts)
		if (is_friend(A))
			continue
		var/turf/T = get_turf(A)
		var/turf/ground = T ? R.radar_ground_under(T, here.z) : null
		if (!ground)
			continue
		var/d = get_dist(here, ground)
		if (d < best_distance)
			best = ground
			best_distance = d
	return best

/// Returns the gun rests and turrets with a gun within range of the director.
/obj/structure/gun_director/proc/director_guns()
	. = list()
	for (var/obj/structure/spring_gun/S in range(GUN_DIRECTOR_GUN_RANGE, src))
		if (S.held_gun)
			. += S
	for (var/obj/structure/turret/T in range(GUN_DIRECTOR_GUN_RANGE, src))
		if (T.weapons.len >= T.selected_weapon && istype(T.weapons[T.selected_weapon], /obj/item/weapon/gun/projectile))
			. += T

/// Lays and fires the guns on the current target. Returns the number of guns that fired.
/obj/structure/gun_director/proc/director_fire()
	. = 0
	var/turf/aim = director_target()
	if (!aim)
		return
	for (var/obj/structure/G in director_guns())
		var/turf/from = get_turf(G)
		if (!from || from == aim || get_dist(from, aim) > GUN_DIRECTOR_REACH)
			continue
		if (istype(G, /obj/structure/spring_gun))
			var/obj/structure/spring_gun/S = G
			S.dir = get_dir(from, aim)
			S.update_icon()
			if (S.held_gun.fire_unattended(aim, S, setter || "nobody"))
				.++
		else if (istype(G, /obj/structure/turret))
			var/obj/structure/turret/T = G
			if (T.broken)
				continue
			T.azimuth = round(sea_bearing_angle(from, aim))
			T.distance = clamp(get_dist(from, aim), 1, T.max_aim_distance())
			T.update_dir()
			var/obj/item/weapon/gun/projectile/P = T.weapons[T.selected_weapon]
			P.dir = T.dir
			if (P.fire_unattended(aim, T, setter || "nobody"))
				.++

// ---- the transponder's code ------------------------------------------------------------

/obj/item/aircraft_transponder
	var/iff_code = 0 // 0: none set

/obj/item/aircraft_transponder/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, "Its IFF code is [iff_code ? iff_code : "not set"].")

/obj/item/aircraft_transponder/attack_self(mob/living/user)
	var/code = player_input(user, "IFF code (1 to [IFF_CODE_MAX], 0 for none). A gun director set to the same code holds fire on the aircraft carrying it.", name, iff_code, "num", null, TRUE)
	if (isnull(code) || QDELETED(src) || loc != user)
		return
	iff_code = clamp(round(code), 0, IFF_CODE_MAX)
	to_chat(user, SPAN_NOTICE("You set \the [src]'s IFF code to [iff_code ? iff_code : "none"]."))

#undef GUN_DIRECTOR_RADAR_RANGE
#undef GUN_DIRECTOR_REACH
#undef GUN_DIRECTOR_GUN_RANGE
#undef GUN_DIRECTOR_TICK
#undef IFF_CODE_MAX
