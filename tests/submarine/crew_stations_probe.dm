// The crew stations of a submarine (crew submarine plan, wave 2): the sonar
// station (code/modules/naval/hull_sonar.dm), breakers and water shorts
// (hull_electrics.dm), the crewed naval reactor plant
// (code/modules/1713/machinery/reactor_crewed.dm) and the reactor desk
// (hull_reactor_desk.dm), aboard a sealed steel hull over a synthetic open sea.
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 10
	maxz = 4
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/crew_probe/New()
	return

/obj/map_metadata/crew_probe_fixture
	building_levels = TRUE
/obj/map_metadata/crew_probe_fixture/New()
	return

var/crew_failures = 0
var/crew_runtime_error = FALSE
/proc/crew_probe_check(condition, label)
	if (!condition)
		crew_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	crew_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/crew_probe_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.task_triggered_event = new
	// Sparks from a shorted board schedule their own removal.
	processes.scheduler = new /process/scheduler
	processes.scheduler.setup()
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/crew_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-crew-stations"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/wall/rockwall : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	crew_probe_check(sea_storey_diving_on() && sea_storey_seabed_cell(locate(4, 4, 3)) && building_open_turf(locate(4, 4, 4)), "deep water storeys lie under the hull")



// A 5x5 steel hull: every tile plated and under a concrete slab, the rim
// watertight bulkheads round a 3x3 compartment.
/proc/crew_probe_hull()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			// Nearby pillars also support slabs; one pillar per tile would
			// exceed the crossing cargo limit before testing the circuit.
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
			if (x == 7 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 3 || x == 7 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(5, 5, 3))
	crew_probe_check(isnull(H.commission("Crew test", NORTH)) && H.craft && H.craft.ledger, "a sealed steel hull commissions")
	return H


// Boards with a switch for grid power, so the probe needs no running engine.
var/crew_probe_power = TRUE
/obj/structure/hull_sonar_station/crew_probe/draw_cable_power()
	return crew_probe_power
/obj/structure/reactor_desk/crew_probe/draw_cable_power()
	return crew_probe_power

/// Settles the plant as if seconds had passed, a minute at a time.
/proc/crew_probe_run(obj/structure/engine/external/steam/nuclear/P, seconds)
	while (seconds > 0)
		var/step = min(60, seconds)
		P.plant_settled = world.time - step * 10
		P.plant_settle()
		seconds -= step

