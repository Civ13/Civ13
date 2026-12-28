// ============================================================
// Craters that erupt (docs/loose-liquids.md)
// ------------------------------------------------------------
// The craters of Gaia and the Earth lands are pools of lasting lava on a
// mountain (/turf/floor/lava/permanent). On a persistent land with a height
// file one of them erupts now and then (Val, 2026-12-28: "Rarely, with a
// warning"): the mountain rumbles for ten minutes, then a bounded amount of
// lava comes over the lowest part of the rim and runs down the slope as loose
// lava (loose_liquid.dm). It stops within LIQUID_LAVA_RUN steps and hardens.
//
// The warning is not saved. A world that restarts during it does not erupt.
// An eruption that has begun is saved with what it has left.
//
// The old Africa and Island Nomads maps keep their own eruptions
// (natural_disasters.dm).
// ============================================================

// Chance each minute someone is playing: about once in 250 hours of play.
#define ERUPTION_ODDS 15000
// No second eruption within this long of the last, while the world runs.
#define ERUPTION_REST (72 HOURS)
#define ERUPTION_WARNING (10 MINUTES)
#define ERUPTION_LAST_CALL (2 MINUTES)
#define ERUPTION_UNITS 400
#define ERUPTION_POUR 7
#define ERUPTION_PACE 8
// Turns of the process a vent tries for before it falls quiet.
#define ERUPTION_TURNS 2400
// How far a crater's edge is followed.
#define ERUPTION_POOL_MAX 200

// When a crater last erupted or began to rumble; null before the first.
var/global/eruption_last = null

/// Returns the lasting lava turfs of this land's craters.
/proc/crater_turfs()
	. = list()
	for (var/turf/floor/lava/permanent/T in lava_turfs)
		if (T.type == /turf/floor/lava/permanent)
			. += T

/// Returns the pool of lasting lava that T is part of.
/proc/crater_pool(turf/T)
	var/list/pool = list(T)
	for (var/i = 1, i <= pool.len && i <= ERUPTION_POOL_MAX, i++)
		for (var/turf/floor/lava/permanent/N in orange(1, pool[i]))
			pool |= N
	return pool

/// Returns the lowest open ground on the rim of pool, where its lava would come over, or null.
/proc/crater_vent(list/pool)
	var/lowest = null
	var/list/best = list()
	for (var/turf/T in pool)
		for (var/turf/N in orange(1, T))
			if (liquid_source_at(N) || !liquid_open(N))
				continue
			var/height = terrain_height_at(N)
			if (isnull(lowest) || height < lowest)
				lowest = height
				best = list()
			if (height == lowest)
				best |= N
	return best.len ? pick(best) : null

/// Returns TRUE when craters on this land erupt by themselves.
/proc/craters_erupt()
	return map && map.persistence && map.terrain_height_file

/// Once a minute: rolls for an eruption while someone is playing.
/proc/crater_minute()
	if (!craters_erupt() || !length(player_list))
		return
	if (!isnull(eruption_last) && world.time - eruption_last < ERUPTION_REST)
		return
	if (rand(1, ERUPTION_ODDS) == 1)
		crater_rumble()

/// Starts the warning for an eruption at T's crater, or at any crater when null. Returns TRUE when a crater rumbles.
/proc/crater_rumble(turf/T = null)
	if (!T)
		var/list/craters = crater_turfs()
		if (!craters.len)
			return FALSE
		T = pick(craters)
	if (!crater_vent(crater_pool(T)))
		return FALSE
	eruption_last = world.time
	crater_tell(T, "The ground trembles. Smoke rises from the volcano %WHERE%: it may erupt soon.")
	log_game("The crater at [T.x],[T.y],[T.z] rumbles and will erupt in ten minutes.")
	message_admins("The crater at [T.x],[T.y],[T.z] rumbles and will erupt in ten minutes.")
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(crater_last_call), T), ERUPTION_WARNING - ERUPTION_LAST_CALL)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(crater_erupt), T), ERUPTION_WARNING)
	return TRUE

