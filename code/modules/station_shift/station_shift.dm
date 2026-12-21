// ============================================================
// Station shift end (Station Crew)
// ------------------------------------------------------------
// A shift ends when the escape shuttle leaves. The shuttle is called from a
// communications console by a head of department, by a crew vote held once
// an hour into the shift, or by Central Command at ninety minutes. It takes
// ten minutes to arrive (five on red alert) and can be recalled by a head
// until half that time is gone, unless Central Command sent it. It waits at
// the escape dock for three minutes with the dock doors open, then leaves:
// everyone alive inside the dock box has escaped. The round then ends with a
// report of who escaped, who was left behind, who died, and how each
// antagonist did.
//
// Alert levels: green (normal), blue (a known threat; heads can set it) and
// red (an emergency; only the Captain can set it).
//
// Nothing ticks: every step is one timer. A round mode starts the shift with
// station_shift_start().
//
// Newcomers join on the shuttle: the join points are in the escape dock, and
// its doors always open from inside. Anyone who joined less than the docked
// time ago is still stepping off and does not leave with it.
//
// Extended shifts (station_shift_start(TRUE)) never end: there is no vote, no
// Central Command call and no calling or recalling. A scheduled shuttle docks
// every half hour, waits with the dock doors open, and takes anyone aboard
// off the station (they leave the round and the roster), then comes again.
// ============================================================

#define SHIFT_TRAVEL (10 MINUTES)
#define SHIFT_TRAVEL_RED (5 MINUTES)
#define SHIFT_DOCKED (3 MINUTES)
#define SHIFT_VOTE_AT (60 MINUTES)
#define SHIFT_AUTO_CALL_AT (90 MINUTES)
#define SHIFT_TIMETABLE (30 MINUTES)

/datum/station_shift
	var/alert = "green"
	// "idle", "called", "docked" or "gone".
	var/shuttle = "idle"
	var/called_by = null
	// Central Command calls cannot be recalled.
	var/central_call = FALSE
	var/tmp/started_at = 0
	var/tmp/called_at = 0
	var/tmp/arrive_at = 0
	var/tmp/timer_id = null
	var/list/datum/mind/escaped = list()
	// TRUE for an Extended shift: no end, the scheduled shuttle instead of calls.
	var/extended = FALSE
	// Names of those the scheduled shuttle has taken off the station.
	var/list/departed = list()
	var/report = null

/datum/station_shift/persistence_runtime_var(key)
	return (key in list("started_at", "called_at", "arrive_at", "timer_id")) || ..(key)

/datum/station_shift_holder
	var/datum/station_shift/shift = null

/proc/station_shift_holder()
	var/static/datum/station_shift_holder/holder = null
	if (!holder)
		holder = new
	return holder

/// Returns the running shift, or null.
/proc/station_shift()
	return station_shift_holder().shift

/// Starts a shift: the crew vote at one hour and Central Command's call at ninety minutes.
/// An extended shift has the scheduled shuttle instead. Returns it.
/proc/station_shift_start(extended = FALSE)
	var/datum/station_shift_holder/H = station_shift_holder()
	if (H.shift)
		qdel(H.shift)
	H.shift = new /datum/station_shift
	H.shift.started_at = world.time
	if (extended)
		H.shift.extended = TRUE
		H.shift.timetable_next()
		return H.shift
	addtimer(CALLBACK(H.shift, TYPE_PROC_REF(/datum/station_shift, hold_vote)), SHIFT_VOTE_AT)
	addtimer(CALLBACK(H.shift, TYPE_PROC_REF(/datum/station_shift, central_command_call)), SHIFT_AUTO_CALL_AT)
	return H.shift

/// Tells everyone playing: a heading and a line.
/proc/station_announce(heading, text)
	for (var/client/C in clients)
		to_chat(C, "<font size=3 color='#2050c0'><b>[heading]</b></font><br>[SPAN_NOTICE(text)]")
		C << sound('sound/voice/announce.ogg', volume = 40)

// ---------------------------------------------------------------- alert levels