/proc/crew_probe_sonar(datum/hull_ledger/L)
	var/obj/structure/hull_sonar_station/crew_probe/away = new(locate(20, 8, 3))
	crew_probe_check(findtext(away.sonar_refusal(), "commissioned hull"), "a sonar station off any hull serves nothing ([away.sonar_refusal()])")
	qdel(away)
	var/obj/structure/hull_sonar_station/crew_probe/S = new(locate(4, 6, 3))
	crew_probe_check(S.ledger() == L && S.listen_storey() == -1, "aboard, it listens just under the surface")
	crew_probe_power = FALSE
	crew_probe_check(findtext(S.sonar_refusal(), "Cable"), "with no power the board is dark ([S.sonar_refusal()])")
	crew_probe_power = TRUE
	crew_probe_check(isnull(S.sonar_refusal()), "powered over deep water it works ([S.sonar_refusal()])")
	var/turf/far = locate(14, 5, 3)
	var/turf/near = locate(11, 5, 3)
	var/obj/structure/loft/sea_water/W1 = sea_storey_piece(far, -2)
	var/obj/structure/loft/sea_water/W2 = sea_storey_piece(near, -1)
	crew_probe_check(W1 && W2, "the sea lays water pieces beside her")
	var/mob/living/simple_animal/sea/predator/hunter_shark/shark = new(far)
	shark.npc_loft_land_on(W1)
	var/mob/living/simple_animal/sea/shoal/fish = new(near)
	fish.npc_loft_land_on(W2)
	crew_probe_check(isnull(S.listen(null)) && S.last_sweep["mode"] == "LISTEN", "listening takes a sweep")
	var/list/C = S.last_sweep["contacts"]
	crew_probe_check(length(C) == 1 && C[1]["kind"] == "animal" && C[1]["level"] == "below" && C[1]["bearing"] == submarine_bearing(get_turf(S), far), "listening hears the shark below her but not the small fish ([json_encode(C)])")
	crew_probe_check(isnull(S.ping(null)) && S.last_sweep["mode"] == "PING", "a ping goes out")
	C = S.last_sweep["contacts"]
	crew_probe_check(length(C) == 2 && C[1]["what"] == "small fish" && C[1]["level"] == "level" && C[2]["tiles"] == get_dist(get_turf(S), far), "the ping finds the fish and the shark, nearest first ([json_encode(C)])")
	crew_probe_check(islist(S.last_sweep["echoes"]) && length(S.last_sweep["echoes"]) == 8, "the ping echoes off rock in eight directions")
	crew_probe_check(findtext(S.ping(null), "ringing"), "a second ping must wait")
	var/list/heard = sea_noise_heard(far, -2)
	crew_probe_check(heard && heard[1] == get_turf(S), "the shark hears the ping ([json_encode(heard)])")
	var/list/R = S.mfd_reading("SONAR", null, null)
	crew_probe_check(R["mode"] == "PING" && length(R["contacts"]) == 2 && !R["ping_ready"] && R["breaker"] == "closed" && ("Ping" in R["controls"]), "the SONAR page reads the last sweep ([json_encode(R)])")
	crew_probe_check(S.mfd_kind() == "hull" && S.mfd_pages(null)[1] == "SONAR", "the sonar station offers SONAR")
	// Water in its room shorts it.
	L.add_water(L.capacity() * 0.3, L.capacity())
	crew_probe_check(findtext(S.sonar_refusal(), "breaker") && S.breaker_tripped, "water in its room trips its breaker ([S.sonar_refusal()])")
	crew_probe_check(findtext(S.hull_breaker_reset(null), "Pump the room dry"), "the breaker will not reset while the room is wet")
	L.water = 0
	for (var/i in 1 to L.bay_water.len)
		L.bay_water[i] = 0
	crew_probe_check(isnull(S.hull_breaker_reset(null)) && isnull(S.sonar_refusal()), "pumped dry, the breaker resets and the board works")
	qdel(shark)
	qdel(fish)
	qdel(S)

