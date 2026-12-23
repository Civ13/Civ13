// Freight flown to another land by an away worker, with one of the faction's
// planes (faction_vehicles.dm).
//
// An officer asks at a freight board for a bale to go by plane
// (faction_away_travel.dm). The trip is made as with a truck
// (faction_away_haulage.dm): the key, the fuel, more bales, the board over there and
// the receipts home. Only the way between differs: the plane stays by its runway and
// the bales are carried to it. The pilot taxis to a clear run, takes off as a player
// does, climbs above the hilltops and gives the autopilot a flight plan
// (aircraft_autopilot.dm), which flies over the borders and lands on a runway there.
//
// The crossing seats the pilot again (aircraft_crossing.dm), and the plan flies on by
// itself, so a pilot in the air only watches it. A plan that ends early is replaced by
// one for a runway of the land below.

#define AWAY_FLY_SPARE 1.3 // times the fuel reckoned for the way there and back
#define AWAY_FLY_GEARS 4 // tiles rolled before she is at full throttle
#define AWAY_FLY_LAG 3 // tiles flown after liftoff before she climbs on
#define AWAY_FLY_ROLL (30 SECONDS) // longest a takeoff may take
#define AWAY_FLY_CLIMB (60 SECONDS) // longest the climb after it may take
#define AWAY_FLY_FULL 1.1 // load, against a normal one, past which no more bales are taken

/obj/craft_contract/abroad/var/by_plane = FALSE // with one of the faction's planes

// --- Asking for it ---------------------------------------------------------------------

/// The first plane built for faction that stands in this land, or null.
/proc/away_faction_plane(faction)
	for (var/list/row in map.faction_vehicles(faction))
		var/obj/structure/vehicleparts/axis/aircraft/A = faction_vehicle_axis(row)
		if (istype(A) && A.flies_on_wings())
			return A

/// Why faction cannot ask for freight to be flown to the land id, or null.
/proc/away_plane_order_refusal(faction, id)
	if (!away_faction_plane(faction))
		return "no plane built for [faction] stands in this land"
	if (!length(aircraft_runway_advert()["runways"]))
		return "there is no runway here to come back to"
	var/list/there = flight_plan_advert(id)
	if (!islist(there) || !length(there["runways"]))
		return "no runway is known in that land"
	if (!length(flight_plan_route(flight_plan_here(), id)))
		return "no way there through the air is known from here"
	if (!length(flight_plan_route(id, flight_plan_here())))
		return "no way back through the air is known from there"
	return null

/// TRUE when every land on the way to the land id reads a trip by plane.
/proc/away_plane_peers_ready(id)
	var/list/route = shard_group.enabled ? flight_plan_route(flight_plan_here(), id) : null
	if (!length(route))
		return FALSE
	var/list/lands = list(id)
	for (var/list/leg in route)
		lands |= leg[1]
	for (var/land in lands - flight_plan_here())
		var/list/peer = shard_group.peers[land]
		if (!islist(peer) || (peer["state"] == "UP" && !peer["away_plane"]))
			return FALSE
	return TRUE

/// The account H flies to the land id under without a player, or null.
/proc/away_flying_account(mob/living/human/H, id)
	var/list/peer = shard_group.peers[id]
	return agent_travel_account(H) || (islist(peer) && (peer["state"] != "UP" || peer["away_plane"]) ? away_travel_account(H) : null)

/// TRUE when members can be asked now to carry C the way it is to go: every land on the way reads such a trip.
/obj/craft_contract/abroad/proc/away_way_ready()
	if (by_ship)
		return away_ship_peers_ready(dest_region)
	if (by_plane)
		return away_plane_peers_ready(dest_region)
	return away_travel_peer_ready(dest_region, by_truck)

// --- Is there a plane for it? ------------------------------------------------------------

/// TRUE when A may be taken and would fly: whole, on the ground and with a tile for bales.
/datum/agent_character/disconnect/away/proc/plane_fits(obj/structure/vehicleparts/axis/aircraft/A)
	return vehicle_free(A) && A.keyed_vehicle_id && A.flies_on_wings() && !A.airborne() && !A.tow_in && !A.tow_out && !A.landing_gear_broken() && !A.flight_part_refusal() && haul_bed(A)

