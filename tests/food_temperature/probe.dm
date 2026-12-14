// Native probe for temperature-driven food keeping
// (code/modules/1713/food_temperature.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/food_temperature/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ft_probe/New()
	return
var/ft_failures = 0
var/ft_runtime_error = FALSE
/proc/ft_check(condition, label)
	if (!condition)
		ft_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ft_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/ft_probe
		ft_checks()
	catch(var/exception/e)
		ft_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ft_failures, "runtime_error" = ft_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ft_checks()
	// The curve: a mild room keeps the place's own step, each 10 C cooler
	// halves it, heat at most doubles it, freezing keeps like a freezer.
	ft_check(food_temperature_scaled_step(600, 20) == 600, "a mild room ages floor food at 600")
	ft_check(food_temperature_scaled_step(600, 18) == 600, "18 C rounds to the mild band")
	ft_check(food_temperature_scaled_step(600, 10) == 300, "10 C halves it ([food_temperature_scaled_step(600, 10)])")
	ft_check(food_temperature_scaled_step(600, 9) == 300, "a temperate root cellar (9 C) halves it")
	ft_check(food_temperature_scaled_step(600, 2) == 212, "just above freezing keeps about three times longer ([food_temperature_scaled_step(600, 2)])")
	ft_check(food_temperature_scaled_step(600, 0) == 50, "at freezing it keeps like a freezer")
	ft_check(food_temperature_scaled_step(600, -28) == 50, "deep frost keeps like a freezer")
	ft_check(food_temperature_scaled_step(600, 25) == 848, "a hot day ages it faster ([food_temperature_scaled_step(600, 25)])")
	ft_check(food_temperature_scaled_step(600, 45) == 1200, "heat never more than doubles it")
	ft_check(food_temperature_scaled_step(150, -5) == 50, "a frozen jar keeps like a freezer")
	ft_check(food_temperature_scaled_step(75, -5) == 50, "frozen keeps at least as well as a fridge")
	ft_check(food_temperature_scaled_step(40, 5) == 40, "a step already slower than a freezer is never made faster by cold")
	ft_check(food_temperature_scaled_step(0, 30) == 0, "food kept from ageing stays kept")

	// Places that make their own cold keep their own step.
	var/turf/T = locate(4, 4, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/S = new(T)
	S.decay = 0 // no scheduled wakes during the probe
	ft_check(food_temperature_step(S, 75, TRUE) == 75, "a powered fridge ignores the air")
	ft_check(food_temperature_step(S, 0) == 0, "a sealed can stays at 0")

	// The step follows the measured temperature, reused for a minute at one place.
	S.decay_temp = -10
	S.decay_temp_at = world.time
	S.decay_temp_ref = "\ref[S.loc]"
	ft_check(food_temperature_step(S, 600) == 50, "food measured below freezing keeps like a freezer")
	ft_check(S.food_frozen(), "food measured below freezing is frozen")
	S.decay_temp = 30
	ft_check(food_temperature_step(S, 600) == 1200, "food measured at 30 C ages twice as fast")
	S.loc = locate(5, 4, 1)
	var/measured = S.food_keeping_temperature()
	ft_check(measured == get_temp(S), "moving the food measures the new place again ([measured])")
