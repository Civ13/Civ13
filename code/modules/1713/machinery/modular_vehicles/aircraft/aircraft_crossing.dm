// ============================================================
// Flying a plane to another land (docs/aircraft-crossing.md)
// ------------------------------------------------------------
// A plane flown off a linked map edge (aircraft_edge.dm) crosses here: the
// flight charges fuel for the distance on acceptance. The bounded
// vehicle codec (extraction/vehicle_codec.dm, as hangars store it) and
// travels in the pilot's payload, and the crew follow as ordinary region
// travellers (region_travel.dm). The other world builds her in its open sky,
// in from the edge she flew in over, still flying the same way, and the pilot
// takes the controls again.
//
// A plane the codec cannot pack (too big, something aboard it cannot carry)
// stays with her original controls and crew. The whole party and plane
// leave only after their escrow is recorded.
// ============================================================

// Tiles in from the map edge a plane may set off from, and comes in at.
#define AIR_CROSSING_EDGE 8
// Seconds of cruise fuel a tile of the layout costs.
#define AIR_CROSSING_SECONDS_PER_TILE 20
// Deciseconds a plane built from a crossing waits in the air for her pilot.
#define AIR_CROSSING_HOLD 300

var/global/list/air_crossing_planes = list()

/obj/structure/vehicleparts/axis/aircraft
	// The crossing a plane built on arrival came on, so her crew find her.
	var/tmp/air_crossing = null
	// Until this world.time she holds steady in the air: no stall, no step.
	var/tmp/air_crossing_hold = 0
	// The pilot is choosing where to fly: the edge does not stall her meanwhile.
	var/tmp/air_crossing_asking = FALSE
	var/tmp/datum/travel_hold/air_departure_hold

/obj/structure/vehicleparts/axis/aircraft/Destroy()
	air_crossing_planes -= src
	return ..()

// The hidden gate a crossing plane's crew leave by.
/obj/structure/region_gate/air_crossing
	name = "open sky"
	desc = "Open sky beyond the edge of the land."
	invisibility = 101
	icon = null
	should_save = FALSE
	var/tmp/obj/structure/vehicleparts/axis/aircraft/airframe
	var/tmp/mob/living/human/pilot
	var/tmp/legs
	var/tmp/flight_id
	var/tmp/list/crew_tiles
	var/tmp/list/plane_record
	var/tmp/datum/extraction_vehicle_transfer/capture

/obj/structure/region_gate/air_crossing/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/air_crossing/travel_extra(mob/living/human/H)
	return H == pilot ? list("flight" = flight_id, "pilot" = 1, "plane" = plane_record) : list("flight" = flight_id)

/obj/structure/region_gate/air_crossing/departure_fast_escrow()
	return TRUE

/obj/structure/region_gate/air_crossing/departure_deferred_agent_notice()
	return FALSE

/obj/structure/region_gate/air_crossing/departure_whole_party()
	return TRUE

/obj/structure/region_gate/air_crossing/departure_in_place()
	return TRUE

/obj/structure/region_gate/air_crossing/departure_member_near(mob/living/human/H)
	return !QDELETED(airframe) && !QDELETED(H) && isturf(H.loc) && H.loc == crew_tiles[H]

/obj/structure/region_gate/air_crossing/departure_refused(mob/living/human/H)
	return airframe.air_crossing_crew_refusal(H)

/obj/structure/region_gate/air_crossing/departure_leave_behind(mob/living/human/H)
	if (H == pilot && airframe.wheel?.loc == H)
		return list(airframe.wheel)
	return null

/obj/structure/region_gate/air_crossing/departure_keyed_vehicle()
	return !QDELETED(airframe) && airframe.keyed_vehicle_id ? airframe : null

