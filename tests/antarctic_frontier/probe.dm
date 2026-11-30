// Native probe for the Antarctic frontier (docs/antarctic-frontier-plan.md):
// blue ice and meteorites (code/modules/1713/antarctic_meteorites.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/antarctic_frontier/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 64
	maxy = 64
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/af_probe/New()
	return
/area/caribbean/af_probe
/mob/living/human/af_crew/New(newloc)
	loc = newloc
/obj/structure/life_support/oxygen_reclaimer/af_test/has_power()
	return TRUE
/obj/structure/life_support/oxygen_reclaimer/sabatier/af_test/has_power()
	return TRUE
var/af_failures = 0
var/af_runtime_error = FALSE
/proc/af_check(condition, label)
	if (!condition)
		af_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	af_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/af_probe
		af_meteorite_checks()
		af_working_checks()
		af_polar_checks()
		af_programme_checks()
		af_long_stay_checks()
	catch(var/exception/e)
		af_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = af_failures, "runtime_error" = af_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/af_meteorite_checks()
	var/area/caribbean/af_probe/A = new
	A.location = AREA_OUTSIDE
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		A.contents += T

	// No blue ice: nothing surfaces.
	af_check(blue_ice_count() == 0, "no blue ice before any is placed")
	af_check(antarctic_meteorite_step() == 0, "the step does nothing without blue ice")

	// A 40 x 25 field: 1,000 tiles.
	for (var/turf/T in block(locate(11, 11, 1), locate(50, 35, 1)))
		new /turf/floor/blue_ice(T)
	af_check(blue_ice_count() == 1000, "1,000 blue-ice tiles registered ([blue_ice_count()])")
	var/turf/floor/blue_ice/B = locate(20, 20, 1)
	af_check(istype(B) && findtext(B.icon_state, "blue_ice") == 1, "blue ice draws one of its own states")
	af_check(footwear_ice_turf(B), "blue ice is slippery")
	af_check(!B.is_diggable && !B.available_snow, "blue ice gives no snow and cannot be dug")

	// Weights and kinds.
	var/total = 0
	var/list/W = meteorite_kind_weights()
	for (var/path in W)
		total += W[path]
		af_check(ispath(path, /obj/item/meteorite), "[path] is a meteorite")
	af_check(total == 100 && W.len == 5, "five kinds whose weights add to 100")
	af_check(meteorite_cap(1000) == 12 && meteorite_tries(1000) == 2, "cap and tries scale with the ice")

	// Surfacing lands on free blue ice only, one to a tile.
	var/obj/item/meteorite/M = surface_meteorite(/obj/item/meteorite/martian)
	af_check(istype(M, /obj/item/meteorite/martian) && istype(M.loc, /turf/floor/blue_ice), "a meteorite surfaces on blue ice")
	af_check(find_discipline(M) == "natural_science", "a meteorite is a natural-science find")
	af_check(M in meteorites_on_blue_ice(), "it counts as lying on the ice")

	// Repeated steps never pass the cap.
	for (var/i = 1 to 200)
		antarctic_meteorite_step()
	var/lying = meteorites_on_blue_ice().len
	af_check(lying == meteorite_cap(1000), "steps fill the ice up to the cap and no further ([lying])")
	var/list/seen = list()
	var/stacked = FALSE
	for (var/obj/item/meteorite/R in meteorites_on_blue_ice())
		if (R.loc in seen)
			stacked = TRUE
		seen += R.loc
	af_check(!stacked, "never two meteorites on one tile")

	// Carried off the ice, it no longer counts, so another may surface.
	M.forceMove(locate(5, 5, 1))
	af_check(!(M in meteorites_on_blue_ice()), "a meteorite taken off the ice stops counting")
	var/made = 0
	for (var/i = 1 to 50)
		made += antarctic_meteorite_step()
	af_check(made == 1 && meteorites_on_blue_ice().len == meteorite_cap(1000), "one more surfaces to refill the ice")

	// Burying under a drift and showing again.
	M.set_buried(TRUE)
	af_check(M.buried && M.name == "snow drift" && M.icon_state == "meteorite_buried", "a blizzard buries a meteorite under a drift")
	M.set_buried(FALSE)
	af_check(!M.buried && M.name == "martian meteorite" && M.icon_state == "meteorite_martian", "it shows again when uncovered")

	// Destroyed meteorites leave the register.
	var/before = meteorites_lying.len
	qdel(M)
	af_check(meteorites_lying.len == before - 1, "a destroyed meteorite leaves the register")

	// Blue ice changed into something else drops out of the count.
	new /turf/floor/winter(locate(11, 11, 1))
	af_check(blue_ice_count() == 999, "a changed tile drops out of the blue ice")

