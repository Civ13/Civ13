// Native probe: a gong struck before a save is not locked after a load
// Run: python3 tests/ecology_spawning/run_linux.py . tests/gong_load/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf
	area = /area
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
/proc/probe_restore(type)
	persistence_saved_atom_construction = TRUE
	var/atom/A = new type(locate(2, 2, 1))
	persistence_saved_atom_construction = FALSE
	return A
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/structure/gong/G = new(locate(2, 2, 1))
			G.cooldown_gong = TRUE
			probe_check(!("cooldown_gong" in G.get_saved_vars()), "cooldown_gong is not saved")
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
