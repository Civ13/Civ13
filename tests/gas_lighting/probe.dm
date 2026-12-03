// Native probe for gas street lighting (code/modules/1713/gas_lighting.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/gas_lighting/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/gas_lighting_failures = 0
var/gas_lighting_runtime_error = FALSE
/proc/gas_lighting_check(condition, label)
	if (!condition)
		gas_lighting_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	gas_lighting_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		gas_lighting_probe_run()
	catch(var/exception/e)
		gas_lighting_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = gas_lighting_failures, "runtime_error" = gas_lighting_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/gas_lighting_probe_run()
	var/obj/structure/gas_lamp/L = new(locate(2, 2, 1))
	gas_lighting_check(!L.light_up(), "with no gas holder the lamp will not light")
	var/obj/structure/gas_holder/H = new(locate(10, 10, 1))
	H.reagents.add_reagent("hydrogen", 5)
	gas_lighting_check(L.light_up() && L.lit && L.icon_state == "gas_lamp_lit", "a gas holder within reach lights it")
	gas_lighting_check(round(H.reagents.get_reagent_amount("hydrogen")) == 4, "lighting draws gas from the holder")
	L.put_out()
	gas_lighting_check(!L.lit && L.icon_state == "gas_lamp", "it can be put out")
	var/obj/structure/gas_lamp/far = new(locate(14, 14, 1))
	var/obj/structure/gas_holder/H2 = locate(/obj/structure/gas_holder) in range(12, far)
	gas_lighting_check(H2 == H, "the mains reach twelve tiles")
	H.reagents.clear_reagents()
	gas_lighting_check(!L.light_up(), "an empty holder lights nothing")

	H.reagents.add_reagent("hydrogen", 2)
	gas_lighting_check(L.light_up(), "ignition prepays the first burn interval")
	gas_lighting_check(H.reagents.get_reagent_amount("hydrogen") == 1, "ignition leaves one unit for the next interval")
	var/saved_lit = L.lit
	L.put_out()

	// A fresh lamp has no live timer when the loader restores its saved lit flag.
	var/obj/structure/gas_lamp/restored = new(locate(2, 3, 1))
	restored.lit = saved_lit
	restored.after_load()
	gas_lighting_check(restored.lit && restored.light_range == 5 && restored.icon_state == "gas_lamp_lit" && restored.burn_timer, "restore restarts the light and burn timer")
	gas_lighting_check(H.reagents.get_reagent_amount("hydrogen") == 1, "reload leaves the next interval's gas in the holder")

	if (restored.burn_timer)
		deltimer(restored.burn_timer)
	restored.burn_tick()
	gas_lighting_check(restored.lit && H.reagents.get_reagent_amount("hydrogen") == 0, "the next interval consumes the remaining gas")
	saved_lit = restored.lit
	restored.put_out()

	var/obj/structure/gas_lamp/restored_dry = new(locate(2, 4, 1))
	restored_dry.lit = saved_lit
	restored_dry.after_load()
	gas_lighting_check(restored_dry.lit && restored_dry.light_range == 5 && restored_dry.burn_timer, "a dry holder does not cancel the paid interval on reload")
	if (restored_dry.burn_timer)
		deltimer(restored_dry.burn_timer)
	restored_dry.burn_tick()
	gas_lighting_check(!restored_dry.lit && restored_dry.light_range == 0 && !restored_dry.burn_timer, "the lamp goes out when the next interval cannot be paid")