/proc/crew_probe_reactor(datum/hull_ledger/L)
	var/obj/structure/engine/external/steam/nuclear/P = new(locate(6, 4, 3))
	P.anchored = TRUE
	P.core_loaded = TRUE
	P.core_left = 1000
	var/obj/structure/reactor_desk/crew_probe/D = new(locate(4, 4, 3))
	crew_probe_check(P.crewed_reactor() && D.reactor() == P, "the desk runs the naval plant aboard her")
	crew_probe_power = FALSE
	crew_probe_check(isnull(D.desk_refusal()), "with the grid dead the desk runs on its instrument battery")
	var/full = D.battery_orders
	crew_probe_check(isnull(D.work("Take the rods by hand", null)) && P.plant_manual && D.battery_orders == full - 1, "an order off the grid spends a battery order")
	crew_probe_check(isnull(D.work("Scram", null)) && P.plant_scrammed, "off the grid the desk scrams the plant")
	P.plant_temp = 0
	crew_probe_check(isnull(D.work("Reset the scram", null)) && !P.plant_scrammed && D.battery_orders == full - 3, "off the grid the desk resets a cool scram")
	D.work("Rods to automatic", null)
	D.battery_orders = 0
	crew_probe_check(findtext(D.desk_refusal(), "Cable"), "with its battery flat an unpowered desk is dark")
	crew_probe_power = TRUE
	crew_probe_check(isnull(D.desk_refusal()) && D.battery_orders == full, "powered, the desk works and its battery recharges")
	crew_probe_check(D.mfd_kind() == "reactor" && D.mfd_pages(null)[1] == "REACTOR" && D.mfd_title(null) == P.name, "the desk offers REACTOR")

	// On automatic the plant runs as it always has.
	P.on = TRUE
	P.currentpower = P.defaultmaxpower
	crew_probe_run(P, 600)
	crew_probe_check(P.plant_temp > 28 && P.plant_temp < 36 && !P.plant_scrammed && !P.plant_alarm, "at full power with pumps and turbine working the core sits near 32% ([P.plant_temp])")
	var/left = P.core_left
	crew_probe_check(P.external_heat_power(TRUE) == P.defaultmaxpower && P.core_left < left, "on automatic it gives full power and burns its core")
	crew_probe_check(P.crewed_reactor_state() == "running", "the desk reads it running")
	var/list/R = D.mfd_reading("REACTOR", null, null)
	crew_probe_check(R["state"] == "running" && length(R["gauges"]) == 7 && ("Scram" in R["controls"]) && ("Take the rods by hand" in R["controls"]), "the REACTOR page reads its gauges and keys ([json_encode(R)])")

	// Stopping the coolant pumps at full power scrams it.
	crew_probe_check(isnull(D.work("Stop coolant pumps", null)) && !P.plant_pumps, "the desk stops the coolant pumps")
	crew_probe_run(P, 120)
	crew_probe_check(P.plant_scrammed && P.plant_alarm && P.external_heat_power(TRUE) == 0, "without pumps the core heats, sounds the alarm and scrams ([P.plant_temp])")
	P.on = FALSE
	P.currentpower = 0
	P.plant_settle()
	crew_probe_check(P in processing_objects, "a hot plant keeps settling with its turbine stopped")
	crew_probe_check(isnull(D.work("Start coolant pumps", null)), "the pumps start again")
	crew_probe_run(P, 1200)
	crew_probe_check(!P.plant_scrammed && P.plant_temp < 30 && !(P in processing_objects), "cooled, an automatic plant resets its own scram and stops settling ([P.plant_temp])")

	// By hand: rods out with the turbine stopped runs hot.
	crew_probe_check(isnull(D.work("Take the rods by hand", null)) && P.plant_manual && P.plant_rods == 100, "the crew takes the rods in hand")
	crew_probe_check(P.external_heat_power(FALSE) == 0, "with the rods in it cannot start")
	for (var/i in 1 to 10)
		D.work("Rods out 10", null)
	crew_probe_check(P.plant_rods == 0 && P.external_heat_power(FALSE) == P.defaultmaxpower, "rods drawn, it could give full power")
	crew_probe_run(P, 600)
	crew_probe_check(P.plant_alarm && !P.plant_scrammed && P.plant_temp > 45 && P.plant_temp < 60, "rods out with the turbine stopped, the pumps just hold it below scram ([P.plant_temp])")
	crew_probe_check(P in processing_objects, "a plant making heat settles on its own with its turbine stopped")
	D.work("Scram", null)
	crew_probe_check(P.plant_scrammed && P.plant_rods == 100, "the scram key drops the rods")
	crew_probe_check(findtext(D.work("Reset the scram", null), "hot"), "a hot plant's scram cannot be reset")
	crew_probe_check(findtext(D.work("Rods out 10", null), "Reset the scram"), "rods cannot be drawn while scrammed")
	crew_probe_run(P, 1800)
	crew_probe_check(P.plant_scrammed && isnull(D.work("Reset the scram", null)) && !P.plant_scrammed, "by hand the scram waits for the crew, then resets once cool ([P.plant_temp])")

	// Left to burn: pumps off, rods out, turbine stopped.
	D.work("Stop coolant pumps", null)
	P.plant_rods = 0
	P.plant_temp = 95
	crew_probe_run(P, 60)
	crew_probe_check(P.plant_burnt() && P.plant_scrammed && P.crewed_reactor_state() == "ruined", "a core left far past scram temperature burns out ([P.plant_damage])")
	crew_probe_check(findtext(D.work("Reset the scram", null), "Weld"), "a burnt-out core must be welded first")
	crew_probe_check(P.external_heat_power(FALSE) == 0, "a burnt-out core gives nothing")
	P.plant_damage = 0
	P.plant_scrammed = FALSE
	D.work("Start coolant pumps", null)
	D.work("Rods to automatic", null)
	crew_probe_run(P, 1800)

	// Water in the plant's compartment shorts its pumps.
	L.add_water(L.capacity() * 0.3, L.capacity())
	crew_probe_check(!P.plant_pumps_running() && P.breaker_tripped, "water in its compartment shorts the coolant pumps")
	crew_probe_check(findtext(D.desk_refusal(), "breaker"), "and the desk beside it ([D.desk_refusal()])")
	crew_probe_check(D.desk_keys() ~= list("Reset the desk breaker"), "a dead desk offers only its breaker ([json_encode(D.desk_keys())])")
	L.water = 0
	for (var/i in 1 to L.bay_water.len)
		L.bay_water[i] = 0
	crew_probe_check(isnull(D.work("Reset the desk breaker", null)) && ("Reset pump breaker" in D.desk_keys()), "dry, the desk resets and offers the pump breaker")
	crew_probe_check(isnull(D.work("Reset pump breaker", null)) && P.plant_pumps_running(), "the pump breaker resets")
	var/list/saved = list(P.plant_manual, P.plant_rods, P.plant_pumps, P.plant_temp, P.plant_damage)
	crew_probe_check(saved[3] == TRUE, "plant state is plain saved variables")
	qdel(D)
	qdel(P)

	// Off a hull the desk runs the nearest crewed reactor on its storey.
	var/obj/structure/reactor_core/compact/core = new(locate(18, 8, 3))
	var/obj/structure/reactor_desk/crew_probe/base_desk = new(locate(16, 8, 3))
	crew_probe_check(base_desk.reactor() == core, "off a hull the desk finds the compact reactor beside it")
	var/list/G = core.crewed_reactor_gauges()
	crew_probe_check(length(G) == 6 && G[4]["name"] == "Core temperature", "the shared core gives its own gauges")
	core.rods = 50
	crew_probe_check(isnull(base_desk.work("Scram", null)) && core.rods == 100, "the desk scrams a compact reactor")
	qdel(base_desk)
	qdel(core)

