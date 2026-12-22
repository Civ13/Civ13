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
// Every ending goes through finish(). Boarding operatives add a second one,
// the reactor blown up, and their armed charge keeps the shift open when the
// escape shuttle leaves (code/modules/station_operatives).
//
// Alert levels: green (normal), blue (a known threat; heads can set it) and
// red (an emergency; only the Captain can set it).
//
// Nothing ticks: every step is one timer. A round mode starts the shift with
// station_shift_start().
//
// The station shuttle is a real cabin on the map, docked at the escape dock.
// Everyone joins inside it and rides in: it docks for three minutes with the
// hatches open, then seals them and is away for two. Whoever is still aboard
// when it leaves goes with it and leaves the round, except those who joined
// after it docked (they ride back in on the next trip). Calling the escape
// shuttle holds the station shuttle at Central Command; it comes back as the
// escape shuttle, docks the same cabin, and its departure ends the shift.
//
// Extended shifts (station_shift_start(TRUE)) never end: there is no vote, no
// Central Command call and no calling or recalling. The station shuttle just
// keeps coming and going.
// ============================================================

#define SHIFT_TRAVEL (10 MINUTES)
#define SHIFT_TRAVEL_RED (5 MINUTES)
#define SHIFT_DOCKED (3 MINUTES)
#define SHIFT_VOTE_AT (60 MINUTES)
#define SHIFT_AUTO_CALL_AT (90 MINUTES)
#define SHIFT_FERRY_AWAY (2 MINUTES)

/datum/station_shift
	var/alert = "green"
	// "idle", "called", "docked" or "gone".
	var/shuttle = "idle"
	// TRUE once the shift has ended and the report is out.
	var/over = FALSE
	// How the shift ended when it was not by the escape shuttle, for the report, or null.
	var/ending = null
	var/called_by = null
	// Central Command calls cannot be recalled.
	var/central_call = FALSE
	var/tmp/started_at = 0
	var/tmp/called_at = 0
	var/tmp/arrive_at = 0
	var/tmp/timer_id = null
	var/list/datum/mind/escaped = list()
	/// Those of them who got away in the raiders' boat. Set when the shift ends.
	var/list/datum/mind/boat_escaped = list()
	// TRUE for an Extended shift: no end and no escape shuttle.
	var/extended = FALSE
	// The station shuttle: "away" (out at her holding point), "coming" (flying in), "docked", or "held" while the escape shuttle is called.
	var/ferry = "away"
	var/tmp/ferry_timer = null
	var/tmp/ferry_due_at = 0
	// When a shuttle last docked: those who joined at or after it are newcomers and do not leave with it.
	var/tmp/docked_at = 0
	// Names of those the station shuttle has taken off the station.
	var/list/departed = list()
	var/report = null

/datum/station_shift/persistence_runtime_var(key)
	return (key in list("started_at", "called_at", "arrive_at", "timer_id", "ferry_timer", "ferry_due_at", "docked_at")) || ..(key)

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

/// Starts a shift with the station shuttle docked (the first crew are aboard it), the crew vote at one hour
/// and Central Command's call at ninety minutes. An extended shift has no vote or call. Returns it.
/proc/station_shift_start(extended = FALSE)
	var/datum/station_shift_holder/H = station_shift_holder()
	if (H.shift)
		qdel(H.shift)
	H.shift = new /datum/station_shift
	H.shift.started_at = world.time
	H.shift.extended = extended
	H.shift.ferry_docks()
	if (extended)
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
		return "There is no escape shuttle on this station. The station shuttle comes and goes every few minutes."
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
	ferry_hold()
	station_announce("ESCAPE SHUTTLE CALLED", "The escape shuttle has been called[by ? " by [by]" : ""]. It arrives in [round(travel / 600)] minutes.")
	return null

/// Recalls the shuttle. Returns null, or why it cannot be recalled.
/datum/station_shift/proc/recall_shuttle(by)
	if (extended)
		return "There is no escape shuttle on this station."
	if (shuttle != "called")
		return "There is no shuttle on its way."
	if (central_call)
		return "Central Command sent this shuttle. It cannot be recalled."
	if (arrive_at - world.time < (arrive_at - called_at) / 2)
		return "The shuttle is too close to turn back."
	deltimer(timer_id)
	timer_id = null
	shuttle = "idle"
	if (ferry == "held")
		ferry_away()
	station_announce("ESCAPE SHUTTLE RECALLED", "The escape shuttle has been recalled[by ? " by [by]" : ""].")
	return null

