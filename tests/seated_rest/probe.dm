// Native check: sitting in a seat recovers stamina faster than standing; a
// padded seat faster still; beds, work seats and full bars get nothing extra.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/seated_rest/probe.dm 150
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/seat_probe/New()
	return

var/seat_failures = 0
var/seat_runtime = FALSE
/proc/seat_check(value, label)
	if (!value)
		seat_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	seat_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/seat_probe
		if (!all_species.len)
			makeDatumRefLists()
		seat_checks()
	catch(var/exception/e)
		seat_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = seat_failures, "runtime_error" = seat_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/// Returns the stamina one Life tick restores from 50 on whatever H is in.
/proc/seat_gain(mob/living/human/H)
	H.stats["stamina"][1] = 50
	H.Life()
	return H.stats["stamina"][1] - 50

/// Buckles H into a new seat of type T on its own tile and returns the seat.
/proc/seat_sit(mob/living/human/H, T)
	var/turf/site = locate(H.x + 1, H.y, H.z)
	H.forceMove(site)
	var/obj/structure/bed/B = new T(site)
	B.buckle_mob(H)
	return B

/proc/seat_checks()
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.stats["stamina"] = list(100, 100)
	var/standing = seat_gain(H)
	seat_check(standing > 0, "standing still restores stamina ([standing])")
	seat_check(!H.resting_seat(), "a standing body rests in no seat")

	var/obj/structure/bed/B = seat_sit(H, /obj/structure/bed/chair/wood)
	seat_check(H.resting_seat() == B, "a wooden chair counts as a resting seat")
	var/plain = seat_gain(H)
	seat_check(plain > standing && abs(plain - standing * 1.5) < 0.6, "a plain chair recovers about half again as fast ([plain] vs [standing])")
	seat_check(H.seat_rest_noted == B, "the player is told once that they are resting")
	B.unbuckle_mob()
	seat_check(seat_gain(H) == standing && !H.seat_rest_noted, "standing up returns to the ordinary rate")

	B = seat_sit(H, /obj/structure/bed/chair/comfy/brown)
	var/padded = seat_gain(H)
	seat_check(padded > plain && abs(padded - standing * 2) < 0.6, "a padded chair recovers about twice as fast ([padded] vs [standing])")
	B.unbuckle_mob()

	B = seat_sit(H, /obj/structure/bed/chair/drivers)
	seat_check(!H.resting_seat(), "a driver's seat is a work seat, not rest")
	B.unbuckle_mob()

	B = seat_sit(H, /obj/structure/bed/chair/wood/rowing_bench)
	seat_check(!H.resting_seat(), "a rowing bench is a work seat, not rest")
	B.unbuckle_mob()

	B = seat_sit(H, /obj/structure/bed)
	seat_check(!H.resting_seat(), "lying in a bed is not seated rest")
	B.unbuckle_mob()

	B = seat_sit(H, /obj/structure/bed/chair/wood)
	H.stats["stamina"][1] = H.diet_stamina_cap()
	H.Life()
	seat_check(H.stats["stamina"][1] <= H.diet_stamina_cap(), "a seat never lifts stamina past the diet cap")
