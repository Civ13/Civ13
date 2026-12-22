// ============================================================
// Station consoles (Station Crew maps)
// ------------------------------------------------------------
// Consoles and workstations that a station's map places ready to use
// (tests/station_crew/station_kit.py). Each one reads a system that already
// exists and keeps nothing of its own:
// - a workstation is a desktop computer with its parts fitted, so the crew
//   programs (crew_programs.dm) work from the first minute of a shift;
// - the reactor console works the nearest crewed reactor (reactor_crewed.dm);
// - the room status board lists rooms that have lost air (compartments.dm);
// - the grid console reads the cable that feeds it.
// The consoles draw their power through a distribution panel. Like any other
// machine a console finds out whether it has power when someone uses it: with
// none its screen goes dark and it does nothing.
// ============================================================

#define STATION_REACTOR_REACH 30 // tiles from a reactor console to its reactor, on any storey
#define STATION_ROOM_LOW_KPA 80 // the fire doors' own line (airlocks.dm)
#define STATION_ROOM_COLD_C 0
#define STATION_ROOMS_SHOWN 12
#define STATION_ROOM_NAMES 3 // names shown for rooms joined by open doors

// ---------------------------------------------------------------- workstation

/obj/structure/modular_computer/desktop/workstation
	name = "workstation"
	desc = "A desk computer on the station's power. Open the case with a screwdriver to reach its parts."
	icon = 'icons/obj/computers.dmi'
	icon_state = "enclave_on"
	base_icon = "enclave"
	density = FALSE
	enabled = TRUE

/obj/structure/modular_computer/desktop/workstation/on_runtime_spawn()
	..()
	new /obj/item/computer_module/processor/microprocessor(src)
	new /obj/item/computer_module/storage/hard_drive(src)

/obj/structure/modular_computer/desktop/workstation/update_icon()
	icon_state = enabled && has_power() ? "enclave_on" : "enclave"

// ---------------------------------------------------------------- consoles

/obj/structure/station_console
	name = "control console"
	desc = "A heavy terminal bolted to the deck."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	powerneeded = 1
	var/screen = "command_generic" // icon state drawn on the terminal
	var/tmp/image/screen_lit // the screen as drawn, null while dark

/obj/structure/station_console/New()
	..()
	light_screen(TRUE)

/// Lights the screen or turns it dark.
/obj/structure/station_console/proc/light_screen(on)
	if (on == !!screen_lit)
		return
	if (on)
		screen_lit = image(icon, screen)
		overlays += screen_lit
	else
		overlays -= screen_lit
		screen_lit = null

/// Returns TRUE when the console has power, and lights or darkens its screen to match.
/obj/structure/station_console/proc/has_power()
	. = draw_cable_power() ? TRUE : FALSE
	light_screen(.)

/// Returns the console's lines for user, first line first.
/obj/structure/station_console/proc/console_lines(mob/user)
	return list()

/// Shows the console to user. Returns TRUE when it has power and user can read it.
/obj/structure/station_console/proc/console_read(mob/living/user)
	if (!istype(user) || user.incapacitated() || !within_reach(user, src))
		return FALSE
	if (!has_power())
		to_chat(user, SPAN_WARNING("\The [src] has no power."))
		return FALSE
	to_chat(user, SPAN_NOTICE(jointext(console_lines(user), "<br>")))
	return TRUE

/obj/structure/station_console/attack_hand(mob/living/user)
	console_read(user)

// ---- reactor

/obj/structure/station_console/reactor
	name = "reactor console"
	desc = "Shows the reactor's gauges and works its rods, pumps and heaters from here."
	icon_state = "computer-solgov"
	screen = "rust_screen"
	var/tmp/obj/structure/reactor_core/worked // the reactor found last

/// Returns the nearest reactor a crew can run, on any storey, or null. Keeps to the one it found while that stands in reach.
/obj/structure/station_console/reactor/proc/reactor()
	if (!QDELETED(worked) && isturf(worked.loc) && worked.crewed_reactor() && get_dist(src, worked) <= STATION_REACTOR_REACH)
		return worked
	SET_WEAK(worked, null)
	var/best = STATION_REACTOR_REACH + 1
	for (var/obj/structure/reactor_core/R in range(STATION_REACTOR_REACH, src)) // any storey: rod drives stand over the core
		if (R.crewed_reactor() && get_dist(src, R) < best)
			best = get_dist(src, R)
			SET_WEAK(worked, R)
	return worked

/obj/structure/station_console/reactor/console_lines(mob/user)
	var/obj/structure/reactor_core/R = reactor()
	if (!R)
		return list("No reactor answers.")
	. = list("<b>[capitalize(R.name)]: [R.crewed_reactor_state()]</b>")
	for (var/list/G in R.crewed_reactor_gauges())
		var/line = "[G["name"]]: [G["value"]][G["unit"] ? " [G["unit"]]" : ""]"
		. += G["warn"] ? "<b>[line]</b>" : line