/// Docks the escape shuttle (the station shuttle's cabin) and opens the hatches.
/datum/station_shift/proc/shuttle_arrives()
	if (shuttle != "called" || over)
		return FALSE
	// The shuttle flies in from her holding point first (station_shuttle.dm).
	var/datum/station_shuttle/F = station_shuttle()
	if (F && !F.at_dock())
		F.fly_home(CALLBACK(src, PROC_REF(shuttle_arrives)))
		return TRUE
	shuttle = "docked"
	docked_at = world.time
	timer_id = addtimer(CALLBACK(src, PROC_REF(shuttle_departs)), SHIFT_DOCKED, TIMER_STOPPABLE)
	escape_hatches_open(TRUE)
	station_announce("ESCAPE SHUTTLE DOCKED", "The escape shuttle has docked. It leaves in [round(SHIFT_DOCKED / 600)] minutes. Get to the escape dock.")
	return TRUE

/// Opens or seals the shuttle hatches.
/proc/escape_hatches_open(open)
	for (var/obj/structure/simple_door/D in world_escape_doors())
		D.escape_dock_open(open)

/// Returns TRUE when every shuttle hatch is shut and none is opening or closing.
/proc/escape_hatches_sealed()
	for (var/obj/structure/simple_door/D in world_escape_doors())
		if (!D.density || D.isSwitchingStates || D.escape_dock_wants_open)
			return FALSE
	return TRUE

// ---------------------------------------------------------------- the station shuttle

/// Sends the station shuttle away: it docks again after the trip.
/// Her time away starts once she is out at her holding point (ferry_out_of_sight), so a slow start never cuts her trip short.
/datum/station_shift/proc/ferry_away()
	ferry = "away"
	ferry_due_at = world.time + SHIFT_FERRY_AWAY
	var/datum/station_shuttle/F = station_shuttle()
	if (!F || F.at_holding())
		ferry_wait_away()

/// Starts the station shuttle's time out at her holding point.
/datum/station_shift/proc/ferry_wait_away()
	if (ferry_timer)
		return
	ferry_due_at = world.time + SHIFT_FERRY_AWAY
	ferry_timer = addtimer(CALLBACK(src, PROC_REF(ferry_docks)), SHIFT_FERRY_AWAY, TIMER_STOPPABLE)

/// The station shuttle docks and opens its hatches for a while, flying in from her holding point first.
/datum/station_shift/proc/ferry_docks()
	ferry_timer = null
	if (shuttle != "idle")
		ferry = "held"
		return FALSE
	var/datum/station_shuttle/F = station_shuttle()
	// Traffic control holds her outside: she comes in once cleared (station_traffic.dm).
	if (F && !F.at_dock() && station_traffic_holds())
		ferry = "away"
		return FALSE
	if (F && !F.at_dock())
		ferry = "coming"
		tell_cabin("The shuttle turns in toward the station.")
		F.fly_home(CALLBACK(src, PROC_REF(ferry_docks)))
		return TRUE
	ferry = "docked"
	docked_at = world.time
	ferry_due_at = world.time + SHIFT_DOCKED
	ferry_timer = addtimer(CALLBACK(src, PROC_REF(ferry_departs)), SHIFT_DOCKED, TIMER_STOPPABLE)
	escape_hatches_open(TRUE)
	tell_cabin("The shuttle docks with a thump and the hatches open. It leaves again in [round(SHIFT_DOCKED / 600)] minutes: step off onto the station, or stay aboard to leave it.")
	return TRUE

/// The station shuttle seals its hatches and leaves: those aboard leave the station and the round.
/// Returns how many left.
/datum/station_shift/proc/ferry_departs()
	if (ferry != "docked")
		return FALSE
	ferry_timer = null
	escape_hatches_open(FALSE)
	var/list/leaving = aboard_dock()
	tell_cabin("The hatches seal and the shuttle pulls away from the station.")
	if (shuttle == "idle")
		ferry_away()
	else
		ferry = "held"
	// Those leaving ride out with her and are gone once she is out of sight (station_shuttle.dm).
	var/datum/station_shuttle/F = station_shuttle()
	if (F)
		F.fly_out(CALLBACK(src, PROC_REF(ferry_out_of_sight)))
	else
		ferry_out_of_sight()
	return leaving.len

