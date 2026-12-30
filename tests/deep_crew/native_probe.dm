// Headless Deep Crew round probe. Test-only: native_probe.py appends it to a
// temporary copy of civ13.dme with maps/EFT/deep_crew.dmm selected. The
// production mode code runs unchanged; the probe starts a round, checks the
// map's objects, the submarine the mode builds and wires, a job of each kind
// and a crew member's lives, and records what happened.
var/global/datum/deep_crew_probe/deep_crew_probe = new

/mob/living/human/deep_crew_probe_actor
/mob/living/human/deep_crew_probe_actor/ssd_check()
	return FALSE

// With no client in the world, a hull would hop a tile at a time: the pace
// check has her glide by pixels, as she does with a player near.
var/global/deep_crew_probe_watch = FALSE
/datum/vehicle_offset/hull/watched()
	return deep_crew_probe_watch || ..()

/datum/deep_crew_probe
	var/list/checks = list()
	var/phase = "startup"
	var/started_tod = 0

/datum/deep_crew_probe/New()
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

/datum/deep_crew_probe/proc/mark(name)
	phase = name
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time)), "phase.json")

/datum/deep_crew_probe/proc/pass(name, list/details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/deep_crew_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/deep_crew_probe/proc/wait_for(datum/target, proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(target, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/deep_crew_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/deep_crew_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/deep_crew_probe/proc/round_started()
	var/obj/map_metadata/deep_crew/M = map
	return istype(M) && M.round_started

/datum/deep_crew_probe/proc/count_of(list/L)
	return islist(L) ? L.len : 0

// No client either, so the sight check gives a line-of-sight context its own policy and screen.
/datum/los_context/deep_crew_probe/New()
	return
/datum/los_context/deep_crew_probe/policy_key(tile_anchored = FALSE)
	return "probe"
/datum/los_context/deep_crew_probe/viewport_radii()
	return list(10, 7)

/// Returns, as an assoc list, what aboard her V's body sees now, each at its place from the body's tile.
/datum/deep_crew_probe/proc/aboard_seen(datum/craft/C, datum/los_context/V)
	. = list()
	var/datum/los_snapshot/S = V.capture(TRUE)
	for (var/atom/movable/A in C.body.aboard())
		if (istype(A, /atom/movable/lighting_overlay) || A == V.body)
			continue
		if (V.decision_snapshot(A, S, "visual") != LOS_DENY)
			.[A] = TRUE

/datum/deep_crew_probe/proc/weather_running()
	return sea_motion_on()

/// Dives her at the pier and runs her at slow ahead for a minute in the worst current the round could draw. Returns what was measured.
/datum/deep_crew_probe/proc/dived_pace(datum/craft/C)
	var/datum/hull_ledger/L = C.ledger
	var/why = L.dive()
	require(isnull(why) && C.sea_dived(), "she did not dive: [why]")
	// The sea only moves once the weather runs, some time into the round.
	wait_for(src, "weather_running", 1200, "The weather never started")
	var/turf/at = C.centre()
	var/worst = 0
	var/worst_set = 0
	for (var/phase = 0 to 359 step 5)
		sea_current_phase = phase
		var/list/set_here = sea_current_at(at)
		if (set_here && set_here[2] < worst_set)
			worst_set = set_here[2]
			worst = phase
	sea_current_phase = worst
	var/surface_factor = sea_speed_factor(at, C.course_angle(), C.course_water_speed())
	var/mob/living/human/deep_crew_probe_actor/hand = new(get_turf(L.dive_station()))
	hand.see_invisible = 101
	aloft_mark(hand, C)
	var/datum/los_context/deep_crew_probe/V = new
	V.body = hand
	var/list/square = aboard_seen(C, V)
	deep_crew_probe_watch = TRUE
	C.set_anchor(FALSE)
	C.set_speed(VESSEL_SPEED_SLOW)
	sleep(20)
	var/expected_rate = 600 / C.sail_interval()
	var/datum/vehicle_offset/hull/O = C.hull_offset()
	var/turf/from = C.body.origin()
	var/from_y = from.y * 32 + O.oy
	var/pulses = O.pulses
	var/began = world.time
	// What one of her crew sees of her must not change as she glides over the tile lines.
	var/most_lost = 0
	var/looks = 0
	while (world.time < began + 30)
		sleep(2)
		var/list/now = aboard_seen(C, V)
		looks++
		var/lost = 0
		for (var/atom/movable/A in square)
			if (!QDELETED(A) && !now[A])
				lost++
		most_lost = max(most_lost, lost)
	var/turf/upto = C.body.origin()
	var/minutes = (world.time - began) / 600
	var/rate = (upto.y * 32 + O.oy - from_y) / 32 / minutes
	var/list/seen = list("tiles_a_minute" = rate, "expected" = expected_rate, "surface_set" = worst_set, "surface_factor" = surface_factor, "sea_factor" = C.course_sea_speed(), "pulses" = O.pulses - pulses, "pulse_period" = C.offset_period(), "speed" = C.speed, "refusal" = C.last_refusal, "aboard_seen_square" = square.len, "most_lost_gliding" = most_lost, "looks" = looks)
	qdel(hand)
	C.set_speed(VESSEL_SPEED_STOP)
	C.set_anchor(TRUE)
	deep_crew_probe_watch = FALSE
	text2file(json_encode(seen), "pace.json")
	require(surface_factor < 0.97, "no current set against her: [json_encode(seen)]")
	require(abs(rate / seen["expected"] - 1) < 0.1, "dived at slow ahead she does not make her pace: [json_encode(seen)]")
	require(square.len > 100 && !most_lost, "parts of her go out of her crew's sight as she glides: [json_encode(seen)]")
	return seen

/datum/deep_crew_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for(src, "scheduler_ready", 9000, "Scheduler/ticker never became ready")
		var/obj/map_metadata/deep_crew/M = map
		require(istype(M), "map is [map ? map.type : "null"], not deep_crew")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for(src, "game_playing", 3000, "Round did not reach PLAYING")
		wait_for(src, "round_started", 600, "The mode never started its round")
		mark("map")
		var/rival = istype(M, /obj/map_metadata/deep_crew/rival)
		require(count_of(latejoin_turfs["JoinLateDeepCrewOutpost"]) == (rival ? 4 : 8), "outpost spawns: [count_of(latejoin_turfs["JoinLateDeepCrewOutpost"])]")
		require(count_of(latejoin_turfs["JoinLateDeepCrewRival"]) == (rival ? 4 : 0), "rival spawns: [count_of(latejoin_turfs["JoinLateDeepCrewRival"])]")
		require(length(M.all_teams()) == (rival ? 2 : 1), "crews: [length(M.all_teams())]")
		require(count_of(deep_crew_boards) == 4 && length(deep_crew_outposts()) == 4, "boards [count_of(deep_crew_boards)], outposts [length(deep_crew_outposts())]")
		require(length(deep_crew_sites_of("wreck")) == 6 && length(deep_crew_sites_of("lair")) == 4 && length(deep_crew_sites_of("survey")) == 6, "mission sites")
		require(length(sea_authored_columns) == 3, "sea depth boxes: [length(sea_authored_columns)]")
		var/submersibles = 0
		for (var/obj/structure/submersible/S in world)
			submersibles++
		require(submersibles == 4, "relief submersibles: [submersibles]")
		pass("map_objects", list("boards" = count_of(deep_crew_boards), "submersibles" = submersibles))

		mark("submarine")
		var/datum/deep_crew_team/crew = M.team(1)
		var/obj/structure/hull_tiller/T = crew.sub_tiller
		require(T && T.craft && T.craft.ledger, "the submarine was not built")
		var/datum/hull_ledger/L = T.craft.ledger
		require(L.tiles == 105, "her tiles: [L.tiles]")
		var/why = L.dive_refusal()
		require(isnull(why), "she cannot dive at the pier: [why]")
		require(count_of(crew.aboard_spawn_turfs()) > 40, "crew spawn aboard: [count_of(crew.aboard_spawn_turfs())]")
		var/pier_door = FALSE
		for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in T.craft.body.aboard())
			if (D.dir == WEST && istype(get_step(D, WEST), /turf/floor/plating/concrete))
				pier_door = TRUE
		require(pier_door, "her west door does not meet the pier")
		require(crew.sub_built && M.boat == "Patrol boat", "with nobody to vote she is not the default boat")
		if (rival)
			var/datum/deep_crew_team/farbank = M.team(2)
			var/obj/structure/hull_tiller/FT = farbank.sub_tiller
			require(FT && FT.craft && FT.craft.ledger && FT.craft != T.craft, "the Farbank submarine was not built")
			require(isnull(FT.craft.ledger.dive_refusal()), "the Farbank boat cannot dive: [FT.craft.ledger.dive_refusal()]")
			var/east_door = FALSE
			for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D in FT.craft.body.aboard())
				if (D.dir == EAST && istype(get_step(D, EAST), /turf/floor/plating/concrete))
					east_door = TRUE
			require(east_door, "the Farbank boat's east door does not meet the pier")
			require(M.team_of_craft(FT.craft) == farbank && M.team_of_craft(T.craft) == crew, "the boats are not told apart")
		pass("submarine", list("tiles" = L.tiles, "seabed" = sea_seabed_storey(get_turf(T)), "crews" = length(M.all_teams())))

		mark("wiring")
		var/obj/structure/engine/external/steam/nuclear/plant = locate() in T.craft.body.aboard()
		var/obj/structure/hull_sonar_station/sonar = locate() in T.craft.body.aboard()
		require(plant && sonar, "plant or sonar missing")
		plant.turn_on(null)
		require(plant.on && sonar.draw_cable_power(), "the started plant does not power the sonar")
		pass("wiring", list("power" = plant.maxpower))

		mark("dived_pace")
		pass("dived_pace", dived_pace(T.craft))

		mark("missions")
		require(length(M.offered()) == 3, "jobs on offer: [length(M.offered())]")
		var/obj/structure/deep_crew_board/home = deep_crew_board_in(locate(/area/caribbean/deep_crew/outpost/south))
		require(home, "no board at the south outpost")
		for (var/datum/deep_crew_mission/J in M.missions.Copy())
			M.missions -= J
			qdel(J)
		var/datum/deep_crew_mission/salvage = M.make_mission("salvage")
		M.missions += salvage
		require(isnull(M.take_mission(salvage, home)), "salvage not taken")
		require(storey_of_own(salvage.thing) < 0, "the salvage case is not on the bottom")
		var/datum/deep_crew_mission/cull = M.make_mission("cull")
		M.missions += cull
		require(isnull(M.take_mission(cull, home)), "cull not taken")
		// The quarry is a great hunter or a leech nest.
		var/atom/movable/quarry = cull.thing
		var/mob/living/P = quarry
		require((istype(P) && P.stat != DEAD || istype(quarry, /obj/structure/sea_leech_nest)) && storey_of(quarry) < 0, "the cull quarry is not in the water ([quarry?.type])")
		pass("missions", list("salvage_storey" = storey_of_own(salvage.thing), "quarry" = "[quarry.type]", "quarry_storey" = storey_of(quarry)))

		mark("crew")
		var/mob/living/human/deep_crew_probe_actor/H = new(pick(latejoin_turfs["JoinLateDeepCrewOutpost"]))
		H.mind = new /datum/mind("deepcrewprobe")
		H.mind.current = H
		var/datum/job/J = job_master.GetJob("Mechanic")
		require(J, "job Mechanic missing")
		J.equip(H)
		require(H.deep_crew_team == 1 && M.lives_of("deepcrewprobe") == 3, "the mechanic was not registered")
		if (rival)
			var/mob/living/human/deep_crew_probe_actor/F = new(pick(latejoin_turfs["JoinLateDeepCrewRival"]))
			F.mind = new /datum/mind("deepcrewrival")
			F.mind.current = F
			var/datum/job/FJ = job_master.GetJob("Farbank mechanic")
			require(FJ, "job Farbank mechanic missing")
			FJ.equip(F)
			require(F.deep_crew_team == 2, "the Farbank mechanic joined crew [F.deep_crew_team]")
		require(H.back && (locate(/obj/item/weapon/weldingtool) in H.back.contents), "the mechanic has no welding tool in the bag")
		pass("crew", list("spawn" = H.job_spawn_location))
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: deep crew probe: [failure]" : "PASS: deep crew probe")
	sleep(5)
	del(world)
