// Native probe for containerised freight (code/modules/1713/containers_freight.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/containers_freight/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/freight_failures = 0
var/freight_runtime_error = FALSE
var/freight_probe_power = TRUE
/obj/structure/container_crane/crane_powered()
	return freight_probe_power
/proc/freight_check(condition, label)
	if (!condition)
		freight_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	freight_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		freight_probe_run()
	catch(var/exception/e)
		freight_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = freight_failures, "runtime_error" = freight_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/freight_probe_run()
	// The container: a big crate that stays where it is put.
	var/obj/structure/closet/crate/shipping_container/box = new(locate(10, 10, 1))
	freight_check(box.anchored && box.storage_capacity >= 300 && box.icon_state == "shipping_container", "a container is a large crate too heavy to drag")
	for (var/state in list("shipping_container", "shipping_container_open", "forklift", "forklift_loaded", "container_crane", "container_crane_on"))
		freight_check(icon_states(box.icon).Find(state), "icon state [state] exists")
	box.open()
	freight_check(box.opened && box.icon_state == "shipping_container_open", "its doors open")
	box.close()

	// The forklift takes the crate its forks face and sets it down again.
	var/obj/structure/vehicle/motorcycle/forklift/F = new(locate(10, 8, 1))
	F.dir = NORTH
	freight_check(findtext(F.forks(null), "no crate"), "without a crate in front the forks come up empty")
	F.dir = NORTH
	F.forceMove(locate(10, 9, 1))
	freight_check(findtext(F.forks(null), "lift") && F.load == box && box.loc == F && F.icon_state == "forklift_loaded", "the forks lift the container in front")
	new /obj/structure/closet/crate(locate(10, 10, 1))
	freight_check(!findtext(F.forks(null), "You set") && F.load == box, "it will not set down on another crate")
	F.dir = EAST
	freight_check(findtext(F.forks(null), "set") && !F.load && box.loc == locate(11, 9, 1) && F.icon_state == "forklift", "it sets the load down where the forks face")
	var/turf/water = locate(12, 9, 1)
	water = water.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	freight_check(freight_set_down_refusal(water) == "It would sink there.", "nothing is set down in open water")

	// The crane hoists within reach and sets down on a chosen free tile.
	var/obj/structure/container_crane/K = new(locate(20, 20, 1))
	var/obj/structure/closet/crate/far = new(locate(20, 15, 1))
	freight_check(K.hoist(far) == "The crane cannot reach that.", "five tiles off is out of reach")
	freight_check(K.hoist(box) == "The crane cannot reach that.", "the container far away is out of reach too")
	var/obj/structure/closet/crate/near = new(locate(18, 20, 1))
	freight_probe_power = FALSE
	freight_check(K.hoist(near) == "The crane has no power.", "an unpowered crane does nothing")
	freight_probe_power = TRUE
	freight_check(isnull(K.hoist(near)) && K.held == near && near.loc == K, "a powered crane hoists a crate within four tiles")
	var/list/choices = K.set_down_choices()
	var/turf/own = get_turf(K)
	var/list/offered = list()
	for (var/label in choices)
		offered += choices[label]
	freight_check(choices["4 north, 4 east"] == locate(24, 24, 1) && !(own in offered), "the tiles within reach are offered, its own excepted")
	freight_check(K.set_down(locate(20, 25, 1)) == "The crane cannot reach that.", "it cannot set down beyond reach")
	freight_check(isnull(K.set_down(locate(23, 22, 1))) && near.loc == locate(23, 22, 1) && !K.held, "it sets the crate down on the chosen tile")
