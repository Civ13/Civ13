// ============================================================
// Air alarms (maps with sealed rooms)
// ------------------------------------------------------------
// A small panel on a room's wall. Used or looked at, it shows the room's
// pressure and temperature and whether it leaks. When the room's air goes bad
// it sounds once, flashes red, tells the Engineering channel once and puts the
// job on Engineering's task board (alarm_tasks.dm); it goes quiet when the room
// is sealed and its air is good again.
//
// Nothing here ticks. The room itself says when its air may have changed for
// the worse or the better (compartments.dm, airlocks.dm):
// - the wake a leaking room sets for the fire-door line (compartment_pressure_check);
// - rooms found again after a door, wall or hull changed (compartment_flush);
// - a breath taken out of it (compartment_breath);
// - anyone reading its air (air()), which is when it can go quiet.
//
// A room is only watched while alarm_ready: it held good air before. So the
// chamber of an airlock that was pumped out, and a gap in the hull that never
// held air, open to space without an alarm.
//
// An alarm watches the room it faces (dir) when it hangs on a wall tile, or
// the room it stands in, on its own storey.
// ============================================================

// A leaking room below this pressure is in danger: the fire doors' own line (airlocks.dm).
#define AIR_ALARM_LEAK_KPA 80
// A sealed room is only bad below this one, or when nobody can breathe in it.
#define AIR_ALARM_SEALED_KPA 70
// The air is good again above these, a little better than the least that can be breathed (habitat_ledger.dm).
#define AIR_ALARM_CALM_OXYGEN 16.5
#define AIR_ALARM_CALM_CO2 1.8
// The channel told, and how long an alarm that told it says nothing more there.
#define AIR_ALARM_CHANNEL "Engineering"
#define AIR_ALARM_QUIET_TIME (3 MINUTES)
#define AIR_ALARM_ROOMS_NAMED 3

/datum/compartment
	// TRUE once it or a room it was cut from held good air: it alarms when that goes bad.
	var/alarm_ready = FALSE
	// TRUE while its air is bad and its alarms were set off.
	var/alarmed = FALSE

/// Returns every air alarm, created on first use.
/proc/air_alarms()
	var/static/list/alarms = null
	if (!alarms)
		alarms = list()
	return alarms

// ---------------------------------------------------------------- the room

/// Returns TRUE when this room's air, as last settled, is a danger to the people in it.
/datum/compartment/proc/air_bad()
	return !air.breathable() || air.pressure_kpa() < (breaches ? AIR_ALARM_LEAK_KPA : AIR_ALARM_SEALED_KPA)

/// Returns TRUE when this room is sealed and its air, as last settled, is good.
/datum/compartment/proc/air_good()
	return !breaches && air.pressure_kpa() >= AIR_ALARM_SEALED_KPA && air.oxygen_kpa() >= AIR_ALARM_CALM_OXYGEN && air.co2_kpa() <= AIR_ALARM_CALM_CO2

/// Takes over from old, a room this one was cut from or joined to, whether it is watched and whether its alarms were set off.
/datum/compartment/proc/take_alarm(datum/compartment/old)
	if (old.alarmed)
		alarmed = TRUE
	if (old.alarmed || old.air.pressure_kpa() >= AIR_ALARM_SEALED_KPA)
		alarm_ready = TRUE

/// Sets this room's alarms off when its air has gone bad, or quiets them when it is good again. Call it with the air settled.
/datum/compartment/proc/alarm_check()
	if (gone || !alarm_ready)
		return
	if (air_bad())
		raise_alarm()
	else if (alarmed && air_good())
		calm_alarm()

/// Returns the air alarms that watch this room.
/datum/compartment/proc/room_alarms()
	. = list()
	for (var/obj/structure/air_alarm/A in air_alarms())
		var/turf/T = get_turf(A)
		var/turf/ahead = T ? get_step(T, A.dir) : null
		// Only one beside this room is worth working out which way it hangs.
		if ((ahead && compartment_get(ahead, A.storey_fitting) == src) || (T && compartment_get(T, A.storey_fitting) == src))
			if (A.watched_room() == src)
				. += A

/// Sets off this room's alarms that are quiet, puts the job on Engineering's task board and tells Engineering or the local crew which rooms they are in. Returns how many it set off.
/datum/compartment/proc/raise_alarm()
	alarmed = TRUE
	. = 0
	var/list/places = list()
	var/list/told = list()
	var/list/sources = list()
	var/local_crew = barren_world() || !compartments_start_aired()
	for (var/obj/structure/air_alarm/A in room_alarms())
		if (A.alert)
			continue
		A.set_alert(TRUE)
		.++
		var/place = A.place_name()
		if (place)
			places |= place
		if (world.time < A.quiet_until)
			continue
		A.quiet_until = world.time + AIR_ALARM_QUIET_TIME
		sources += A
		if (place)
			told |= place
		else if (local_crew)
			told |= "the habitat"
	for (var/i in 1 to min(places.len, AIR_ALARM_ROOMS_NAMED))
		crew_alarm_task(AIR_ALARM_CHANNEL, "air:[places[i]]", breaches ? "Find and seal the leak in [places[i]]" : "Get good air into [places[i]]", "Air alarm")
	if (!told.len)
		return
	var/where = jointext(told, ", ", 1, min(told.len, AIR_ALARM_ROOMS_NAMED) + 1)
	if (told.len > AIR_ALARM_ROOMS_NAMED)
		where += " and [told.len - AIR_ALARM_ROOMS_NAMED] more"
	var/fault = breaches ? "losing air" : air.breathable() ? "low pressure" : "not safe to breathe"
	var/notice = "Air alarm in [where]: [fault], [round(air.pressure_kpa())] kPa."
	crew_channel_notice(AIR_ALARM_CHANNEL, notice)
	if (local_crew)
		air_alarm_notify_crew(sources, notice)

