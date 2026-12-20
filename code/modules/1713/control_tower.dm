// Control tower console (Val, 2026-12-19): step 3 of the air traffic control
// radar plan (radar_station.dm, radar_scope.dm, aircraft_transponder.dm).
//
// A desk with a wide scope, built with Aviation & Rocketry and wired to a
// powered cable. While it runs it draws TOWER_POWER and shows one picture of
// the whole land: the ground, every runway and powered ILS beam, and the
// contacts of every running radar station in the land, each with the track
// the station that has followed it longest has kept. Ground no station
// covers is dimmed. The console sees nothing by itself: with no running
// station its picture shows the land and no aircraft.
//
// An aircraft with a transponder also tells the tower where she is bound:
// the runway of her flight plan or the approach her autopilot flies. Picking
// her on the picture lets the controller send her one of a few set calls
// (tower_calls()). Everyone aboard hears the call and it shows on her
// TRAFFIC page (aircraft_traffic.dm), where the pilot can answer. A call is
// only words: nothing takes her controls.
//
// Cost: nothing but a power check every RADAR_SWEEP while it is on. The
// picture is built only for an open window, once a sweep; the ground is
// sampled when a window opens and kept for TOWER_TERRAIN_TURNS turns. Only
// `on` is saved.

#define TOWER_POWER 20
#define TOWER_CALL_PAUSE (2 SECONDS) // between two calls from one console
#define TOWER_PICTURE_PX 640 // the longer edge of the picture, at most
#define TOWER_TILE_PX 5 // canvas pixels a tile on a small land, as on a station's scope
#define TOWER_PICTURE_CELLS 160 // terrain cells along the longer edge, at most
#define TOWER_TERRAIN_TURNS 120 // turns before the ground is sampled again (ten minutes)

/obj/structure/control_tower
	name = "control tower console"
	desc = "A controller's desk with a wide scope and a radio set. Wire it to a powered cable and switch it on: it shows the aircraft seen by every running radar station in the land on one picture, with the runway any that carries a transponder has filed to land on, and can call her."
	icon = 'icons/obj/structures/control_tower.dmi'
	icon_state = "tower_off"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/on = FALSE
	var/tmp/running = FALSE // the turn timer is going
	var/tmp/turns = 0
	var/tmp/call_wait = FALSE // a call went out under TOWER_CALL_PAUSE ago
	var/tmp/list/tower_viewers // humans with the picture open
	var/tmp/list/tower_terrain // list(terrain text, turn it was sampled on)
	var/tmp/list/tower_replies // aircraft = the last answer her pilot gave this tower
	var/tmp/tower_runs = 0 // times it has gone dark: a call made before then no longer stands

// The consoles that are running. A proc with a static list, not a global:
// the world's global init proc has no room for more.
/// Returns the list of running control tower consoles.
/proc/control_towers()
	var/static/list/running
	if (!running)
		running = list()
	return running

/obj/structure/control_tower/Destroy()
	on = FALSE
	var/list/running_now = control_towers()
	running_now -= src
	tower_shut()
	if (powersource)
		powerneeded = 0
		draw_cable_power()
	return ..()

/obj/structure/control_tower/update_icon()
	icon_state = on ? "tower_on" : "tower_off"

/obj/structure/control_tower/after_load()
	..()
	if (on)
		on = FALSE
		switch_on(null)

// TRUE when the grid gave it power.
/// Returns TRUE when the console can draw its required power from the cable.
/obj/structure/control_tower/proc/tower_powered()
	powerneeded = TOWER_POWER
	if (draw_cable_power())
		return TRUE
	powerneeded = 0
	draw_cable_power()
	return FALSE

/// Switches the console on if it can draw power. Returns TRUE when it is on.
/obj/structure/control_tower/proc/switch_on(mob/user)
	if (on)
		return TRUE
	if (!tower_powered())
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable with [TOWER_POWER] power to spare."))
		return FALSE
	on = TRUE
	var/list/running_now = control_towers()
	running_now |= src
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] on and its scope lights up."))
	if (!running)
		running = TRUE
		addtimer(CALLBACK(src, PROC_REF(tower_turn)), RADAR_SWEEP)
	return TRUE