/proc/af_working_checks()
	var/turf/T = locate(60, 60, 1)
	var/obj/item/meteorite/iron/I = new(T)
	var/obj/item/meteorite/pallasite/P = new(T)
	var/obj/item/meteorite/stony/S = new(T)

	// Stone Age: only meteoric iron.
	var/list/y0 = I.hammer_yield(0)
	af_check(y0.len == 1 && y0[/obj/item/stack/material/iron/meteoric] >= 3 && y0[/obj/item/stack/material/iron/meteoric] <= 6, "the Stone Age hammers 3-6 meteoric iron bars from an iron meteorite")
	af_check(!S.hammer_yield(0).len, "a stony meteorite has no metal to hammer")
	af_check(!(/obj/item/stack/ore/nickel in I.hammer_yield(3)), "no nickel before open hearth steel")
	var/list/y4 = I.hammer_yield(4)
	af_check((/obj/item/stack/ore/nickel in y4) && !(/obj/item/stack/ore/cobalt in y4), "nickel from age 4, no cobalt yet")
	af_check(/obj/item/stack/ore/cobalt in I.hammer_yield(5), "cobalt from age 5")
	var/list/yp = P.hammer_yield(0)
	af_check(yp[/obj/item/stack/gemstone/peridot] >= 1 && yp[/obj/item/stack/gemstone/peridot] <= 3, "a stony-iron meteorite gives 1-3 peridots")
	af_check(!(/obj/item/stack/gemstone/peridot in I.hammer_yield(0)), "an iron meteorite gives no peridots")

	// Iridium only from age 8, only at the bench.
	af_check(isnull(I.dissolve_yield(7)), "no dissolving before the Modern age")
	af_check(isnull(S.dissolve_yield(9)), "a stony meteorite has nothing to dissolve")
	var/list/d = I.dissolve_yield(8)
	af_check(d[/obj/item/stack/iridium] == 1 && d[/obj/item/stack/ore/nickel] >= 4, "an iron meteorite dissolves into iridium and nickel")
	var/got_iridium = 0
	for (var/i = 1 to 200)
		var/list/dp = P.dissolve_yield(8)
		if (dp[/obj/item/stack/iridium])
			got_iridium++
	af_check(got_iridium > 60 && got_iridium < 140, "a stony-iron meteorite gives iridium about half the time ([got_iridium]/200)")
	for (var/path in typesof(/obj/item/meteorite))
		var/obj/item/meteorite/M = new path(T)
		af_check(!M.hammer_yield(9)[/obj/item/stack/iridium], "[path] never gives iridium on the anvil")
		qdel(M)

	// Yields spawn as stacks.
	var/text = I.give_yield(list(/obj/item/stack/material/iron/meteoric = 4, /obj/item/stack/iridium = 1), T)
	var/obj/item/stack/material/iron/meteoric/bars = locate() in T
	var/obj/item/stack/iridium/bead = locate() in T
	af_check(bars && bars.amount == 4 && bars.icon_state == "meteoric_iron", "meteoric iron bars spawn with their own look ([text])")
	af_check(istype(bars, /obj/item/stack/material/iron), "meteoric iron works as iron")
	af_check(bead && bead.amount == 1, "an iridium bead spawns")

	// Lunar and Martian meteorites stand for survey samples.
	var/obj/item/meteorite/martian/Ma = new(T)
	var/obj/item/space_sample/sample = Ma.as_space_sample()
	af_check(istype(sample, /obj/item/space_sample/rock) && findtext(sample.name, "martian"), "a Martian meteorite is a rock sample for the console")
	af_check(isnull(I.as_space_sample()), "an iron meteorite is no survey sample")
	af_check(findtext(Ma.working_hint(), "mission console") && findtext(I.working_hint(), "anvil") && isnull(S.working_hint()), "examine hints match the kind")
	af_check(field_activities["meteorite_analysis"], "meteorite analysis is a field activity")