/// Returns the alert levels and what each means.
/proc/station_alert_levels()
	var/static/list/levels = null
	if (!levels)
		levels = list(
			"green" = "All clear. Work as normal.",
			"blue" = "A known threat is aboard. Security may search people and rooms.",
			"red" = "An emergency. Stay in your department unless told otherwise; security may use force.",
		)
	return levels

/// Sets the alert level. Returns FALSE for an unknown or unchanged level.
/datum/station_shift/proc/set_alert(level, by)
	if (!(level in station_alert_levels()) || level == alert)
		return FALSE
	alert = level
	station_announce("[uppertext(level)] ALERT", "[station_alert_levels()[level]][by ? " (set by [by])" : ""]")
	return TRUE

// ---------------------------------------------------------------- the shuttle

/// Returns the seconds until the shuttle arrives, or 0.
/datum/station_shift/proc/seconds_to_arrival()
	return shuttle == "called" ? max(0, round((arrive_at - world.time) / 10)) : 0

/// Calls the shuttle. Returns null, or why it cannot be called.
/datum/station_shift/proc/call_shuttle(by, central = FALSE)
	if (extended)
		return "The shuttle keeps its own timetable. The next one is due in [round(seconds_to_arrival() / 60)] minutes."
	// Central Command's call on a shuttle already coming makes it one nobody can recall.
	if (central && shuttle == "called")
		central_call = TRUE
		return null
	if (shuttle != "idle")
		return "The shuttle is already [shuttle == "called" ? "on its way" : "here"]."
	var/travel = alert == "red" ? SHIFT_TRAVEL_RED : SHIFT_TRAVEL
	shuttle = "called"
	called_by = by
	central_call = central
	called_at = world.time
	arrive_at = world.time + travel
	timer_id = addtimer(CALLBACK(src, PROC_REF(shuttle_arrives)), travel, TIMER_STOPPABLE)
	station_announce("ESCAPE SHUTTLE CALLED", "The escape shuttle has been called[by ? " by [by]" : ""]. It arrives in [round(travel / 600)] minutes.")
	return null

/// Recalls the shuttle. Returns null, or why it cannot be recalled.
/datum/station_shift/proc/recall_shuttle(by)
	if (extended)
		return "The scheduled shuttle cannot be recalled."
	if (shuttle != "called")
		return "There is no shuttle on its way."
	if (central_call)
		return "Central Command sent this shuttle. It cannot be recalled."
	if (arrive_at - world.time < (arrive_at - called_at) / 2)
		return "The shuttle is too close to turn back."
	deltimer(timer_id)
	timer_id = null
	shuttle = "idle"
	station_announce("ESCAPE SHUTTLE RECALLED", "The escape shuttle has been recalled[by ? " by [by]" : ""].")
	return null

/// Docks the shuttle and opens the escape dock doors.
/datum/station_shift/proc/shuttle_arrives()
	if (shuttle != "called")
		return FALSE
	shuttle = "docked"
	timer_id = addtimer(CALLBACK(src, PROC_REF(shuttle_departs)), SHIFT_DOCKED, TIMER_STOPPABLE)
	for (var/obj/structure/simple_door/D in world_escape_doors())
		D.escape_dock_open(TRUE)
	if (extended)
		station_announce("SHUTTLE DOCKED", "The scheduled shuttle has docked. It leaves in [round(SHIFT_DOCKED / 600)] minutes. Anyone leaving the station, board it at the dock.")
	else
		station_announce("ESCAPE SHUTTLE DOCKED", "The escape shuttle has docked. It leaves in [round(SHIFT_DOCKED / 600)] minutes. Get to the escape dock.")
	return TRUE

/// Sends the next scheduled shuttle (extended shifts).
/datum/station_shift/proc/timetable_next()
	shuttle = "called"
	called_by = null
	called_at = world.time
	arrive_at = world.time + SHIFT_TIMETABLE
	timer_id = addtimer(CALLBACK(src, PROC_REF(shuttle_arrives)), SHIFT_TIMETABLE, TIMER_STOPPABLE)

