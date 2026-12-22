// Smart cable shapes and map-placed wiring.
//
// A cable piece has two ends: horizontal (EAST, WEST), vertical (NORTH,
// SOUTH) or a corner (tiledir "corner", ends d1 and d2, drawn "d1-d2").
// An end joins a cable on the next tile whose end points back, whatever its
// shape. Pieces on the same tile still join only through a secured connector,
// so a straight crossing stays insulated.
//
// Laying a cable picks a corner by itself when it would continue a loose end
// from the side and nothing waits behind it, so a line can turn without a
// connector. Maps can place cables (icon_state "horizontal", "vertical" or a
// corner such as "1-4"), secured connectors and powered machines on a cable:
// everything joins once when the map has loaded. None of this runs per tick.

/// Returns the direction opposite dir.
/proc/cable_reverse_dir(dir)
	return turn(dir, 180)

/// Returns the list of directions the cable's two ends point to.
/obj/structure/cable/proc/cable_ends()
	if (tiledir == "horizontal")
		return list(EAST, WEST)
	if (tiledir == "vertical")
		return list(NORTH, SOUTH)
	if (tiledir == "corner" && d1 && d2)
		return list(d1, d2)
	return list()

// Sets the shape from two end directions and redraws it.
/// Sets the cable shape from its two end directions.
/obj/structure/cable/proc/set_cable_shape(end_a, end_b)
	if ((end_a | end_b) == (EAST | WEST))
		tiledir = "horizontal"
		d1 = 0
		d2 = end_a
	else if ((end_a | end_b) == (NORTH | SOUTH))
		tiledir = "vertical"
		d1 = 0
		d2 = end_a
	else
		tiledir = "corner"
		d1 = min(end_a, end_b)
		d2 = max(end_a, end_b)
	update_icon()

// Reads a shape a mapper chose by icon_state. Returns FALSE when it names none.
/// Reads the cable's shape from its icon state. Returns TRUE when it was recognised.
/obj/structure/cable/proc/shape_from_icon_state()
	if (icon_state == "horizontal" || icon_state == "vertical")
		tiledir = icon_state
		return TRUE
	var/dash = findtext(icon_state, "-")
	if (!dash)
		return FALSE
	var/a = text2num(copytext(icon_state, 1, dash))
	var/b = text2num(copytext(icon_state, dash + 1))
	if (!(a in list(NORTH, SOUTH, EAST, WEST)) || !(b in list(NORTH, SOUTH, EAST, WEST)) || a == b)
		return FALSE
	set_cable_shape(a, b)
	return TRUE

// TRUE if some cable on the next tile in dir is already joined to this end.
/// Returns TRUE when this cable is already linked to a cable in direction dir.
/obj/structure/cable/proc/end_linked(dir)
	var/turf/T = get_step(src, dir)
	if (!T)
		return FALSE
	for (var/obj/structure/cable/N in connections)
		if (N.loc == T)
			return TRUE
	return FALSE

// Joins each end to the cables on the next tile whose end points back.
// Symmetric and idempotent; it never rebuilds supply, because placement must
// finish same-tile junctions first.
/// Links this cable's ends to neighbouring cables, telling user when notify is set. Returns the number joined.
/obj/structure/cable/proc/link_end_neighbors(mob/user, notify = TRUE)
	if (!isturf(loc))
		return 0
	var/joined = 0
	for (var/dir in cable_ends())
		var/turf/T = get_step(src, dir)
		if (!T)
			continue
		var/back = cable_reverse_dir(dir)
		for (var/obj/structure/cable/neighbor in storey_contents(T, src))
			if (neighbor == src || !(back in neighbor.cable_ends()) || !same_wiring_domain(neighbor))
				continue
			neighbor.connections |= src
			connections |= neighbor
			joined++
	if (user && notify && joined)
		to_chat(user, joined == 1 ? "You connect the two cables." : "You connect the cables.")
	return joined

// A cable on the tile next to T in dir with a loose end pointing at T.
/// Returns TRUE when the neighbouring turf in direction dir has a loose cable end facing turf T.
/proc/cable_loose_end_toward(turf/T, dir, obj/structure/vehicleparts/frame/mount, storey = 0)
	var/turf/N = get_step(T, dir)
	if (!N)
		return FALSE
	var/back = cable_reverse_dir(dir)
	for (var/obj/structure/cable/C in N) // any storey: the storey is checked below
		if (C.matches_wiring_mount(mount) && (storey_of(C) == storey || seabed_storeys_meet(T, storey, N, storey_of(C))) && (back in C.cable_ends()) && !C.end_linked(back))
			return TRUE
	return FALSE