/proc/crew_probe()
	crew_probe_world()
	var/obj/structure/hull_tiller/H = crew_probe_hull()
	var/datum/hull_ledger/L = H.craft.ledger
	crew_probe_sonar(L)
	crew_probe_reactor(L)

	// The dive station shares the breaker.
	var/obj/structure/hull_dive_station/station = new(locate(4, 5, 3))
	station.breaker_tripped = TRUE
	crew_probe_check(!station.has_power(), "a diving station with a tripped breaker has no power")
	crew_probe_check(isnull(station.hull_breaker_reset(null)) && !station.breaker_tripped, "dry, its breaker resets")

	// Sheet codes, wiring and research.
	var/list/pieces = ship_draught_pieces()
	crew_probe_check(pieces["SN"]["path"] == /obj/structure/hull_sonar_station && pieces["RD"]["path"] == /obj/structure/reactor_desk, "sheets fit a sonar station and a reactor desk")
	crew_probe_check(sea_hull_wiring_kind(/obj/structure/hull_sonar_station) == "sonar" && sea_hull_wiring_kind(/obj/structure/reactor_desk) == "reactor_desk" && sea_wiring_appliance("sonar") && sea_wiring_appliance("reactor_desk"), "both boards keep their power lead across a crossing")
	build_research_tree()
	crew_probe_check(get_recipe_node_req("/obj/structure/hull_sonar_station") == "sealed_habitats" && get_recipe_node_req("/obj/structure/reactor_desk") == "compact_reactors", "the sonar station needs Sealed Habitats, the reactor desk Compact Reactors")

/world/New()
	OpenPort("none")
	try
		crew_probe_check(!world.port, "fixture has no listening port")
		crew_probe()
	catch (var/exception/e)
		crew_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = crew_failures, "runtime_error" = crew_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