/// The living aboard the dock boxes: everyone inside, a locker or crate in the dock included.
/// Newcomers who stepped off the shuttle only just now are still getting their bearings and stay.
/datum/station_shift/proc/aboard_dock()
	. = list()
	var/datum/crew_roster/R = crew_roster()
	for (var/obj/structure/escape_dock/E in world_escape_docks())
		var/list/dock = E.dock_turfs()
		for (var/mob/living/human/H in human_mob_list)
			if (H.mind && H.stat != DEAD && (get_turf(H) in dock) && escape_storey_of(H) == E.storey_fitting)
				var/datum/crew_member/M = R?.member(H.mind)
				if (M && world.time - M.joined_at < SHIFT_DOCKED)
					continue
				. |= H

/// TRUE when M stands inside an escape dock box on its storey: on the shuttle, arriving or leaving.
/proc/station_in_dock(mob/M)
	var/turf/T = get_turf(M)
	if (!T)
		return FALSE
	for (var/obj/structure/escape_dock/E in world_escape_docks())
		if ((T in E.dock_turfs()) && storey_of(M) == E.storey_fitting)
			return TRUE
	return FALSE

/// The scheduled shuttle leaves: those aboard leave the station and the round, and the next one is sent.
/datum/station_shift/proc/timetable_departs()
	var/list/leaving = aboard_dock()
	var/datum/crew_roster/R = crew_roster()
	for (var/mob/living/human/H in leaving)
		departed += H.real_name
		log_game("Station shift: [key_name(H)] left the station on the scheduled shuttle.")
		R?.leave(H.mind)
		station_leave_round(H)
	shuttle = "idle"
	station_announce("SHUTTLE DEPARTED", "The scheduled shuttle has left with [leaving.len] aboard. The next one is due in [round(SHIFT_TIMETABLE / 600)] minutes.")
	timetable_next()
	return leaving.len

/// Takes H out of the round: the player goes back to the lobby and the body leaves with the shuttle.
/proc/station_leave_round(mob/living/human/H)
	if (H.client)
		var/mob/new_player/lobby = new /mob/new_player()
		lobby.key = H.key
	qdel(H)

/// Closes the dock, counts who escaped and ends the round with the report.
/// Returns the storey someone leaves on: their own on a floor, else that of the outermost locker or crate holding them.
/proc/escape_storey_of(mob/living/human/H)
	var/atom/holder = H
	while (holder.loc && !isturf(holder.loc))
		holder = holder.loc
	return storey_of(holder)

/datum/station_shift/proc/shuttle_departs()
	if (shuttle != "docked")
		return FALSE
	timer_id = null
	for (var/obj/structure/simple_door/D in world_escape_doors())
		D.escape_dock_open(FALSE)
	if (extended)
		return timetable_departs() >= 0
	shuttle = "gone"
	escaped = list()
	for (var/mob/living/human/H in aboard_dock())
		escaped |= H.mind
	report = station_roundend_report(src)
	station_announce("THE SHIFT IS OVER", "The escape shuttle has left with [escaped.len] aboard.")
	for (var/client/C in clients)
		to_chat(C, report)
	if (ticker)
		ticker.finished = TRUE
	if (map)
		map.round_finished = TRUE
	return TRUE

/// Holds the crew vote on calling the shuttle, unless it is already on its way.
/datum/station_shift/proc/hold_vote()
	if (shuttle != "idle" || !vote)
		return FALSE
	. = vote.initiate_vote("call shuttle", null, TRUE, list(src, "vote_result"))
	// Another vote is running: ask again in a minute while the shuttle is still at Central Command.
	if (!.)
		addtimer(CALLBACK(src, PROC_REF(hold_vote)), 1 MINUTE)

/// Calls the shuttle when the crew vote said so.
/datum/station_shift/proc/vote_result(winner)
	if (winner == "Call the shuttle")
		call_shuttle("crew vote")

/// Central Command sends the shuttle at the end of the shift.
/datum/station_shift/proc/central_command_call()
	return !call_shuttle("Central Command", TRUE)

