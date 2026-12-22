// Radar station (Val, 2026-11-30): early warning of aircraft, from 1943.
//
// A lattice mast with a bedspring array and an operator's cabinet, built
// with Powered Flight. Wire it to a powered cable and switch it on: while it
// runs it draws RADAR_POWER from the grid and sweeps every RADAR_SWEEP. Any
// aircraft in the air within RADAR_RANGE tiles of the mast shows on the scope
// (use the station to read it), and a new contact sets the alarm lamp and
// tells everyone standing by it. When the grid fails it switches itself off.
//
// Only `on` is saved; the sweep starts again after a load. Nothing sleeps.
//
// Reading the scope opens its picture (radar_scope.dm): the ground around the
// mast, the runways and every contact with the track it has flown.
//
// A control tower console (control_tower.dm) draws the contacts of every
// running station of its land on one picture.
//
// Only an aircraft with a transponder (aircraft_transponder.dm) gives its
// name, type, height and speed, and only then can the scope tell whose it is.
// Any other contact reads as an unidentified aircraft: where it is and which
// way it flies.
//
// In open space (the orbit region, and round maps whose vacuum surrounds a
// station) the same station shows spacecraft, pods, freighters and the
// station shuttle instead: see space_traffic/traffic_contacts.dm. It sees
// scope_range() tiles there, and gives range and closing speed where it gives
// height and speed for an aircraft.

#define RADAR_POWER 40
#define RADAR_ALARM_SWEEPS 2 // how many sweeps the lamp stays lit after a new contact

/obj/structure/radar_station
	name = "radar station"
	desc = "A lattice mast carrying a turning dipole array, with an operator's cabinet and scope at its foot. Wire it to a powered cable and switch it on to see aircraft in the air for sixty tiles around, or every craft in open space around a station."
	icon = 'icons/obj/structures/radar_station.dmi'
	icon_state = "radar_off"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/on = FALSE
	var/tmp/list/known_contacts // aircraft seen on the last sweep
	var/tmp/alarm = 0 // sweeps the alarm lamp has left to burn
	var/tmp/sweeping = FALSE

// The stations that are running. A proc with a static list, not a global:
// the world's global init proc has no room for more.
/// Returns the list of running radar stations.
/proc/radar_stations()
	var/static/list/running
	if (!running)
		running = list()
	return running

/obj/structure/radar_station/Destroy()
	on = FALSE
	var/list/running_now = radar_stations()
	running_now -= src
	known_contacts = null
	scope_shut()
	if (powersource)
		powerneeded = 0
		draw_cable_power()
	return ..()

/obj/structure/radar_station/update_icon()
	if (!on)
		icon_state = "radar_off"
	else
		icon_state = alarm > 0 ? "radar_alert" : "radar_on"

/obj/structure/radar_station/after_load()
	..()
	if (on)
		on = FALSE
		switch_on(null, TRUE)

/// Returns how many tiles the array sees each way.
/obj/structure/radar_station/proc/scope_range()
	if (orbit_world())
		return SPACE_RADAR_RANGE
	return open_space_eva() ? SPACE_RADAR_RANGE_ROUND : RADAR_RANGE

/// Returns what the array looks for, in the plural: "aircraft", or "craft" in open space.
/obj/structure/radar_station/proc/scope_quarry()
	return open_space_eva() ? "craft" : "aircraft"

// The aircraft in the air within range of the mast, by distance. In open
// space, the craft flying there.
/// Returns the list of aircraft in radar range, mapped to their distance.
/obj/structure/radar_station/proc/radar_contacts()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	for (var/obj/structure/vehicleparts/axis/aircraft/A in airborne_aircraft)
		if (QDELETED(A))
			continue
		var/turf/T = get_turf(A)
		if (!T)
			continue
		var/turf/ground = radar_ground_under(T, here.z)
		if (!ground || get_dist(ground, here) > RADAR_RANGE)
			continue
		.[A] = get_dist(ground, here)
	if (open_space_eva())
		. += space_traffic_near(here.x, here.y, here.z, scope_range())
	sortTim(., /proc/cmp_numeric_asc, TRUE)

// The tile on the radar's level under an aircraft, or null when it flies
// over some other ground.
/// Returns the turf on level z beneath turf T, or null if there is none.
/obj/structure/radar_station/proc/radar_ground_under(turf/T, z)
	var/level = T.z
	for (var/i in 1 to 4)
		if (level == z)
			return locate(T.x, T.y, z)
		level = multiz_level_below(level)
		if (!level)
			return null
	return null

/// Returns the scope text line describing contact A at the given distance for party.
/obj/structure/radar_station/proc/radar_contact_line(obj/structure/A, distance, party)
	var/closing = open_space_eva() ? space_track_closing(scope_tracks ? scope_tracks[A] : null, RADAR_SWEEP / 10) : null
	return radar_readout(radar_contact_name(A, party), distance, radar_bearing(A), A.traffic_heading(), A.traffic_high(), A.transponder_reply(), closing)

/// Returns the compass bearing of contact A from the mast.
/obj/structure/radar_station/proc/radar_bearing(obj/structure/A)
	var/turf/here = get_turf(src)
	var/list/at = A.traffic_at()
	return (here && at) ? submarine_bearing(here, locate(round(at[1]), round(at[2]), here.z)) : "somewhere"

// A contact names itself only through its transponder.
/// Returns the name the radar gives contact A for a reader of party.
/obj/structure/radar_station/proc/radar_contact_name(obj/structure/A, party)
	return A.transponder() ? A.traffic_name(party) : "unidentified [open_space_eva() ? "craft" : "aircraft"]"

