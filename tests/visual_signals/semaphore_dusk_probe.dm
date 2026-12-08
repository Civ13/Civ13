// Exercise real semaphore messages at dusk without a client.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 8
	maxy = 6
	maxz = 1
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/semaphore_dusk_probe/New()
	map = src

var/semaphore_dusk_failures = 0
var/semaphore_dusk_checks = 0
var/semaphore_dusk_runtime = FALSE

/proc/semaphore_dusk_check(condition, label)
	semaphore_dusk_checks++
	if (!condition)
		semaphore_dusk_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	semaphore_dusk_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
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
		new /obj/map_metadata/semaphore_dusk_probe
		semaphore_dusk_run()
	catch(var/exception/e)
		semaphore_dusk_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = semaphore_dusk_checks, "failures" = semaphore_dusk_failures, "runtime_error" = semaphore_dusk_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/semaphore_dusk_run()
	var/turf/site = locate(3, 3, 1)
	var/turf/receiving_site = locate(7, 3, 1)
	var/area/air = get_area(site)
	air.location = AREA_OUTSIDE
	var/obj/structure/semaphore_tower/sender = new(site)
	var/obj/structure/semaphore_tower/receiver = new(receiving_site)
	var/mob/living/human/H = new(locate(3, 2, 1))
	var/message = "Market opens at noon"
	time_of_day = "Evening"
	sender.send(H, message)
	semaphore_dusk_check(!LAZYLEN(receiver.received), "a message cannot start after the light is gone")

	time_of_day = "Midday"
	spawn(4)
		semaphore_dusk_check(sender.busy && !H.may_do_after, "dusk arrives during a real transmission")
		time_of_day = "Evening"
	sender.send(H, message)
	semaphore_dusk_check(!LAZYLEN(receiver.received), "the receiving tower cannot read a message that finishes after dark")
	semaphore_dusk_check(!sender.busy && sender.icon_state == "semaphore_tower", "the sender returns to idle after the interruption")

	receiver.received = null
	time_of_day = "Midday"
	sender.send(H, message)
	var/list/arrival = LAZYLEN(receiver.received) ? receiver.received[1] : null
	semaphore_dusk_check(LAZYLEN(receiver.received) == 1 && arrival?["text"] == message, "full daylight still delivers exactly one complete message")