// ---------------------------------------------------------------- the dock

// Bottom-left corner of the escape dock box: everyone alive inside it when
// the shuttle leaves has escaped.
// A mapping marker over the dock's box, on the storey it is laid on (a fitting
// of that storey, so the storey map converter carries it up there).
/obj/structure/escape_dock
	name = "escape dock"
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	invisibility = 101
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	flammable = FALSE
	var/width = 5
	var/height = 5

/obj/structure/escape_dock/New()
	..()
	icon = null // seen only in the map editor
	var/list/all = world_escape_docks()
	all |= src

/obj/structure/escape_dock/Destroy()
	var/list/all = world_escape_docks()
	all -= src
	return ..()

/obj/structure/escape_dock/ex_act(severity)
	return

/obj/structure/escape_dock/attackby(obj/item/W, mob/user)
	return

/// Returns the turfs in this dock's box.
/obj/structure/escape_dock/proc/dock_turfs()
	var/turf/T = get_turf(src)
	if (!T)
		return list()
	return block(T, locate(min(world.maxx, T.x + width - 1), min(world.maxy, T.y + height - 1), T.z))

/// Every escape dock marker.
/proc/world_escape_docks()
	var/static/list/docks = null
	if (!docks)
		docks = list()
	return docks

/// Every escape dock door.
/proc/world_escape_doors()
	var/static/list/doors = null
	if (!doors)
		doors = list()
	return doors

/obj/structure/simple_door
	// A door onto the escape dock: locked until the shuttle docks (station_shift.dm).
	var/escape_dock = FALSE

/// Registers an escape dock door. Called from door New().
/obj/structure/simple_door/proc/escape_dock_register()
	if (!escape_dock)
		return
	var/list/all = world_escape_doors()
	all |= src

/// Forgets an escape dock door. Called from door Destroy().
/obj/structure/simple_door/proc/escape_dock_forget()
	if (escape_dock)
		var/list/all = world_escape_doors()
		all -= src

/// Opens (and unlocks) or closes the dock door.
/obj/structure/simple_door/proc/escape_dock_open(open)
	if (open)
		if (density)
			Open()
	else if (!density)
		Close()

/// Returns TRUE when this escape dock door stays shut because no shuttle is docked.
/obj/structure/simple_door/proc/escape_dock_refuses(mob/user)
	if (!escape_dock || state)
		return FALSE
	var/datum/station_shift/S = station_shift()
	if (S && S.shuttle == "docked")
		return FALSE
	// Newcomers arrive on the shuttle at the dock: from inside, the doors always let people out.
	if (ismob(user) && station_in_dock(user))
		return FALSE
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] stays shut until the shuttle docks."))
	return TRUE

// ---------------------------------------------------------------- the report

/// Returns the end-of-shift report: the crew by department and how each ended, then the antagonists.
/proc/station_roundend_report(datum/station_shift/S)
	var/list/lines = list("<hr><font size=3><b>End of shift report</b></font>")
	var/datum/crew_roster/R = crew_roster()
	var/escaped = 0
	var/stranded = 0
	var/dead = 0
	for (var/datum/crew_member/M in R?.members)
		if (!M.mind)
			continue
		var/fate = station_crew_fate(M.mind, S)
		switch (fate)
			if ("escaped")
				escaped++
			if ("left behind")
				stranded++
			else
				dead++
		lines += "[M.mind.name], [M.head ? M.department.head_title : (M.post || M.department.name)]: [fate]"
	lines.Insert(2, "Escaped: [escaped]. Left behind: [stranded]. Dead or gone: [dead].")
	var/goal_line = station_goal_report_line() // station_events.dm
	if (goal_line)
		lines.Insert(3, goal_line)
	var/list/categories = list()
	for (var/datum/antagonist/A in antagonist_roles())
		if (!A.show_in_roundend)
			continue
		if (!categories[A.roundend_category])
			categories[A.roundend_category] = list()
		var/list/entries = categories[A.roundend_category]
		entries += A.roundend_report()
	for (var/category in categories)
		lines += "<b>[capitalize(category)]</b>"
		for (var/entry in categories[category])
			lines += entry
	if (!categories.len)
		lines += "No antagonists this shift."
	return lines.Join("<br>")

