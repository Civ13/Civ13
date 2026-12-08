// Native probe: a reloaded furnace keeps its saved fuel and lit state.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/big_oven_load/probe.dm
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
var/oven_failures = 0
var/oven_runtime_error = FALSE
/proc/oven_check(condition, label)
	if (!condition)
		oven_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	oven_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	spawn(1)
		try
			persistence_saved_atom_construction = TRUE
			var/obj/structure/oven/big/dead = new(locate(2, 2, 1))
			persistence_saved_atom_construction = FALSE
			dead.after_load()
			oven_check(!dead.on && dead.fuel == 0, "a burnt-out furnace reloads out with no fuel (on=[dead.on] fuel=[dead.fuel])")
			persistence_saved_atom_construction = TRUE
			var/obj/structure/oven/big/lit = new(locate(3, 3, 1))
			persistence_saved_atom_construction = FALSE
			lit.on = TRUE
			lit.fuel = 6
			lit.after_load()
			oven_check(lit.on && lit.fuel == 5, "a lit furnace resumes burning once from its saved fuel (fuel=[lit.fuel])")
			lit.after_load()
			oven_check(lit.fuel == 5, "a second after_load does not start another loop (fuel=[lit.fuel])")
			oven_check(!("loops_resumed" in lit.get_saved_vars()), "loop guard is not saved")
			var/obj/structure/oven/big/fresh = new(locate(4, 4, 1))
			oven_check(fresh.on && fresh.fuel == 9, "a freshly spawned furnace still starts lit (fuel=[fresh.fuel])")
		catch(var/exception/e)
			oven_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = oven_failures, "runtime_error" = oven_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