/obj/structure/region_gate/air_crossing/departure_prepare_party(list/ready)
	var/reason = airframe.air_crossing_refusal(pilot)
	if (reason)
		return reason
	// A glider has no engine: she glides across and burns nothing.
	var/need = airframe.engine ? airframe.air_crossing_fuel_need(legs, pilot) : 0
	var/fuel = airframe.engine ? airframe.air_crossing_fuel(need) : null
	if (airframe.engine && !fuel)
		return "She has too little fuel to reach that land and fly on after arrival."
	capture = new
	capture.ignore_ground = TRUE
	// A separate destination key store may lack this plane's ignition authority.
	capture.include_wiring = !airframe.keyed_vehicle_id
	capture.flight_crew = ready
	if (!capture.capture(airframe, TRUE, TRUE))
		return "She cannot make the flight: [capture.last_error || "the aircraft changed"]."
	var/datum/extraction_vehicle_codec/codec = new
	var/list/record = codec.encode(airframe, capture)
	if (!record)
		return "She cannot make the flight: [codec.last_error]."
	air_crossing_charge_fuel(record, fuel, need)
	var/list/carried_ids = vehicle_crossing_collect_source_ids(capture)
	plane_record = list("v" = 1, "record" = record, "name" = airframe.name, "dir" = airframe.dir, "gear" = airframe.currentspeed,
		"state" = airframe.flight_state, "from" = list(capture.origin.x, capture.origin.y, capture.origin.z),
		"source_id" = airframe.ensure_region_vehicle_id())
	if (carried_ids.len)
		plane_record["carried_ids"] = carried_ids
	if (isnum(airframe.air_edge_along))
		plane_record["along"] = airframe.air_edge_along
	// The autopilot's flight plan flies on in the next land (aircraft_autopilot.dm).
	if (islist(airframe.flight_plan))
		plane_record["plan"] = airframe.flight_plan.Copy()
	return null

/obj/structure/region_gate/air_crossing/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	if (H == pilot && airframe.wheel?.loc == H)
		H.remove_from_mob(airframe.wheel)
		airframe.wheel.forceMove(airframe.wheel.drivingchair)
	H.stop_pulling()
	if (H.buckled)
		H.buckled.unbuckle_mob()

/obj/structure/region_gate/air_crossing/departure_party_finished()
	log_game("Air crossing: [airframe.name] left for [destination] with [crew_tiles.len] aboard (flight [flight_id]).")
	for (var/obj/item/I in capture.cargo)
		qdel(I)
	for (var/obj/O in capture.parts - capture.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (istype(O, /obj/structure/vehicleparts/frame))
			O:broken = TRUE
		if (O != airframe)
			qdel(O)
	qdel(airframe)

// The source tank stays untouched during escrow. Only the destination's
// encoded tank pays for the cruise leg.
/proc/air_crossing_charge_fuel(list/record, fuel, amount)
	var/list/nodes = record["nodes"]
	if (!fuel || !nodes[1]["refs"]["engine"])
		return
	var/list/engine = nodes[nodes[1]["refs"]["engine"]]
	var/list/tank = nodes[engine["refs"]["fueltank"]]
	for (var/list/entry in tank["fuel"])
		if (entry["id"] != fuel)
			continue
		entry["volume"] -= amount
		if (entry["volume"] <= 0)
			tank["fuel"] -= list(entry)
		break

/obj/structure/region_gate/air_crossing/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/air_crossing/attack_ghost(mob/user)
	return

// TRUE when the continent has a standing flight level for planes to arrive in.
/// Returns TRUE when the continent place with this id has a flight route.
/proc/continent_flight(id)
	var/list/place = continent_place(id)
	return place && place.len >= 4 && place[4]

// TRUE when any frame of the plane is within AIR_CROSSING_EDGE of the map edge.
/// Returns TRUE when any frame is near the edge of the map.
/obj/structure/vehicleparts/axis/aircraft/proc/near_map_edge()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (T && (T.x <= AIR_CROSSING_EDGE || T.y <= AIR_CROSSING_EDGE || T.x > world.maxx - AIR_CROSSING_EDGE || T.y > world.maxy - AIR_CROSSING_EDGE))
			return TRUE
	return FALSE

// Fuel a second of cruise burns now, as burn_flight_fuel() would.
/// Returns the fuel burned per second at cruise for pilot.
/obj/structure/vehicleparts/axis/aircraft/proc/cruise_fuel_per_second(mob/pilot)
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	var/interval = aircraft_flight_interval(gear_interval(speeds) * aero_pace_factor(), TRUE, load_scale())
	return aircraft_flight_burn(flight_fuel_efficiency(E), TRUE, flight_fuel_node_scale(pilot), load_scale(), interval)

// The fuel a crossing of this many tiles of the layout burns.
/// Returns the fuel needed to cross the given number of tiles for pilot.
/obj/structure/vehicleparts/axis/aircraft/proc/air_crossing_fuel_need(tiles, mob/pilot)
	return round(cruise_fuel_per_second(pilot) * AIR_CROSSING_SECONDS_PER_TILE * tiles, 0.01)

// The fuel id in her tank that holds amount, or null.
/// Finds tank fuel with at least amount, optionally excluding the cruise fuel.
/obj/structure/vehicleparts/axis/aircraft/proc/fuel_holding(amount, except_fuel = null)
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents)
		return null
	for (var/F in E.fuels)
		if (F != except_fuel && E.fueltank.reagents.has_reagent(F, amount))
			return F
	return null

