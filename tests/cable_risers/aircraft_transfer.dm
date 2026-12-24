// Real party preparation and arrival use a file as the wire between two
// fresh, headless BYOND processes. This bridge never sends a request.
/datum/transfer_bridge/aircraft_wiring_probe/ready()
	return TRUE

/datum/transfer_bridge/aircraft_wiring_probe/request(path, list/body)
	return null

/proc/riser_aircraft_transfer(phase)
	GLOB = new
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new
	makeDatumRefLists()
	initialize_chemical_reagents()
	first_names_male = list("Test")
	first_names_female = list("Test")
	last_names = list("Pilot")
	movementMachine = new
	map = new /obj/map_metadata/riser_test_map
	map.ordinal_age = 8
	transfer_bridge = new /datum/transfer_bridge/aircraft_wiring_probe
	for (var/x in 1 to world.maxx)
		for (var/y in 1 to world.maxy)
			new /turf/sky/building(locate(x, y, 2))
	if (phase == "depart")
		riser_aircraft_departure()
		riser_aircraft_departure(TRUE)
	else
		riser_aircraft_arrival()

/proc/riser_aircraft_departure(keyed = FALSE)
	var/obj/structure/vehicleparts/axis/aircraft/A = build_light_plane(locate(28, keyed ? 5 : 13, 1))
	var/obj/structure/engine/internal/E = A.engine
	var/obj/structure/bed/chair/drivers/seat = A.wheel.drivingchair
	var/mob/living/human/H = new(get_turf(seat))
	var/turf/source = get_turf(E)
	var/turf/site = get_step(source, EAST)
	if (!modular_wiring_frame(site))
		site = get_step(source, WEST)
	var/obj/structure/lamp/lamp_small/L = new(site)
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		new /obj/covers/roads/modern/runway(F.loc)
	riser_check("crossing aircraft engine is wired by the pilot", riser_wire_device(H, E, site), TRUE)
	riser_check("crossing aircraft lamp is wired by the pilot", riser_wire_device(H, L, source), TRUE)
	var/obj/structure/cable/load = L.powersource
	var/obj/structure/cable/feed
	for (var/obj/structure/cable/C in E.connections)
		feed = C
	if (!feed || !load)
		return
	var/obj/structure/battery/lithium_ion/B = new(source)
	B.anchored = TRUE
	B.stored_energy = 125
	B.powersource = feed
	feed.connections |= B
	var/obj/structure/civ_generator/shore_port/inlet/I = new(source)
	var/obj/structure/civ_generator/shore_port/inlet/spare = new(site)
	riser_check("both aircraft inlets fasten to their own frames", riser_fastened_shore_port(I, H) && riser_fastened_shore_port(spare, H), TRUE)
	H.forceMove(source)
	var/obj/item/stack/cable_coil/coil = new(source, 1)
	if (H.put_in_active_hand(coil))
		I.attackby(coil, H)
		H.drop_from_inventory(coil)
	// Leave the disposable installation tools on the ground before takeoff.
	var/turf/tool_drop = locate(3, 3, 1)
	if (!QDELETED(coil))
		coil.forceMove(tool_drop)
	for (var/turf/T in list(source, site))
		for (var/obj/item/weapon/wrench/W in T)
			W.forceMove(tool_drop)
	riser_check("the wired inlet takes the existing local lead", I.connected() && I.powersource == feed && !I.peer && !spare.powersource, TRUE)
	if (keyed)
		var/obj/item/vehicle_key/K = vehicle_key_service.issue_constructed(A, source)
		riser_check("the source store issues a matching ignition key for the fitted aircraft", K && H.put_in_inactive_hand(K) && A.key_access(H), TRUE)
	E.fueltank.reagents.add_reagent(E.fuels[1], 150, safety = TRUE)
	E.turn_on(H)
	H.forceMove(get_turf(seat))
	seat.buckle_mob(H)
	riser_check("normal takeoff carries the crossing circuit", A.try_takeoff() && A.airborne() && A.flight_z() == 1 && aloft_aboard(L) && aloft_aboard(load), TRUE)
	site = get_turf(L)
	A.set_flight_state(AIRCRAFT_CRUISE)
	A.currentspeed = 3
	A.air_crossing_asking = TRUE
	riser_check("pilot at the original controls near a crossing edge", A.driver == H && H.buckled == seat && A.near_map_edge(), TRUE)
	riser_check("source aircraft lamp draws power with an inactive battery", L.draw_cable_power() && B.mode == "off" && load.powerflow == E.maxpower, TRUE)
	var/obj/structure/region_gate/air_crossing/gate = new(null)
	gate.airframe = A
	gate.pilot = H
	gate.legs = 1
	var/fuel_before = E.fueltank.reagents.total_volume
	if (keyed)
		var/refusal = gate.departure_prepare_party(list(H))
		riser_check("a keyed fitted aircraft retains its working controls and wiring on refusal", istext(refusal) && findtext(refusal, "Unsupported footprint atom") && !gate.plane_record && A.key_access(H) && H.buckled == seat && E.on && L.draw_cable_power() && E.fueltank.reagents.total_volume == fuel_before, TRUE)
		return
	var/obj/structure/cable/outside = new(locate(3, 3, 2))
	E.connections |= outside
	var/refusal = gate.departure_prepare_party(list(H))
	riser_check("external wire refuses travel with fuel, controls and source grid intact", istext(refusal) && findtext(refusal, "external or unsupported power connection") && get_turf(L) == site && H.buckled == seat && L.powersource == load && L.draw_cable_power() && (outside in E.connections) && E.fueltank.reagents.total_volume == fuel_before, TRUE)
	E.connections -= outside
	qdel(outside)
	var/reason = gate.departure_prepare_party(list(H))
	riser_check("real airborne party preparation packs mounted wiring ([reason])", isnull(reason) && gate.plane_record?["record"]?["schema"] == 2, TRUE)
	if (reason)
		return
	var/list/record = gate.plane_record
	var/datum/extraction_vehicle_codec/storage_codec = new
	riser_check("local vehicle storage keeps its existing record scope", !storage_codec.validate(record["record"]), TRUE)
	var/list/bad = json_decode(json_encode(record))
	bad["record"]["schema"] = 1
	riser_check("wired graph cannot be read as an unwired legacy record", !air_crossing_plane_ok(bad), TRUE)
	riser_check("packing spends no live fuel or battery charge", L.draw_cable_power() && B.stored_energy == 125 && E.fueltank.reagents.total_volume == fuel_before, TRUE)
	var/list/payload = list("v" = 1, "kind" = "character", "owner" = "wirepilot", "name" = "Wire Pilot",
		"gender" = MALE, "age" = 30, "look" = list(), "skills" = list(), "nutrition" = 400,
		"water" = 400, "items" = list(), "flight" = "wired-aircraft", "pilot" = 1, "plane" = record)
	var/text = json_encode(payload)
	riser_check("aircraft payload validates through the ordinary reader", !!region_travel_decode(text), TRUE)
	text2file(text, "aircraft-payload.json")

