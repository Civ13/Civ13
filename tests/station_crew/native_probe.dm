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
	var/mob/living/human/station_crew_probe_actor/H = new(pick(spawns))
	H.ckey = null
	H.mind = new /datum/mind(key)
	H.mind.current = H
	H.mind.key = key
	var/datum/job/J = job_master.GetJob(title)
	require(J, "job [title] missing")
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
		var/obj/effect/escape_dock/dock = docks[1]
		var/list/dock_turfs = dock.dock_turfs()
		require(dock_turfs.len == 110, "dock tiles: [dock_turfs.len]")
		var/list/doors = world_escape_doors()
		require(doors.len >= 2, "escape dock doors: [doors.len]")
		var/consoles = 0
		for (var/obj/structure/comms_console/C in world)
			consoles++
		require(consoles == 1, "comms consoles: [consoles]")
		require(room_compartments_on() && open_space_eva(), "station rooms and open space are off")
		pass("map_objects", list("dock_tiles" = dock_turfs.len, "doors" = doors.len))
		mark("shift")
		wait_for(src, "shift_running", 600, "the shift never started")
		var/datum/station_shift/S = station_shift()
		require(S.shuttle == "idle" && S.alert == "green", "shift did not start idle on green")
		pass("shift_started")
		mark("crew")
		var/mob/living/human/captain = join("Captain", "probecaptain")
		var/mob/living/human/officer = join("Security crew", "probeofficer")
		var/mob/living/human/cook = join("Service crew", "probecook")
		var/mob/living/human/tech = join("Engineering crew", "probetech")
		var/mob/living/human/medic = join("Medical crew", "probemedic")
		var/mob/living/human/clerk = join("Supply crew", "probeclerk")
		var/datum/crew_roster/R = crew_roster()
		require(R.members.len == 6, "roster members: [R.members.len]")
		require(access_allows(captain, list("command_head")) && access_allows(officer, list("security")), "badges not issued")
		require(captain.w_uniform && cook.shoes, "kit not issued")
		pass("crew_joined", list("members" = R.members.len))
		mark("traitors")
		for (var/mob/living/human/H in list(captain, officer, cook, tech, medic, clerk))
			H.ckey = "[H.mind.key]"
		var/list/traitors = M.pick_traitors()
		require(traitors.len == 1, "traitors picked: [traitors.len]")
		var/datum/antagonist/traitor/T = traitors[1]
		require(!(T.owner in list(captain.mind, officer.mind)), "picked the Captain or security")
		require(istype(T.objectives[T.objectives.len], /datum/objective/escape), "traitor not told to escape")
		pass("traitor_picked", list("traitor" = T.owner.name))
		mark("shuttle")
		require(!S.call_shuttle(captain.real_name), "shuttle refused the call")
		deltimer(S.timer_id)
		require(S.shuttle_arrives(), "shuttle did not dock")
		var/turf/inside = dock_turfs[1]
		cook.forceMove(inside)
		require(S.shuttle_departs(), "shuttle did not leave")
		require((cook.mind in S.escaped) && !(captain.mind in S.escaped), "escapees wrong: [S.escaped.len]")
		require(M.update_win_condition() && ticker.finished, "round did not end")
		require(findtext(S.report, "Escaped: 1"), "report wrong")
		pass("shuttle_round_end")
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: station crew probe: [failure]" : "PASS: station crew probe")
	sleep(5)
	del(world)

/// TRUE when this map's rooms hold air (compartments.dm).
/datum/station_crew_probe/proc/room_compartments_on()
	return map && map.room_compartments()
