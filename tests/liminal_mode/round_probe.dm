// Headless round on a ready-made Backrooms map. Test-only: round_probe.py appends
// it to a temporary copy of civ13.dme with the map selected. The mode's own code
// runs unchanged. A surveyor walks every step of the way: marker, panel, the door
// that opens, and the exit.
var/global/datum/liminal_round_probe/liminal_round_probe = new

/mob/living/human/liminal_round_actor/ssd_check()
	return FALSE

// Nobody can connect here, so the probe says which creature has a player.
/mob/living/simple_animal/hostile/var/tmp/probe_held = FALSE

/mob/living/simple_animal/hostile/player_held()
	return probe_held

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

/datum/liminal_round_probe/proc/night()
	return time_of_day == "Night"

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

/// Returns TRUE when a scattered round has all the creatures it should.
/datum/liminal_round_probe/proc/threats_out()
	var/obj/map_metadata/liminal_facility/M = map
	return M.liminal.threats >= M.liminal.threats_wanted(M.survey()[1])

/// The vote offers both round types, and Scattered only with enough people.
/datum/liminal_round_probe/proc/check_vote()
	require(vote.initiate_vote("gamemode", "probe", TRUE, list(processes.gamemode, "swap")), "no vote on the round type")
	require(vote.choices.len == 2 && vote.choices[1] == "Team Escape" && vote.choices[2] == "Scattered", "choices: [jointext(vote.choices, ", ")]")
	require(vote.disabled["Scattered"] && !vote.disabled["Team Escape"] && vote.default == "Team Escape", "with nobody here the default is [vote.default]")
	for (var/i = 1 to 2)
		require(vote.choice_desc(i) || processes.gamemode.gamemode_desc[vote.choices[i]], "no description of [vote.choices[i]]")
	vote.reset()
	require(map.default_round_type(12) == "Team Escape" && map.default_round_type(13) == "Scattered", "wrong default for a crowd")
	processes.gamemode.swap("Scattered")
	require(map.gamemode == "Scattered", "the vote left the round at [map.gamemode]")

/// Eight people wake up apart; one dies, more creatures come, and the others get out one by one.
/datum/liminal_round_probe/proc/drive_scattered(obj/map_metadata/liminal_facility/M)
	var/datum/liminal_round/R = M.liminal
	require(R.scattered, "the round is not scattered")
	phase = "join"
	var/list/people = list()
	var/apart = 1000
	for (var/i = 1 to 8)
		var/mob/living/human/H = surveyor(locate(1, 1, M.z), "probe[i]")
		job_master.relocate(H)
		H.status_flags |= GODMODE
		require(open_floor(get_turf(H)) && !istype(get_area(H), /area/caribbean/liminal/extraction), "someone started at [H.x],[H.y]")
		for (var/mob/living/human/O in people)
			apart = min(apart, get_dist(H, O))
		people += H
	require(R.joined == 8 && apart >= 4, "[R.joined] joined, the closest two [apart] tiles apart")
	pass("apart", apart)

	phase = "creatures"
	var/mob/living/human/victim = people[8]
	victim.status_flags &= ~GODMODE
	victim.death()
	require(R.threats_wanted(M.survey()[1]) == 3, "[R.threats_wanted(M.survey()[1])] creatures wanted for eight people and one death")
	wait_for("threats_out", 1800, "[R.threats] creatures came")
	pass("played", check_played(M, victim, people[2]))
	var/count = 0
	for (var/mob/living/simple_animal/L in mob_list)
		if (istype(L, M.threat_type) && L.stat != DEAD)
			count++
			require(!istype(get_area(L), /area/caribbean/liminal/extraction), "a creature behind the sealed door")
			L.death()
	require(count == 3, "[count] creatures")
	pass("creatures", count)

	phase = "leave"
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
	var/mob/living/human/first = people[1]
	for (var/i = 2 to 7)
		require(route(get_turf(people[i]), beside(marker)), "person [i] is cut off")
	walk_way(first, beside(marker), "the marker")
	marker.attack_hand(first)
	walk_way(first, beside(panel), "the panel")
	panel.attack_hand(first)
	require(R.state == "TASKS_DONE", "state [R.state]")
	walk_way(first, exits, "the exit")
	sleep(20)
	require(R.left.len == 1 && QDELETED(first) && !ticker.finished, "[R.left.len] got out, finished [ticker.finished]")
	pass("one_out")
	for (var/i = 2 to 7)
		var/mob/living/human/H = people[i]
		H.forceMove(pick(exits))
	wait_for("round_over", 600, "the round did not end ([R.state])")
	require(R.state == "ESCAPED" && R.left.len == 7, "ended [R.state] with [R.left.len] out")
	pass("all_out", R.left.len)

