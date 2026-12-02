// Native probe for livestock lines (code/modules/1713/livestock_genetics.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/livestock_genetics/probe.dm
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
/mob/living/simple_animal/cattle/cow/lg_probe/New()
	return
/mob/living/simple_animal/cattle/bull/lg_probe/New()
	return
/mob/living/simple_animal/chicken/lg_probe/New()
	return
/mob/living/simple_animal/chick/lg_probe/New()
	return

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
		lg_checks()
		GLOB.stat_set_event = new
		if (!all_species.len)
			makeDatumRefLists()
		if (!research_nodes.len)
			build_research_tree()
		lg_straw_age_checks()
	catch(var/exception/e)
		lg_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lg_failures, "runtime_error" = lg_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lg_checks()
	var/mob/living/simple_animal/cattle/cow/lg_probe/cow = new(locate(2, 2, 1))
	var/mob/living/simple_animal/cattle/bull/lg_probe/bull = new(locate(3, 2, 1))
	lg_check(livestock_kind(cow) == "cattle" && livestock_female(cow) && !livestock_female(bull), "cattle are livestock; the cow is the female")
	cow.livestock_traits()
	lg_check(cow.stock_productivity >= 35 && cow.stock_productivity <= 65 && cow.stock_constitution >= 35, "a new animal rolls a middling line ([cow.stock_productivity], [cow.stock_constitution])")
	var/p = cow.stock_productivity
	cow.livestock_traits()
	lg_check(cow.stock_productivity == p, "a line is rolled once")
	cow.stock_productivity = 80
	cow.stock_constitution = 70
	bull.stock_productivity = 70
	bull.stock_constitution = 60
	bull.stock_generation = 2
	lg_check(cow.livestock_conceive(bull) && cow.stock_sire_productivity == 70, "the dam notes the sire at conception")
	var/mob/living/simple_animal/cattle/cow/lg_probe/calf = new(locate(2, 3, 1))
	lg_check(cow.livestock_offspring(calf), "a birth passes the line on")
	lg_check(calf.stock_productivity >= 70 && calf.stock_productivity <= 80, "the calf's yield is the parents' mean plus or minus 5 ([calf.stock_productivity])")
	lg_check(calf.stock_constitution >= 60 && calf.stock_constitution <= 70, "the calf's constitution too ([calf.stock_constitution])")
	lg_check(calf.stock_generation == 3, "the calf is one generation on from its parents")
	lg_check(!cow.stock_sire_productivity, "the dam forgets the sire after the birth")
	lg_check(calf.maxHealth > initial(calf.maxHealth), "a strong constitution gives more health ([calf.maxHealth])")
	var/mob/living/simple_animal/cattle/cow/lg_probe/weak = new(locate(4, 3, 1))
	weak.stock_productivity = 20
	weak.stock_constitution = 20
	weak.livestock_apply_constitution()
	lg_check(weak.maxHealth < initial(weak.maxHealth), "a weak constitution gives less health")
	lg_check(abs(cow.livestock_yield(10) - 13) < 0.01 && abs(weak.livestock_yield(10) - 7) < 0.01, "yield scales milk 0.7 to 1.3")
	lg_check(cow.livestock_meat_bonus() > 0.29 && weak.livestock_meat_bonus() < -0.29, "yield adds to or takes from the carcass")
	lg_check(cow.livestock_crowd_cap(5) == 6 && weak.livestock_crowd_cap(5) == 5, "a hardy animal puts up with one more neighbour")
	var/count = 0
	for (var/i = 1 to 1000)
		count += cow.livestock_yield_count(1)
	lg_check(count > 1200 && count < 1400, "wool from a good line averages 1.3 ([count]/1000)")
	// Hens and chicks.
	var/mob/living/simple_animal/chicken/lg_probe/hen = new(locate(6, 2, 1))
	hen.stock_productivity = 80
	hen.stock_constitution = 50
	lg_check(hen.livestock_lay_interval(120) == 84, "a good hen lays more often")
	var/obj/item/weapon/reagent_containers/food/snacks/egg/E = new(locate(10, 7, 1))
	hen.livestock_lay_egg(E)
	lg_check(E.stock_productivity == 80, "an egg carries its hen's line")
	var/mob/living/simple_animal/chick/lg_probe/chick = new(locate(7, 2, 1))
	E.livestock_hatch(chick)
	lg_check(chick.stock_productivity >= 75 && chick.stock_generation == 1, "a chick takes after its hen")
	var/mob/living/simple_animal/chicken/lg_probe/grown = new(locate(8, 2, 1))
	livestock_copy_line(chick, grown)
	lg_check(grown.stock_productivity == chick.stock_productivity, "a chick keeps its line when grown")
	// Artificial insemination.
	var/obj/item/semen_straw/S = new(locate(5, 5, 1))
	S.kind = "cattle"
	S.sire_productivity = 75
	S.sire_constitution = 55
	S.drawn_at = world.realtime
	lg_check(S.fresh(), "a filled straw is fresh")
	S.drawn_at = world.realtime - 80000
	lg_check(!S.fresh(), "a straw spoils after two hours out of the cold")
	var/obj/item/weapon/storage/cold_flask/F = new(locate(5, 5, 1))
	S.loc = F
	lg_check(S.fresh(), "a straw in a cold flask keeps for days")
	var/saved = issaved(cow.stock_productivity) && issaved(cow.stock_constitution) && issaved(cow.stock_generation) && issaved(cow.stock_sire_productivity) && issaved(E.stock_productivity) && issaved(S.drawn_at)
	lg_check(saved, "lines are saved fields")


