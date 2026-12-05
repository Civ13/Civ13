// Wheel upgrades (docs/vehicle-maintenance.md, vehicle_wheel_upgrades.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_upgrades_probe/New()
	return
var/body_failures = 0
var/body_runtime_error = FALSE
/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/body_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)
	var/turf/road = locate(2, 2, 1)
	var/turf/sand = locate(8, 8, 1)
	sand.ChangeTurf(/turf/floor/beach/sand)
	sand = locate(8, 8, 1)
	body_check(vehicle_made_road(road) && !vehicle_made_road(sand), "plating is a made road, sand is not")

	// Ground factors per wheel.
	var/obj/structure/vehicleparts/movement/W = new(locate(1, 1, 1))
	body_check(W.upgrade_ground_factor(sand, 1.6) == 1.6 && W.upgrade_ground_factor(road, 1) == 1, "a plain wheel keeps the ground's factor")
	W.upgrade = "mud"
	body_check(W.upgrade_ground_factor(sand, 1.6) == 1.2, "a mud tyre goes much better on sand")
	body_check(W.upgrade_ground_factor(road, 1) > 1, "a mud tyre is a little slower on a road")
	W.upgrade = "chains"
	body_check(W.upgrade_ground_factor(road, 1) > 1 && W.upgrade_wear_factor(road) == 2, "chains slow the wheel and wear it twice as fast on a road")
	body_check(W.upgrade_ground_factor(sand, 1.6) == 1.6, "chains do nothing for sand")
	var/obj/structure/vehicleparts/movement/T = new /obj/structure/vehicleparts/movement/tracks(locate(1, 2, 1))
	T.upgrade = "grousers"
	body_check(T.upgrade_wear_factor(sand) == 0.5 && T.upgrade_wear_factor(road) == 1, "grousers halve track wear off the road")

	// Run-flat: one limp, then broken.
	W.upgrade = "runflat"
	W.condition = 0.0001
	body_check(!W.wear_tile(road) && !W.broken && W.condition == 15 && !W.upgrade, "a run-flat insert keeps the tyre turning once")
	W.condition = 0.0001
	body_check(W.wear_tile(road) && W.broken, "with the insert spent the tyre breaks")
	W.mend()

	// Fitting to a frame.
	var/obj/structure/vehicleparts/axis/car/A = new(locate(5, 5, 1))
	A.dir = NORTH
	var/obj/structure/vehicleparts/frame/F = new(locate(5, 5, 1))
	F.dir = NORTH
	F.axis = A
	A.components = list(F)
	A.wheels += W
	W.axis = A
	W.connected = F
	F.mwheel = W
	W.forceMove(F)
	var/obj/item/wheel_upgrade/snow_chains/C = new(locate(1, 1, 1))
	var/obj/item/wheel_upgrade/mud_tyre/M = new(locate(1, 1, 1))
	var/obj/item/wheel_upgrade/grousers/G = new(locate(1, 1, 1))
	body_check(F.wheel_upgrade_refusal(G), "grousers do not go on a wheel")
	body_check(F.wheel_upgrade_refusal(M) == "Jack up this corner first.", "a mud tyre needs a jacked corner")
	body_check(!F.wheel_upgrade_refusal(C) && F.fit_wheel_upgrade(C) && W.upgrade == "chains", "chains go on without a jack")
	body_check(F.wheel_upgrade_refusal(M), "a wheel takes one upgrade")
	var/list/jobs = F.wrench_jobs(null)
	body_check(jobs["Take off the snow chains"] == "upgrade", "the wrench offers to take the chains off")
	var/obj/item/wheel_upgrade/back = F.remove_wheel_upgrade(locate(1, 1, 1))
	body_check(istype(back, /obj/item/wheel_upgrade/snow_chains) && !W.upgrade, "the chains come off as chains")
	F.jacked = /obj/item/vehicle_jack
	body_check(F.fit_wheel_upgrade(M) && W.upgrade == "mud", "a mud tyre goes on a jacked corner")
	F.jacked = null
	body_check(!F.remove_wheel_upgrade(locate(1, 1, 1)) && W.upgrade == "mud", "a mud tyre comes off only from a jacked corner")

	// The Inspect window shows and offers upgrades.
	A.corners = list(F, null, null, null)
	var/list/rows = A.wheel_rows()
	var/found = FALSE
	for (var/list/R in rows)
		if (findtext(R["value"], "mud tyre"))
			found = TRUE
	body_check(found, "the window names the fitted upgrade")
	var/mob/living/worker = new(locate(9, 9, 1))
	var/datum/vehicle_jobs/Q = new(worker, A)
	W.upgrade = null
	body_check(Q.missing(list("fit_upgrade", F, null)) == "snow chains or a new tyre", "no upgrade at hand is named")
	new /obj/item/wheel_upgrade/snow_chains(locate(5, 5, 1))
	body_check(!Q.missing(list("fit_upgrade", F, null)), "chains on the vehicle floor need nothing else")
	qdel(Q)

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_upgrades_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