/// Switches the console off and releases its power, telling nearby players the reason.
/obj/structure/control_tower/proc/switch_off(mob/user, reason)
	if (!on)
		return
	on = FALSE
	var/list/running_now = control_towers()
	running_now -= src
	tower_shut()
	powerneeded = 0
	draw_cable_power()
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."))
	else if (reason)
		visible_message(SPAN_WARNING(reason))

// Once a sweep: power, then the picture for whoever has it open.
/// Runs one turn of the console, shutting it down if power fails.
/obj/structure/control_tower/proc/tower_turn()
	if (QDELETED(src) || !on)
		running = FALSE
		return
	if (!tower_powered())
		running = FALSE
		switch_off(null, "\The [src] goes dark: the power has failed.")
		return
	turns++
	tower_push()
	addtimer(CALLBACK(src, PROC_REF(tower_turn)), RADAR_SWEEP)

/////////////////////////////////////////////////////////////////////////////
// The picture

/// Returns the running radar stations of this console's land.
/obj/structure/control_tower/proc/tower_stations()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/obj/structure/radar_station/S in radar_stations())
		if (QDELETED(S) || !S.on)
			continue
		var/turf/mast = get_turf(S)
		if (mast && mast.z == here.z)
			. += S

// Each contact with the station that has the longest track of it:
// aircraft = list(station, track from that station's mast).
/// Returns the aircraft on the picture, each with the station that tracks it best.
/obj/structure/control_tower/proc/tower_tracked(list/stations)
	. = list()
	for (var/obj/structure/radar_station/S in stations)
		if (!S.scope_tracks || !S.scope_seen)
			continue
		for (var/obj/structure/vehicleparts/axis/aircraft/A in S.scope_tracks)
			var/list/track = S.scope_tracks[A]
			if (QDELETED(A) || !track || track.len < 2 || !S.scope_seen[A])
				continue
			var/list/had = .[A]
			var/list/had_track = had ? had[2] : null
			if (!had_track || track.len > had_track.len)
				.[A] = list(S, track)

/// Returns TRUE when aircraft A is on this console's picture.
/obj/structure/control_tower/proc/tower_sees(obj/structure/vehicleparts/axis/aircraft/A)
	if (!on || !A)
		return FALSE
	var/list/tracked = tower_tracked(tower_stations())
	return !!tracked[A]

// What a transponder tells the tower of where she is bound.
/// Returns the runway aircraft A is bound for as text, or "".
/obj/structure/control_tower/proc/tower_plan(obj/structure/vehicleparts/axis/aircraft/A)
	if (A.flight_plan)
		return A.flight_plan["to"] == flight_plan_here() ? "[A.flight_plan["runway"]]" : "[A.flight_plan["runway"]], [A.flight_plan["place"]]"
	if (A.ils_coupled)
		var/datum/ils_approach/P = A.ils_tuned_approach()
		if (P)
			return P.approach_name()
	return ""

// Each contact as the station's scope lists it (radar_scope.dm), in the
// land's own tiles, then: 10 = the key the page calls her by, 11 = where she
// is bound, 12 = what her autopilot is doing, 13 = her pilot's last answer.
/// Returns the contacts the picture draws for a reader of the given party.
/obj/structure/control_tower/proc/tower_contacts(list/stations, party)
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/list/tracked = tower_tracked(stations)
	for (var/obj/structure/vehicleparts/axis/aircraft/A in tracked)
		var/list/best = tracked[A]
		var/obj/structure/radar_station/S = best[1]
		var/list/from_mast = best[2]
		var/turf/mast = get_turf(S)
		var/list/seen = S.scope_seen[A]
		if (!mast || !seen)
			continue
		var/list/track = list()
		for (var/i = 1, i < from_mast.len, i += 2)
			track += from_mast[i] + mast.x
			track += from_mast[i + 1] + mast.y
		var/x = track[track.len - 1]
		var/y = track[track.len]
		var/list/reply = seen[3]
		var/datum/craft/vehicle/C = A.craft
		var/ours = (reply && party && C && !QDELETED(C) && C.register && C.register.party == party) ? 1 : 0
		var/plan = reply ? tower_plan(A) : ""
		var/doing = reply ? A.mfd_autopilot_status() : ""
		if (doing == "OFF")
			doing = ""
		var/readout = S.radar_readout(reply ? sea_contact_name(A, party) : "unidentified aircraft", max(abs(x - here.x), abs(y - here.y)), submarine_bearing(here, locate(x, y, here.z)), seen[1], seen[2], reply)
		if (plan)
			readout += " Bound for [plan]."
		var/answer = tower_replies ? tower_replies[A] : null
		. += list(list(x, y, seen[1], reply ? seen[2] : 0, reply ? sea_contact_name(A, null) : "", ours, readout, track, reply, "\ref[A]", plan, doing, answer || ""))

