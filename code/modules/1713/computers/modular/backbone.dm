// Backbone router (2026): private tunnels over a shared fibre trunk.
//
// A backbone router stands on an access network's cable and faces the fibre of
// a trunk network, like a router faces the network it bridges. Unlike a router
// it never joins its access network to the trunk itself. It carries a tunnel:
// every access network behind a working backbone router with the same tunnel
// label on the same trunk reaches the others, and nothing else on the trunk.
// So two factions can share one trunk and see only their own machines, and
// whoever holds the trunk can cut a tunnel by unfastening its router.
//
// This is the label-switched era of the network plan: traffic follows a label
// across a shared core instead of being routed hop by hop. Nothing ticks:
// tunnel peers are found when a machine reaches across (computer_lan_reach),
// and the router's hostname filter applies to its tunnel as to a router.
/obj/structure/data_router/backbone
	name = "backbone router"
	desc = "A tall rack with a fibre patch panel. Stand it on your network's cable, face it at a fibre trunk and set a tunnel label: networks behind backbone routers with the same label on that trunk reach each other, and nothing else on it."
	icon = 'icons/obj/network_routing.dmi'
	icon_state = "backbone_router_off"
	// The tunnel label this router carries; empty carries nothing.
	var/tunnel = ""

/// Returns TRUE when the router faces fibre cable on the trunk side.
/obj/structure/data_router/backbone/proc/on_fibre()
	return istype(cable_b(), /obj/structure/data_lan_cable/fibre)

/obj/structure/data_router/backbone/working()
	return ..() && on_fibre() && tunnel != ""

/obj/structure/data_router/backbone/update_icon()
	icon_state = working() ? "backbone_router" : "backbone_router_off"

// A backbone router never joins its two sides directly.
/obj/structure/data_router/backbone/other_side(datum/data_network/N)
	return null

/// Returns the networks behind the other working backbone routers on this one's trunk that carry its tunnel, reached from access network N.
/obj/structure/data_router/backbone/proc/tunnel_peers(datum/data_network/N, from_host)
	. = list()
	if (!working() || !passes(from_host))
		return
	var/datum/data_network/access = computer_lan_network(cable_a())
	var/datum/data_network/trunk = computer_lan_network(cable_b())
	// The trunk side carries nothing out: its own machines never enter a tunnel.
	if (!access || !trunk || access == trunk || N != access || trunk.overloaded())
		return
	for (var/obj/structure/data_router/backbone/B in trunk.routers)
		if (B == src || QDELETED(B) || B.tunnel != tunnel || !B.working() || !B.passes(from_host))
			continue
		if (computer_lan_network(B.cable_b()) != trunk)
			continue
		var/datum/data_network/far = computer_lan_network(B.cable_a())
		if (far && far != access && far != trunk)
			. |= far

/// Sets the tunnel label from typed text and returns what it says now.
/obj/structure/data_router/backbone/proc/set_tunnel(text)
	tunnel = copytext(computer_clean_hostname(text), 1, COMPUTER_TUNNEL_MAX + 1)
	computer_lan_changed()
	update_icon()
	return tunnel != "" ? "\The [src] now carries tunnel [tunnel]." : "\The [src] now carries no tunnel."

/obj/structure/data_router/backbone/examine(mob/user)
	..()
	to_chat(user, tunnel != "" ? "It carries tunnel [tunnel]." : "It carries no tunnel. Alt-click it to set one.")
	if (!on_fibre())
		to_chat(user, "It must face fibre data cable on the trunk side.")

/obj/structure/data_router/backbone/AltClick(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return ..()
	var/text = player_input(H, "Tunnel label: networks behind backbone routers with the same label on this trunk reach each other. Leave it empty to carry none.", name, tunnel, "text", null, TRUE)
	if (isnull(text) || !H.Adjacent(src) || H.stat != CONSCIOUS)
		return
	to_chat(H, set_tunnel(text))
