// Simulated peer replies. Run the real aircraft edge controller, vehicle
// codec and party gate in an isolated world.
var/aircraft_recovery_io = FALSE
var/aircraft_wake_timeout = FALSE
var/aircraft_escrow_refuse = FALSE
var/aircraft_escrow_requests = 0
var/list/aircraft_sent_party
var/obj/structure/vehicleparts/axis/aircraft/aircraft_escrow_witness
var/aircraft_escrow_fuel
var/aircraft_escrow_wait = 2
var/aircraft_escrow_preserved
var/mob/living/human/aircraft_late_passenger
var/aircraft_build_checks = 0
var/aircraft_save_ack = FALSE

/datum/transfer_bridge/enabled()
	return aircraft_recovery_io

/datum/transfer_bridge/ready()
	return aircraft_recovery_io

/datum/transfer_bridge/request(path, list/body)
	if (aircraft_recovery_io && path == "/travel/build" && aircraft_late_passenger)
		if (++aircraft_build_checks == 2)
			aircraft_late_passenger.stat = UNCONSCIOUS
	if (aircraft_recovery_io && path == "/save" && aircraft_save_ack)
		return list("ok" = TRUE, "result" = list("ledger_seq" = ledger_base + 1))
	if (aircraft_recovery_io && path == "/escrow")
		aircraft_escrow_requests++
		aircraft_sent_party = body["payloads"]
		if (!QDELETED(aircraft_escrow_witness))
			aircraft_escrow_fuel = aircraft_tank_fuel(aircraft_escrow_witness)
		var/prototype_life = aircraft_escrow_witness?.experimental_use_left
		sleep(aircraft_escrow_wait)
		aircraft_escrow_preserved = !QDELETED(aircraft_escrow_witness) && abs(aircraft_tank_fuel(aircraft_escrow_witness) - aircraft_escrow_fuel) < 0.01 && aircraft_escrow_witness.experimental_use_left == prototype_life
		if (!aircraft_escrow_refuse)
			return list("ok" = TRUE, "result" = list("effect_id" = "aircraft-fixture-[aircraft_escrow_requests]"))
	return null

/datum/shard_group/wake_peer(id, mob/notify = null)
	if (aircraft_wake_timeout)
		sleep(2)
		return "Asia did not answer in time."
	return null

/proc/aircraft_recovery_sailor(turf/T, account)
	var/mob/living/human/H = new(T)
	H.real_name = account
	H.age = 30
	var/datum/agent_character/actor = new
	actor.body = H
	actor.owner_agent = account
	agent_characters[H] = actor
	return H

/proc/aircraft_wait_crossing(obj/structure/vehicleparts/axis/aircraft/A)
	var/deadline = world.time + aircraft_escrow_wait + 90
	while (!QDELETED(A) && A.air_crossing_asking && world.time < deadline)
		sleep(1)
	return QDELETED(A) || !A.air_crossing_asking

/proc/aircraft_recovery_to_east_edge(obj/structure/vehicleparts/axis/aircraft/A)
	for (var/step in 1 to world.maxx)
		for (var/obj/structure/vehicleparts/frame/F in A.frames())
			if (F.x == world.maxx)
				return TRUE
		if (!aircraft_step(A))
			return FALSE
	return FALSE

