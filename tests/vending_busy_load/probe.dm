// Native probe: a vending machine saved mid-sale is usable after a load
// Run: python3 tests/ecology_spawning/run_linux.py . tests/vending_busy_load/probe.dm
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
			for (var/T in list(/obj/structure/vending, /obj/structure/vending/sales))
				var/obj/structure/vending/V = new T(locate(2, 2, 1))
				V.vend_ready = FALSE
				V.status_message = "Vending..."
				V.status_error = TRUE
				V.currently_vending = new /datum/data/vending_product
				var/list/saved = V.get_saved_vars()
				for (var/k in list("vend_ready", "currently_vending", "status_message", "status_error"))
					probe_check(!(k in saved), "[T] [k] is not saved")
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
