// Native probe for war chariots (code/modules/1713/chariots.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/chariots/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/chariot_failures = 0
var/chariot_runtime_error = FALSE
/proc/chariot_check(condition, label)
	if (!condition)
		chariot_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	chariot_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		chariot_probe_run()
	catch(var/exception/e)
		chariot_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = chariot_failures, "runtime_error" = chariot_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/chariot_probe_run()
	var/obj/structure/vehicle/carriage/chariot/C = new(locate(5, 5, 1))
	var/obj/structure/vehicle/carriage/plain = new(locate(10, 5, 1))
	var/mob/living/simple_animal/horse/H1 = new(locate(5, 9, 1))
	var/mob/living/simple_animal/horse/H2 = new(locate(6, 9, 1))
	var/mob/living/simple_animal/horse/H3 = new(locate(7, 9, 1))
	var/mob/living/simple_animal/cattle/ox = new(locate(4, 9, 1))
	ox.calf = FALSE
	chariot_check(C.hitch_refusal(ox) == "Only horses draw a chariot.", "oxen cannot draw a chariot")
	chariot_check(!C.hitch_refusal(H1), "a horse can be harnessed")
	C.team += H1
	C.team += H2
	chariot_check(C.hitch_refusal(H3) == "A chariot takes a pair of horses at most.", "a chariot takes two horses at most")
	chariot_check(C.free_seat() == 1, "the warrior's place is free")
	C.seats[1] = H3
	chariot_check(C.free_seat() == 0, "only one warrior rides beside the driver")
	C.seats[1] = null
	chariot_check(!C.can_load(new /obj/structure/closet/crate(locate(1, 1, 1))), "a chariot carries no cargo")
	chariot_check(C.load_weight() == plain.load_weight() - 80, "an empty chariot weighs 80 less than a carriage")
	C.team.Cut()
	var/mob/living/simple_animal/cattle/victim = new(locate(12, 12, 1))
	var/before = victim.health
	C.gear = 3
	C.run_into(victim)
	chariot_check(victim.health < before - 12, "a charging chariot strikes harder than a carriage")
