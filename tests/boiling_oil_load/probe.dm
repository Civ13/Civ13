// Native probe: a boiling oil pot saved mid-heat or mid-pour recovers after a reload.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/boiling_oil_load/probe.dm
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
var/pot_failures = 0
var/pot_runtime_error = FALSE
/proc/pot_check(condition, label)
	if (!condition)
		pot_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pot_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/pot_loaded(timer, icon)
	persistence_saved_atom_construction = TRUE
	var/obj/structure/boiling_oil/P = new(locate(3, 3, 1))
	persistence_saved_atom_construction = FALSE
	P.timer = timer
	P.icon_state = icon
	P.after_load()
	return P
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/structure/boiling_oil/heating = pot_loaded(1, "oil_pot1")
			var/obj/structure/boiling_oil/pouring = pot_loaded(0, "oil_pot3")
			var/obj/structure/boiling_oil/ready = pot_loaded(2, "oil_pot2")
			pot_check(pouring.icon_state == "oil_pot0", "a pot saved mid-pour shows empty")
			pot_check(ready.timer == 2 && ready.icon_state == "oil_pot2", "a boiling pot stays ready")
			sleep(510)
			pot_check(heating.timer == 2 && heating.icon_state == "oil_pot2", "a pot saved while heating finishes boiling")
		catch(var/exception/e)
			pot_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pot_failures, "runtime_error" = pot_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