/// Alerts nearby crew and crew carrying radios or pressure helmets on non-station worlds without requiring a station Engineering channel.
/proc/air_alarm_notify_crew(list/sources, notice)
	if (!length(sources) || !length(clients))
		return
	var/list/notified = list()
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || H.stat == DEAD)
			continue
		var/turf/HT = get_turf(H)
		if (!HT)
			continue
		var/heard = FALSE
		var/has_comms = istype(H.head, /obj/item/clothing/head/pressure_helmet) || (locate(/obj/item/weapon/radio) in H)
		for (var/obj/structure/air_alarm/A in sources)
			if (QDELETED(A) || A.z != HT.z)
				continue
			if (has_comms || get_dist(HT, A) <= 12)
				heard = TRUE
				break
		if (heard && !notified[H])
			notified[H] = TRUE
			to_chat(H, SPAN_DANGER(notice))

/// Quiets this room's alarms.
/datum/compartment/proc/calm_alarm()
	alarmed = FALSE
	for (var/obj/structure/air_alarm/A in room_alarms())
		A.set_alert(FALSE)
		crew_alarm_over(AIR_ALARM_CHANNEL, "air:[A.place_name()]")

// ---------------------------------------------------------------- the panel

/obj/structure/air_alarm
	name = "air alarm"
	desc = "Shows the pressure and temperature of the room, and flashes when its air goes bad."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "air_alarm"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	/// TRUE while it flashes.
	var/tmp/alert = FALSE
	/// world.time until which it tells Engineering nothing more.
	var/tmp/quiet_until = 0

/obj/structure/air_alarm/New()
	..()
	var/list/alarms = air_alarms()
	alarms += src

/obj/structure/air_alarm/Destroy()
	var/list/alarms = air_alarms()
	alarms -= src
	return ..()

// The flashing and its red light are not saved: the saved room sets its alarms off again (station_record.dm).
/obj/structure/air_alarm/persistence_runtime_var(key)
	return (key in list("icon_state", "light_range", "light_power", "light_color")) || ..()

/// Returns the turf whose air it watches: its own, or the one it faces when it hangs on a wall.
/obj/structure/air_alarm/proc/watched_turf()
	var/turf/T = get_turf(src)
	return compartment_tile_closed(T, storey_fitting) ? get_step(src, dir) : T

/// Returns the room it watches, as found so far, or null.
/obj/structure/air_alarm/proc/watched_room()
	var/turf/T = watched_turf()
	var/datum/compartment/R = T ? compartment_get(T, storey_fitting) : null
	return R?.gone ? null : R

/// Returns the name of the room it watches, or null.
/obj/structure/air_alarm/proc/place_name()
	return room_name_of(watched_turf(), storey_fitting)

/// Turns the flashing red light on (with one blast of its horn) or off.
/obj/structure/air_alarm/proc/set_alert(on)
	if (alert == on)
		return
	alert = on
	icon_state = on ? "air_alarm_alert" : "air_alarm"
	if (on)
		set_light(3, 1, "#ff4a3a")
		playsound(src, 'sound/effects/border_alarm.ogg', 60)
	else
		set_light(0)

/// Returns the lines its screen shows, for the chat.
/obj/structure/air_alarm/proc/reading()
	compartment_flush()
	var/datum/compartment/R = compartment_at(watched_turf(), storey_fitting)
	if (!R)
		return list(SPAN_WARNING("Its screen shows no air at all."))
	var/datum/habitat_ledger/A = R.air()
	var/place = place_name()
	. = list(SPAN_NOTICE("[place ? "[place]. " : ""]Pressure: [round(A.pressure_kpa())] kPa. Temperature: [round(A.temperature)] C."))
	if (R.breaches)
		. += SPAN_DANGER("The room is losing air into space.")
	if (!A.breathable())
		. += SPAN_WARNING("The air is not safe to breathe.")
	// It hung in no room while the wall or floor here was gone.
	if (alert && !R.alarmed && R.air_good())
		set_alert(FALSE)

/obj/structure/air_alarm/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	for (var/line in reading())
		to_chat(user, line)

/obj/structure/air_alarm/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	for (var/line in reading())
		to_chat(user, line)

#undef AIR_ALARM_LEAK_KPA
#undef AIR_ALARM_SEALED_KPA
#undef AIR_ALARM_CALM_OXYGEN
#undef AIR_ALARM_CALM_CO2
#undef AIR_ALARM_CHANNEL
#undef AIR_ALARM_QUIET_TIME
#undef AIR_ALARM_ROOMS_NAMED
