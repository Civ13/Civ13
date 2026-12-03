// Native controls for the common sheet-metal forge after recipe selection.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 3
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/forge_probe/New()
	return

/mob/living/human/forge_probe
	New()
		return
	incapacitated(incapacitation_flags = INCAPACITATION_DEFAULT)
		return FALSE
	update_icons()
		return

var/forge_probe_failures = 0
var/forge_probe_runtime = FALSE

/world/Error(exception/E)
	forge_probe_runtime = TRUE
	world.log << "runtime error [E] [E.file]:[E.line]"

/proc/forge_probe_check(condition, label)
	if (!condition)
		forge_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/forge_probe_run()
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/forge_probe
		map.ordinal_age = 2
		map.faction_baseline_era["forge_probe"] = 0
		map.ensure_node_entry("forge_probe", "basic_tools")[RNODE_ENTRY_STATUS] = RNODE_DONE
		var/turf/bench_turf = locate(2, 1, 1)
		var/turf/stock_turf = locate(4, 1, 1)
		var/obj/structure/anvil/A = new(bench_turf)
		var/mob/living/human/forge_probe/H = new(locate(1, 1, 1))
		H.civilization = "forge_probe"
		H.hand = FALSE
		var/obj/item/stack/material/iron/S = new(H, 8, FALSE)

		// The stock was placed elsewhere before the selected recipe can start.
		S.forceMove(stock_turf)
		A.forge_stack_recipe(S, H, H, "axes", 6, "iron", "Hatchet Head - ")
		forge_probe_check(S.loc == stock_turf && S.amount == 8 && !(locate(/obj/item/weapon/material/part/axehead/hatchet) in bench_turf), "stock set down before forging is left intact")
		for (var/obj/item/weapon/material/part/axehead/hatchet/R in bench_turf)
			qdel(R)
		S.amount = 8

		// A forced move can relocate the stack without clearing the cached hand slot.
		S.forceMove(H)
		H.r_hand = S
		spawn(1)
			S.forceMove(stock_turf)
		A.forge_stack_recipe(S, H, H, "axes", 6, "iron", "Hatchet Head - ")
		forge_probe_check(S.loc == stock_turf && S.amount == 8 && !(locate(/obj/item/weapon/material/part/axehead/hatchet) in bench_turf), "stock moved during forging is left intact")
		forge_probe_check(!A.in_use && A.icon_state == "iron_anvil", "the interrupted anvil is ready to be used again")
		for (var/obj/item/weapon/material/part/axehead/hatchet/R in bench_turf)
			qdel(R)
		S.amount = 8

		S.forceMove(H)
		H.r_hand = S
		A.forge_stack_recipe(S, H, H, "axes", 6, "iron", "Hatchet Head - ")
		var/obj/item/weapon/material/part/axehead/hatchet/head = locate() in bench_turf
		forge_probe_check(S.loc == H && S.amount == 5 && head && !A.in_use, "holding the stock through the wait still forges one head for three sheets")
	catch (var/exception/E)
		forge_probe_check(FALSE, "exception [E] [E.file]:[E.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = forge_probe_failures, "runtime_error" = forge_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	spawn(0)
		forge_probe_run()
