// Native away submarine probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME: a worker builds a posted submarine at the faction's pen.
#include "posted.dm"

/proc/build_p_checks()
	for (var/turf/T in block(locate(6, 7, 1), locate(14, 15, 1)))
		T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/datum/sub_draught/D = sub_draught_examples()[1]
	posted_p_run(D.to_code(), /obj/structure/car_workshop/submarine_pen/probe, "submarine", car_workshop_prototype(/obj/structure/car_workshop/submarine_pen).required_nodes())