/// The runway of the land id that A would fly to, as in flight_plan_destinations(), or null. The nearest first, and another after each failed try.
/datum/agent_character/disconnect/away/proc/plane_runway(obj/structure/vehicleparts/axis/aircraft/A, id)
	var/list/found = list()
	var/list/far = list()
	var/list/by_name = A.flight_plan_destinations()
	for (var/key in by_name)
		var/list/D = by_name[key]
		if (D[1] != id)
			continue
		var/tiles = A.flight_plan_reckon(D)[1]
		var/spot = 1
		while (spot <= far.len && far[spot] <= tiles)
			spot++
		far.Insert(spot, tiles)
		found.Insert(spot, null)
		found[spot] = D
	return found.len ? found[haul_tries % found.len + 1] : null

/// TRUE when A holds too little fuel for the way to the land id and back.
/datum/agent_character/disconnect/away/proc/plane_short(obj/structure/vehicleparts/axis/aircraft/A, id)
	var/list/D = plane_runway(A, id)
	return !D || A.fuel_left() < A.flight_plan_reckon(D)[3] * 2 * AWAY_FLY_SPARE

/// TRUE when A should take no more bales.
/proc/away_plane_full(obj/structure/vehicleparts/axis/aircraft/A)
	return A.aircraft_load(TRUE) > AWAY_FLY_FULL || !!A.balance_takeoff_refusal()

// --- The takeoff ---------------------------------------------------------------------------

/// TRUE when A, with its front-left frame at x, y facing d, has room to take off and climb above the hilltops straight ahead. With strip the
/// whole roll must be on a runway.
/proc/away_plane_run(obj/structure/vehicleparts/axis/aircraft/A, list/cells, x, y, z, d, strip)
	var/roll = A.takeoff_distance(strip) + AWAY_FLY_GEARS
	var/ground = 0
	for (var/ahead in 0 to roll)
		for (var/turf/T as anything in away_drive_turfs(cells, x, y, z, d, ahead))
			if (!T || (strip && !aircraft_runway_at(T)) || !away_drive_clear(T, A))
				return FALSE
			if (ahead == roll)
				ground = max(ground, terrain_height_at(T))
	var/rate = A.aircraft_climb_rate()
	var/height = 0
	for (var/flown = 1, height <= AIRCRAFT_SURFACE_CEILING, flown++)
		height = ground + 2 + rate * max(0, flown - AWAY_FLY_LAG)
		for (var/turf/T as anything in away_drive_turfs(cells, x, y, z, d, roll + flown))
			if (!T || aircraft_ground_top(T) >= height)
				return FALSE
	return TRUE

/// Taxis A to where it can take off: on the nearest runway, or else from open ground. Returns TRUE when it is lined up.
/datum/agent_character/disconnect/away/proc/plane_line_up(obj/structure/vehicleparts/axis/aircraft/A)
	var/turf/goal
	for (var/datum/ils_approach/runway/R in aircraft_runway_approaches())
		var/turf/T = R.z == A.z ? locate(R.tx, R.ty, R.z) : null
		if (T && (!goal || get_dist(A, T) < get_dist(A, goal)))
			goal = T
	return (goal && drive_to(A, goal, run = AWAY_RUN_STRIP)) || drive_to(A, get_turf(A), run = AWAY_RUN_FIELD)

