// Exercise the cab controls and rail departure continuation with simulated
// transfer replies. The fixture starts no game server and creates no client.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 14
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/rail_recovery_audit/New()
	return
var/rail_audit_failures = 0
var/rail_audit_runtime = FALSE
var/rail_audit_wake_calls = 0
var/rail_audit_escrows = 0
var/rail_audit_accept = FALSE
var/rail_audit_fast
var/list/rail_audit_payloads
var/obj/structure/trains/locomotive/rail_audit_engine
var/obj/structure/trains/rail_audit_wagon
var/obj/structure/closet/crate/rail_audit_crate
var/mob/living/human/rail_audit_driver
var/mob/living/human/rail_audit_rider
var/rail_audit_originals_at_escrow
var/rail_audit_passenger_seated
var/rail_audit_hold_blocks_controls
/world/Error(exception/E)
	rail_audit_runtime = TRUE
	world.log << "runtime error [E] [E.file]:[E.line]"

/datum/transfer_bridge/ready()
	return TRUE

/datum/transfer_bridge/request(path, list/body)
	if (path == "/escrow")
		rail_audit_escrows++
		rail_audit_payloads = body["payloads"]
		rail_audit_fast = body["fast"]
		rail_audit_originals_at_escrow = !QDELETED(rail_audit_engine) && !QDELETED(rail_audit_wagon) && !QDELETED(rail_audit_crate) && isturf(rail_audit_driver.loc) && isturf(rail_audit_rider.loc)
		rail_audit_passenger_seated = rail_audit_rider.buckled == rail_audit_wagon
		if (rail_audit_originals_at_escrow)
			rail_audit_engine.work_control("Reverser to backward", rail_audit_driver)
			rail_audit_hold_blocks_controls = rail_audit_engine.reverser == 1 && rail_audit_driver.travel_held() && rail_audit_rider.travel_held()
		sleep(2)
		if (rail_audit_accept)
			return list("ok" = TRUE, "result" = list("effect_id" = "rail-edge-fixture"))
	return null

/datum/shard_group/wake_peer(id, mob/notify = null)
	rail_audit_wake_calls++
	sleep(2)
	return "The destination did not answer in time."

/proc/rail_audit_check(ok, label)
	if (!ok)
		rail_audit_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"
	return ok

/proc/rail_audit_person(turf/T, account)
	var/mob/living/human/H = new(T)
	H.real_name = account
	H.age = 30
	var/datum/agent_character/actor = new
	actor.body = H
	actor.owner_agent = account
	agent_characters[H] = actor
	return H

/proc/rail_audit_wait(obj/structure/trains/locomotive/E)
	var/deadline = world.time + 90
	while (!QDELETED(E) && E.train_edge_asking && world.time < deadline)
		sleep(1)
	return QDELETED(E) || !E.train_edge_asking

/proc/rail_audit_wait_for_stop(obj/structure/trains/locomotive/E)
	var/deadline = world.time + 120
	while (E.driving && world.time < deadline)
		sleep(1)
	return !QDELETED(E) && !E.driving

