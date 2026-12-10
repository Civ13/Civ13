// Native probe for the real timed casing-and-mince interaction.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/stuffing_probe/New()
	return
/mob/living/human/stuffing_fixture/New()
	return
/mob/living/human/stuffing_fixture/update_icons()
	return
var/stuffing_failures = 0
var/stuffing_runtime_error = FALSE
/proc/stuffing_check(condition, label)
	if (!condition)
		stuffing_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	stuffing_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/stuffing_probe
		initialize_chemical_reactions()
		stuffing_checks()
	catch(var/exception/e)
		stuffing_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = stuffing_failures, "runtime_error" = stuffing_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/stuffing_checks()
	stuffing_case("plain")
	stuffing_case("partial")
	stuffing_case("spoils")
	stuffing_case("walk")

/proc/stuffing_case(mode)
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/stuffing_fixture/cook = new(site)
	var/obj/item/stack/sausagecasing/casing = new(locate(4, 5, 1), 2, FALSE)
	var/obj/item/weapon/reagent_containers/food/snacks/mince/mince = new(cook)
	cook.hand = TRUE
	cook.l_hand = mince
	if (mode != "plain")
		mince.decaytimer = mince.decay / 4
		mince.reagents.remove_reagent("protein", 1)
		mince.reagents.add_reagent("sodiumchloride", 0.25, safety = TRUE)
	if (mode == "spoils")
		spawn(3)
			mince.decaytimer = mince.decay / 2
			mince.rot()
	else if (mode == "walk")
		spawn(3)
			cook.forceMove(locate(2, 4, 1))
	casing.attackby(mince, cook)
	var/obj/item/weapon/reagent_containers/food/snacks/sausage/sausage = locate() in site
	if (mode == "walk")
		stuffing_check(!sausage && !(locate(/obj/item/weapon/reagent_containers/food/snacks/sausage) in cook.loc) && !QDELETED(mince) && mince.loc == cook && casing.amount == 2 && mince.reagents.total_volume == 1.25, "an interrupted stuffing keeps both ingredients and makes no sausage")
	else
		stuffing_check(sausage && sausage.raw && casing.amount == 1 && QDELETED(mince), "[mode]: stuffing spends one casing and the mince to make one raw sausage")
		if (sausage)
			var/protein = sausage.reagents.get_reagent_amount("protein")
			var/salt = sausage.reagents.get_reagent_amount("sodiumchloride")
			var/spoilage = sausage.reagents.get_reagent_amount("food_poisoning")
			var/total = sausage.reagents.total_volume
			switch (mode)
				if ("plain")
					stuffing_check(protein == 2 && total == 2 && !sausage.rotten && !sausage.decaytimer, "plain mince produces a fresh sausage containing only its two units of protein")
				if ("partial")
					stuffing_check(protein == 1 && salt == 0.25 && total == 1.25, "the sausage keeps only the remaining mince and its salt")
					stuffing_check(!sausage.rotten && sausage.decaytimer == sausage.decay / 4, "stuffing keeps the mince's relative freshness")
				if ("spoils")
					stuffing_check(!protein && salt == 0.25 && spoilage == 1 && total == 1.25, "spoilage contents carry through exactly once")
					stuffing_check(sausage.rotten && sausage.decaytimer == sausage.decay / 2, "mince that spoils during the wait stays spoiled")
			qdel(sausage)
	qdel(casing)
	qdel(cook)
