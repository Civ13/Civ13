// Deep Crew round mode: her build and wiring, crew lives, mission board
// jobs (code/game/objects/map_metadata/deep_crew.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 44
	maxy = 26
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

/obj/map_metadata/deep_crew/probe_fixture
	building_levels = TRUE
/obj/map_metadata/deep_crew/probe_fixture/New()
	return
/obj/map_metadata/deep_crew/probe_fixture/crew_key(mob/living/human/H)
	return istype(H) ? "probe" : null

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
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/deep_crew/probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-deep-crew"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/wall/rockwall : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	crew_probe_check(sea_storey_diving_on() && sea_storey_seabed_cell(locate(4, 4, 3)) && building_open_turf(locate(4, 4, 4)), "deep water storeys lie under the sea")



// A 5x5 steel hull: every tile plated and under a concrete slab, the rim
// watertight bulkheads round a 3x3 compartment.

/mob/living/human/crew_probe/movement_delay()
	return 1

/proc/crew_probe_outpost(area_type, x1, y1, x2, y2)
	var/area/A = new area_type
	for (var/turf/T in block(locate(x1, y1, 3), locate(x2, y2, 3)))
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
		A.contents += T
	return new /obj/structure/deep_crew_board(locate(x1, y1, 3))

/proc/crew_probe()
	crew_probe_world()
	var/obj/map_metadata/deep_crew/M = map
	crew_probe_check(map_part_family_on("hull_guns"), "the mode turns the hull guns on")

	// ---- Her build ----
	var/turf/origin = locate(5, 4, 3)
	var/obj/structure/hull_tiller/H = deep_crew_build_sub(origin, "Probe Sub")
	crew_probe_check(H && H.craft && H.craft.ledger, "her hull builds and commissions")
	if (!H || !H.craft)
		return
	var/datum/deep_crew_team/crew = M.team(1)
	crew.sub_tiller = H
	crew.sub_built = TRUE
	var/datum/craft/C = H.craft
	var/datum/hull_ledger/L = C.ledger
	crew_probe_check(L.tiles == 105, "she is 7 by 15 tiles ([L.tiles])")
	crew_probe_check(L.ballast() >= L.tiles && L.dive_station(), "her ballast trims her and she has a diving station ([L.ballast()])")
	crew_probe_check(isnull(L.unsealed_spot()), "she is sealed")
	var/obj/structure/loft/sea_water/stray = new(locate(7, 9, 3))
	stray.storey = -1
	L.pressure_mapped_at = -1
	crew_probe_check(isnull(L.unsealed_spot()), "open water a sea creature left on her tile does not unseal her")
	qdel(stray)
	L.pressure_mapped_at = -1
	var/obj/structure/hull_sonar_station/sonar = locate() in locate(6, 17, 3)
	var/obj/structure/engine/external/steam/nuclear/plant = locate() in locate(9, 8, 3)
	var/obj/structure/hull_gun/gun = locate() in locate(8, 18, 3)
	crew_probe_check(sonar && plant && gun && plant.core_loaded, "her sonar, loaded reactor plant and bow gun stand where drawn")
	var/lock_bay = L.bay_at(locate(6, 11, 3))
	crew_probe_check(L.bays_split() && lock_bay && lock_bay != L.bay_at(locate(9, 8, 3)) && lock_bay != L.bay_at(locate(6, 13, 3)), "her lock-out room is a compartment of its own, apart from the plant and the bow")
	crew_probe_check(C.pace > 1, "she makes way faster than a ship at sea ([C.pace])")
	var/turf/outer = locate(5, 11, 3)
	var/half = L.bay_capacity(lock_bay) / 2
	L.add_water(half, L.capacity(), outer)
	crew_probe_check(L.bay_water[lock_bay] >= half - 0.01 && L.water_at(locate(9, 8, 3)) == 0 && L.water_at(locate(6, 13, 3)) == 0, "water let in at her lock-out door goes only into the lock-out room ([json_encode(L.bay_water)], bay [lock_bay], door bay [L.bay_at(outer)])")
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/hatch = locate() in outer
	if (hatch)
		var/list/before = L.bay_water.Copy()
		hatch.state = 1
		hull_compartments_changed(outer)
		L.bays_split()
		hatch.state = 0
		hull_compartments_changed(outer)
		L.bays_split()
		lock_bay = L.bay_at(locate(6, 11, 3))
		crew_probe_check(L.bay_water[lock_bay] >= half - 0.01 && L.water_at(locate(6, 13, 3)) == 0 && L.water_at(locate(9, 8, 3)) == 0, "opening and shutting her outer door leaves the water in the lock-out room ([json_encode(before)] -> [json_encode(L.bay_water)])")
	else
		crew_probe_check(FALSE, "her lock-out room has a watertight outer door at its side")
	L.remove_water(L.water)
	var/list/seen = list()
	var/list/todo = list()
	if (sonar && istype(sonar.powersource, /obj/structure/cable))
		todo += sonar.powersource
	var/reached_plant = FALSE
	var/reached_gun = FALSE
	while (todo.len)
		var/obj/structure/cable/K = todo[todo.len]
		todo.len--
		if (K in seen)
			continue
		seen += K
		if (plant && (plant in K.connections))
			reached_plant = TRUE
		if (gun && gun.powersource == K)
			reached_gun = TRUE
		for (var/obj/structure/cable/N in K.connections)
			if (!(N in seen))
				todo += N
	crew_probe_check(reached_plant && reached_gun && seen.len == 66, "one cable joins the sonar, the reactor plant and the bow gun across every tile inside her ([seen.len] cables)")
	var/list/powered = list()
	for (var/obj/O in C.body.aboard())
		if (O.powerneeded > 0 && !O.powersource)
			powered += "[O.name]"
	crew_probe_check(!powered.len, "every fitting that needs power is on the cable ([jointext(powered, ", ")])")
	crew_probe_check(isnull(L.dive_refusal()), "she may dive ([L.dive_refusal()])")
	plant.turn_on(null)
	crew_probe_check(plant.on && sonar.draw_cable_power() && gun.draw_cable_power(), "started, her reactor plant powers the sonar and the bow gun (plant [plant.on ? "on" : "off"], [plant.maxpower])")

	// ---- The crew ----
	var/mob/living/human/crew_probe/hand = new(locate(7, 9, 3))
	crew_probe_check(M.register(hand) && hand.deep_crew_team == 1 && hand.job_spawn_location == "DeepCrewAboard1" && length(latejoin_turfs["DeepCrewAboard1"]) > 40, "a new crew member joins aboard while she lies surfaced ([hand.job_spawn_location], [length(latejoin_turfs["DeepCrewAboard1"])])")
	crew_probe_check(M.lives_of("probe") == 3, "with three lives")
	crew_probe_check(M.job_spawn_override(hand) == "DeepCrewAboard1" && isnull(M.job_spawn_override(hand)), "the aboard spawn outlasts the job's default spawn, once")
	M.crew_died(hand)
	hand.job_spawn_location = null
	M.register(hand)
	crew_probe_check(M.lives_of("probe") == 2 && hand.job_spawn_location != "DeepCrewAboard1", "after a death one life is gone and they come back at an outpost")
	crew_probe_check(isnull(M.lives_refusal("probe")), "with lives left they may join again")
	M.crew_died(hand)
	M.crew_died(hand)
	crew_probe_check(M.lives_of("probe") == 0 && findtext(M.lives_refusal("probe"), "out of lives"), "out of lives, they may not join again this season")
	M.lives["probe"] = 2

	// ---- Missions ----
	var/obj/structure/deep_crew_board/north = crew_probe_outpost(/area/caribbean/deep_crew/outpost/north, 38, 22, 42, 25)
	var/obj/structure/deep_crew_board/south = crew_probe_outpost(/area/caribbean/deep_crew/outpost/south, 38, 1, 42, 4)
	new /obj/effect/deep_crew_site/wreck(locate(28, 12, 3))
	new /obj/effect/deep_crew_site/lair(locate(28, 20, 3))
	new /obj/effect/deep_crew_site/survey(locate(24, 12, 3))
	crew_probe_check(length(deep_crew_outposts()) == 2, "two outposts with boards")
	M.refill_missions()
	crew_probe_check(length(M.offered()) == 3, "three jobs go on offer ([length(M.offered())])")
	for (var/datum/deep_crew_mission/J in M.missions.Copy())
		M.missions -= J
		qdel(J)

	var/datum/deep_crew_mission/salvage = M.make_mission("salvage")
	M.missions += salvage
	crew_probe_check(isnull(M.take_mission(salvage, north)) && salvage.state == "taken", "the crew takes a salvage job")
	var/obj/item/deep_crew_case/case = salvage.thing
	crew_probe_check(istype(case) && storey_of_own(case) < 0 && storey_of_own(case) == sea_seabed_storey(locate(28, 12, 3)), "its case lies on the bottom at the wreck ([case ? storey_of_own(case) : "none"])")
	var/area/goal = salvage.destination
	var/turf/drop = (goal == get_area(north)) ? locate(40, 23, 3) : locate(40, 2, 3)
	case.loc = drop
	case.storey_fitting = 0
	M.mission_tick()
	crew_probe_check(crew.missions_done == 1 && !(salvage in M.missions), "carried to its outpost, the job is done")

	var/datum/deep_crew_mission/cargo = M.make_mission("delivery")
	M.missions += cargo
	var/obj/structure/deep_crew_board/from = (cargo.destination == get_area(north)) ? south : north
	var/obj/structure/deep_crew_board/to_board = (from == north) ? south : north
	crew_probe_check(findtext(cargo.describe(get_turf(from)), "from this outpost") && !findtext(cargo.describe(get_turf(from)), "-1"), "at its own board a cargo job reads from this outpost ([cargo.describe(get_turf(from))])")
	crew_probe_check(findtext(cargo.describe(get_turf(to_board)), "fetch a sealed case from"), "at the outpost it goes to it says where to fetch it ([cargo.describe(get_turf(to_board))])")
	crew_probe_check(findtext(M.take_mission(cargo, (from == north) ? south : north), "addressed to this outpost"), "a cargo job is not taken at the outpost it goes to")
	crew_probe_check(isnull(M.take_mission(cargo, from)) && get_turf(cargo.thing) == get_turf(from), "taken at the other board, its case waits there")
	var/obj/item/deep_crew_case/cargo_case = cargo.thing
	cargo_case.loc = (from == north) ? locate(40, 2, 3) : locate(40, 23, 3)
	M.mission_tick()
	crew_probe_check(crew.missions_done == 2, "carried across, the cargo job is done")

	var/datum/deep_crew_mission/cull = M.make_mission("cull")
	M.missions += cull
	var/datum/deep_crew_mission/survey = M.make_mission("survey")
	M.missions += survey
	var/datum/deep_crew_mission/third = M.make_mission("salvage")
	M.missions += third
	crew_probe_check(isnull(M.take_mission(cull, north)) && isnull(M.take_mission(survey, north)), "the crew takes a cull and a survey")
	crew_probe_check(findtext(M.take_mission(third, north), "already has"), "but not a third job at once")
	// The quarry is a great hunter or, with the hunters let out, a leech nest.
	var/atom/movable/quarry = cull.thing
	var/mob/living/simple_animal/sea/predator/great/P = quarry
	var/obj/structure/sea_leech_nest/nest = quarry
	crew_probe_check((istype(P) && P.stat != DEAD && storey_of(quarry) == cull.storey || istype(nest)) && storey_of(quarry) < 0, "the cull quarry waits in the water at its depth ([quarry ? "[quarry.type] [storey_of(quarry)]" : "none"])")
	if (istype(P))
		P.death()
	else if (quarry)
		qdel(quarry)
	M.mission_tick()
	crew_probe_check(crew.missions_done == 3, "killed, the cull is done")
	M.sonar_pinged(sonar)
	crew_probe_check(!survey.pinged, "a ping far from the survey point does not count")
	var/obj/structure/hull_sonar_station/near = new(locate(20, 12, 3))
	M.sonar_pinged(near)
	M.mission_tick()
	crew_probe_check(crew.missions_done == 4, "a ping near it finishes the survey")
	crew_probe_check(findtext(north.board_text(), "Jobs done: 4"), "the board shows the jobs done")

	// ---- The boats ----
	var/obj/structure/hull_tiller/salvager = deep_crew_build_sub(locate(28, 3, 3), "Probe Salvage", "Salvage boat")
	crew_probe_check(salvager && salvager.craft && salvager.craft.ledger.tiles == 119, "the salvage boat builds, 7 by 17 tiles")
	if (salvager && salvager.craft)
		var/datum/hull_ledger/SL = salvager.craft.ledger
		var/guns = 0
		var/lockers = 0
		for (var/obj/O in salvager.craft.body.aboard())
			if (istype(O, /obj/structure/hull_gun))
				guns++
			if (istype(O, /obj/structure/closet/crate/footlocker))
				lockers++
				if (locate(/obj/item/hull_gun_slug) in O)
					guns++
		crew_probe_check(!guns && lockers == 4 && isnull(SL.dive_refusal()), "with no gun, no slugs and four lockers, and she may dive ([SL.dive_refusal()])")
		// Her lock-out is two rows deep: the smallest compartment a rim door opens on.
		SL.bays_split()
		var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/rim = null
		var/rim_bay = 0
		for (var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/W in salvager.craft.body.aboard())
			var/on_rim = FALSE
			for (var/d in cardinal)
				if (!SL.bay_cell_index(get_step(W, d)))
					on_rim = TRUE
			var/b = SL.bay_at_or_beside(get_turf(W))
			if (on_rim && b && (!rim_bay || SL.bay_size[b] < SL.bay_size[rim_bay]))
				rim = W
				rim_bay = b
		if (rim)
			var/turf/rim_at = get_turf(rim)
			var/fill = SL.bay_capacity(rim_bay) / 2
			SL.add_water(fill, SL.capacity(), rim_at)
			var/list/before = SL.bay_water.Copy()
			rim.state = 1
			SL.bays_map()
			rim.state = 0
			SL.bays_map()
			var/now_bay = SL.bay_at_or_beside(rim_at)
			crew_probe_check(now_bay && SL.bay_water[now_bay] >= fill - 0.01 && SL.bay_water[now_bay] >= SL.water - 0.01, "on the salvage boat too, opening and shutting her outer door leaves the water in the lock-out room ([json_encode(before)] -> [json_encode(SL.bay_water)])")
			SL.remove_water(SL.water)
		else
			crew_probe_check(FALSE, "the salvage boat has watertight doors")
	M.boat_chosen("Salvage boat - whatever the ballot says")
	crew_probe_check(M.boat == "Salvage boat" && crew.sub_built && crew.sub_tiller == H, "the vote's pick names her boat; a built boat is not built again")

	// ---- Rivals ----
	crew_rival_probe(M, north, south, sonar, salvager)

	// ---- The end ----
	crew.missions_done = M.missions_to_win
	M.round_started = world.time
	M.round_deadline = world.time + 600
	M.tick()
	crew_probe_check(M.game_over && M.update_win_condition() && ticker.finished, "meeting the contract ends the round")

