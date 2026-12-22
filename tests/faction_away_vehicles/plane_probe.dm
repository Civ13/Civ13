// Native away plane probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME: a worker builds a posted plane at the faction's hangar.
#include "posted.dm"

/proc/build_p_checks()
	var/datum/vehicle_draught/D = vehicle_draught_from_rows("bare plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.. a.D a..", "a.. a.. a..", "aW. a.. aW."))
	build_p_check(D && !length(D.problems()), "the plane passes its checks")
	posted_p_run(D.to_code(), /obj/structure/car_workshop/hangar/probe, "hangar", car_workshop_prototype(/obj/structure/car_workshop/hangar).required_nodes())
