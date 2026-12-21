// Station traffic control (Station Crew wave 6; step 3 of the flown station
// shuttle, station_shuttle.dm).
//
// The station shuttle carries a transponder: a traffic console anywhere on the
// station shows where she is, what her autopilot is doing and when she is due,
// with the cargo freighter's call as an inbound strip (station_cargo.dm).
// From the console the bridge can hold her outside the station, clear her in
// again, or wave her off on her approach so she turns back to her holding
// point. A hold runs out by itself after TRAFFIC_HOLD_LIMIT, so newcomers
// riding in are never left out there for good. The escape shuttle is Central
// Command's and is never held.
//
// An approach beacon at the dock guides her autopilot in. With no lit beacon
// near her dock she still comes in, slowly, by eye (STATION_SHUTTLE_BY_EYE).
//
// Cost: nothing runs. The console builds its picture only when someone reads
// it; a hold is one timer. Only the hold and the beacon's switch are saved.

#define TRAFFIC_HOLD_LIMIT (5 MINUTES)
#define TRAFFIC_BEACON_RANGE 12 // tiles from her dock a beacon guides her in from
#define TRAFFIC_LOG_LINES 8

/datum/station_traffic
	var/held_by = null // the name of whoever holds the station shuttle outside, or null
	var/tmp/held_at = 0
	var/tmp/hold_timer = null
	var/list/log = list() // the last few lines of what traffic control did

/datum/station_traffic/persistence_runtime_var(key)
	return (key in list("held_at", "hold_timer")) || ..(key)

/// Returns the station's traffic control, made on first use.
/proc/station_traffic()
	var/static/datum/station_traffic/traffic
	if (!traffic)
		traffic = new
	return traffic

/// Returns TRUE while traffic control holds the station shuttle outside.
/proc/station_traffic_holds()
	var/datum/station_traffic/T = station_traffic()
	return !!T.held_by

/datum/station_traffic/proc/note(text)
	log += "[worldtime2text()] [text]"
	if (log.len > TRAFFIC_LOG_LINES)
		log.Cut(1, log.len - TRAFFIC_LOG_LINES + 1)

/// Holds the station shuttle outside the station. One on her approach is waved off back to her holding point.
/// Returns why it cannot, or null.
/datum/station_traffic/proc/hold(who)
	var/datum/station_shift/S = station_shift()
	if (!S)
		return "There is no shuttle service to hold."
	if (held_by)
		return "The station shuttle is already held, by [held_by]."
	if (S.shuttle != "idle")
		return "The escape shuttle has the dock. Central Command's shuttles are never held."
	if (S.ferry == "docked")
		return "The station shuttle is docked. Hold her once she has left."
	held_by = who
	held_at = world.time
	hold_timer = addtimer(CALLBACK(src, PROC_REF(release), "the hold ran out"), TRAFFIC_HOLD_LIMIT, TIMER_STOPPABLE)
	note("[who] held the station shuttle outside.")
	log_game("Station traffic: [who] held the station shuttle.")
	if (S.ferry == "coming")
		wave_off(S)
	else
		S.tell_cabin("Traffic control holds the shuttle outside the station.")
	return null

/// Turns the station shuttle back from her approach to her holding point.
/datum/station_traffic/proc/wave_off(datum/station_shift/S)
	var/datum/station_shuttle/F = station_shuttle()
	S.ferry = "away"
	S.tell_cabin("Traffic control waves the shuttle off. She turns back to wait outside the station.")
	if (!F)
		return
	// Her trip home is dropped, not ended: she has not docked.
	F.on_arrival = null
	F.fly_out(null)

/// Clears the station shuttle in again. Returns why it cannot, or null.
/datum/station_traffic/proc/clear(who)
	if (!held_by)
		return "The station shuttle is not held."
	note("[who] cleared the station shuttle to dock.")
	release(null, who)
	return null

/// Ends the hold. A shuttle already due comes in now; one not due yet keeps her time.
/datum/station_traffic/proc/release(reason, who = null)
	if (!held_by)
		return
	held_by = null
	held_at = 0
	if (hold_timer)
		deltimer(hold_timer)
		hold_timer = null
	if (reason)
		note("The hold ended: [reason].")
	log_game("Station traffic: hold ended ([reason || "cleared by [who]"]).")
	var/datum/station_shift/S = station_shift()
	if (!S)
		return
	S.tell_cabin("Traffic control clears the shuttle to dock.")
	var/datum/station_shuttle/F = station_shuttle()
	if (S.ferry == "away" && !S.ferry_timer && (!F || F.at_holding()))
		S.ferry_docks()

/// Returns the seconds left on the hold, or 0.
/datum/station_traffic/proc/hold_seconds()
	return held_by ? max(0, round((held_at + TRAFFIC_HOLD_LIMIT - world.time) / 10)) : 0

