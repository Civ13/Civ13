// Run with tests/ecology_spawning/run_linux.py . tests/ocean_maps/cruise_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 48
	maxy = 48
	maxz = 1
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/nomads/ocean
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/nomads/ocean/cruise_probe/New()
	return

/obj/map_metadata/cruise_land/New()
	return

// Observe the unwatched scheduler's calls without moving the test fixtures.
/datum/craft/ocean_cruise_probe
	var/hops = 0

/datum/craft/ocean_cruise_probe/sail_hop()
	hops++
	return TRUE

var/cruise_failures = 0
var/cruise_runtime = FALSE

/proc/cruise_check(ok, label)
	if (!ok)
		cruise_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	cruise_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		cruise_checks()
	catch(var/exception/e)
		cruise_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = cruise_failures, "runtime_error" = cruise_runtime)), "result.json")
	del(world)

/proc/cruise_checks()
	map = new /obj/map_metadata/nomads/ocean/cruise_probe
	var/obj/map_metadata/sea = map
	var/datum/craft_body/built/B = new
	B.z = 1
	B.px = 22
	B.py = 22
	B.set_offsets(list(list(0, 0), list(1, 0), list(2, 0)))
	var/datum/craft/ocean_cruise_probe/C = new(B)
	C.speed = VESSEL_SPEED_FULL
	C.anchored = FALSE
	var/base = C.sail_interval()
	cruise_check(base == 50 && C.ocean_sail_interval(base) == 10 && C.sail_tiles() == 1, "clear water at Full Ahead is one second per tile, not a longer hop")
	C.speed = VESSEL_SPEED_HALF
	cruise_check(C.ocean_sail_interval(C.sail_interval()) == C.sail_interval() / 5 && C.speed == VESSEL_SPEED_HALF, "cruise preserves the slower telegraph step")
	C.speed = VESSEL_SPEED_FULL
	var/turf/T = locate(32, 22, 1)
	T.ChangeTurf(/turf/floor/beach/water/deep/saltwater/breakers, FALSE, FALSE)
	// The hazard is eight from the bow but ten from the pivot.
	B.ocean_clear_until = 0
	cruise_check(C.ocean_sail_interval(base) == base, "breakers at the bow disable cruise before contact")
	T = locate(32, 22, 1)
	T.ChangeTurf(/turf/floor/beach/water/ice/salty, FALSE, FALSE)
	B.ocean_clear_until = 0
	cruise_check(C.ocean_sail_interval(base) == base, "pack ice disables cruise")
	T = locate(32, 22, 1)
	T.ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
	B.ocean_clear_until = 0
	cruise_check(C.ocean_sail_interval(base) == base, "shoals disable cruise")
	T = locate(32, 22, 1)
	T.ChangeTurf(/turf/floor/beach/sand, FALSE, FALSE)
	B.ocean_clear_until = 0
	cruise_check(C.ocean_sail_interval(base) == base, "land disables cruise")
	T = locate(32, 22, 1)
	T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	B.px = 9
	cruise_check(C.ocean_sail_interval(base) == base, "crossing approach stays at normal pace")
	B.px = 22
	cruise_check(C.ocean_sail_interval(base) == 10, "moving away invalidates a slow approach result")
	var/datum/weather_system/S = new
	S.origin_x = 24
	S.origin_y = 22
	S.origin_time = world.time
	S.born = world.time - 700
	S.radius_x = 1
	S.radius_y = 1
	weather_systems += S
	weather_storm_count = 1
	cruise_check(!S.strength_at(22, 22) && C.ocean_sail_interval(base) == base, "a storm over the bow but not the pivot cancels a cached clear-water bonus")
	// Reckoned for a leg of a line, the pace is that of the place, not of where she lies (naval/course_reckoning.dm).
	var/turf/calm = locate(23, 34, 1)
	cruise_check(C.ocean_sail_interval(base, calm) == 10 && C.ocean_sail_interval(base, C.centre()) == base, "in a storm here, she is still reckoned at the open sea's pace beyond it")
	var/list/paces = C.course_paces(list(0, 0), VESSEL_SPEED_SLOW, list(C.centre(), calm))
	cruise_check(paces[1] > 0 && abs(paces[2] / paces[1] - 5) < 0.01, "each leg of a line has the pace of its own place ([json_encode(paces)])")
	cruise_check(C.ocean_sail_interval(base, locate(23, 4, 1)) == base, "a place close to the edge of the map is slow")
	C.offset_tick()
	var/slow_credit = C.offset_tile_progress
	cruise_check(slow_credit > 0 && abs(slow_credit - C.offset_period() / base) < 0.0001 && !C.hops, "unwatched ship accrues only normal distance during a storm")
	S.origin_x = 40
	cruise_check(C.ocean_sail_interval(base) == 10, "a storm elsewhere does not slow this ship")
	C.offset_tick()
	cruise_check(abs(C.offset_tile_progress - slow_credit - CEILING(C.offset_period(), world.tick_lag) / 10) < 0.0001 && !C.hops, "leaving a storm only speeds up subsequent progress")
	S.origin_x = 24
	C.offset_tick()
	cruise_check(abs(C.offset_tile_progress - slow_credit * 2 - CEILING(C.offset_period(), world.tick_lag) / 10) < 0.0001 && !C.hops, "entering a storm slows an already moving ship")
	S.origin_x = 40
	for (var/i = 1 to 30)
		var/old_hops = C.hops
		C.offset_tick()
		cruise_check(C.hops - old_hops <= 1, "at most one hop per pulse")
		if (C.hops)
			break
	cruise_check(C.hops == 1, "clear-water cadence completes a hop")
	map = new /obj/map_metadata/cruise_land
	cruise_check(C.ocean_sail_interval(base) == base, "continent waters are unchanged")
	map = sea
	var/datum/craft_body/built/air/A = new
	A.z = 1
	A.px = 22
	A.py = 22
	A.set_offsets(list(list(0, 0)))
	var/datum/craft/airship = new(A)
	cruise_check(airship.ocean_sail_interval(base) == base, "airships are excluded")