/proc/aircraft_crossing_recovery_checks()
	aircraft_recovery_io = TRUE
	shard_group.enabled = TRUE
	shard_group.region = "europe"
	shard_group.edge_travel_oceans = TRUE
	shard_group.peers["asia"] = list("name" = "Asia", "kind" = "SURFACE", "state" = "ASLEEP")
	transfer_bridge.peers = list("asia")
	diary = world.log
	config.log_game = TRUE
	makeDatumRefLists()
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	world.maxz = 3
	for (var/x in 1 to world.maxx)
		for (var/y in 1 to world.maxy)
			new /turf/sky/building(locate(x, y, 3))
	var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model("Trainer", locate(8, 42, 3))
	A.set_flight_state(AIRCRAFT_CRUISE)
	A.engine.on = TRUE
	A.moving = TRUE
	A.currentspeed = A.speeds
	aircraft_check(aircraft_taxi_turn(A, "left") && A.dir == EAST, "the trainer turns toward the linked edge")
	var/obj/item/vehicleparts/wheel/modular/column = A.wheel
	var/obj/structure/bed/chair/drivers/seat = column.drivingchair
	var/obj/structure/bed/chair/carseat/passenger_seat
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		passenger_seat = locate(/obj/structure/bed/chair/carseat) in F.loc
		if (passenger_seat)
			break
	var/mob/living/human/pilot = aircraft_recovery_sailor(get_turf(seat), "probepilot")
	var/mob/living/human/passenger = aircraft_recovery_sailor(get_turf(passenger_seat), "probepassenger")
	seat.buckle_mob(pilot)
	passenger_seat.buckle_mob(passenger)
	A.add_transporting(FALSE)
	aircraft_check(A.driver == pilot && column.loc == pilot && passenger.buckled == passenger_seat, "crew use the original pilot and passenger seats")
	aircraft_check(aircraft_recovery_to_east_edge(A), "the trainer flies to the map edge with both crew aboard")
	var/gear = A.currentspeed
	var/turf/pilot_tile = get_turf(pilot)
	var/turf/passenger_tile = get_turf(passenger)
	Master.start_timer_loop()
	aircraft_wake_timeout = TRUE
	aircraft_check(!A.do_vehicle_check() && A.air_crossing_asking && aircraft_wait_crossing(A), "flying into Europe's east edge enters the crossing controller and recovers from a wake timeout")
	aircraft_check(!QDELETED(A) && column.loc == pilot && pilot.buckled == seat && passenger.buckled == passenger_seat && !pilot.travel_held() && aircraft_escrow_requests == 0, "wake timeout leaves the crew and controls in place")

	shard_group.peers["asia"]["state"] = "UP"
	A.edge_blocked = FALSE
	aircraft_escrow_refuse = TRUE
	aircraft_escrow_witness = A
	aircraft_late_passenger = passenger
	aircraft_check(!A.do_vehicle_check() && A.air_crossing_asking && aircraft_wait_crossing(A) && aircraft_build_checks == 2 && passenger.stat == UNCONSCIOUS && aircraft_escrow_requests == 0, "a passenger who loses consciousness during readiness checks refuses the whole flight before escrow")
	aircraft_late_passenger = null
	passenger.stat = CONSCIOUS
	A.edge_blocked = FALSE
	var/obj/structure/engine/internal/E = A.engine
	var/fuel_type = E.fuels[1]
	var/cruise_charge = A.air_crossing_fuel_need(1, pilot)
	E.fueltank.reagents.clear_reagents()
	E.fueltank.reagents.add_reagent(fuel_type, cruise_charge, safety = TRUE)
	aircraft_check(!A.do_vehicle_check() && A.air_crossing_asking && aircraft_wait_crossing(A) && aircraft_escrow_requests == 0, "cruise fuel alone refuses before creating an empty arrival tank")
	E.fueltank.reagents.clear_reagents()
	E.fueltank.reagents.add_reagent(fuel_type, cruise_charge, safety = TRUE)
	var/list/other_fuels = E.fuels - fuel_type
	var/reserve_type = other_fuels[1]
	// Enough for the reserve, too little for the cruise charge as well.
	var/reserve = max(0.1, A.flight_burn_per_second() + engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE))
	E.fueltank.reagents.add_reagent(reserve_type, reserve + cruise_charge / 2, safety = TRUE)
	aircraft_check(A.air_crossing_fuel(cruise_charge) == fuel_type, "a separate accepted fuel can supply the reserve ([E.fueltank.reagents.get_reagent_amount(fuel_type)] [fuel_type], [E.fueltank.reagents.get_reagent_amount(reserve_type)] [reserve_type])")
	E.fueltank.reagents.clear_reagents()
	E.fueltank.reagents.add_reagent(fuel_type, 450, safety = TRUE)
	A.edge_blocked = FALSE
	E.start_running()
	A.experimental_node = "flight"
	A.experimental_use_left = 500
	A.experimental_use_watch()
	aircraft_escrow_wait = 115
	var/fuel = aircraft_tank_fuel(A)
	aircraft_check(!A.do_vehicle_check() && A.air_crossing_asking && aircraft_wait_crossing(A) && aircraft_escrow_requests == 1, "a retry reaches the real party escrow and is refused")
	aircraft_check(!QDELETED(A) && A.wheel == column && column.loc == pilot && pilot.buckled == seat && passenger.buckled == passenger_seat, "escrow refusal keeps the same airframe, control column and occupied seats")
	aircraft_check(!QDELETED(A) && get_turf(pilot) == pilot_tile && get_turf(passenger) == passenger_tile && !pilot.travel_held() && !passenger.travel_held(), "escrow refusal keeps both crew on their own tiles and releases their holds")
	if (QDELETED(A))
		return
	aircraft_check(A.engine.on && A.airborne() && A.moving && A.currentspeed == gear, "refusal preserves gear, flight and engine ([A.currentspeed] of [gear])")
	aircraft_check(isnum(aircraft_escrow_fuel) && abs(aircraft_escrow_fuel - fuel) < 0.01, "the trainer still has its original fuel at escrow ([aircraft_escrow_fuel] of [fuel])")
	aircraft_check(aircraft_escrow_preserved, "a refused wait spans engine and prototype ticks without spending fuel or prototype life")
	aircraft_check(!length(agent_departure_rows("probepilot")) && !length(agent_departure_rows("probepassenger")), "no agent departure notice is published for refused crew")
	aircraft_check(aircraft_taxi_turn(A, "left") && A.dir == NORTH, "the original column turns the trainer north")
	var/turf/turned = get_turf(A)
	aircraft_check(aircraft_step(A) && get_turf(A) != turned, "the turned trainer flies away from the border's heading")
	var/engine_generation = E.run_generation
	var/prototype_life = A.experimental_use_left
	A.experimental_count_use(1)
	var/resume_deadline = world.time + 15
	while (world.time < resume_deadline && aircraft_tank_fuel(A) >= aircraft_escrow_fuel)
		sleep(1)
	aircraft_check(E.on && E.run_generation == engine_generation && aircraft_tank_fuel(A) < aircraft_escrow_fuel && A.experimental_use_left < prototype_life, "the original engine chain and prototype accounting resume after refusal")
	aircraft_escrow_wait = 2
	aircraft_check(aircraft_taxi_turn(A, "right") && !A.do_vehicle_check() && A.air_crossing_asking, "the same crew turn east and retry the crossing")
	aircraft_escrow_refuse = FALSE
	aircraft_check(aircraft_wait_crossing(A) && QDELETED(A) && aircraft_escrow_requests == 2, "the original airframe is removed only after the retry is accepted")
	aircraft_check(length(aircraft_sent_party) == 2, "escrow carries the two crew in one flight")
	if (length(aircraft_sent_party) == 2)
		var/list/lead = region_travel_decode(aircraft_sent_party[1])
		var/list/follower = region_travel_decode(aircraft_sent_party[2])
		aircraft_check(lead?["pilot"] && islist(lead["plane"]) && !follower?["plane"] && lead["flight"] == follower?["flight"], "the pilot carries the plane and the passenger shares the flight")
	aircraft_check(!length(agent_departure_rows("probepilot")) && !length(agent_departure_rows("probepassenger")), "escrow alone sends no departure notice before the removal is durable")
	transfer_bridge.ledger_base = 0
	var/list/capture = transfer_bridge.capture("aircraft-fixture-save")
	transfer_bridge.saved(capture)
	aircraft_check(!length(agent_departure_rows("probepilot")) && !length(agent_departure_rows("probepassenger")), "a failed save acknowledgement sends no departure notice")
	aircraft_save_ack = TRUE
	transfer_bridge.saved(capture)
	transfer_bridge.saved(capture)
	var/list/pilot_notices = agent_departure_rows("probepilot")
	var/list/passenger_notices = agent_departure_rows("probepassenger")
	aircraft_check(length(pilot_notices) == 1 && length(passenger_notices) == 1 && pilot_notices[1]["destination"] == "asia" && passenger_notices[1]["destination"] == "asia", "the saved handoff publishes each ordinary crew departure once")

	var/obj/structure/vehicleparts/axis/aircraft/B = build_aircraft_model("Cargo plane", locate(8, 25, 3))
	B.set_flight_state(AIRCRAFT_CRUISE)
	B.engine.on = TRUE
	B.moving = TRUE
	B.currentspeed = B.speeds
	aircraft_check(aircraft_taxi_turn(B, "left"), "the cargo plane turns toward the linked edge")
	var/turf/hold_tile
	for (var/obj/structure/vehicleparts/frame/F in B.components)
		if (locate(/obj/structure/table/carboot) in F.loc)
			hold_tile = F.loc
			break
	var/obj/item/stack/material/wood/planks = new(hold_tile, 12)
	var/obj/structure/bed/chair/drivers/cargo_seat = B.wheel.drivingchair
	var/mob/living/human/freighter = aircraft_recovery_sailor(get_turf(cargo_seat), "probefreighter")
	cargo_seat.buckle_mob(freighter)
	B.add_transporting(FALSE)
	aircraft_check(aircraft_recovery_to_east_edge(B), "the cargo plane flies to the map edge with its load")
	var/turf/cargo_tile = get_turf(planks)
	var/saved = planks.should_save
	var/cargo_fuel = aircraft_tank_fuel(B)
	aircraft_escrow_refuse = TRUE
	aircraft_escrow_witness = B
	aircraft_escrow_fuel = null
	var/escrows_before = aircraft_escrow_requests
	aircraft_check(!B.do_vehicle_check() && B.air_crossing_asking && aircraft_wait_crossing(B) && aircraft_escrow_requests == escrows_before + 1, "a loaded cargo plane reaches escrow before the refusal")
	aircraft_check(!QDELETED(B) && !QDELETED(planks) && planks.loc == cargo_tile && planks.amount == 12 && planks.should_save == saved, "cargo stays on its original tile and can still be saved")
	aircraft_check(isnum(aircraft_escrow_fuel) && abs(aircraft_escrow_fuel - cargo_fuel) < 0.01, "the cargo plane still has its original fuel at escrow ([aircraft_escrow_fuel] of [cargo_fuel])")
	if (!QDELETED(B))
		B.edge_blocked = FALSE
		aircraft_escrow_refuse = FALSE
		var/fuel_due = B.air_crossing_fuel_need(1, freighter)
		aircraft_check(!B.do_vehicle_check() && B.air_crossing_asking && aircraft_wait_crossing(B) && QDELETED(B) && QDELETED(planks), "accepted cargo crossing removes the source plane and cargo together")
		var/list/payload = length(aircraft_sent_party) ? region_travel_decode(aircraft_sent_party[1]) : null
		var/list/record = payload?["plane"]?["record"]
		var/tank_fuel = 0
		for (var/list/node in record?["nodes"])
			for (var/list/F in node["fuel"])
				tank_fuel += F["volume"]
		aircraft_check(isnum(aircraft_escrow_fuel) && abs(tank_fuel - (aircraft_escrow_fuel - fuel_due)) < 0.02 && length(record?["cargo"]), "the accepted record carries cargo and charges only the cruise fuel")
		var/turf/arrival = air_crossing_arrival_turf(payload, TRUE)
		var/obj/structure/vehicleparts/axis/aircraft/arrived = air_crossing_find(payload?["flight"])
		aircraft_check(arrival && arrived && abs(aircraft_tank_fuel(arrived) - tank_fuel) < 0.02, "the synthetic destination builds the accepted cargo plane with its remaining usable fuel")
		if (arrival && arrived)
			var/mob/living/human/arriving_pilot = aircraft_recovery_sailor(arrival, "probearrival")
			air_crossing_arrived(arriving_pilot, payload, TRUE)
			aircraft_check(arrived.driver == arriving_pilot && arrived.engine.on && arrived.airborne() && aircraft_step(arrived), "the arriving pilot takes the original model's controls and flies on")
