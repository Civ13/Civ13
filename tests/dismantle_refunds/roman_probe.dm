// Native probe for constructing, restoring and dismantling Roman doors.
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
/obj/map_metadata/roman_salvage_probe/New()
	return
var/roman_probe_failures = 0
var/roman_probe_runtime_error = FALSE
/proc/roman_probe_check(condition, label)
	if (!condition)
		roman_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	roman_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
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
		map = new /obj/map_metadata/roman_salvage_probe
		map.ordinal_age = 8
		load_recipes()
		Master.start_timer_loop()
		roman_probe_checks()
	catch(var/exception/e)
		roman_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = roman_probe_failures, "runtime_error" = roman_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/roman_probe_hold(mob/living/human/U, obj/item/I)
	if (U.l_hand)
		U.l_hand.loc = null
	I.loc = U
	U.hand = TRUE
	U.l_hand = I


/proc/roman_probe_checks()
	var/mob/living/human/builder = new(locate(4, 5, 1))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.a_intent = I_HELP
	builder.stats = list("strength" = list(100, 100), "crafting" = list(220, 220))
	var/obj/item/weapon/hammer/hammer = new
	roman_probe_case(builder, hammer, locate(4, 5, 1), /obj/item/stack/material/stone, 5, 3)
	roman_probe_case(builder, hammer, locate(8, 5, 1), /obj/item/stack/material/stone/quarried, 5, 3)
	roman_probe_case(builder, hammer, locate(12, 5, 1), /obj/item/stack/material/marble, 2.5, 1)
	roman_probe_case(builder, hammer, locate(16, 5, 1), /obj/item/stack/material/stone/quarried, 5, 1, worn = TRUE)
	roman_probe_case(builder, hammer, locate(4, 10, 1), /obj/item/stack/material/stone/quarried, 5, 2, smashed = TRUE)

	var/turf/legacy_site = locate(8, 10, 1)
	var/obj/structure/simple_door/key_door/anyone/roman/legacy = new(legacy_site)
	legacy.inner_dir = SOUTH
	legacy = roman_probe_reload(legacy, legacy_site)
	roman_probe_check(istype(legacy), "normal save-entry reader restores a legacy door")
	if (!legacy)
		return
	builder.forceMove(get_step(legacy_site, SOUTH))
	roman_probe_hold(builder, hammer)
	legacy.attackby(hammer, builder)
	roman_probe_check(QDELETED(legacy) && roman_probe_count(legacy_site, /obj/item/stack/material/stone) == 3, "legacy door keeps its ordinary stone salvage")

/proc/roman_probe_case(mob/living/human/builder, obj/item/hammer, turf/site, stock_type, cost, expected, worn = FALSE, smashed = FALSE)
	var/obj/item/stack/material/stock = new stock_type(null, cost + 4, FALSE)
	builder.forceMove(site)
	roman_probe_hold(builder, stock)
	stock.material.generate_recipes_civs(faction = "crustacean", user = builder)
	stock.recipes = stock.material.recipes
	var/list/selected = agent_find_recipe(stock, "construction/roman door")
	var/datum/stack_recipe/choice = selected?["recipe"]
	roman_probe_check(choice && choice.req_amount == cost, "configured Roman door recipe for [stock_type] costs [cost]")
	if (!choice)
		return
	stock.produce_recipe(choice, 1, builder, recheck_source = TRUE)
	var/obj/structure/simple_door/key_door/anyone/roman/door = locate() in site
	roman_probe_check(door && stock.amount == 4, "crafting really debits [cost] from [stock_type]")
	if (!door)
		return
	sleep(3)
	door.inner_dir = SOUTH
	door = roman_probe_reload(door, site)
	roman_probe_check(istype(door), "normal save-entry reader restores the Roman door")
	if (!door)
		return
	builder.forceMove(get_step(site, SOUTH))
	roman_probe_hold(builder, hammer)
	if (smashed)
		door.update_damage(-door.health)
		roman_probe_check(QDELETED(door) && roman_probe_count(site, /obj/item/stack/material/stone) == expected && !roman_probe_count(site, stock_type), "damage keeps the usual ordinary stone rubble")
		return
	if (worn)
		door.health = door.initial_health * 0.5
		spawn(3)
			builder.forceMove(get_step(site, WEST))
		door.attackby(hammer, builder)
		roman_probe_check(!QDELETED(door) && !roman_probe_count(site), "moving during the held hammer action drops no salvage")
		builder.forceMove(get_step(site, SOUTH))
	door.attackby(hammer, builder)
	var/units = roman_probe_count(site, stock_type)
	var/total = roman_probe_count(site)
	for (var/obj/item/stack/material/output in site)
		if (output.type == stock_type && stock.stack_compatible(output) && output.stack_compatible(stock))
			output.transfer_to(stock)
	roman_probe_check(QDELETED(door) && units == expected && total == expected && stock.amount == 4 + expected, "hammer returns [expected] units that stack with [stock_type] after reload (found [units])")

/proc/roman_probe_reload(obj/structure/simple_door/door, turf/site)
	var/map_storage/storage = new("roman_salvage_probe")
	storage.saving_z = site.z
	var/savefile/saved = new()
	saved["/format_version"] << 2
	var/ref = storage.BuildVarDirectory(saved, door, 1)
	qdel(door)
	storage.clear_bookkeeping()
	var/obj/structure/simple_door/restored = storage.Load_Entry(saved, ref, starting_loc = site)
	restored?.after_load()
	return restored

/proc/roman_probe_count(turf/site, stock_type)
	. = 0
	for (var/obj/item/stack/material/output in site)
		if (!QDELETED(output) && (!stock_type || output.type == stock_type))
			. += output.amount
