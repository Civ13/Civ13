// ============================================================
// Station decks (orbital stations, stage C)
// ------------------------------------------------------------
// A station grows up and down through node modules. A node is a habitat
// module with a deck hatch on the floor tile south-east of its core. Two
// nodes at the same x and y on decks linked in the plane registry (up and
// down, orbit_world.dm) form a shaft: people climb through it, and while
// both deck hatches are open the two modules share their air like modules
// behind an open side hatch. An open deck hatch with no node beyond it is a
// breach.
//
// A new deck: use a node module kit on an open deck hatch. That claims a
// free plane for the station's party (the station quota of 6 planes holds),
// links it above or below and unfolds a node on it at the same spot. Where a
// plane is linked there already, the node unfolds on it. A spacecraft's
// decks are built the same way (spacecraft.dm). Power
// crosses decks with cable risers (cable_risers.dm), which follow the same
// links.
//
// Nothing here stores world.time or a cross-level reference: partners are
// found from positions and the registry each time.
// ============================================================

#define ORBIT_DECK_CLIMB_DELAY 10

/obj/item/habitat_kit/node
	name = "node module kit"
	desc = "A folded node module with a deck hatch in its floor. In orbit, use it on a node's open deck hatch to build a new deck above or below the station."
	kind = "node"
	core_type = /obj/structure/habitat_core/node

/obj/structure/habitat_core/node
	name = "node core"
	desc = "The air hub of a node module, with a deck hatch in the floor beside it."
	kind = "node"

// ---------------------------------------------------------------- hatch

/obj/structure/deck_hatch
	name = "deck hatch"
	desc = "A round pressure hatch in the floor and ceiling of a node module, with rungs through it to the next deck."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderdown"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	layer = 2.4
	var/open = FALSE

/obj/structure/deck_hatch/ex_act(severity)
	return

/// Returns the deck module node this hatch belongs to, or null.
/obj/structure/deck_hatch/proc/core()
	var/turf/T = locate(x - 1, y + 1, z)
	var/obj/structure/habitat_core/node/N = T ? locate() in T : null
	return (N && !QDELETED(N)) ? N : null

// The deck hatch of the node at the same spot on the deck in direction
// ("up" or "down"), or null.
/// Returns the hatch on the deck above or below in direction, or null.
/obj/structure/deck_hatch/proc/partner(direction)
	var/level = orbit_plane_link(z, direction)
	var/turf/T = level ? locate(x, y, level) : null
	var/obj/structure/deck_hatch/H = T ? locate() in T : null
	return (H && !QDELETED(H) && H.core()) ? H : null

/// Returns a map of directions to the linked hatches above and below.
/obj/structure/deck_hatch/proc/partners()
	var/list/found = list()
	for (var/direction in list("up", "down"))
		var/obj/structure/deck_hatch/H = partner(direction)
		if (H)
			found[direction] = H
	return found

/obj/structure/deck_hatch/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It is [open ? "open" : "shut"]."))
	var/list/found = partners()
	if (!found.len)
		to_chat(user, SPAN_WARNING("No deck lies beyond it. Use a node module kit on it, open, to build one."))
	else
		to_chat(user, SPAN_NOTICE("It leads [jointext(found, " and ")]."))

/obj/structure/deck_hatch/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client || user.restrained())
		return
	var/list/options = list(open ? "Shut" : "Open")
	var/list/found = partners()
	if (open)
		for (var/direction in found)
			var/obj/structure/deck_hatch/H = found[direction]
			if (H.open)
				options += "Climb [direction]"
	options += "Cancel"
	var/choice = WWinput(user, "The deck hatch is [open ? "open" : "shut"].", "Deck hatch", "Cancel", options)
	if (!choice || choice == "Cancel" || !in_range(src, user))
		return
	if (choice == "Open" || choice == "Shut")
		open = (choice == "Open")
		icon_state = open ? "ladderup" : "ladderdown"
		user.visible_message(SPAN_NOTICE("[user] [open ? "opens" : "shuts"] \the [src]."))
		return
	climb(user, choice == "Climb up" ? "up" : "down")

