// Native probe: reloaded pots do not refill and sap ferments once
// Run: python3 tests/ecology_spawning/run_linux.py . tests/palmsap_load/probe.dm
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
var/probe_failures = 0
var/probe_runtime_error = FALSE
/proc/probe_check(condition, label)
	if (!condition)
		probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/probe_restore(type)
	persistence_saved_atom_construction = TRUE
	var/atom/A = new type(locate(2, 2, 1))
	persistence_saved_atom_construction = FALSE
	return A
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/amphora/wine/W = probe_restore(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/amphora/wine)
			probe_check(W.reagents.total_volume == 0, "restored wine amphora is not refilled ([W.reagents.total_volume])")
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/amphora/water/A = probe_restore(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/amphora/water)
			probe_check(A.reagents.total_volume == 0, "restored water amphora is not refilled")
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/amphora/wine/N = new(locate(2, 2, 1))
			probe_check(N.reagents.total_volume == 120, "a new wine amphora is filled")
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap/done = probe_restore(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap)
			done.after_load()
			probe_check(done.icon_state == "tribalpot" && done.volume == 60 && !done.ferment_loop, "a fermented pot stays fermented and starts nothing")
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap/sap = probe_restore(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap)
			sap.icon_state = "tribalpot_sap"
			sap.after_load()
			sap.after_load()
			probe_check(sap.ferment_loop, "a pot saved with sap resumes fermenting")
			var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/palmsap/fresh = new(locate(2, 2, 1))
			probe_check(fresh.icon_state == "tribalpot_sap" && fresh.ferment_loop, "a new pot starts with sap and ferments")
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