/proc/rail_audit_run()
	map = new /obj/map_metadata/rail_recovery_audit
	map.edge_crossing_z = 1
	map.edge_crossings = list("east" = "beta")
	shard_group.enabled = TRUE
	shard_group.region = "alpha"
	shard_group.peers["beta"] = list("name" = "Beta", "kind" = "SURFACE", "state" = "ASLEEP")
	transfer_bridge.peers = list("beta")
	region_edge_spans = list()
	for (var/x in 10 to world.maxx)
		track_make_rail(locate(x, 7, 1), EAST, FALSE)
	var/turf/front = locate(world.maxx, 7, 1)
	var/turf/rear = get_step(front, WEST)
	var/obj/structure/trains/locomotive/E = new(front)
	E.dir = EAST
	var/obj/structure/trains/transport/W = new(rear)
	W.dir = EAST
	E.connected = W
	E.fuel = 85
	var/list/journey = list("to" = "beta", "station" = "Beta Halt", "legs" = list(list("alpha", "east", "beta")))
	E.rail_journey = journey
	var/obj/structure/closet/crate/C = new(rear)
	var/obj/item/weapon/crowbar/bar = new(C)
	C.update_capacity(length(C.contents))
	// A loaded legacy flatbed carries cargo registered by its loading action.
	C.anchored = TRUE
	W.transporting += C
	var/mob/living/human/H = rail_audit_person(front, "railprobeengineer")
	var/mob/living/human/R = rail_audit_person(rear, "railprobepassenger")
	W.buckle_mob(R)
	rail_audit_engine = E
	rail_audit_wagon = W
	rail_audit_crate = C
	rail_audit_driver = H
	rail_audit_rider = R
	var/list/route = train_edge_route(front, EAST)
	if (!rail_audit_check(route && length(train_consist_list(E)) == 2 && E.control_spot(H) == E && (H in train_edge_aboard(list(E, W))), "east rail edge, original cab, and two-car consist are present"))
		return
	var/preflight = train_edge_capture(E, route)
	if (!rail_audit_check(islist(preflight), "crew and cargo clear production preflight"))
		return
	E.train_edge_continue(H, E, route)
	rail_audit_check(rail_audit_wait(E) && rail_audit_wake_calls == 1 && !rail_audit_escrows, "wake timeout stops before escrow")
	rail_audit_check(!QDELETED(E) && E.connected == W && C.loc == rear && bar.loc == C && H.loc == front && R.loc == rear && R.buckled == W && !E.train_transfer_busy && !W.train_transfer_busy && !H.travel_held() && !R.travel_held(), "wake timeout preserves original consist, cargo, crew tiles and buckle and releases holds")
	E.work_control("Reverser to backward", H)
	rail_audit_check(E.reverser == -1, "original cab reverser works after timeout")
	E.work_control("Reverser to forward", H)
	shard_group.peers["beta"]["state"] = "UP"
	shard_group.peers["beta"]["railheads"] = list(list("west", "alpha", route[3], 12, 0.2))
	E.train_edge_continue(H, E, route)
	rail_audit_check(rail_audit_wait(E), "late refusal completes")
	rail_audit_check(rail_audit_escrows == 1 && length(rail_audit_payloads) == 2, "escrow was called for both riders in one request")
	var/list/leading = length(rail_audit_payloads) ? region_travel_decode(rail_audit_payloads[1]) : null
	rail_audit_check(length(leading?["train"]?["manifest"]?["segments"]) == 2 && length(leading?["train"]?["manifest"]?["entities"]) == 1, "the refused payload had both segments and the load")
	rail_audit_check(!rail_audit_fast && rail_audit_originals_at_escrow && rail_audit_passenger_seated, "original consist, cargo and buckled riders stay in place while waiting on escrow")
	rail_audit_check(rail_audit_hold_blocks_controls, "cab controls cannot move the held consist during escrow")
	if (!rail_audit_check(!QDELETED(E) && !QDELETED(W) && !QDELETED(C) && !QDELETED(bar) && E.connected == W && C.loc == rear && bar.loc == C && C.anchored && (C in W.transporting), "escrow refusal keeps original cab, consist, crate and secured cargo"))
		return
	rail_audit_check(H.loc == front && R.loc == rear, "both riders are back on their own tiles after refusal")
	rail_audit_check(!H.travel_held() && !R.travel_held() && !E.train_transfer_busy && !W.train_transfer_busy, "both riders and cars are released after refusal")
	rail_audit_check(R.buckled == W, "the rider is still buckled to the original flatbed after refusal")
	rail_audit_check(E.rail_journey == journey && E.fuel == 85, "refusal preserves the station journey and fuel")
	E.work_control(E.start_text, H)
	E.work_control("Reverser to backward", H)
	E.work_control("Throttle up", H)
	var/deadline = world.time + 90
	while (E.loc == front && E.driving && world.time < deadline)
		sleep(1)
	E.work_control("Brake", H)
	var/stopped = rail_audit_wait_for_stop(E)
	if (!rail_audit_check(stopped && E.loc != front && H.loc == E.loc && R.loc == W.loc && R.buckled == W && C.loc == W.loc && bar.loc == C, "the original cab reverses away with its freight and riders aboard"))
		world.log << "Reverse result: engine x=[E.x], wagon x=[W.x], driver x=[H.x], passenger x=[R.x], crate x=[C.x], stopped=[stopped]"
		return
	E.work_control("Reverser to forward", H)
	E.work_control("Throttle up", H)
	if (!rail_audit_check(rail_audit_wait_for_stop(E) && E.loc == front && E.edge_throttle_operator == H && W.loc == rear, "the same driver throttles the original train back to the eastern edge"))
		return
	// Headless actors cannot pass the connected-driver entry check. Exercise
	// the continuation after the same drive and route logic reach the edge.
	rail_audit_accept = TRUE
	E.train_edge_continue(H, E, route)
	rail_audit_check(rail_audit_wait(E) && rail_audit_escrows == 2 && QDELETED(E) && QDELETED(W) && QDELETED(C) && QDELETED(bar) && QDELETED(H) && QDELETED(R), "an accepted retry removes the original consist, cargo and both travellers once")
	var/list/driver_payload = length(rail_audit_payloads) ? region_travel_decode(rail_audit_payloads[1]) : null
	var/list/rider_payload = length(rail_audit_payloads) == 2 ? region_travel_decode(rail_audit_payloads[2]) : null
	var/list/rider_seat = rider_payload?["rail_seat"]
	rail_audit_check(driver_payload?["rail_journey"]?["station"] == "Beta Halt" && driver_payload?["train"] && !rider_payload?["train"] && driver_payload?["rail_trip"] == rider_payload?["rail_trip"] && rider_seat?[1] == 2, "the driver carries the consist and journey while the passenger keeps the flatbed location in the accepted record")

/world/New()
	OpenPort("none")
	rail_audit_check(!world.port, "fixture has no listening port")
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
	Master.start_timer_loop()
	try
		rail_audit_run()
	catch (var/exception/E)
		rail_audit_check(FALSE, "exception [E] [E.file]:[E.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rail_audit_failures, "runtime_error" = rail_audit_runtime, "escrow_requests" = rail_audit_escrows, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
