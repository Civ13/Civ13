// Native checks of both Almanac views at the same upper and lower map tile.
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/almanac_shelter_probe
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/area/almanac_shelter_probe
	location = AREA_OUTSIDE
	climate = "temperate"

/obj/map_metadata/almanac_shelter_probe/New()
	map = src
	title = "Almanac test region"

/mob/living/human/almanac_shelter_probe/New()
	icon_update = FALSE

/obj/roof/almanac_shelter_probe/New()
	return

var/almanac_shelter_checks = 0
var/almanac_shelter_failures = 0
var/almanac_shelter_runtime = FALSE

/proc/almanac_shelter_check(ok, label)
	almanac_shelter_checks++
	if (!ok)
		almanac_shelter_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	almanac_shelter_runtime = TRUE
	almanac_shelter_check(FALSE, "runtime [e] [e.file]:[e.line]")

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/almanac_shelter_probe
		season = SEASON_SUMMER
		time_of_day = "Midday"
		almanac_shelter_test()
	catch(var/exception/e)
		almanac_shelter_runtime = TRUE
		almanac_shelter_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = almanac_shelter_checks, "failures" = almanac_shelter_failures, "runtime_error" = almanac_shelter_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/almanac_verify_sky(obj/item/weapon/farmers_almanac/book, mob/living/human/reader, sheltered, label)
	var/area/A = get_area(reader)
	var/list/modern = book.almanac_data(A, 20, reader)
	var/classic = book.almanac_text(A, 20, reader)
	almanac_shelter_check((modern["sky"] == "Sheltered") == sheltered && !!modern["outlook"] == !sheltered, "[label]: modern sky and outlook")
	almanac_shelter_check(!!findtext(classic, "Sky: <b>sheltered</b>") == sheltered && !!findtext(classic, "Outlook: <b>") == !sheltered, "[label]: classic sky and outlook")
	return modern

/proc/almanac_shelter_test()
	var/turf/site = locate(5, 5, 1)
	var/mob/living/human/almanac_shelter_probe/reader = new(site)
	var/obj/item/weapon/farmers_almanac/book = new
	almanac_verify_sky(book, reader, FALSE, "outdoors on bare ground")
	var/obj/structure/loft/boards = new(site)
	var/list/below = almanac_verify_sky(book, reader, TRUE, "beneath an open loft")
	reader.loft_floor = boards
	var/list/above = almanac_verify_sky(book, reader, FALSE, "on the open loft at the same coordinates")
	almanac_shelter_check(json_encode(below["crops"]) == json_encode(above["crops"]) && below["climate"] == above["climate"], "loft shelter does not change crop or climate entries")
	reader.loft_floor = null
	qdel(boards)
	var/obj/structure/lean_to/shelter = new(site)
	almanac_verify_sky(book, reader, TRUE, "beneath a lean-to")
	qdel(shelter)
	new /obj/roof/almanac_shelter_probe(site)
	almanac_verify_sky(book, reader, TRUE, "beneath a physical roof")
	reader.loc = locate(6, 5, 1)
	almanac_verify_sky(book, reader, FALSE, "out in the open again")