// How the picture covers the land: list(tiles a terrain cell, cells east,
// cells north, canvas pixels a tile).
/// Returns the scale of this console's picture.
/obj/structure/control_tower/proc/tower_scale()
	var/longest = max(world.maxx, world.maxy, 1)
	var/step = max(1, -round(-longest / TOWER_PICTURE_CELLS))
	return list(step, -round(-world.maxx / step), -round(-world.maxy / step), min(TOWER_TILE_PX, TOWER_PICTURE_PX / longest))

// The ground of the whole land, one cartography character per cell, rows from
// the south. Buildings and floors read as open ground, as on a station's scope.
/// Returns the terrain text of the land, sampling it when it is stale.
/obj/structure/control_tower/proc/tower_terrain_text()
	var/turf/here = get_turf(src)
	if (!here)
		return ""
	if (tower_terrain && turns - tower_terrain[2] < TOWER_TERRAIN_TURNS && tower_terrain[3] == here.z)
		return tower_terrain[1]
	var/list/scale = tower_scale()
	var/step = scale[1]
	var/list/chars = list()
	var/z0 = here.z
	for (var/cy = 0 to scale[3] - 1)
		for (var/cx = 0 to scale[2] - 1)
			var/c = cartography_terrain(locate(min(world.maxx, 1 + cx * step + round(step / 2)), min(world.maxy, 1 + cy * step + round(step / 2)), z0))
			chars += c == "b" ? "d" : c
		CHECK_TICK
	tower_terrain = list(jointext(chars, ""), turns, z0)
	return tower_terrain[1]

// Every runway and powered ILS beam of the land, in radar cover or not, as a
// station's scope lists them (radar_scope.dm) but in the land's own tiles.
/// Returns list(runways, beams) of the land in its own tiles.
/obj/structure/control_tower/proc/tower_strips()
	var/list/runways = list()
	var/list/beams = list()
	var/turf/here = get_turf(src)
	if (here)
		for (var/datum/ils_approach/runway/A in aircraft_runway_approaches())
			if (A.z != here.z)
				continue
			var/list/far_end = A.world_coords(1, 0)
			var/list/threshold = A.world_coords(A.length, 0)
			runways += list(list(far_end[1], far_end[2], threshold[1], threshold[2], A.width, aircraft_runway_number(A.landing_dir())))
		for (var/obj/structure/ils/localizer/L in ils_stations)
			if (QDELETED(L) || L.z != here.z || !L.ils_powered())
				continue
			var/list/step = aircraft_dir_steps(L.dir)
			beams += list(list(L.x, L.y, L.x + step[1] * ILS_APPROACH_RANGE, L.y + step[2] * ILS_APPROACH_RANGE, L.approach_name()))
	return list(runways, beams)

// c = contacts, r = runways, i = ILS beams, a = a linked station's alarm lamp
// is lit, m = the masts of the linked stations, o = the console's own tile.
/// Returns the picture for reader H as a list ready for JSON.
/obj/structure/control_tower/proc/tower_data(mob/living/human/H, list/stations, list/strips)
	if (!stations)
		stations = tower_stations()
	if (!strips)
		strips = tower_strips()
	var/list/masts = list()
	var/alarm = 0
	for (var/obj/structure/radar_station/S in stations)
		var/turf/mast = get_turf(S)
		masts += list(list(mast.x, mast.y))
		if (S.alarm > 0)
			alarm = 1
	var/turf/here = get_turf(src)
	return list("c" = tower_contacts(stations, tower_party(H)), "r" = strips[1], "i" = strips[2], "a" = alarm, "m" = masts, "o" = here ? list(here.x, here.y) : null)

