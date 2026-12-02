// Native probe for a cow conceiving while a farmer is using a straw.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/livestock_genetics/overlap_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/lg_probe/New()
	return
/obj/map_metadata/lg_probe/is_node_done(faction, node_id)
	return node_id == "artificial_insemination"
/obj/map_metadata/lg_probe/recipe_knowledge_enabled()
	return FALSE
/obj/map_metadata/lg_probe/book_research_enabled()
	return FALSE
var/lg_failures = 0
var/lg_runtime_error = FALSE
/proc/lg_check(condition, label)
	if (!condition)
		lg_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	lg_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/lg_probe
		GLOB.stat_set_event = new
		if (!all_species.len)
			makeDatumRefLists()
		if (!research_nodes.len)
			build_research_tree()
		lg_overlap_checks()
	catch(var/exception/e)
		lg_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lg_failures, "runtime_error" = lg_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lg_overlap_checks()
	var/mob/living/human/farmer = new(locate(7, 5, 1))
	var/mob/living/simple_animal/cattle/cow/dam = new(locate(8, 5, 1))
	var/mob/living/simple_animal/cattle/bull/sire = new(locate(9, 5, 1))
	dam.wild = FALSE
	sire.stock_productivity = 74
	sire.stock_constitution = 65
	sire.stock_generation = 3
	var/obj/item/semen_straw/straw = new(get_turf(farmer))
	straw.kind = "cattle"
	straw.sire_productivity = 29
	straw.sire_constitution = 35
	straw.sire_generation = 2
	straw.drawn_at = world.realtime
	farmer.put_in_active_hand(straw)
	spawn(3)
		lg_check(!farmer.may_do_after && !dam.pregnant, "the farmer has begun the timed action on a nonpregnant cow")
		dam.Life()
		lg_check(dam.pregnant && dam.stock_sire_productivity == 74, "the adjacent bull sires a pregnancy during the action")
		dam.Life()
		lg_check(dam.birthCountdown == 599, "the natural pregnancy advances before the farmer finishes")
	straw.attack(dam, farmer)
	lg_check(!QDELETED(straw) && farmer.get_active_hand() == straw, "the farmer retains the unused straw")
	lg_check(dam.stock_sire_productivity == 74 && dam.stock_sire_constitution == 65 && dam.stock_sire_generation == 3, "the existing sire line is preserved")
	lg_check(dam.birthCountdown == 599, "the existing pregnancy countdown is preserved")

	// Independently exercise a target that stays available for the full action.
	var/mob/living/simple_animal/cattle/cow/other = new(locate(7, 6, 1))
	other.wild = FALSE
	if (!QDELETED(straw))
		farmer.drop_from_inventory(straw)
	var/obj/item/semen_straw/control = new(get_turf(farmer))
	control.kind = "cattle"
	control.sire_productivity = 29
	control.sire_constitution = 35
	control.sire_generation = 2
	control.drawn_at = world.realtime
	farmer.put_in_active_hand(control)
	control.attack(other, farmer)
	lg_check(other.pregnant && other.birthCountdown == 600, "a nonpregnant cow starts a new pregnancy")
	lg_check(other.stock_sire_productivity == 29 && other.stock_sire_constitution == 35 && other.stock_sire_generation == 2, "a successful straw transfers the stored sire")
	lg_check(QDELETED(control), "a successful use consumes the straw")