/proc/lg_straw_age_checks()
	var/mob/living/human/farmer = new(locate(8, 5, 1))
	lg_check(crafting_node_allowed(farmer, "artificial_insemination"), "the farmer knows how to use the straw")
	for (var/list/herd in list(
		list("cattle", /mob/living/simple_animal/cattle/bull, /mob/living/simple_animal/cattle/cow, "calf"),
		list("pig", /mob/living/simple_animal/pig_boar, /mob/living/simple_animal/pig_gilt, "piglet"),
		list("goat", /mob/living/simple_animal/goat, /mob/living/simple_animal/goat/female, "lamb"),
		list("sheep", /mob/living/simple_animal/sheep, /mob/living/simple_animal/sheep/female, "lamb")))
		lg_straw_pair(farmer, herd, TRUE)
		lg_straw_pair(farmer, herd, FALSE)

/proc/lg_straw_pair(mob/living/human/farmer, list/herd, young)
	var/sire_type = herd[2]
	var/dam_type = herd[3]
	var/mob/living/simple_animal/sire = new sire_type(locate(9, 5, 1))
	var/mob/living/simple_animal/dam = new dam_type(locate(8, 6, 1))
	sire.wild = FALSE
	dam.wild = FALSE
	sire.vars[herd[4]] = young
	dam.vars[herd[4]] = young
	var/obj/item/semen_straw/straw = new(get_turf(farmer))
	farmer.put_in_active_hand(straw)
	straw.attack(sire, farmer)
	lg_check(young ? !straw.kind : straw.kind == herd[1], "[herd[1]]: [young ? "young" : "grown"] sire and empty straw")
	// A previously filled straw lets us test the dam independently of the sire.
	straw.kind = herd[1]
	straw.drawn_at = world.realtime
	straw.attack(dam, farmer)
	lg_check(!!dam.vars["pregnant"] == !young && !!QDELETED(straw) == !young, "[herd[1]]: [young ? "young" : "grown"] dam and filled straw")
	if (!QDELETED(straw))
		farmer.drop_from_inventory(straw)
		qdel(straw)
	qdel(sire)
	qdel(dam)
