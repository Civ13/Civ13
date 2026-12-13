// Microwave data links (1969): two dishes on masts join two networks by line of sight.
//
// A microwave link dish stands on a network's data cable, powered, and faces
// the way it points. Two working dishes on the same level within
// COMPUTER_MICROWAVE_RANGE tiles, each facing the other, link their networks
// when the beam between them clears the ground: the dish sits
// COMPUTER_MICROWAVE_MAST levels above its tile's terrain height, a storey
// it stands on lifts it one level more, and along the straight line each tile's
// terrain height plus what stands on it (a built wall one level, natural rock
// COMPUTER_MICROWAVE_ROCK) must stay below the beam. A passive reflector
// bends a link: two dishes facing the same reflector, each with a clear beam
// to it and within range in total, link through it.
//
// The link is worked out when a machine reaches across (computer_lan_reach),
// like a satellite dish, so a reflector knocked down drops the link at once.
// Nothing ticks.

/obj/structure/data_microwave
	name = "microwave link dish"
	desc = "A drum antenna on a short lattice mast. Stand it on data cable, power it and face it at another (a screwdriver turns it): with a clear line of sight between them, the two dishes join their networks."
	icon = 'icons/obj/network_routing.dmi'
	icon_state = "microwave_dish_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2

/obj/structure/data_microwave/New()
	..()
	var/list/links = computer_lan_table("microwave")
	links |= src
	computer_lan_changed()

/obj/structure/data_microwave/Destroy()
	var/list/links = computer_lan_table("microwave")
	links -= src
	computer_lan_changed()
	return ..()

/obj/structure/data_microwave/after_load()
	. = ..()
	var/list/links = computer_lan_table("microwave")
	links |= src
	computer_lan_changed()
	update_icon()

/obj/structure/data_microwave/anchor_toggled()
	computer_lan_changed()
	update_icon()

/// Returns TRUE when the dish is anchored on data cable and powered.
/obj/structure/data_microwave/proc/powered()
	return anchored && isturf(loc) && civ_data_lan_under(src) && draw_cable_power()

/// Returns TRUE when this dish points toward target: the way to it shares the dish's facing.
/obj/structure/data_microwave/proc/faces(atom/target)
	var/turf/T = get_turf(target)
	return T && T != loc && (get_dir(src, T) & dir) != 0

/// Returns the height of this dish's beam above the level's zero.
/obj/structure/data_microwave/proc/beam_height()
	return terrain_height_at(loc) + COMPUTER_MICROWAVE_MAST + max(0, storey_of_own(src))

/// Returns what stands on T toward a beam: its terrain height plus a built wall or natural rock.
/proc/computer_microwave_obstacle(turf/T)
	. = terrain_height_at(T)
	if (istype(T, /turf/wall/rockwall))
		return . + COMPUTER_MICROWAVE_ROCK
	if (istype(T, /turf/wall))
		return . + 1
	for (var/obj/covers/C in T)
		if (C.wall && C.density)
			return . + 1

/// Returns TRUE when a beam from A at height_a to B at height_b clears every tile between them.
/proc/computer_microwave_clear(turf/A, height_a, turf/B, height_b)
	if (!A || !B || A.z != B.z)
		return FALSE
	var/span = get_dist(A, B)
	if (span <= 1)
		return TRUE
	var/list/line = getline(A, B, TRUE)
	line -= B
	for (var/turf/T in line)
		var/beam = height_a + (height_b - height_a) * get_dist(A, T) / span
		if (computer_microwave_obstacle(T) >= beam)
			return FALSE
	return TRUE

