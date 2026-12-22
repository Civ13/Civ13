// ============================================================
// Space traffic control: the control tower console on a station
// ------------------------------------------------------------
// The console itself is control_tower.dm: one picture, the contacts of the
// linked radars, set calls and the pilot's answers. This file is what it
// does in open space:
//
// - The picture carries the station's docking ports, each free, taken,
//   assigned or without a lit beacon, the corridors of the lit beacons, and
//   the rocks and satellites drifting near.
// - The calls are about ports: use this port, cleared to dock, hold, wave
//   off, slow down, cleared to depart.
// - Everyone aboard hears a call and the pilot answers it from her TRAFFIC
//   page. A craft flying on her autopilot off this station, or bound for it,
//   does as told: she holds, breaks off or comes in to the port named
//   (dock_autopilot.dm). Any other is only asked.
//
// Standing at the running console is all it takes to call, as at a runway:
// who may stand there is a matter of doors and guards. An order stands while
// the console runs, and a hold wears off by itself (dock_autopilot.dm), so a
// console nobody works can hold nobody up.
// ============================================================

// id = list(button label, what the tower says after her name). "port",
// "dock" and "depart" name the port picked on the page when there is one.
/// Returns the calls a station's traffic control can make.
/proc/space_tower_calls()
	var/static/list/calls
	if (!calls)
		calls = list(
			"port" = list("Use this port", "use another port"),
			"dock" = list("Cleared to dock", "cleared to dock"),
			"hold" = list("Hold", "hold: stop where you are"),
			"around" = list("Wave off", "wave off: break off your approach"),
			"slow" = list("Slow down", "slow down"),
			"depart" = list("Cleared to depart", "cleared to undock and depart"),
			"say" = list("Say intentions", "say your intentions"),
			"leave" = list("Keep clear", "keep clear of this station"))
	return calls

/// Returns the docking ports of this console's station.
/obj/structure/control_tower/proc/tower_station_ports()
	. = list()
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (!QDELETED(P) && isturf(P.loc) && P.approach_way() && space_same_station(P, src))
			. += P

/// Returns the docking port of this station with the given short name, or null.
/obj/structure/control_tower/proc/tower_port(label)
	if (!label)
		return null
	for (var/obj/structure/docking_port/P in tower_station_ports())
		if (P.approach_label() == label)
			return P
	return null

// Each as list(x, y, way out east, way out north, state, short name): state
// "free", "taken", "assigned" or "dark" (no lit beacon, so nothing guides a
// craft in to it).
/// Returns the station's docking ports as the picture draws them.
/obj/structure/control_tower/proc/tower_ports()
	. = list()
	tower_prune()
	for (var/obj/structure/docking_port/P in tower_station_ports())
		var/way = P.approach_way()
		var/state = "free"
		if (P.approach_busy())
			state = "taken"
		else if (tower_assigned(P))
			state = "assigned"
		else if (!P.approach_beacon())
			state = "dark"
		. += list(list(P.x, P.y, (way == EAST) - (way == WEST), (way == NORTH) - (way == SOUTH), state, P.approach_label()))

// A craft that docked no longer needs her port kept, and one that is gone from
// the picture, or answers to no name, can no longer be told to give it back.
/// Forgets the orders and answers of craft that have docked at their port, left or been deleted.
/obj/structure/control_tower/proc/tower_prune()
	if (!length(tower_orders) && !length(tower_replies))
		return
	var/list/tracked = tower_tracked(tower_stations())
	for (var/obj/structure/A in tower_orders?.Copy())
		var/list/order = tower_orders[A]
		if (QDELETED(A) || !tracked[A] || !A.transponder() || A.traffic_docked(order[2]))
			tower_orders -= A
	for (var/obj/structure/A in tower_replies?.Copy())
		if (QDELETED(A) || !tracked[A])
			tower_replies -= A

/// Returns the craft this console has given docking port P to, or null.
/obj/structure/control_tower/proc/tower_assigned(obj/structure/docking_port/P)
	for (var/obj/structure/A in tower_orders)
		var/list/order = tower_orders[A]
		if (order[2] == P && !QDELETED(A))
			return A
	return null