/// The station shuttle is out at her holding point (or her trip out was cut short): those aboard leave the station and the round.
/// They are counted now, so anyone who stepped aboard while the hatches were closing goes too; newcomers still stay (aboard_dock).
/datum/station_shift/proc/ferry_out_of_sight()
	// A save keeps who is where as it began.
	if (persistence_save_active())
		addtimer(CALLBACK(src, PROC_REF(ferry_out_of_sight)), 1 SECOND)
		return
	var/datum/crew_roster/R = crew_roster()
	var/datum/station_shuttle/F = station_shuttle()
	if (ferry == "away" && (!F || F.at_holding()))
		ferry_wait_away()
	for (var/mob/living/human/H in aboard_dock())
		if (istype(map) && !map.station_departs(H))
			continue
		departed += H.real_name
		log_game("Station shift: [key_name(H)] left the station on the station shuttle.")
		R?.leave(H.mind)
		station_leave_round(H)

/// Hook: H is about to leave the station and the round on the station shuttle. FALSE keeps them aboard.
/obj/map_metadata/proc/station_departs(mob/living/human/H)
	return TRUE

/// Holds the station shuttle at Central Command (the escape shuttle is coming). A docked one finishes its stop first.
/datum/station_shift/proc/ferry_hold()
	if (ferry != "away")
		return
	deltimer(ferry_timer)
	ferry_timer = null
	ferry = "held"

/// Returns the seconds until the station shuttle next docks or leaves, or 0.
/datum/station_shift/proc/ferry_seconds()
	return ferry == "held" ? 0 : max(0, round((ferry_due_at - world.time) / 10))

/// Everyone alive in the shuttle cabins, a locker or crate in them included.
/datum/station_shift/proc/in_cabin()
	. = list()
	for (var/obj/structure/escape_dock/E in world_escape_docks())
		var/list/dock = E.dock_turfs()
		for (var/mob/living/human/H in human_mob_list)
			if (H.stat != DEAD && (get_turf(H) in dock) && escape_storey_of(H) == E.storey_fitting)
				. |= H

/// Tells only those in the cabin.
/datum/station_shift/proc/tell_cabin(text)
	for (var/mob/living/human/H in in_cabin())
		to_chat(H, SPAN_NOTICE(text))

/// Those who leave when a shuttle does: everyone aboard with a mind, except newcomers who joined after it docked.
/datum/station_shift/proc/aboard_dock()
	. = list()
	var/datum/crew_roster/R = crew_roster()
	for (var/mob/living/human/H in in_cabin())
		if (!H.mind)
			continue
		var/datum/crew_member/M = R?.member(H.mind)
		if (M && M.joined_at >= docked_at)
			continue
		. += H

/// Tells a newcomer where the station shuttle is. Called when a station job is equipped.
/proc/station_shift_arrival_note(mob/living/human/H)
	var/datum/station_shift/S = station_shift()
	if (!S || !H)
		return
	if (S.shuttle == "docked")
		var/left = S.timer_id ? timeleft(S.timer_id) : 0
		to_chat(H, SPAN_NOTICE("You are aboard the escape shuttle, docked at the station. Step off through a hatch before it leaves in [max(1, -round(-left / (1 MINUTE)))] minute\s."))
		return
	switch (S.ferry)
		if ("docked")
			to_chat(H, SPAN_NOTICE("You are aboard the station shuttle, docked at the station. Step off through a hatch before it leaves in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."))
		if ("away")
			to_chat(H, SPAN_NOTICE("You are aboard the station shuttle, waiting to fly in. It docks in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."))
		if ("coming")
			to_chat(H, SPAN_NOTICE("You are aboard the station shuttle, flying in to dock."))
		else
			to_chat(H, SPAN_NOTICE("You are aboard the shuttle, waiting to fly in to the station with the escape run."))