// Two pieces may share a tile, but never share a directional end there:
// an adjacent cable would otherwise link them even without a connector.
/// Returns TRUE when turf T has no cable already using the ends end_a and end_b on storey.
/proc/cable_endpoints_available(turf/T, end_a, end_b, obj/structure/vehicleparts/frame/mount, storey = 0)
	for (var/obj/structure/cable/C in T) // any storey: the storey is checked below
		if (QDELETED(C) || C.wiring_frame != mount || storey_of(C) != storey)
			continue
		var/list/ends = C.cable_ends()
		if ((end_a in ends) || (end_b in ends))
			return FALSE
	return TRUE

// The corner a cable laid on T facing dirn should be, as its two ends, or
// null for the usual straight piece. A corner only when nothing waits behind
// and exactly one side has a loose end: it turns from that side into dirn.
// A corner that would overlap a cable already on T stays straight.
/// Returns the corner cable shape to place on turf T toward dirn, or null if none fits.
/proc/cable_corner_for(turf/T, dirn, obj/structure/vehicleparts/frame/mount, storey = 0)
	if (!T || !(dirn in list(NORTH, SOUTH, EAST, WEST)))
		return null
	if (cable_loose_end_toward(T, cable_reverse_dir(dirn), mount, storey))
		return null
	var/side = 0
	for (var/p in list(turn(dirn, 90), turn(dirn, -90)))
		if (cable_loose_end_toward(T, p, mount, storey))
			if (side)
				return null
			side = p
	if (!side)
		return null
	return cable_endpoints_available(T, side, dirn, mount, storey) ? list(side, dirn) : null

// Map-placed wiring joins once the map is in. Holds are nested: the compiled
// map holds until world/New, and each runtime map read holds while it runs.
var/global/cable_autolink_holds = 1
var/global/list/cable_autolink_queue = list()

/// Pauses cable automatic linking until released.
/proc/hold_cable_autolink()
	cable_autolink_holds++

/// Releases one pause on cable automatic linking and links queued cables when none remain. Returns the number linked.
/proc/release_cable_autolink()
	cable_autolink_holds = max(0, cable_autolink_holds - 1)
	if (!cable_autolink_holds)
		return autolink_queued_cables()
	return 0

/obj/structure/cable/on_runtime_spawn()
	..()
	shape_from_icon_state()
	if (cable_autolink_holds)
		cable_autolink_queue += src

/obj/item/connector/secured
	name = "cable connector"
	anchored = TRUE

/obj/item/connector/secured/on_runtime_spawn()
	..()
	if (cable_autolink_holds)
		cable_autolink_queue += src
	else
		connect_cables()

// Cables first, then same-tile junctions, then machines on the cable tiles.
/// Links all queued cables to their neighbours. Returns the number linked.
/proc/autolink_queued_cables()
	var/list/queue = cable_autolink_queue
	cable_autolink_queue = list()
	var/count = 0
	for (var/obj/structure/cable/C in queue)
		if (QDELETED(C) || !isturf(C.loc))
			continue
		C.link_end_neighbors()
		count++
	for (var/obj/item/connector/J in queue)
		if (!QDELETED(J) && J.anchored && isturf(J.loc))
			J.connect_cables()
	for (var/obj/structure/cable/C in queue)
		if (QDELETED(C) || !isturf(C.loc))
			continue
		if (C.wiring_frame != modular_wiring_frame(C.loc))
			continue
		// Only a machine on the cable's own storey of the tile (storey_fittings.dm).
		for (var/obj/O in C.loc) // any storey: the storey is checked below
			if (istype(O, /obj/structure/power_point) || storey_of(O) != storey_of(C))
				continue
			if (O != C && !istype(O, /obj/structure/cable) && !istype(O, /obj/item))
				O.map_cable_attach(C)
	for (var/obj/structure/power_meter/M in queue)
		if (!QDELETED(M) && M.anchored)
			M.attach_cable()
	// Power points last, once every machine they could feed is in.
	for (var/obj/structure/power_point/P in queue)
		if (!QDELETED(P) && P.anchored && P.attach_cable())
			P.serve_nearby()
	return count