/obj/structure/station_console/reactor/attack_hand(mob/living/user)
	if (!console_read(user))
		return
	var/obj/structure/reactor_core/R = reactor()
	var/list/keys = R?.crewed_reactor_controls()
	if (!length(keys))
		return
	var/key = player_input(user, "Work which control?", "Reactor controls", null, "anything", keys, TRUE)
	if (!key || QDELETED(R) || user.incapacitated() || !within_reach(user, src) || !has_power())
		return
	var/why = R.crewed_reactor_order(key, user)
	to_chat(user, why ? SPAN_WARNING(why) : SPAN_NOTICE("[key]: done."))

// ---- rooms

/obj/structure/station_console/rooms
	name = "room status board"
	desc = "Lists the rooms that are losing air, short of air or freezing."
	screen = "shields-on"

// A marker names the room it stands in now, so a room keeps its name when a
// breach or a new wall changes its shape (the tile index of
// room_descriptions.dm drops rooms that are open or very large).
/// Returns room = the names the markers standing in it give it. Open doors join rooms, so one can have several.
/obj/structure/station_console/rooms/proc/room_names()
	. = list()
	for (var/obj/structure/room_description/D in room_description_markers)
		if (!length(D.room_name) || !isturf(D.loc))
			continue
		var/datum/compartment/R = compartment_get(D.loc, D.room_storey)
		if (!R)
			continue
		if (!.[R])
			.[R] = list()
		.[R] |= D.room_name

/// Returns what the board calls room C, or null for a gap in the hull that never held air. names: from room_names().
/obj/structure/station_console/rooms/proc/place_name(datum/compartment/C, list/names)
	var/list/here = names[C]
	if (here)
		if (here.len <= STATION_ROOM_NAMES)
			return jointext(here, ", ")
		return "[jointext(here, ", ", 1, STATION_ROOM_NAMES + 1)] and [here.len - STATION_ROOM_NAMES] more"
	if (!C.held_air)
		return null
	// The raiders' boat is no room of the station's (station_operatives/raider_boat.dm).
	if (raider_boat()?.is_cabin(C))
		return null
	// A part walled off from its marker, or a room built since: called after the nearest name on its storey.
	var/turf/first = C.turfs[1]
	var/obj/structure/room_description/nearest = null
	for (var/obj/structure/room_description/D in room_description_markers)
		if (!length(D.room_name) || !isturf(D.loc) || D.z != first.z || D.room_storey != C.storeys[1])
			continue
		if (!nearest || get_dist(D, first) < get_dist(nearest, first))
			nearest = D
	return nearest ? "Near [nearest.room_name]" : "Unnamed room"

/obj/structure/station_console/rooms/console_lines(mob/user)
	var/list/bad = list()
	var/list/names = null
	// Only rooms already found (the map finds them all in the lobby): reading the board never searches the station.
	for (var/datum/compartment/C in compartment_rooms())
		// A sealed room's air gets no worse unread, so only one with a fault is worked out up to now.
		if (!C.breaches && C.air.pressure_kpa() >= STATION_ROOM_LOW_KPA && C.air.temperature >= STATION_ROOM_COLD_C)
			continue
		var/datum/habitat_ledger/air = C.air()
		var/kpa = air.pressure_kpa()
		if (kpa >= STATION_ROOM_LOW_KPA && !C.breaches && air.temperature >= STATION_ROOM_COLD_C)
			continue
		if (!names)
			names = room_names()
		var/place = place_name(C, names)
		if (!place)
			continue
		if (C.breaches && kpa > 1)
			bad += "[place]: [round(kpa)] kPa, losing air"
		else if (kpa < STATION_ROOM_LOW_KPA)
			bad += "[place]: [round(kpa)] kPa"
		else
			bad += "[place]: [round(air.temperature)] C"
	if (!bad.len)
		return list("All rooms hold air.")
	. = list("<b>Rooms with a fault: [bad.len]</b>")
	. += bad.Copy(1, min(bad.len, STATION_ROOMS_SHOWN) + 1)
	if (bad.len > STATION_ROOMS_SHOWN)
		. += "and [bad.len - STATION_ROOMS_SHOWN] more"

// ---- power grid

/obj/structure/station_console/grid
	name = "grid console"
	desc = "Shows how much power the grid it is wired to can supply and how much is in use. A part of the station cut off from that grid is not counted."
	screen = "power_screen"

/obj/structure/station_console/grid/console_lines(mob/user)
	return list("Supply: [power_text(max(0, powersource.powerflow))]", "In use: [power_text(max(0, powersource.currentflow))]")

#undef STATION_REACTOR_REACH
#undef STATION_ROOM_LOW_KPA
#undef STATION_ROOM_COLD_C
#undef STATION_ROOMS_SHOWN
#undef STATION_ROOM_NAMES
