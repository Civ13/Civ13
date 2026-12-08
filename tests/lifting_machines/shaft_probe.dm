// Native regression: a player closes a hoist shaft during a civilian cargo lift.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 14
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/hoist_shaft_probe/New()
	map = src

/mob/living/human/hoist_shaft_probe/New()
	icon_update = FALSE
	hand = FALSE

var/hoist_shaft_checks = 0
var/hoist_shaft_failures = 0
var/hoist_shaft_runtime = FALSE

/proc/hoist_shaft_check(result, label)
	hoist_shaft_checks++
	if (!result)
		hoist_shaft_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	hoist_shaft_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		new /obj/map_metadata/hoist_shaft_probe
		hoist_shaft_test(FALSE, 4, /obj/structure/workshop_machine/shear_legs)
		hoist_shaft_test(TRUE, 8, /obj/structure/workshop_machine/shear_legs)
		hoist_shaft_test(TRUE, 12, /obj/structure/workshop_machine/shear_legs/crane/steam/tower)
	catch(var/exception/e)
		hoist_shaft_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = hoist_shaft_checks, "failures" = hoist_shaft_failures, "runtime_error" = hoist_shaft_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/hoist_shaft_test(raising, x, kind)
	var/crane_z = raising ? 1 : 2
	var/landing_z = ispath(kind, /obj/structure/workshop_machine/shear_legs/crane/steam/tower) ? 3 : raising ? 2 : 1
	var/obj/structure/workshop_machine/shear_legs/crane = new kind(locate(x, 4, crane_z))
	var/mob/living/human/hoist_shaft_probe/H = new(locate(x, 3, crane_z))
	var/turf/source = locate(x + 1, 4, crane_z)
	var/turf/destination = locate(x, 5, landing_z)
	var/obj/item/load = new(source)
	var/shaft_x = raising ? source.x : destination.x
	var/shaft_y = raising ? source.y : destination.y
	var/shaft_z = 2
	var/turf/shaft = locate(shaft_x, shaft_y, shaft_z)
	shaft.ChangeTurf(/turf/sky/building, FALSE, FALSE)
	if (landing_z == 3)
		locate(shaft_x, shaft_y, 3).ChangeTurf(/turf/sky/building, FALSE, FALSE)
	hoist_shaft_check(crane.haul_route_valid(load, destination) && ledge_landing_clear(destination), "[crane.name] starts with an open route and a clear destination")
	spawn(1)
		locate(shaft_x, shaft_y, shaft_z).ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
	var/moved = crane.haul(H, load, destination)
	hoist_shaft_check(!moved && load.loc == source && !crane.busy, "[crane.name] stops when the [raising ? "raising" : "lowering"] shaft closes during the haul")
	if (load.loc != source)
		load.forceMove(source)
	locate(shaft_x, shaft_y, shaft_z).ChangeTurf(/turf/sky/building, FALSE, FALSE)
	hoist_shaft_check(crane.haul(H, load, destination) && load.loc == destination, "[crane.name] moves the same load after the shaft reopens")
