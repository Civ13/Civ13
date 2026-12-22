// Part groups and the lever board (vehicle circuits, step 1).
//
// A part group is a named set of a vehicle's parts that one control works
// together: "doors", "lamps", "bell". A part joins a group by carrying an
// entry "group|function" in its vehicle_groups list, so groups stay with the
// parts, cost nothing until a control works them, and need no table of their
// own. The function says which of a part's jobs the group works: a frame can
// be in "doors" for its door and in "lamps" for its headlight.
//
// Controls:
// - The lever board, on any tile of the vehicle, is where groups are set up and
//   worked by hand. It also joins the vehicle's cables to the seats, so crew
//   buttons work only while a lever board is aboard.
// - Crew action buttons: each seat carries up to six group names in
//   vehicle_buttons, and whoever sits there gets a button for each.
// Later panels (cam drum, relay panel, circuit shell) call vehicle_group_work()
// the same way.
//
// Working a group: if any of its parts is on (open, lit), every part goes off;
// otherwise every part goes on. Parts with no on or off (a bell) are worked
// each time. Locked doors stay shut, as with a cord.

#define VEHICLE_GROUP_MAX 8
#define VEHICLE_SEAT_BUTTONS 6
#define VEHICLE_GROUP_NAME_LEN 20

/obj/structure
	var/list/vehicle_groups = null // "group|function" entries: the vehicle part groups this part is in

/obj/structure/bed/chair
	var/list/vehicle_buttons = null // group names this seat's occupant has buttons for
	var/tmp/list/vehicle_button_actions = null

/obj/structure/vehicleparts/frame
	var/headlight_switched_off = FALSE

// ---- what a part can do in a group ----------------------------------------------------

/// Returns this part's group functions as function = label, such as door = "door".
/obj/structure/proc/vehicle_group_functions()
	if (mechanism_actuatable(src))
		return list("work" = "[name]")
	return list()

