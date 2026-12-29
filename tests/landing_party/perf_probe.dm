// Performance benchmarks and regression assertions for Sol Zero hot paths
// (Mars ice exposure, single-storey compartment flush, 6-crew Kettle lander_deck ticks,
// rocky descent_spot search, 10x10 breached hall room_leaks, and overflow negative caching).
// Run via:
//   tests/resource_extraction/run.ps1 -ByondBin <dir> -Probe tests/landing_party/perf_probe.dm
//   python3 tests/ecology_spawning/run_linux.py . tests/landing_party/perf_probe.dm 400
#include "../../maps/landing_party/landing_party.dmm"
/world
	hub = ""
	hub_password = ""
	turf = /turf/floor/dirt/dust/regolith
	area = /area/caribbean/nomads/barren
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/perf_failures = 0
var/perf_runtimes = 0

/world/Error(exception/e)
	perf_runtimes++
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/perf_check(condition, label)
	if (!condition)
		perf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/mob/living/human/perf_probe/Life()
	return

/proc/perf_put_piece(path, x, y)
	var/obj/item/stack/printed/P = new path(null, 1)
	var/atom/made = P.place_on(locate(x, y, 1))
	if (!QDELETED(P))
		qdel(P)
	return made

/// Measures elapsed tick milliseconds for the calling block, anchored after a fresh tick.
/proc/perf_elapsed_ms(start_usage)
	return max(0, (world.tick_usage - start_usage) * world.tick_lag)

/// (a) 100x outside_exposure_step + outside_temperature_c on Mars polar ice (must stay O(1), never flood 4096 tiles).
/proc/perf_bench_mars_ice(list/metrics)
	var/turf/floor/beach/water/ice/ice = null
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		if (istype(T, /turf/floor/beach/water/ice))
			ice = T
			break
	perf_check(istype(ice), "located a real Mars polar ice turf on landing_party.dmm")
	if (!ice)
		return
	perf_check(ice.barren_open_ground() && ice.compartment_vacuum(), "Mars ice reports barren_open_ground and compartment_vacuum")
	perf_check(!ice.outside_air_breathable() && ice.outside_ambient_c() == barren_ambient_c(), "Mars ice is unbreathable and at barren ambient cold")
	perf_check(isnull(compartment_at(ice, 0)), "Mars ice allocates no compartment")

	var/mob/living/human/perf_probe/H = new(ice)
	H.lander_outfit()
	H.forceMove(ice)
	sleep(1)
	var/u0 = world.tick_usage
	for (var/i in 1 to 100)
		var/temp_c = H.outside_temperature_c(ice)
		if (isnull(temp_c))
			perf_check(FALSE, "Mars ice returned null outside_temperature_c on iteration [i]")
			break
		H.outside_exposure_step(ice)
	var/ms = perf_elapsed_ms(u0)
	metrics["mars_ice_100x_exposure_ms"] = ms
	perf_check(ms < 150, "100x Mars ice outside_exposure_step + outside_temperature_c completes under 150 ms ([ms] ms)")
	qdel(H)

/// (b) 50x printed hatch open/close single-storey compartment_flush.
/proc/perf_bench_hatch_flush(list/metrics)
	var/bx = 40
	var/by = 40
	for (var/turf/T in block(locate(bx - 1, by - 1, 1), locate(bx + 5, by + 5, 1)))
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)
		for (var/obj/O in T)
			if (istype(O, /obj/structure) || istype(O, /obj/item) || istype(O, /obj/roof))
				qdel(O)
	for (var/x in bx + 1 to bx + 3)
		for (var/y in by + 1 to by + 3)
			perf_put_piece(/obj/item/stack/printed/floor, x, y)
	for (var/n in by + 1 to by + 3)
		perf_put_piece(/obj/item/stack/printed/wall, bx, n)
		perf_put_piece(/obj/item/stack/printed/wall, bx + 4, n)
	for (var/x in bx + 1 to bx + 3)
		perf_put_piece(/obj/item/stack/printed/wall, x, by + 4)
	perf_put_piece(/obj/item/stack/printed/wall, bx + 1, by)
	perf_put_piece(/obj/item/stack/printed/wall, bx + 3, by)
	var/obj/structure/simple_door/habitat_hatch/printed/H = perf_put_piece(/obj/item/stack/printed/hatch, bx + 2, by)
	for (var/x in bx + 1 to bx + 3)
		for (var/y in by + 1 to by + 3)
			perf_put_piece(/obj/item/stack/printed/roof, x, y)
	compartment_flush()
	var/turf/mid = locate(bx + 2, by + 2, 1)
	var/datum/compartment/R = compartment_at(mid, 0)
	perf_check(istype(H) && istype(R) && !R.breaches && R.turfs.len == 9, "3x3 printed room built cleanly for hatch flush benchmark")
	if (!H || !R)
		return
	var/turf/ht = get_turf(H)
	sleep(1)
	var/u0 = world.tick_usage
	for (var/i in 1 to 50)
		H.density = FALSE
		H.state = TRUE
		power_point_barrier_changed(ht, 0)
		compartment_flush()
		H.density = TRUE
		H.state = FALSE
		power_point_barrier_changed(ht, 0)
		compartment_flush()
	var/ms = perf_elapsed_ms(u0)
	metrics["hatch_flush_50x_cycles_ms"] = ms
	R = compartment_at(mid, 0)
	perf_check(istype(R) && !R.breaches && R.turfs.len == 9, "room remains sealed after 50 hatch flush cycles")
	perf_check(ms < 300, "50x hatch open/close single-storey compartment_flush completes under 300 ms ([ms] ms)")