/// Chooses a cruise fuel whose debit leaves enough usable fuel for flight and engine upkeep on arrival.
/obj/structure/vehicleparts/axis/aircraft/proc/air_crossing_fuel(amount)
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank?.reagents)
		return null
	var/reserve = max(0.1, flight_burn_per_second() + engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE))
	var/fuel = fuel_holding(amount + reserve)
	if (fuel)
		return fuel
	// A separate accepted fuel can provide the reserve without splitting the cruise charge.
	for (var/F in E.fuels)
		if (E.fueltank.reagents.has_reagent(F, amount) && fuel_holding(reserve, F))
			return F
	return null

/// Returns why H is unfit to fly, both before and after the remote readiness checks.
/obj/structure/vehicleparts/axis/aircraft/proc/air_crossing_crew_refusal(mob/living/human/H)
	if (H.stat != CONSCIOUS || H.restrained())
		return "She cannot fly on: [H.real_name] cannot make the flight like this."
	return null

// Why she cannot fly to another land now, or null.
/// Returns the reason the pilot cannot set a crossing course, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/air_crossing_refusal(mob/living/human/pilot)
	if (!airborne())
		return "Take off first."
	if (!pilot || pilot != driver)
		return "Only the pilot can set the course."
	if (!near_map_edge())
		return "Fly out to the edge of the land first, within [AIR_CROSSING_EDGE] tiles of it."
	if (tow_in || tow_out)
		return "Cast off the tow line first."
	if (keyed_vehicle_id && (key_service_busy || !vehicle_key_service.ready_vehicle(src)))
		return "The aircraft ignition lock is not ready to travel."
	if (!transfer_bridge || !transfer_bridge.ready())
		return "No word can be sent across the sea right now."
	if (persistence_save_active())
		return "Wait a moment: the world is being saved."
	return null

// Gear, engine and course back as they were, with pilot at the controls.
/// Resumes the aircraft after a crossing with the given gear, putting pilot back at the controls.
/obj/structure/vehicleparts/axis/aircraft/proc/air_crossing_resume(gear, mob/living/human/pilot)
	if (engine)
		engine.on = TRUE
		engine.update_icon()
		// A fresh fuel and power chain: the rebuilt engine has none running.
		if (istype(engine, /obj/structure/engine/internal))
			var/obj/structure/engine/internal/E = engine
			E.start_running()
		sync_wing_engines()
	if (istype(pilot) && wheel && wheel.drivingchair && !QDELETED(pilot))
		pilot.forceMove(get_turf(wheel.drivingchair))
		wheel.drivingchair.buckle_mob(pilot)
	add_transporting(FALSE)
	currentspeed = max(stall_gear, gear)
	vehicle_m_delay = get_speed()
	moving = TRUE
	stall_seconds = 0
	edge_blocked = FALSE
	lastmovementloop = 0
	startmovementloop()