/// Takes H out of the round: the player goes back to the lobby and the body leaves with the shuttle.
/proc/station_leave_round(mob/living/human/H)
	// Frees the job slot once: the body is deleted right after, so it cannot leave twice.
	var/datum/job/J = H.original_job
	H.original_job = null
	if (J && J.current_positions > 0)
		J.current_positions--
	if (H.client)
		var/mob/new_player/lobby = new /mob/new_player()
		lobby.key = H.key
	qdel(H)

/// Returns the storey someone leaves on: their own on a floor, else that of the outermost locker or crate holding them.
/proc/escape_storey_of(mob/living/human/H)
	var/atom/holder = H
	while (holder.loc && !isturf(holder.loc))
		holder = holder.loc
	return storey_of(holder)

/// Closes the dock, counts who escaped and ends the shift, unless a scuttling charge still counts down.
/datum/station_shift/proc/shuttle_departs()
	if (shuttle != "docked" || over)
		return FALSE
	timer_id = null
	escape_hatches_open(FALSE)
	shuttle = "gone"
	station_shuttle()?.fly_out(null)
	escaped = list()
	for (var/mob/living/human/H in aboard_dock())
		escaped |= H.mind
	if (scuttling_charge_armed()) // scuttling_charge.dm: the shift ends when it goes off or is stopped
		station_announce("ESCAPE SHUTTLE AWAY", "The escape shuttle has left with [escaped.len] aboard. The scuttling charge on the reactor is still counting down.")
		return TRUE
	return finish("THE SHIFT IS OVER", "The escape shuttle has left with [escaped.len] aboard.")

/// Ends the shift: announces heading and text, then sends everyone the report. Returns FALSE when it is over already.
/datum/station_shift/proc/finish(heading, text)
	if (over)
		return FALSE
	over = TRUE
	if (timer_id)
		deltimer(timer_id)
		timer_id = null
	boat_escaped = raider_boat_escapees() // raider_boat.dm
	escaped |= boat_escaped
	report = station_roundend_report(src)
	station_announce(heading, text)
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
	// A shuttle hatch: sealed while the shuttle is away (station_shift.dm).
	var/escape_dock = FALSE
	var/tmp/escape_dock_wants_open = FALSE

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
/// A door still opening or closing finishes first, then does what was last asked.
/obj/structure/simple_door/proc/escape_dock_open(open)
	escape_dock_wants_open = open
	if (isSwitchingStates)
		addtimer(CALLBACK(src, PROC_REF(escape_dock_settle)), 5)
		return
	escape_dock_settle()

/obj/structure/simple_door/proc/escape_dock_settle()
	if (isSwitchingStates)
		addtimer(CALLBACK(src, PROC_REF(escape_dock_settle)), 5)
		return
	if (escape_dock_wants_open)
		if (density)
			Open()
	else if (!density)
		Close()

/// Returns TRUE when this shuttle hatch stays sealed because no shuttle is docked.
/obj/structure/simple_door/proc/escape_dock_refuses(mob/user)
	if (!escape_dock || state)
		return FALSE
	var/datum/station_shift/S = station_shift()
	if (S && (S.shuttle == "docked" || S.ferry == "docked"))
		return FALSE
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] stays sealed while the shuttle is away from the station."))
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
	if (S?.ending)
		lines.Insert(2, "<b>[S.ending]</b>")
	var/goal_line = station_goal_report_line() // station_events.dm
	if (goal_line)
		lines.Insert(S?.ending ? 4 : 3, goal_line)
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
	// Teams have a block of their own with every member in it.
	var/teams = 0
	for (var/datum/team/T in antagonist_team_repository().all())
		var/block = T.roundend_report()
		if (block)
			teams++
			lines += block
	if (!categories.len && !teams)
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
	var/ferry = "held at Central Command"
	switch (S.ferry)
		if ("docked")
			ferry = "docked, leaving in [max(1, -round(-S.ferry_seconds() / 60))] minute\s"
		if ("away")
			ferry = "away, docking in [max(1, -round(-S.ferry_seconds() / 60))] minute\s"
		if ("coming")
			ferry = "flying in to dock"
	if (S.extended)
		return "Alert level: [S.alert]. The station shuttle is [ferry]."
	return "Alert level: [S.alert]. The escape shuttle is [where]. The station shuttle is [ferry]."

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
	var/who = badge_signature(user)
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
#undef SHIFT_FERRY_AWAY
