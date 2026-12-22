// Headless Station Crew round-flow probe. Test-only: native_probe.py appends it
// to a temporary copy of civ13.dme with maps/EFT/station_crew.dmm selected. The
// production mode code runs unchanged; the probe boots the map, checks its mode
// objects, joins crew through their jobs, picks the traitors, and runs the
// escape shuttle to the end of the round.
var/global/datum/station_crew_probe/station_crew_probe = new

/mob/living/human/station_crew_probe_actor
/mob/living/human/station_crew_probe_actor/ssd_check()
	return FALSE

/datum/station_crew_probe
	var/list/checks = list()
	var/phase = "startup"
	var/broke = null // the last requirement that failed
	var/started_tod = 0

/datum/station_crew_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/station_crew_probe/proc/mark(name)
	phase = name
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time)), "phase.json")

/datum/station_crew_probe/proc/pass(name, list/details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/station_crew_probe/proc/require(condition, message)
	if (!condition)
		broke = message
		throw EXCEPTION(message)

/datum/station_crew_probe/proc/wait_for(datum/target, proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(target, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/station_crew_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/station_crew_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/station_crew_probe/proc/shift_running()
	return station_shift() != null

/datum/station_crew_probe/proc/count_of(list/L)
	return islist(L) ? L.len : 0

/// Spawns a crew member at a join landmark through the job with title.
/datum/station_crew_probe/proc/join(title, key)
	var/list/spawns = latejoin_turfs["JoinLateStation"]
	// As job_controller does: a free join point, then up onto its storey (storey_spawns.dm).
	var/turf/spot = null
	var/storey = 0
	for (var/turf/T in shuffle(spawns.Copy()))
		storey = latejoin_storey_at("JoinLateStation", T)
		if (!storey || loft_walkable(T, null, storey))
			spot = T
			break
	require(spot, "no free join point")
	var/mob/living/human/station_crew_probe_actor/H = new(spot)
	if (storey)
		H.loft_wake_on(storey)
	require(storey_of(H) == storey, "joined on storey [storey_of(H)], not [storey]")
	H.ckey = null
	H.mind = new /datum/mind(key)
	H.mind.current = H
	H.mind.key = key
	// Another mode has a job of the same title (Deep Crew's Captain): the lobby must find this mode's.
	var/datum/job/J = job_master.GetJob(title)
	require(istype(J, /datum/job/civilian/crew_round/station), "job [title] is [J ? J.type : "missing"]")
	require(J, "job [title] missing")
	// As AssignRole does: the job and its filled slot.
	H.mind.assigned_job = J
	H.original_job = J
	H.original_job_title = J.title
	J.current_positions++
	require(J.equip(H), "job [title] did not equip")
	H.mind.name = H.real_name
	return H

/datum/station_crew_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for(src, "scheduler_ready", 9000, "Scheduler/ticker never became ready")
		var/obj/map_metadata/station_crew/M = map
		require(istype(M), "map is [map ? map.type : "null"], not station_crew")
		require(crew_roster(), "no crew roster at load")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for(src, "game_playing", 3000, "Round did not reach PLAYING")
		mark("map")
		require(count_of(latejoin_turfs["JoinLateStation"]) == 7, "join landmarks: [count_of(latejoin_turfs["JoinLateStation"])]")
		var/list/docks = world_escape_docks()
		require(docks.len == 1, "escape docks: [docks.len]")
		var/obj/structure/escape_dock/dock = docks[1]
		var/list/dock_turfs = dock.dock_turfs()
		require(dock_turfs.len == 56, "dock tiles: [dock_turfs.len]")
		var/list/doors = world_escape_doors()
		require(doors.len >= 2, "escape dock doors: [doors.len]")
		var/consoles = 0
		for (var/obj/structure/comms_console/C in world)
			consoles++
		require(consoles == 1, "comms consoles: [consoles]")
		require(room_compartments_on() && open_space_eva(), "station rooms and open space are off")
		// Brig and prison wing: every cell timer holds one cell door of its own, on its own deck.
		var/list/timers = station_security().brig_timers
		require(timers.len == 7, "cell timers: [timers.len]")
		for (var/obj/structure/brig_timer/BT in timers)
			var/list/held = BT.cell_doors()
			require(held.len == 1, "[BT.name] holds [held.len] doors")
			var/obj/structure/cell_door = held[1]
			require(cell_door.storey_fitting == BT.storey_fitting, "[BT.name] is on storey [BT.storey_fitting], its door on [cell_door.storey_fitting]")
		pass("map_objects", list("dock_tiles" = dock_turfs.len, "doors" = doors.len))
		mark("storeys")
		// One level: the decks and maintenance levels are storeys 1-4 of Deck 1.
		require(world.maxz == 1, "levels: [world.maxz]")
		require(length(loft_pieces) > 15000, "storey pieces: [length(loft_pieces)]")
		require(dock.storey_fitting == 4, "escape dock on storey [dock.storey_fitting]")
		var/list/dock_box = dock.dock_turfs()
		for (var/turf/J in latejoin_turfs["JoinLateStation"])
			require(latejoin_storey_at("JoinLateStation", J) == 4 && loft_walkable(J, null, 4), "join point [J.x],[J.y] not on Deck 3's floor")
			require(J in dock_box, "join point [J.x],[J.y] is not aboard the shuttle at the dock")
		// A hall of each storey (Deck 1: the freight floor) is one sealed room holding breathable air.
		var/list/halls = list()
		for (var/s in 0 to 4)
			var/datum/compartment/hall = null
			for (var/y in 38 to 41)
				for (var/x in 21 to 107)
					hall = compartment_at(locate(x, y, 1), s)
					if (hall)
						break
				if (hall)
					break
			require(hall, "no room on the hall tiles of storey [s]")
			require(!hall.breaches && hall.air().breathable(), "storey [s] hall: [hall.breaches] breaches, [hall.turfs.len] tiles")
			halls["[s]"] = hall.turfs.len
		// Floor trims up on a storey stay objects on its boards (floor_decal.dm).
		var/trims = 0
		for (var/obj/effect/floor_decal/FD in world)
			if (storey_from_hide_level(FD.invisibility))
				trims++
		require(trims > 1000, "floor trims kept on storeys: [trims]")
		// Each storey's rooms keep their own names (room_descriptions.dm), not Deck 1's areas under them.
		var/list/named = list()
		for (var/obj/structure/room_description/D in world)
			if (D.room_storey && room_name_of(D, D.room_storey) == D.room_name)
				named["[D.room_storey]"] = (named["[D.room_storey]"] || 0) + 1
		for (var/s in 1 to 4)
			require(named["[s]"] >= 20, "rooms named on storey [s]: [named["[s]"] || 0]")
		pass("storeys", list("pieces" = length(loft_pieces), "hall_tiles" = halls, "storey_trims" = trims, "named_rooms" = named))
		mark("power")
		power_checks()
		mark("shift")
		wait_for(src, "shift_running", 600, "the shift never started")
		var/datum/station_shift/S = station_shift()
		require(S.shuttle == "idle" && S.ferry == "docked" && S.alert == "green", "shift did not start on green with the station shuttle docked ([S.shuttle], [S.ferry])")
		pass("shift_started")
		mark("crew")
		var/mob/living/human/captain = join("Captain", "probecaptain")
		var/mob/living/human/officer = join("Security crew", "probeofficer")
		var/mob/living/human/cook = join("Service crew", "probecook")
		var/mob/living/human/tech = join("Engineering crew", "probetech")
		var/mob/living/human/medic = join("Medical crew", "probemedic")
		var/mob/living/human/clerk = join("Supply crew", "probeclerk")
		var/datum/crew_roster/R = crew_roster()
		var/list/who = list()
		for (var/datum/crew_member/CM in R.members)
			who += "[CM.mind?.key]:[CM.department?.id]"
		require(R.members.len == 6, "roster members: [R.members.len] ([jointext(who, ", ")])")
		require(access_allows(captain, list("command_head")) && access_allows(officer, list("security")), "badges not issued")
		require(captain.w_uniform && cook.shoes, "kit not issued")
		// Everyone rides in on the station shuttle; then they step off onto the station's ring hall.
		var/turf/hall_tile = null
		for (var/x in 60 to 107)
			var/turf/T = locate(x, 40, 1)
			if (loft_walkable(T, null, dock.storey_fitting) && !(T in dock_turfs))
				hall_tile = T
				break
		require(hall_tile, "no ring hall floor on the shuttle's deck")
		for (var/mob/living/human/H in list(captain, officer, cook, tech, medic, clerk))
			require(get_turf(H) in dock_turfs, "[H.real_name] did not arrive aboard the shuttle ([H.x],[H.y])")
			H.forceMove(hall_tile)
			H.loft_wake_on(dock.storey_fitting)
		pass("crew_joined", list("members" = R.members.len))
		if (operatives_checks(M, S, list(captain, officer, cook, tech, medic, clerk), hall_tile, dock.storey_fitting))
			throw EXCEPTION("operatives done")
		require(!broke, broke) // BYOND loses an exception thrown after something deleted itself lower in the call
		mark("shuttle flight")
		flight_checks(dock, dock_turfs, cook, hall_tile)
		mark("traffic control")
		traffic_checks(S)
		mark("traitors")
		for (var/mob/living/human/H in list(captain, officer, cook, tech, medic, clerk))
			H.ckey = "[H.mind.key]"
		if (istype(M, /obj/map_metadata/station_crew/extended))
			extended_checks(M, S, R, dock, dock_turfs, captain, cook)
			throw EXCEPTION("extended done")
		var/datum/station_threat/drawn = M.pick_threat()
		require(istype(drawn, /datum/station_threat/traitors) && M.threat == drawn, "threat drawn for a crew of six: [drawn?.name]")
		require(M.pick_threat() == drawn, "a second threat was drawn in one shift")
		var/list/traitors = antagonist_roles()
		require(traitors.len == 1, "traitors picked: [traitors.len]")
		var/datum/antagonist/traitor/T = traitors[1]
		require(!(T.owner in list(captain.mind, officer.mind)), "picked the Captain or security")
		require(istype(T.objectives[T.objectives.len], /datum/objective/escape), "traitor not told to escape")
		pass("traitor_picked", list("traitor" = T.owner.name))
		mark("wizard")
		wizard_checks(M, dock, list(captain, officer, cook, tech, medic, clerk))
		mark("shuttle")
		require(!S.call_shuttle(captain.real_name), "shuttle refused the call")
		deltimer(S.timer_id)
		deltimer(S.ferry_timer)
		require(!S.ferry_departs() && S.ferry == "held", "the station shuttle was not held for the escape run: [S.ferry]")
		wait_for(src, "shuttle_out", 600, "the station shuttle never reached her holding point before the escape run")
		require(!S.ferry_timer, "a held station shuttle started her return trip")
		require(S.shuttle_arrives(), "shuttle did not dock")
		wait_for(src, "shuttle_home", 600, "the escape shuttle never flew in")
		require(S.shuttle == "docked", "the escape shuttle flew in but did not dock: [S.shuttle]")
		var/turf/inside = null
		for (var/turf/D in dock_turfs)
			if (loft_walkable(D, null, dock.storey_fitting))
				inside = D
				break
		require(inside, "no floor in the dock")
		cook.forceMove(inside)
		cook.loft_wake_on(dock.storey_fitting)
		require(S.shuttle_departs(), "shuttle did not leave")
		require((cook.mind in S.escaped) && !(captain.mind in S.escaped), "escapees wrong: [S.escaped.len]; the cook at [cook.x],[cook.y] storey [storey_of(cook)], stat [cook.stat], hurt [cook.getBruteLoss()]/[cook.getBurnLoss()]/[cook.getOxyLoss()]/[cook.getToxLoss()]")
		require(M.update_win_condition() && ticker.finished, "round did not end")
		require(findtext(S.report, "Escaped: 1"), "report wrong")
		pass("shuttle_round_end")
	catch (var/exception/e)
		if (!(e.name in list("extended done", "operatives done")))
			failure = "[e.name] ([e.file]:[e.line])"
			failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: station crew probe: [failure]" : "PASS: station crew probe")
	sleep(5)
	del(world)

/// Hook: a run that ends with a raid instead of the shuttle (operatives_probe.dm). Returns TRUE when it ran.
/datum/station_crew_probe/proc/operatives_checks(obj/map_metadata/station_crew/M, datum/station_shift/S, list/mob/living/human/crew, turf/hall_tile, storey)
	return FALSE

/// The station grid: every powered machine has a panel, the arrays light the trunk on all storeys, and the reactor's steam turns the turbines.
/datum/station_crew_probe/proc/power_checks()
	var/list/dark = list()
	var/machines = 0
	for (var/obj/O in world) // the probe may walk the world
		// The dish on its mast out in space is out of the panels' reach.
		if (O.powerneeded <= 0 || !isturf(O.loc) || (istype(O, /obj/structure/data_dish) && !compartment_of(O)))
			continue
		machines++
		if (!O.powersource)
			dark += "[O.type] at [O.x],[O.y] storey [storey_of(O)]"
	require(!dark.len, "[dark.len] machines with no cable or panel: [jointext(dark.Copy(1, min(dark.len, 12) + 1), "; ")]")
	require(machines >= 200, "powered machines: [machines]")
	// Before the reactor runs, the arrays feed the bus through their inverter and the substation feeds the trunk.
	sleep(50)
	var/list/panels = list()
	for (var/obj/structure/power_point/outlet/panel/P in power_points)
		require(P.in_service(), "the panel at [P.x],[P.y] storey [storey_of(P)] is not on its cable")
		require(P.powersource.powerflow > 0, "no power at the panel at [P.x],[P.y] storey [storey_of(P)]")
		panels["[storey_of(P)]"]++
	for (var/s in 0 to 4)
		require(panels["[s]"], "no panel on storey [s]")
	// The battery bank starts switched on, and carries the station by itself while the arrays are in shadow.
	var/bank = 0
	for (var/obj/structure/battery/B in world)
		if (B.mode == "discharge")
			bank++
	require(bank == 10, "batteries switched on in Power Storage: [bank]")
	for (var/obj/structure/civ_generator/solar/G in civ_generators)
		G.stop_generation()
	sleep(50)
	var/obj/structure/power_point/outlet/panel/trunk = null
	for (var/obj/structure/power_point/outlet/panel/P in power_points)
		trunk = P
	var/on_battery = trunk.powersource.powerflow
	require(on_battery > 0 && trunk.powersource.grid_current == POWER_AC, "the trunk is dead on the batteries alone")
	for (var/obj/structure/civ_generator/solar/G in civ_generators)
		G.enabled = TRUE
	sleep(20)
	var/list/running = list()
	for (var/obj/structure/life_support/U in world)
		if (U.has_power())
			running["[storey_of(U)]"]++
	require(running["0"] && running["1"] && running["3"], "life support without power: [json_encode(running)]")
	var/obj/structure/reactor_core/molten_salt/core = null
	for (var/obj/structure/reactor_core/molten_salt/R in world)
		core = R
	require(core && core.msr_grid_power(), "the reactor's pumps have no power")
	var/list/turbines = list()
	var/before = 0
	for (var/obj/structure/civ_generator/steam_turbine/T in civ_generators)
		require(T.connected() && T.conversion() == 1, "the turbine at [T.x],[T.y] has no cable or no condenser")
		turbines += T
		before += T.output_power
	require(turbines.len == 3 && !before, "turbines: [turbines.len], giving [before] kW with the reactor cold")
	// Two minutes of running, settled at once.
	core.salt_in_core = TRUE
	core.rods = 0
	var/obj/structure/steam_boiler/steam_generator/boiler = null
	for (var/i in 1 to 120)
		core.settle(1)
		for (var/obj/structure/steam_boiler/steam_generator/B in range(1, core))
			boiler = B
			B.settle(1)
	require(core.power > 200 && boiler && boiler.steam > 0, "the reactor makes [core.power] kW and [boiler ? boiler.steam : "no"] steam")
	sleep(30)
	var/output = 0
	for (var/obj/structure/civ_generator/steam_turbine/T in turbines)
		require(T.output_power > 0, "the turbine at [T.x],[T.y] gives nothing: steam [steam_available_for(T)]")
		output += T.output_power
	var/obj/structure/cable/C = trunk.powersource
	var/clock = world.timeofday
	for (var/i in 1 to 50)
		C.rebuild_supply()
	pass("power", list("machines" = machines, "on_battery_kw" = on_battery, "panels" = panels, "running_life_support" = running, "turbine_kw" = output, "trunk_kw" = C.powerflow, "trunk_demand" = C.currentflow, "bus_loss" = core.powersource.grid_wire_loss, "rebuild_ms" = (world.timeofday - clock) * 2))
	console_checks(core)
	core.rods = 100
	core.salt_in_core = FALSE

/// The fitted workstations and consoles: every one has power, the crew programs are on the computers, and each console reads its system.
/datum/station_crew_probe/proc/console_checks(obj/structure/reactor_core/molten_salt/core)
	var/computers = 0
	for (var/obj/structure/modular_computer/desktop/workstation/W in world)
		computers++
		require(W.operational(), "the workstation at [W.x],[W.y] storey [storey_of(W)] does not run: [W.fault()]")
		require(W.modules().len == 2, "the workstation at [W.x],[W.y] storey [storey_of(W)] has [W.modules().len] parts")
		var/list/programs = W.installed_programs()
		require(("manifest" in programs) && ("messenger" in programs), "a workstation has no crew programs: [json_encode(programs)]")
	require(computers >= 50, "workstations: [computers]")
	var/list/kinds = list()
	var/list/board = null
	var/board_ms = 0
	for (var/obj/structure/station_console/C in world)
		kinds["[C.type]"]++
		require(C.draw_cable_power(), "the console at [C.x],[C.y] storey [storey_of(C)] has no power")
		var/list/lines = null
		if (istype(C, /obj/structure/station_console/rooms))
			if (!board)
				var/clock = world.timeofday
				board = C.console_lines(null)
				board_ms = (world.timeofday - clock) * 100
				require(board_ms < 100, "reading the room board takes [board_ms] ms")
			continue
		// Without power its screen goes dark when someone tries it, and lights again after.
		var/need = C.powerneeded
		C.powerneeded = 1e9
		require(!C.has_power() && !C.overlays.len, "the console at [C.x],[C.y] has a lit screen and no power")
		C.powerneeded = need
		require(C.has_power() && C.overlays.len == 1, "the console at [C.x],[C.y] stays dark with its power back")
		lines = C.console_lines(null)
		require(length(lines) >= 2, "the console at [C.x],[C.y] shows [json_encode(lines)]")
		if (istype(C, /obj/structure/station_console/reactor))
			var/obj/structure/station_console/reactor/R = C
			require(R.reactor() == core && findtext(lines[1], "running"), "a reactor console reads [json_encode(lines)]")
	require(length(board) == 1, "rooms short of air at the start of the shift: [json_encode(board)]")
	board_checks()
	require(kinds.len == 3, "consoles: [json_encode(kinds)], room board [json_encode(board)]")
	// A table joins only tables on its own deck.
	for (var/obj/structure/table/T in world)
		if (T.fixedsprite || T.flipped || !isturf(T.loc) || T.icon_state == initial(T.icon_state))
			continue
		var/beside = FALSE
		for (var/direction in alldirs)
			if (T.table_beside(direction))
				beside = TRUE
		require(beside, "the table at [T.x],[T.y] storey [storey_of(T)] is drawn joined to nothing")
	pass("consoles", list("workstations" = computers, "consoles" = kinds, "room_board" = board, "room_board_ms" = board_ms))
	air_checks()

/// The room board names a faulty room whatever its size or shape, calls a part with no marker after its neighbour, and leaves out gaps in the hull.
/datum/station_crew_probe/proc/board_checks()
	var/obj/structure/station_console/rooms/board = null
	for (var/obj/structure/station_console/rooms/C in world)
		board = C
	var/list/lost = list()
	var/datum/compartment/hall = null
	var/datum/compartment/small = null
	var/list/names = board.room_names()
	for (var/obj/structure/room_description/D in room_description_markers)
		if (length(D.room_name) && !compartment_get(D.loc, D.room_storey))
			lost += "[D.room_name] at [D.x],[D.y] storey [D.room_storey]"
	require(!lost.len, "room names that stand in no room: [json_encode(lost)]")
	for (var/datum/compartment/R in names)
		if (R.turfs.len > 400)
			hall = R
		else if (!small && R.turfs.len > 20)
			small = R
	require(hall && small, "no named hall and room among [names.len] named rooms")
	for (var/datum/compartment/R in list(hall, small))
		var/oxygen = R.air.oxygen
		var/inert = R.air.inert
		R.air.oxygen = 0
		R.air.inert = 0
		var/list/lines = board.console_lines(null)
		require(lines.len == 2 && findtext(lines[2], names[R][1]) == 1, "the board shows [json_encode(lines)] for [names[R][1]] without air")
		// Its marker cut off from it.
		var/list/moved = list()
		for (var/obj/structure/room_description/D in room_description_markers)
			if (compartment_get(D.loc, D.room_storey) == R)
				moved[D] = D.room_name
				D.room_name = ""
		lines = board.console_lines(null)
		require(lines.len == 2 && findtext(lines[2], "Near ") == 1, "the board shows [json_encode(lines)] for a part with no name")
		R.held_air = FALSE
		lines = board.console_lines(null)
		require(lines.len == 1, "the board lists a gap in the hull: [json_encode(lines)]")
		R.held_air = TRUE
		for (var/obj/structure/room_description/D in moved)
			D.room_name = moved[D]
		R.air.oxygen = oxygen
		R.air.inert = inert
	require(length(board.console_lines(null)) == 1, "the board still shows a fault: [json_encode(board.console_lines(null))]")

/// Every room was found in the lobby, sealed, and a door between a hall and a room costs little.
/datum/station_crew_probe/proc/air_checks()
	var/rooms = 0
	for (var/datum/compartment/R in compartment_rooms())
		rooms++
	require(rooms > 150, "rooms found by the start of the shift: [rooms]")
	var/obj/structure/simple_door/door = null
	for (var/obj/structure/simple_door/D in world)
		if (!D.density || D.storey_fitting != 2)
			continue
		var/halls = 0
		var/others = 0
		for (var/d in cardinal)
			var/datum/compartment/R = compartment_get(get_step(D, d), 2)
			if (R)
				if (R.turfs.len > 400)
					halls++
				else
					others++
		if (halls && others)
			door = D
			break
	require(door, "no shut door between a hall and a room on Deck 2")
	var/turf/T = get_turf(door)
	var/oxygen = 0
	for (var/datum/compartment/R in compartment_rooms())
		oxygen += R.air().oxygen
	var/clock = world.timeofday
	for (var/i in 1 to 100)
		door.density = !door.density
		power_point_barrier_changed(T, door.storey_fitting)
		compartment_flush()
	var/toggle_ms = world.timeofday - clock
	var/oxygen_after = 0
	for (var/datum/compartment/R in compartment_rooms())
		oxygen_after += R.air().oxygen
	require(door.density && toggle_ms < 100, "opening or shutting a door takes [toggle_ms] ms")
	require(abs(oxygen_after - oxygen) < oxygen * 0.001, "a door opened and shut 50 times changed the station's oxygen from [oxygen] to [oxygen_after]")
	// Finding the whole station again, as the map does in the lobby.
	for (var/datum/compartment/R in compartment_rooms().Copy())
		R.dissolve()
	clock = world.timeofday
	compartments_find_all()
	var/find_ms = (world.timeofday - clock) * 100
	require(length(compartment_rooms()) == rooms, "the station has [rooms] rooms, found again it has [length(compartment_rooms())]")
	var/list/alarms = alarm_checks()
	pass("air", list("rooms" = rooms, "door_ms" = toggle_ms, "find_all_ms" = find_ms, "alarms" = alarms[1], "alarm_ms" = alarms[2]))

/// How many tasks on Engineering's board carry key.
/datum/station_crew_probe/proc/alarm_tasks(key)
	. = 0
	for (var/list/task in crew_roster().department("engineering").tasks)
		if (task["alarm"] == key)
			.++

/// Every air alarm hangs in a named room and is quiet; one whose room loses its air goes off alone with the others there, and goes quiet with its air back. Returns list(how many hang here, milliseconds 100 rounds of that take).
/datum/station_crew_probe/proc/alarm_checks()
	var/obj/structure/air_alarm/tried = null
	for (var/obj/structure/air_alarm/A in air_alarms())
		var/datum/compartment/R = A.watched_room()
		require(R && length(A.place_name()), "the air alarm at [A.x],[A.y] storey [A.storey_fitting] watches no room")
		require(!A.alert && R.alarm_ready, "the air alarm at [A.x],[A.y] storey [A.storey_fitting] is [A.alert ? "on" : "off"] at the start of the shift")
		if (A.storey_fitting == 2 && R.turfs.len < 60)
			tried = A
	require(length(air_alarms()) > 200 && tried, "air alarms: [length(air_alarms())]")
	var/datum/compartment/R = tried.watched_room()
	var/turf/T = tried.watched_turf()
	var/list/there = R.room_alarms()
	var/oxygen = R.air.oxygen
	var/key = "air:[tried.place_name()]"
	R.air.oxygen = 0
	T.compartment_breath(tried.storey_fitting)
	require(alarm_tasks(key) == 1, "the alarm in [tried.place_name()] put [alarm_tasks(key)] tasks on Engineering's board")
	R.air.oxygen = oxygen
	R.air()
	require(!alarm_tasks(key), "the task of the alarm in [tried.place_name()] stays with its air back")
	var/clock = world.timeofday
	for (var/i in 1 to 100)
		R.air.oxygen = 0
		T.compartment_breath(tried.storey_fitting)
		var/on = 0
		for (var/obj/structure/air_alarm/A in air_alarms())
			on += A.alert
		require(tried.alert && on == there.len, "[on] alarms went off for the [there.len] in [tried.place_name()]")
		R.air.oxygen = oxygen
		R.air()
		require(!tried.alert && !R.alarmed, "the alarm in [tried.place_name()] stays on with its air back")
	return list(length(air_alarms()), world.timeofday - clock)

/// TRUE when this map's rooms hold air (compartments.dm).
/datum/station_crew_probe/proc/room_compartments_on()
	return map && map.room_compartments()

/// The Extended station: no traitors, hiring, and the station shuttle that never ends the round.
/datum/station_crew_probe/proc/extended_checks(obj/map_metadata/station_crew/M, datum/station_shift/S, datum/crew_roster/R, obj/structure/escape_dock/dock, list/dock_turfs, mob/living/human/captain, mob/living/human/cook)
	var/datum/station_threat/drawn = M.pick_threat()
	require(!drawn && !antagonist_roles().len && R.hire_only, "extended: threat [drawn?.name], antagonists [antagonist_roles().len], hire_only [R.hire_only]")
	require(!M.station_wizard_allowed() && !(new /datum/station_threat/wizard).can_run(20), "a wizard can come aboard the Extended station")
	pass("no_traitors")
	mark("station shuttle")
	require(S.extended && S.shuttle == "idle" && S.ferry == "docked", "extended shift shuttles [S.shuttle], [S.ferry]")
	require(S.call_shuttle(captain.real_name), "an extended shift took a call")
	var/turf/inside = null
	for (var/turf/D in dock_turfs)
		if (loft_walkable(D, null, dock.storey_fitting))
			inside = D
			break
	require(inside, "no floor in the shuttle")
	cook.forceMove(inside)
	cook.loft_wake_on(dock.storey_fitting)
	// The cook has been aboard the station a while and boards to leave.
	var/cook_mind = cook.mind
	var/datum/job/cook_job = cook.original_job
	require(cook_job, "the cook has no job")
	var/cook_slots = cook_job.current_positions
	R.member(cook_mind).joined_at = S.docked_at - 10
	deltimer(S.ferry_timer)
	require(S.ferry_departs() == 1, "the station shuttle did not take the cook")
	require(!S.ferry_timer, "her time away started before she was out at her holding point")
	require(!QDELETED(cook), "the cook left before the shuttle was out of sight")
	wait_for(src, "shuttle_out", 600, "the station shuttle never reached her holding point")
	require(QDELETED(cook) && !R.member(cook_mind) && !QDELETED(captain), "the leaver did not leave")
	require(cook_job.current_positions == cook_slots - 1, "the cook's job slot was not freed once: [cook_slots] -> [cook_job.current_positions]")
	require(S.ferry == "away" && S.ferry_timer && !M.update_win_condition() && !ticker.finished, "the round ended or her time away did not start: [S.ferry], [S.ferry_timer]")
	pass("scheduled_shuttle", list("departed" = S.departed))

/// The station shuttle flies out to her holding point with a rider and the join points aboard, and back to dock.
/datum/station_crew_probe/proc/flight_checks(obj/structure/escape_dock/dock, list/dock_turfs, mob/living/human/rider, turf/hall_tile)
	var/datum/station_shuttle/F = station_shuttle()
	require(F && F.at_dock(), "no station shuttle at the dock ([F ? F.body.px : "none"])")
	var/turf/seat = null
	for (var/turf/D in dock_turfs)
		if (loft_walkable(D, null, dock.storey_fitting))
			seat = D
			break
	require(seat, "no floor in the shuttle")
	rider.forceMove(seat)
	rider.loft_wake_on(dock.storey_fitting)
	var/start_x = rider.x
	// A hatch that starts opening just before she leaves: she waits for it to finish and shut again.
	escape_hatches_open(FALSE)
	sleep(30)
	var/obj/structure/simple_door/opening = null
	for (var/obj/structure/simple_door/D in world_escape_doors())
		opening = D
		break
	require(opening, "no shuttle hatch")
	// Other decks' things under or over her box (their airlocks' docking ports) stay with the station.
	var/list/stay = list()
	for (var/list/off in F.body.offsets)
		var/turf/B = F.body.offset_turf(off)
		for (var/obj/structure/O in B)
			if (storey_of(O) != F.deck_storey())
				stay[O] = B
	require(stay.len, "nothing of another deck in her box to check")
	F.fly_out(null)
	sleep(15)
	opening.Open()
	// Her old fixed 20-tick wait ended before the hatch had opened; it is open now.
	sleep(12)
	require(F.body.px == F.marker.dock_x || opening.density, "she left with hatch [opening.x],[opening.y] still open (at [F.body.px], dock [F.marker.dock_x], sealed [escape_hatches_sealed()], switching [opening.isSwitchingStates], wants [opening.escape_dock_wants_open])")
	wait_for(src, "shuttle_out", 600, "the shuttle never reached her holding point (at [F.body.px], [F.body.last_refusal])")
	for (var/obj/structure/simple_door/D in world_escape_doors())
		require(D.density, "hatch [D.x],[D.y] did not shut (state [D.state], switching [D.isSwitchingStates])")
	require(rider.x == start_x + F.lane && storey_of(rider) == dock.storey_fitting && rider.stat != DEAD, "the rider did not ride out with her: [rider.x],[rider.y] storey [storey_of(rider)]")
	require(get_turf(rider) in dock.dock_turfs(), "the cabin box did not move with her")
	for (var/obj/structure/O in stay)
		require(O.loc == stay[O], "[O] of storey [storey_of(O)] flew off with her")
	for (var/turf/J in latejoin_turfs["JoinLateStation"])
		require(F.body.contains(J) && latejoin_storey_at("JoinLateStation", J) == dock.storey_fitting, "join point [J.x],[J.y] was left behind")
	var/datum/compartment/C = compartment_of(rider)
	var/list/door_state = list()
	for (var/obj/structure/simple_door/D in world_escape_doors())
		door_state += "[D.x],[D.y]:[D.density]:[D.storey_fitting]"
	require(C && !C.breaches, "her cabin is not a sealed room out there ([C ? "[C.breaches] breaches, [C.turfs.len] tiles" : "no room"]; doors [jointext(door_state, " ")])")
	// Her sealed cabin keeps its own air on the way home: thin it to a pressure no fresh room has.
	C.settle()
	C.air.oxygen *= 0.7
	C.air.inert *= 0.7
	var/cabin_kpa = C.air.pressure_kpa()
	// Nobody on her deck holds her up: someone in her way is shoved ahead of her, or crushed against something solid.
	var/west_x = F.body.px
	for (var/turf/T in F.body.cells())
		west_x = min(west_x, T.x)
	var/obj/structure/loft/deck_floor = null
	for (var/obj/structure/loft/L in get_turf(rider))
		if (L.storey == F.deck_storey())
			deck_floor = L
	require(deck_floor, "no floor of her deck under the rider")
	var/turf/in_path = locate(west_x - 1, rider.y, rider.z)
	var/turf/past_path = locate(west_x - 2, rider.y, rider.z)
	var/mob/living/human/station_crew_probe_actor/shoved = new(in_path)
	shoved.loft_floor = deck_floor
	F.clear_way(-1)
	require(shoved.loc == past_path && shoved.stat != DEAD, "someone in her way was not shoved ahead of her (at [shoved.x],[shoved.y], stat [shoved.stat])")
	var/obj/structure/station_prop/wall_behind = new(past_path)
	wall_behind.storey_fitting = F.deck_storey()
	var/mob/living/human/station_crew_probe_actor/pinned = new(in_path)
	pinned.loft_floor = deck_floor
	F.clear_way(-1)
	require(QDELETED(pinned) || pinned.stat == DEAD, "someone pinned between her and something solid was not crushed")
	shoved.loft_floor = null
	qdel(shoved)
	if (!QDELETED(pinned))
		pinned.loft_floor = null
		qdel(pinned)
	qdel(wall_behind)
	// Something built in her lane on her deck: she warns, waits, then swings wide around it.
	var/turf/lane_tile = locate(F.marker.dock_x + F.lane - 3, rider.y, rider.z)
	var/obj/structure/station_prop/in_the_way = new(lane_tile)
	in_the_way.storey_fitting = F.deck_storey()
	var/flown_at = world.time
	F.fly_home(null)
	wait_for(src, "shuttle_home", 600, "the shuttle never came back to dock (at [F.body.px], [F.body.last_refusal])")
	require(world.time - flown_at >= 150 && in_the_way.loc == lane_tile, "she did not wait for the thing in her lane before swinging around it ([world.time - flown_at] ticks)")
	qdel(in_the_way)
	var/datum/compartment/home = compartment_of(rider)
	var/home_kpa = home ? home.air().pressure_kpa() : 0
	require(home && abs(home_kpa - cabin_kpa) < cabin_kpa * 0.02, "her cabin's air did not go with her: [cabin_kpa] kPa out there, [home_kpa] kPa at the dock")
	require(rider.x == start_x && storey_of(rider) == dock.storey_fitting, "the rider did not ride back")
	// The docking collar: open hatches join her cabin and the dock room into one room; shut, each holds its own air.
	var/obj/structure/simple_door/station_side = null
	for (var/obj/structure/simple_door/D in world_escape_doors())
		if (!station_side || D.x < station_side.x)
			station_side = D
	var/turf/dock_room_tile = locate(station_side.x - 1, station_side.y, station_side.z)
	var/deck = F.deck_storey()
	escape_hatches_open(TRUE)
	sleep(25)
	var/datum/compartment/joined = compartment_of(rider)
	require(joined && joined == compartment_at(dock_room_tile, deck) && !joined.breaches, "her cabin and the dock room did not join through the open hatches")
	escape_hatches_open(FALSE)
	sleep(25)
	var/datum/compartment/cabin_room = compartment_of(rider)
	var/datum/compartment/dock_room = compartment_at(dock_room_tile, deck)
	require(cabin_room && dock_room && cabin_room != dock_room && !cabin_room.breaches && !dock_room.breaches, "the shut hatches did not seal her cabin and the dock room apart")
	rider.revive() // the thinned air out there half suffocated them
	rider.forceMove(hall_tile)
	rider.loft_wake_on(dock.storey_fitting)
	pass("shuttle_flight", list("lane" = F.lane))

/// Traffic control: holds, clears and waves off the station shuttle; she comes in slowly by eye with the approach beacon dark.
/datum/station_crew_probe/proc/traffic_checks(datum/station_shift/S)
	var/datum/station_shuttle/F = station_shuttle()
	var/datum/station_traffic/T = station_traffic()
	require(S.ferry == "docked" && F.at_dock(), "the station shuttle was not docked before the traffic checks ([S.ferry])")
	var/obj/structure/approach_beacon/beacon = null
	for (var/obj/structure/approach_beacon/B in station_approach_beacons())
		beacon = B
	require(beacon && station_approach_lit(F), "no lit approach beacon at her dock")
	var/list/consoles = list()
	for (var/obj/structure/traffic_console/C in world) // the probe may walk the world
		consoles += C
	require(consoles.len, "no traffic control console on the station")
	// The console's picture: her dock end of the station on her deck, open space beyond, her blip and the beacon.
	var/obj/structure/traffic_console/console = consoles[1]
	var/list/view = console.picture_view(F)
	var/terrain = console.picture_terrain(F, view)
	require(length(terrain) == view["nx"] * view["ny"] && findtext(terrain, "w") && findtext(terrain, "f") && findtext(terrain, "."), "the traffic picture does not show station walls, floor and open space")
	var/list/picture = console.picture_data(null)
	var/list/blip = picture["s"]
	var/list/tag = picture["t"]
	require(blip && blip[1] == F.marker.dock_x && tag[1] == "DOCKED" && length(picture["b"]) == 1 && picture["a"] && !picture["o"], "the traffic picture of a docked shuttle is wrong ([json_encode(picture)])")
	require(findtext(console.picture_page(view, terrain, picture), "<canvas") && console.picture_order(null, "hold"), "the traffic picture page did not build, or took an order from nobody")
	require(T.hold("Probe controller"), "traffic control held a docked shuttle")
	// Held outside: she waits at her holding point when she is due.
	deltimer(S.ferry_timer)
	S.ferry_departs()
	wait_for(src, "shuttle_out", 600, "the station shuttle never left for the traffic checks (at [F.body.px])")
	require(!T.hold("Probe controller") && station_traffic_holds(), "traffic control did not hold her outside")
	deltimer(S.ferry_timer)
	S.ferry_timer = null
	require(!S.ferry_docks(), "a held shuttle started in")
	sleep(10)
	require(F.at_holding() && S.ferry == "away", "a held shuttle left her holding point ([F.body.px], [S.ferry])")
	// Cleared in with the beacon dark: she comes in by eye, three times slower.
	beacon.on = FALSE
	require(!station_approach_lit(F), "a switched-off beacon still guides her")
	var/cleared_at = world.time
	require(!T.clear("Probe controller") && !station_traffic_holds() && S.ferry == "coming" && F.by_eye(), "clearing her did not bring her in by eye ([S.ferry], pace [F.pace])")
	wait_for(src, "shuttle_home", 900, "the station shuttle never came in by eye (at [F.body.px], [F.body.last_refusal])")
	require(world.time - cleared_at >= F.lane * 12 && S.ferry == "docked", "she came in by eye in [world.time - cleared_at] ticks, ferry [S.ferry]")
	beacon.on = TRUE
	// Waved off on her approach: she turns back to her holding point and waits there until cleared.
	deltimer(S.ferry_timer)
	S.ferry_departs()
	wait_for(src, "shuttle_out", 600, "the station shuttle never left for the wave-off check")
	deltimer(S.ferry_timer)
	S.ferry_timer = null
	require(S.ferry_docks() && S.ferry == "coming" && !F.by_eye(), "she did not start in on the beacon ([S.ferry])")
	sleep(15)
	require(!F.at_holding() && !T.hold("Probe controller"), "she was not on her approach to wave off")
	wait_for(src, "shuttle_out", 600, "a waved-off shuttle never turned back (at [F.body.px])")
	require(S.ferry == "away" && !S.ferry_timer && station_traffic_holds(), "a waved-off shuttle is [S.ferry], timer [S.ferry_timer]")
	T.release("probe")
	wait_for(src, "shuttle_home", 600, "a released shuttle never came in")
	require(S.ferry == "docked" && T.log.len >= 3, "after the hold ended she is [S.ferry], log [T.log.len] lines")
	pass("traffic_control", list("log" = T.log))

/datum/station_crew_probe/proc/shuttle_out()
	var/datum/station_shuttle/F = station_shuttle()
	return F && F.at_holding()

/datum/station_crew_probe/proc/shuttle_home()
	var/datum/station_shuttle/F = station_shuttle()
	return F && F.at_dock()

/// Runs proc_name of target with the arguments given and notes how long it took, in ms, under what in costs.
/datum/station_crew_probe/proc/timed(list/costs, what, datum/target, proc_name, list/arguments = null)
	var/before = world.tick_usage
	. = call(target, proc_name)(arglist(arguments || list()))
	costs[what] = max(costs[what] || 0, round((world.tick_usage - before) * world.tick_lag, 0.01)) // tick_lag is in ds: 1% of a tick of 1 ds is 1 ms

/// Someone standing beside or near a wizard for a spell to work on.
/datum/station_crew_probe/proc/bystander(turf/T, storey)
	var/mob/living/human/station_crew_probe_actor/B = new(T)
	require(station_put(B, T, storey), "no bystander at [T.x],[T.y] storey [storey]")
	return B

/// A landing in place with none of the crew near enough to be hurt.
/datum/station_crew_probe/proc/quiet_landing(place, mob/living/mover)
	for (var/i in 1 to 40)
		var/list/landing = station_wizard_landing(place, mover)
		if (!landing)
			return null
		. = landing
		for (var/mob/living/L in trange(10, landing[1]))
			if (L != mover && L.mind && storey_of(L) == landing[2])
				. = null
		if (.)
			return

/// The Wizard on the real station: every room the travel spells name, the den, each spell cast and timed, and nothing left behind.
/datum/station_crew_probe/proc/wizard_checks(obj/map_metadata/station_crew/M, obj/structure/escape_dock/dock, list/crew)
	var/list/names = list()
	for (var/obj/structure/room_description/D in room_description_markers)
		names |= D.room_name
	var/list/places = station_wizard_places()
	var/list/landings = list()
	for (var/place in places)
		for (var/room in places[place])
			require(room in names, "the wizard's [place] names no such room: [room]")
		for (var/i in 1 to 10)
			var/list/landing = station_wizard_landing(place)
			require(landing && station_cell_safe(landing[1], landing[2]), "no safe landing in [place]")
			landings["[place]"] = landing[2]
	var/pieces = length(loft_pieces)
	var/list/around = list() // what it costs in ms to bring a wizard in, and any spoken line
	var/list/costs = list() // and each spell, without its words
	var/mob/living/human/station_crew_probe_actor/volunteer = new(dock.loc)
	volunteer.mind = new /datum/mind("probewizard")
	volunteer.mind.current = volunteer
	var/datum/station_threat/wizard/threat = new
	require(threat.can_run(7) && !threat.can_run(6), "the wizard's crew size")
	require(timed(around, "arrival and den", threat, "arrive", list(volunteer)), "the wizard did not arrive")
	var/datum/antagonist/wizard/W = null
	for (var/datum/antagonist/wizard/A in antagonist_roles())
		W = A
	var/mob/living/human/H = W.owner.current
	var/datum/station_wizard_den/den = W.den
	require(den && den.holds(H), "the wizard is not in the den")
	require(length(loft_pieces) == pieces + 99, "den pieces: [length(loft_pieces) - pieces]")
	for (var/turf/T in den.tiles)
		require(istype(T, /turf/floor/space) && abs(T.y - dock.y) > 12, "the den stands near the shuttle's lane at [T.x],[T.y]")
	require(!length(station_hull_spots(dock.z, STATION_WIZARD_DEN_STOREY)), "debris could hit the den")
	require(M.station_storm_shelter(storey_of(H)), "a radiation storm reaches the den")
	W.points = 100
	for (var/id in wizard_spell_catalogue())
		W.learn(id)
	require(W.spells.len == 12, "spells learnt: [W.spells.len]")
	var/list/landing = station_wizard_landing("Medical", H)
	require(wizard_travel(H, landing[1], landing[2]), "the wizard did not leave the den")
	timed(around, "den closing", den, "poll")
	require(QDELETED(den) && !W.den && length(loft_pieces) == pieces, "the den was not taken down")
	timed(around, "any spoken line", H, "say", list("Good evening."))
	// Each spell five times, in halls of different decks, with two people near. Everything wrong is listed at once.
	var/list/problems = list()
	for (var/id in W.spells)
		var/datum/wizard_spell/S = W.spells[id]
		for (var/place in list("Medical", "Engineering", "Science", "Crew deck", "Maintenance"))
			landing = quiet_landing(place, H)
			if (!(landing && station_put(H, landing[1], landing[2])))
				problems += "no way to [place]"
			H.revive()
			H.sleeping = 0 // nobody plays this body
			H.lying = FALSE
			if (!wizard_robed(H)) // burnt away
				wizard_equip(H)
			S.ready_at = 0
			// The words cost what any spoken line costs; timed apart, above.
			var/words = S.words
			S.words = null
			var/storey = storey_of(H)
			var/turf/here = H.loc
			var/list/near = list()
			for (var/turf/T in station_cells_reached(here, storey, 3))
				if (T != here && near.len < 2 && station_cell_free(T, storey))
					near += bystander(T, storey)
			if (istype(S, /datum/wizard_spell/aimed))
				var/datum/wizard_spell/aimed/F = S
				for (var/obj/item/I in list(H.l_hand, H.r_hand))
					H.drop_from_inventory(I)
				if (!(F.cast(H)))
					problems += "[S.name] did not light in [place]: [S.refusal(H)]"
				if (!(timed(costs, S.name, F, "throw_at_target", list(H, near.len ? get_turf(near[1]) : get_step(H, H.dir)))))
					problems += "[S.name] did not fly in [place]"
			else if (istype(S, /datum/wizard_spell/teleport))
				var/datum/wizard_spell/teleport/way = S
				if (!(timed(costs, "[S.name] (finding a room)", way, "find_way", list(H, "Security"))))
					problems += "no way to Security"
				timed(costs, S.name, way, "effect", list(H))
			else if (istype(S, /datum/wizard_spell/recall))
				var/obj/item/weapon/wizard_spellbook/B = new(H.loc)
				H.put_in_active_hand(B)
				S.cast(H)
				H.drop_from_inventory(B)
				B.forceMove(dock.loc)
				if (!(timed(costs, S.name, S, "cast", list(H)) && B.loc == H))
					problems += "[S.name] did not bring it back in [place]"
				qdel(B)
			else
				timed(costs, S.name, S, "cast", list(H))
				if (!(S.ready_at || istype(S, /datum/wizard_spell/forcewall) || istype(S, /datum/wizard_spell/magic_missile)))
					problems += "[S.name] was not cast in [place]: [S.refusal(H)]"
			S.words = words
			if (istype(H.loc, /obj/structure/wizard_jaunt))
				var/obj/structure/wizard_jaunt/J = H.loc
				for (var/d in list(EAST, NORTH, EAST, SOUTH, EAST))
					J.next_step = 0
					J.relaymove(H, d)
				timed(costs, "[S.name] (coming back)", J, "give_back")
			if (!(isturf(H.loc) && station_cell_safe(H.loc, storey_of(H), H)))
				problems += "[S.name] in [place] left the wizard at [H.loc?.x],[H.loc?.y] storey [storey_of(H)] without air"
			sleep(12)
			for (var/mob/living/human/B in near)
				if (!(isturf(B.loc) && !compartment_cell_vacuum(B.loc, storey_of(B)) && storey_of(B) == storey))
					problems += "[S.name] in [place] put someone out of the station"
				qdel(B)
	for (var/mob/living/human/C in crew)
		if (C.stat)
			problems += "[C.mind?.key], far from every spell, ended with stat [C.stat], hurt [C.getBruteLoss()]/[C.getBurnLoss()]/[C.getOxyLoss()]"
	require(!problems.len, jointext(problems, "; "))
	// Everything Disable Technology put out comes back.
	require(length(station_tech_dark), "Disable Technology darkened nothing aboard")
	for (var/key in station_tech_dark)
		station_tech_dark[key] = world.time - 1
	station_tech_restore(list())
	require(isnull(station_tech_dark), "machines stay dark after Disable Technology")
	// The station's rooms kept their air through all of it.
	for (var/place in places)
		require(station_wizard_landing(place), "[place] lost its air to the wizard's spells")
	W.on_removal()
	qdel(H)
	var/slowest = null
	for (var/what in costs)
		if (!slowest || costs[what] > costs[slowest])
			slowest = what
	require(costs[slowest] < 100, "[slowest] takes [costs[slowest]] ms")
	pass("wizard", list("spell_ms" = costs, "slowest" = slowest, "around_ms" = around, "landings" = landings))