// Flies her to region id, tiles away. Null when she left, else why not. Sleeps.
/// Flies the aircraft across to the land id over the given tiles. Returns a refusal message when it cannot.
/obj/structure/vehicleparts/axis/aircraft/proc/air_cross(id, tiles, mob/living/human/pilot)
	if (air_departure_hold?.active())
		return "She is already waiting to cross."
	var/reason = air_crossing_refusal(pilot)
	if (reason)
		return reason
	var/need = air_crossing_fuel_need(tiles, pilot)
	if (!air_crossing_fuel(need))
		return "She has too little fuel to fly on: the crossing needs about [need] units plus enough to keep flying on arrival."
	var/list/peer = shard_group.peers[id]
	if (!peer)
		return "That land is not known here."
	if (shard_group.peer_transfers_held(id))
		return "No aircraft can land there for now: that land is closed to arrivals. Ask an admin."
	// Everyone aboard is held still and she is guarded until she leaves or
	// stays (travel_hold.dm).
	var/list/aboard = list(pilot)
	var/list/decks = list()
	for (var/mob/living/human/H in transporting)
		aboard |= H
	// Up in the sky storey her decks are not the ground under her: people
	// there may walk on under her while she waits (aircraft_surface_flight.dm).
	if (!aloft_on_surface())
		for (var/obj/O in components)
			var/turf/T = get_turf(O)
			if (T && !(T in decks))
				decks += T
	var/datum/travel_hold/held = travel_hold_begin(aboard, peer["name"], components.Copy(), decks, preserve_pull = TRUE)
	air_departure_hold = held
	var/list/held_engines = wing_engines()
	if (istype(engine, /obj/structure/engine/internal))
		held_engines |= engine
	for (var/obj/structure/engine/internal/E in held_engines)
		E.air_departure_hold = held
	try
		. = air_cross_on(id, tiles, pilot)
	catch(var/exception/e)
		log_game("Air crossing: [name]'s flight to [id] stopped: [e.name] ([e.file]:[e.line]).")
		. = "The flight could not be completed."
	travel_hold_end(held)
	for (var/obj/structure/engine/internal/E in held_engines)
		if (!QDELETED(E) && E.air_departure_hold == held)
			E.air_departure_hold = null
	if (!QDELETED(src) && air_departure_hold == held)
		air_departure_hold = null

// The rest of air_cross(), with everyone aboard held still.
/// Continues a crossing to the peer land id once fuel and the peer are checked.
/obj/structure/vehicleparts/axis/aircraft/proc/air_cross_on(id, tiles, mob/living/human/pilot)
	var/list/peer = shard_group.peers[id]
	var/reason
	if (peer["state"] != "UP")
		var/woke = shard_group.wake_peer(id, pilot)
		if (woke)
			return woke
		if (QDELETED(src))
			return "The flight was called off."
		reason = air_crossing_refusal(pilot)
		if (reason)
			return reason
	reason = transfer_bridge.travel_build_problem(id)
	if (reason)
		return reason
	reason = air_crossing_refusal(pilot)
	if (reason)
		return reason
	return air_cross_crew(id, tiles, pilot)

/// Sends the pilot and everyone aboard in one escrow, with the pilot carrying the plane.
/obj/structure/vehicleparts/axis/aircraft/proc/air_cross_crew(id, tiles, mob/living/human/pilot)
	var/list/crew = list(pilot)
	for (var/mob/living/M in transporting)
		if (!ishuman(M))
			return "She cannot fly that far with [M] aboard."
		crew |= M
	for (var/mob/living/human/H in crew)
		if (H.client ? IsGuestKey(H.client.key) : !away_flying_account(H, id))
			return "She cannot fly on: only players with a BYOND account can make the flight."
		var/refused = air_crossing_crew_refusal(H)
		if (refused)
			return refused
	var/obj/structure/region_gate/air_crossing/gate = new(null)
	gate.destination = id
	gate.airframe = src
	gate.pilot = pilot
	gate.legs = tiles
	gate.flight_id = "[ckey(shard_group.region) || "world"]-[num2text(world.realtime, 20)]-[rand(1000, 9999)]"
	gate.crew_tiles = list()
	for (var/mob/living/human/H in crew)
		if (H.client)
			H.record_persistence_owner()
		else
			H.persistence_owner_ckey = away_flying_account(H, id)
		gate.crew_tiles[H] = H.loc
	var/list/party
	try
		party = gate.depart_party(crew)
	catch(var/exception/e)
		qdel(gate)
		throw e
	qdel(gate)
	if (length(party["departed"]) == crew.len)
		return null
	var/list/stayed = party["stayed"]
	var/reason = stayed[pilot]
	for (var/mob/living/human/H in crew)
		if (stayed[H])
			reason = reason || stayed[H]
			to_chat(H, SPAN_WARNING("You stay aboard: [stayed[H]]"))
	return reason || "Nobody could make the flight."

