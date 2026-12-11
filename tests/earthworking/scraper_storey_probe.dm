// Native slip scraper regression for ground level and a shared-grid loft.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/rocky
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/earthworking_probe
	terrain_height_file = "earthworking_fixture.txt"
/obj/map_metadata/earthworking_probe/New()
	map = src

var/earthworking_failures = 0
var/earthworking_runtime_error = FALSE
/proc/earthworking_check(condition, label)
	if (!condition)
		earthworking_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	earthworking_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		// The runner copies only config/; carry the heights in the resource file.
		fdel("earthworking_fixture.txt")
		text2file(file2text('tests/terrain_height/fixture.txt'), "earthworking_fixture.txt")
		new /obj/map_metadata/earthworking_probe
		earthworking_probe_run()
	catch(var/exception/e)
		earthworking_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = earthworking_failures, "runtime_error" = earthworking_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/earthworking_dirt(x1, y1, x2, y2)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		T.ChangeTurf(/turf/floor/dirt)

/proc/earthworking_probe_run()
	earthworking_dirt(5, 8, 9, 12)
	var/turf/site = locate(7, 10, 1)
	var/obj/structure/closet/crate/cart/slip_scraper/S = new(site)
	var/mob/living/simple_animal/horse/H = new(locate(8, 10, 1))
	S.hitched_to = H
	S.set_dir(EAST)
	var/before = terrain_height_at(site)
	S.storey_fitting_put(1)
	earthworking_check(storey_of(S) == 1, "scraper is on shared-grid floor 1")
	earthworking_check(S.scrape(EAST) == 0 && !S.loads && terrain_height_at(site) == before, "upper scraper cannot cut dirt on the ground below")
	S.loads = 2
	earthworking_check(S.tip_load() == 0 && S.loads == 2 && terrain_height_at(site) == before && !(locate(/obj/item/weapon/barrier) in site), "upper scraper retains its load without raising or dumping onto the ground below")
	S.storey_fitting_put(0)
	S.loads = 0
	earthworking_check(S.scrape(EAST) == 3 && S.loads == 3 && terrain_height_at(site) == before - 1, "ground scraper still cuts its three-tile swath")
	earthworking_check(S.tip_load() == 3 && !S.loads && terrain_height_at(locate(7, 10, 1)) == before, "ground scraper still tips three loads to restore the swath")