/area/caribbean/af_probe/inside

/proc/af_polar_checks()
	var/old_id = map.ID
	map.ID = MAP_NOMADS_GAIA
	af_check(polar_build_refusal(locate(5, 50, 1), /obj/structure/polar_station), "a polar station is refused off Antarctica")
	af_check(isnull(polar_build_refusal(locate(5, 50, 1), /obj/structure/simple_door)), "other things are not refused")
	af_check(tile_build_refusal(locate(5, 50, 1), /obj/structure/polar_station), "the build check uses the polar refusal")
	map.ID = MAP_NOMADS_EARTH_ANTARCTICA
	af_check(isnull(polar_build_refusal(locate(5, 50, 1), /obj/structure/polar_station)), "a polar station may be built on Antarctica")
	af_check(polar_build_refusal(locate(5, 50, 1), /obj/structure/ice_core_drill), "a drill is refused off the ice")
	new /turf/floor/winter(locate(6, 50, 1))
	af_check(isnull(polar_build_refusal(locate(6, 50, 1), /obj/structure/ice_core_drill)), "a drill may stand on snow")
	af_check(isnull(polar_build_refusal(locate(20, 20, 1), /obj/structure/ice_core_drill)), "a drill may stand on blue ice")

	// The station: outdoors, alone, it idles.
	var/obj/structure/polar_station/S = new(locate(3, 55, 1))
	af_check(S in polar_stations, "stations register")
	af_check(findtext(S.idle_reason(), "indoors"), "outdoors it idles ([S.idle_reason()])")
	var/area/caribbean/af_probe/inside/IN = new
	IN.location = AREA_INSIDE
	for (var/turf/T in block(locate(1, 52, 1), locate(8, 58, 1)))
		IN.contents += T
	af_check(findtext(S.idle_reason(), "weather station"), "it needs a weather station ([S.idle_reason()])")
	new /obj/structure/weather_instrument/station(locate(5, 55, 1))
	af_check(findtext(S.idle_reason(), "Nobody"), "and someone to keep it ([S.idle_reason()])")
	af_check(!S.polar_step(), "an unkept station writes nothing")

	// Logs are natural-science records, double in the polar night.
	season = SEASON_SUMMER
	var/obj/item/weapon/paper/polar_log/L = S.write_log()
	af_check(istype(L) && L.find_discipline == "natural_science" && findtext(L.find_kind, "polar:summer") == 1 && !L.find_double, "a summer log is a natural-science record ([L ? L.find_kind : "none"])")
	af_check(L.icon_state == "polar_log", "a log keeps its look")
	season = SEASON_WINTER
	var/obj/item/weapon/paper/polar_log/W = S.write_log()
	af_check(W && W.find_double, "a polar-night log is worth double")
	for (var/i = 1 to 10)
		S.write_log()
	var/lying = 0
	for (var/obj/item/weapon/paper/polar_log/P in S.loc)
		lying++
	af_check(lying == 6 && S.logs_written == 12, "at most six logs pile up ([lying], [S.logs_written] written)")
	season = SEASON_SUMMER
	S.winter_logs = 2
	S.polar_step()
	af_check(S.winter_logs == 0, "the winter count resets after winter")
	af_check(polar_stations_step() == 0, "no working station without crew")

	// The drill.
	var/obj/structure/ice_core_drill/D = new(locate(6, 50, 1))
	var/obj/item/ice_core/C = D.drill_core(null)
	af_check(istype(C) && C.depth == 100 && D.depth == 100, "the first core comes from 100 m")
	af_check(find_discipline(C) == "natural_science", "an ice core is a natural-science find")
	D.depth = 2950
	D.drill_core(null)
	af_check(D.depth == 3000 && D.drill_refusal(), "the drill stops at the rock, 3,000 m down")
	map.ID = MAP_NOMADS_GAIA
	D.depth = 0
	af_check(D.drill_refusal(), "a drill off Antarctica refuses")
	map.ID = MAP_NOMADS_EARTH_ANTARCTICA
	af_check(field_activities["winter_over"] && field_activities["ice_core"], "winter-over and deep cores are field activities")
	map.ID = old_id