// reply is the transponder's list(type, height, speed), or null without one:
// then neither height nor speed is known. closing is given in open space only,
// where the radar measures it itself: range and closing speed are all it says.
/// Returns one scope line for a contact from what the radar saw of it.
/obj/structure/radar_station/proc/radar_readout(name, distance, bearing, heading, high, list/reply, closing = null)
	var/line = "[capitalize(name)]"
	// A pod or a freighter may be called what she is.
	if (reply && !(isnum(closing) && findtext(name, reply[1])))
		line += ", [reply[1]]"
	if (isnum(closing))
		return "[line]: [distance] m [bearing], [space_closing_text(closing)]."
	line += ": [distance] tiles [bearing], heading [dir2text(heading)]"
	if (reply)
		line += ", [high ? "high" : "low"] at height [reply[2]], [reply[3]] tiles/s"
	return "[line]."

// The party whose craft are marked as ours: the reader's faction.
/// Returns the party H belongs to, or null.
/obj/structure/radar_station/proc/radar_party(mob/living/human/H)
	return istype(H) ? party_train_party_of(H) : null

/// Returns the text of what the radar scope shows to H.
/obj/structure/radar_station/proc/scope_text(mob/living/human/H)
	var/list/contacts = radar_contacts()
	if (!contacts.len)
		return "The scope is clear: no [scope_quarry()] within [scope_range()] tiles."
	var/list/lines = list("[capitalize(scope_quarry())] within [scope_range()] tiles:")
	for (var/obj/structure/A in contacts)
		lines += radar_contact_line(A, contacts[A], radar_party(H))
	return jointext(lines, "<br>")

// TRUE when the grid gave it power.
/// Returns TRUE when the radar can draw its required power from the cable.
/obj/structure/radar_station/proc/radar_powered()
	powerneeded = RADAR_POWER
	if (draw_cable_power())
		return TRUE
	powerneeded = 0
	draw_cable_power()
	return FALSE

/// Switches the radar on if it can draw power. Returns TRUE when it is on.
/obj/structure/radar_station/proc/switch_on(mob/user, quiet = FALSE)
	if (on)
		return TRUE
	if (!radar_powered())
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable with [RADAR_POWER] power to spare."))
		return FALSE
	on = TRUE
	var/list/running_now = radar_stations()
	running_now |= src
	known_contacts = list()
	var/list/contacts = radar_contacts()
	for (var/A in contacts)
		known_contacts += A
	alarm = 0
	scope_record(contacts)
	update_icon()
	if (user && !quiet)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] on. The array starts to turn."))
	if (!sweeping)
		sweeping = TRUE
		addtimer(CALLBACK(src, PROC_REF(radar_sweep)), RADAR_SWEEP)
	return TRUE

/// Switches the radar off and releases its power, telling nearby players the reason.
/obj/structure/radar_station/proc/switch_off(mob/user, reason)
	if (!on)
		return
	on = FALSE
	var/list/running_now = radar_stations()
	running_now -= src
	alarm = 0
	known_contacts = null
	scope_shut()
	powerneeded = 0
	draw_cable_power()
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."))
	else if (reason)
		visible_message(SPAN_WARNING(reason))

// One turn of the array: power, then any new contacts.
/// Runs one radar sweep, announcing new contacts and shutting down if power fails.
/obj/structure/radar_station/proc/radar_sweep()
	if (QDELETED(src) || !on)
		sweeping = FALSE
		return
	if (!radar_powered())
		sweeping = FALSE
		switch_off(null, "\The [src] winds down: the power has failed.")
		return
	var/list/contacts = radar_contacts()
	var/list/fresh = list()
	for (var/A in contacts)
		if (!(A in known_contacts))
			fresh += A
	known_contacts = list()
	for (var/A in contacts)
		known_contacts += A
	if (fresh.len)
		alarm = RADAR_ALARM_SWEEPS
		for (var/obj/structure/A in fresh)
			radar_announce(A, contacts[A])
	else if (alarm > 0)
		alarm--
	update_icon()
	scope_record(contacts)
	scope_push(contacts)
	addtimer(CALLBACK(src, PROC_REF(radar_sweep)), RADAR_SWEEP)

/// Announces contact A at the given distance to players near the radar.
/obj/structure/radar_station/proc/radar_announce(obj/structure/A, distance)
	var/turf/here = get_turf(src)
	if (!here || !A.traffic_at())
		return
	playsound(here, 'sound/machines/ping.ogg', 40, TRUE)
	for (var/mob/living/human/H in view(7, here))
		to_chat(H, SPAN_WARNING("\The [src] buzzes: new [open_space_eva() ? "contact" : "aircraft"], [radar_contact_name(A, radar_party(H))], [distance] tiles [radar_bearing(A)]."))

/obj/structure/radar_station/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (!on)
		switch_on(H)
		return
	var/choice = player_input(H, "The array is turning.", "[src]", null, "anything", list("Read the scope", "Switch off"), TRUE)
	if (!choice || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return
	if (choice == "Switch off")
		switch_off(H)
		return
	to_chat(H, SPAN_NOTICE(scope_text(H)))
	scope_open(H)

/obj/structure/radar_station/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (on)
			to_chat(user, SPAN_WARNING("Switch it off first."))
			return
		toggle_anchor(user)
		return
	return ..()

/obj/structure/radar_station/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [on ? "on, drawing [RADAR_POWER] power" : "off"][anchored ? "" : " and not bolted down"]."))

#undef RADAR_POWER
#undef RADAR_ALARM_SWEEPS