/// (c) 6-crew Kettle lander_deck life ticks (outside_temperature_c + outside_exposure_step).
/proc/perf_bench_kettle_deck(list/metrics)
	var/kx = 70
	var/ky = 70
	for (var/turf/T in block(locate(kx - 4, ky - 4, 1), locate(kx + 4, ky + 4, 1)))
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)
		for (var/obj/O in T)
			if (istype(O, /obj/structure) || istype(O, /obj/item) || istype(O, /obj/roof))
				qdel(O)
	var/obj/structure/landed_lander/kettle/K = new(locate(kx, ky, 1))
	K.lander_id = "perf-kettle"
	K.ascent_ready = 1
	K.deploy()
	var/list/crew = list()
	var/list/spots = list(
		locate(kx - 1, ky - 1, 1), locate(kx, ky - 1, 1), locate(kx + 1, ky - 1, 1),
		locate(kx - 1, ky + 1, 1), locate(kx, ky + 1, 1), locate(kx + 1, ky + 1, 1))
	for (var/i in 1 to 6)
		var/mob/living/human/perf_probe/P = new(spots[i])
		P.forceMove(spots[i])
		crew += P
	sleep(1)
	var/u0 = world.tick_usage
	var/unbreathable = 0
	for (var/step in 1 to 20)
		var/datum/habitat_ledger/cab = K.cabin()
		cab.settled_at -= 20
		for (var/mob/living/human/P in crew)
			var/turf/T = get_turf(P)
			P.outside_temperature_c(T)
			if (P.outside_exposure_step(T))
				unbreathable++
	var/ms = perf_elapsed_ms(u0)
	metrics["kettle_6crew_20ticks_ms"] = ms
	perf_check(!unbreathable, "all 6 crew stay breathable on Kettle deck across 20 life ticks ([unbreathable] unbreathable)")
	perf_check(ms < 250, "6-crew Kettle lander_deck 20-tick exposure benchmark completes under 250 ms ([ms] ms)")
	for (var/mob/living/human/P in crew)
		qdel(P)
	K.spend()

/// (d) descent_spot() on rocky terrain.
/proc/perf_bench_descent_spot(list/metrics)
	var/turf/rocky = null
	for (var/turf/T in block(locate(60, 60, 1), locate(260, 260, 1)))
		if (descent_ground(T) == DESCENT_GROUND_ROCKS)
			rocky = T
			break
	perf_check(istype(rocky), "located a rocky turf on landing_party.dmm")
	if (!rocky)
		return
	sleep(1)
	var/u0 = world.tick_usage
	var/ok = 0
	for (var/i in 1 to 10)
		var/turf/spot = descent_spot(rocky)
		if (spot && get_dist(spot, rocky) <= 16 && space_deck_clear(spot.x, spot.y, spot.z, 3))
			ok++
	var/ms = perf_elapsed_ms(u0)
	metrics["descent_spot_10x_rocky_ms"] = ms
	perf_check(ok == 10, "descent_spot found clear ground near rocks on all 10 runs ([ok]/10)")
	perf_check(ms < 350, "10x descent_spot on rocky terrain completes under 350 ms ([ms] ms)")

