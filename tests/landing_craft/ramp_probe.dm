// Bow ramp frame (code/modules/1713/machinery/modular_vehicles/ships/landing_ramp.dm):
// raised it walls the bow like any steel wall, lowered it lets people walk
// off the front, and a shot-through ramp jams.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ramp_probe/New()
	return
/mob/living/human/ramp_probe/New()
	return
var/ramp_failures = 0
var/ramp_runtime_error = FALSE
/proc/ramp_check(condition, label)
	if (!condition)
		ramp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ramp_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/ramp_checks(mob/living/human/ramp_probe/H)
	var/turf/T = locate(5, 5, 1)
	var/turf/ahead = locate(5, 6, 1)
	var/turf/side = locate(6, 5, 1)
	var/obj/structure/vehicleparts/frame/ship/steel/ramp/R = new(T)
	R.dir = NORTH
	H.loc = T
	ramp_check(!R.ramp_down() && R.w_front[1] == "boat_ramp", "a new bow ramp is up")
	ramp_check(!R.CheckExit(H, ahead), "the raised ramp walls the bow")
	ramp_check(R.CheckExit(H, side), "the open side is still open")
	ramp_check(R.set_ramp(TRUE, H) && R.ramp_down() && R.w_front[1] == "boat_ramp_open", "the ramp lowers")
	ramp_check(R.CheckExit(H, ahead), "with the ramp down people walk off the bow")
	ramp_check(!R.set_ramp(TRUE, H), "lowering a lowered ramp does nothing")
	ramp_check(R.set_ramp(FALSE, H) && !R.ramp_down() && !R.CheckExit(H, ahead), "the ramp winches back up and walls the bow again")
	R.w_front[5] = 0
	ramp_check(!R.set_ramp(TRUE, H) && !R.ramp_down(), "a shot-through ramp jams")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/ramp_probe
		map.ordinal_age = 6
		var/mob/living/human/ramp_probe/H = new(locate(5, 6, 1))
		ramp_check(!world.port, "fixture has no listening port")
		ramp_checks(H)
	catch(var/exception/e)
		ramp_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ramp_failures, "runtime_error" = ramp_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