/proc/riser_aircraft_arrival()
	riser_check("fresh process has no source aircraft", !locate(/obj/structure/vehicleparts/axis/aircraft), TRUE)
	var/list/P = region_travel_decode(file2text("aircraft-payload.json"))
	riser_check("destination validates the transmitted plane payload", !!P, TRUE)
	if (!P)
		return
	var/turf/pivot = locate(12, 12, 2)
	var/obj/structure/vehicleparts/axis/aircraft/A = air_crossing_build(P["plane"], pivot, P["flight"])
	riser_check("ordinary arrival builds a wired aircraft that holds for its pilot", A?.airborne() && A.air_crossing_hold > world.time, TRUE)
	if (!A)
		return
	var/obj/structure/lamp/lamp_small/L
	var/obj/structure/battery/lithium_ion/B
	var/obj/structure/civ_generator/shore_port/inlet/wired_inlet
	var/obj/structure/civ_generator/shore_port/inlet/spare_inlet
	var/list/mounted = list()
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		for (var/obj/structure/cable/C in F.loc)
			if (C.wiring_frame == F)
				mounted += C
		var/obj/structure/lamp/lamp_small/lamp_at = locate() in F.loc
		var/obj/structure/battery/lithium_ion/battery_at = locate() in F.loc
		if (lamp_at)
			L = lamp_at
		if (battery_at)
			B = battery_at
		for (var/obj/structure/civ_generator/shore_port/inlet/I in F.loc)
			if (I.powersource)
				wired_inlet = I
			else
				spare_inlet = I
	riser_check("the arriving inlet has its original local lead and no live shore state", wired_inlet?.shore_axis() == A && wired_inlet.powersource == B?.powersource && !wired_inlet.peer && !wired_inlet.docked_axis && !wired_inlet.enabled && !wired_inlet.available_output() && !A.shore_inlet, TRUE)
	riser_check("an unwired fitted inlet keeps its frame mount", spare_inlet?.wiring_frame?.axis == A && spare_inlet.wiring_frame.loc == spare_inlet.loc && !spare_inlet.peer && !spare_inlet.powersource, TRUE)
	riser_check("both mounted wires, their devices and world-save ownership arrived", mounted.len == 2 && L?.should_save && B?.should_save && !length(mounted - A.transporting) && L.powersource?.mounted_axis() == A && B.powersource?.mounted_axis() == A, TRUE)
	riser_check("stored energy comes across without a running source", B?.stored_energy == 125 && B.mode == "off" && !A.engine.on && L && !L.draw_cable_power(), TRUE)
	A.air_crossing_hold = 0
	A.air_crossing_resume(3, null)
	riser_check("resuming the actual flight powers the arriving lamp", A.moving && A.engine.on && L && L.draw_cable_power() && L.powersource.powerflow == A.engine.maxpower, TRUE)
