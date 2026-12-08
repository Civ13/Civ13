// Native probe: a reloaded incubating egg resumes growing once
// Run: python3 tests/ecology_spawning/run_linux.py . tests/egg_grow_load/probe.dm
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
			var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/T = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/turkeyegg)
			T.growing = TRUE
			T.after_load()
			T.after_load()
			var/obj/item/weapon/reagent_containers/food/snacks/egg/C = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/egg)
			C.growing = TRUE
			C.after_load()
			C.after_load()
			var/obj/item/weapon/reagent_containers/food/snacks/egg/R = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/egg)
			R.growing = TRUE
			R.grow_loop = TRUE
			R.after_load()
			sleep(125)
			probe_check(T.amount_grown == 2, "turkey egg grows once per 5 s after load ([T.amount_grown])")
			probe_check(C.amount_grown == 3, "chicken egg grows once per 4 s after load ([C.amount_grown])")
			probe_check(R.amount_grown == 0, "an egg whose loop already runs is not given a second one")
			probe_check(!("grow_loop" in T.get_saved_vars()), "loop guard is not saved")
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