/// The dead player comes back as a creature, which then keeps the rules of the server's own. Returns what it is.
/datum/liminal_round_probe/proc/check_played(obj/map_metadata/liminal_facility/M, mob/living/human/victim, mob/living/human/H)
	phase = "played"
	victim.lastKnownCkey = "probevictim"
	M.offer_creatures()
	require(M.liminal.fallen.len == 1 && M.liminal.fallen[1] == "probevictim", "fallen: [jointext(M.liminal.fallen, ", ")]")
	var/mob/observer/ghost/stranger = new(null) // from a body it needs a client
	stranger.ckey = "probestranger"
	require(!M.become_creature(stranger) && !QDELETED(stranger), "somebody who did not die here became a creature")
	qdel(stranger)
	var/mob/observer/ghost/G = new(null)
	G.ckey = "probevictim"
	var/mob/living/simple_animal/hostile/L = M.become_creature(G)
	require(istype(L, M.threat_type) && L.ckey == "probevictim" && QDELETED(G), "the dead player got [L]")
	require(M.free_creature() != L, "a creature with a player is offered again")
	L.probe_held = TRUE
	L.player_took_over()
	require(abs(L.movement_delay() + L.get_run_delay() + (1 / world.tick_lag) * 1.3 - 1.3 - L.move_to_delay) < 0.01, "its player steps every [L.get_run_delay()]")

	// It stays where its player leaves it.
	var/turf/spot = get_turf(L)
	L.hear_noise_for_probe()
	sleep(60)
	require(get_turf(L) == spot, "it walked off with a player in it")

	// Its player sees nobody it could not notice.
	var/D = face_off(L, H, FALSE)
	require(D, "no dark tile in a clear line")
	var/sees_in_dark = istype(L, /mob/living/simple_animal/hostile/prowler/guest)
	var/list/veils = L.creature_veils(list())
	require(veiled(veils, H) == !sees_in_dark, "someone in the dark [D] of it is [veiled(veils, H) ? "hidden" : "shown"]")
	require(L.creature_veils(veils).len == veils.len, "it hides people twice")
	var/turf/beside = get_step(L, D)
	H.forceMove(beside)
	veils = L.creature_veils(veils)
	require(!veiled(veils, H), "someone beside it is hidden")

	// One strike for each click, at the pace of the server's own.
	H.status_flags &= ~GODMODE
	H.set_dir(D)
	sleep(5)
	if (istype(L, /mob/living/simple_animal/hostile/prowler/guest))
		H.set_dir(turn(D, 180))
		var/unharmed = H.getBruteLoss()
		L.ClickOn(H, "left=1")
		require(H.getBruteLoss() == unharmed, "it struck while it was looked at")
		require(!L.Move(get_step(L, turn(D, 180)), turn(D, 180)) && get_turf(L) != beside, "it moved while it was looked at")
		H.set_dir(D)
		sleep(15)
	var/before = H.getBruteLoss()
	L.ClickOn(H, "left=1")
	var/harm = H.getBruteLoss() - before
	require(harm > 0, "a click did no harm")
	before = H.getBruteLoss()
	sleep(5)
	L.ClickOn(H, "left=1")
	require(H.getBruteLoss() <= before, "it struck twice within a second")
	sleep(L.melee_attack_cooldown())
	before = H.getBruteLoss()
	L.ClickOn(H, "left=1")
	require(H.getBruteLoss() > before, "it never struck again")
	H.rejuvenate()
	H.status_flags |= GODMODE

	// Without its player the server runs it again.
	L.probe_held = FALSE
	H.forceMove(pick(M.facility_tiles()))
	spot = get_turf(L)
	var/until = world.time + 200
	while (get_turf(L) == spot && world.time < until)
		L.hear_noise_for_probe()
		sleep(5)
	require(get_turf(L) != spot, "it stood still after its player left")
	return "[L.name], [harm] harm a click"

