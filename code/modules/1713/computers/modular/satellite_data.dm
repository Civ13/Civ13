// Satellite data relays (phase 8 of the modern computers plan).
//
// A data relay satellite is launched like any other (space/satellites.dm) and
// parks over the ground station that talks to it, covering
// COMPUTER_SAT_COVERAGE tiles around that station. Two relays whose coverage
// overlaps (their stations at most twice that apart, on the same level) pass
// data to each other, so a long chain of them spans a whole land. A satellite
// data dish on a network's data cable, under a relay's coverage, joins its
// network to the network of every other dish the chain reaches. The path is
// worked out each time a machine uses the network: a relay whose link a
// raider cuts drops out of every path at once. Nothing ticks.

/obj/item/satellite/data_relay
	name = "data relay satellite"
	desc = "A transponder that passes computer data to ground dishes and to other data relays whose coverage overlaps its own. Launch several, each to its own ground station, to carry a network across the land."
	color = "#a0e8ff"
	kind = "data"

// Ground stations in this level that talk to a data relay.
/// Returns the working data satellite stations on z level z.
/proc/computer_data_relays(z)
	. = list()
	for (var/obj/structure/satellite_station/S in satellite_stations)
		if (!QDELETED(S) && isturf(S.loc) && S.z == z && ("data" in S.satellites))
			. += S

// The relays (by their stations) a dish at A can reach through the chain.
/// Returns the chain of satellite relays that connects A to others.
/proc/computer_relay_chain(atom/A)
	. = list()
	var/turf/T = get_turf(A)
	if (!T)
		return
	var/list/relays = computer_data_relays(T.z)
	for (var/obj/structure/satellite_station/S in relays)
		if (get_dist(S, T) <= COMPUTER_SAT_COVERAGE)
			. += S
	var/cursor = 1
	while (cursor <= length(.))
		var/obj/structure/satellite_station/S = .[cursor++]
		for (var/obj/structure/satellite_station/O in relays)
			if (!(O in .) && get_dist(S, O) <= COMPUTER_SAT_COVERAGE * 2)
				. += O

/obj/structure/data_dish
	name = "satellite data dish"
	desc = "A small powered dish on a stand. Stand it on data cable under a data relay satellite's coverage and drag a power cable to it: it joins this network to every other dish the relay chain reaches."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "data_dish_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2

/obj/structure/data_dish/New()
	..()
	var/list/dishes = computer_lan_table("dishes")
	dishes |= src
	computer_lan_changed()

/obj/structure/data_dish/Destroy()
	var/list/dishes = computer_lan_table("dishes")
	dishes -= src
	computer_lan_changed()
	return ..()

/obj/structure/data_dish/after_load()
	. = ..()
	var/list/dishes = computer_lan_table("dishes")
	dishes |= src
	computer_lan_changed()
	update_icon()

/obj/structure/data_dish/anchor_toggled()
	computer_lan_changed()
	update_icon()

/// Returns TRUE when the dish is anchored on data cable and powered.
/obj/structure/data_dish/proc/powered()
	return anchored && isturf(loc) && (locate(/obj/structure/data_lan_cable) in loc) && draw_cable_power()

// Other working dishes the relay chain over this one reaches.
/// Returns the other dishes linked to this one through the relay chain.
/obj/structure/data_dish/proc/linked_dishes()
	. = list()
	if (!powered())
		return
	var/list/chain = computer_relay_chain(src)
	if (!chain.len)
		return
	for (var/obj/structure/data_dish/D in computer_lan_table("dishes"))
		if (D == src || QDELETED(D) || D.z != z || !D.powered())
			continue
		for (var/obj/structure/satellite_station/S in chain)
			if (get_dist(S, D) <= COMPUTER_SAT_COVERAGE)
				. += D
				break

// The networks across the sky from N.
/// Returns the networks reachable from network N through linked dishes.
/obj/structure/data_dish/proc/far_networks(datum/data_network/N)
	. = list()
	if (computer_lan_network_at(loc) != N)
		return
	for (var/obj/structure/data_dish/D in linked_dishes())
		var/datum/data_network/M = computer_lan_network_at(D.loc)
		if (M && M != N && !(M in .))
			. += M

/obj/structure/data_dish/update_icon()
	icon_state = powered() && length(computer_relay_chain(src)) ? "data_dish" : "data_dish_off"

/obj/structure/data_dish/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_dish/attack_hand(mob/user)
	update_icon()
	examine(user)

/obj/structure/data_dish/examine(mob/user)
	..()
	if (!powered())
		to_chat(user, "It is not working: fasten it on data cable and power it.")
		return
	var/list/chain = computer_relay_chain(src)
	if (!chain.len)
		to_chat(user, "No data relay satellite covers it. One parks over the ground station it was launched to and covers [COMPUTER_SAT_COVERAGE] tiles around it.")
		return
	var/list/dishes = linked_dishes()
	to_chat(user, "It reaches [chain.len] data relay satellite\s and [dishes.len] other dish[dishes.len == 1 ? "" : "es"].")

/obj/structure/data_dish/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()
