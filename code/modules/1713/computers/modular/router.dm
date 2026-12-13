// Router (2013): the only way to bridge two networks, so faction networks stay
// apart unless someone builds the link. It stands on one network's cable and
// faces the cable of the other; a screwdriver turns it, a wrench fastens it.
// Its filter, when set, lets only the listed hostnames through, both ways.
// Which networks a machine reaches is worked out when it is used, crossing
// at most eight networks; nothing is cached across routers and nothing ticks.
/obj/structure/data_router
	name = "network router"
	desc = "A powered box with two data ports. Stand it on one network's cable, face it at the other's and drag a power cable to it. Use it to set which hostnames may pass."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "router_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 1
	// Hostnames allowed through; null lets every hostname pass.
	var/list/allowed = null

/obj/structure/data_router/New()
	..()
	computer_lan_changed()

/obj/structure/data_router/Destroy()
	computer_lan_changed()
	return ..()

/obj/structure/data_router/after_load()
	. = ..()
	computer_lan_changed()
	update_icon()

/obj/structure/data_router/anchor_toggled()
	computer_lan_changed()
	update_icon()

/// Returns the data cable on the router's own tile, or null.
/obj/structure/data_router/proc/cable_a()
	return civ_data_lan_under(src)

/// Returns the data cable on the tile the router faces, or null.
/obj/structure/data_router/proc/cable_b()
	var/turf/T = isturf(loc) ? get_step(src, dir) : null
	return T ? civ_data_lan_at(T, storey_fitting) : null

/// Returns TRUE when the router is anchored, joined to both cables and powered.
/obj/structure/data_router/proc/working()
	return anchored && cable_a() && cable_b() && draw_cable_power()

/obj/structure/data_router/update_icon()
	icon_state = working() ? "router" : "router_off"

// The network across the router from N, or null.
/// Returns the network on the other side of the router from network N, or null.
/obj/structure/data_router/proc/other_side(datum/data_network/N)
	var/datum/data_network/A = computer_lan_network(cable_a())
	var/datum/data_network/B = computer_lan_network(cable_b())
	if (!A || !B || A == B)
		return null
	if (N == A)
		return B
	if (N == B)
		return A
	return null

/// Returns TRUE when the hostname is allowed through the router's filter.
/obj/structure/data_router/proc/passes(hostname)
	return !allowed || (hostname in allowed)

/obj/structure/data_router/examine(mob/user)
	..()
	to_chat(user, "It faces [dir2text(dir)].")
	if (!working())
		to_chat(user, "It is not working: fasten it, power it and lay data cable under it and on the tile it faces.")
	to_chat(user, allowed ? "It lets through: [english_list(allowed)]." : "It lets every hostname through.")

/obj/structure/data_router/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_router/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	if (is_tool(W, TOOL_SCREWDRIVER))
		set_dir(turn(dir, -90))
		computer_lan_changed()
		update_icon()
		to_chat(H, "You turn \the [src] to face [dir2text(dir)].")
		return
	return ..()

/obj/structure/data_router/attack_hand(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return
	var/current = allowed ? jointext(allowed, " ") : ""
	var/text = player_input(H, "Hostnames allowed through, separated by spaces. Leave it empty to let everything through.", name, current, "text", null, TRUE)
	if (isnull(text) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return
	to_chat(H, set_filter(text))
	update_icon()

// Sets the filter from typed text and returns what it says now.
/// Sets the router's allowed hostname filter from text, keeping valid unique names.
/obj/structure/data_router/proc/set_filter(text)
	var/list/names = list()
	for (var/word in splittext(replacetext("[text]", ",", " "), " "))
		var/name = computer_clean_hostname(word)
		if (length(name) >= 2 && !(name in names) && names.len < COMPUTER_ROUTER_FILTER_MAX)
			names += name
	allowed = names.len ? names : null
	return allowed ? "\The [src] now lets through only: [english_list(allowed)]." : "\The [src] now lets every hostname through."

// Every network reachable from start for a machine called from_host: network
// -> the routers, modems and dishes crossed on the way, so each far host is checked against
// every filter it passes. Bounded to COMPUTER_ROUTER_NETWORKS networks.
/// Returns the networks reachable from start by crossing routers and other bridges.
/proc/computer_lan_reach(datum/data_network/start, from_host)
	var/list/reach = list()
	reach[start] = list()
	var/list/queue = list(start)
	var/cursor = 1
	while (cursor <= queue.len)
		var/datum/data_network/N = queue[cursor++]
		for (var/obj/structure/B in N.routers + N.modems + N.dishes)
			for (var/datum/data_network/M in computer_bridge_targets(B, N, from_host))
				if ((M in reach) || M.overloaded())
					continue
				if (queue.len >= COMPUTER_ROUTER_NETWORKS)
					return reach
				var/list/path = reach[N]
				reach[M] = path + B
				queue += M
	return reach

// The networks a bridge on N carries from_host's traffic to. Routers filter
// hostnames; a modem call (modem.dm) and the satellite relay chain over a
// data dish (satellite_data.dm) carry everything.
/// Returns the networks that bridge B connects to from network N.
/proc/computer_bridge_targets(obj/structure/B, datum/data_network/N, from_host)
	. = list()
	if (QDELETED(B))
		return
	if (istype(B, /obj/structure/data_router/backbone))
		var/obj/structure/data_router/backbone/K = B
		. += K.tunnel_peers(N, from_host)
	else if (istype(B, /obj/structure/data_router))
		var/obj/structure/data_router/R = B
		if (R.working() && R.passes(from_host) && R.other_side(N))
			. += R.other_side(N)
	else if (istype(B, /obj/structure/data_modem))
		var/obj/structure/data_modem/D = B
		if (D.other_side(N))
			. += D.other_side(N)
	else if (istype(B, /obj/structure/data_microwave))
		var/obj/structure/data_microwave/W = B
		. += W.far_networks(N)
	else if (istype(B, /obj/structure/data_dish))
		var/obj/structure/data_dish/S = B
		. += S.far_networks(N)
