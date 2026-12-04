// Isolated native regression for the ordinary kiln craft and hammer paths.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Error(exception/e)
	kiln_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/item/stack/material/sandstone/kiln_refund_probe
	name = "test sandstone variant"

/obj/map_metadata/kiln_refund_probe/New()
	return

var/kiln_probe_failures = 0
var/kiln_probe_runtime_error = FALSE
var/list/kiln_probe_results = list()
var/kiln_probe_competing_starts = 0

/world/New()
	OpenPort("none")
	sleep(1)
	try
		kiln_probe_check(!port && !OpenPort(0), "the isolated fixture closes client admission and refuses reopening")
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/kiln_refund_probe
		map.ordinal_age = 8
		map.persistence = TRUE
		Master.start_timer_loop()
		var/list/rows = list()
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1 && (findtext(line, ",stone kiln,") || findtext(line, ",sandstone kiln,")))
				rows += list(splittext(copytext(line, 9), ","))
		kiln_probe_check(rows.len == 2, "loaded the two shipped kiln recipe rows")
		craftlist_lists = list("global" = rows)
		kiln_probe_case(locate(5, 5, 1), /obj/item/stack/material/stone, /obj/structure/furnace/kiln/stone, "stone kiln")
		kiln_probe_case(locate(15, 15, 1), /obj/item/stack/material/sandstone, /obj/structure/furnace/kiln/sandstone, "sandstone kiln")
		kiln_probe_case(locate(5, 15, 1), /obj/item/stack/material/sandstone/kiln_refund_probe, /obj/structure/furnace/kiln/sandstone, "reloaded sandstone kiln", TRUE)
		kiln_probe_legacy(locate(15, 5, 1))
	catch(var/exception/e)
		kiln_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = kiln_probe_failures, "runtime_error" = kiln_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build, "cases" = kiln_probe_results)), "result.json")
	del(world)

/proc/kiln_probe_check(condition, label)
	if (!condition)
		kiln_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/kiln_probe_hold(mob/living/human/player, obj/item/item)
	if (player.l_hand)
		player.l_hand.loc = null
	item.loc = player
	player.hand = TRUE
	player.l_hand = item

/proc/kiln_probe_builder(turf/site)
	var/mob/living/human/player = new(site)
	player.canmove = TRUE
	player.stat = CONSCIOUS
	player.a_intent = I_HELP
	player.stats = list("strength" = list(100, 100), "crafting" = list(220, 220))
	return player

/proc/kiln_probe_hammer(obj/structure/furnace/kiln/kiln, mob/living/human/player)
	if (QDELETED(kiln))
		return
	var/obj/item/weapon/hammer/modern/hammer = new(player)
	kiln_probe_hold(player, hammer)
	kiln.attackby(hammer, player)

/proc/kiln_probe_competing_hammer(obj/structure/furnace/kiln/kiln, mob/living/human/player)
	if (!QDELETED(kiln))
		kiln_probe_competing_starts++
		kiln_probe_hammer(kiln, player)

/proc/kiln_probe_count(turf/site, material_type = null)
	. = 0
	for (var/obj/item/stack/material/salvage in site)
		if (!QDELETED(salvage) && (!material_type || salvage.type == material_type))
			. += salvage.amount