/// Returns TRUE when one of the images in veils hides H.
/datum/liminal_round_probe/proc/veiled(list/veils, mob/living/human/H)
	for (var/image/I in veils)
		if (I.loc == H)
			return TRUE
	return FALSE

/// Makes a noise a few steps away, for a creature that hunts by sound.
/mob/living/simple_animal/hostile/proc/hear_noise_for_probe()
	return

/mob/living/simple_animal/hostile/echofiend/listener/hear_noise_for_probe()
	if (!investigate_turf)
		var/obj/map_metadata/liminal_facility/M = map
		for (var/turf/T in M.facility_tiles())
			if (get_dist(src, T) == 5)
				hear_sound(T)
				return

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

/// The listener goes to a noise and strikes. Returns the harm done.
/datum/liminal_round_probe/proc/check_listener(mob/living/simple_animal/hostile/echofiend/listener/L, mob/living/human/first, mob/living/human/second)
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
	return second.getBruteLoss() - before

/// Returns open tiles 3 to 6 steps from T in a straight clear line, as tile = direction from T.
/datum/liminal_round_probe/proc/open_lines(turf/T)
	. = list()
	for (var/D in cardinal)
		var/turf/N = T
		for (var/i = 1 to 6)
			N = get_step(N, D)
			if (!open_floor(N))
				break
			if (i >= 3)
				.[N] = D

/// Puts the creature L and its victim H on a clear line. Returns the direction from L to H, or null.
/datum/liminal_round_probe/proc/face_off(mob/living/L, mob/living/human/H, want_light)
	for (var/turf/T in block(locate(1, 1, L.z), locate(world.maxx, world.maxy, L.z)))
		if (!open_floor(T) || istype(T.loc, /area/caribbean/liminal/extraction))
			continue
		var/list/lines = open_lines(T)
		for (var/turf/N in lines)
			if (liminal_lit(N) == want_light && (!want_light || liminal_lit(T)))
				L.forceMove(T)
				H.forceMove(N)
				return lines[N]
	return null

/// Waits until L is beside H. Returns TRUE when it got there.
/datum/liminal_round_probe/proc/comes_to(mob/living/L, mob/living/human/H, deadline_ds)
	var/until = world.time + deadline_ds
	while (get_dist(L, H) > 1 && world.time < until)
		sleep(2)
	return get_dist(L, H) <= 1

/// L, beside H, strikes. Returns the harm done.
/datum/liminal_round_probe/proc/strike(mob/living/simple_animal/L, mob/living/human/H)
	var/before = H.getBruteLoss()
	L.npc_set_combat_target(H)
	L.AttackingTarget()
	return H.getBruteLoss() - before

/// The attendant prowls, passes someone in the dark, and hunts someone in the light.
/datum/liminal_round_probe/proc/check_attendant(mob/living/simple_animal/hostile/prowler/attendant/L, mob/living/human/first, mob/living/human/second)
	var/turf/lair = get_turf(L)
	sleep(100)
	require(get_turf(L) != lair, "it never left [lair.x],[lair.y]")
	var/lit = 0
	var/dark = 0
	for (var/turf/T in block(locate(1, 1, L.z), locate(world.maxx, world.maxy, L.z)))
		if (open_floor(T))
			if (liminal_lit(T))
				lit++
			else
				dark++
	require(dark > 0.2 * (lit + dark) && lit > 0.2 * (lit + dark), "[lit] lit and [dark] dark tiles")
	require(face_off(L, second, FALSE), "no dark tile in a clear line ([lit] lit, [dark] dark)")
	L.set_heading(get_turf(L))
	L.think()
	require(!L.target_mob, "it saw someone in the dark")
	var/obj/item/flashlight/flashlight/F = locate() in second
	require(F, "no flashlight")
	F.attack_self(second)
	sleep(5)
	require(F.on && liminal_lit(second), "a flashlight does not light its holder ([F.on])")
	L.think()
	require(L.target_mob == second && L.icon_state == "attendant_lit", "it missed someone with a flashlight on")
	F.attack_self(second)
	sleep(5)
	L.set_light(0)
	sleep(5)
	if (get_dist(L, second) > 1)
		L.think()
		require(!L.target_mob && L.icon_state == "attendant", "it kept after someone who went dark")
	require(face_off(L, second, TRUE), "no lit tile in a clear line")
	L.think()
	require(L.target_mob == second, "it missed someone in the light")
	require(comes_to(L, second, 150), "it did not reach someone in the light, [get_dist(L, second)] tiles away")
	. = strike(L, second)
	require(. > 0, "its strike did no harm")
	L.death()
	require(L.icon_state == "attendant_dead", "dead state is [L.icon_state]")
	return "[lit] lit and [dark] dark tiles, [.] harm"