/// Returns how a crew member ended the shift: escaped, left behind, or dead or gone.
/proc/station_crew_fate(datum/mind/M, datum/station_shift/S)
	if (S && (M in S.escaped))
		return "escaped"
	return objective_mind_alive(M) ? "left behind" : "dead or gone"

// ---------------------------------------------------------------- objectives

/datum/objective/escape
	name = "escape"
	explanation_text = "Escape on the shuttle alive."

/datum/objective/escape/check()
	var/datum/station_shift/S = station_shift()
	if (!S)
		return FALSE
	for (var/datum/mind/M in get_owners())
		if (!(M in S.escaped))
			return FALSE
	return TRUE

// ---------------------------------------------------------------- the console

/obj/structure/comms_console
	name = "communications console"
	desc = "Calls and recalls the escape shuttle, sets the alert level and makes announcements. Heads of department can use it; only the Captain can set red alert or make announcements."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE

/obj/structure/comms_console/New()
	..()
	overlays += image('icons/obj/computers.dmi', "command_generic")

/obj/structure/comms_console/examine(mob/user)
	..()
	var/datum/station_shift/S = station_shift()
	if (S)
		to_chat(user, SPAN_NOTICE(comms_status(S)))

/// Returns the alert level and where the shuttle is.
/obj/structure/comms_console/proc/comms_status(datum/station_shift/S)
	var/where = "at Central Command"
	switch (S.shuttle)
		if ("called")
			where = "on its way, arriving in [max(1, -round(-S.seconds_to_arrival() / 60))] minute\s"
		if ("docked")
			where = "docked at the escape dock"
		if ("gone")
			where = "gone"
	return "Alert level: [S.alert]. The escape shuttle is [where]."

/obj/structure/comms_console/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	var/datum/station_shift/S = station_shift()
	if (!S)
		to_chat(user, SPAN_WARNING("\The [src] has no link to Central Command."))
		return
	to_chat(user, SPAN_NOTICE(comms_status(S)))
	if (!access_allows(user, list("bridge", "command_head")))
		to_chat(user, SPAN_WARNING("Only heads of department can give orders here."))
		return
	var/captain = access_allows(user, list("command_head"))
	var/list/choices = list("Call the shuttle", "Recall the shuttle", "Set the alert level")
	if (captain)
		choices += "Make an announcement"
	var/pick = player_input(user, "What do you want to do?", name, null, "anything", choices, TRUE)
	if (!pick || !within_reach(user, src) || !access_allows(user, list("bridge", "command_head")))
		return
	var/who = user.real_name
	var/why = null
	switch (pick)
		if ("Call the shuttle")
			why = S.call_shuttle(who)
		if ("Recall the shuttle")
			why = S.recall_shuttle(who)
		if ("Set the alert level")
			var/list/levels = list()
			for (var/level in station_alert_levels())
				if (level != "red" || captain)
					levels += level
			var/level = player_input(user, "Alert level:", name, null, "anything", levels, TRUE)
			if (level && within_reach(user, src) && access_allows(user, list("bridge", "command_head")) && (level != "red" || access_allows(user, list("command_head"))))
				if (!S.set_alert(level, who))
					why = "The station is already on [level] alert."
		if ("Make an announcement")
			var/text = trim(sanitize(copytext("[player_input(user, "Announcement:", name, "", "message", null, TRUE)]", 1, 500)))
			if (length(text) && within_reach(user, src) && access_allows(user, list("command_head")))
				station_announce("CAPTAIN'S ANNOUNCEMENT", text)
	if (why)
		to_chat(user, SPAN_WARNING(why))

#undef SHIFT_TRAVEL
#undef SHIFT_TRAVEL_RED
#undef SHIFT_DOCKED
#undef SHIFT_VOTE_AT
#undef SHIFT_AUTO_CALL_AT
#undef SHIFT_TIMETABLE
