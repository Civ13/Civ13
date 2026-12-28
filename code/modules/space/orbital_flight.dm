// ============================================================
// Orbital flight (orbital stations, stage B, 1969)
// ------------------------------------------------------------
// A two-stage rocket is a crewed lander (lander.dm) that only flies to an
// orbit region (shard kind ORBIT, orbit_world.dm): three seats, a ten-item
// hold and twice the propellant. It launches from an ordinary
// launch pad. Orbit needs no survey map, and opens from 1969 (Cold War, age 7).
//
// The crew arrive in an orbital capsule: the first arrival of a flight claims
// a free lot for it and builds it in the middle; when every lot is taken it
// is built at a clear spot in the arrival lot. Like a landed lander, the
// capsule is a 3x3 sealed deck around a life-support core with a few hours of
// air and power and one claimable bunk, so orbit can be made home at once.
//
// To come home, the crew strap in on the capsule's tile and deorbit. They
// travel to the mainland like any returning flight (a "return" payload) and
// the capsule is spent: its deck goes back to vacuum, its bunk goes, and its
// lot is released when nothing else stands on it. A capsule will not
// deorbit while someone else is left in its cabin or keeps its bunk as home.
//
// Nothing here is a world.time stamp, and the capsule ticks only while the
// world has players (as every habitat ledger does).
// ============================================================

#define ORBIT_ROCKET_PROPELLANT 600
#define ORBIT_ROCKET_SEATS 3
#define ORBIT_ROCKET_CARGO_MAX 10
// Orbital flight: code/__defines/space.dm

// TRUE when a pad here may fly to region id: an orbit region, from a world
// that is not itself in orbit, once the epoch has reached 1969.
/// Returns TRUE when id is an orbit server a lander may fly to.
/proc/space_flight_orbit_ok(id)
	if (!istext(id) || !shard_group || !shard_group.enabled || orbit_world())
		return FALSE
	var/list/peer = shard_group.peers[id]
	return islist(peer) && peer["kind"] == "ORBIT" && map && map.ordinal_age >= ORBIT_MIN_AGE

// TRUE when the orbit region last said it has no free lot (its status still
// calls them "free_planes").
/// Returns TRUE when the orbit server id has no free lots.
/proc/space_flight_orbit_full(id)
	var/list/peer = shard_group && shard_group.peers[id]
	return islist(peer) && isnum(peer["free_planes"]) && peer["free_planes"] <= 0

// ---------------------------------------------------------------- rocket

/obj/structure/crewed_lander/orbital_rocket
	name = "two-stage rocket"
	desc = "A tall two-stage rocket with a three-seat capsule on top. Fill it with rocket propellant beside a launch pad that is set for its destination to orbit, strap in on its tile and launch."
	icon_state = "orbital_rocket"
	tilt_state = "orbital_rocket"
	propellant_needed = ORBIT_ROCKET_PROPELLANT
	seats = ORBIT_ROCKET_SEATS
	cargo_max = ORBIT_ROCKET_CARGO_MAX
	ascent_propellant = 0

/obj/structure/crewed_lander/orbital_rocket/vehicle_refusal(destination)
	if (!space_flight_orbit_ok(destination))
		return "\The [src] only flies to orbit. Point the pad at an orbit to launch it."
	// A rocket may still dock at a station's free port (orbit_docking.dm).
	var/list/peer = shard_group && shard_group.peers[destination]
	if (space_flight_orbit_full(destination) && !(islist(peer) && length(peer["docking_ports"])))
		return "There is no free space left in [region_trail_name(destination)] and no station has a free docking port. Wait until some is freed."
	return null

// ---------------------------------------------------------------- capsule

/obj/structure/landed_lander/capsule
	name = "orbital capsule"
	desc = "A three-seat capsule in orbit. Its core keeps the small cabin around it sealed, warm and breathable for a few hours. Strap in on its tile and deorbit to fly home; the capsule is spent."
	icon_state = "capsule"
	tilt_state = "capsule"
	lift_seats = ORBIT_ROCKET_SEATS
	lift_word = "deorbit"
	// The registry owner of the lot this capsule claimed, or null in the
	// arrival lot. Plain text, as every registry field.
	var/lot_owner = null
	// A modular rocket's capsule record (rocket_reuse.dm), or null for a
	// capsule that is spent on the way home.
	var/list/recovery = null

/obj/structure/landed_lander/capsule/ambient_c()
	return ORBIT_VACUUM_C

// There are no dust storms in orbit.
/obj/structure/landed_lander/capsule/rolls_hazards()
	return FALSE

// A capsule always keeps its retro-rockets for the flight home; a modular
// rocket's capsule also needs a heat shield and parachutes (rocket_reuse.dm).
/obj/structure/landed_lander/capsule/can_lift_off()
	return !recovery || rocket_capsule_can_return(recovery)

/obj/structure/landed_lander/capsule/lift_off_message()
	return "\The [src] fires its retro-rockets and falls away toward the world below!"

/obj/structure/landed_lander/capsule/spent_turf()
	return /turf/floor/space/orbit

