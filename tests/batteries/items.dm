// Actual game constructors/APIs, with world/controller startup disabled by runner.
/world
	hub = ""
	hub_password = ""
	maxx = 4
	maxy = 4
	maxz = 1
	turf = /turf
	area = /area
/obj/map_metadata/battery_ci
	New()
		return
var/list/battery_item_errors = list()
/proc/battery_item_check(label, actual, expected)
	var/line = "[label]: [actual] expected [expected]"
	world.log << line
	if (actual != expected) battery_item_errors += line
/proc/run_battery_item_checks()
	GLOB.moved_event = new /decl/observ/moved
	makeDatumRefLists()
	populate_material_list()
	map = new /obj/map_metadata/battery_ci
	map.ordinal_age = 1
	var/list/rows = file2list(file("config/crafting/material_recipes_global.txt"), "\n")
	var/found = 0
	craftlist_lists["global"] = list()
	for (var/line in rows)
		if (!findtext(line, "RECIPE: ") || findtext(line, "//")) continue
		var/list/row = splittext(replacetext(line, "RECIPE: ", ""), ",")
		if (findtext(row[3], "/obj/structure/battery"))
			found++
			battery_item_check("recipe field count", row.len, 13)
			battery_item_check("compiled output", ispath(text2path(row[3]), /obj/structure/battery), TRUE)
			craftlist_lists["global"] += list(row)
	battery_item_check("four recipe tiers", found, 4)
	// Battery assemblies are gated by the Industrial research tree, so the menu
	// check grants the two cell nodes to a probe faction instead of relying on era.
	build_research_tree()
	var/research_faction = "battery_ci"
	for (var/node_id in list("early_cells", "galvanic_cells"))
		var/list/node = map.ensure_node_entry(research_faction, node_id)
		node[RNODE_ENTRY_STATUS] = RNODE_DONE
	var/material/copper/M = get_material_by_name("copper")
	M.generate_recipes_civs(list(200,200,200), "global", research_faction)
	var/count = 0
	for (var/datum/stack_recipe_list/G in M.recipes)
		count += G.recipes.len
	battery_item_check("copper assemblies in production menu", count, 2)
	var/material/lead/LM = get_material_by_name("lead")
	LM.generate_recipes_civs(list(200,200,200), "global", research_faction)
	count = 0
	for (var/datum/stack_recipe_list/G in LM.recipes)
		count += G.recipes.len
	battery_item_check("lead assembly in production menu", count, 1)
	var/turf/T = locate(1,1,1)
	var/obj/structure/battery/B = new(T)
	battery_item_check("crafted jar empty", B.stored_energy, 0)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/clayvase/J = new(T)
	B.attackby(J, null)
	battery_item_check("fired jar consumed into assembly", B.assembled, TRUE)
	var/obj/item/stack/material/iron/I = new(T, 3, FALSE)
	B.attackby(I, null)
	battery_item_check("electrode sheet consumed", I.amount, 2)
	B.attackby(I, null)
	battery_item_check("duplicate electrode not consumed", I.amount, 2)
	var/obj/item/weapon/reagent_containers/glass/beaker/R = new(T)
	R.reagents.add_reagent("grapejuice", 9)
	B.attackby(R, null)
	battery_item_check("insufficient electrolyte no energy", B.stored_energy, 0)
	battery_item_check("insufficient electrolyte retained", R.reagents.get_reagent_amount("grapejuice"), 9)
	R.reagents.add_reagent("grapejuice", 11)
	B.attackby(R, null)
	battery_item_check("primary batch energy", B.stored_energy, 600)
	battery_item_check("electrolyte consumed exactly", R.reagents.get_reagent_amount("grapejuice"), 10)
	B.attackby(R, null)
	battery_item_check("full primary cannot renew", R.reagents.get_reagent_amount("grapejuice"), 10)
	var/obj/structure/battery/lead_acid/L = new(locate(2,1,1))
	R.reagents.add_reagent("sacid", 20)
	L.attackby(R, null)
	battery_item_check("lead-acid commissioned", L.commissioned, TRUE)
	battery_item_check("commissioning grants no energy", L.stored_energy, 0)
	battery_item_check("acid consumed exactly", R.reagents.get_reagent_amount("sacid"), 0)
	var/obj/structure/battery/lithium_ion/LI = new(locate(4,1,1))
	R.reagents.add_reagent("sacid", 20)
	LI.attackby(R, null)
	battery_item_check("lithium-ion ships commissioned", LI.commissioned, TRUE)
	battery_item_check("lithium-ion ships empty", LI.stored_energy, 0)
	battery_item_check("lithium-ion takes no electrolyte", R.reagents.get_reagent_amount("sacid"), 20)
	battery_item_check("lithium-ion outstores lead-acid", LI.energy_capacity > L.energy_capacity, TRUE)
	R.reagents.remove_reagent("sacid", 20)
	qdel(LI)
	L.stored_energy = 123.5
	L.mode = "discharge"
	L.output_power = 10
	var/list/fields = L.get_saved_vars()
	battery_item_check("energy durable field", ("stored_energy" in fields), TRUE)
	battery_item_check("output excluded from save", ("output_power" in fields), FALSE)
	battery_item_check("mode excluded from save", ("mode" in fields), FALSE)
	battery_item_check("wiring excluded from save", ("powersource" in fields), FALSE)
	var/savefile/S = new("battery-state.sav")
	for (var/field in fields) S[field] << L.vars[field]
	var/obj/structure/battery/lead_acid/loaded = new(locate(3,1,1))
	for (var/field in fields) S[field] >> loaded.vars[field]
	battery_item_check("durable energy round trip", loaded.stored_energy, 123.5)
	battery_item_check("load starts off", loaded.mode, "off")
	battery_item_check("load has no output credit", loaded.output_power, 0)
	var/obj/structure/cable/port = new(T)
	B.anchored = TRUE
	B.powersource = port
	port.connections |= B
	B.mode = "discharge"
	B.settle_tick()
	battery_item_check("real source advertises output", port.powerflow, 1)
	B.forceMove(locate(1,2,1))
	battery_item_check("movement detaches source", B.powersource, null)
	battery_item_check("movement removes stale supply", port.powerflow, 0)
	loaded.anchored = TRUE
	loaded.loc = T
	loaded.powersource = port
	port.connections |= loaded
	loaded.mode = "discharge"
	loaded.settle_tick()
	battery_item_check("loaded storage can power circuit", port.powerflow, 10)
	loaded.Destroy()
	battery_item_check("deletion removes stale supply", port.powerflow, 0)
	try
		run_battery_world_save_checks()
	catch (var/exception/e)
		battery_item_errors += "world serializer exception: [e]"
	var/report = battery_item_errors.len ? "[jointext(battery_item_errors, "\n")]\nFAIL" : "BATTERY ITEMS PASS"
	text2file(report, "battery-item-checks.txt")
	shutdown()

