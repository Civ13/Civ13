// Native away trip probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_trips.dm: a worker takes the faction
// truck's key, fuels it, drives out to a far woodlot, loads the logs, drives home,
// carries them to the stockpile and puts the key back.
#include "../faction_away_building/common.dm"

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_trip_probe/"
	map.add_faction_stockpile("Eagles", "Timber", "woodlot", 20, 6, 1, 4, 3)
	var/obj/structure/car_workshop/press = new(locate(6, 8, 1))
	var/datum/vehicle_draught/D = away_truck_design(list("goods" = 20, "far" = 40, "weight" = 60), list("diesel"))
	var/obj/structure/vehicleparts/axis/A = press.build_sheet_vehicle(D)
	if (istext(A) || !A)
		build_p_check(FALSE, "the truck is built: [A]")
		return
	A.vehicle_sheet_code = D.to_code()
	map.record_faction_vehicle("Eagles", A, W)
	var/obj/item/vehicle_key/K = locate() in get_turf(press)
	K.forceMove(locate(14, 20, 1))
	A.engine.fueltank.reagents.clear_reagents()
	for (var/i in 0 to 9)
		new /obj/item/stack/material/wood(locate(20 + i % 4, 6 + round(i / 4), 1), 20, FALSE)
	map.set_faction_work_mode("Eagles", "woodcutting", "nobody")
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker?.task != "trip", "no trip without fuel")
	worker?.stop()
	W.away_up = FALSE
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new(locate(16, 22, 1))
	B.reagents.clear_reagents()
	B.reagents.add_reagent("diesel", 100)
	map.set_faction_work_mode("Eagles", "vehicles", "nobody")
	worker = away_work_start(W)
	build_p_check(worker?.task != "trip", "nor when the work details say nobody takes vehicles")
	worker?.stop()
	map.set_faction_work_mode("Eagles", "vehicles", "everybody")
	W.away_up = FALSE
	worker = away_work_start(W)
	build_p_check(worker && worker.task == "trip" && worker.trip_step == "key", "with fuel a member gets up and goes for the key: [worker?.task] [worker?.trip_step]")
	if (!worker || worker.task != "trip")
		return
	W.stat = CONSCIOUS
	var/list/steps = list()
	var/most = 0
	var/deadline = world.time + 220 SECONDS
	var/quiet = 0
	while (world.time < deadline && W.away_worker && quiet < 25)
		worker.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		if (worker.task == "trip" && worker.work_spot && worker.trip_step && (!steps.len || steps[steps.len] != worker.trip_step))
			steps += worker.trip_step
			world.log << "step [worker.trip_step] at [world.time / 10]s: [W.x],[W.y], truck [A.x],[A.y]"
		var/aboard = 0
		for (var/obj/structure/cargo_hold/hold in away_truck_holds(A, W))
			for (var/obj/item/stack/S in hold.storage)
				aboard += S.amount
		most = max(most, aboard)
		quiet = (worker.busy || worker.route_running || worker.work_spot || worker.haul_load) ? 0 : quiet + 1
		sleep(2)
	build_p_check(most == 200, "all the logs ride in the hold: [most]")
	build_p_check(jointext(steps, " ") == "key fuel out load home unload", "the trip goes step by step: [jointext(steps, " ")]")
	var/home = 0
	var/left = 0
	for (var/obj/item/stack/material/wood/S in world)
		if (isturf(S.loc) && map.faction_stockpile_stored_at("Eagles", S.loc, 0))
			home += S.amount
		else
			left += S.amount
	build_p_check(home == 200 && !left, "all 200 logs lie in the stockpile: [home], and [left] elsewhere")
	build_p_check(isturf(K.loc) && map.faction_stockpile_stored_at("Eagles", K.loc, 0), "the key is back in a stockpile")
	build_p_check(!A.moving && !A.engine.on && !A.driver, "the truck is parked with its engine off at [A.x],[A.y]")
	build_p_check(worker.trips == 1, "one trip is told to the player: [worker.done_text()]")
	if (build_p_failures)
		world.log << "stuck: [worker.task] [worker.trip_step] stock [worker.stock] load [worker.haul_load] at [W.x],[W.y] key [K.loc] tank [A.engine.fueltank.reagents.total_volume] failed [json_encode(worker.failed_targets)]"
