// Native probe: a distillery saved while distilling finishes after a reload.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/distillery_load/probe.dm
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
var/dist_failures = 0
var/dist_runtime_error = FALSE
/proc/dist_check(condition, label)
	if (!condition)
		dist_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	dist_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	spawn(1)
		try
			persistence_saved_atom_construction = TRUE
			var/obj/structure/distillery/D = new(locate(2, 2, 1))
			var/obj/item/weapon/reagent_containers/glass/beaker/B = new(D)
			persistence_saved_atom_construction = FALSE
			D.active = TRUE
			dist_check("active" in D.get_saved_vars(), "active is saved")
			D.icon_state = "distillery1"
			D.collector = B
			D.reagents.add_reagent("water", 10)
			D.after_load()
			sleep(170)
			dist_check(!D.active, "a reloaded running distillery finishes its cycle")
			dist_check(D.icon_state == "distillery", "it shows idle afterwards")
			dist_check(D.collector == B, "collector still held and removable")
		catch(var/exception/e)
			dist_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dist_failures, "runtime_error" = dist_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
