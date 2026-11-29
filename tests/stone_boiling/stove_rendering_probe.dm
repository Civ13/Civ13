/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 1
	maxy = 1
	maxz = 1

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/proc/check_stove_rendering(condition, label)
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition ? 0 : 1

/world/New()
	OpenPort("none")
	var/failures = check_stove_rendering(!world.port, "fixture has no listening port")
	var/runtime_error = FALSE
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/obj/structure/oven/stove/old/gas_style = new
		var/obj/structure/oven/stove/electric = new
		var/list/states = icon_states(gas_style.icon)
		failures += check_stove_rendering(("gasstove" in states) && ("gasstove_on" in states), "stock sheet supplies both gas-style states")
		failures += check_stove_rendering(gas_style.icon_state == "gasstove", "old stove starts with the gas-style sprite")
		gas_style.on = TRUE
		electric.on = TRUE
		gas_style.update_icon()
		electric.update_icon()
		failures += check_stove_rendering(gas_style.icon_state == "gasstove_on", "old stove uses the heated gas-style sprite")
		failures += check_stove_rendering(electric.icon_state == "stove_on", "electric stove uses its heated sprite")
		gas_style.on = FALSE
		electric.on = FALSE
		gas_style.update_icon()
		electric.update_icon()
		failures += check_stove_rendering(gas_style.icon_state == "gasstove", "old stove returns to the idle gas-style sprite")
		failures += check_stove_rendering(electric.icon_state == "stove", "electric stove returns to its idle sprite")
	catch (var/exception/E)
		runtime_error = TRUE
		world.log << "Runtime error [E] [E.file]:[E.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = failures, "runtime_error" = runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
