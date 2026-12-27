// Carrying wiring with a craft (docs/craft-core.md).
//
// Cables, engines, generators, batteries and connectors drop their links
// when they are moved, because a thing dragged away from its grid is no
// longer on it. A craft is different: it moves everything aboard at once, so
// the wiring aboard keeps its shape. While a body carries its cargo the
// things in craft_rigid_cargo keep their links; when the move is done
// craft_rigid_settle() cuts only the links to whatever stayed behind (a shore
// cable, a machine on the quay).

// Everything being carried by a craft right now: atom = TRUE. Null otherwise.
var/global/list/craft_rigid_cargo = null

// TRUE while this thing is being carried by a craft and must keep its links.
/// Returns TRUE when this mover is currently being carried by a rigid craft move.
/atom/movable/proc/craft_carrying()
	return craft_rigid_cargo && craft_rigid_cargo[src]

// Starts a carry of these things. Returns what to hand craft_rigid_settle().
/// Starts a rigid craft move over things and returns the carry record to pass to craft_rigid_settle.
/proc/craft_rigid_begin(list/things)
	var/list/aboard = list()
	var/list/own = list()
	if (craft_rigid_cargo)
		for (var/atom/movable/M in craft_rigid_cargo)
			if (!QDELETED(M))
				aboard[M] = TRUE
	for (var/atom/movable/M in things)
		if (!QDELETED(M))
			aboard[M] = TRUE
			own[M] = TRUE
	var/list/carry = list("was" = craft_rigid_cargo, "set" = aboard, "own" = own)
	craft_rigid_cargo = aboard
	return carry

// Ends the carry and lets everything carried cut what it left behind.
/// Finishes a rigid craft move, restoring the previous carried set from carry.
/proc/craft_rigid_settle(list/carry)
	if (!islist(carry))
		return
	var/list/aboard = carry["set"]
	var/list/own = carry["own"] || aboard
	craft_rigid_cargo = carry["was"]
	for (var/atom/movable/M in own)
		if (!QDELETED(M))
			M.craft_carried(aboard)

// Called on everything a craft carried once it has arrived. aboard holds
// every thing that came along: atom = TRUE.
/// Hook called on each mover carried along in a craft move. Does nothing by default.
/atom/movable/proc/craft_carried(list/aboard)
	return

// One link of a cable cut, the way disconnect() cuts them all.
/// Removes the link between this cable and OB, and updates OB's power source if it relied on this cable.
/obj/structure/cable/proc/cut_link(obj/OB)
	connections -= OB
	power_consumers -= OB
	if (QDELETED(OB))
		return
	if (istype(OB, /obj/structure/cable))
		var/obj/structure/cable/CB = OB
		CB.connections -= src
		return
	if (istype(OB, /obj/item/connector))
		var/obj/item/connector/J = OB
		J.forget_cable(src)
	if (OB.powersource == src)
		if (istype(OB, /obj/structure/civ_generator))
			var/obj/structure/civ_generator/G = OB
			G.stop_generation()
		SET_LAZY_ON(OB, powersource, null)
		OB.powered = FALSE
	if (istype(OB, /obj/structure/engine))
		var/obj/structure/engine/EN = OB
		EN.connections -= src

/obj/structure/cable/craft_carried(list/aboard)
	var/list/left_conn = null
	var/list/left_all = null
	for (var/obj/OB in connections)
		if (!aboard[OB])
			LAZYADD(left_conn, OB)
			LAZYADD(left_all, OB)
	if (riser_links)
		for (var/obj/structure/cable/linked in riser_links.Copy())
			if (aboard[linked])
				continue
			riser_links -= linked
			if (!QDELETED(linked) && linked.riser_links)
				linked.riser_links -= src
			LAZYADD(left_all, linked)
	if (!left_all)
		return
	for (var/obj/OB in left_conn)
		cut_link(OB)
	rebuild_supply()
	for (var/obj/structure/cable/CB in left_all)
		if (!QDELETED(CB))
			CB.rebuild_supply()

// A cable laid east to west lies north to south after a quarter turn, and a
// corner turns its ends with the craft.
/obj/structure/cable/craft_turned(datum/craft/C, angle)
	..()
	if (tiledir == "corner")
		if (angle)
			set_cable_shape(turn(d1, angle), turn(d2, angle))
		return
	if (abs(angle) == 90)
		if (tiledir == "horizontal")
			tiledir = "vertical"
		else if (tiledir == "vertical")
			tiledir = "horizontal"
		update_icon()

/obj/structure/engine/craft_carried(list/aboard)
	for (var/obj/OB in connections.Copy())
		if (aboard[OB])
			continue
		connections -= OB
		if (istype(OB, /obj/structure/cable))
			var/obj/structure/cable/CB = OB
			if (!QDELETED(CB))
				CB.connections -= src
				CB.rebuild_supply()
		else if (OB.powersource == src)
			SET_LAZY_ON(OB, powersource, null)
			OB.powered = FALSE

/obj/structure/civ_generator/craft_carried(list/aboard)
	if (powersource && !aboard[powersource])
		disconnect_generation()

/obj/structure/battery/craft_carried(list/aboard)
	if (powersource && !aboard[powersource])
		disconnect_battery()

/obj/item/connector/craft_carried(list/aboard)
	for (var/obj/structure/cable/CB in turflist)
		if (!aboard[CB])
			disconnect_cables()
			anchored = FALSE
			SET_LAZY(wiring_frame, null)
			return