// The level planes fly in on here: the surface, where they fly as a storey of
// the sky (aircraft_surface_flight.dm); on a map whose top level is open sky,
// the lowest level of open sky with ground under it. Null when none.
/// Returns the level used for flights between continents, or null if none is free.
/proc/air_crossing_flight_z()
	var/surface = building_base_maxz()
	var/turf/middle = locate(max(1, round(world.maxx / 2)), max(1, round(world.maxy / 2)), surface)
	if (middle && !istype(middle, /turf/sky/building) && flight_on_surface(surface))
		return surface
	// A few points, so a building standing at one of them does not hide the level.
	for (var/z = 2, z <= world.maxz, z++)
		for (var/list/at in list(list(0.5, 0.5), list(0.1, 0.1), list(0.9, 0.9), list(0.1, 0.9), list(0.9, 0.1)))
			var/turf/T = locate(max(1, round(world.maxx * at[1])), max(1, round(world.maxy * at[2])), z)
			if (istype(T, /turf/sky/building))
				return z
	return null

// TRUE when a well formed plane record of a payload.
/// Returns TRUE when the stored plane data is valid for an air crossing.
/proc/air_crossing_plane_ok(list/plane)
	if (!islist(plane) || plane["v"] != 1 || !islist(plane["record"]) || !istext(plane["name"]) || length(plane["name"]) > 80)
		return FALSE
	if (!(plane["dir"] in cardinal) || !isnum(plane["gear"]) || plane["gear"] < 0 || plane["gear"] > 10)
		return FALSE
	if (!(plane["state"] in list(AIRCRAFT_LOW, AIRCRAFT_CRUISE)))
		return FALSE
	if (!isnull(plane["along"]) && (!isnum(plane["along"]) || plane["along"] < 0 || plane["along"] > 1))
		return FALSE
	if (!isnull(plane["plan"]) && !flight_plan_ok(plane["plan"]))
		return FALSE
	if (!isnull(plane["source_id"]) && !vehicle_crossing_source_id_ok(plane["source_id"]))
		return FALSE
	if (!vehicle_crossing_carried_ids_ok(plane["carried_ids"]))
		return FALSE
	var/list/from = plane["from"]
	if (!islist(from) || from.len != 3)
		return FALSE
	for (var/v in from)
		if (!isnum(v) || v < 1 || v > 2000 || v != round(v))
			return FALSE
	var/datum/extraction_vehicle_codec/codec = new
	return codec.validate(plane["record"], include_wiring = TRUE)

/// Returns TRUE when the air crossing payload P is valid.
/proc/air_crossing_payload_ok(list/P)
	if (isnull(P["flight"]))
		return isnull(P["plane"]) && isnull(P["pilot"])
	if (!istext(P["flight"]) || !length(P["flight"]) || length(P["flight"]) > 64)
		return FALSE
	if (!isnull(P["pilot"]) && P["pilot"] != 1)
		return FALSE
	return isnull(P["plane"]) || air_crossing_plane_ok(P["plane"])

/// Returns the aircraft currently flying the given air crossing flight, or null.
/proc/air_crossing_find(flight)
	for (var/obj/structure/vehicleparts/axis/aircraft/A in air_crossing_planes.Copy())
		if (QDELETED(A))
			air_crossing_planes -= A
		else if (A.air_crossing == flight)
			return A
	return null

// Builds the plane of a payload at pivot (her axis), flying, holding for her
// pilot. Returns the aircraft, or null.
/// Rebuilds a stored plane at pivot for the given flight. Returns the aircraft, or null.
/proc/air_crossing_build(list/plane, turf/pivot, flight)
	if (!istype(pivot))
		return null
	// On the surface she flies in over the ground as a storey of the sky (aircraft_surface_flight.dm).
	var/on_surface = !istype(pivot, /turf/sky/building) && flight_on_surface(pivot.z)
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	codec.allow_sky = TRUE
	codec.aloft = on_surface
	var/obj/structure/vehicleparts/axis/aircraft/A = codec.decode(plane["record"], pivot, include_wiring = TRUE)
	if (!istype(A))
		if (A)
			qdel(A)
		return null
	// Decode builds account-owned parts; a plane in the world is saved with it.
	for (var/obj/O in vehicle_storage_objects(codec.built))
		O.should_save = initial(O.should_save)
	A.should_save = initial(A.should_save)
	A.ensure_region_vehicle_id()
	// On the surface she boards only what she brought: not whatever stands on the ground under her.
	if (on_surface)
		A.aloft_board_only = codec.built
	else
		A.add_transporting(FALSE)
	A.air_crossing = flight
	A.air_crossing_hold = world.time + AIR_CROSSING_HOLD
	if (islist(plane["plan"]))
		A.flight_plan = plane["plan"]
		A.autopilot_dir = null
		A.autopilot_height = null
	A.set_flight_state(plane["state"])
	A.aloft_board_only = null
	// An experimental plane keeps counting its use here (demonstrations.dm).
	if (A.experimental_node)
		A.experimental_use_watch()
	if (flight)
		air_crossing_planes |= A
	return A

