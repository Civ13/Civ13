// Native probe: a reloaded telephone does not keep a call in progress
// Run: python3 tests/ecology_spawning/run_linux.py . tests/telephone_load/probe.dm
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
			var/obj/item/weapon/telephone/P = new(locate(2, 2, 1))
			P.ringing = TRUE
			P.ringingnum = 1234
			P.connected = TRUE
			P.origincall = P
			var/list/saved = P.get_saved_vars()
			for (var/k in list("ringing", "ringingnum", "origincall", "connected"))
				probe_check(!(k in saved), "[k] is not saved")
			var/obj/item/weapon/telephone/wireless/W = probe_restore(/obj/item/weapon/telephone/wireless)
			probe_check(W.connected == TRUE, "wireless phone keeps its compiled connected default")
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
