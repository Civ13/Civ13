// A saved material stack writes its material datum with it. Neither may carry
// the crafting recipe list: both are rebuilt from the material on use
// (code/modules/persistence/derived_assets.dm). Run with the Linux or Windows
// resource-extraction harness: -Probe tests/save_policy/material_recipes_probe.dm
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
/obj/map_metadata/material_recipes_probe/New()
	return
var/material_recipes_failures = 0
var/material_recipes_runtime = FALSE
/proc/material_recipes_check(condition, label)
	if (!condition)
		material_recipes_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	material_recipes_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/material_recipes_run()
	try
		var/obj/item/stack/material/wood/W = new(locate(2, 2, 1))
		var/material/M = W.material
		material_recipes_check(istype(M), "the wood stack has its material")
		// The fixture loads no crafting catalog: stand in a built list.
		M.recipes = list(new /datum/stack_recipe("probe plank", /obj/item))
		W.recipes = M.recipes
		var/list/stack_fields = W.get_saved_vars()
		material_recipes_check(("material" in stack_fields) && !("recipes" in stack_fields), "the stack saves its material but not its recipe list")
		var/list/material_fields = M.get_saved_vars()
		material_recipes_check(!("recipes" in material_fields), "the material saves without its recipe list")
		material_recipes_check("name" in material_fields, "the material still saves its name")
	catch(var/exception/e)
		material_recipes_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = material_recipes_failures, "runtime_error" = material_recipes_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/material_recipes_probe
	catch(var/exception/e)
		material_recipes_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		material_recipes_run()
