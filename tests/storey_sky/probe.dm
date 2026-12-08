// Native probe: weather on a loft open to the sky and under it
// (storey_covered in loft_storeys.dm, weather_sample, rain_on_mob, get_temp).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_sky/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean/sky_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/area/caribbean/sky_probe
	location = AREA_OUTSIDE
	climate = "temperate"
/obj/map_metadata/sky_probe/New()
	return
/mob/living/human/sky_fixture/New()
	return
/mob/living/human/sky_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/sky_fixture/update_icons()
	return
/mob/living/human/sky_fixture/regenerate_icons()
	return
var/sky_failures = 0
var/sky_runtime_error = FALSE
/proc/sky_check(condition, label)
	if (!condition)
		sky_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sky_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/sky_probe
		sky_checks()
	catch(var/exception/e)
		sky_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sky_failures, "runtime_error" = sky_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sky_checks()
	var/turf/T = locate(5, 4, 1)
	var/area/caribbean/A = T.loc
	A.weather = WEATHER_WET
	A.icon_state = "rain2"
	A.weather_intensity = 2
	var/mob/living/human/sky_fixture/below = new(T)
	var/mob/living/human/sky_fixture/up = new(T)
	var/mob/living/human/sky_fixture/away = new(locate(2, 2, 1))
	sky_check(weather_at(below) == WEATHER_WET && below.rain_on_mob() == 2, "no loft: rain falls on the room")
	var/obj/structure/loft/L = new(T)
	up.loft_floor = L
	sky_check(storey_covered(below) && !storey_covered(up) && !storey_covered(away), "loft floor covers only the storey under it")
	sky_check(weather_at(below) == WEATHER_NONE && !weather_look_at(below) && below.rain_on_mob() == 0, "under a loft open to the sky: dry")
	sky_check(weather_at(up) == WEATHER_WET && up.rain_on_mob() == 2, "up on a loft open to the sky: rained on")
	// The tile cache must not leak the covered answer to the loft, nor the reverse.
	weather_at(up)
	sky_check(weather_at(below) == WEATHER_NONE, "cache: below still dry after asking up")
	sky_check(weather_at(up) == WEATHER_WET, "cache: up still wet after asking below")
	sky_check(weather_at(T) == WEATHER_WET && weather_at(away) == WEATHER_WET, "the ground itself and the open tiles keep the weather")
	var/obj/structure/loft/C = new(T)
	C.storey = -1
	var/mob/living/human/sky_fixture/crawl = new(T)
	crawl.loft_floor = C
	sky_check(storey_covered(crawl) && crawl.rain_on_mob() == 0, "crawlspace is covered")
