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
var/ground_audit_lock_refused = FALSE
var/ground_audit_lock_trip
var/ground_audit_lock_witness_used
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
	if (path == "/vehicle-lock/request")
		if (ground_audit_lock_refused || !length(body["payloads"]))
			return list("ok" = FALSE)
		ground_audit_lock_trip = body["trip"]
		return list("ok" = TRUE, "result" = list("state" = "ready"))
	if (path == "/vehicle-lock/cancel")
		return list("ok" = TRUE)
	if (path == "/escrow")
		ground_audit_lock_witness_used = istext(ground_audit_lock_trip) && body["vehicle_lock_trip"] == ground_audit_lock_trip
		ground_audit_lock_trip = null
		ground_audit_escrows++
		ground_audit_payloads = body["payloads"]
		ground_audit_fast = body["fast"]
		ground_audit_intact_during_escrow = !QDELETED(ground_audit_axis) && ground_audit_axis.engine.on && ground_audit_axis.driver == ground_audit_driver && ground_audit_axis.wheel.loc == ground_audit_driver && ground_audit_rider.buckled == ground_audit_seat && !QDELETED(ground_audit_cargo) && ground_audit_driver.travel_held() && ground_audit_rider.travel_held()
		sleep(2)
		if (ground_audit_accept)
			return list("ok" = TRUE, "result" = list("effect_id" = "ground-fixture-[ground_audit_escrows]"))
	return null

// Do not contact a live world. The simulated destination advertises the
// same capability that the real shard-region reply exposes.
/datum/shard_group/poll_peer(id)
	var/list/peer = peers[id]
	if (!peer || peer["state"] != "UP") return FALSE
	peer["vehicle_lock_handoffs"] = TRUE
	return TRUE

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

	if (phase == "wake")
		var/list/links = map.edge_crossings
		map.edge_crossings = null
		while (world.time <= A.lastmovementloop)
			sleep(1)
		agent_control.agent_drive(actor, list("control" = "gear_up"))
		map.edge_crossings = links
		if (!ground_audit_check(ground_audit_front(A) == 2 && !A.moving && !A.ground_edge_asking, "[label]: an unlinked edge retains its ordinary stop"))
			return

	if (retry)
		var/before_lock_preflight = ground_audit_build_checks
		A.key_service_busy = TRUE
		var/service_problem = A.ground_cross("beyond", list("south", 0.5, "beyond"), H)
		A.key_service_busy = FALSE
		var/datum/extraction_account_store/source_store = vehicle_key_service.store
		var/datum/extraction_account_store/empty_store = new
		empty_store.root = "data/ground_crossing_no_lock/"
		var/lock_problem
		vehicle_key_service.store = empty_store
		try
			lock_problem = A.ground_cross("beyond", list("south", 0.5, "beyond"), H)
		catch (var/exception/lock_error)
			vehicle_key_service.store = source_store
			throw lock_error
		vehicle_key_service.store = source_store
		ground_audit_check(service_problem == "wait until the lock service is finished." && lock_problem == "this region cannot confirm the vehicle's lock. The vehicle has not moved.", "[label]: road crossing declines an active key service and a missing committed lock")
		ground_audit_check(ground_audit_build_checks == before_lock_preflight && ground_audit_escrows == requests && A.key_access(H) && K.loc == H, "[label]: refused lock checks never contact another region or change the original key")
		ground_audit_lock_refused = TRUE
		var/reservation_problem = A.ground_cross("beyond", list("south", 0.5, "beyond"), H)
		ground_audit_lock_refused = FALSE
		ground_audit_check(reservation_problem && ground_audit_escrows == requests && !A.key_travel_pending && A.key_access(H), "[label]: a refused lock reservation cannot remove the source vehicle or disable its key")
		if (!ground_audit_retained(A, H, R, D, S, Wheel, E, boot, cargo, load, label))
			return

	var/obj/structure/closet/crate/rover_trailer/trailer
	var/obj/item/extraction_salvage/trailer_load
	var/obj/structure/vehicleparts/axis/carrier
	var/turf/trailer_turf
	if (retry)
		trailer_turf = locate(x + 3, 12, 1)
		trailer = new(trailer_turf)
		trailer_load = new(trailer)
		trailer_load.health = 49
		ground_audit_check(trailer.hitch_to(A), "[label]: fixture attaches a loaded trailer")
		var/hitch_problem = A.ground_cross("beyond", list("south", 0.5, "beyond"), H)
		ground_audit_check(hitch_problem == "unhitch the trailer first." && ground_audit_escrows == requests && trailer.hitch == A && trailer.loc == trailer_turf && trailer_load.loc == trailer && trailer_load.health == 49 && A.driver == H && E.on && !length(travel_holds), "[label]: own loaded trailer is refused before holding or altering the original vehicle")
		trailer.unhitch()
		ground_audit_check(!A.ground_crossing_refusal(H), "[label]: an unhitched trailer does not block crossing")
		carrier = new(locate(x + 3, 13, 1))
		ground_audit_check(trailer.hitch_to(carrier) && trailer.hitch != A, "[label]: another vehicle owns the unrelated trailer")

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
	ground_audit_check(ground_audit_escrows == requests + 1 && ground_audit_intact_during_escrow && !ground_audit_fast && ground_audit_lock_witness_used, "[label]: a single whole-party request consumes the exact lock reservation")
	ground_audit_check(QDELETED(A) && QDELETED(H) && QDELETED(R) && QDELETED(D) && QDELETED(S) && QDELETED(Wheel) && QDELETED(E) && QDELETED(boot) && QDELETED(cargo) && QDELETED(load), "[label]: acceptance removes the original vehicle, crew and loaded boot")
	for (var/obj/O in parts)
		ground_audit_check(QDELETED(O), "[label]: acceptance removes original [O.type]")
	ground_audit_check(!length(travel_holds), "[label]: acceptance releases the crew and footprint holds")
	if (retry)
		ground_audit_check(!QDELETED(carrier) && trailer.hitch == carrier && trailer.loc == trailer_turf && trailer_load.loc == trailer && trailer_load.health == 49, "[label]: accepted retry leaves the unrelated vehicle, hitch and load alone")
	var/list/driver_payload = length(ground_audit_payloads) == 2 ? region_travel_decode(ground_audit_payloads[1]) : null
	var/list/rider_payload = length(ground_audit_payloads) == 2 ? region_travel_decode(ground_audit_payloads[2]) : null
	var/list/manifest = driver_payload?["vehicle"]?["record"]
	var/list/nodes = manifest?["nodes"]
	var/list/root = length(nodes) ? nodes[1] : null
	var/list/cargo_records = manifest?["cargo"]
	var/list/cargo_entry = length(cargo_records) == 1 ? cargo_records[1] : null
	ground_audit_check(driver_payload?["ground_driver"] == 1 && driver_payload?["ground_trip"] == rider_payload?["ground_trip"] && !rider_payload?["vehicle"] && root?["scalars"]?["keyed_vehicle_id"] == key_id && cargo_entry?["equipment"], "[label]: only the driver carries the valid vehicle, key binding and boot cargo in the shared trip")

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
