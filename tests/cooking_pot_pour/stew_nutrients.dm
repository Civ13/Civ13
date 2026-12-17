// A bowl of ordinary stew carries the ingredients' own nutrients, flavours included.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/stew_nutrients_probe/New()
	map = src

var/stew_nutrients_checks = 0
var/stew_nutrients_failures = 0
var/stew_nutrients_runtime_error = FALSE

/proc/stew_nutrients_check(condition, label)
	stew_nutrients_checks++
	if (!condition)
		stew_nutrients_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	stew_nutrients_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/stew_nutrients_close(a, b, tolerance = 0.01)
	if (!isnum(a) || !isnum(b))
		return FALSE
	return abs(a - b) <= tolerance

// An ingredient holding exactly the reagents a check expects, already cooked.
/proc/stew_nutrients_ingredient(obj/structure/pot/pot, item_type, id, amount, flavour)
	var/obj/item/weapon/reagent_containers/food/snacks/F = new item_type(pot)
	F.reagents.clear_reagents()
	var/list/data = null
	if (flavour)
		data = list()
		data[flavour] = 1
	F.reagents.add_reagent(id, amount, data)
	F.boiled = TRUE
	F.raw = FALSE
	return F

// Fills the pot with water and cooks its contents into stew at the current tick.
/proc/stew_nutrients_cook(obj/structure/pot/pot)
	pot.reagents.add_reagent("water", 100)
	pot.state = STATE_BOILING
	pot.stew_ticks = 25
	pot.process()

// Ladles one bowl of stew into cook's right hand and puts it back down.
/proc/stew_nutrients_serve(obj/structure/pot/pot, mob/living/human/cook)
	var/obj/item/kitchen/snack_bowl/bowl = new
	if (!cook.put_in_r_hand(bowl))
		stew_nutrients_check(FALSE, "cook takes a clean bowl")
		return null
	bowl.resolve_attackby(pot, cook)
	var/obj/item/served = cook.r_hand
	if (served != bowl)
		cook.drop_from_inventory(served)
	return served

// The vegetable share of a bowl, and whether it reads as vitamins.
/proc/stew_nutrients_vegetable_checks(obj/item/weapon/reagent_containers/food/snacks/stew_wood/bowl, mob/living/human/cook)
	stew_nutrients_check(stew_nutrients_close(bowl.reagents.get_reagent_amount("nutriment"), 4), "a bowl holds its share of both vegetables")
	var/datum/reagent/nutriment/vegetable_nutriment = diet_find_reagent(bowl.reagents, "nutriment")
	if (!vegetable_nutriment)
		stew_nutrients_check(FALSE, "the bowl holds nutriment")
		return
	var/list/flavours = islist(vegetable_nutriment.data) ? vegetable_nutriment.data : list()
	stew_nutrients_check(("carrot" in flavours) && ("potato" in flavours), "the bowl keeps the vegetable flavours")
	var/list/lineage = diet_lineage_shares(bowl.reagents)
	stew_nutrients_check(stew_nutrients_close(lineage["carrot"], 0.5, 0.05) && stew_nutrients_close(lineage["potato"], 0.5, 0.05), "the bowl reads as half carrot and half potato")
	stew_nutrients_check(stew_nutrients_close(diet_profile_for(vegetable_nutriment)["vitamins"], 0.5, 0.05), "the bowl's nutriment counts as vitamins instead of plain carbohydrate")
	stew_nutrients_check(findtext(cook.diet_food_summary(bowl), "vitamins"), "the bowl tells the cook it holds vitamins")

