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
	workbench_picker_check(B.select_recipe(H, "Primitive bow") && staged.loc == T && storey_of(staged) == 0, "valid changed recipe returns stored stock to ground storey 0")

	// An upper workshop and its downstairs neighbour share their turf.
	var/obj/structure/loft/bench_floor = new(T)
	var/obj/structure/loft/user_floor = new(get_turf(H))
	B.storey_fitting_put(bench_floor.storey)
	var/obj/item/stack/material/iron/input_stock = new(B)
	workbench_picker_check(!B.retrieve(H) && input_stock.loc == B, "downstairs worker cannot empty the loft bench")
	H.loft_floor = user_floor
	workbench_picker_check(B.retrieve(H) && input_stock.loc == T && storey_of(input_stock) == 1, "retrieving stock leaves it on the loft")
	var/obj/item/stack/material/wood/retarget_stock = new(B)
	workbench_picker_check(B.select_recipe(H, "Shortbow") && retarget_stock.loc == T && storey_of(retarget_stock) == 1, "retargeting returns stock to the loft")
	var/obj/item/weapon/gun/projectile/bow/finished = new(B)
	qdel(B)
	workbench_picker_check(finished.loc == T && storey_of(finished) == 1, "destroyed bench drops its finished item on the loft")