// Joins a machine standing on a map-placed cable, the way laying a cable
// under it would. Returns TRUE when it attached.
/// Attaches this object to cable C as its power source if it needs power and is anchored. Returns TRUE on success.
/obj/proc/map_cable_attach(obj/structure/cable/C)
	if (powerneeded <= 0 || powersource || !anchored)
		return FALSE
	SET_LAZY(powersource, C)
	C.connections |= src
	return TRUE

/obj/structure/civ_generator/map_cable_attach(obj/structure/cable/C)
	if (powersource || !anchored || !registered)
		return FALSE
	SET_LAZY(powersource, C)
	C.connections |= src
	return TRUE

/obj/structure/battery/map_cable_attach(obj/structure/cable/C)
	if (powersource || !anchored)
		return FALSE
	SET_LAZY(powersource, C)
	C.connections |= src
	return TRUE

/obj/structure/engine/map_cable_attach(obj/structure/cable/C)
	if (!anchored || connections.len)
		return FALSE
	connections |= C
	C.connections |= src
	return TRUE

// Live repair (docs/agent-control.md operator call_proc on "global"): joins
// every cable, connector, meter and power point in the world the way map
// wiring joins after a map read, then rebuilds each grid once. Safe to run
// again; links are symmetric and idempotent. Machines fed from the next tile
// with no cable recorded must be re-cabled by hand.
/// Relinks all wiring in the world, optionally on one z level, and rebuilds the grids. Returns the number of cables linked.
/proc/relink_world_wiring(level = 0)
	var/list/queue = list()
	var/first = level ? level : 1
	var/last = level ? level : world.maxz
	for (var/turf/T in block(locate(1, 1, first), locate(world.maxx, world.maxy, last)))
		var/has_cable = FALSE
		for (var/obj/structure/cable/C in T) // any storey: every storey's cable is relinked
			queue += C
			has_cable = TRUE
		// A connector only matters on a tile with cable.
		if (has_cable)
			for (var/obj/item/connector/J in T) // any storey: every storey's connector is relinked
				if (J.anchored && J.joins_tile_cables())
					queue += J
		CHECK_TICK
	for (var/obj/structure/power_meter/M in power_meters)
		if (isturf(M.loc) && (!level || M.z == level))
			queue += M
	for (var/obj/structure/power_point/P in power_points)
		if (isturf(P.loc) && (!level || P.z == level))
			queue += P
	cable_autolink_queue |= queue
	. = autolink_queued_cables()
	for (var/obj/structure/cable/C in queue)
		if (!QDELETED(C) && C.rebuild_time != world.time)
			C.rebuild_supply()
		CHECK_TICK

// A load onto a level that kept its shipped map (persistence/authored_baseline.dm)
// brings saved cells back without the links the map makes itself: the cables a
// cable joins and the machines a power point serves. Every saved piece has
// joined the cables round it by now (cable after_load); this joins the pieces
// that stayed to the ones that came back, then rebuilds each grid once.
/// Joins loaded wiring on a level to the wiring the load kept there. Returns the number of cables.
/proc/rejoin_loaded_wiring(level)
	var/list/cables = list()
	var/list/points = list()
	for (var/turf/T in block(locate(1, 1, level), locate(world.maxx, world.maxy, level)))
		for (var/obj/O in T) // any storey: every storey's wiring is joined
			if (istype(O, /obj/structure/cable))
				cables += O
			else if (istype(O, /obj/structure/power_point))
				points += O
			else if (istype(O, /obj/structure/engine))
				var/obj/structure/engine/E = O
				for (var/obj/structure/cable/C in E.connections)
					C.connections |= E
			else if (O.powersource && !O.power_point && istype(O.powersource, /obj/structure/cable))
				var/obj/structure/cable/C = O.powersource
				C.connections |= O
		CHECK_TICK
	for (var/obj/structure/cable/C in cables)
		for (var/i = C.connections.len, i >= 1, i--)
			var/obj/other = C.connections[i]
			if (!other || QDELETED(other))
				C.connections.Cut(i, i + 1)
		C.link_end_neighbors(notify = FALSE)
	for (var/obj/structure/power_point/P in points)
		if (!QDELETED(P) && P.anchored && P.attach_cable())
			P.serve_nearby()
	for (var/obj/structure/cable/C in cables)
		if (!QDELETED(C) && C.rebuild_time != world.time)
			C.rebuild_supply()
		CHECK_TICK
	return cables.len
