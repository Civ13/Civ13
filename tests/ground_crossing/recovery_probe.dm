// Native ordinary road controls with in-process destination responses.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ground_recovery_audit/New()
	return

var/ground_audit_passes = 0
var/ground_audit_failures = 0
var/ground_audit_runtime = FALSE
var/ground_audit_wake_calls = 0
var/ground_audit_escrows = 0
var/ground_audit_build_checks = 0
var/ground_audit_build_refused = FALSE
var/ground_audit_accept = FALSE
var/list/ground_audit_payloads
var/ground_audit_fast
var/ground_audit_intact_during_escrow
var/obj/structure/vehicleparts/axis/ground_audit_axis
var/obj/structure/bed/chair/ground_audit_seat
var/obj/item/ground_audit_cargo
var/mob/living/human/ground_audit_driver
var/mob/living/human/ground_audit_rider

/world/Error(exception/E)
	ground_audit_runtime = TRUE
	world.log << "runtime error [E] [E.file]:[E.line]"

/datum/transfer_bridge/ready()
	return TRUE

/datum/transfer_bridge/request(path, list/body)
	if (path == "/travel/build")
		ground_audit_build_checks++
		if (ground_audit_build_refused)
			return list("ok" = TRUE, "result" = list("problem" = "The destination cannot receive travellers."))
	if (path == "/escrow")
		ground_audit_escrows++
		ground_audit_payloads = body["payloads"]
		ground_audit_fast = body["fast"]
		ground_audit_intact_during_escrow = !QDELETED(ground_audit_axis) && ground_audit_axis.engine.on && ground_audit_axis.driver == ground_audit_driver && ground_audit_axis.wheel.loc == ground_audit_driver && ground_audit_rider.buckled == ground_audit_seat && !QDELETED(ground_audit_cargo) && ground_audit_driver.travel_held() && ground_audit_rider.travel_held()
		sleep(2)
		if (ground_audit_accept)
			return list("ok" = TRUE, "result" = list("effect_id" = "ground-fixture-[ground_audit_escrows]"))
	return null

/datum/shard_group/wake_peer(id, mob/notify = null)
	ground_audit_wake_calls++
	sleep(2)
	return "The destination did not answer in time."

/proc/ground_audit_check(ok, label)
	if (ok)
		ground_audit_passes++
	else
		ground_audit_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return ok

/proc/ground_audit_person(turf/T, account)
	var/mob/living/human/H = new(T)
	H.real_name = account
	H.age = 30
	var/datum/agent_character/actor = new
	actor.body = H
	actor.owner_agent = account
	agent_characters[H] = actor
	return H

/proc/ground_audit_front(obj/structure/vehicleparts/axis/A)
	. = world.maxy
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		. = min(., F.y)

/proc/ground_audit_edge(obj/structure/vehicleparts/axis/A, datum/agent_character/actor, label)
	while (world.time <= A.lastmovementloop)
		sleep(1)
	agent_control.agent_drive(actor, list("control" = "gear_up"))
	var/deadline = world.time + 120
	while (!QDELETED(A) && A.moving && !A.ground_edge_asking && world.time < deadline)
		sleep(1)
	if (!ground_audit_check(!QDELETED(A) && A.ground_edge_asking && ground_audit_front(A) == 1, "[label]: normal gear control at the border invokes the real road crossing"))
		return FALSE
	while (!QDELETED(A) && A.ground_edge_asking && world.time < deadline)
		sleep(1)
	return ground_audit_check(QDELETED(A) || !A.ground_edge_asking, "[label]: crossing finishes")

/proc/ground_audit_reverse(obj/structure/vehicleparts/axis/A, datum/agent_character/actor, label)
	var/obj/structure/bed/chair/drivers/D = actor.body.buckled
	if (!D || QDELETED(A))
		return ground_audit_check(FALSE, "[label]: original driver can back away")
	if (A.wheel.loc != actor.body)
		D.attack_hand(actor.body)
	if (!A.engine.on)
		agent_control.agent_drive(actor, list("control" = "gear_up"))
	while (world.time <= A.lastmovementloop)
		sleep(1)
	agent_control.agent_drive(actor, list("control" = "reverse"))
	agent_control.agent_drive(actor, list("control" = "gear_up"))
	var/backed = ground_audit_front(A) > 1
	agent_control.agent_drive(actor, list("control" = "gear_down"))
	agent_control.agent_drive(actor, list("control" = "forward"))
	return ground_audit_check(backed, "[label]: original steering control backs the same hull away")

