// Native war rocket probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/siege/war_rockets.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/rocket_probe/New()
	map = src
/mob/living/human/rocket_probe
	var/obj/item/probe_hand = null
/mob/living/human/rocket_probe/New()
	icon_update = FALSE
	return
/mob/living/human/rocket_probe/get_active_hand()
	return probe_hand
/mob/living/human/rocket_probe/get_inactive_hand()
	return null
/mob/living/human/rocket_probe/restrained()
	return FALSE
/mob/living/human/rocket_probe/put_in_hands(obj/item/W)
	return FALSE
var/rocket_p_failures = 0
var/rocket_p_runtime_error = FALSE
/proc/rocket_p_check(condition, label)
	if (!condition)
		rocket_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rocket_p_runtime_error = TRUE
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
		new /obj/map_metadata/rocket_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		rocket_p_checks()
	catch(var/exception/e)
		rocket_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rocket_p_failures, "runtime_error" = rocket_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/rocket_p_person(name, ckey, x)

/proc/rocket_p_checks()
	var/obj/structure/cannon/rocket/war_frame/F = new(locate(10, 10, 1))
	rocket_p_check(F.icon_state == "rocket_frame" && F.name == "war rocket frame", "a new frame stands empty under its own name")
	rocket_p_check(F.ammotype == /obj/item/cannon_ball/rocket/war && F.max_loaded == 1, "it takes one war rocket")
	rocket_p_check(F.maxrange == 45 && Modern_range() > 45, "it reaches less far than modern rocket artillery")
	var/obj/item/cannon_ball/rocket/war/R = new(F)
	F.loaded += R
	F.refresh_frame()
	rocket_p_check(F.icon_state == "rocket_frame_loaded", "a loaded frame shows its rocket")
	F.loaded -= R
	qdel(R)
	F.rocket_launched()
	rocket_p_check(F.icon_state == "rocket_frame", "after the rocket leaves the frame shows empty")
	rocket_p_check(!limberable_gun(F), "a rocket frame does not go on a limber")
	var/obj/structure/cannon/rocket/Modern = new(locate(20, 20, 1))
	Modern.rocket_launched()
	rocket_p_check(Modern.icon_state == "modern_rocket", "the hook leaves other rocket artillery alone")

/proc/Modern_range()
	var/obj/structure/cannon/rocket/M = /obj/structure/cannon/rocket
	return initial(M.maxrange)
