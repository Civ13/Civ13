// Headless production picker rows; a Dream Seeker UI is not required.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/workbench_picker_fixture/New()
	return

var/workbench_picker_failures = 0
var/workbench_picker_runtime = FALSE
/world/Error(exception/e)
	workbench_picker_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/workbench_picker_check(value, label)
	if (!value)
		workbench_picker_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/workbench_picker_fixture
		if (!all_species.len)
			makeDatumRefLists()
		run_workbench_picker_checks()
	catch (var/exception/e)
		workbench_picker_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = workbench_picker_failures, "runtime_error" = workbench_picker_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/run_workbench_picker_checks()
	var/turf/T = locate(6, 6, 1)
	var/mob/living/human/H = new(locate(6, 7, 1))
	var/list/checks = list(
		/obj/structure/component_workbench = list("Pickaxe", "1 usable handle"),
		/obj/structure/component_workbench/weapon = list("Spear", "1 usable handle"),
		/obj/structure/component_workbench/bowyer = list("Composite bow", "2 backing sinew"),
		/obj/structure/component_workbench/fletching = list("Crossbow bolts", "1 bare bolt shaft"),
		/obj/structure/component_workbench/toolsmith = list("Pickaxe", "Anchored anvil nearby"),
		/obj/structure/component_workbench/toolsmith/foundry = list("Pickaxe", "3 molten metal"),
		/obj/structure/component_workbench/armor = list("Armor carrier", "From Stone Age"))
	for (var/path in checks)
		var/list/check = checks[path]
		var/obj/structure/component_workbench/W = new path(T)
		var/list/rows = W.recipe_picker_options(H)
		var/list/recipes = W.tool_recipes()
		var/count = 0
		var/list/match = null
		for (var/list/row in rows)
			if ((row["name"] in recipes) && ispath(row["icon"], /obj/item) && !row["disabled"] && isnull(row["value"]))
				count++
			if (row["name"] == check[1])
				match = row
		workbench_picker_check(count == recipes.len && count == rows.len, "[W.name] has one illustrated row per existing recipe")
		workbench_picker_check(match && (check[2] in match["details"]), "[W.name] shows the correct requirements")
		qdel(W)

	var/obj/structure/component_workbench/bowyer/B = new(T)
	var/obj/item/stack/material/wood/staged = new(B)
	workbench_picker_check(B.select_recipe(H, "Shortbow") && staged.loc == B, "selecting the current recipe leaves stored stock")
	workbench_picker_check(!B.select_recipe(H, "forged picker choice") && staged.loc == B, "unknown choice cannot move stock")
	B.busy = TRUE
	workbench_picker_check(!B.select_recipe(H, "Primitive bow") && staged.loc == B, "busy bench cannot be retargeted")
	B.busy = FALSE
	workbench_picker_check(B.select_recipe(H, "Primitive bow") && staged.loc == T, "valid changed recipe returns stored stock")
