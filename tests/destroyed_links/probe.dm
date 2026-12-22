// Native probe: when a thing is destroyed, its own clean-up still finds who uses it and frees them.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/destroyed_links/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 6
	maxz = 1
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/probe_failures = 0
var/probe_runtime_error = FALSE
/proc/probe_check(condition, label)
	if (!condition)
		probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/obj/map_metadata/destroyed_links_probe/New()
	map = src
/mob/living/destroyed_links_probe/New()
	return

/proc/destroyed_links_checks()
	var/turf/T = locate(3, 3, 1)
	var/mob/living/destroyed_links_probe/H = new(T)
	var/obj/structure/bed/chair/wood/seat = new(T)
	SET_LAZY_ON(H, buckled, seat)
	SET_LAZY_ON(seat, buckled_mob, H)
	H.anchored = TRUE
	qdel(seat)
	probe_check(isnull(H.buckled) && !H.anchored, "a person whose chair is destroyed is free to move")

	var/obj/structure/cable/C = new(T)
	var/obj/structure/civ_generator/G = new(T)
	SET_LAZY_ON(G, powersource, C)
	C.connections |= G
	G.powered = TRUE
	G.enabled = TRUE
	qdel(C)
	probe_check(isnull(G.powersource) && !G.powered && !G.enabled, "a generator whose cable is destroyed stops and loses power")

	var/obj/item/weapon/wrench/pulled = new(T)
	SET_LAZY_ON(H, pulling, pulled)
	SET_LAZY_ON(pulled, pulledby, H)
	qdel(pulled)
	probe_check(isnull(H.pulling), "a person whose load is destroyed pulls nothing")

/world/New()
	OpenPort("none")
	spawn(1)
		try
			config = new
			map = new /obj/map_metadata/destroyed_links_probe
			destroyed_links_checks()
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