/obj/map_metadata/deep_crew/rival/probe_fixture
	building_levels = TRUE
/obj/map_metadata/deep_crew/rival/probe_fixture/New()
	return
/obj/map_metadata/deep_crew/rival/probe_fixture/crew_key(mob/living/human/H)
	return istype(H) ? "rival[H.name]" : null

/// Two crews on the rivals map: who a job belongs to, whose ping counts, whose loss ends it.
/proc/crew_rival_probe(obj/map_metadata/deep_crew/coop, obj/structure/deep_crew_board/north, obj/structure/deep_crew_board/south, obj/structure/hull_sonar_station/coop_sonar, obj/structure/hull_tiller/second_sub)
	var/obj/map_metadata/deep_crew/rival/R = new /obj/map_metadata/deep_crew/rival/probe_fixture
	map = R
	var/datum/deep_crew_team/A = R.team(1)
	var/datum/deep_crew_team/B = R.team(2)
	crew_probe_check(length(R.all_teams()) == 2 && A.spawn_location != B.spawn_location && B.home == "Farbank", "the rivals round has two crews with their own outposts")
	crew_probe_check(length(coop.all_teams()) == 1, "the co-op round has one")
	A.sub_tiller = coop.team(1).sub_tiller
	A.sub_built = TRUE
	B.sub_tiller = second_sub
	B.sub_built = TRUE
	var/mob/living/human/crew_probe/farbank = new(locate(30, 10, 3))
	farbank.name = "farbank"
	crew_probe_check(R.register(farbank, 2) && farbank.deep_crew_team == 2 && R.team_of(farbank) == B && farbank.job_spawn_location == "DeepCrewAboard2", "a Farbank hand joins their own boat")
	new /obj/effect/deep_crew_site/survey(locate(24, 14, 3))
	var/datum/deep_crew_mission/job = R.make_mission("survey")
	R.missions += job
	var/datum/deep_crew_mission/other = R.make_mission("survey")
	R.missions += other
	crew_probe_check(isnull(R.take_mission(job, north, B)) && job.team == B, "Farbank takes a survey")
	crew_probe_check(R.take_mission(job, north, A) == "That job is gone.", "Saltmarsh cannot take the same job")
	crew_probe_check(isnull(R.take_mission(other, north, A)) && length(R.taken(A)) == 1 && length(R.taken(B)) == 1, "each crew counts only its own jobs")
	var/obj/structure/hull_sonar_station/far_sonar = null
	for (var/obj/structure/hull_sonar_station/S in second_sub.craft.body.aboard())
		far_sonar = S
	crew_probe_check(far_sonar && R.team_of_craft(second_sub.craft) == B, "the second boat's sonar belongs to Farbank")
	if (far_sonar)
		var/turf/was = get_turf(far_sonar)
		// Ping from both boats near the survey points: each crew's ping only finishes its own job.
		job.target = get_turf(far_sonar)
		other.target = get_turf(far_sonar)
		R.sonar_pinged(far_sonar)
		crew_probe_check(job.pinged && !other.pinged, "Farbank's ping finishes Farbank's survey, not Saltmarsh's")
		other.target = get_turf(coop_sonar)
		R.sonar_pinged(coop_sonar)
		crew_probe_check(other.pinged, "Saltmarsh's ping finishes Saltmarsh's survey")
		job.target = was
	R.mission_tick()
	crew_probe_check(A.missions_done == 1 && B.missions_done == 1, "each crew is paid for its own job ([A.missions_done], [B.missions_done])")
	crew_probe_check(findtext(north.board_text(), "Farbank crew") && findtext(north.board_text(), "Saltmarsh crew"), "the board shows both crews")
	crew_probe_check(findtext(north.board_text(farbank), "Farbank crew") && !findtext(north.board_text(farbank), "Saltmarsh crew"), "a crew reads only its own jobs on the board")
	R.round_started = world.time
	R.round_deadline = world.time + 600
	B.sub_tiller = null
	R.tick()
	crew_probe_check(R.game_over && ticker.finished, "a crew that loses her boat ends the season")
	ticker.finished = FALSE
	map = coop

/world/New()
	OpenPort("none")
	try
		crew_probe_check(!world.port, "fixture has no listening port")
		crew_probe()
	catch (var/exception/e)
		crew_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = crew_failures, "runtime_error" = crew_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