/// Returns the corridors of the station's lit docking beacons, each as list(x1, y1, x2, y2, port name).
/proc/space_corridors(atom/where)
	. = list()
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !isturf(P.loc) || (where && !space_same_station(P, where)) || !P.approach_beacon())
			continue
		var/way = P.approach_way()
		var/dx = (way == EAST) - (way == WEST)
		var/dy = (way == NORTH) - (way == SOUTH)
		. += list(list(P.x + dx, P.y + dy, P.x + dx * DOCK_CORRIDOR_LENGTH, P.y + dy * DOCK_CORRIDOR_LENGTH, P.approach_label()))

// p = the station's docking ports, k = drifting rocks and satellites, q = the
// orders that stand, as list(craft key, words).
/// Adds what a station's picture carries over a land's to data.
/obj/structure/control_tower/proc/tower_space_data(list/data)
	var/turf/here = get_turf(src)
	if (!here)
		return
	data["p"] = tower_ports()
	data["k"] = space_traffic_debris(here.x, here.y, here.z, orbit_world() ? SPACE_RADAR_RANGE : SPACE_RADAR_RANGE_ROUND)
	var/list/orders = list()
	for (var/obj/structure/A in tower_orders)
		if (QDELETED(A))
			continue
		var/list/order = tower_orders[A]
		var/obj/structure/docking_port/P = order[2]
		orders += list(list("\ref[A]", (P && !QDELETED(P)) ? "[space_tower_calls()[order[1]][1]], port [P.approach_label()]" : "[space_tower_calls()[order[1]][1]]"))
	data["q"] = orders

/// Returns why call id cannot be made to craft A about the port named label, or null.
/obj/structure/control_tower/proc/tower_space_refusal(id, obj/structure/A, label)
	if (!(id in list("port", "dock")))
		return null
	tower_prune()
	var/obj/structure/docking_port/P = tower_port(label)
	if (id == "port" && !P)
		return "Pick a port to send her to first."
	if (!P)
		return null
	var/taken = P.approach_busy(A)
	if (taken)
		return "[capitalize(taken)]."
	var/obj/structure/other = tower_assigned(P)
	if (other && other != A)
		return "Port [label] is given to [other.traffic_name(null)]. Wave her off or give her another port first."
	return null

/// Returns the words of call id about the port named label.
/obj/structure/control_tower/proc/tower_space_words(id, words, label)
	var/obj/structure/docking_port/P = tower_port(label)
	switch (id)
		if ("port")
			return "use port [P.approach_label()]"
		if ("dock")
			return P ? "cleared to dock, port [P.approach_label()]" : words
	return words

// What the console remembers of it, and what her autopilot does with it. A
// wave-off or a clearance to leave gives the port back.
/// Records call id to craft A about the port named label and passes it to her autopilot.
/obj/structure/control_tower/proc/tower_space_order(id, obj/structure/A, label)
	LAZYINITLIST(tower_orders)
	var/list/had = tower_orders[A]
	var/obj/structure/docking_port/P = tower_port(label)
	switch (id)
		if ("port", "dock", "hold")
			if (!P && had)
				P = had[2]
			tower_orders[A] = list(id, P, world.time)
		if ("around", "depart", "leave")
			tower_orders[A] = list(id, null, world.time)
	if (tower_commands(A))
		A.traffic_obey(id, (id in list("port", "dock")) ? P : null)

// The radar reaches past the next station, whose traffic is not this
// console's to stop or send away.
/// Returns TRUE when craft A's autopilot does as this console says: she lies off its station, or is bound for one of its ports.
/obj/structure/control_tower/proc/tower_commands(obj/structure/A)
	if (space_same_station(A, src))
		return TRUE
	var/datum/dock_autopilot/pilot = A.dock_pilot()
	var/obj/structure/docking_port/P = (pilot && pilot.running()) ? pilot.port() : null
	return P && space_same_station(P, src)

// ---------------------------------------------------------------- a craft's side

// Two stations' consoles may each have given her a port. The one she answers to
// decides, or else the last to call. A console that gave her none takes nothing
// from another's.
/// Returns the docking port a controller has given this craft, or null.
/obj/structure/proc/tower_given_port()
	var/best_commands = FALSE
	var/best_time = 0
	for (var/obj/structure/control_tower/T in control_towers())
		if (QDELETED(T) || !T.on)
			continue
		var/list/order = T.tower_orders ? T.tower_orders[src] : null
		var/obj/structure/docking_port/P = order ? order[2] : null
		if (!P || QDELETED(P))
			continue
		var/commands = T.tower_commands(src)
		if (. && (best_commands > commands || best_commands == commands && best_time > order[3]))
			continue
		. = P
		best_commands = commands
		best_time = order[3]
