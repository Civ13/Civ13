// Production performance benchmark for Eco-style off-world population
// simulation and on-demand proximity loading/unloading (AC5).
/world
	hub = ""
	hub_password = ""
	maxx = 160
	maxy = 160
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/eco_perf_ow/New()
	return
/mob/living/simple_animal/deer/eco_perf_ow/New()
	deer_count |= src
	mob_list |= src
	register_living_mob(src)
/mob/living/simple_animal/sheep/eco_perf_ow/New()
	mob_list |= src
	register_living_mob(src)
/mob/living/simple_animal/hostile/wolf/eco_perf_ow/New()
	wolf_count |= src
	mob_list |= src
	register_living_mob(src)

var/eco_perf_failures = 0
var/eco_perf_runtime = FALSE
/proc/eco_perf_check(condition, label)
	if (!condition)
		eco_perf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	eco_perf_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	var/list/report = list()
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		processes.garbage = new
		processes.garbage.setup()
		map = new /obj/map_metadata/eco_perf_ow
		map.ecology_wildlife = TRUE
		map.ecology_on_demand = TRUE
		map.ecology_wildlife_cap = 450

		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

		var/list/visitor_sets = list(
			list(locate(80, 80, 1)),
			list(locate(20, 20, 1), locate(140, 20, 1), locate(20, 140, 1), locate(140, 140, 1), locate(80, 80, 1)),
		)
		var/list/sim_ms_by_zones = list()
		for (var/z_count in list(100, 400, 1000, 2500))
			for (var/list/vset in visitor_sets)
				var/key = "[z_count]z_[vset.len]v"
				var/list/row = eco_perf_bench(z_count, vset)
				report[key] = row
				if (vset.len == 1)
					sim_ms_by_zones["[z_count]"] = row["sim_ms_per_cycle"]

		var/sim_400 = sim_ms_by_zones["400"]
		var/sim_2500 = sim_ms_by_zones["2500"]
		// Decisecond clock quantization means very fast batches (< 2.5 ms/cycle) can
		// read 0..2.5 ms/cycle; allow a 25 ms floor alongside 3x flat scaling.
		eco_perf_check(sim_2500 <= max(25, sim_400 * 3), "off-world sim scales flatly O(ECO_SIM_ZONE_BATCH) from 400 to 2500 zones (400=[sim_400] ms/cycle, 2500=[sim_2500] ms/cycle)")
	catch(var/exception/e)
		eco_perf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = eco_perf_failures, "runtime_error" = eco_perf_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build, "report" = report)), "result.json")
	del(world)

/proc/eco_perf_seed_zones(datum/eco_population_sim/sim, list/sp_list, zone_count)
	sim.sync_species_table(sp_list)
	var/cols = 50
	for (var/i = 1, i <= zone_count, i++)
		var/zx = ((i - 1) % cols) + 1
		var/zy = round((i - 1) / cols) + 1
		var/datum/eco_zone_state/Z = new /datum/eco_zone_state(1, zx, zy, world.time)
		Z.dominant_climate = "temperate"
		Z.habitat_tiles = 1024
		Z.eligible_species = list("deer", "sheep", "wolf")
		Z.capacity["deer"] = 12
		Z.capacity["sheep"] = 10
		Z.capacity["wolf"] = 4
		Z.offworld["deer"] = 8
		Z.offworld["sheep"] = 6
		Z.offworld["wolf"] = 2
		sim.register_zone(Z)
	sim.recompute_global_totals()

/proc/eco_perf_bench(zone_count, list/visitors)
	for (var/mob/living/simple_animal/M in living_mob_list.Copy())
		qdel(M)
	deer_count = list()
	wolf_count = list()

	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_perf_ow), 500, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 500, 2, 3)
	var/datum/ecology_species/sheep = new("sheep", list(/mob/living/simple_animal/sheep/eco_perf_ow), 500, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 500, 2, 3)
	var/datum/ecology_species/wolf = new("wolf", list(/mob/living/simple_animal/hostile/wolf/eco_perf_ow), 200, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 200, 1, 2)
	E.species = list(deer, sheep, wolf)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/eco_population_sim/sim = new
	sim.synced_indexed_at = E.indexed_at
	eco_perf_seed_zones(sim, E.species, zone_count)

	var/rounds = 40
	var/zones_processed_total = 0
	var/sim_now = world.time
	var/sim_start_tod = world.timeofday
	var/sim_start_rt = world.realtime
	for (var/r = 1, r <= rounds, r++)
		sim_now += ECO_SIM_INTERVAL
		zones_processed_total += sim.step_slice(sim_now)
	var/sim_elapsed_ms = wall_clock_elapsed(sim_start_tod, sim_start_rt, world.timeofday, world.realtime) * 100
	var/sim_ms_per_cycle = sim_elapsed_ms / rounds
	var/zones_processed_per_cycle = zones_processed_total / rounds

	var/datum/on_demand_population/land_wildlife/P = new
	P.adopted = TRUE
	P.sim = sim
	P.loaded_animals = list()

	var/reach_total = 0
	var/max_living = 0
	var/lu_start_tod = world.timeofday
	var/lu_start_rt = world.realtime
	for (var/r = 1, r <= rounds, r++)
		// Trigger periodic reachability evaluations on a loaded animal every 10 cycles.
		if ((r % 10) == 0 && P.loaded_animals.len)
			var/mob/living/simple_animal/probe_mob = P.loaded_animals[1]
			if (istype(probe_mob))
				probe_mob.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
		P.cycle(visitors)
		reach_total += P.reach_checks_run
		if (living_mob_list.len > max_living)
			max_living = living_mob_list.len
	var/lu_elapsed_ms = wall_clock_elapsed(lu_start_tod, lu_start_rt, world.timeofday, world.realtime) * 100
	var/load_unload_ms_per_cycle = lu_elapsed_ms / rounds

	var/expected_zones = min(zone_count, ECO_SIM_ZONE_BATCH)
	eco_perf_check(zones_processed_per_cycle == expected_zones, "[zone_count]z/[visitors.len]v processes [zones_processed_per_cycle] == [expected_zones] zones/cycle")
	eco_perf_check(max_living <= visitors.len * P.local_share, "[zone_count]z/[visitors.len]v living_mob_list.len bounded ([max_living] <= [visitors.len * P.local_share])")
	eco_perf_check(load_unload_ms_per_cycle <= 100, "[zone_count]z/[visitors.len]v load/unload cycle time bounded ([load_unload_ms_per_cycle] ms/cycle)")

	world.log << "ECO_PERF zones=[zone_count] visitors=[visitors.len] sim_ms_per_cycle=[sim_ms_per_cycle] load_unload_ms_per_cycle=[load_unload_ms_per_cycle] zones_processed_per_cycle=[zones_processed_per_cycle] reach_checks_run=[reach_total] max_living=[max_living]"

	P.cycle(list())
	qdel(P)
	E.stop()
	ecology_spawner = null
	for (var/mob/living/simple_animal/M in living_mob_list.Copy())
		qdel(M)
	return list(
		"zones" = zone_count,
		"visitors" = visitors.len,
		"sim_ms_per_cycle" = sim_ms_per_cycle,
		"load_unload_ms_per_cycle" = load_unload_ms_per_cycle,
		"reach_checks_run" = reach_total,
		"zones_processed_per_cycle" = zones_processed_per_cycle,
		"living_mob_list_len" = max_living,
	)
