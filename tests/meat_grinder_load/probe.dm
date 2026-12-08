// Native probe: a meat grinder saved mid-crank does not look like it is grinding after a reload.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/meat_grinder_load/probe.dm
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
var/mg_failures = 0
var/mg_runtime_error = FALSE
/proc/mg_check(condition, label)
	if (!condition)
		mg_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mg_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/mg_loaded(icon, input, amount)
	persistence_saved_atom_construction = TRUE
	var/obj/structure/meat_grinder/G = new(locate(2, 2, 1))
	persistence_saved_atom_construction = FALSE
	G.icon_state = icon
	G.input = input
	G.output_amount = amount
	G.after_load()
	return G
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/structure/meat_grinder/full = mg_loaded("meat_grinder_new_grinding", "meat", 2)
			mg_check(full.icon_state == full.full_state && full.input == "meat" && full.output_amount == 2, "a grinder saved mid-crank shows full and keeps its batch")
			var/obj/structure/meat_grinder/empty = mg_loaded("meat_grinder_new_grinding", null, 0)
			mg_check(empty.icon_state == empty.empty_state, "an empty grinder saved grinding shows empty")
			var/obj/structure/meat_grinder/idle = mg_loaded("meat_grinder_new_full", "pig leg", 4)
			mg_check(idle.icon_state == idle.full_state && idle.output_amount == 4, "a full idle grinder stays full")
			var/list/saved = full.get_saved_vars()
			mg_check(("icon_state" in saved) && !("cranking" in saved), "icon_state is saved and cranking is not")
		catch(var/exception/e)
			mg_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mg_failures, "runtime_error" = mg_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