/// Returns TRUE when the part's function is on (open, lit), FALSE when off, or null when it has no on or off.
/obj/structure/proc/vehicle_group_state(function)
	if (istype(src, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = src
		return D.state ? TRUE : FALSE
	// The cord-worked machines with a held position (mechanisms.dm), so a group
	// set on or off sets them instead of swapping them.
	if (istype(src, /obj/structure/mechanism_relay))
		var/obj/structure/mechanism_relay/R = src
		return R.closed ? TRUE : FALSE
	if (istype(src, /obj/structure/sluice_gate))
		var/obj/structure/sluice_gate/G = src
		return G.open ? TRUE : FALSE
	if (istype(src, /obj/structure/workshop_machine/hopper))
		var/obj/structure/workshop_machine/hopper/H = src
		return H.gate_shut ? FALSE : TRUE
	if (istype(src, /obj/structure/workshop_machine/transmission/line_shaft/clutch))
		var/obj/structure/workshop_machine/transmission/line_shaft/clutch/C = src
		return C.engaged ? TRUE : FALSE
	if (istype(src, /obj/structure/workshop_machine/mover/counterweight))
		var/obj/structure/workshop_machine/mover/counterweight/W = src
		return W.released ? TRUE : FALSE
	if (istype(src, /obj/structure/workshop_machine/mover/windmill))
		var/obj/structure/workshop_machine/mover/windmill/M = src
		return M.braked ? TRUE : FALSE
	if (istype(src, /obj/structure/castle_trapdoor))
		var/obj/structure/castle_trapdoor/T = src
		return T.open ? TRUE : FALSE
	return null

/// Sets the part's function on or off (null works it once). Returns TRUE when it changed.
/obj/structure/proc/vehicle_group_apply(function, on)
	return mechanism_actuate(src, on)

/obj/structure/vehicleparts/frame/vehicle_group_functions()
	. = list()
	if (has_hand_door())
		.["door"] = "door"
	if (headlight > 0)
		.["lamp"] = "headlight"

/obj/structure/vehicleparts/frame/vehicle_group_state(function)
	switch (function)
		if ("door")
			return doors_open() ? TRUE : FALSE
		if ("lamp")
			return headlight_switched_off ? FALSE : TRUE
	return null

/obj/structure/vehicleparts/frame/vehicle_group_apply(function, on)
	switch (function)
		if ("door")
			if (!has_hand_door() || isnull(on) || (doors_open() ? TRUE : FALSE) == (on ? TRUE : FALSE))
				return FALSE
			if (door_held())
				return FALSE
			if (on && doors_locked())
				playsound(get_turf(src), 'sound/machines/door_locked.ogg', 40, TRUE)
				return FALSE
			set_doors_open(on)
			playsound(get_turf(src), 'sound/effects/lever.ogg', 30, TRUE)
			return TRUE
		if ("lamp")
			if (headlight <= 0 || isnull(on) || headlight_switched_off == !on)
				return FALSE
			headlight_switched_off = !on
			if (axis)
				axis.refresh_headlights()
			return TRUE
	return FALSE

// ---- membership -------------------------------------------------------------------------

/// Returns TRUE when this part's function is in group name.
/obj/structure/proc/in_vehicle_group(name, function)
	return vehicle_groups && ("[name]|[function]" in vehicle_groups)

/// Puts this part's function in group name, or takes it out. Returns TRUE when it is in afterwards.
/obj/structure/proc/toggle_vehicle_group(name, function)
	var/entry = "[name]|[function]"
	if (vehicle_groups && (entry in vehicle_groups))
		vehicle_groups -= entry
		if (!vehicle_groups.len)
			vehicle_groups = null
		return FALSE
	LAZYADD(vehicle_groups, entry)
	return TRUE

// ---- the vehicle's side ----------------------------------------------------------------

/// Returns every structure on this vehicle's frame tiles, frames included, once each.
/obj/structure/vehicleparts/axis/proc/vehicle_structures()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T)
			continue
		for (var/obj/structure/S in T) // any storey: vehicle_ground_leaves() checks the storey
			if (!vehicle_ground_leaves(S, T, src))
				. |= S

/// Returns list(part, function) pairs for every part function aboard that a group can work.
/obj/structure/vehicleparts/axis/proc/vehicle_group_candidates()
	. = list()
	for (var/obj/structure/S in vehicle_structures())
		var/list/functions = S.vehicle_group_functions()
		for (var/function in functions)
			. += list(list(S, function))

/// Returns list(part, function) pairs for the parts in group name.
/obj/structure/vehicleparts/axis/proc/vehicle_group_members(name)
	. = list()
	for (var/list/pair in vehicle_group_candidates())
		var/obj/structure/S = pair[1]
		if (S.in_vehicle_group(name, pair[2]))
			. += list(pair)

/// Returns the names of this vehicle's part groups, sorted.
/obj/structure/vehicleparts/axis/proc/vehicle_group_names()
	var/list/names = list()
	for (var/obj/structure/S in vehicle_structures())
		for (var/entry in S.vehicle_groups)
			var/cut = findtext(entry, "|")
			if (cut)
				names |= copytext(entry, 1, cut)
	return sortList(names)

/// Returns the lever board or later panel aboard that joins the controls to the parts, or null.
/obj/structure/vehicleparts/axis/proc/vehicle_control_panel()
	for (var/obj/structure/vehicle_lever_board/B in vehicle_structures())
		return B
	return null

/// Works every part in group name. Returns the number of parts that moved.
/obj/structure/vehicleparts/axis/proc/vehicle_group_work(name, mob/user)
	var/list/members = vehicle_group_members(name)
	if (!members.len)
		return 0
	var/any_on = FALSE
	for (var/list/pair in members)
		var/obj/structure/S = pair[1]
		if (S.vehicle_group_state(pair[2]) == TRUE)
			any_on = TRUE
			break
	. = 0
	for (var/list/pair in members)
		var/obj/structure/S = pair[1]
		var/stateful = !isnull(S.vehicle_group_state(pair[2]))
		if (S.vehicle_group_apply(pair[2], stateful ? !any_on : null))
			.++

/// Turns every part in group name on (TRUE) or off (FALSE); parts with no on or off are worked when on is TRUE. Returns the number that moved.
/obj/structure/vehicleparts/axis/proc/vehicle_group_set(name, on)
	. = 0
	for (var/list/pair in vehicle_group_members(name))
		var/obj/structure/S = pair[1]
		if (isnull(S.vehicle_group_state(pair[2])))
			if (on && S.vehicle_group_apply(pair[2], null))
				.++
		else if (S.vehicle_group_apply(pair[2], on ? TRUE : FALSE))
			.++

// ---- the lever board -------------------------------------------------------------------

/obj/structure/vehicle_lever_board
	name = "lever board"
	desc = "A row of levers on a board, each with cables run to the vehicle's doors, lamps and bells. Set up which parts each lever works, and give seats buttons for them. It must stand on the vehicle."
	icon = 'icons/obj/mechanisms.dmi'
	icon_state = "lever"
	anchored = TRUE
	density = FALSE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/next_pull = 0

/obj/structure/vehicle_lever_board/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user) || user.incapacitated())
		return ..()
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(src))
	if (!A)
		to_chat(user, SPAN_WARNING("\The [src] works nothing until it stands on a vehicle."))
		return
	// Crew always may; a stranger only while an owner is in the world (vehicle_papers.dm).
	var/refusal = vehicle_fitting_refusal(src, user)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return
	var/list/options = list()
	for (var/name in A.vehicle_group_names())
		var/list/members = A.vehicle_group_members(name)
		options += list(picker_option("Throw: [name]", "Works [members.len] part\s.", src, null, FALSE, "work:[name]"))
	options += list(picker_option("Set up a group", "Add parts aboard to a lever, or take them off it.", src, null, FALSE, "setup"))
	options += list(picker_option("Seat buttons", "Choose which levers a seat's occupant gets a button for.", /obj/structure/bed/chair, null, FALSE, "seats"))
	options += panel_options(A)
	var/choice = pick_option(user, "Which lever?", "[name]", options)
	if (!choice || QDELETED(src) || !Adjacent(user) || user.incapacitated() || vehicle_axis_at(get_turf(src)) != A)
		return
	if (choice == "setup")
		lever_board_setup(A, user)
	else if (choice == "seats")
		lever_board_seats(A, user)
	else if (copytext(choice, 1, 6) == "work:")
		throw_group(A, copytext(choice, 6), user)
	else
		panel_choice(A, choice, user)

