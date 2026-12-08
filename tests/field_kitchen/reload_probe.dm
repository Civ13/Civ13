// Native regression for resuming a paid field-kitchen fire in a running world.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/field_kitchen_reload_probe/New()
	map = src

var/kitchen_reload_checks = 0
var/kitchen_reload_failures = 0
var/kitchen_reload_runtime = FALSE

/proc/kitchen_reload_check(ok, label)
	kitchen_reload_checks++
	if (!ok)
		kitchen_reload_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	kitchen_reload_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/field_kitchen_reload_probe
		sleep(40)
		kitchen_reload_trial(TRUE, 3)
		kitchen_reload_trial(FALSE, 5)
	catch (var/exception/e)
		kitchen_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = kitchen_reload_checks, "failures" = kitchen_reload_failures, "runtime_error" = kitchen_reload_runtime, "commit" = world.params["tested_commit"], "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/kitchen_reload_trial(lit, x)
	var/turf/site = locate(x, 3, 1)
	var/obj/structure/pot/field_kitchen/K = new(site)
	var/saved_fuel = 0.04 // 2.4 seconds of burn, shorter than this world's age.
	K.fuel = saved_fuel
	K.burning = lit
	K.last_burn = world.time
	var/savefile/S = new("field-kitchen-[x].sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/key = map_storage.BuildVarDirectory(S, K, 1)
	S.Flush()
	S = null
	qdel(K)
	S = new("field-kitchen-[x].sav")
	map_storage.clear_bookkeeping()
	var/obj/structure/pot/field_kitchen/R = map_storage.Load_Entry(S, key, starting_loc = site)
	kitchen_reload_check(R && R.fuel == saved_fuel && R.burning == lit && !R.last_burn, "disk load preserves fuel and flame, not the old process clock (lit=[lit])")
	if (!R)
		return
	R.after_load()
	R.process()
	if (lit)
		kitchen_reload_check(R.burning && R.fuel > 0, "a loaded fire keeps its paid fuel instead of billing world uptime")
		var/fuel_at_load = R.fuel
		sleep(6)
		R.process()
		kitchen_reload_check(R.burning && R.fuel < fuel_at_load, "the restored fire consumes fuel for elapsed time after loading")
		sleep(25)
		R.process()
		kitchen_reload_check(!R.burning && !R.fuel, "after the remaining fuel is spent the flame goes out")
	else
		kitchen_reload_check(!R.burning && R.fuel == saved_fuel, "an unlit kitchen does not use fuel or relight after loading")