// The party whose craft are marked as ours: the reader's faction.
/// Returns the party H belongs to, or null.
/obj/structure/control_tower/proc/tower_party(mob/living/human/H)
	return istype(H) ? party_train_party_of(H) : null

/// Returns the name of this console's picture window.
/obj/structure/control_tower/proc/tower_window()
	var/id = "\ref[src]"
	return "towerscope[copytext(id, 2, length(id))]"

/// Returns TRUE while H can work the console: beside it while it runs and able to act.
/obj/structure/control_tower/proc/tower_readable(mob/living/human/H)
	return on && istype(H) && H.client && !H.incapacitated() && H.Adjacent(src)

/// Returns the HTML page of the picture for reader H.
/obj/structure/control_tower/proc/tower_page(mob/living/human/H, terrain)
	var/list/scale = tower_scale()
	var/list/view = list("x0" = 1, "y0" = 1, "nx" = scale[2], "ny" = scale[3], "st" = scale[1], "k" = scale[4], "r" = RADAR_RANGE, "t" = 1)
	var/list/buttons = list()
	var/list/calls = tower_calls()
	for (var/id in calls)
		var/list/entry = calls[id]
		buttons += list(list(id, entry[1]))
	return radar_scope_page("Control tower", "\ref[src]", view, terrain, tower_data(H), buttons)

/// Opens the picture window for H.
/obj/structure/control_tower/proc/tower_open(mob/living/human/H)
	if (!tower_readable(H))
		return FALSE
	var/terrain = tower_terrain_text()
	// A cold terrain sample may yield.
	if (QDELETED(src) || !tower_readable(H))
		return FALSE
	LAZYINITLIST(tower_viewers)
	tower_viewers |= H
	var/list/scale = tower_scale()
	var/wide = max(620, round(scale[2] * scale[1] * scale[4]))
	var/tall = round(scale[3] * scale[1] * scale[4])
	show_browse(H, tower_page(H, terrain), "window=[tower_window()];size=[wide + 36]x[min(tall + 330, 900)]")
	onclose(H, tower_window(), src)
	return TRUE

// Sends the picture to everyone still at the console and closes it for anyone
// who walked off.
/// Updates the picture window of every reader.
/obj/structure/control_tower/proc/tower_push()
	if (!tower_viewers || !tower_viewers.len)
		return
	var/list/stations = tower_stations()
	var/list/strips = tower_strips()
	for (var/mob/living/human/H in tower_viewers.Copy())
		if (!tower_readable(H))
			tower_viewers -= H
			if (H && H.client)
				show_browse(H, null, "window=[tower_window()]")
			continue
		H << output(list2params(list("\ref[src]", json_encode(tower_data(H, stations, strips)))), "[tower_window()].browser:upd")

/// Closes every open picture window and forgets the answers.
/obj/structure/control_tower/proc/tower_shut()
	tower_replies = null
	tower_runs++
	if (tower_viewers)
		for (var/mob/living/human/H in tower_viewers)
			if (H.client)
				show_browse(H, null, "window=[tower_window()]")
	tower_viewers = null

/////////////////////////////////////////////////////////////////////////////
// Calls

// id = list(button label, what the tower says after her name). "land" names
// the runway picked on the page when there is one.
/// Returns the calls a tower can make.
/proc/tower_calls()
	var/static/list/calls
	if (!calls)
		calls = list(
			"land" = list("Cleared to land", "cleared to land"),
			"around" = list("Go around", "go around"),
			"hold" = list("Hold", "hold: circle where you are"),
			"climb" = list("Climb", "climb"),
			"descend" = list("Descend", "descend"),
			"north" = list("Turn north", "turn north"),
			"east" = list("Turn east", "turn east"),
			"south" = list("Turn south", "turn south"),
			"west" = list("Turn west", "turn west"),
			"say" = list("Say intentions", "say your intentions"),
			"leave" = list("Leave airspace", "leave this airspace"))
	return calls

