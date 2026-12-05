// Driving a vehicle over a linked map edge (ground_crossing.dm): the stopped
// car packs into the record its driver carries, the record is checked, the
// far side finds open ground in from the facing edge and builds it whole
// there, the driver goes back to the wheel, and a refused crossing leaves
// the car where it is.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ground_crossing_probe
	edge_crossings = list("west" = "beyond", "east" = "beyond")
/obj/map_metadata/ground_crossing_probe/New()
	return
/mob/living/human/ground_crossing_probe/New()
	return
var/ground_failures = 0
var/ground_runtime_error = FALSE
/proc/ground_check(condition, label)
	if (!condition)
		ground_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition
/world/Error(exception/e)
	ground_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/ground_frames(obj/structure/vehicleparts/axis/A)
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		.++

/proc/ground_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/dirt)
	var/mob/living/human/ground_crossing_probe/H = new(locate(1, 1, 1))
	var/obj/structure/car_workshop/workshop = new(locate(20, 20, 1))
	workshop.stock = list("steel" = 60, "glass" = 10, "cloth" = 10, "cable" = 10, "wheels" = 4)
	var/obj/structure/vehicleparts/axis/car = workshop.complete_assembly("SMC Falcon")
	ground_check(istype(car), "the workshop builds a car")
	if (!istype(car))
		return
	var/obj/item/vehicle_key/source_key = locate() in get_turf(workshop)
	var/list/key_wire = region_travel_worn_entry(source_key)
	ground_check(key_wire && source_key.matches(car) && vehicle_key_service.ready_vehicle(car), "the issued key and committed vehicle lock record are distinct and both exist at source")
	if (source_key)
		qdel(source_key)
	qdel(workshop)
	var/obj/structure/engine/internal/source_engine = car.engine
	source_engine.fueltank.reagents.add_reagent(source_engine.fuels[1], 30, safety = TRUE)
	var/frames = ground_frames(car)
	var/id = car.keyed_vehicle_id
	ground_check(car.ground_crossing_kind(), "a car crosses by road")
	var/turf/car_at = get_turf(car)
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(car)
	ground_check(islist(record), "the stopped car packs ([codec.last_error || "ok"])")
	if (!record)
		return
	var/list/V = list("v" = 1, "record" = record, "name" = car.name, "dir" = car.dir, "gear" = 0, "from" = list(car_at.x, car_at.y, car_at.z), "edge" = list("east", 0.5, "beyond"))
	var/list/wire = json_decode(json_encode(V))
	ground_check(ground_crossing_vehicle_ok(wire), "the record survives the wire")
	var/list/bad = json_decode(json_encode(V))
	bad["edge"] = list("up", 0.5, "beyond")
	ground_check(!ground_crossing_vehicle_ok(bad), "a bad edge is refused")
	ground_check(!ground_crossing_payload_ok(list("vehicle" = wire)), "a vehicle needs its trip")
	ground_check(ground_crossing_payload_ok(list("ground_trip" = "t-1", "ground_driver" = 1, "vehicle" = wire)), "the driver's payload is good")
	ground_check(ground_crossing_payload_ok(list("ground_trip" = "t-1")), "a crew member's payload is good")
	// The car leaves the map, as at the edge.
	var/datum/extraction_vehicle_transfer/transfer = new
	transfer.ignore_ground = TRUE
	if (!ground_check(transfer.capture(car, TRUE), "the parked codec capture has the original parts"))
		return
	for (var/obj/item/I in transfer.cargo)
		qdel(I)
	for (var/obj/O in transfer.parts - transfer.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (O != car)
			qdel(O)
	qdel(car)
	var/left = 0
	for (var/obj/structure/vehicleparts/frame/F in world)
		if (!QDELETED(F))
			left++
	ground_check(!left, "nothing of the car is left on the map ([left])")
	// Coming in over the west edge: a wall where the line meets it is passed by.
	var/turf/blocked = locate(5, 15, 1)
	var/turf/wall_turf = blocked
	wall_turf.ChangeTurf(/turf/wall)
	var/turf/pivot = ground_crossing_anchorage(wire, "west", locate(2, 15, 1))
	var/list/X = ground_crossing_extent(wire["record"])
	ground_check(pivot && pivot.x + X[1] >= 4 && ground_crossing_clear(wire["record"], pivot), "open ground is found in from the edge ([pivot ? "[pivot.x],[pivot.y]" : "none"])")
	var/obj/structure/vehicleparts/axis/A = ground_crossing_build(wire, pivot, "t-1")
	ground_check(istype(A) && ground_frames(A) == frames && A.keyed_vehicle_id == id, "the car is built whole with its key binding")
	ground_check(ground_crossing_find("t-1") == A, "the crew can find it by the trip")
	ground_check(!ground_crossing_build(wire, pivot, "t-2"), "never built on top of another")
	// Model two independently configured regions with two separate stores.
	// The same saved vehicle and carried key enter the real receiving codec.
	var/obj/item/vehicle_key/arrival_key = key_wire ? region_travel_make_worn(key_wire[1], key_wire[2], pivot) : null
	if (ground_check(arrival_key && arrival_key.matches(A), "the worn-item codec preserves the original vehicle key"))
		arrival_key.forceMove(H)
		var/datum/extraction_account_store/source_store = vehicle_key_service.store
		var/datum/extraction_account_store/destination_store = new
		destination_store.root = "data/ground_crossing_destination_keys/"
		var/obj/structure/engine/internal/arrived_engine = A.engine
		ground_check(arrived_engine?.key_axis == A && A.key_access(H), "positive control: the rebuilt vehicle recognizes its key when the committed record is available")
		var/list/source_profile = source_store.load_profile(id)
		var/old_region = shard_group.region
		shard_group.region = "beyond"
		vehicle_key_service.store = destination_store
		try
			arrived_engine?.turn_on(H)
			ground_check(arrival_key.matches(A) && !A.key_access(H) && !arrived_engine?.on, "the same key cannot start the arrived vehicle without the destination lock record")
			var/transfer_id = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
			var/list/proof = list("transfer_id" = transfer_id, "source" = "here", "destination" = "elsewhere", "vehicle" = id, "generation" = A.key_generation, "issued_key" = source_profile["issued_key_id"])
			ground_check(!vehicle_key_service.accept_crossing_lock(transfer_id, proof) && !A.key_access(H), "a destination receipt for another region leaves the original key inoperable here")
			proof["destination"] = shard_group.region
			ground_check(vehicle_key_service.accept_crossing_lock(transfer_id, proof), "the committed arrival installs the exact lock in the fresh destination store")
			var/list/first_install = destination_store.load_profile(id)
			ground_check(vehicle_key_service.accept_crossing_lock(transfer_id, proof) && destination_store.load_profile(id)["revision"] == first_install["revision"], "repeated proof is idempotent on disk")
			arrived_engine?.turn_on(H)
			ground_check(arrived_engine?.on && A.key_access(H), "the original key starts the arriving engine using only the independent destination lock store")
		catch (var/exception/e)
			vehicle_key_service.store = source_store
			shard_group.region = old_region
			throw e
		vehicle_key_service.store = source_store
		shard_group.region = old_region
		if (arrived_engine)
			arrived_engine.on = FALSE
	// Crew are put aboard (the driver's seat is buckled as a plane's pilot is).
	var/mob/living/human/ground_crossing_probe/C = new(locate(30, 25, 1))
	ground_crossing_seat(A, null, list(C))
	var/aboard = FALSE
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (get_turf(F) == get_turf(C))
			aboard = TRUE
	ground_check(aboard && A.wheel && A.wheel.drivingchair, "the crew are put aboard and the driving seat is there")
	// At the very edge, driving off it: refused while the way is closed, and
	// told why. Only the turf of the frame at the edge matters here.
	var/obj/edge_part = new /obj(locate(1, 10, 1))
	A.driver = H
	ground_check(!A.ground_edge_drive_on(edge_part, WEST) && A.ground_edge_refused_at == world.time && !QDELETED(A), "driving off the edge with the way closed is refused and the car stays")
	A.ground_edge_refused_at = -1000
	ground_check(!A.ground_edge_drive_on(locate(/obj/structure/vehicleparts/frame) in get_turf(A), WEST) && A.ground_edge_refused_at == -1000, "a frame away from the edge does not cross")
	map.edge_crossings = null
	ground_check(!A.ground_edge_drive_on(edge_part, WEST) && A.ground_edge_refused_at == -1000, "an edge leading nowhere is just the edge")
	ground_check(!ground_runtime_error, "the fixture completed cleanly")

/proc/ground_run()
	try
		ground_checks()
	catch(var/exception/e)
		ground_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ground_failures, "runtime_error" = ground_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/ground_crossing_probe
	catch(var/exception/e)
		ground_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		ground_run()