/proc/ground_audit_car(x, tracked, phase, retry, label)
	shard_group.peers["beyond"]["state"] = phase == "wake" ? "ASLEEP" : "UP"
	var/obj/structure/car_workshop/workshop = new(locate(x, 1, 1))
	workshop.stock = list("steel" = 60, "glass" = 10, "cloth" = 10, "cable" = 10, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/A = workshop.complete_assembly("SMC Falcon")
	if (!ground_audit_check(A && A.ground_crossing_kind() && length(A.wheels) == 4, "[label]: workshop produces a keyed road vehicle"))
		return
	var/obj/item/vehicle_key/K = locate() in get_turf(workshop)
	qdel(workshop)
	if (tracked)
		for (var/obj/structure/vehicleparts/movement/W in A.wheels.Copy())
			var/obj/structure/vehicleparts/frame/F = W.connected
			A.wheels -= W
			F.mwheel = null
			qdel(W)
			var/obj/structure/vehicleparts/movement/tracks/track = new(get_turf(F))
			track.MouseDrop(F)
		var/tracks = 0
		for (var/obj/structure/vehicleparts/movement/tracks/MT in A.wheels)
			if (MT.axis == A && MT.connected?.mwheel == MT && MT.ntype == "track")
				tracks++
		if (!ground_audit_check(tracks == 4, "[label]: all four actual track parts attach to the road chassis"))
			return
	var/obj/structure/engine/internal/E = A.engine
	var/obj/item/vehicleparts/wheel/modular/Wheel = A.wheel
	var/obj/structure/bed/chair/drivers/D = Wheel.drivingchair
	var/obj/structure/bed/chair/carseat/S
	var/obj/structure/table/carboot/boot
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (!S)
			S = locate(/obj/structure/bed/chair/carseat) in get_turf(F)
		if (!boot)
			boot = locate(/obj/structure/table/carboot) in get_turf(F)
	if (!ground_audit_check(D && S && boot && K && E?.fueltank, "[label]: original seats, key, cargo boot and engine exist"))
		return
	E.fueltank.reagents.add_reagent(E.fuels[1], 30, safety = TRUE)
	var/obj/item/weapon/storage/backpack/cargo = new(get_turf(boot))
	var/obj/item/extraction_salvage/load = new(cargo)
	load.health = 37
	var/obj/structure/cable/cable
	var/obj/structure/lamp/lamp_small/lamp
	var/obj/structure/civ_generator/shore_port/inlet/inlet
	if (retry || phase == "accept")
		var/turf/power_tile = get_turf(E)
		cable = new(power_tile)
		cable.wiring_frame = modular_wiring_frame(power_tile)
		lamp = new(power_tile)
		E.connections |= cable
		cable.connections |= list(E, lamp)
		lamp.powersource = cable
		inlet = new(power_tile)
		inlet.anchored = TRUE
		inlet.wiring_frame = cable.wiring_frame
		inlet.powersource = cable
		cable.connections |= inlet

	var/mob/living/human/H = ground_audit_person(get_turf(D), "[label]driver")
	var/mob/living/human/R = ground_audit_person(get_turf(S), "[label]rider")
	var/datum/agent_character/actor = agent_characters[H]
	H.put_in_inactive_hand(K)
	D.buckle_mob(H)
	S.buckle_mob(R)
	if (!ground_audit_check(A.driver == H && H.buckled == D && R.buckled == S && Wheel.loc == H && A.key_access(H), "[label]: real buckles and matching key put the original control in the driver's hand"))
		return

	ground_audit_axis = A
	ground_audit_driver = H
	ground_audit_rider = R
	ground_audit_seat = S
	ground_audit_cargo = cargo
	ground_audit_accept = phase == "accept"
	ground_audit_build_refused = phase == "preflight"
	var/list/parts = A.components.Copy()
	var/wakes = ground_audit_wake_calls
	var/requests = ground_audit_escrows
	var/key_id = A.keyed_vehicle_id
	var/axis_save = A.should_save
	var/cargo_save = cargo.should_save
	agent_control.agent_drive(actor, list("control" = "gear_up"))
	if (!ground_audit_check(E.on, "[label]: original control starts the keyed engine"))
		return
	if (cable && !ground_audit_check(cable.mounted_axis() == A && lamp.draw_cable_power(), "[label]: running engine powers the mounted lamp"))
		return

	if (phase == "wake")
		var/list/links = map.edge_crossings
		map.edge_crossings = null
		while (world.time <= A.lastmovementloop)
			sleep(1)
		agent_control.agent_drive(actor, list("control" = "gear_up"))
		map.edge_crossings = links
		if (!ground_audit_check(ground_audit_front(A) == 2 && !A.moving && !A.ground_edge_asking, "[label]: an unlinked edge retains its ordinary stop"))
			return

	var/preflights = ground_audit_build_checks
	if (!ground_audit_edge(A, actor, label))
		return
	if (phase != "accept")
		if (phase == "wake")
			ground_audit_check(ground_audit_wake_calls == wakes + 1 && ground_audit_escrows == requests && A.ground_edge_refused_at > 0, "[label]: destination wake times out before escrow")
		else if (phase == "preflight")
			ground_audit_check(ground_audit_build_checks == preflights + 1 && ground_audit_escrows == requests, "[label]: ready destination refuses preflight before escrow")
		else
			ground_audit_check(ground_audit_escrows == requests + 1 && ground_audit_intact_during_escrow && !ground_audit_fast, "[label]: the whole party and vehicle are held intact during refused escrow")
		if (!ground_audit_retained(A, H, R, D, S, Wheel, E, boot, cargo, load, label))
			return
		if (cable)
			ground_audit_check(cable.mounted_axis() == A && lamp.powersource == cable && lamp.draw_cable_power(), "[label]: refusal leaves the original mounted lamp powered")
			ground_audit_check(inlet.shore_axis() == A && inlet.powersource == cable && !inlet.peer, "[label]: refusal retains the same mounted and unplugged inlet")
		ground_audit_check(A.keyed_vehicle_id == key_id && A.key_access(H) && A.should_save == axis_save && cargo.should_save == cargo_save, "[label]: refusal preserves the source key and persistence flags")
		if (!ground_audit_reverse(A, actor, "[label] after refusal") || !retry)
			return
		var/retry_at = A.ground_edge_refused_at + 301
		while (world.time < retry_at)
			sleep(1)
		requests = ground_audit_escrows
		ground_audit_accept = TRUE
		if (!ground_audit_edge(A, actor, "[label] accepted retry"))
			return
	ground_audit_check(ground_audit_escrows == requests + 1 && ground_audit_intact_during_escrow && !ground_audit_fast, "[label]: a single whole-party request records the accepted handoff")
	ground_audit_check(QDELETED(A) && QDELETED(H) && QDELETED(R) && QDELETED(D) && QDELETED(S) && QDELETED(Wheel) && QDELETED(E) && QDELETED(boot) && QDELETED(cargo) && QDELETED(load), "[label]: acceptance removes the original vehicle, crew and loaded boot")
	for (var/obj/O in parts)
		ground_audit_check(QDELETED(O), "[label]: acceptance removes original [O.type]")
	ground_audit_check(!length(travel_holds), "[label]: acceptance releases the crew and footprint holds")
	var/list/driver_payload = length(ground_audit_payloads) == 2 ? region_travel_decode(ground_audit_payloads[1]) : null
	var/list/rider_payload = length(ground_audit_payloads) == 2 ? region_travel_decode(ground_audit_payloads[2]) : null
	var/list/manifest = driver_payload?["vehicle"]?["record"]
	var/list/nodes = manifest?["nodes"]
	var/list/root = length(nodes) ? nodes[1] : null
	var/list/cargo_records = manifest?["cargo"]
	var/list/cargo_entry = length(cargo_records) == 1 ? cargo_records[1] : null
	ground_audit_check(driver_payload?["ground_driver"] == 1 && driver_payload?["ground_trip"] == rider_payload?["ground_trip"] && !rider_payload?["vehicle"] && root?["scalars"]?["keyed_vehicle_id"] == key_id && cargo_entry?["equipment"], "[label]: only the driver carries the valid vehicle, key binding and boot cargo in the shared trip")
	if (cable)
		ground_audit_check(QDELETED(cable) && QDELETED(lamp) && QDELETED(inlet) && manifest?["schema"] == 2, "[label]: accepted handoff carries the installed fittings without a source copy")
		var/obj/structure/vehicleparts/axis/arrived = ground_crossing_build(driver_payload["vehicle"], locate(x, 15, 1), driver_payload["ground_trip"])
		var/turf/arrival_engine = get_turf(arrived?.engine)
		var/obj/structure/lamp/lamp_small/arrival_lamp = locate() in arrival_engine
		var/obj/structure/civ_generator/shore_port/inlet/arrival_inlet = locate() in arrival_engine
		ground_audit_check(arrived && arrival_inlet?.shore_axis() == arrived && arrival_inlet.powersource == arrival_lamp?.powersource && !arrival_inlet.peer && !arrival_inlet.available_output(), "[label]: the rebuilt inlet uses the local lead without any shore power")
		if (ground_audit_check(arrived && arrival_lamp?.powersource?.mounted_axis() == arrived && !arrived.engine.on && !arrival_lamp.draw_cable_power(), "[label]: arrival restores the same circuit with the engine stopped"))
			ground_audit_replug(arrival_inlet, arrival_lamp, label)
			var/mob/living/human/pilot = ground_audit_person(get_turf(arrived), "[label]arrived")
			for (var/list/entry in driver_payload["items"])
				var/obj/item/vehicle_key/travelled_key = region_travel_make_worn(entry[2], entry[3], get_turf(pilot))
				if (istype(travelled_key))
					pilot.put_in_inactive_hand(travelled_key)
			ground_crossing_arrived(pilot, driver_payload, TRUE)
			ground_audit_check(arrived.driver == pilot && arrived.wheel.loc == pilot && arrived.key_access(pilot), "[label]: arriving driver has the wheel and transported ignition key")
			agent_control.agent_drive(agent_characters[pilot], list("control" = "gear_up"))
			ground_audit_check(arrival_lamp.draw_cable_power(), "[label]: starting the arriving engine powers the restored lamp")

/proc/ground_audit_replug(obj/structure/civ_generator/shore_port/inlet/inlet, obj/structure/lamp/lamp_small/lamp, label)
	var/turf/dock
	for (var/direction in alldirs)
		var/turf/T = get_step(inlet, direction)
		if (T && !modular_wiring_frame(T))
			dock = T
			break
	if (!ground_audit_check(!!dock, "[label]: the arrival has a tile for an outside outlet"))
		return
	var/obj/structure/civ_generator/shore_port/outlet/outlet = new(dock)
	var/obj/structure/cable/shore_wire = new(dock)
	var/obj/structure/engine/internal/gasoline/source = new(dock)
	source.on = TRUE
	shore_wire.connections = list(source, outlet)
	source.connections = list(shore_wire)
	outlet.anchored = TRUE
	outlet.powersource = shore_wire
	var/mob/living/human/operator = ground_audit_person(dock, "[label]shore")
	inlet.MouseDrop_T(outlet, operator)
	ground_audit_check(inlet.peer == outlet && lamp.draw_cable_power(), "[label]: the parked arrival explicitly plugs into a local outlet and powers the lamp")
	inlet.attack_hand(operator)
	ground_audit_check(!inlet.peer && !outlet.peer && !lamp.draw_cable_power(), "[label]: unplugging again removes imported power")

/proc/ground_audit_retained(obj/structure/vehicleparts/axis/A, mob/living/human/H, mob/living/human/R, obj/structure/bed/chair/drivers/D, obj/structure/bed/chair/carseat/S, obj/item/vehicleparts/wheel/modular/Wheel, obj/structure/engine/internal/E, obj/structure/table/carboot/boot, obj/item/weapon/storage/backpack/cargo, obj/item/extraction_salvage/load, label)
	return ground_audit_check(!QDELETED(A) && A.engine == E && E.on && A.driver == H && H.buckled == D && Wheel.loc == H && R.buckled == S && S.buckled_mob == R && load.loc == cargo && cargo.loc == get_turf(boot) && load.health == 37 && !H.travel_held() && !R.travel_held() && !length(travel_holds), "[label]: preserves the original driver seat, wheel, engine power, passenger buckle and cargo, and releases holds")

/world/New()
	OpenPort("none")
	ground_audit_check(!world.port, "fixture has no listening port")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	diary = world.log
	config.log_game = TRUE
	makeDatumRefLists()
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	Master.start_timer_loop()
	map = new /obj/map_metadata/ground_recovery_audit
	map.ordinal_age = 8
	map.edge_crossings = list("south" = "beyond")
	shard_group.enabled = TRUE
	shard_group.region = "origin"
	shard_group.peers["beyond"] = list("name" = "Beyond", "kind" = "SURFACE", "state" = "ASLEEP")
	transfer_bridge.peers = list("beyond")
	region_edge_spans = list()
	try
		ground_audit_car(3, FALSE, "wake", FALSE, "wheeled wake")
		ground_audit_car(11, TRUE, "wake", FALSE, "tracked wake")
		ground_audit_car(19, FALSE, "preflight", FALSE, "wheeled preflight")
		ground_audit_car(27, TRUE, "preflight", FALSE, "tracked preflight")
		ground_audit_car(35, FALSE, "escrow", TRUE, "wheeled escrow")
		ground_audit_car(43, TRUE, "escrow", FALSE, "tracked escrow")
		ground_audit_car(51, TRUE, "accept", FALSE, "tracked acceptance")
	catch (var/exception/E)
		ground_audit_check(FALSE, "exception [E] [E.file]:[E.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "passes" = ground_audit_passes, "failures" = ground_audit_failures, "runtime_error" = ground_audit_runtime, "wake_calls" = ground_audit_wake_calls, "build_checks" = ground_audit_build_checks, "escrow_requests" = ground_audit_escrows, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