/// The guest holds still while someone looks at it, and comes when they turn away.
/datum/liminal_round_probe/proc/check_guest(mob/living/simple_animal/hostile/prowler/guest/L, mob/living/human/first, mob/living/human/second)
	var/turf/lair = get_turf(L)
	sleep(100)
	require(get_turf(L) != lair, "it never left [lair.x],[lair.y]")
	var/D = face_off(L, second, TRUE)
	require(D, "no lit tiles in a clear line")
	second.set_dir(turn(D, 180))
	require(L.watched(), "it does not know it is looked at")
	var/turf/spot = get_turf(L)
	var/facing = L.dir
	L.think()
	sleep(60)
	require(L.target_mob == second, "it has no eye for someone in plain sight")
	require(get_turf(L) == spot && !L.step_x && !L.step_y && L.dir == facing, "it moved while it was looked at")
	second.set_dir(D)
	require(!L.watched(), "it holds still for someone's back")
	require(comes_to(L, second, 150), "it did not come up behind them, [get_dist(L, second)] tiles away")
	require(L.icon_state == "guest_reach", "its hands are down beside its victim")
	second.set_dir(get_dir(second, L))
	require(!strike(L, second), "it struck while it was looked at")
	second.set_dir(turn(get_dir(second, L), 180))
	. = strike(L, second)
	require(. > 0, "its strike did no harm")
	L.death()
	require(L.icon_state == "guest_dead", "dead state is [L.icon_state]")

/datum/liminal_round_probe/proc/drive()
	var/failure = null
	try
		wait_for("scheduler_ready", 9000, "scheduler never became ready")
		var/obj/map_metadata/liminal_facility/M = map
		require(istype(M), "map is [map ? map.type : "null"]")
		var/scattered = world.params["round"] == "scattered"
		if (scattered)
			phase = "vote"
			check_vote()
			pass("vote")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for("game_playing", 3000, "round did not start")
		phase = "ready"
		wait_for("round_ready", 300, "the facility never became ready ([M.liminal.state])")
		var/datum/liminal_round/R = M.liminal
		require(R.state == "READY", "state [R.state] [R.end_reason]: [jointext(M.era_policy.refused, ", ")]")
		require(job_master.GetJob("Facility Surveyor"), "no surveyor job on this map")
		wait_for("night", 300, "daylight in the facility: [time_of_day]")
		pass("ready", M.title)
		if (scattered)
			drive_scattered(M)
			throw EXCEPTION("done")

		phase = "join"
		var/list/spawns = latejoin_turfs["JoinLateLiminal"]
		require(length(spawns), "no spawns")
		var/mob/living/human/first = surveyor(spawns[1], "probefirst")
		var/mob/living/human/second = surveyor(spawns[spawns.len], "probesecond")
		require(R.participants.len == 2 && R.state == "EXPLORING", "[R.participants.len] joined, [R.state]")
		require(first.w_uniform && first.shoes && first.belt, "kit not issued")
		job_master.relocate(first)
		job_master.relocate(second)
		require(get_turf(first) != get_turf(second) && get_dist(first, second) <= 3, "two teammates start [get_dist(first, second)] tiles apart")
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
		require(istype(M.threat, M.threat_type), "the creature is [M.threat.type]")
		var/found
		if (istype(M.threat, /mob/living/simple_animal/hostile/prowler/attendant))
			found = check_attendant(M.threat, first, second)
		else if (istype(M.threat, /mob/living/simple_animal/hostile/prowler/guest))
			found = check_guest(M.threat, first, second)
		else
			found = check_listener(M.threat, first, second)
		pass("creature", "[M.threat.name]: [found]")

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
		if (e.name != "done")
			failure = "[phase]: [e.name] ([e.file]:[e.line])"
	text2file(json_encode(list("passed" = isnull(failure), "failure" = failure, "checks" = checks)), "result.json")
	world.log << (failure ? "FAIL: [failure]" : "PASS")
	sleep(5)
	del(world)