/// Returns the working dish this one links to, directly or through one reflector, or null.
/obj/structure/data_microwave/proc/link_partner()
	if (!powered())
		return null
	var/list/links = computer_lan_table("microwave")
	var/obj/structure/data_microwave/best = null
	var/best_span = 0
	for (var/obj/structure/data_microwave/D in links)
		if (D == src || QDELETED(D) || D.z != z || !D.powered())
			continue
		var/span = get_dist(src, D)
		if (span > COMPUTER_MICROWAVE_RANGE || (best && span >= best_span))
			continue
		if (!faces(D) || !D.faces(src))
			continue
		if (!computer_microwave_clear(loc, beam_height(), D.loc, D.beam_height()))
			continue
		best = D
		best_span = span
	if (best)
		return best
	for (var/obj/structure/microwave_reflector/R in links)
		if (QDELETED(R) || R.z != z || !R.anchored || !isturf(R.loc))
			continue
		var/leg = get_dist(src, R)
		if (leg >= COMPUTER_MICROWAVE_RANGE || !faces(R))
			continue
		if (!computer_microwave_clear(loc, beam_height(), R.loc, R.beam_height()))
			continue
		for (var/obj/structure/data_microwave/D in links)
			if (D == src || QDELETED(D) || D.z != z || !D.powered() || !D.faces(R))
				continue
			var/span = leg + get_dist(R, D)
			if (span > COMPUTER_MICROWAVE_RANGE || (best && span >= best_span))
				continue
			if (!computer_microwave_clear(R.loc, R.beam_height(), D.loc, D.beam_height()))
				continue
			best = D
			best_span = span
	return best

// The network across the link from N.
/// Returns the networks reachable from network N through this dish's link.
/obj/structure/data_microwave/proc/far_networks(datum/data_network/N)
	. = list()
	if (computer_lan_network_at(loc, storey_of_own(src)) != N)
		return
	var/obj/structure/data_microwave/D = link_partner()
	if (!D)
		return
	var/datum/data_network/M = computer_lan_network_at(D.loc, storey_of_own(D))
	if (M && M != N)
		. += M

/obj/structure/data_microwave/update_icon()
	icon_state = link_partner() ? "microwave_dish" : "microwave_dish_off"

/obj/structure/data_microwave/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_microwave/attackby(obj/item/W, mob/living/human/H)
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

/obj/structure/data_microwave/attack_hand(mob/user)
	update_icon()
	examine(user)

/obj/structure/data_microwave/examine(mob/user)
	..()
	to_chat(user, "It faces [dir2text(dir)] and reaches [COMPUTER_MICROWAVE_RANGE] tiles.")
	if (!powered())
		to_chat(user, "It is not working: fasten it on data cable and power it.")
		return
	var/obj/structure/data_microwave/D = link_partner()
	to_chat(user, D ? "It is linked to a dish [get_dist(src, D)] tiles to the [dir2text(get_dir(src, D))]." : "It has no link: face it at another dish, with nothing tall between them, or at a reflector both can see.")

// --- Passive reflector ------------------------------------------------------------

/obj/structure/microwave_reflector
	name = "passive microwave reflector"
	desc = "A flat metal panel on legs. It needs no power: two microwave link dishes that both face it and see it clearly link through it, around a hill or a mountain shoulder."
	icon = 'icons/obj/network_routing.dmi'
	icon_state = "reflector"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/microwave_reflector/New()
	..()
	var/list/links = computer_lan_table("microwave")
	links |= src
	computer_lan_changed()

/obj/structure/microwave_reflector/Destroy()
	var/list/links = computer_lan_table("microwave")
	links -= src
	computer_lan_changed()
	return ..()

/obj/structure/microwave_reflector/after_load()
	. = ..()
	var/list/links = computer_lan_table("microwave")
	links |= src

/obj/structure/microwave_reflector/anchor_toggled()
	computer_lan_changed()

/// Returns the height of the reflector's panel above the level's zero.
/obj/structure/microwave_reflector/proc/beam_height()
	return terrain_height_at(loc) + COMPUTER_MICROWAVE_MAST + max(0, storey_of_own(src))

/obj/structure/microwave_reflector/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	if (is_tool(W, TOOL_SCREWDRIVER))
		set_dir(turn(dir, -90))
		to_chat(H, "You turn \the [src] to face [dir2text(dir)].")
		return
	return ..()