/proc/check_stew_nutrients(mob/living/human/cook)
	// Two pots never share one batch of stored nutrients.
	var/obj/structure/pot/one = new(locate(1, 6, 1))
	var/obj/structure/pot/two = new(locate(1, 7, 1))
	one.stew_nutrients += list(list("id" = "nutriment", "volume" = 1))
	stew_nutrients_check(two.stew_nutrients.len == 0, "a second pot stores nothing of the first")
	one.discard_pot_liquid()
	stew_nutrients_check(two.stew_nutrients.len == 0, "emptying one pot leaves the other alone")
	qdel(one)
	qdel(two)

	var/obj/structure/oven/fireplace/hearth = new(locate(4, 3, 1))
	hearth.on = TRUE

	// Twelve units of nutriment, six from a carrot and six from a potato.
	var/obj/structure/pot/pot = new(locate(3, 3, 1))
	stew_nutrients_ingredient(pot, /obj/item/weapon/reagent_containers/food/snacks/grown/carrot, "nutriment", 6, "carrot")
	stew_nutrients_ingredient(pot, /obj/item/weapon/reagent_containers/food/snacks/grown/potato, "nutriment", 6, "potato")
	stew_nutrients_cook(pot)
	stew_nutrients_check(pot.state == STATE_STEWING && pot.bowls == 3, "carrot and potato stew fills three bowls")
	stew_nutrients_check(stew_nutrients_close(diet_profile_for(new /datum/reagent/nutriment)["carbohydrate"], 1), "plain nutriment with no flavour is only carbohydrate")

	var/batch_before = json_encode(pot.stew_nutrients)
	var/nutriment_total = 0
	for (var/serving in 1 to 3)
		var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/bowl = stew_nutrients_serve(pot, cook)
		stew_nutrients_check(istype(bowl), "the cook ladles bowl [serving]")
		if (!bowl)
			continue
		// Every bowl reads the same as the first one did.
		stew_nutrients_vegetable_checks(bowl, cook)
		nutriment_total += bowl.reagents.get_reagent_amount("nutriment")
		if (serving == 2)
			stew_nutrients_check(json_encode(pot.stew_nutrients) == batch_before, "ladling leaves the batch's own records alone")
	stew_nutrients_check(stew_nutrients_close(nutriment_total, 12, 0.05), "the three bowls share all twelve units the vegetables held")
	stew_nutrients_check(pot.state == STATE_EMPTY && !pot.stew_nutrients.len, "the empty pot forgets the batch")

	// Six units of protein in the meat and six of nutriment in a potato.
	var/obj/structure/pot/meatpot = new(locate(5, 3, 1))
	stew_nutrients_ingredient(meatpot, /obj/item/weapon/reagent_containers/food/snacks/meat, "protein", 6)
	stew_nutrients_ingredient(meatpot, /obj/item/weapon/reagent_containers/food/snacks/grown/potato, "nutriment", 6, "potato")
	stew_nutrients_cook(meatpot)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/meat = stew_nutrients_serve(meatpot, cook)
	stew_nutrients_check(istype(meat) && stew_nutrients_close(meat.reagents.get_reagent_amount("protein"), 2), "a meat stew bowl holds its share of the meat's protein")
	if (istype(meat))
		stew_nutrients_check(stew_nutrients_close(meat.reagents.get_reagent_amount("nutriment"), 2), "the potato's nutriment comes along too")
		stew_nutrients_check(stew_nutrients_close(diet_lineage_shares(meat.reagents)["meat"], 0.5, 0.05), "the meat counts as meat, not as plain carbohydrate")
		stew_nutrients_check(findtext(cook.diet_food_summary(meat), "fat"), "the bowl tells the cook it holds fat")

	// Meat alone: the bowl keeps the share of nutriment it had and takes the protein.
	var/obj/structure/oven/fireplace/third = new(locate(3, 6, 1))
	third.on = TRUE
	var/obj/structure/pot/meatonly = new(locate(4, 6, 1))
	stew_nutrients_ingredient(meatonly, /obj/item/weapon/reagent_containers/food/snacks/meat, "protein", 6)
	stew_nutrients_cook(meatonly)
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/meat_only = stew_nutrients_serve(meatonly, cook)
	stew_nutrients_check(istype(meat_only) && stew_nutrients_close(meat_only.reagents.get_reagent_amount("protein"), 2), "a bowl of meat alone holds its share of the protein")
	stew_nutrients_check(istype(meat_only) && stew_nutrients_close(meat_only.reagents.get_reagent_amount("nutriment"), 10), "a bowl of meat alone keeps the nutriment it had")

	// A pot cooked before bowls carried flavour keeps the two amounts it stored.
	var/obj/structure/oven/fireplace/second = new(locate(7, 3, 1))
	second.on = TRUE
	var/obj/structure/pot/legacypot = new(locate(6, 3, 1))
	stew_nutrients_ingredient(legacypot, /obj/item/weapon/reagent_containers/food/snacks/grown/carrot, "nutriment", 6, "carrot")
	stew_nutrients_cook(legacypot)
	legacypot.stew_nutrients.Cut()
	legacypot.stew_nutriment = 2
	legacypot.stew_protein = 1
	var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/legacy = stew_nutrients_serve(legacypot, cook)
	stew_nutrients_check(istype(legacy) && stew_nutrients_close(legacy.reagents.get_reagent_amount("nutriment"), 2) && stew_nutrients_close(legacy.reagents.get_reagent_amount("protein"), 1), "an older pot keeps its stored amounts")
	if (istype(legacy))
		stew_nutrients_check(stew_nutrients_close(diet_profile_for(diet_find_reagent(legacy.reagents, "nutriment"))["carbohydrate"], 1), "an older pot still serves plain nutriment")

	qdel(hearth)
	qdel(second)
	qdel(third)
	qdel(pot)
	qdel(meatpot)
	qdel(meatonly)
	qdel(legacypot)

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
		new /obj/map_metadata/stew_nutrients_probe
		var/mob/living/human/cook = new(locate(2, 2, 1))
		cook.hand = 0
		cook.a_intent = I_HELP
		check_stew_nutrients(cook)
	catch(var/exception/e)
		stew_nutrients_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = stew_nutrients_checks, "failures" = stew_nutrients_failures, "runtime_error" = stew_nutrients_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