/// Returns what the transponder tells traffic control, in plain words.
/datum/station_traffic/proc/shuttle_status(datum/station_shift/S)
	var/datum/station_shuttle/F = station_shuttle()
	if (!S || !F || F.broken)
		return "No transponder reply from the station shuttle."
	if (S.shuttle == "called" || S.shuttle == "docked")
		return "The station shuttle is cleared off for the escape shuttle."
	if (held_by)
		return "The station shuttle is held outside by [held_by], for [max(1, -round(-hold_seconds() / 60))] more minute\s at most."
	switch (S.ferry)
		if ("docked")
			return "The station shuttle is docked, leaving in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."
		if ("coming")
			return F.by_eye() ? "The station shuttle is on her approach, slowly, with no approach beacon." : "The station shuttle is on her approach."
		if ("away")
			if (!F.at_holding())
				return "The station shuttle is leaving for her holding point."
			if (!S.ferry_timer)
				return "The station shuttle is waiting at her holding point."
			return "The station shuttle is at her holding point, due in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."
	return "The station shuttle is held at Central Command."

/// Returns the cargo freighter's strip, or null when none is called.
/datum/station_traffic/proc/freighter_status()
	var/datum/station_cargo/C = station_cargo()
	if (!C || !C.freighter_timer)
		return null
	return "The cargo freighter is inbound, due in [max(1, -round(-(C.freighter_due - world.time) / 600))] minute\s."

// ---------------------------------------------------------------- approach beacons

/// Every approach beacon in the world.
/proc/station_approach_beacons()
	var/static/list/beacons = null
	if (!beacons)
		beacons = list()
	return beacons

/// Returns TRUE when a lit approach beacon stands near the dock of shuttle F.
/proc/station_approach_lit(datum/station_shuttle/F)
	if (!F || !F.marker)
		return FALSE
	var/turf/dock = locate(F.marker.dock_x, F.marker.dock_y, F.marker.z)
	if (!dock)
		return FALSE
	for (var/obj/structure/approach_beacon/B in station_approach_beacons())
		if (B.on && !QDELETED(B) && B.z == dock.z && get_dist(B, dock) <= TRAFFIC_BEACON_RANGE)
			return TRUE
	return FALSE

/obj/structure/approach_beacon
	name = "approach beacon"
	desc = "A docking light and radio beacon. The station shuttle's autopilot flies in on it; with it dark she comes in slowly by eye."
	icon = 'icons/obj/structures/ils.dmi'
	icon_state = "localizer"
	anchored = TRUE
	density = TRUE
	var/on = TRUE

/obj/structure/approach_beacon/New()
	..()
	var/list/beacons = station_approach_beacons()
	beacons |= src
	update_icon()

/obj/structure/approach_beacon/Destroy()
	var/list/beacons = station_approach_beacons()
	beacons -= src
	return ..()

/obj/structure/approach_beacon/update_icon()
	icon_state = on ? "localizer" : "localizer_off"

/obj/structure/approach_beacon/examine(mob/user, distance)
	..()
	to_chat(user, SPAN_NOTICE("It is [on ? "lit" : "dark"]."))

/obj/structure/approach_beacon/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	on = !on
	update_icon()
	user.visible_message(SPAN_NOTICE("[user] switches \the [src] [on ? "on" : "off"]."))
	log_game("Station traffic: [key_name(user)] switched an approach beacon [on ? "on" : "off"] at [x],[y].")

// ---------------------------------------------------------------- the console

/obj/structure/traffic_console
	name = "traffic control console"
	desc = "Shows where the station shuttle is from her transponder, and inbound cargo freighters. The bridge can hold the shuttle outside the station, wave her off her approach, or clear her in again."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE

/obj/structure/traffic_console/New()
	..()
	overlays += image('icons/obj/computers.dmi', "radar_screen")

/// Returns everything the console shows, one line each.
/obj/structure/traffic_console/proc/traffic_lines()
	var/datum/station_traffic/T = station_traffic()
	var/datum/station_shift/S = station_shift()
	. = list(T.shuttle_status(S))
	var/datum/station_shuttle/F = station_shuttle()
	if (F && !F.broken)
		. += station_approach_lit(F) ? "The dock's approach beacon is lit." : "The dock's approach beacon is dark."
	var/freighter = T.freighter_status()
	if (freighter)
		. += freighter

/obj/structure/traffic_console/examine(mob/user, distance)
	..()
	for (var/line in traffic_lines())
		to_chat(user, SPAN_NOTICE(line))

/obj/structure/traffic_console/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	var/datum/station_traffic/T = station_traffic()
	for (var/line in traffic_lines())
		to_chat(user, SPAN_NOTICE(line))
	if (!access_allows(user, list("bridge", "command_head")))
		to_chat(user, SPAN_WARNING("Only the bridge can give orders here."))
		return
	var/list/choices = list(T.held_by ? "Clear the shuttle to dock" : "Hold the shuttle outside", "Read the traffic log")
	var/pick = player_input(user, "What do you want to do?", name, null, "anything", choices, TRUE)
	if (!pick || !within_reach(user, src) || !access_allows(user, list("bridge", "command_head")))
		return
	var/why = null
	switch (pick)
		if ("Hold the shuttle outside")
			why = T.hold(user.real_name)
		if ("Clear the shuttle to dock")
			why = T.clear(user.real_name)
		if ("Read the traffic log")
			why = T.log.len ? jointext(T.log, "<br>") : "Nothing yet."
	if (why)
		to_chat(user, pick == "Read the traffic log" ? SPAN_NOTICE(why) : SPAN_WARNING(why))

#undef TRAFFIC_HOLD_LIMIT
#undef TRAFFIC_BEACON_RANGE
#undef TRAFFIC_LOG_LINES
