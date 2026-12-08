// The same table refresh is called by nearby construction and by flipping.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/table_appearance_failures = 0
var/table_appearance_runtime_error = FALSE

/proc/table_appearance_check(condition, label)
	if (!condition)
		table_appearance_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	table_appearance_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		table_appearance_cases()
	catch(var/exception/e)
		table_appearance_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = table_appearance_failures, "runtime_error" = table_appearance_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/table_appearance_cases()
	var/obj/structure/table/T = new(locate(4, 4, 1))
	sleep(5)
	table_appearance_check(T.icon_state == initial(T.icon_state), "an isolated upright table has its ordinary sprite")
	var/obj/structure/table/neighbor = new(locate(5, 4, 1))
	// Another player flips the first table while construction has queued
	// a delayed connection refresh for it. Use the same mutation and refresh
	// as Flip(), without requiring an interactive client for the verb.
	T.flipped = TRUE
	T.set_dir(SOUTH)
	T.update_icon()
	table_appearance_check(T.icon_state == T.flipped_icon, "flipping immediately sets the raised sprite")
	sleep(5)
	table_appearance_check(T.icon_state == T.flipped_icon && T.dir == SOUTH, "the queued neighbor refresh cannot repaint the raised table flat ([T.icon_state])")
	T.flipped = FALSE
	T.update_icon()
	sleep(5)
	table_appearance_check(T.icon_state == "[initial(T.icon_state)]_1tileendtable", "putting the table down again resumes connection smoothing")
	qdel(neighbor)
	sleep(5)
	table_appearance_check(T.icon_state == initial(T.icon_state), "removing its neighbor restores the isolated sprite")
