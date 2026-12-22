// ============================================================
// Docking beacons and the approach to a docking port
// ------------------------------------------------------------
// The localizer of a docking port (aircraft_ils.dm has the one of a runway).
// Set within DOCK_BEACON_RANGE tiles of a docking port, on the same station
// and storey, and wired to a powered cable, it lights the approach corridor
// of the nearest port: DOCK_CORRIDOR_LENGTH tiles straight out from the
// port's hatch, widening as it goes.
//
// Anything that flies in reads the same three figures from it, as an
// aircraft reads the ILS: how far off the centre line she is (cross), how
// far out (along) and how fast she closes. The safe closing speed falls as
// she comes in (dock_speed_limit()). The docking view (docking_view.dm)
// draws them as needles, and the autopilot (dock_autopilot.dm) flies them.
//
// Every figure is about the tile a visiting hatch must stand on, right
// outside the port: approach_mate().
//
// Cost: the grid is asked once a second at most, and only while something
// reads the beacon. Only the beacon itself is saved.
// ============================================================

#define DOCK_BEACON_RANGE 4
#define DOCK_BEACON_CACHE (5 SECONDS) // how long a beacon and a port trust the pair they last found

/// Returns the greatest safe closing speed, in metres a second, that many tiles out from a port.
/proc/dock_speed_limit(along)
	if (along > DOCK_SLOW_RANGE)
		return DOCK_SPEED_FAR
	return along > DOCK_CONTACT_RANGE ? DOCK_SPEED_NEAR : DOCK_SPEED_CONTACT

/// Returns TRUE when a point along and across a corridor lies inside it.
/proc/dock_in_corridor(along, cross)
	return along >= 0 && along <= DOCK_CORRIDOR_LENGTH && abs(cross) <= DOCK_CORRIDOR_HALF_WIDTH + along / DOCK_CORRIDOR_SPREAD

/// Returns TRUE when A and B belong to the same station: the same lots of the orbit region, or the same level elsewhere.
/proc/space_same_station(atom/A, atom/B)
	var/turf/one = get_turf(A)
	var/turf/two = get_turf(B)
	if (!one || !two || one.z != two.z)
		return FALSE
	if (!orbit_world())
		return TRUE
	// Lots that are nobody's station (the arrival beacon, sites, the lanes) each stand alone.
	var/party = orbit_station_party(one)
	return party ? party == orbit_station_party(two) : orbit_lot_of(one) == orbit_lot_of(two)

// ---------------------------------------------------------------- the port

/obj/structure/docking_port
	var/tmp/datum/weakref/approach_craft // the craft whose autopilot flies in to this port
	var/tmp/obj/structure/ils/docking_beacon/approach_lit_by // set with SET_WEAK
	var/tmp/approach_checked = -1000

// A port on a habitat hatch opens away from its module (docking_view.dm). A
// port set outside a hatch, as on a round map's station, opens away from the
// hatch behind it.
/// Returns the direction a craft leaves this port in, or 0 when it opens on nothing.
/obj/structure/docking_port/proc/approach_way()
	. = docking_view_port_way(src)
	if (. || !isturf(loc))
		return
	for (var/d in cardinal)
		if (!storey_locate(/obj/structure/simple_door/habitat_hatch, get_step(loc, turn(d, 180)), src))
			continue
		if (.)
			return 0
		. = d

/// Returns the tile a visiting craft's hatch stands on when she is docked here, or null.
/obj/structure/docking_port/proc/approach_mate()
	var/way = approach_way()
	return way ? get_step(loc, way) : null

/// Returns the first tile inside the station behind this port's hatch, or null.
/obj/structure/docking_port/proc/approach_inside()
	var/way = approach_way()
	if (!way)
		return null
	var/turf/T = get_step(loc, turn(way, 180))
	// Set outside the hatch, the hatch is the tile between.
	return docking_view_port_way(src) ? T : get_step(T, turn(way, 180))

// along: tiles out from the tile she docks on. cross: tiles right of the
// centre line, looking the way she comes in.
/// Returns where a point lies in this port's corridor as list(along, cross), or null.
/obj/structure/docking_port/proc/approach_coords(px, py)
	var/way = approach_way()
	var/turf/T = way ? get_step(loc, way) : null
	if (!T)
		return null
	var/bx = (way == EAST) - (way == WEST)
	var/by = (way == NORTH) - (way == SOUTH)
	var/dx = px - T.x
	var/dy = py - T.y
	return list(dx * bx + dy * by, dy * bx - dx * by)

/// Returns the powered docking beacon that serves this port, or null.
/obj/structure/docking_port/proc/approach_beacon()
	if (world.time >= approach_checked + DOCK_BEACON_CACHE || (approach_lit_by && QDELETED(approach_lit_by)))
		approach_checked = world.time
		var/obj/structure/ils/docking_beacon/lit
		for (var/obj/structure/ils/docking_beacon/B in ils_stations)
			if (!QDELETED(B) && B.z == z && B.beacon_port() == src)
				lit = B
				break
		SET_WEAK(approach_lit_by, lit)
	return (approach_lit_by && approach_lit_by.ils_powered()) ? approach_lit_by : null

/// Has the port look for its beacon again on the next reading.
/obj/structure/docking_port/proc/approach_forget()
	approach_checked = -1000

