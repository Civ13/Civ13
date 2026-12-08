// Native probe: a canner saved mid-seal is idle after a reload.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/canner_load/probe.dm
/world
	hub = ""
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
var/canner_failures = 0
/proc/canner_check(c, l)
	if (!c)
		canner_failures++
	world.log << "[c ? "PASS" : "FAIL"]: [l]"
/world/New()
	OpenPort("none")
	spawn(1)
		try
			persistence_saved_atom_construction = TRUE
			var/obj/structure/canner/C = new(locate(2, 2, 1))
			persistence_saved_atom_construction = FALSE
			C.icon_state = "canner_active"
			canner_check(("icon_state" in C.get_saved_vars()), "the busy icon_state is saved")
			C.after_load()
			canner_check(C.icon_state == "canner", "canner saved mid-seal is idle after load ([C.icon_state])")
		catch(var/exception/e)
			canner_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("failures" = canner_failures)), "result.json")
		del(world)