// Moves user through the shaft. Returns null or a reason.
/// Has user climb up or down through the hatch in direction. Returns a message when it fails.
/obj/structure/deck_hatch/proc/climb(mob/living/human/user, direction)
	var/obj/structure/deck_hatch/H = partner(direction)
	if (!open || !H || !H.open)
		return "The hatches must be open on both decks."
	user.visible_message(SPAN_NOTICE("[user] starts to climb [direction] through \the [src]."))
	if (!do_after(user, ORBIT_DECK_CLIMB_DELAY, src))
		return null
	H = partner(direction)
	if (!open || !H || !H.open)
		return "The hatches must be open on both decks."
	var/turf/T = get_turf(H)
	if (!persistence_movement_allowed(user, T) || (user.pulling && !persistence_movement_allowed(user.pulling, T)))
		return "You cannot get through."
	var/atom/movable/pulled = user.pulling
	user.forceMove(T)
	if (pulled)
		pulled.forceMove(T)
	playsound(T, 'sound/effects/ladder.ogg', 50, TRUE, -1)
	return null

/obj/structure/deck_hatch/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/habitat_kit/node))
		orbit_build_deck(src, W, user)
		return
	return ..()

// ---------------------------------------------------------------- node air

/// Returns the deck hatch belonging to this node, or null.
/obj/structure/habitat_core/node/proc/deck_hatch()
	var/turf/T = locate(x + 1, y - 1, z)
	var/obj/structure/deck_hatch/H = T ? locate() in T : null
	return (H && !QDELETED(H)) ? H : null

// Nodes on other decks behind open deck hatches on both sides.
/// Returns the nodes on other decks joined to this one through open deck hatches.
/obj/structure/habitat_core/node/proc/deck_neighbours()
	var/list/found = list()
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (!H || !H.open)
		return found
	for (var/direction in list("up", "down"))
		var/obj/structure/deck_hatch/P = H.partner(direction)
		if (P && P.open)
			found += P.core()
	return found

/obj/structure/habitat_core/node/open_neighbours()
	return ..() + deck_neighbours()

// An open deck hatch with no node beyond it opens the module to space.
/obj/structure/habitat_core/node/breaches()
	. = ..()
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H && H.open && !length(H.partners()))
		.++

/obj/structure/habitat_core/node/fold_refusal(mob/user)
	. = ..()
	if (.)
		return
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H && H.open)
		return "Shut the deck hatch first."
	if (H && length(H.partners()))
		return "A deck is joined through this node. Fold the node on that deck first."

/obj/structure/habitat_core/node/fold(mob/user)
	var/obj/structure/deck_hatch/H = deck_hatch()
	if (H)
		qdel(H)
	return ..()

/// Places a deck hatch beside the habitat node N if none is there.
/proc/orbit_place_deck_hatch(obj/structure/habitat_core/node/N)
	var/turf/T = locate(N.x + 1, N.y - 1, N.z)
	if (T && !(locate(/obj/structure/deck_hatch) in T))
		new /obj/structure/deck_hatch(T)

// ---------------------------------------------------------------- new decks