/proc/kiln_probe_reload(obj/structure/furnace/kiln/sandstone/kiln, turf/site)
	var/savefile/F = new("sandstone-kiln.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, kiln, 1)
	qdel(kiln)
	kiln_probe_check(!kiln_probe_count(site), "removing the old instance for reload yields no material")
	map_storage.clear_bookkeeping()
	var/obj/structure/furnace/kiln/sandstone/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored?.after_load()
	return restored

/proc/kiln_probe_case(turf/site, material_type, kiln_type, label, reload = FALSE)
	var/mob/living/human/player = kiln_probe_builder(site)
	// The reload control empties a variant stack using a synthetic price that differs from the catalogue.
	var/expected = reload ? 7 : 10
	var/initial_stock = reload ? expected : 20
	var/obj/item/stack/material/stock = new material_type(player, initial_stock, FALSE)
	kiln_probe_hold(player, stock)
	// The isolated character has already studied Bronze Working.
	player.known_recipe_nodes = list("basic_tools", "bronze_working")
	var/datum/stack_recipe/recipe
	for (var/datum/stack_recipe_list/group in stock.material.get_recipes_civs(player))
		for (var/datum/stack_recipe/candidate in group.recipes)
			if (candidate.result_type == kiln_type)
				recipe = candidate
	kiln_probe_check(recipe && recipe.req_amount == 10, "[label] appears in the normal recipe catalogue with a nominal cost of ten")
	kiln_probe_check(crafting_recipe_allowed(player, "[kiln_type]"), "[label] passes the normal research gate")
	if (!recipe)
		return
	if (reload)
		recipe.req_amount = expected
	stock.produce_recipe(recipe, 1, player, recheck_source = TRUE)
	var/obj/structure/furnace/kiln/kiln = locate(kiln_type) in site
	var/paid = initial_stock - (QDELETED(stock) ? 0 : stock.amount)
	kiln_probe_check(kiln && paid == expected && (!reload || QDELETED(stock)), "[label] was built and consumed [paid] units from the held stack")
	if (!kiln)
		return

	player.forceMove(get_step(site, SOUTHWEST))
	if (reload)
		var/obj/structure/furnace/kiln/sandstone/restored = kiln_probe_reload(kiln, site)
		kiln_probe_check(restored && restored.sandstone_build_type == material_type && restored.sandstone_build_units == paid, "save/load restores the actual debit and exact subtype")
		if (!restored)
			return
		kiln = restored
		new /obj/item/stack/material/sandstone(site, 3, FALSE)
		kiln.not_disassemblable = TRUE
		kiln_probe_hammer(kiln, player)
		kiln_probe_check(!QDELETED(kiln) && !kiln_probe_count(site, material_type), "a protected kiln cannot be dismantled or refunded")
		kiln.not_disassemblable = FALSE

		persistence_save_in_progress = TRUE
		kiln_probe_hammer(kiln, player)
		persistence_save_in_progress = FALSE
		kiln_probe_check(!QDELETED(kiln) && !kiln_probe_count(site, material_type), "an active save prevents hammer dismantling")

		var/mob/living/human/second_builder = kiln_probe_builder(get_step(site, SOUTH))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(kiln_probe_competing_hammer), kiln, second_builder), 3)

	kiln_probe_hammer(kiln, player)
	sleep(8)
	if (reload)
		kiln_probe_check(kiln_probe_competing_starts == 1, "a second hammer attempt started before the kiln was removed")
	var/dismantled = QDELETED(kiln)
	kiln_probe_check(dismantled, "[label] was removed by the normal hammer action")
	var/recovered = kiln_probe_count(site, material_type)
	var/other = kiln_probe_count(site) - recovered
	kiln_probe_results[label] = list("paid" = paid, "same_material_recovered" = recovered, "other_material_at_site" = other, "dismantled" = dismantled)
	kiln_probe_check(recovered == paid && other == (reload ? 3 : 0), "[label] returns the actual debit once and preserves other stock (paid [paid], recovered [recovered], other material [other])")

/proc/kiln_probe_legacy(turf/site)
	var/mob/living/human/player = kiln_probe_builder(get_step(site, SOUTHWEST))
	var/obj/structure/furnace/kiln/sandstone/old = new(site)
	kiln_probe_hammer(old, player)
	kiln_probe_check(QDELETED(old) && !kiln_probe_count(site), "a legacy kiln without a recorded debit can be taken down without fabricating sandstone")
	var/obj/structure/furnace/kiln/sandstone/invalid = new(site)
	invalid.sandstone_build_type = /obj/item/stack/material/stone
	invalid.sandstone_build_units = 10
	kiln_probe_hammer(invalid, player)
	kiln_probe_check(QDELETED(invalid) && !kiln_probe_count(site), "a recorded type outside the sandstone family yields no construction refund")
