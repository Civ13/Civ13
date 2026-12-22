// Headless probe of what the station's wiring costs. Test-only:
// power_load_probe.py appends it to a temporary copy of civ13.dme with
// maps/EFT/station_crew.dmm. Every check runs, so old code shows all its faults.
var/global/datum/power_load_probe/power_load_probe = new

/datum/power_load_probe
	var/list/checks = list()
	var/list/failures = list()
	var/counting = FALSE
	var/walks = 0
	var/visits = 0
	var/searches = 0 // for spare power to charge from
	var/busy = 0 // milliseconds inside the walks
	var/list/callers = list()
	var/list/grids = list()

/obj/structure/cable/rebuild_supply(obj/requester, request = 0, at_once = FALSE)
	var/datum/power_load_probe/P = power_load_probe
	if (!P || !P.counting || (!requester && !at_once && grid_settling()))
		return ..()
	var/why = "[caller?.name]"
	if (requester)
		why += " [requester.type] held=[power_consumers[requester]] need=[request] age=[world.time - rebuild_time] flow=[currentflow]/[powerflow] denied=[grid_denials ? grid_denials[requester] : 0]"
	var/used = world.tick_usage
	. = ..()
	P.busy += (world.tick_usage - used) * world.tick_lag
	P.walks++
	P.visits += rebuild_visits
	P.callers[why]++
	P.grids["[component_id]"]++

/obj/structure/cable/battery_network()
	. = ..()
	var/datum/power_load_probe/P = power_load_probe
	if (P && P.counting)
		P.searches++
		P.visits += length(.)

/datum/power_load_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		drive()

/// Records check name, passed when problem is empty.
/datum/power_load_probe/proc/report(name, problem, list/details)
	if (problem)
		failures += "[name]: [problem]"
	else
		checks += list(list("check" = name, "details" = details))
	world.log << "[problem ? "FAIL" : "PASS"] [name] [problem] [json_encode(details)]"

/// Counts the walks of ten seconds of the round.
/datum/power_load_probe/proc/check_walks()
	walks = 0
	visits = 0
	searches = 0
	busy = 0
	callers = list()
	grids = list()
	var/list/sizes = list()
	for (var/obj/structure/cable/C in world)
		sizes["[C.component_id]"] = C.component_size
	counting = TRUE
	sleep(100)
	counting = FALSE
	var/cables = 0
	for (var/id in sizes)
		cables += sizes[id]
	for (var/why in callers)
		world.log << "CALLER [callers[why]] [why]"
	for (var/id in grids)
		world.log << "GRID [id] walks [grids[id]] of [sizes[id]] cables"
	// Every source is counted again each second, so each grid is walked about once a second.
	var/each = cables ? visits / cables / 10 : 0
	report("walks", each > 3 ? "each cable is visited [round(each, 0.1)] times a second" : null, list("walks" = walks, "searches" = searches, "visits" = visits, "cables" = cables, "visits_per_cable_second" = round(each, 0.01), "ms" = round(busy, 1)))

/// Machines asking for power hold it, second after second.
/datum/power_load_probe/proc/check_held()
	var/list/first = held()
	sleep(50)
	var/list/second = held()
	var/list/lost = first - second
	var/watts = 0
	for (var/obj/O in second)
		watts += second[O]
	var/lamps = 0
	var/lit = 0
	for (var/obj/structure/lamp/L in world)
		if (L.powerneeded > 0 && L.powersource)
			lamps++
			lit += L.powered
	var/problem = null
	if (lost.len)
		problem = "[lost.len] of [first.len] machines lost their power"
	else if (lit < lamps)
		problem = "[lit] of [lamps] wired lamps are lit"
	report("power held", problem, list("machines" = second.len, "kw" = watts, "lamps" = lamps, "lit" = lit))

/datum/power_load_probe/proc/held()
	var/list/found = list()
	for (var/obj/structure/cable/C in world)
		for (var/obj/O in C.power_consumers)
			found[O] = C.power_consumers[O]
	return found

/// With every source off, the lamps go out within three seconds.
/datum/power_load_probe/proc/check_dead()
	for (var/obj/structure/civ_generator/G in world)
		G.enabled = FALSE
	for (var/obj/structure/battery/B in world)
		B.mode = "off"
	sleep(30)
	var/lit = 0
	for (var/obj/structure/lamp/L in world)
		if (L.powerneeded > 0 && L.powersource && L.powered)
			lit++
	report("dead grid", lit ? "[lit] lamps still burn" : null, null)

/// Nobody on a deck sees a picture of the deck above.
/datum/power_load_probe/proc/check_decks()
	var/ghosts = 0
	for (var/obj/effect/loft_ghost/G in world)
		ghosts++
	report("decks", ghosts ? "[ghosts] pictures of the deck above" : null, list("pieces" = length(loft_pieces)))

/datum/power_load_probe/proc/play()
	var/until = world.time + 9000
	while (!(ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME))
		if (world.time > until)
			throw EXCEPTION("the ticker never became ready")
		sleep(5)
	ticker.admin_started = TRUE
	ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
	until = world.time + 3000
	while (ticker.current_state != GAME_STATE_PLAYING)
		if (world.time > until)
			throw EXCEPTION("the round did not start")
		sleep(5)
	check_decks()
	sleep(300)
	check_walks()
	check_held()
	check_dead()

/datum/power_load_probe/proc/drive()
	try
		play()
	catch (var/exception/e)
		failures += "[e.name] [e.file]:[e.line]"
	var/out = file("result.json")
	out << json_encode(list("passed" = !failures.len, "failure" = failures, "checks" = checks))
	del(world)
