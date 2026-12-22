// Native probe for the depth of fallen snow (docs/snowfall-ground.md).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/snowfall_depth/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 96
	maxy = 64
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sd_probe/New()
	return
/area/caribbean/sd_probe
var/sd_failures = 0
var/sd_runtime_error = FALSE
/proc/sd_check(condition, label)
	if (!condition)
		sd_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sd_runtime_error = TRUE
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
		map = new /obj/map_metadata/sd_probe
		sd_checks()
	catch(var/exception/e)
		sd_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sd_failures, "runtime_error" = sd_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sd_area(climate, x1, x2)
	var/area/caribbean/sd_probe/A = new
	A.climate = climate
	A.location = AREA_OUTSIDE
	for (var/turf/T in block(locate(x1, 1, 1), locate(x2, world.maxy, 1)))
		A.contents += T
	return A

// A storm standing still over x, y at full strength.
/proc/sd_storm(x, y, severe = FALSE)
	var/datum/weather_system/S = weather_system_spawn(WEATHER_SYSTEM_STORM, severe, x, y)
	S.origin_x = x
	S.origin_y = y
	S.origin_time = world.time
	S.vel_x = 0
	S.vel_y = 0
	S.radius_x = 60
	S.radius_y = 60
	S.peak = 1
	S.born = world.time - 6000
	S.lifetime = 60000
	weather_sample_time = -1
	return S

/proc/sd_air(temp, dew)
	var/datum/weather_air_grid/G = weather_air
	for (var/i = 1, i <= G.temp.len, i++)
		G.temp[i] = temp
		G.dew[i] = dew
	weather_sample_time = -1

/proc/sd_overlays(turf/T)
	. = 0
	for (var/O in T.overlays)
		if (O:icon == 'icons/turf/snow.dmi')
			.++

/proc/sd_checks()
	season = "WINTER"
	time_of_day = "Night"
	map.winddirection = "West"
	map.windspeedvar = 1
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET, WEATHER_EXTREME)
	sd_area("tundra", 1, 96)
	for (var/turf/T in block(locate(1, 1, 1), locate(96, 64, 1)))
		T.ChangeTurf(/turf/floor/grass)
	var/turf/field = locate(48, 32, 1)
	var/turf/beyond = locate(80, 32, 1)
	weather_air_grid()
	sd_air(-15, -16)
	sd_storm(48, 32)
	sd_check(local_precipitation(field) == "snow" && get_temp(field) <= 0, "it is snowing and freezing ([local_precipitation(field)], [get_temp(field)] C)")

	// Depth builds a unit a visit, slows a walker more, and shows less ground.
	sd_check(field.snow_depth_factor() == 1, "bare ground has no snow factor")
	var/list/factors = list()
	var/list/alphas = list()
	for (var/i = 1, i <= 6, i++)
		field.snowfall_ground_check()
		if (i <= 4)
			factors += field.snow_depth_factor()
			alphas += field.weather_snow_overlay.alpha
	sd_check(field.weather_snow == 4, "snow lies up to four units deep ([field.weather_snow])")
	sd_check(factors[1] < factors[2] && factors[2] < factors[3] && factors[3] < factors[4] && factors[2] == 1, "each unit makes heavier going ([jointext(factors, ", ")])")
	sd_check(alphas[1] < alphas[2] && alphas[2] < alphas[3] && alphas[3] < alphas[4] && alphas[4] == 255, "thin snow lets the ground show ([jointext(alphas, ", ")])")
	sd_check(sd_overlays(field) == 1, "and it is one overlay however deep ([sd_overlays(field)])")
	var/digs = 0
	while (field.weather_snow > 0 && digs < 10)
		field.take_snow(field.snowfall_ground_generation, TRUE)
		digs++
	sd_check(digs == 3 && !field.has_snow_cover() && !sd_overlays(field), "three shovelfuls clear the deepest snow ([digs])")

	// A cell by a player is visited whole, then left for a while.
	snowfall_near_visits = list()
	sd_check(snowfall_near_queue_cell(2, 1, 1) && snowfall_near_queue.len == 256, "a due cell queues its 256 tiles")
	for (var/i = 1, i <= 200 && snowfall_near_queue, i++)
		snowfall_near_step()
		sleep(world.tick_lag)
	var/covered = 0
	for (var/turf/T in block(locate(33, 17, 1), locate(48, 32, 1)))
		covered += T.weather_snow
	sd_check(!snowfall_near_queue && covered == 256, "every tile of it gains one unit ([covered])")
	sd_check(!beyond.weather_snow, "tiles away from it are left to the sweep")
	sd_check(!snowfall_near_queue_cell(2, 1, 1), "it is not visited again at once")
	snowfall_near_visits["2,1,1"] = world.time
	sd_check(snowfall_near_queue_cell(2, 1, 1), "but is once its time comes")
	snowfall_near_queue = null
	sd_check(snowfall_near_queue_cell(5, 3, 1) && snowfall_near_queue.len == 256, "the last cell stops at the map's edge")
	snowfall_near_queue = null
	sd_check(!snowfall_near_next_cell(), "with nobody about no cell is due")

	// Thaw.
	season = "SUMMER"
	sd_air(20, 10)
	var/turf/thaw = locate(40, 25, 1)
	weather_sample_time = -1
	thaw.snowfall_ground_check()
	sd_check(get_temp(thaw) > 2 && !thaw.weather_snow && !sd_overlays(thaw), "it melts away when it warms ([get_temp(thaw)] C)")
	weather_systems_clear()
