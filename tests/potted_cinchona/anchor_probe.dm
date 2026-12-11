// Native: potting and emptying are not meant to unfasten a planter.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/planter_anchor_probe/New()
	map = src

var/planter_anchor_checks = 0
var/planter_anchor_failures = 0
var/planter_anchor_runtime = FALSE

/proc/planter_anchor_check(condition, label)
	planter_anchor_checks++
	if (!condition)
		planter_anchor_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	planter_anchor_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		Master.start_timer_loop()
		new /obj/map_metadata/planter_anchor_probe
		planter_anchor_trial(/obj/structure/plant_pot/clay/light, TRUE, 2)
		planter_anchor_trial(/obj/structure/plant_pot/medium_planter/clay/yellow, TRUE, 4)
		planter_anchor_trial(/obj/structure/plant_pot/clay/light, FALSE, 6)
		planter_old_seed_trial()
	catch (var/exception/e)
		planter_anchor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = planter_anchor_checks, "failures" = planter_anchor_failures, "runtime_error" = planter_anchor_runtime, "commit" = world.params["tested_commit"], "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/planter_anchor_trial(pot_type, fixed, x)
	var/turf/site = locate(x, 3, 1)
	var/mob/living/human/U = new(locate(x, 2, 1))
	var/obj/structure/plant_pot/P = new pot_type(site)
	P.anchored = fixed
	var/obj/item/stack/farming/seeds/apple/seeds = new
	seeds.amount = 3
	seeds.strain_name = "Orchard Selection"
	seeds.strain_named = TRUE
	seeds.gene_yield = 3
	seeds.gene_hardiness = 1
	seeds.strain_purity = 2
	seeds.radiation = 6
	seeds.update_strain_name()
	var/obj/item/weapon/material/trowel/tool = new
	var/label = "[pot_type], fixed=[fixed]"
	planter_anchor_check(U.put_in_active_hand(seeds), "[label]: planter can be seeded by hand")
	P.attackby(seeds, U)
	var/obj/structure/plant_pot/planted = locate() in site
	planter_anchor_check(planted && planted != P && planted.filled_type == seeds.type && seeds.amount == 2, "[label]: one seed makes the chosen plant")
	planter_anchor_check(planted && planted.anchored == fixed, "[label]: planting preserves whether the pot is fastened")
	if (!planted)
		return
	if (x == 4)
		planted = planter_seed_reload(planted, site)
		planter_anchor_check(planted && planted.filled_type == seeds.type, "the filled planter survives a real save and reload")
		if (!planted)
			return
	// Test removal independently, even if the first replacement lost its anchor.
	planted.anchored = fixed
	U.drop_from_inventory(seeds)
	planter_anchor_check(U.put_in_active_hand(tool), "[label]: trowel is ready")
	planted.attackby(tool, U)
	var/obj/structure/plant_pot/empty = locate() in site
	var/obj/item/stack/farming/seeds/apple/returned = locate() in site
	planter_anchor_check(empty && empty != planted && !empty.filled_type && returned && returned.amount == 1, "[label]: trowel empties the pot and gives one seed back")
	planter_anchor_check(empty && empty.anchored == fixed, "[label]: troweling preserves whether the pot is fastened")
	planter_anchor_check(returned && crop_genes_same(seeds, returned) && returned.radiation == seeds.radiation && returned.name == seeds.name, "[label]: troweling returns the original named strain and traits")
	if (returned)
		returned.merge(seeds)
	planter_anchor_check(QDELETED(returned) && seeds.amount == 3, "[label]: the recovered seed merges back into the original stock")

/proc/planter_seed_reload(obj/structure/plant_pot/planted, turf/site)
	var/savefile/file = new("planter-seed.sav")
	file["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(file, planted, 1)
	file.Flush()
	del(file)
	qdel(planted)
	file = new("planter-seed.sav")
	map_storage.clear_bookkeeping()
	var/obj/structure/plant_pot/reloaded = map_storage.Load_Entry(file, ref, starting_loc = site)
	reloaded?.after_load()
	del(file)
	return reloaded

/proc/planter_old_seed_trial()
	var/turf/site = locate(7, 5, 1)
	var/mob/living/human/worker = new(locate(7, 4, 1))
	var/obj/structure/plant_pot/clay/light/filled/pot = new(site)
	pot.filled_type = /obj/item/stack/farming/seeds/apple
	var/obj/item/weapon/material/trowel/tool = new
	worker.put_in_active_hand(tool)
	pot.attackby(tool, worker)
	var/obj/item/stack/farming/seeds/apple/returned = locate() in site
	planter_anchor_check(returned && returned.amount == 1 && !returned.strain_name && !crop_gene_total(returned), "a legacy plant without a seed receipt returns one common seed")
