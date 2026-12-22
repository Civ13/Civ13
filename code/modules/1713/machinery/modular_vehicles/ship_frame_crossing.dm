// ============================================================
// Frame ships over linked sea edges (docs/edge-crossings.md, "Frame ships")
// ------------------------------------------------------------
// A ship built of ship frames on a rudder axis (a landing craft, a hand-built
// boat, a submarine on the surface) sailed into a linked sea edge sails on
// into the sea or land beyond, the way a car drives on (ground_crossing.dm):
// the stopped ship is packed by the bounded vehicle codec with her masts and
// sails, wheel, engine, deck cargo and a submarine's systems, the helmsman
// carries the record, and everyone aboard follows as one party. The far
// side builds her on open water off its facing edge, at the matching place
// along it (ship_edge_crossing.dm sea_edge_anchorage()), with the helmsman
// back at the wheel and the crew aboard.
//
// The sea links and the host's edge_travel_oceans option are the ones built
// hulls use (ship_edge_crossing.dm). A submarine must surface first.
// ============================================================

// Deciseconds before a refused crossing is tried again.
#define SHIP_FRAME_CROSSING_RETRY 300

/// Returns the ship's wheel fitted to this ship, or null.
/obj/structure/vehicleparts/axis/ship/proc/ship_wheel()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/vehicleparts/shipwheel/W in get_turf(F)) // any storey: a vehicle's parts share its frame's tile
			if (W.ship == src)
				return W
	return null

// The helmsman: whoever stands at her wheel, awake.
/obj/structure/vehicleparts/axis/ship/crossing_driver()
	var/obj/structure/vehicleparts/shipwheel/W = ship_wheel()
	var/mob/living/human/H = W ? W.user : null
	if (!istype(H) || QDELETED(H) || !within_reach(W, H) || H.stat != CONSCIOUS)
		return null
	return H

/obj/structure/vehicleparts/axis/ship/ground_crossing_refusal(mob/living/human/H)
	if (istype(src, /obj/structure/vehicleparts/axis/ship/submarine))
		var/obj/structure/vehicleparts/axis/ship/submarine/sub = src
		if (sub.submerged)
			return "surface first."
	return ..()

// Where sailing on from here leads: list(region, arrival side, fraction
// along it), or null. Rounding the world inside one ocean is left to built hulls.
/// Returns the sea route beyond the edge this ship lies against, or null.
/obj/structure/vehicleparts/axis/ship/proc/ship_edge_route()
	if (!sea_edge_travel_on())
		return null
	var/list/B = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T)
			continue
		if (!B)
			B = list(T.x, T.y, T.x, T.y)
			continue
		B[1] = min(B[1], T.x)
		B[2] = min(B[2], T.y)
		B[3] = max(B[3], T.x)
		B[4] = max(B[4], T.y)
	if (!B)
		return null
	var/list/route = sea_edge_link_at(shard_group.region, B)
	if (!islist(route) || route[1] == shard_group.region)
		return null
	return route

// Called by do_vehicle_check() (ships/axis.dm) when frame F meets the map
// edge sailing m_dir. TRUE when she sets off over it.
/// Starts the crossing when the ship sails into a linked sea edge. Returns FALSE if she does not.
/obj/structure/vehicleparts/axis/ship/proc/ship_edge_sail_on(obj/structure/vehicleparts/frame/F, m_dir)
	if (reverse || ground_edge_asking || world.time < ground_edge_refused_at + SHIP_FRAME_CROSSING_RETRY)
		return FALSE
	var/list/route = ship_edge_route()
	if (!route)
		return FALSE
	var/mob/living/human/H = crossing_driver()
	if (!H)
		ground_edge_refused_at = world.time
		visible_message(SPAN_WARNING("\The [src] lies off the edge of the chart, but nobody is at her wheel to sail her on."))
		return FALSE
	var/reason = ground_crossing_refusal(H)
	if (reason)
		ground_edge_refused_at = world.time
		to_chat(H, SPAN_WARNING("The sea runs on into [sea_edge_place(route[1])], but you cannot sail on: [reason]"))
		return FALSE
	ground_edge_asking = TRUE
	ground_sea_route = list(route[2], route[3])
	to_chat(H, SPAN_NOTICE("You sail on over the horizon toward [sea_edge_place(route[1])]."))
	addtimer(CALLBACK(src, PROC_REF(ground_edge_cross), route[1], list(region_edge_opposite(route[2]), route[3], route[1]), H), 1)
	return TRUE

/// Returns the offsets of the root parts of a vehicle record, as list(dx, dy) pairs.
/proc/ship_frame_crossing_offsets(list/record)
	. = list()
	var/list/seen = list()
	for (var/list/N in record["nodes"])
		if (N["parent"] || seen["[N["dx"]],[N["dy"]]"])
			continue
		seen["[N["dx"]],[N["dy"]]"] = TRUE
		. += list(list(N["dx"], N["dy"]))

// TRUE when every root part of the record would lie on free deep water.
/// Returns TRUE when a frame ship record fits on open water around pivot.
/proc/ship_frame_crossing_clear(list/record, turf/pivot)
	if (!istype(pivot) || !islist(record) || !islist(record["nodes"]))
		return FALSE
	return ship_frame_crossing_offsets_clear(ship_frame_crossing_offsets(record), pivot)

/// Returns TRUE when a frame ship footprint fits on open water around pivot.
/proc/ship_frame_crossing_offsets_clear(list/offsets, turf/pivot)
	for (var/list/O in offsets)
		var/turf/T = locate(pivot.x + O[1], pivot.y + O[2], pivot.z)
		if (!T || !sea_crossing_water(T))
			return FALSE
		for (var/atom/movable/M in T) // any storey: a crossing needs the whole tile clear
			if (!istype(M, /atom/movable/lighting_overlay) && !vehicle_storage_ground(M) && !sea_wildlife_in_water(M, T))
				return FALSE
	return TRUE

// Where she comes out over the facing sea edge: open water at the matching
// place along it, as built hulls do (ship_edge_crossing.dm).
/// Returns the pivot turf for an arriving frame ship record V from region from, or null.
/proc/ship_frame_crossing_anchorage(list/V, from)
	if (!islist(V) || !islist(V["sea"]) || !istext(from))
		return null
	var/list/record = V["record"]
	if (!islist(record) || !islist(record["nodes"]))
		return null
	var/list/offsets = ship_frame_crossing_offsets(record)
	if (!offsets.len)
		return null
	return sea_edge_anchorage(offsets, V["sea"], from, frame_ship = TRUE)

// The helmsman back at her wheel on arrival.
/// Puts H at the wheel of frame ship A.
/proc/ship_frame_crossing_take_helm(obj/structure/vehicleparts/axis/A, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/ship/S = A
	if (!istype(S) || !istype(H))
		return
	var/obj/structure/vehicleparts/shipwheel/W = S.ship_wheel()
	if (!W)
		return
	H.forceMove(get_turf(W))
	SET_WEAK_ON(W, user, H)

#undef SHIP_FRAME_CROSSING_RETRY
