// Modems (phase 6 of the modern computers plan): a powered box on a
// network's data cable, within two tiles of a utility pole. Each modem has a
// four-digit number. Dialling another modem whose pole is on the same run of
// telephone line opens a call, and while the call is up the two networks
// reach each other as if a router joined them, with no hostname filter.
//
// The line is checked once, when the number is dialled. A call is runtime
// only: it drops when either modem loses power, is unfastened or taken away,
// and every call drops on a save or restart. Nothing ticks.

/// Returns the table of data modems on the LAN.
/proc/computer_modems()
	return computer_lan_table("modems")

// Every pole on the run of line that start is on: poles three tiles apart in a
// row or column are wired together, and so are poles beside each other.
/// Returns the connected phone line poles reachable from start.
/proc/computer_pole_component(obj/structure/phoneline/start)
	. = list(start)
	var/cursor = 1
	while (cursor <= length(.) && length(.) < COMPUTER_POLE_MAX)
		var/obj/structure/phoneline/P = .[cursor++]
		var/list/near = list()
		for (var/turf/T in list(locate(P.x - 3, P.y, P.z), locate(P.x + 3, P.y, P.z), locate(P.x, P.y - 3, P.z), locate(P.x, P.y + 3, P.z)))
			for (var/obj/structure/phoneline/L in T) // any storey: poles link over the roofs, whatever storey they stand on
				near += L
		for (var/obj/structure/phoneline/L in range(1, P))
			near += L
		for (var/obj/structure/phoneline/L in near)
			if (!(L in .))
				. += L

/obj/structure/data_modem
	name = "modem"
	desc = "A powered box with a telephone socket. Stand it on data cable within two tiles of a utility pole and drag a power cable to it. Use it to dial another modem's number."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "modem_off"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 1
	// The modem's own four-digit number, saved.
	var/number = 0
	// The modem at the other end of the call: runtime only.
	var/tmp/obj/structure/data_modem/peer = null

/obj/structure/data_modem/New()
	..()
	var/list/modems = computer_modems()
	modems |= src

/obj/structure/data_modem/on_runtime_spawn()
	..()
	if (!number)
		number = computer_free_modem_number()

/obj/structure/data_modem/after_load()
	. = ..()
	var/list/modems = computer_modems()
	modems |= src
	update_icon()

/obj/structure/data_modem/Destroy()
	hang_up()
	var/list/modems = computer_modems()
	modems -= src
	return ..()

/obj/structure/data_modem/anchor_toggled()
	if (!anchored)
		hang_up()
	update_icon()

/obj/structure/data_modem/persistence_runtime_var(var_name)
	return var_name == "peer" || ..()

// A number no other modem has, or 0 when the four-digit range is used up.
/// Returns a modem number that no data modem uses yet.
/proc/computer_free_modem_number()
	var/list/taken = list()
	for (var/obj/structure/data_modem/D in computer_modems())
		if (D.number)
			taken["[D.number]"] = TRUE
	for (var/attempt = 1 to 20)
		var/n = rand(1000, 9999)
		if (!taken["[n]"])
			return n
	for (var/n = 1000 to 9999)
		if (!taken["[n]"])
			return n
	return 0

/// Returns TRUE when the modem is fastened on data cable and powered.
/obj/structure/data_modem/proc/working()
	return anchored && civ_data_lan_under(src) && draw_cable_power()

/// Returns a nearby phone line pole, or null.
/obj/structure/data_modem/proc/pole()
	if (!isturf(loc))
		return null
	for (var/obj/structure/phoneline/P in range(2, src))
		return P
	return null

// Whether the call is up at both ends right now.
/// Returns TRUE when this modem and its peer are both working and linked.
/obj/structure/data_modem/proc/linked()
	if (!peer || QDELETED(peer) || peer.peer != src)
		return FALSE
	return working() && peer.working()

// The network across the call from N, or null.
/// Returns the network on the far side of the call for network N, or null.
/obj/structure/data_modem/proc/other_side(datum/data_network/N)
	if (!linked() || computer_lan_network_at(loc, storey_fitting) != N)
		return null
	var/datum/data_network/M = computer_lan_network_at(peer.loc, peer.storey_fitting)
	return M != N ? M : null

/obj/structure/data_modem/update_icon()
	icon_state = linked() ? "modem_call" : (working() ? "modem" : "modem_off")

// Dials a number. Returns what the modem says.
/// Dials the modem numbered target. Returns text explaining a failure.
/obj/structure/data_modem/proc/dial(target)
	target = text2num("[target]")
	if (!working())
		return "\The [src] is not working: fasten it on data cable and power it."
	if (linked())
		return "\The [src] is already on a call. Hang up first."
	hang_up()
	if (!isnum(target) || target == number)
		return "Dial another modem's four-digit number."
	var/obj/structure/phoneline/P = pole()
	if (!P)
		return "There is no utility pole within two tiles of \the [src]."
	var/list/line = computer_pole_component(P)
	for (var/obj/structure/data_modem/D in computer_modems())
		if (D == src || QDELETED(D) || D.number != target || D.z != z)
			continue
		if (!D.working() || !(D.pole() in line))
			continue
		if (D.linked())
			return "[target] is busy."
		peer = D
		D.peer = src
		update_icon()
		D.update_icon()
		return "Connected to [target]."
	return "No modem answers at [target]."

/// Ends the current call and unlinks the peer modem.
/obj/structure/data_modem/proc/hang_up()
	var/obj/structure/data_modem/D = peer
	peer = null
	if (D && !QDELETED(D) && D.peer == src)
		D.peer = null
		D.update_icon()
	if (!QDELETED(src))
		update_icon()

/obj/structure/data_modem/examine(mob/user)
	..()
	to_chat(user, "Its number is [number ? number : "not set"].")
	if (!working())
		to_chat(user, "It is not working: fasten it on data cable and power it.")
	else if (!pole())
		to_chat(user, "There is no utility pole within two tiles.")
	else if (linked())
		to_chat(user, "It is on a call to [peer.number].")
	else
		to_chat(user, "It is ready to dial.")

/obj/structure/data_modem/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_modem/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()

/obj/structure/data_modem/attack_hand(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return
	if (linked())
		hang_up()
		to_chat(H, "You hang up \the [src].")
		return
	var/text = player_input(H, "Number to dial (four digits):", name, "", "text", null, TRUE)
	if (isnull(text) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return
	to_chat(H, dial(text))
