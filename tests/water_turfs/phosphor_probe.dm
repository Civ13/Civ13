// Exercise the normal human movement-completion handler on each surface.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 6
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/turf/floor/beach/water/dye_probe/New()
	return

/turf/floor/beach/water/ice/dye_probe/New()
	return

/obj/covers/repairedfloor/dye_probe/New()
	return

/mob/living/human/dye_probe/New()
	m_intent = "stealth"
	phosphor_dye_timer = 60
	light_range = 3

var/dye_failures = 0
var/dye_runtime = FALSE

/world/Error(exception/e)
	dye_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/dye_check(turf/destination, should_wash, description)
	var/mob/living/human/dye_probe/H = new(destination)
	H.human_movement_completed()
	var/passed = should_wash ? (!H.phosphor_dye_timer && !H.light_range) : (H.phosphor_dye_timer == 60 && H.light_range == 3)
	world.log << "[passed ? "PASS" : "FAIL"]: [description] (timer [H.phosphor_dye_timer], light [H.light_range])"
	if (!passed)
		dye_failures++

/world/New()
	OpenPort("none")
	try
		var/turf/liquid = new /turf/floor/beach/water/dye_probe(locate(3, 3, 1))
		var/turf/ice = new /turf/floor/beach/water/ice/dye_probe(locate(4, 3, 1))
		var/turf/covered = new /turf/floor/beach/water/dye_probe(locate(5, 3, 1))
		new /obj/covers/repairedfloor/dye_probe(covered)
		dye_check(locate(2, 3, 1), FALSE, "dry ground preserves the dye and glow")
		dye_check(liquid, TRUE, "exposed liquid washes the dye and glow off")
		dye_check(ice, FALSE, "solid ice preserves the dye and glow")
		dye_check(covered, FALSE, "a floor over water preserves the dye and glow")
	catch(var/exception/e)
		dye_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dye_failures, "runtime_error" = dye_runtime)), "result.json")
	del(world)