// Panels built on the lever board (vehicle_panels.dm) add their own entries.
/// Returns extra picker rows this panel offers on vehicle A.
/obj/structure/vehicle_lever_board/proc/panel_options(obj/structure/vehicleparts/axis/A)
	return list()

/// Handles a picked extra row of this panel.
/obj/structure/vehicle_lever_board/proc/panel_choice(obj/structure/vehicleparts/axis/A, choice, mob/user)
	return

/// Has user throw the lever for group name on vehicle A. Returns the number of parts that moved.
/obj/structure/vehicle_lever_board/proc/throw_group(obj/structure/vehicleparts/axis/A, name, mob/user)
	if (world.time < next_pull)
		return 0
	next_pull = world.time + 10
	playsound(get_turf(src), 'sound/effects/lever.ogg', 40, TRUE)
	. = A.vehicle_group_work(name, user)
	if (user)
		to_chat(user, . ? SPAN_NOTICE("You throw the [name] lever.") : SPAN_WARNING("You throw the [name] lever, but nothing moves."))

/// Lets user add parts to or take them off a group on vehicle A.
/obj/structure/vehicle_lever_board/proc/lever_board_setup(obj/structure/vehicleparts/axis/A, mob/user)
	var/list/names = A.vehicle_group_names()
	var/list/options = list()
	for (var/name in names)
		options += list(picker_option(name, "Change which parts this lever works.", src, null, FALSE, name))
	options += list(picker_option("New lever", "Name a new lever.", src, null, names.len >= VEHICLE_GROUP_MAX, "new"))
	var/name = pick_option(user, "Which lever?", "Set up a group", options)
	if (!name)
		return
	if (name == "new")
		name = player_input(user, "Name the lever (such as doors, lamps or bell):", "New lever", null, "text", null, TRUE)
		name = trim(copytext(sanitize("[name]"), 1, VEHICLE_GROUP_NAME_LEN + 1))
		name = replacetext(name, "|", "")
		if (!name)
			return
	var/list/parts = list()
	for (var/list/pair in A.vehicle_group_candidates())
		var/obj/structure/S = pair[1]
		var/list/functions = S.vehicle_group_functions()
		var/in_group = S.in_vehicle_group(name, pair[2])
		var/where = mechanism_offset_words(src, get_turf(S))
		parts += list(picker_option("[functions[pair[2]]] ([where])", in_group ? "On this lever. Pick it to take it off." : "Not on this lever. Pick it to add it.", S, null, FALSE, pair))
	if (!parts.len)
		to_chat(user, SPAN_WARNING("Nothing aboard can be worked from a lever."))
		return
	var/list/picked = pick_option(user, "Which part should the [name] lever work?", "Set up a group", parts)
	if (!islist(picked) || QDELETED(src) || !Adjacent(user) || vehicle_axis_at(get_turf(src)) != A)
		return
	var/obj/structure/S = picked[1]
	if (QDELETED(S) || vehicle_axis_at(get_turf(S)) != A)
		return
	var/now_in = S.toggle_vehicle_group(name, picked[2])
	to_chat(user, SPAN_NOTICE("You [now_in ? "run a cable from the [name] lever to" : "unhook the [name] lever from"] \the [S]."))