/// (e) room_leaks() on a 10x10 breached printed hall (20+ open perimeter breaches).
/proc/perf_bench_room_leaks(list/metrics)
	var/hx = 100
	var/hy = 40
	for (var/turf/T in block(locate(hx - 2, hy - 2, 1), locate(hx + 12, hy + 12, 1)))
		T.ChangeTurf(/turf/floor/dirt/dust/regolith, FALSE, FALSE)
		for (var/obj/O in T)
			if (istype(O, /obj/structure) || istype(O, /obj/item) || istype(O, /obj/roof))
				qdel(O)
	for (var/x in hx to hx + 9)
		for (var/y in hy to hy + 9)
			perf_put_piece(/obj/item/stack/printed/floor, x, y)
	// Place partial perimeter walls (every second tile) so roofs are supported and 20+ perimeter gaps stay breached.
	for (var/x in hx to hx + 9)
		if (x % 2 == 0)
			perf_put_piece(/obj/item/stack/printed/wall, x, hy - 1)
			perf_put_piece(/obj/item/stack/printed/wall, x, hy + 10)
	for (var/y in hy to hy + 9)
		if (y % 2 == 0)
			perf_put_piece(/obj/item/stack/printed/wall, hx - 1, y)
			perf_put_piece(/obj/item/stack/printed/wall, hx + 10, y)
	// Add two interior columns so the center of the 10x10 hall meets roof reach (3 tiles).
	perf_put_piece(/obj/item/stack/printed/wall, hx + 4, hy + 4)
	perf_put_piece(/obj/item/stack/printed/wall, hx + 5, hy + 5)
	for (var/x in hx to hx + 9)
		for (var/y in hy to hy + 9)
			if ((x == hx + 4 && y == hy + 4) || (x == hx + 5 && y == hy + 5))
				continue
			perf_put_piece(/obj/item/stack/printed/roof, x, y)
	compartment_flush()
	var/turf/center = locate(hx + 4, hy + 5, 1)
	var/list/sample = room_leaks(center, 0)
	var/list/top_four = room_leaks(center, 0, 4)
	var/min_leaks = core_hooks().env_sim_enabled(1) ? 16 : 20
	perf_check(sample.len >= min_leaks && top_four.len == 4, "10x10 breached printed hall exposes at least [min_leaks] open perimeter leaks ([sample.len]) and bounded limit=4 returns 4 ([top_four.len])")
	// Verify nearest-first ordering across the first 4 leaks.
	var/ordered = TRUE
	var/prev_d2 = -1
	for (var/i in 1 to min(4, sample.len))
		var/turf/LT = sample[i][1]
		var/d2 = (LT.x - center.x) ** 2 + (LT.y - center.y) ** 2
		if (d2 < prev_d2)
			ordered = FALSE
		prev_d2 = d2
	perf_check(ordered, "room_leaks returns nearest breaches first")
	sleep(1)
	var/u0 = world.tick_usage
	for (var/i in 1 to 25)
		room_leaks(center, 0)
	var/ms = perf_elapsed_ms(u0)
	metrics["room_leaks_25x_10x10_ms"] = ms
	perf_check(ms < 250, "25x room_leaks on 10x10 breached printed hall completes under 250 ms ([ms] ms)")

/// (f) Overflow negative-cache check: repeated compartment_at() calls on cached overflow turf stay O(1).
/proc/perf_bench_overflow_cache(list/metrics)
	var/turf/T = locate(42, 42, 1)
	var/datum/compartment/existing = compartment_get(T, 0)
	if (existing)
		existing.dissolve()
	var/gen = compartment_topology_gen()
	T.compartment_overflow_gen = gen
	sleep(1)
	var/u0 = world.tick_usage
	var/found = 0
	for (var/i in 1 to 200)
		if (compartment_at(T, 0))
			found++
	var/ms = perf_elapsed_ms(u0)
	metrics["overflow_cache_200x_ms"] = ms
	perf_check(!found && ms < 50, "200x compartment_at on overflow-cached turf stays null and under 50 ms ([ms] ms)")
	compartment_barrier_changed(T, 0)
	perf_check(compartment_topology_gen() > gen && istype(compartment_at(T, 0), /datum/compartment), "barrier change invalidates overflow negative cache cleanly")

/proc/perf_run_checks()
	var/list/metrics = list()
	try
		perf_bench_mars_ice(metrics)
		perf_bench_hatch_flush(metrics)
		perf_bench_kettle_deck(metrics)
		perf_bench_descent_spot(metrics)
		perf_bench_room_leaks(metrics)
		perf_bench_overflow_cache(metrics)
	catch(var/exception/e)
		perf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list(
		"commit" = world.params["tested_commit"],
		"failures" = perf_failures,
		"runtime_error" = perf_runtimes > 0,
		"byond_version" = world.byond_version,
		"byond_build" = world.byond_build,
		"benchmarks" = metrics,
	)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		fcopy('maps/heights/space_landing-1.txt', "maps/heights/space_landing-1.txt")
		map = locate(/obj/map_metadata/nomads/barren/landing_party) in world
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		start_timers()
	catch(var/exception/e)
		perf_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		perf_run_checks()