// Actual production exporter/preflight/importer in a tiny world. World startup
// is disabled; only deferred garbage deletion is finalized by this adapter.
/proc/run_battery_world_save_checks()
	for (var/obj/O in world)
		if (O == map) continue
		qdel(O)
		del(O)
	map.ID = "BATTERY_CI"
	map.loc = locate(4,4,1)
	// World startup normally assigns the round identity that save validation requires.
	global.game_id = "battery-ci-fixture"
	var/list/types = list(/obj/structure/battery, /obj/structure/battery/pile, /obj/structure/battery/lead_acid)
	// Apart from each other: neighbouring cables join into one circuit on a load.
	var/list/sites = list(locate(1,1,1), locate(4,1,1), locate(1,4,1))
	var/index = 0
	for (var/path in types)
		index++
		var/obj/structure/battery/B = new path(sites[index])
		B.name = "saved battery [index]"
		B.assembled = TRUE
		B.commissioned = TRUE
		B.anchored = TRUE
		B.stored_energy = 123.5 * index
		var/obj/structure/cable/C = new(B.loc)
		B.powersource = C
		C.connections |= B
		B.mode = "discharge"
		B.settle_tick()
		// Record chemical state after prepayment, not the output credit.
		B.stored_energy = 123.5 * index
	battery_item_check("actual world export", map_storage.Save_World(), TRUE)
	battery_item_check("actual world save preflight", map_storage.validate_world_save(), TRUE)
	map_storage.ClearMap()
	for (var/obj/O in world)
		if (O != map) del(O)
	battery_item_check("actual world import", map_storage.Load_World(), TRUE)
	index = 0
	for (var/path in types)
		index++
		var/turf/T = sites[index]
		var/obj/structure/battery/B = locate(path) in T
		battery_item_check("world restored tier [index]", !!B, TRUE)
		if (!B) continue
		battery_item_check("world energy tier [index]", B.stored_energy, 123.5 * index)
		battery_item_check("world commissioned tier [index]", B.commissioned, TRUE)
		battery_item_check("world assembled tier [index]", B.assembled, TRUE)
		battery_item_check("world load mode tier [index]", B.mode, "off")
		battery_item_check("world load output tier [index]", B.available_output(), 0)
		var/obj/structure/cable/C = locate(/obj/structure/cable) in T
		battery_item_check("world restored port tier [index]", !!C, TRUE)
		if (!C) continue
		// The restored battery rejoins its own cable but stays off.
		battery_item_check("world load rejoins cable tier [index]", B.powersource, C)
		battery_item_check("world load connected tier [index]", B.connected(), TRUE)
		C.rebuild_supply()
		battery_item_check("world rebuild no stale output tier [index]", C.powerflow, 0)
		B.mode = "discharge"
		var/prior_energy = B.stored_energy
		B.settle_tick()
		C.rebuild_supply()
		C.rebuild_supply()
		battery_item_check("world reconnect capacity tier [index]", C.powerflow, B.discharge_rate)
		battery_item_check("world reconnect debit tier [index]", B.stored_energy, prior_energy - B.discharge_rate)
