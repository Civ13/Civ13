// Headless round on a ready-made Backrooms map. Test-only: round_probe.py appends
// it to a temporary copy of civ13.dme with the map selected. The mode's own code
// runs unchanged. A surveyor walks every step of the way: marker, panel, the door
// that opens, and the exit.
var/global/datum/liminal_round_probe/liminal_round_probe = new

/mob/living/human/liminal_round_actor/ssd_check()
	return FALSE

/datum/liminal_round_probe
	var/list/checks = list()
	var/phase = "startup"

/datum/liminal_round_probe/New()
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

/datum/liminal_round_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/liminal_round_probe/proc/pass(name, details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/liminal_round_probe/proc/wait_for(proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(src, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/liminal_round_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/liminal_round_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/liminal_round_probe/proc/round_ready()
	var/datum/liminal_round/R = liminal_round_for_map()
	return R && R.state != "PLANNED" && R.state != "VALIDATED"

/datum/liminal_round_probe/proc/round_over()
	return ticker.finished

/datum/liminal_round_probe/proc/threat_out()
	var/obj/map_metadata/liminal_facility/M = map
	return M.threat != null

/// Returns TRUE when nothing solid stands on T. Props stop a walker even without density.
/datum/liminal_round_probe/proc/open_floor(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/obj/O in T)
		if (O.density || istype(O, /obj/structure/props))
			return FALSE
	return TRUE

/// Returns the steps from start to the nearest of goals over open floor, or null when they are cut off.
/datum/liminal_round_probe/proc/route(turf/start, list/goals)
	var/list/came = list()
	came[start] = start
	var/list/queue = list(start)
	for (var/i = 1, i <= queue.len, i++)
		var/turf/T = queue[i]
		if (T in goals)
			var/list/steps = list()
			while (T != start)
				steps.Insert(1, T)
				T = came[T]
			return steps
		for (var/D in cardinal)
			var/turf/N = get_step(T, D)
			if (N && !came[N] && open_floor(N))
				came[N] = T
				queue += N
	return null

/// Walks H there with ordinary moves. Returns the steps taken.
/datum/liminal_round_probe/proc/walk_way(mob/living/human/H, list/goals, what)
	var/list/steps = route(get_turf(H), goals)
	require(steps, "no way on foot to [what]")
	for (var/turf/T in steps)
		H.Move(T, get_dir(H, T))
		require(get_turf(H) == T, "stopped at [H.x],[H.y] short of [T.x],[T.y] on the way to [what]")
		sleep(2)
	return steps.len

/// Returns the open tiles from which O can be used.
/datum/liminal_round_probe/proc/beside(obj/O)
	. = list()
	for (var/turf/T in range(1, O))
		if (open_floor(T) && T.Adjacent(O))
			. += T

/datum/liminal_round_probe/proc/surveyor(turf/T, key)
	var/mob/living/human/liminal_round_actor/H = new(T)
	H.mind = new /datum/mind(key)
	H.mind.current = H
	H.mind.key = key
	var/datum/job/J = job_master.GetJob("Facility Surveyor")
	require(istype(J, /datum/job/civilian/liminal_surveyor), "job missing")
	H.mind.assigned_job = J
	H.original_job = J
	H.original_job_title = J.title
	require(J.equip(H), "job did not equip")
	// Animals hold still while nobody is connected; a character an agent plays counts.
	var/datum/agent_character/C = new
	C.body = H
	agent_characters[H] = C
	return H

/datum/liminal_round_probe/proc/drive()
	var/failure = null
	try
		wait_for("scheduler_ready", 9000, "scheduler never became ready")
		var/obj/map_metadata/liminal_facility/M = map
		require(istype(M), "map is [map ? map.type : "null"]")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("game_playing", 3000, "round did not start")
		phase = "ready"
		wait_for("round_ready", 300, "the facility never became ready ([M.liminal.state])")
		var/datum/liminal_round/R = M.liminal
		require(R.state == "READY", "state [R.state] [R.end_reason]: [jointext(M.era_policy.refused, ", ")]")
		require(job_master.GetJob("Facility Surveyor"), "no surveyor job on this map")
		pass("ready", M.title)

		phase = "join"
		var/list/spawns = latejoin_turfs["JoinLateLiminal"]
		require(length(spawns), "no spawns")
		var/mob/living/human/first = surveyor(spawns[1], "probefirst")
		var/mob/living/human/second = surveyor(spawns[spawns.len], "probesecond")
		require(R.participants.len == 2 && R.state == "EXPLORING", "[R.participants.len] joined, [R.state]")
		require(first.w_uniform && first.shoes && first.belt, "kit not issued")
		pass("joined")

		phase = "sealed"
		var/obj/structure/liminal_marker/marker
		var/obj/structure/liminal_marker/service/panel
		for (var/obj/structure/liminal_marker/O in world)
			if (istype(O, /obj/structure/liminal_marker/service))
				panel = O
			else
				marker = O
		var/list/exits = list()
		for (var/turf/T in block(locate(1, 1, M.z), locate(world.maxx, world.maxy, M.z)))
			if (istype(T.loc, /area/caribbean/liminal/extraction) && open_floor(T))
				exits += T
		require(marker && panel && exits.len, "map lacks a marker, a panel or an exit")
		require(!route(get_turf(first), exits), "the exit is open before the panel is reset")
		panel.attack_hand(first)
		require(!R.flags["SERVICE_DONE"], "the panel answered from afar")
		pass("exit_sealed")

		// Everything that looks like open floor is: no unseen edge stops a walker.
		phase = "floor"
		var/list/reached = list(get_turf(second))
		var/list/stuck = list()
		for (var/i = 1, i <= reached.len, i++)
			var/turf/T = reached[i]
			second.forceMove(T)
			for (var/D in cardinal)
				var/turf/N = get_step(T, D)
				if (!N || !open_floor(N) || (N in reached))
					continue
				if (N.Enter(second, T))
					reached += N
				else
					stuck |= N
		stuck -= reached
		if (stuck.len)
			var/turf/bad = stuck[1]
			throw EXCEPTION("[stuck.len] open tiles cannot be entered, first [bad.x],[bad.y]")
		second.forceMove(spawns[spawns.len])
		pass("floor", reached.len)

		phase = "marker"
		var/steps = walk_way(first, beside(marker), "the marker")
		marker.attack_hand(first)
		require(R.flags["FOUND_MARKER"], "marker not read")
		pass("marker", steps)

		phase = "creature"
		wait_for("threat_out", 900, "no creature came")
		var/mob/living/simple_animal/hostile/echofiend/listener/L = M.threat
		require(istype(L), "the creature is [L.type]")
		var/turf/lair = get_turf(L)
		var/list/way = route(lair, list(get_turf(first)))
		require(way && way.len > 10, "it cannot reach the surveyors on foot")
		// A noise ten steps from it brings it there.
		var/turf/noise = way[10]
		L.hear_sound(noise)
		var/until = world.time + 200
		while (get_turf(L) != noise && world.time < until)
			sleep(2)
		require(get_dist(L, noise) <= 1, "it heard a noise at [noise.x],[noise.y] and got to [L.x],[L.y] from [lair.x],[lair.y]")
		var/turf/victim_spot = null
		for (var/D in cardinal)
			var/turf/N = get_step(L, D)
			if (open_floor(N))
				victim_spot = N
				break
		second.forceMove(victim_spot)
		var/before = second.getBruteLoss()
		L.npc_set_combat_target(second)
		L.AttackingTarget()
		require(second.getBruteLoss() > before, "its strike did no harm")
		require(L.dir == get_dir(L, second), "it struck without facing its victim")
		L.death()
		require(L.icon_state == "listener_dead", "dead state is [L.icon_state]")
		pass("creature", second.getBruteLoss() - before)

		phase = "panel"
		steps = walk_way(first, beside(panel), "the panel")
		panel.attack_hand(first)
		require(R.flags["SERVICE_DONE"], "panel not reset")
		pass("panel", steps)

		phase = "escape"
		steps = walk_way(first, exits, "the exit")
		pass("way_out", steps)
		wait_for("round_over", 600, "the round did not end ([R.state])")
		require(R.state == "ESCAPED", "ended [R.state] [R.end_reason]")
		pass("escaped", (world.time - R.started_at) / 10)
	catch (var/exception/e)
		failure = "[phase]: [e.name] ([e.file]:[e.line])"
	text2file(json_encode(list("passed" = isnull(failure), "failure" = failure, "checks" = checks)), "result.json")
	world.log << (failure ? "FAIL: [failure]" : "PASS")
	sleep(5)
	del(world)