/// Tells the land that the crater at T is about to erupt.
/proc/crater_last_call(turf/T)
	crater_tell(T, "The rumbling from the volcano %WHERE% grows louder. Get off its slopes.")

/// Has the crater at T pour lava over its rim. Returns the vent, or null when nothing can come over.
/proc/crater_erupt(turf/T)
	if (!istype(T, /turf/floor/lava))
		return null
	var/turf/rim = crater_vent(crater_pool(T))
	if (!rim)
		return null
	eruption_last = world.time
	crater_tell(T, "The volcano %WHERE% erupts, and lava runs down its slope.")
	log_game("The crater at [T.x],[T.y],[T.z] erupts over [rim.x],[rim.y].")
	return new /obj/structure/crater_vent(rim)

/// Sends message to everyone on T's level, with the direction of the crater in place of %WHERE%.
/proc/crater_tell(turf/T, message)
	for (var/mob/M in player_list)
		var/turf/here = get_turf(M)
		if (!here || here.z != T.z)
			continue
		var/where = get_dist(here, T) <= 7 ? "beside you" : "to the [dir2text(get_dir(here, T))]"
		to_chat(M, SPAN_DANGER(replacetext(message, "%WHERE%", where)))
		M.playsound_local(here, 'sound/effects/thunder_far.ogg', 40, FALSE)

// The place on the rim where the lava comes over. Nobody sees it.
/obj/structure/crater_vent
	name = "vent"
	icon = null
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = 101
	mouse_opacity = 0
	not_movable = TRUE
	not_disassemblable = TRUE
	var/units = ERUPTION_UNITS
	var/turns = ERUPTION_TURNS

/obj/structure/crater_vent/New()
	..()
	liquid_wake(src)

/obj/structure/crater_vent/after_load()
	..()
	liquid_wake(src)

/obj/structure/crater_vent/Destroy()
	liquid_rest(src)
	return ..()

/obj/structure/crater_vent/ex_act(severity)
	return

/obj/structure/crater_vent/liquid_turn(turn)
	turns--
	if (units <= 0 || turns <= 0 || !isturf(loc))
		qdel(src)
		return
	if (turn % ERUPTION_PACE)
		return
	if (liquid_open(loc))
		units -= liquid_give(loc, 0, LIQUID_LAVA, min(units, ERUPTION_POUR))

// ---------------------------------------------------------------- staff

/// Has the nearest crater rumble and erupt, or erupt at once.
/client/proc/start_crater_eruption()
	set category = "Special"
	set name = "Erupt Volcano"
	set desc = "Have the nearest crater on this land erupt."
	if (!check_rights(R_ADMIN))
		return
	var/turf/here = get_turf(mob)
	var/turf/nearest = null
	for (var/turf/T in crater_turfs())
		if (here && T.z == here.z && (!nearest || get_dist(here, T) < get_dist(here, nearest)))
			nearest = T
	if (!nearest)
		to_chat(src, SPAN_WARNING("There is no crater on this level."))
		return
	var/choice = player_alert(src, "The nearest crater is at [nearest.x],[nearest.y]. Lava running down its slope burns what players built there.", "Erupt Volcano", list("Warn, then erupt", "Erupt now", "Cancel"))
	if (choice == "Cancel" || !choice)
		return
	var/done = choice == "Erupt now" ? !!crater_erupt(nearest) : crater_rumble(nearest)
	if (!done)
		to_chat(src, SPAN_WARNING("Nothing can come over the rim of that crater."))
		return
	log_admin("[key_name(src)] used Erupt Volcano ([choice]) at [nearest.x],[nearest.y],[nearest.z].")
	message_admins("[key_name_admin(src)] used Erupt Volcano ([choice]) at [nearest.x],[nearest.y],[nearest.z].")

#undef ERUPTION_ODDS
#undef ERUPTION_REST
#undef ERUPTION_WARNING
#undef ERUPTION_LAST_CALL
#undef ERUPTION_UNITS
#undef ERUPTION_POUR
#undef ERUPTION_PACE
#undef ERUPTION_TURNS
#undef ERUPTION_POOL_MAX