// Where her pivot goes: in from the edge she flies in over (the side behind her
// heading), along it at the nearest clear spot to where she left the other map.
/// Returns the turf where a crossing plane should be placed, or null if no level is available.
/proc/air_crossing_anchorage(list/plane)
	var/z = air_crossing_flight_z()
	if (!z)
		return null
	var/list/from = plane["from"]
	var/side = turn(plane["dir"], 180)
	var/along_max = (side == NORTH || side == SOUTH) ? world.maxx : world.maxy
	var/along = (side == NORTH || side == SOUTH) ? from[1] : from[2]
	if (isnum(plane["along"]))
		along = 1 + round(plane["along"] * (along_max - 1))
	along = clamp(along, AIR_CROSSING_EDGE, along_max - AIR_CROSSING_EDGE)
	var/depth = AIR_CROSSING_EDGE
	for (var/offset = 0, offset <= along_max, offset += 3)
		for (var/sign in list(1, -1))
			var/a = along + offset * sign
			if (a < AIR_CROSSING_EDGE || a > along_max - AIR_CROSSING_EDGE)
				continue
			var/turf/T
			switch (side)
				if (NORTH) T = locate(a, world.maxy - depth, z)
				if (SOUTH) T = locate(a, 1 + depth, z)
				if (EAST) T = locate(world.maxx - depth, a, z)
				else T = locate(1 + depth, a, z)
			if (T && air_crossing_clear(plane["record"], T))
				return T
	return null

// TRUE when every root part of the record would stand on empty open sky, or on
// the surface, over ground low enough to fly in over with no other plane up there.
/// Returns TRUE when the tiles a stored plane record needs around pivot are free.
/proc/air_crossing_clear(list/record, turf/pivot)
	var/on_surface = !istype(pivot, /turf/sky/building) && flight_on_surface(pivot.z)
	for (var/list/N in record["nodes"])
		if (N["parent"])
			continue
		var/turf/T = locate(pivot.x + N["dx"], pivot.y + N["dy"], pivot.z)
		if (on_surface)
			if (!T || T.density || aircraft_ground_top(T) >= AIRCRAFT_SURFACE_CEILING)
				return FALSE
			for (var/obj/structure/vehicleparts/frame/F in T)
				return FALSE
			continue
		if (!istype(T, /turf/sky/building))
			return FALSE
		for (var/atom/movable/O in T) // any storey: a crossing needs the whole tile clear
			if (!istype(O, /atom/movable/lighting_overlay))
				return FALSE
	return TRUE

// Where an arriving (or refused) crew member of a flight appears.
/// Returns the turf where an arriving crossing flight lands, or null.
/proc/air_crossing_arrival_turf(list/P, incoming)
	if (!islist(P) || !istext(P["flight"]))
		return null
	var/obj/structure/vehicleparts/axis/aircraft/A = air_crossing_find(P["flight"])
	if (!A && islist(P["plane"]))
		var/list/plane = P["plane"]
		var/turf/pivot = null
		if (!incoming)
			var/list/from = plane["from"]
			var/turf/back = locate(from[1], from[2], from[3])
			if (back && air_crossing_clear(plane["record"], back))
				pivot = back
		if (!pivot)
			pivot = air_crossing_anchorage(plane)
		if (pivot)
			A = air_crossing_build(plane, pivot, P["flight"])
		if (A)
			log_game("Air crossing: [plane["name"]] [incoming ? "flew in" : "came back"] at [pivot.x],[pivot.y],[pivot.z] (flight [P["flight"]]).")
		else
			message_admins("Air crossing: no clear sky for [html_encode(plane["name"])]; she was lost and her crew set down on the ground.")
			log_game("Air crossing: no clear sky for [plane["name"]] (flight [P["flight"]]).")
			return null
	if (!A)
		return null
	var/list/frames = A.frames()
	return frames.len ? get_turf(pick(frames)) : get_turf(A)