// One craft at a time flies in. The claim goes with the autopilot that made
// it, or with the craft.
/// Returns the craft whose autopilot is flying in to this port, or null.
/obj/structure/docking_port/proc/approach_claimed()
	var/obj/structure/S = approach_craft ? approach_craft.resolve() : null
	var/datum/dock_autopilot/A = (S && !QDELETED(S)) ? S.dock_pilot() : null
	if (A && A.running() && A.port() == src)
		return S
	approach_craft = null
	return null

/// Returns why a craft other than who cannot come in to this port now, or null when it is free.
/obj/structure/docking_port/proc/approach_busy(obj/structure/who = null)
	if (hard_docked())
		return "a ship is docked at that port"
	if (docked_capsule())
		return "a capsule is docked at that port"
	var/obj/structure/other = approach_claimed()
	if (other && other != who)
		return "[other.traffic_name(null)] is already flying in to that port"
	var/obj/structure/moored = space_freighter_at(src)
	if (moored && moored != who)
		return "a freighter is docked at that port"
	return null

// Short names for the ports of one station, as its traffic controller calls
// them and as the crews read them: the side it opens on and a number, counted
// from the south-west and up through the decks.
/// Returns the port's short name, such as "E1".
/obj/structure/docking_port/proc/approach_label()
	var/way = approach_way()
	var/n = 1
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (P == src || QDELETED(P) || !isturf(P.loc) || P.approach_way() != way || !space_same_station(P, src))
			continue
		if (P.storey_fitting != storey_fitting ? P.storey_fitting < storey_fitting : (P.y != y ? P.y < y : P.x < x))
			n++
	switch (way)
		if (NORTH)
			return "N[n]"
		if (SOUTH)
			return "S[n]"
		if (EAST)
			return "E[n]"
		if (WEST)
			return "W[n]"
	return "P[n]"

// The needles: what the docking view and the DOCK page draw for a craft
// whose hatch is at px, py and moves at vx, vy (all in tiles and seconds).
/// Returns the guidance of this port's beacon for a craft as a list ready for JSON.
/obj/structure/docking_port/proc/approach_guidance(px, py, vx, vy)
	var/list/at = approach_coords(px, py)
	var/way = approach_way()
	if (!at)
		return null
	var/bx = (way == EAST) - (way == WEST)
	var/by = (way == NORTH) - (way == SOUTH)
	var/closing = -(vx * bx + vy * by)
	var/limit = dock_speed_limit(at[1])
	var/inside = dock_in_corridor(at[1], at[2])
	return list(
		"lit" = approach_beacon() ? 1 : 0,
		"label" = approach_label(),
		"along" = round(at[1], 0.1),
		"cross" = round(at[2], 0.1),
		"length" = DOCK_CORRIDOR_LENGTH,
		"width" = round(DOCK_CORRIDOR_HALF_WIDTH + max(0, at[1]) / DOCK_CORRIDOR_SPREAD, 0.1),
		"closing" = round(closing, 0.01),
		"limit" = limit,
		"in" = inside ? 1 : 0,
		"fast" = (inside && closing > limit + 0.05) ? 1 : 0,
		"off" = (!inside && at[1] >= 0 && at[1] <= DOCK_CORRIDOR_LENGTH) ? 1 : 0)

// ---------------------------------------------------------------- the beacon

/obj/structure/ils/docking_beacon
	name = "docking beacon"
	desc = "A light and radio beacon for a docking port. Set it within four tiles of the port and wire it to power: craft then read how far they are off the port's centre line, and an autopilot can fly in and dock by itself."
	icon_state = "localizer_off"
	base_state = "localizer"

/obj/structure/ils/docking_beacon/New()
	..()
	ports_forget()

/obj/structure/ils/docking_beacon/Destroy()
	ports_forget()
	return ..()

/// Has every docking port near look for its beacon again.
/obj/structure/ils/docking_beacon/proc/ports_forget()
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (!QDELETED(P) && P.z == z && get_dist(P, src) <= DOCK_BEACON_RANGE)
			P.approach_forget()

/// Returns the docking port this beacon serves: the nearest on its station and storey, or null.
/obj/structure/ils/docking_beacon/proc/beacon_port()
	var/best = DOCK_BEACON_RANGE + 1
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (QDELETED(P) || !isturf(P.loc) || P.z != z || !same_storey(P, src) || !P.approach_way() || !space_same_station(P, src))
			continue
		var/dist = get_dist(P, src)
		if (dist < best)
			best = dist
			. = P

/obj/structure/ils/docking_beacon/ils_rotate_text()
	return "You turn \the [src]. The corridor still runs straight out of the port."

/obj/structure/ils/docking_beacon/examine(mob/user, distance)
	. = ..()
	var/obj/structure/docking_port/P = beacon_port()
	if (!P)
		to_chat(user, SPAN_WARNING("No docking port with a way out to space lies within [DOCK_BEACON_RANGE] tiles of it."))
		return
	to_chat(user, SPAN_NOTICE("It serves port [P.approach_label()], [DOCK_CORRIDOR_LENGTH] tiles out to the [dir2text(P.approach_way())]."))

#undef DOCK_BEACON_RANGE
#undef DOCK_BEACON_CACHE
