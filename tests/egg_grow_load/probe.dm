// Native probe: a reloaded incubating egg resumes growing once
// Run: python3 tests/ecology_spawning/run_linux.py . tests/egg_grow_load/probe.dm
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
/proc/probe_roundtrip_egg(obj/item/egg, turf/site)
	var/savefile/F = new
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, egg, 1)
	map_storage.clear_bookkeeping()
	var/obj/item/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored.after_load()
	map_storage.clear_bookkeeping()
	return restored

/proc/probe_laid_egg_checks()
	var/turf/site = locate(4, 4, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/egg/C = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/T = new(site)
	probe_check(!C.growing && !T.growing, "eggs laid without a male start inactive")
	new /mob/living/simple_animal/rooster(site)
	new /mob/living/simple_animal/turkey_m(site)
	var/obj/item/weapon/reagent_containers/food/snacks/egg/fresh_c = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/fresh_t = new(site)
	var/obj/item/weapon/reagent_containers/food/snacks/egg/incubating_c = probe_roundtrip_egg(fresh_c, site)
	var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/incubating_t = probe_roundtrip_egg(fresh_t, site)
	var/obj/item/weapon/reagent_containers/food/snacks/egg/restored_c = probe_roundtrip_egg(C, site)
	var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/restored_t = probe_roundtrip_egg(T, site)
	sleep(55)
	probe_check(!C.growing && !T.growing && !C.amount_grown && !T.amount_grown, "a male arriving later leaves both original eggs inactive")
	probe_check(fresh_c.growing && fresh_c.amount_grown == 2 && fresh_t.growing && fresh_t.amount_grown == 2, "new eggs laid beside the males incubate normally")
	probe_check(incubating_c.growing && incubating_c.amount_grown == fresh_c.amount_grown && incubating_t.growing && incubating_t.amount_grown == fresh_t.amount_grown, "eggs already incubating resume once from their saved progress")
	probe_check(restored_c != C && !restored_c.growing && !restored_c.amount_grown, "an inactive chicken egg stays inactive after a reload beside a rooster")
	probe_check(restored_t != T && !restored_t.growing && !restored_t.amount_grown, "an inactive turkey egg stays inactive after a reload beside a tom")
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/item/weapon/reagent_containers/food/snacks/turkeyegg/T = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/turkeyegg)
			T.growing = TRUE
			T.after_load()
			T.after_load()
			var/obj/item/weapon/reagent_containers/food/snacks/egg/C = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/egg)
			C.growing = TRUE
			C.after_load()
			C.after_load()
			var/obj/item/weapon/reagent_containers/food/snacks/egg/R = probe_restore(/obj/item/weapon/reagent_containers/food/snacks/egg)
			R.growing = TRUE
			R.grow_loop = TRUE
			R.after_load()
			sleep(125)
			probe_check(T.amount_grown == 2, "turkey egg grows once per 5 s after load ([T.amount_grown])")
			probe_check(C.amount_grown == 3, "chicken egg grows once per 4 s after load ([C.amount_grown])")
			probe_check(R.amount_grown == 0, "an egg whose loop already runs is not given a second one")
			probe_check(!("grow_loop" in T.get_saved_vars()), "loop guard is not saved")
			probe_laid_egg_checks()
		catch(var/exception/e)
			probe_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = probe_failures, "runtime_error" = probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