/// Lets user choose which levers a seat aboard vehicle A has buttons for.
/obj/structure/vehicle_lever_board/proc/lever_board_seats(obj/structure/vehicleparts/axis/A, mob/user)
	var/list/seats = list()
	for (var/obj/structure/bed/chair/C in A.vehicle_structures())
		seats += list(picker_option("[C.name] ([mechanism_offset_words(src, get_turf(C))])", "[length(C.vehicle_buttons)] button\s: [length(C.vehicle_buttons) ? jointext(C.vehicle_buttons, ", ") : "none"].", C, null, FALSE, C))
	if (!seats.len)
		to_chat(user, SPAN_WARNING("There are no seats aboard."))
		return
	var/obj/structure/bed/chair/C = pick_option(user, "Which seat?", "Seat buttons", seats)
	if (!istype(C))
		return
	var/list/names = A.vehicle_group_names()
	if (!names.len)
		to_chat(user, SPAN_WARNING("Set up a lever first."))
		return
	var/list/options = list()
	for (var/name in names)
		var/has = C.vehicle_buttons && (name in C.vehicle_buttons)
		options += list(picker_option(name, has ? "This seat has a button for it. Pick it to take the button away." : "Pick it to give this seat a button.", src, null, !has && length(C.vehicle_buttons) >= VEHICLE_SEAT_BUTTONS, name))
	var/name = pick_option(user, "Which lever should the [C.name] have a button for?", "Seat buttons", options)
	if (!name || QDELETED(C) || QDELETED(src) || !Adjacent(user) || vehicle_axis_at(get_turf(C)) != A)
		return
	var/given = seat_toggle_button(C, name)
	to_chat(user, SPAN_NOTICE("The [C.name] [given ? "now has" : "no longer has"] a button for the [name] lever."))

/// Gives seat C a button for group name, or takes it away. Returns TRUE when it has one afterwards.
/proc/seat_toggle_button(obj/structure/bed/chair/C, name)
	if (C.vehicle_buttons && (name in C.vehicle_buttons))
		C.vehicle_buttons -= name
		if (!C.vehicle_buttons.len)
			C.vehicle_buttons = null
		. = FALSE
	else
		if (length(C.vehicle_buttons) >= VEHICLE_SEAT_BUTTONS)
			return FALSE
		LAZYADD(C.vehicle_buttons, name)
		. = TRUE
	if (C.buckled_mob)
		seat_buttons_refresh(C, C.buckled_mob, TRUE)

// ---- crew action buttons -------------------------------------------------------------

/datum/action/vehicle_group
	name = "Lever"
	action_type = AB_GENERIC
	check_flags = AB_CHECK_ALIVE | AB_CHECK_STUNNED | AB_CHECK_RESTRAINED
	button_icon_state = "default"
	var/group = null

/datum/action/vehicle_group/Trigger()
	if (!..())
		return FALSE
	var/obj/structure/bed/chair/C = owner.buckled
	if (!istype(C) || !(group in C.vehicle_buttons))
		return FALSE
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(C))
	var/obj/structure/vehicle_lever_board/B = A?.vehicle_control_panel()
	if (!B)
		to_chat(owner, SPAN_WARNING("No lever board aboard joins this button to anything."))
		return FALSE
	var/refusal = vehicle_fitting_refusal(C, owner)
	if (refusal)
		to_chat(owner, SPAN_WARNING(refusal))
		return FALSE
	return B.throw_group(A, group, owner)

// buckle_mob() and unbuckle_mob() (buckling.dm) call this for every seat.
/// Gives M the buttons of seat S when seated is TRUE, or takes them away.
/proc/seat_buttons_refresh(obj/S, mob/living/M, seated)
	var/obj/structure/bed/chair/C = S
	if (!istype(C) || !M)
		return
	for (var/datum/action/vehicle_group/old in C.vehicle_button_actions)
		old.Remove(old.owner)
		qdel(old)
	C.vehicle_button_actions = null
	if (!seated || !C.vehicle_buttons || !vehicle_axis_at(get_turf(C)))
		return
	for (var/name in C.vehicle_buttons)
		var/datum/action/vehicle_group/V = new(C)
		V.name = name
		V.group = name
		V.button.name = name
		V.Grant(M)
		LAZYADD(C.vehicle_button_actions, V)

#undef VEHICLE_GROUP_MAX
#undef VEHICLE_SEAT_BUTTONS
#undef VEHICLE_GROUP_NAME_LEN