/proc/af_programme_checks()
	if (!research_nodes || !research_nodes.len)
		build_research_tree()
	var/datum/research_node/P = get_research_node("polar_programme")
	var/datum/research_node/NT = get_research_node("nuclear_thermal")
	af_check(P && ("life_support" in P.prereqs) && ("local_resources" in P.prereqs), "the programme follows Life Support and Local Resources")
	af_check(NT && ("polar_programme" in NT.prereqs) && ("nuclear_power" in NT.prereqs), "Nuclear Thermal Propulsion follows the programme and Nuclear Power")
	af_check(is_big_science("polar_programme") && big_science_nodes["polar_programme"][2] == "polar_station", "the programme is big science at a polar station")
	af_check(research_facility_required("polar_programme") && !research_facility_required("rocketry"), "only the programme has no fallback without its facility")
	var/obj/structure/polar_station/S = new(locate(60, 2, 1))
	af_check(!research_facility_working(S), "an idle station is no facility")
	af_check(research_facility_working(new /obj/structure/optable(locate(61, 2, 1))), "other facilities count as before")
	var/shares = 0
	for (var/id in field_experiments)
		var/list/E = field_experiments[id]
		if (E[1] == "polar_programme")
			shares += E[4]
	af_check(abs(shares - 0.7) < 0.001, "the programme's field work adds up to 0.7 of it ([shares])")

	// The nuclear thermal engine.
	var/list/Npiece = rocket_plan_pieces()["N"]
	af_check(Npiece && Npiece["age"] == 9 && Npiece["ve"] > 2 * rocket_plan_pieces()["V"]["ve"], "a nuclear engine is a 2026 piece, over twice a vacuum engine's efficiency")
	af_check(rocket_engine_key("N") && rocket_engine_key("E") && !rocket_engine_key("T"), "engine keys")
	af_check(rocket_plan_piece_costs("N")["iridium"] == 2, "a nuclear engine takes 2 iridium")
	af_check(rocket_works_stock_types()["iridium"] == /obj/item/stack/iridium, "the rocket works stock iridium")
	af_check(rocket_piece_node("N") == "nuclear_thermal" && isnull(rocket_piece_node("V")), "only the nuclear engine needs its subject")
	var/datum/rocket_plan/chem = rocket_plan_make("chem", "a", 0, "EETTTDVTTTTDVTTGQ")
	var/datum/rocket_plan/nuke = rocket_plan_make("nuke", "a", 0, "EETTTDNTTTTDVTTGQ")
	af_check(chem && nuke, "both rockets read")
	var/old_age = map.ordinal_age
	map.ordinal_age = 9
	af_check(nuke && !nuke.problems().len, "a nuclear upper stage is a valid design in 2026 ([nuke ? jointext(nuke.problems(), "; ") : "unread"])")
	af_check(nuke.total_dv() > chem.total_dv(), "and gives more delta-v ([round(nuke.total_dv(), 0.1)] vs [round(chem.total_dv(), 0.1)])")
	map.ordinal_age = 8
	af_check(nuke.problems().len, "it cannot be built before 2026")
	map.ordinal_age = old_age
	af_check(!isnull(rocket_plan_from_code(nuke.to_code())), "its design code reads back")

