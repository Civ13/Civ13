/mob/living/human/aircraft_lock_probe/New()
	return

// Flying between continents (aircraft_crossing.dm): routes from the shared
// layout, packing a flying plane into a record, and building her again in
// open sky in from the edge she flies in over.
/proc/aircraft_crossing_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 2)
			if (!istype(T, /turf/sky/building))
				new /turf/sky/building(T)
	map.terrain_heights_cache = aircraft_probe_heights(list(), "0")
	// ---- Routes ----
	aircraft_check(continent_flight("gaia") && continent_flight("northamerica") && !continent_flight("far1"), "planes fly to continents with a flight level only")
	var/old_region = shard_group.region
	var/old_enabled = shard_group.enabled
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	shard_group.peers["northamerica"] = list("name" = "North America", "kind" = "SURFACE", "state" = "UP")
	shard_group.peers["europe"] = list("name" = "Europe", "kind" = "SURFACE", "state" = "UP")
	shard_group.peers["southamerica"] = list("name" = "South America", "kind" = "SURFACE", "state" = "STOPPED")
	shard_group.region = "gaia"

	// ---- Leaving ----
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(8, 40, 2))
	var/obj/structure/engine/internal/E = A.engine
	E.fueltank.reagents.add_reagent(E.fuels[1], 100, safety = TRUE)
	aircraft_check(findtext(A.air_crossing_refusal(null), "Take off first"), "a plane on the ground cannot fly to another land")
	A.set_flight_state(AIRCRAFT_CRUISE)
	aircraft_check(findtext(A.air_crossing_refusal(null), "Only the pilot"), "only the pilot sets the course")
	aircraft_check(!A.near_map_edge(), "in the middle of the map she is not near the edge")
	var/obj/structure/vehicleparts/axis/aircraft/N = build_light_plane(locate(8, 54, 2))
	N.set_flight_state(AIRCRAFT_CRUISE)
	aircraft_check(N.near_map_edge(), "within 8 tiles of the edge she is")
	var/per_second = A.cruise_fuel_per_second(null)
	aircraft_check(per_second > 0 && A.fuel_holding(per_second * 20 * 6) && !A.fuel_holding(1000), "a flight's fuel is reckoned from cruise burn ([per_second] a second)")
	var/old_turf = get_turf(A)
	// An experimental plane keeps its use left across the crossing (demonstrations.dm).
	A.make_experimental("powered_flight")
	A.experimental_use_left = 3000
	var/obj/item/vehicle_key/flight_key = vehicle_key_service.issue_constructed(A, old_turf)
	var/list/flight_key_wire = flight_key ? region_travel_worn_entry(flight_key) : null
	var/flight_key_item_id = flight_key?.extraction_item_id
	var/flight_lock_id = A.keyed_vehicle_id
	aircraft_check(flight_key?.matches(A) && vehicle_key_service.ready_vehicle(A), "a keyed aircraft has an independent committed source lock")
	qdel(flight_key)
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(A)
	aircraft_check(islist(record), "a flying, empty, stopped plane packs into a record ([codec.last_error || "ok"])")
	var/size = record ? length(json_encode(record)) : 0
	aircraft_check(record && size < 40000, "the record fits a travel payload ([size] bytes)")
	aircraft_check(get_turf(A) == old_turf && A.airborne() && !QDELETED(A), "packing moves and deletes nothing")
	var/list/plane = list("v" = 1, "record" = record, "name" = A.name, "dir" = NORTH, "gear" = 3, "state" = AIRCRAFT_CRUISE, "from" = list(8, 40, 2))
	aircraft_check(air_crossing_plane_ok(plane), "the plane record is well formed")
	aircraft_check(air_crossing_payload_ok(list("flight" = "gaia-1-2", "pilot" = 1, "plane" = plane)) && air_crossing_payload_ok(list("flight" = "gaia-1-2")) && air_crossing_payload_ok(list()), "payloads with and without her are accepted")
	var/list/bad = plane.Copy()
	bad["state"] = AIRCRAFT_GROUND
	aircraft_check(!air_crossing_payload_ok(list("flight" = "gaia-1-2", "plane" = bad)) && !air_crossing_payload_ok(list("plane" = plane)) && !air_crossing_payload_ok(list("flight" = "x", "pilot" = 2)), "malformed ones are refused")
	// Take her out of the sky as a crossing does.
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	transfer.capture(A, TRUE)
	for (var/obj/O in transfer.parts)
		if (O != A)
			qdel(O)
	qdel(A)
	qdel(N)

	// ---- Arriving ----
	aircraft_check(air_crossing_flight_z() == 2, "planes arrive on the open-air level")
	var/turf/pivot = air_crossing_anchorage(plane)
	aircraft_check(pivot && pivot.z == 2 && pivot.y == 9, "flying north, she comes in over the south edge ([pivot ? "[pivot.x],[pivot.y]" : "none"])")
	var/list/along_plane = plane.Copy()
	along_plane["along"] = 1
	var/turf/along_pivot = air_crossing_anchorage(along_plane)
	aircraft_check(along_pivot && along_pivot.y == 9 && along_pivot.x == 12, "flown off an edge, she comes in at the place along it her line reaches, kept off the corner ([along_pivot ? "[along_pivot.x],[along_pivot.y]" : "none"])")
	var/obj/structure/vehicleparts/axis/aircraft/B = air_crossing_build(plane, pivot, "gaia-1-2")
	aircraft_check(istype(B) && B.airborne() && B.flight_state == AIRCRAFT_CRUISE && aircraft_frames_z(B, 2), "she is built flying on the open-air level")
	aircraft_check(B && air_crossing_find("gaia-1-2") == B && B.air_crossing_hold > world.time, "and holds steady for her crew")
	aircraft_check(B && B.experimental_node == "powered_flight" && B.experimental_use_left == 3000 && B.experimental_use_watching, "an experimental plane arrives still experimental, with its use left, still counting")
	var/obj/structure/engine/internal/BE = B ? B.engine : null
	aircraft_check(BE && BE.fueltank && BE.fueltank.reagents.total_volume >= 99, "her fuel came with her ([BE && BE.fueltank ? BE.fueltank.reagents.total_volume : 0])")
	aircraft_check(B && B.keyed_vehicle_id == flight_lock_id && BE?.key_axis == B, "the installed aircraft keeps the lock on its real engine")
	if (BE && flight_key_wire)
		var/datum/extraction_account_store/source_store = vehicle_key_service.store
		var/datum/extraction_account_store/destination_store = new
		destination_store.root = "data/aircraft_destination_key_probe/"
		var/previous_region = shard_group.region
		shard_group.region = "northamerica"
		vehicle_key_service.store = destination_store
		try
			var/mob/living/human/aircraft_lock_probe/key_pilot = new(pivot)
			var/obj/item/vehicle_key/received = region_travel_make_worn(flight_key_wire[1], flight_key_wire[2], pivot)
			received.forceMove(key_pilot)
			aircraft_check(received.matches(B) && !B.key_access(key_pilot), "an aircraft cannot use the matching key without destination lock authority")
			var/tid = "13579bdf02468ace13579bdf02468ace13579bdf02468ace13579bdf02468ace"
			var/list/proof = list("transfer_id" = tid, "source" = previous_region, "destination" = shard_group.region, "vehicle" = flight_lock_id, "generation" = B.key_generation, "issued_key" = flight_key_item_id)
			aircraft_check(vehicle_key_service.accept_crossing_lock(tid, proof) && B.key_access(key_pilot), "the original aircraft key works after the committed destination lock is installed")
			qdel(key_pilot)
		catch (var/exception/e)
			vehicle_key_service.store = source_store
			shard_group.region = previous_region
			throw e
		vehicle_key_service.store = source_store
		shard_group.region = previous_region
	aircraft_check(B && !air_crossing_clear(record, pivot), "the sky she fills is no longer clear")
	B.air_crossing_hold = 0
	var/run_before = BE.run_generation
	B.air_crossing_resume(3, null)
	aircraft_check(B.moving && B.currentspeed >= B.stall_gear && BE.on, "she flies on with her engine running")
	aircraft_check(BE.run_generation > run_before, "her engine's running loop starts again, not only marked on")
	var/mob/living/human/passenger = new(pivot)
	var/seated = air_crossing_seat_passenger(B, passenger)
	var/has_seat = FALSE
	for (var/obj/structure/vehicleparts/frame/PF in B.components)
		for (var/obj/structure/bed/chair/PC in get_turf(PF))
			if (!istype(PC, /obj/structure/bed/chair/drivers))
				has_seat = TRUE
	aircraft_check(seated || !has_seat, "a passenger is sat down on a free seat aboard")
	qdel(passenger)
	qdel(B)

	// ---- Arriving over the surface (aircraft_surface_flight.dm) ----
	// Where the surface is not open sky she flies in as a storey of the sky over
	// the ground: the people and things under her stay on the ground.
	var/turf/ground_pivot = locate(12, 20, 1)
	var/mob/living/aircraft_probe/under = new(ground_pivot)
	var/obj/item/litter = new /obj/item(ground_pivot)
	aircraft_check(air_crossing_clear(record, ground_pivot), "open ground with people on it is clear to fly in over")
	var/obj/structure/aircraft_probe_wall/tall = new(locate(13, 20, 1))
	aircraft_check(air_crossing_clear(record, ground_pivot), "a wall low under her is no bar either")
	qdel(tall)
	var/obj/structure/vehicleparts/axis/aircraft/SB = air_crossing_build(plane, ground_pivot, "gaia-1-3")
	aircraft_check(istype(SB) && SB.flight_state == AIRCRAFT_CRUISE && aircraft_aloft(SB), "she is built flying on the surface, up in the sky storey ([SB ? "state [SB.flight_state] z [SB.flight_z()] own [SB.flies_on_own_level()] frames1 [aircraft_frames_z(SB, 1)]" : "not built"])")
	aircraft_check(SB && !under.aloft_in && !litter.aloft_in && !(under in SB.transporting) && !(litter in SB.transporting), "nobody and nothing on the ground under her is taken aboard")
	aircraft_check(SB && !air_crossing_clear(record, ground_pivot), "where she flies no second plane comes in")
	var/mob/living/human/arriving = aircraft_bailout_human(get_turf(SB))
	var/list/arrival = list("flight" = "gaia-1-3", "pilot" = 0)
	air_crossing_arrived(arriving, arrival, TRUE)
	aircraft_check(SB && arriving.aloft_in == SB && (arriving in SB.transporting), "her crew arrive aboard her, not on the ground under her")
	qdel(arriving)
	qdel(under)
	qdel(litter)
	if (SB)
		air_crossing_planes -= SB
		for (var/atom/movable/part in SB.components.Copy())
			if (part != SB)
				qdel(part)
		qdel(SB)

	// ---- Over linked edges (aircraft_edge.dm) ----
	var/list/R = air_edge_route("europe", "east", 0.5)
	aircraft_check(islist(R) && R[1] == "asia" && R[2] == "west" && R[3] == 0.5 && R[4] == 1, "off Europe's east edge she flies straight into Asia, one leg ([islist(R) ? jointext(R, ",") : R])")
	R = air_edge_route("northamerica", "east", 0.64)
	aircraft_check(islist(R) && R[1] == "gaia" && R[2] == "west" && R[4] == 3, "off North America's east edge in line with Gaia she is carried over the Atlantic to Gaia's west edge ([islist(R) ? jointext(R, ",") : R])")
	R = air_edge_route("northamerica", "east", 0.1)
	aircraft_check(islist(R) && R[1] == "africa" && R[2] == "west" && R[4] == 6 && abs(R[3] - 0.1 / 0.42) < 0.01, "further south she crosses the whole Atlantic to Africa ([islist(R) ? jointext(R, ",") : R])")
	R = air_edge_route("gaia", "east", 0.5)
	aircraft_check(islist(R) && R[1] == "europe" && R[2] == "west" && R[4] == 4, "off Gaia's east edge she flies on to Europe ([islist(R) ? jointext(R, ",") : R])")
	R = air_edge_route("europe", "north", 0.5)
	aircraft_check(istext(R) && findtext(R, "sea"), "north over the Arctic there is nothing to land on ([R])")
	R = air_edge_route("far1", "north", 0.5)
	aircraft_check(istext(R), "a land off the table has nothing beyond its edges ([R])")
	var/list/edge_plane = plane.Copy()
	edge_plane["along"] = 0.25
	aircraft_check(air_crossing_plane_ok(edge_plane), "an edge flight's place along the arrival edge travels with her")
	edge_plane["along"] = 2
	aircraft_check(!air_crossing_plane_ok(edge_plane), "a place along that is off the edge is refused")
	// The autopilot's flight plan rides in her record (aircraft_autopilot.dm).
	edge_plane["along"] = 0.25
	edge_plane["plan"] = list("to" = "asia", "place" = "Asia", "runway" = "RWY 09", "land" = EAST, "tx" = 20, "ty" = 30, "legs" = list(list("europe", "east", 0.5)))
	aircraft_check(air_crossing_plane_ok(edge_plane), "a flight plan travels with her over the edge")
	edge_plane["plan"] = list("to" = "asia", "legs" = "everywhere")
	aircraft_check(!air_crossing_plane_ok(edge_plane), "a malformed flight plan is refused")
	edge_plane -= "plan"
	shard_group.edge_travel_oceans = TRUE
	shard_group.region = "far1"
	var/obj/structure/vehicleparts/axis/aircraft/EP = build_light_plane(locate(6, 1, 2))
	var/obj/structure/engine/internal/EPE = EP.engine
	EPE.fueltank.reagents.add_reagent(EPE.fuels[1], 100, safety = TRUE)
	EPE.on = TRUE
	EP.set_flight_state(AIRCRAFT_CRUISE)
	EP.moving = TRUE
	EP.currentspeed = EP.speeds
	aircraft_check(!EP.do_vehicle_check() && EP.edge_blocked && !EP.air_crossing_asking, "with edge travel on, an edge with nothing beyond still stops her")
	qdel(EP)

	// ---- Word sent ahead (aircraft_edge_approach.dm, edge_approach.dm) ----
	shard_group.region = "europe"
	shard_group.peers["asia"] = list("name" = "Asia", "kind" = "SURFACE", "state" = "UP")

	// ---- Flight plans over the edges (aircraft_autopilot.dm) ----
	var/list/FR = flight_plan_route("europe", "africa")
	aircraft_check(length(FR) == 2 && FR[1][1] == "europe" && FR[1][2] == "east" && FR[2][1] == "asia" && FR[2][2] == "west", "Europe to Africa plans two legs, east into Asia and out over Asia's west edge ([json_encode(FR)])")
	var/list/known_peers = shard_group.peers
	shard_group.peers = list()
	aircraft_check(length(flight_plan_route("europe", "asia")) == 1 && isnull(flight_plan_route("europe", "africa")), "a plan never crosses a land this world does not know, but may end in one")
	shard_group.peers = known_peers
	shard_group.peers["asia"]["air_strips"] = aircraft_runway_clean_advert(list("size" = list(400, 300), "runways" = list(list("RWY 09", EAST, 20, 150))))
	aircraft_check(flight_plan_land_size("asia")[1] == 400 && flight_plan_land_size("nowhere")[1] > 0, "a plan reckons a land's size from its advert, else a guess")
	var/obj/structure/vehicleparts/axis/aircraft/FP = build_light_plane(locate(8, 30, 2))
	var/mob/living/aircraft_probe/fp_pilot = new(locate(8, 30, 2))
	FP.driver = fp_pilot
	FP.set_flight_state(AIRCRAFT_CRUISE)
	FP.dir = EAST
	FP.moving = TRUE
	FP.currentspeed = FP.stall_gear
	FP.flight_plan = list("to" = "asia", "place" = "Asia", "runway" = "RWY 09", "land" = EAST, "tx" = 20, "ty" = 150, "legs" = list(list("europe", "east", 0.1)))
	FP.wheel.lastdirchange = -100
	FP.flight_plan_step()
	aircraft_check(FP.dir == SOUTH && FP.currentspeed == FP.top_gear() && FP.target_altitude >= AIRCRAFT_SURFACE_CEILING, "on a leg the autopilot climbs to cruise, opens the throttle and turns along the edge toward its stretch")
	FP.dir = EAST
	FP.autopilot_dir = EAST
	FP.flight_plan["legs"] = list(list("europe", "east", (FP.ils_centre()[2] - 1) / (world.maxy - 1)))
	FP.wheel.lastdirchange = -100
	FP.flight_plan_step()
	aircraft_check(FP.dir == EAST && FP.flight_plan, "in line with its stretch it flies straight on for the edge")
	FP.target_altitude -= 3
	FP.flight_plan_step()
	aircraft_check(isnull(FP.flight_plan), "Descend of the pilot's own takes the controls back and ends the plan")
	FP.flight_plan = list("to" = "asia", "place" = "Asia", "runway" = "RWY 09", "land" = EAST, "tx" = 20, "ty" = 150, "legs" = list(list("europe", "east", 0.5)))
	FP.flight_plan["legs"] = list(list("africa", "east", 0.5))
	FP.flight_plan_step()
	aircraft_check(isnull(FP.flight_plan), "in a land the plan does not cross, the autopilot hands back")
	FP.flight_plan = list("to" = "asia", "place" = "Asia", "runway" = "RWY 09", "land" = EAST, "tx" = 20, "ty" = 150, "legs" = list(list("europe", "east", 0.5)))
	FP.edge_blocked = TRUE
	FP.flight_plan_tick()
	aircraft_check(isnull(FP.flight_plan), "a plan held at an edge it cannot cross hands back rather than stall there")
	FP.edge_blocked = FALSE
	for (var/atom/movable/part in FP.components.Copy())
		if (part != FP)
			qdel(part)
	qdel(FP)
	qdel(fp_pilot)
	var/obj/structure/vehicleparts/axis/aircraft/WA = build_light_plane(locate(8, 30, 2))
	var/obj/structure/engine/internal/WAE = WA.engine
	WAE.fueltank.reagents.add_reagent(WAE.fuels[1], 100, safety = TRUE)
	WA.set_flight_state(AIRCRAFT_CRUISE)
	WA.dir = EAST
	WA.air_approach_tick()
	var/list/WR = WA.edge_approach_reading()
	aircraft_check(WR && WR["id"] == "asia" && WR["place"] == "Asia" && WR["state"] == "READY" && WR["tiles"] == world.maxx - 11, "heading east off Europe, the radio names Asia ahead, ready ([WR ? "[WR["place"]] [WR["state"]] [WR["tiles"]] [WR["why"]]" : "nothing"])")
	aircraft_check(islist(edge_approach_lands) && islist(edge_approach_lands["asia"]) && !isnull(edge_approach_lands["asia"]["asked"]), "word is sent ahead to Asia once")
	var/asked_at = edge_approach_lands["asia"]["asked"]
	WA.air_approach_tick()
	aircraft_check(edge_approach_lands["asia"]["asked"] == asked_at, "a second look ahead sends no second word")
	shard_group.peers["asia"]["state"] = "ASLEEP"
	WA.air_approach_tick()
	WR = WA.edge_approach_reading()
	aircraft_check(WR && WR["state"] == "CLOSED" && findtext(WR["why"], "nobody answers"), "a sleeping land nobody can wake reads closed ([WR ? WR["why"] : "nothing"])")
	shard_group.peers["asia"]["state"] = "UP"
	shard_group.peers["asia"]["transfers_held"] = TRUE
	WA.air_approach_tick()
	WR = WA.edge_approach_reading()
	aircraft_check(WR && WR["state"] == "CLOSED" && findtext(WR["why"], "closed to arrivals"), "a land closed to arrivals reads closed")
	shard_group.peers["asia"]["transfers_held"] = FALSE
	WAE.fueltank.reagents.clear_reagents()
	WA.air_approach_tick()
	WR = WA.edge_approach_reading()
	aircraft_check(WR && WR["state"] == "CLOSED" && (findtext(WR["why"], "too little fuel") || findtext(WR["why"], "no word")), "with an empty tank the flight is refused before the edge ([WR ? WR["why"] : "nothing"])")
	WA.dir = SOUTH
	WA.set_flight_state(AIRCRAFT_GROUND)
	WA.air_approach_tick()
	aircraft_check(isnull(WA.edge_approach_reading()), "on the ground nothing is reckoned ahead")
	// Calling ahead before setting out (edge_approach.dm): from the ground, the
	// lands over each edge; only a verified player may call, and only another land.
	var/list/CP = WA.air_call_ahead_places()
	var/asia_label = null
	for (var/label in CP)
		if (CP[label] == "asia")
			asia_label = label
	aircraft_check(asia_label && findtext(asia_label, "Asia") && findtext(asia_label, "east edge"), "on the ground the ILS offers to send word ahead to Asia over the east edge ([asia_label || json_encode(CP)])")
	var/mob/living/human/word_sender = aircraft_bailout_human(locate(8, 30, 1))
	aircraft_check(findtext(edge_call_ahead_refusal(word_sender), "Discord-verified"), "an unverified player cannot send word ahead")
	edge_approach_lands = null
	aircraft_check(edge_call_ahead_send(word_sender, "asia") == "asia" && islist(edge_approach_lands) && islist(edge_approach_lands["asia"]), "word sent ahead asks Asia through the same once-a-minute ask")
	aircraft_check(isnull(edge_call_ahead_send(word_sender, "europe")), "no word is sent to the land you are in")
	aircraft_check(findtext(edge_call_ahead_text(list("place" = "Asia", "state" = "WAKING", "eta" = 30, "why" = null)), "about 30 seconds") && findtext(edge_call_ahead_text(list("place" = "Asia", "state" = "READY", "eta" = 0, "why" = null)), "ready for you"), "the word_sender hears how long the land needs, or that it is ready")
	qdel(word_sender)
	var/list/far = sea_approach_ahead("europe", list(20, 30, 22, 32), EAST, max(world.maxx, world.maxy))
	aircraft_check(islist(far) && islist(far[1]) && far[1][1] == "asia", "the helm's call ahead reckons Asia across the whole sea to the east")
	shard_group.edge_travel_oceans = FALSE
	WA.set_flight_state(AIRCRAFT_CRUISE)
	WA.air_approach_tick()
	aircraft_check(isnull(WA.edge_approach_reading()), "without edge travel nothing is reckoned ahead")
	qdel(WA)
	// Ships share the land ahead: the navigator's reckoning along her heading.
	var/list/SA = sea_approach_ahead("europe", list(world.maxx - 9, 30, world.maxx - 7, 32), EAST, 30)
	aircraft_check(islist(SA) && SA[2] == 4 && islist(SA[1]) && SA[1][1] == "asia", "a ship heading east off Europe reckons Asia four tiles ahead ([islist(SA) ? "[SA[2]] [islist(SA[1]) ? SA[1][1] : SA[1]]" : "nothing"])")
	aircraft_check(isnull(sea_approach_ahead("europe", list(world.maxx - 9, 30, world.maxx - 7, 32), EAST, 2)), "beyond the reckoning's reach nothing is named")
	aircraft_check(edge_approach_clause("She cannot sail.") == "she cannot sail", "refusals read as clauses")
	shard_group.peers -= "asia"
	edge_approach_lands = null
	shard_group.edge_travel_oceans = FALSE
	shard_group.region = "gaia"
	shard_group.peers -= list("northamerica", "europe", "southamerica")
	shard_group.region = old_region
	shard_group.enabled = old_enabled

	// ---- Helicopter crossing resume preserves hover and forward flight ----
	var/obj/structure/vehicleparts/axis/aircraft/helicopter/HC = build_huey(locate(10, 10, 2))
	var/mob/living/human/hc_pilot = aircraft_bailout_human(locate(10, 10, 2))
	if (HC && istype(HC.engine, /obj/structure/engine/internal))
		var/obj/structure/engine/internal/HCE = HC.engine
		HCE.fueltank.reagents.add_reagent(HCE.fuels[1], 50, safety = TRUE)
		HC.set_flight_state(AIRCRAFT_CRUISE)
		HC.rotor_rpm = 0
		HC.collective = 2
		HC.air_crossing_resume(0, hc_pilot)
		aircraft_check(HC.rotor_rpm == HELICOPTER_ROTOR_FLIGHT && HC.collective == 0 && !HC.moving && HC.currentspeed == 0, "helicopter air_crossing_resume(0) holds hover with full rotor rpm")
		HC.rotor_rpm = 0
		HC.air_crossing_resume(2, hc_pilot)
		aircraft_check(HC.rotor_rpm == HELICOPTER_ROTOR_FLIGHT && HC.moving && HC.currentspeed == 2, "helicopter air_crossing_resume(2) resumes forward flight with full rotor rpm")
		HC.moving = FALSE
		HC.stopmovementloop()
	if (hc_pilot)
		qdel(hc_pilot)
	if (HC)
		for (var/atom/movable/part in HC.components.Copy())
			if (part != HC)
				qdel(part)
		qdel(HC)
