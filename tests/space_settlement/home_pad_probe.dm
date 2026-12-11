// Landing home beside a launch pad (docs/orbital-stations-plan.md, Orbital
// flight; space/lander.dm): a flight home sets down beside a pad on the
// mainland, prefers a pad set for the world the crew left, keeps one flight's
// crew together and falls back to the usual arrival point.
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

var/home_pad_failures = 0
var/home_pad_runtime_error = FALSE

/world/Error(exception/e)
	home_pad_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/home_pad_probe/New()
	return
/mob/living/human/home_pad_probe/New()
	return

/proc/home_pad_check(condition, label)
	if (!condition)
		home_pad_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/home_pad_flight(id, from, ret = 1)
	return list("v" = 1, "kind" = "character", "owner" = "spacetester", "name" = "Test Crew", "from" = from, "lander" = id, "return" = ret)

// TRUE when T is a clear tile right beside pad, not the pad's own tile.
/proc/home_pad_beside(turf/T, obj/structure/region_gate/trail_marker/launch_pad/pad)
	return isturf(T) && T != get_turf(pad) && get_dist(T, pad) == 1 && !T.density

/proc/home_pad_hem(obj/structure/region_gate/trail_marker/launch_pad/pad, dense)
	for (var/turf/T in orange(1, get_turf(pad)))
		T.density = dense

/proc/home_pad_checks()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/plating(locate(x, y, 1))
	var/landers = length(landed_landers)

	// No pad: the crew arrive like any traveller.
	home_pad_check(isnull(space_flight_arrival_turf(home_pad_flight("orbit-0", "orbit"), TRUE)) && length(landed_landers) == landers, "with no launch pad a flight home arrives at the usual arrival point and builds no lander")

	var/obj/structure/region_gate/trail_marker/launch_pad/plain = new(locate(5, 5, 1))
	var/obj/structure/region_gate/trail_marker/launch_pad/moon_pad = new(locate(15, 15, 1))
	moon_pad.destination = "moon"
	moon_pad.approved = TRUE

	// A pad set for the world they left comes first, even when listed later.
	var/list/P = home_pad_flight("moon-1", "moon")
	var/turf/at = space_flight_arrival_turf(P, TRUE)
	home_pad_check(home_pad_beside(at, moon_pad) && length(landed_landers) == landers, "a flight home from the Moon sets down beside the pad set for the Moon, building no lander")
	home_pad_check(isnull(space_flight_arrival_turf(P, FALSE)), "a refused flight home comes back at its own pad, not here")
	var/mob/living/human/home_pad_probe/first = new(at)
	first.density = TRUE
	home_pad_check(space_flight_arrival_turf(P, TRUE) == at, "the rest of the crew land on the same spot")
	// Arriving there tells the crew where they came down.
	space_flight_arrived(first, P, TRUE)

	// Another flight from the Moon steps around the crew already standing there.
	var/turf/second = space_flight_arrival_turf(home_pad_flight("moon-2", "moon"), TRUE)
	home_pad_check(home_pad_beside(second, moon_pad) && second != at, "a later flight sets down on a free tile beside the same pad")

	// No pad set for the world they left: any pad will do.
	var/turf/any = space_flight_arrival_turf(home_pad_flight("orbit-1", "orbit"), TRUE)
	home_pad_check(home_pad_beside(any, plain), "with no pad set for their world the crew land beside the first pad")

	// A hemmed-in pad is passed over; with every pad hemmed in, the usual arrival point.
	home_pad_hem(plain, TRUE)
	home_pad_check(home_pad_beside(space_flight_arrival_turf(home_pad_flight("orbit-2", "orbit"), TRUE), moon_pad), "a pad walled in on every side is passed over for the next")
	home_pad_hem(moon_pad, TRUE)
	home_pad_check(isnull(space_flight_arrival_turf(home_pad_flight("orbit-3", "orbit"), TRUE)), "with every pad walled in the crew arrive at the usual arrival point")
	home_pad_hem(plain, FALSE)
	home_pad_hem(moon_pad, FALSE)

	// A pad that is gone no longer counts.
	qdel(plain)
	home_pad_check(home_pad_beside(space_flight_arrival_turf(home_pad_flight("orbit-4", "orbit"), TRUE), moon_pad), "a removed pad is not landed beside")

	// Only a well formed flight home lands at a pad.
	home_pad_check(isnull(space_flight_home_turf(home_pad_flight("orbit-5", "orbit", 2))) && isnull(space_flight_home_turf(list("return" = 1))), "malformed flights home are not landed at a pad")

	// The record of landings stays small.
	for (var/i in 1 to LANDER_HOME_LANDINGS_MAX + 10)
		space_flight_arrival_turf(home_pad_flight("bulk-[i]", "orbit"), TRUE)
	home_pad_check(length(space_home_landings) == LANDER_HOME_LANDINGS_MAX && !("bulk-1" in space_home_landings) && ("bulk-[LANDER_HOME_LANDINGS_MAX + 10]" in space_home_landings), "only the latest [LANDER_HOME_LANDINGS_MAX] landings are remembered")
	qdel(first)
	qdel(moon_pad)

/proc/home_pad_run()
	try
		home_pad_checks()
	catch(var/exception/e)
		home_pad_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = home_pad_failures, "runtime_error" = home_pad_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/home_pad_probe
	catch(var/exception/e)
		home_pad_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		home_pad_run()
