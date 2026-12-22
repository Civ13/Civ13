// Exercises the ordinary mill attack path and its real, delayed batch callback.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/large_mill_probe/New()
	map = src

/obj/map_metadata/large_mill_probe/is_node_done(faction, node_id)
	return node_id == "watermills"

/obj/structure/mill/large/mill_probe
	var/list/completions = list()

/obj/structure/mill/large/mill_probe/finish_work()
	completions += world.time
	return ..()

var/large_mill_failures = 0
var/large_mill_runtime_error = FALSE

/proc/large_mill_check(condition, label)
	if (!condition)
		large_mill_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	large_mill_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/large_mill_probe
		build_research_tree()
		large_mill_save_case()
	catch(var/exception/e)
		large_mill_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = large_mill_failures, "runtime_error" = large_mill_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/large_mill_save_case()
	basic_crafting_recipes |= "/obj/structure/mill/large/mill_probe"
	var/turf/mill_tile = locate(4, 4, 1)
	var/mob/living/human/H = new(locate(4, 3, 1))
	var/obj/structure/mill/large/mill_probe/M = new(mill_tile)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/wheat/W = new(get_turf(H))
	large_mill_check(H.put_in_active_hand(W), "the miller holds the first wheat")
	M.attackby(W, H)
	large_mill_check(M.current_material == W && M.current_work && !H.get_active_hand(), "the ordinary click pays for the first batch")
	M.before_save()
	large_mill_check(M.completions.len == 1 && QDELETED(W) && !M.current_work, "saving completes the first paid batch once")
	sleep(20)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/barley/B = new(get_turf(H))
	large_mill_check(H.put_in_active_hand(B), "the miller holds barley for a fresh batch after saving")
	var/start_second = world.time
	M.attackby(B, H)
	large_mill_check(M.current_material == B && M.current_work, "the fresh batch starts normally")
	sleep(70)
	var/flour_count = 0
	var/barley_count = 0
	for (var/obj/item/weapon/reagent_containers/food/condiment/flour/F in mill_tile)
		if (istype(F, /obj/item/weapon/reagent_containers/food/condiment/flour/barleyflour))
			barley_count++
		else
			flour_count++
	large_mill_check(flour_count == 1 && barley_count == 1 && !M.current_work, "both paid batches yield exactly one correct product")
	large_mill_check(M.completions.len == 2 && M.completions[2] >= start_second + 31, "the callback from before the save never finishes the fresh batch ([jointext(M.completions, ",")])")
	// Grain in a mill that is destroyed while grinding is left on its tile.
	var/obj/item/weapon/reagent_containers/food/snacks/grown/oat/O = new(get_turf(H))
	large_mill_check(H.put_in_active_hand(O), "the miller holds oats for a third batch")
	M.attackby(O, H)
	large_mill_check(M.current_material == O && O.loc == M, "the grain being ground is inside the mill")
	qdel(M)
	large_mill_check(!QDELETED(O) && O.loc == mill_tile, "destroying the mill leaves its unground grain on the tile")