// The lot is released when nothing else stands on it.
/obj/structure/landed_lander/capsule/spend()
	var/lot = orbit_lot_of(src)
	var/owner = lot_owner
	..()
	if (owner && lot && orbit_lot_owner(lot) == owner && orbit_lot_empty(lot))
		orbit_release_lot(lot)
		log_game("Orbital flight: lot [lot] released after its capsule was spent.")

// ---------------------------------------------------------------- hatch

// The capsule's way home while it deorbits. It exists only during a deorbit
// and is never used by hand; one left by a save is removed on load.
/obj/structure/region_gate/capsule_hatch
	name = "capsule hatch"
	invisibility = 101
	icon_state = null
	var/tmp/list/pending_flight = null

/obj/structure/region_gate/capsule_hatch/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/capsule_hatch/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/capsule_hatch/travel_extra(mob/living/human/H)
	return pending_flight

/obj/structure/region_gate/capsule_hatch/after_load()
	..()
	qdel(src)

// ---------------------------------------------------------------- arrival

// TRUE when a capsule deck centred on T lies on open vacuum, inside its lot
// and clear of the lot's edges.
/// Returns TRUE when a capsule can be placed at turf T in open space.
/proc/orbit_capsule_site_clear(turf/T)
	if (!T)
		return FALSE
	var/lx = orbit_lot_x(T)
	var/ly = orbit_lot_y(T)
	var/size = orbit_lot_size()
	if (lx - LANDER_DECK_RADIUS < 2 || ly - LANDER_DECK_RADIUS < 2 || lx + LANDER_DECK_RADIUS > size - 1 || ly + LANDER_DECK_RADIUS > size - 1)
		return FALSE
	if (!space_deck_clear(T.x, T.y, T.z))
		return FALSE
	for (var/turf/D in block(locate(T.x - LANDER_DECK_RADIUS, T.y - LANDER_DECK_RADIUS, T.z), locate(T.x + LANDER_DECK_RADIUS, T.y + LANDER_DECK_RADIUS, T.z)))
		if (!istype(D, /turf/floor/space/orbit))
			return FALSE
	return TRUE

// The clear capsule site in lot nearest its middle, or null.
/// Returns the open space turf nearest the centre of lot where a capsule can land, or null.
/proc/orbit_capsule_site(lot)
	var/size = orbit_lot_size()
	var/c = round(size / 2)
	for (var/r = 0, r <= size, r++)
		for (var/y = c - r, y <= c + r, y++)
			for (var/x = c - r, x <= c + r, x++)
				if (max(abs(x - c), abs(y - c)) != r)
					continue
				var/turf/T = orbit_lot_turf(lot, x, y)
				if (orbit_capsule_site_clear(T))
					return T
	return null

// Where an arriving crew member of a flight to orbit appears: their capsule,
// built by the first arrival. Null off an orbit world, or when no site is
// left; they then arrive like any traveller.
/// Returns the turf where the capsule of an arriving flight with payload P appears, or null.
/proc/orbit_capsule_arrival_turf(list/P)
	if (!orbit_world() || !islist(P) || !istext(P["lander"]))
		return null
	var/obj/structure/landed_lander/L = space_landed_lander(P["lander"])
	if (L)
		return get_turf(L)
	// A flight bound for a station's port docks at its berth, the capsule's
	// deck against the outer hatch (orbit_docking.dm). When the berth was
	// taken meanwhile it flies a capsule of its own as below.
	var/obj/structure/docking_port/port = orbit_docking_port_by_id(P["port"])
	// A station turned badly off its facing turns the capsule away (orbit_attitude.dm).
	var/turned_away = port && orbit_attitude_docking_refusal(port.owner())
	if (port && port.berth_free() && !turned_away)
		var/turf/B = port.berth_turf()
		var/obj/structure/landed_lander/capsule/D = new(B)
		D.lander_id = P["lander"]
		if (space_flight_seats_ok(P["seats"]))
			D.lift_seats = P["seats"]
		if (islist(P["capsule"]))
			D.recovery = P["capsule"]
		D.deploy()
		log_game("Orbital flight: capsule [D.lander_id] docked at port [port.port_id] of [port.owner()] ([B.x],[B.y],[B.z]).")
		orbit_attitude_knock(port.owner(), ORBIT_KNOCK_DOCK, "a capsule docking")
		return B
	if (istext(P["port"]))
		log_game("Orbital flight: capsule [P["lander"]] found port [P["port"]] [turned_away ? "on a station turned off its facing" : "gone or taken"] and flew to open orbit.")
	var/owner = "capsule:[P["lander"]]"
	var/lot = orbit_claim_lot(owner)
	var/turf/T = lot ? orbit_capsule_site(lot) : null
	if (!T)
		if (lot)
			orbit_release_lot(lot)
		owner = null
		T = orbit_capsule_site(orbit_arrival_lot())
	if (!T)
		return null
	var/obj/structure/landed_lander/capsule/C = new(T)
	C.lander_id = P["lander"]
	C.lot_owner = owner
	if (space_flight_seats_ok(P["seats"]))
		C.lift_seats = P["seats"]
	if (islist(P["capsule"]))
		C.recovery = P["capsule"]
	C.deploy()
	log_game("Orbital flight: capsule [C.lander_id] arrived at [T.x],[T.y],[T.z][owner ? " in its own lot" : " in the arrival lot"].")
	return T
