// Run: python3 tests/ecology_spawning/run_linux.py . tests/farmers_almanac/shelter_probe.dm 240
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 4
	maxy = 3
	maxz = 1
	turf = /turf/floor/plating
	area = /area/caribbean/almanac_shelter_fixture

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/area/caribbean/almanac_shelter_fixture
	location = AREA_OUTSIDE
	climate = "temperate"

/obj/roof/almanac_shelter_fixture/New()
	// Keep the tile in its outdoor weather area; only add overhead cover.
	return

var/almanac_shelter_checks = 0
var/almanac_shelter_runtime_error = FALSE

/proc/almanac_shelter_check(condition, label)
	almanac_shelter_checks++
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

/world/Error(exception/e)
	almanac_shelter_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	var/failures = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		season = SEASON_SPRING
		// The fixture isolates weather presentation, not crop enumeration.
		farmers_almanac_seed_cache = list()
		farmers_almanac_harvest_cache = list()
		var/turf/open = locate(1, 2, 1)
		var/turf/roofed = locate(2, 2, 1)
		var/turf/lean_to = locate(3, 2, 1)
		var/area/caribbean/almanac_shelter_fixture/A = open.loc
		A.contents += roofed
		A.contents += lean_to
		A.weather = WEATHER_WET
		A.icon_state = "rain2"
		var/obj/item/weapon/farmers_almanac/B = new(open)
		var/list/exposed = B.almanac_data(A, 15, open)
		var/exposed_text = B.almanac_text(A, 15, open)
		almanac_shelter_check(exposed["sky"] == "rain" && exposed["outlook"] && findtext(exposed_text, "Sky: <b>rain</b>") && findtext(exposed_text, "Outlook:"), "open yard still shows the rain and outlook in both readers")
		var/obj/roof/R = new /obj/roof/almanac_shelter_fixture(roofed)
		var/obj/structure/lean_to/C = new(lean_to)
		for (var/turf/site in list(roofed, lean_to))
			var/list/covered = B.almanac_data(A, 15, site)
			var/covered_text = B.almanac_text(A, 15, site)
			almanac_shelter_check(covered["sky"] == "Sheltered" && isnull(covered["outlook"]), "modern reader recognizes overhead cover at [site.x]")
			almanac_shelter_check(findtext(covered_text, "Sky: <b>sheltered</b>") && !findtext(covered_text, "Outlook:"), "classic reader recognizes overhead cover at [site.x]")
		// The synthetic roof skipped normal room-area creation; remove it from
		// this tile without invoking ordinary roof area teardown.
		R.loc = null
		qdel(C)
		for (var/turf/site in list(roofed, lean_to))
			var/list/uncovered = B.almanac_data(A, 15, site)
			almanac_shelter_check(uncovered["sky"] == "rain" && uncovered["outlook"], "removing shelter restores the current rain and outlook at [site.x]")
	catch(var/exception/e)
		failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = almanac_shelter_checks, "failures" = failures, "runtime_error" = almanac_shelter_runtime_error)), "result.json")
	del(world)