// Null when a deck may be built from hatch H in direction, otherwise why not.
// A station grows onto a plane it claims. A spacecraft (spacecraft.dm) grows
// onto the plane linked there, or a berth plane lent to her, so building her
// decks never spends a station's planes.
/// Returns text explaining why a deck cannot be built through hatch H in direction by user, or null when it can.
/proc/orbit_deck_refusal(obj/structure/deck_hatch/H, direction, mob/user)
	if (!orbit_world())
		return "Decks are only built in orbit."
	var/obj/structure/chart_helm/orbit/ship = spacecraft_carrying(get_turf(H))
	var/party = orbit_station_party(H.z)
	if (!ship && !party)
		return "Only a station's plane or a spacecraft can grow new decks."
	if (!ship && user && !party_train_may_board(user, party))
		return "This station belongs to [party_train_party_name(party)]."
	if (ship && ship.in_lanes())
		return "Build her new decks while she lies off a station or the arrival beacon."
	if (!H.open)
		return "Open the deck hatch first."
	if (H.partner(direction))
		return "A deck already lies [direction] from here."
	var/beyond = orbit_plane_link(H.z, direction)
	if (beyond && orbit_plane_owner(beyond) == SPACECRAFT_BERTHS)
		spacecraft_berths_sweep()
		beyond = orbit_plane_link(H.z, direction)
	// A station's decks stand only on its own planes.
	if (beyond && !ship && orbit_plane_owner(beyond) != orbit_station_owner(party))
		return orbit_plane_owner(beyond) == SPACECRAFT_BERTHS ? "A ship's deck lies [direction] of the station. Wait until she leaves." : "Another plane lies [direction] of this one."
	if (!beyond)
		if (!ship && length(orbit_station_planes(party)) >= ORBIT_STATION_PLANE_QUOTA)
			return "The station already has [ORBIT_STATION_PLANE_QUOTA] decks and sectors, the most one party may hold."
		if (!length(orbit_free_planes()))
			return "Every plane in orbit is taken."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	return null

// Unfolds a node at the same spot on the deck in direction: the plane linked
// there, or one claimed for the station (or lent to the ship) and linked.
// Returns the new node, or null.
/// Adds a deck above or below hatch H in direction, claiming a plane if needed. Returns the new deck, or null.
/proc/orbit_add_deck(obj/structure/deck_hatch/H, direction)
	var/obj/structure/chart_helm/orbit/ship = spacecraft_carrying(get_turf(H))
	var/party = orbit_station_party(H.z)
	var/obj/structure/habitat_core/node/N = H.core()
	if ((!party && !ship) || !N)
		return null
	var/level = orbit_plane_link(H.z, direction)
	var/claimed = FALSE
	if (!level)
		level = orbit_claim_plane(ship ? SPACECRAFT_BERTHS : orbit_station_owner(party))
		if (!level)
			return null
		if (!orbit_link_planes(H.z, direction, level))
			orbit_release_plane(level)
			return null
		claimed = TRUE
	var/turf/centre = locate(N.x, N.y, level)
	if (habitat_module_refusal(centre, null))
		if (claimed)
			orbit_unlink_plane(H.z, direction)
			orbit_release_plane(level)
		return null
	var/obj/structure/habitat_core/node/made = habitat_unfold(centre, "node", /obj/structure/habitat_core/node)
	log_game("Orbit [ship ? "spacecraft [ship.ship_name || ship.ship_id]" : "station: [party]"] added a deck [direction] (plane [level]) from plane [H.z].")
	return made

/// Asks user whether to build a new deck up or down through hatch H with kit K, and builds it.
/proc/orbit_build_deck(obj/structure/deck_hatch/H, obj/item/habitat_kit/node/K, mob/user)
	var/list/choices = list()
	for (var/direction in list("up", "down"))
		if (!H.partner(direction))
			choices += "Build a deck [direction]"
	if (!choices.len)
		to_chat(user, SPAN_WARNING("Decks already lie both above and below this one."))
		return
	var/choice = WWinput(user, "Build a new deck through this hatch with \the [K]?", "New deck", "Cancel", choices + "Cancel")
	if (!choice || choice == "Cancel")
		return
	var/direction = choice == "Build a deck up" ? "up" : "down"
	var/reason = orbit_deck_refusal(H, direction, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	to_chat(user, SPAN_NOTICE("You pass the folded node through the hatch and start bolting it in place..."))
	if (!do_after(user, 100, H) || QDELETED(K) || K.loc != user)
		return
	reason = orbit_deck_refusal(H, direction, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	if (!orbit_add_deck(H, direction))
		to_chat(user, SPAN_WARNING("There is no room for a node on the new deck."))
		return
	user.visible_message(SPAN_NOTICE("[user] builds a new deck [direction] through \the [H]."))
	qdel(K)