/// Returns the names of the runways and ILS approaches a call can name.
/obj/structure/control_tower/proc/tower_runway_names()
	. = list()
	var/list/strips = tower_strips()
	for (var/list/beam in strips[2])
		. |= "[beam[5]]"
	for (var/list/runway in strips[1])
		. |= "RWY [runway[6]]"

/// Sends call id from H at the console. Returns a refusal text or null.
/obj/structure/control_tower/proc/tower_call(mob/living/human/H, id, key, runway)
	if (!tower_readable(H))
		return "You must stand at the running console."
	return tower_send(id, key, runway, "[H]")

// key is the page's name for the aircraft: only one on the picture answers.
// who is the caller as the people at the console see them named.
/// Sends call id to the aircraft the page knows as key. Returns a refusal text or null.
/obj/structure/control_tower/proc/tower_send(id, key, runway, who)
	if (!on)
		return "The console is off."
	var/list/entry = tower_calls()[id]
	if (!entry)
		return "The set has no such call."
	if (call_wait)
		return "Let the last call finish first."
	var/obj/structure/vehicleparts/axis/aircraft/A = null
	var/list/tracked = tower_tracked(tower_stations())
	for (var/obj/structure/vehicleparts/axis/aircraft/X in tracked)
		if ("\ref[X]" == key)
			A = X
			break
	if (!A)
		return "That aircraft has left the picture."
	if (!A.transponder())
		return "She carries no transponder: there is no name to call her by."
	var/words = entry[2]
	if (id == "land" && runway && (runway in tower_runway_names()))
		words = "cleared to land, [runway]"
	A.tower_hail(src, words)
	if (tower_replies)
		tower_replies -= A
	call_wait = TRUE
	addtimer(CALLBACK(src, PROC_REF(tower_call_done)), TOWER_CALL_PAUSE)
	tower_tell("[who || "Someone"] calls on the tower set: \"[A.tower_call]\"")
	tower_push()
	return null

/// Lets the console call again.
/obj/structure/control_tower/proc/tower_call_done()
	call_wait = FALSE

// Her pilot's answer, from the TRAFFIC page.
/// Takes aircraft A's answer to this tower.
/obj/structure/control_tower/proc/tower_hear(obj/structure/vehicleparts/axis/aircraft/A, words)
	if (!on || !A)
		return
	LAZYINITLIST(tower_replies)
	tower_replies[A] = words
	tower_tell("The tower set crackles: \"[capitalize(sea_contact_name(A, null))]: [words].\"")
	tower_push()

/// Tells everyone at the console a line.
/obj/structure/control_tower/proc/tower_tell(text)
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/mob/living/human/H in view(2, here))
		to_chat(H, SPAN_NOTICE(text))

/obj/structure/control_tower/Topic(href, href_list)
	if (href_list["close"])
		if (tower_viewers)
			tower_viewers -= usr
		return
	if (href_list["call"])
		var/why = tower_call(usr, href_list["call"], href_list["to"], href_list["rw"])
		if (why)
			to_chat(usr, SPAN_WARNING(why))
		return
	return ..()

/obj/structure/control_tower/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (!on)
		switch_on(H)
		return
	var/choice = player_input(H, "The scope is lit.", "[src]", null, "anything", list("Watch the picture", "Switch off"), TRUE)
	if (!choice || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return
	if (choice == "Switch off")
		switch_off(H)
		return
	tower_open(H)

/obj/structure/control_tower/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (on)
			to_chat(user, SPAN_WARNING("Switch it off first."))
			return
		toggle_anchor(user)
		return
	return ..()

/obj/structure/control_tower/examine(mob/user)
	..()
	var/linked = length(tower_stations())
	to_chat(user, SPAN_NOTICE("It is [on ? "on, drawing [TOWER_POWER] power, with [linked] radar [linked == 1 ? "station" : "stations"] linked" : "off"][anchored ? "" : " and not bolted down"]."))

#undef TOWER_POWER
#undef TOWER_CALL_PAUSE
#undef TOWER_PICTURE_PX
#undef TOWER_TILE_PX
#undef TOWER_PICTURE_CELLS
#undef TOWER_TERRAIN_TURNS