// Closed-loop Habitats and Long-duration Crews (code/modules/space/long_stays.dm).
/proc/af_long_stay_checks()
	if (!research_nodes || !research_nodes.len)
		build_research_tree()
	var/datum/research_node/CL = get_research_node("closed_loop_habitats")
	var/datum/research_node/LD = get_research_node("long_duration_crews")
	af_check(CL && CL.era_tier == 9 && ("polar_programme" in CL.prereqs), "Closed-loop Habitats is a 2026 subject after the programme")
	af_check(LD && LD.era_tier == 9 && ("polar_programme" in LD.prereqs), "Long-duration Crews is a 2026 subject after the programme")
	af_check(get_recipe_node_req("/obj/structure/life_support/oxygen_reclaimer/sabatier") == "closed_loop_habitats" && get_recipe_node_req("/obj/structure/life_support/scrubber/swing_bed") == "closed_loop_habitats" && get_recipe_node_req("/obj/structure/life_support/water_recycler/closed_loop") == "closed_loop_habitats", "the three machines need Closed-loop Habitats")

	// The Sabatier reactor returns nearly all the CO2 it scrubs; the reclaimer half.
	var/datum/habitat_ledger/L1 = new(100)
	var/datum/habitat_ledger/L2 = new(100)
	L1.co2 = 200
	L2.co2 = 200
	var/obj/structure/life_support/oxygen_reclaimer/af_test/R = new(locate(2, 60, 1))
	var/obj/structure/life_support/oxygen_reclaimer/sabatier/af_test/SB = new(locate(3, 60, 1))
	af_check(R.work(L1, 10) && SB.work(L2, 10), "both reclaim while powered")
	af_check(abs(L1.oxygen - 0.5) < 0.001 && abs(L2.oxygen - 0.9) < 0.001, "a Sabatier reactor returns 90% as oxygen, a reclaimer 50% ([L1.oxygen], [L2.oxygen])")

	// The swing-bed scrubber never wears its sorbent.
	var/obj/structure/life_support/scrubber/plain = new(locate(4, 60, 1))
	var/obj/structure/life_support/scrubber/swing_bed/SW = new(locate(5, 60, 1))
	af_check(SW.regenerates && !plain.regenerates, "only the swing-bed scrubber regenerates")
	af_check(orbit_sorbent_ready(SW), "a swing-bed scrubber is always ready")
	orbit_sorbent_use(SW, 5000)
	af_check(SW.sorbent == 100, "its bed never wears")

	// The closed-loop water processor reclaims twice as much into twice the tank.
	var/obj/structure/life_support/water_recycler/W1 = new(locate(6, 60, 1))
	var/obj/structure/life_support/water_recycler/closed_loop/W2 = new(locate(7, 60, 1))
	af_check(W2.reclaim_per_second == 2 * W1.reclaim_per_second && W2.reclaim_capacity == 2 * W1.reclaim_capacity, "a closed-loop processor reclaims twice as much into twice the tank")

	// Long-duration crews.
	var/old_persistence = map.persistence
	var/old_books = map.recipe_books
	var/old_book_research = map.book_research
	map.persistence = TRUE
	map.recipe_books = TRUE
	map.book_research = TRUE
	var/mob/living/human/af_crew/H = new(locate(8, 60, 1))
	H.stat = CONSCIOUS
	H.known_recipe_nodes = list()
	af_check(!H.long_duration_crew() && H.barren_flare_dose(1) == 1, "an untrained person takes the full flare dose")
	H.known_recipe_nodes = list("long_duration_crews")
	af_check(!H.long_duration_crew(), "training alone is not enough on a book-research world")
	H.field_work = list("winter_over" = 1)
	af_check(H.long_duration_crew(), "training and a winter-over make a long-duration crew member")
	af_check(H.barren_flare_dose(1) == 0.5, "they take half a flare's dose")
	af_check(H.suit_heater_drain(2) == 1, "their suit heater lasts twice as long")
	af_check(H.suit_unheated_insulation(30) == 40, "an unheated suit keeps them 10 C warmer")
	H.known_recipe_nodes = list()
	af_check(!H.long_duration_crew(), "a winter-over without the training gives nothing")
	map.persistence = old_persistence
	map.recipe_books = old_books
	map.book_research = old_book_research
