// Isolated native test of eating one actual animal-fat bite and digesting it.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 4
	maxy = 4
	maxz = 1
	turf = /turf/floor/plating

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/obj/map_metadata/animal_fat_probe/New()
	return

/mob/living/human/animal_fat_probe/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	ingested = new /datum/reagents/metabolism(500, src, CHEM_INGEST)
	reagents = new /datum/reagents(100, src)

/mob/living/human/animal_fat_probe/update_icons()
	return

var/animal_fat_failures = 0
var/animal_fat_runtime_error = FALSE

/world/Error(exception/e)
	animal_fat_runtime_error = TRUE
	world.log << "[e] [e.file]:[e.line]"

/proc/animal_fat_check(condition, label)
	if (!condition)
		animal_fat_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.destroyed_event = new /decl/observ/destroyed
		map = new /obj/map_metadata/animal_fat_probe
		animal_fat_checks()
	catch (var/exception/e)
		animal_fat_check(FALSE, "[e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = animal_fat_failures, "runtime_error" = animal_fat_runtime_error, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/animal_fat_checks()
	var/turf/T = locate(2, 2, 1)
	var/mob/living/human/animal_fat_probe/H = new(T)
	H.nutrition = 0
	H.diet_reserves = list("carbohydrate" = 0, "protein" = 0, "fat" = 0, "vitamins" = 0)
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/A = new(T)
	animal_fat_check(A.raw && A.reagents.get_reagent_amount("lard") == 10, "raw animal fat keeps its original ten units of lard")
	animal_fat_check(findtext(H.diet_food_summary(A), "fat"), "the real item reports fat in its nutrition summary")
	A.take_food_bite(H, A.bitesize)
	var/swallowed = H.ingested.get_reagent_amount("lard")
	animal_fat_check(swallowed > 0 && A.reagents.get_reagent_amount("lard") == 10 - swallowed && H.diet_reserves["fat"] == 0, "only the bite is swallowed and no fat is credited before digestion")
	for (var/i in 1 to 100)
		if (H.ingested.total_volume <= 0)
			break
		H.ingested.metabolize()
	animal_fat_check(H.ingested.total_volume <= 0 && abs(H.diet_reserves["fat"] - 15 * swallowed) < 0.01, "digestion adds only the swallowed animal fat to the fat reserve")
	animal_fat_check(H.diet_reserves["carbohydrate"] == 0 && H.diet_reserves["protein"] == 0 && H.diet_reserves["vitamins"] == 0, "digesting raw fat does not increase other nutrient reserves")
	animal_fat_check(abs(H.nutrition - 15 * swallowed) < 0.01, "lard fills hunger at the same per-unit rate as butter")