/// Takes off with A straight ahead and climbs above the hilltops. Returns TRUE when it is in the air.
/datum/agent_character/disconnect/away/proc/plane_take_off(obj/structure/vehicleparts/axis/aircraft/A)
	var/mob/living/human/H = body
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	var/list/cells = A.away_drive_cells()
	if (!length(cells) || !seat?.wheel || !at_the_wheel(A))
		return FALSE
	if (!A.engine.on)
		seat.wheel.attack_self(H)
	while (!QDELETED(A) && (world.time <= A.lastmovementloop || A.movement_processes))
		sleep(1)
	var/until = world.time + AWAY_FLY_ROLL
	// Full throttle all the way, unless someone walks out in front.
	while (at_the_wheel(A) && !A.airborne() && world.time < until)
		var/turf/front = A.away_drive_front()
		var/clear = !!front
		var/left = A.takeoff_distance() + AWAY_FLY_GEARS - A.runway_roll
		for (var/ahead in 0 to left)
			if (!clear)
				break
			clear = !away_drive_life(away_drive_turfs(cells, front.x, front.y, front.z, A.dir, ahead, 1), A)
		if (!clear)
			if (A.moving)
				away_drive_stop(A)
				return FALSE
		else if (!A.moving)
			A.reverse = FALSE
			if (!A.climb(H))
				return FALSE
			seat.wheel.attack_self(H)
		else if (A.currentspeed < A.speeds)
			seat.wheel.attack_self(H)
		sleep(1)
	if (QDELETED(A) || !A.airborne())
		away_drive_stop(A)
		return FALSE
	until = world.time + AWAY_FLY_CLIMB
	while (at_the_wheel(A) && A.airborne() && A.flight_state != AIRCRAFT_CRUISE && world.time < until)
		if (A.target_altitude <= AIRCRAFT_SURFACE_CEILING && !A.climb(H))
			break
		sleep(1)
	return !QDELETED(A) && A.airborne()

/// From the seat: flies A off towards the land id. Returns TRUE when it is in the air with a flight plan.
/datum/agent_character/disconnect/away/proc/plane_set_off(obj/structure/vehicleparts/axis/aircraft/A, id)
	var/mob/living/human/H = body
	var/list/D = plane_runway(A, id)
	var/list/reckoned = D ? A.flight_plan_reckon(D) : null
	if (!D || reckoned[5] || A.too_heavy_to_fly(TRUE) || A.balance_takeoff_refusal())
		return FALSE
	if (!plane_line_up(A) || !plane_take_off(A))
		return FALSE
	A.flight_plan_apply(D, H, reckoned[6])
	log_game("Away travel: [owner]'s character [H.real_name] took off with [A.name] for [D[3]] in [id].")
	return TRUE

// --- In the air ------------------------------------------------------------------------------

/// The plane of their trip while it is in the air with them aboard, or null.
/datum/agent_character/disconnect/away/proc/plane_aloft()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/aircraft/A = length(H.away_errand) ? H.away_errand_truck() : null
	return istype(A) && A.airborne() && H.away_errand_riding(A) ? A : null

/// Hook (decide()): watches the autopilot. When it has let go, she is flown to a runway of this land, or of the one they were making for.
/datum/agent_character/disconnect/away/proc/plane_watch(obj/structure/vehicleparts/axis/aircraft/A)
	var/mob/living/human/H = body
	errand_truck()
	if (A.flight_plan || A.ils_coupled || A.air_crossing_asking || !at_the_wheel(A) || world.time < next_errand_at)
		return
	haul_tries++
	var/list/E = H.away_errand
	var/list/D = plane_runway(A, flight_plan_here()) || plane_runway(A, E["dest"]) || plane_runway(A, E["origin"])
	if (D)
		log_game("Away travel: [owner]'s character [H.real_name] turns [A.name] to [D[3]] in [D[1]].")
		next_errand_at = world.time + 5 SECONDS
		A.flight_plan_apply(D, H, A.flight_plan_reckon(D)[6])
		return
	// Nowhere to go: down on the first open ground, never a second try at once, which would force a crash.
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	if (A.currentspeed > A.landing_gear)
		seat?.wheel?.secondary_attack_self(H)
	if (world.time > A.force_landing_until)
		A.descend(H)

#undef AWAY_FLY_SPARE
#undef AWAY_FLY_GEARS
#undef AWAY_FLY_LAG
#undef AWAY_FLY_ROLL
#undef AWAY_FLY_CLIMB
#undef AWAY_FLY_FULL