// Seats the crew member: the pilot takes the controls and she flies on.
/// Handles human H arriving on a crossing flight with payload P.
/proc/air_crossing_arrived(mob/living/human/H, list/P, incoming)
	if (!istype(H) || !islist(P) || !istext(P["flight"]))
		return
	var/obj/structure/vehicleparts/axis/aircraft/A = air_crossing_find(P["flight"])
	if (!A || get_dist(H, A) >= VEHICLE_MAX_TURNING_SQUARE)
		to_chat(H, SPAN_WARNING("There was no clear sky to bring the plane in. You were set down here."))
		return
	// Aboard her in the sky storey, not on the ground under her (aircraft_surface_flight.dm).
	if (A.aloft_on_surface())
		aloft_mark(H, A)
	A.add_transporting(FALSE)
	// The pilot carries her and takes the controls; if the pilot could not
	// come, whoever brought her does.
	if ((P["pilot"] || islist(P["plane"])) && !A.driver)
		var/list/plane = P["plane"]
		A.air_crossing_hold = 0
		A.air_crossing_resume(islist(plane) ? plane["gear"] : A.stall_gear, H)
		if (incoming && A.flight_plan)
			to_chat(H, SPAN_NOTICE("Land comes into sight below. The autopilot flies on with the flight plan to [A.flight_plan["runway"]] at [A.flight_plan["place"]]."))
		else
			A.flight_plan = null
			to_chat(H, SPAN_NOTICE(incoming ? "Land comes into sight below. You have the controls." : "The flight was turned back. You are over the place you set out from, and you have the controls."))
	else
		air_crossing_seat_passenger(A, H)
		to_chat(H, SPAN_NOTICE(incoming ? "Land comes into sight below." : "The flight was turned back."))

/// Sits passenger H down on a free seat aboard A, nearest first. Returns TRUE when seated.
/proc/air_crossing_seat_passenger(obj/structure/vehicleparts/axis/aircraft/A, mob/living/human/H)
	if (!A || !istype(H) || QDELETED(H) || H.buckled)
		return FALSE
	var/obj/structure/bed/chair/best = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.axis != A)
			continue
		for (var/obj/structure/bed/chair/C in get_turf(F)) // any storey: vehicle_ground_leaves() checks the storey
			if (C.buckled_mob || vehicle_ground_leaves(C, get_turf(F), A) || istype(C, /obj/structure/bed/chair/drivers))
				continue
			if (!best || get_dist(H, C) < get_dist(H, best))
				best = C
	if (!best)
		return FALSE
	H.forceMove(get_turf(best))
	best.buckle_mob(H)
	return H.buckled == best

/// Replays a journaled aircraft crossing departure against an older checkpoint save.
/proc/air_crossing_replayed(mob/living/human/H, list/P)
	if (!islist(P) || !islist(P["plane"]) || !air_crossing_plane_ok(P["plane"]))
		return
	var/list/plane = P["plane"]
	var/source_id = plane["source_id"] || plane["record"]?["nodes"]?[1]?["scalars"]?["keyed_vehicle_id"]
	var/expected_type = text2path(plane["record"]?["nodes"]?[1]?["type"])
	var/obj/structure/vehicleparts/axis/aircraft/A = vehicle_crossing_find_checkpoint_axis(source_id, expected_type)
	if (!istype(A))
		log_game("Air crossing: skipped departure cleanup for flight [P["flight"]]; checkpoint aircraft [source_id || "untagged"] was not present.")
		return
	if (vehicle_crossing_replay_strip(A, plane["carried_ids"], H))
		log_game("Air crossing: replayed [plane["name"]]'s departure (flight [P["flight"]]); she leaves again.")

#undef AIR_CROSSING_EDGE
#undef AIR_CROSSING_SECONDS_PER_TILE
#undef AIR_CROSSING_HOLD
