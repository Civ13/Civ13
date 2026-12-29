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

/mob/living/human/diet_tester/New()
	species = new /datum/species/human
	body_build = new /datum/body_build
	ingested = new /datum/reagents/metabolism(500, src, CHEM_INGEST)
	reagents = new /datum/reagents(100, src)
	stats = list("stamina" = list(100, 100))

/mob/living/human/diet_tester
	var/list/diet_heard = list()

/mob/living/human/diet_tester/diet_notify(message)
	diet_heard += message

/obj/map_metadata/diet_tester/New()
	return

/proc/diet_assert(condition, message)
	if (!condition)
		throw EXCEPTION(message)
	world.log << "DIET PASS: [message]"

/proc/diet_close(a, b, epsilon = 0.001)
	return abs(a - b) <= epsilon

/proc/diet_subject(turf/site, start = 0)
	var/mob/living/human/diet_tester/H = new(site)
	H.diet_reserves = list("carbohydrate" = start, "protein" = start, "fat" = start, "vitamins" = start)
	H.nutrition = 0
	var/datum/mind/M = new("diet-[rand(1, 999999)]")
	M.current = H
	H.mind = M
	M.diet_ensure_tastes()
	M.diet_tastes = list() // tests that need tastes set them explicitly
	return H

/proc/diet_eat(mob/living/human/H, id, amount, list/flavour)
	H.ingested.add_reagent(id, amount, flavour ? flavour.Copy() : null)
	for (var/i in 1 to 500)
		if (H.ingested.total_volume <= 0)
			break
		H.ingested.metabolize()

/proc/diet_metabolize(mob/living/human/H)
	for (var/i in 1 to 500)
		if (H.ingested.total_volume <= 0)
			break
		H.ingested.metabolize()

/proc/diet_sum(mob/living/human/H)
	. = 0
	for (var/group in diet_groups)
		. += H.diet_reserves[group]

/world/New()
	OpenPort("none")
	sleep(1)
	try
		text2file(json_encode(list("byond_version" = world.byond_version, "byond_build" = world.byond_build, "network" = "closed", "startup" = "disabled")), "fixture.json")
		var/turf/site = locate(3,3,1)
		map = new /obj/map_metadata/diet_tester

		// Equal intake: one food group versus a balanced spread of the same nutrition.
		var/mob/living/human/narrow = diet_subject(site)
		var/mob/living/human/balanced = diet_subject(site)
		diet_eat(narrow, "nutriment", 8, list("bread" = 1))
		diet_eat(balanced, "nutriment", 2, list("bread" = 1))
		diet_eat(balanced, "nutriment", 2, list("carrot" = 1))
		diet_eat(balanced, "protein", 2)
		diet_eat(balanced, "egg", 2)
		diet_assert(diet_close(narrow.nutrition, 240) && diet_close(balanced.nutrition, 240), "hunger gain unchanged and equal: nutriment_factor times eaten units")
		// A group already at plenty stores no more; the rest is passed (diet/calories.dm).
		diet_assert(narrow.diet_reserves["carbohydrate"] >= DIET_PLENTY && narrow.diet_reserves["carbohydrate"] < DIET_RESERVE_CAP && diet_close(diet_sum(balanced), 240), "nutrient reserves conserve the eaten nutrition up to plenty")
		diet_assert(narrow.diet_adequate_groups() == 1 && balanced.diet_adequate_groups() == 4, "balanced spread covers every group")
		diet_assert(balanced.diet_capacity_bonus() > narrow.diet_capacity_bonus(), "balanced diet raises capacity over equal narrow intake")

		// Swallowed food is not a training bonus until it actually digests.
		var/mob/living/human/trainee = diet_subject(site, DIET_ADEQUATE)
		trainee.stats["strength"] = list(60, 60)
		trainee.ingested.add_reagent("protein", 5)
		diet_assert(diet_close(trainee.diet_fitness_bonus(), 0.10), "undigested protein does not raise the fitness bonus")
		diet_metabolize(trainee)
		diet_assert(diet_close(trainee.diet_fitness_bonus(), 0.30) && trainee.stats["strength"][2] == 60, "digested protein improves training without passively raising strength")
		diet_assert(findtext(trainee.diet_status_text(), "Fitness training: +30%"), "Check Diet reports the applied training bonus")
		trainee.diet_reserves["vitamins"] = 0
		diet_assert(diet_close(trainee.diet_fitness_bonus(), 0.20), "protein alone cannot earn the balanced diet bonus")
		trainee.diet_reserves["protein"] = 0
		diet_assert(trainee.diet_fitness_bonus() == 0, "missing nutrients leave the base training rate intact")

		// A +10% diet must improve even the first legacy Strength award.
		// The previous path rounded both the baseline and +10% to 0.7%.
		var/mob/living/human/legacy_baseline = diet_subject(site, 0)
		var/mob/living/human/legacy_adequate = diet_subject(site, DIET_ADEQUATE)
		for (var/skill in list("strength", "dexterity"))
			legacy_baseline.stats[skill] = list(60, 60)
			legacy_adequate.stats[skill] = list(60, 60)
			legacy_baseline.adapt_fitness_stat(skill)
			legacy_adequate.adapt_fitness_stat(skill)
			var/base_gain = legacy_baseline.stats[skill][2] - 60
			var/boosted_gain = legacy_adequate.stats[skill][2] - 60
			trainee.stats[skill] = list(60, 60)
			trainee.adaptStat(skill, 1)
			diet_assert(diet_close(base_gain, trainee.stats[skill][2] - 60), "legacy [skill] training keeps its ordinary baseline")
			diet_assert(base_gain > 0 && diet_close(boosted_gain, base_gain * 1.10), "small diet bonus survives legacy [skill] gain rounding")
		legacy_adequate.stats["strength"] = list(249.5, 249.5)
		legacy_adequate.adapt_fitness_stat("strength")
		diet_assert(legacy_adequate.stats["strength"][2] == 250, "legacy Strength gains retain the normal stat cap")

		// The larger capacity is usable stamina: it refills above base and can be spent.
		narrow.stats["stamina"][1] = 0
		balanced.stats["stamina"][1] = 0
		for (var/i in 1 to 100)
			narrow.diet_recover_stamina()
			balanced.diet_recover_stamina()
		diet_assert(balanced.stats["stamina"][1] == 120 && narrow.stats["stamina"][1] == 105, "recovery fills the diet-raised ceiling")
		balanced.stats["stamina"][1] -= 115
		diet_assert(balanced.stats["stamina"][1] == 5, "extra energy is spent like ordinary stamina")
		var/mob/living/human/ordinary = diet_subject(site, 80)
		ordinary.diet_enjoyment = 0
		ordinary.stats["stamina"][1] = 0
		for (var/i in 1 to 100)
			ordinary.diet_recover_stamina()
		diet_assert(ordinary.stats["stamina"][1] >= ordinary.stats["stamina"][2], "ordinary meals keep at least the base capacity")

		// Wild greens are greens, not bread.
		var/mob/living/human/forager = diet_subject(site)
		diet_eat(forager, "nutriment", 1, list("bitter greens" = 1))
		diet_assert(diet_close(forager.diet_reserves["vitamins"], 30) && forager.diet_reserves["carbohydrate"] == 0, "wild greens feed the vitamin reserve")

		// Splitting and dilution conserve nutrients; tiny bites only add what they contain.
		var/mob/living/human/whole = diet_subject(site)
		var/mob/living/human/split = diet_subject(site)
		var/mob/living/human/diluted = diet_subject(site)
		diet_eat(whole, "nutriment", 4, list("carrot" = 1))
		for (var/i in 1 to 40)
			diet_eat(split, "nutriment", 0.1, list("carrot" = 1))
		diluted.ingested.add_reagent("water", 20)
		diet_eat(diluted, "nutriment", 4, list("carrot" = 1))
		diet_assert(diet_close(diet_sum(whole), 120) && diet_close(diet_sum(split), diet_sum(whole), 0.01) && diet_close(diet_sum(diluted), diet_sum(whole)), "splitting, tiny bites and dilution cannot manufacture nutrients")
		var/mob/living/human/capped = diet_subject(site)
		diet_eat(capped, "nutriment", 100, list("bread" = 1))
		diet_assert(capped.diet_reserves["carbohydrate"] <= DIET_RESERVE_CAP && capped.diet_capacity_bonus() <= DIET_BONUS_CAP, "reserves and bonus are bounded")

		// Tastes: liked foods add enjoyment and capacity; mixed preferences offset; traces do not count.
		var/mob/living/human/liker = diet_subject(site)
		var/mob/living/human/neutral = diet_subject(site)
		liker.mind.diet_tastes = list("carrot" = 1, "cabbage" = -1)
		diet_eat(liker, "nutriment", 4, list("carrot" = 1))
		diet_eat(neutral, "nutriment", 4, list("carrot" = 1))
		diet_assert(liker.diet_enjoyment > 0 && neutral.diet_enjoyment == 0 && liker.diet_capacity_bonus() > neutral.diet_capacity_bonus(), "liked food raises capacity over equal neutral intake")
		diet_assert(liker.mind.diet_tastes_known["carrot"] == 1 && !liker.mind.diet_tastes_known["cabbage"], "eating reveals only the tasted preference")
		var/taste_records = 0
		for (var/key in liker.mind.learned_discoveries)
			var/list/record = liker.mind.learned_discoveries[key]
			if (record["category"] == "food_taste")
				taste_records++
				diet_assert(record["identity"] == "carrot" && record["context"] == liker.mind.diet_taste_token, "discovery records the learned taste for this life")
		diet_assert(taste_records == 1, "one discovery note per learned taste")
		var/notes = liker.mind.discoveries_html()
		diet_assert(findtext(notes, "enjoy the taste of carrot") && !findtext(notes, "cabbage"), "notes show learned facts without hidden tastes")
		diet_eat(liker, "nutriment", 4, list("carrot" = 1))
		taste_records = 0
		for (var/key in liker.mind.learned_discoveries)
			var/list/again = liker.mind.learned_discoveries[key]
			if (again["category"] == "food_taste")
				taste_records++
		diet_assert(taste_records == 1, "repeat eating does not duplicate notes")
		var/mob/living/human/mixed = diet_subject(site)
		mixed.mind.diet_tastes = list("carrot" = 1, "cabbage" = -1)
		diet_eat(mixed, "nutriment", 4, list("carrot" = 1, "cabbage" = 1))
		diet_assert(mixed.diet_enjoyment == 0, "liked and disliked ingredients offset")
		var/mob/living/human/trace = diet_subject(site)
		trace.mind.diet_tastes = list("carrot" = 1)
		diet_eat(trace, "nutriment", 4, list("carrot" = 1, "bread" = 9))
		diet_assert(trace.diet_enjoyment == 0 && !trace.mind.diet_tastes_known["carrot"], "trace liked flavour neither rewards nor reveals")
		var/mob/living/human/hater = diet_subject(site)
		hater.mind.diet_tastes = list("cabbage" = -1)
		hater.diet_enjoyment = 50
		diet_eat(hater, "nutriment", 4, list("cabbage" = 1))
		diet_assert(hater.diet_enjoyment < 50 && hater.mind.diet_tastes_known["cabbage"] == -1, "disliked food lowers enjoyment and is learned")

		// Food examine shows nutrients and only learned tastes.
		var/obj/item/weapon/reagent_containers/food/snacks/grown/carrot/C = new(site)
		C.reagents.add_reagent("nutriment", 2, list("cabbage" = 1))
		var/summary = liker.diet_food_summary(C)
		diet_assert(findtext(summary, "Nutrients:") && findtext(summary, "vitamins") && findtext(summary, "enjoy the taste of carrot") && !findtext(summary, "cabbage"), "examine shows nutrients and only learned tastes")

		// Better dishes from liked ingredients: bounded by the bowl's finite paid credit.
		var/mob/living/human/diner = diet_subject(site)
		diner.mind.diet_tastes = list("carrot" = 1)
		var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/meal = new(site)
		meal.meal_quality = 3
		meal.reagents.add_reagent("nutriment", 4, list("carrot" = 1))
		meal.meal_reward_food = 4
		meal.take_food_bite(diner, 4)
		var/after_dish = diner.diet_enjoyment
		diet_assert(after_dish > 0, "prepared dish from a liked ingredient earns a dish bonus")
		meal.reagents.add_reagent("nutriment", 4, list("carrot" = 1))
		meal.take_food_bite(diner, 4)
		diet_assert(diner.diet_enjoyment == after_dish, "refilled bowl cannot renew the dish bonus")

		// Meat and eggs are their own reagents, not nutriment flavours. A stew made with a
		// liked meat must still earn the dish bonus over the same stew eaten unprepared.
		var/mob/living/human/stew_diner = diet_subject(site)
		var/mob/living/human/plain_diner = diet_subject(site)
		stew_diner.mind.diet_tastes = list("meat" = 1)
		plain_diner.mind.diet_tastes = list("meat" = 1)
		var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/stew = new(site)
		var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/plain = new(site)
		stew.meal_quality = 2
		plain.meal_quality = 0
		for (var/obj/item/weapon/reagent_containers/food/snacks/prepared_meal/bowl in list(stew, plain))
			bowl.reagents.add_reagent("nutriment", 1, list("potato" = 1))
			bowl.reagents.add_reagent("protein", 3)
			bowl.meal_reward_food = 4
		var/list/stew_lineage = diet_lineage_shares(stew.reagents)
		diet_assert(diet_close(stew_lineage["meat"], 0.75) && diet_close(stew_lineage["potato"], 0.25), "dish lineage weighs every nutritious ingredient, including meat")
		stew.take_food_bite(stew_diner, 4)
		plain.take_food_bite(plain_diner, 4)
		diet_metabolize(stew_diner)
		diet_metabolize(plain_diner)
		diet_assert(stew_diner.diet_enjoyment > plain_diner.diet_enjoyment, "a prepared stew with liked meat earns the dish bonus")

		// Texture and seasoning words are not ingredients: jerky is meat, not mostly carbohydrate.
		var/mob/living/human/jerky_eater = diet_subject(site)
		diet_eat(jerky_eater, "nutriment", 4, list("meat" = 1, "jaw tension" = 2))
		diet_assert(diet_close(jerky_eater.diet_reserves["carbohydrate"], 0) && diet_close(jerky_eater.diet_reserves["protein"], 84) && diet_close(diet_sum(jerky_eater), 120), "texture and seasoning words do not count as carbohydrate")
		var/mob/living/human/pickle_eater = diet_subject(site)
		diet_eat(pickle_eater, "nutriment", 2, list("vinegar" = 1))
		diet_assert(diet_close(diet_sum(pickle_eater), 60), "food with only seasoning words still conserves its nutrition")

		// Citrus juice: a squeezed lemon gives its juice to an open container, and that
		// juice feeds vitamins even though its only taste word is neutral.
		var/turf/citrus_site = locate(5,5,1)
		var/mob/living/human/citrus_drinker = diet_subject(citrus_site)
		var/obj/item/weapon/reagent_containers/glass/beaker/beaker = new(citrus_site)
		var/obj/item/weapon/reagent_containers/food/snacks/grown/lemon/lemon = new(citrus_site)
		beaker.attackby(lemon, citrus_drinker)
		diet_assert(QDELETED(lemon) && diet_close(beaker.reagents.get_reagent_amount("lemonjuice"), 10), "a squeezed lemon gives its juice to an open container")
		diet_eat(citrus_drinker, "lemonjuice", 10)
		diet_assert(diet_close(citrus_drinker.diet_reserves["vitamins"], 32) && diet_close(citrus_drinker.diet_reserves["carbohydrate"], 8), "citrus juice feeds vitamins rather than plain carbohydrate")
		diet_assert(diet_close(diet_sum(citrus_drinker), 40), "citrus juice conserves the nutrition it carries")
		qdel(beaker)

		// Sugar, mead, milk and olives feed their mapped diet groups and hydration.
		var/mob/living/human/sugar_eater = diet_subject(site)
		diet_eat(sugar_eater, "sugar", 5)
		diet_assert(diet_close(sugar_eater.nutrition, 10) && diet_close(sugar_eater.diet_reserves["carbohydrate"], 10), "sugar feeds carbohydrate and nutrition")

		var/mob/living/human/mead_drinker = diet_subject(site)
		mead_drinker.water = 0
		diet_eat(mead_drinker, "mead", 5)
		diet_assert(mead_drinker.water > 0 && diet_close(mead_drinker.nutrition, 20) && diet_close(mead_drinker.diet_reserves["carbohydrate"], 20), "mead hydrates via parent and feeds carbohydrate")

		var/mob/living/human/milk_drinker = diet_subject(site)
		diet_eat(milk_drinker, "milk", 5)
		diet_assert(diet_close(milk_drinker.diet_reserves["protein"], 10) && diet_close(milk_drinker.diet_reserves["fat"], 6) && diet_close(milk_drinker.diet_reserves["carbohydrate"], 4), "milk splits into protein, fat and carbohydrate")

		var/mob/living/human/olive_eater = diet_subject(site)
		var/obj/item/weapon/reagent_containers/food/snacks/grown/olives/olives = new(site)
		diet_assert(olives.nutriment_desc?["olives"] > 0, "grown olives carry the olives flavour descriptor")
		diet_eat(olive_eater, "nutriment", 2, olives.nutriment_desc)
		diet_assert(diet_close(olive_eater.diet_reserves["fat"], 42) && diet_close(olive_eater.diet_reserves["vitamins"], 18), "olives feed fat and vitamins")
		qdel(olives)

		// Taste mood: liked and disliked meals shift mood by +/-2 on a cooldown; neutral meals do not.
		var/mob/living/human/taste_mood = diet_subject(site)
		taste_mood.stat = CONSCIOUS
		taste_mood.mood = 50
		taste_mood.mind.diet_tastes = list("carrot" = 1, "cabbage" = -1)
		diet_eat(taste_mood, "nutriment", 2, list("bread" = 1))
		diet_assert(taste_mood.mood == 50, "neutral food does not shift taste mood")
		diet_eat(taste_mood, "nutriment", 2, list("carrot" = 1))
		diet_assert(taste_mood.mood == 52, "an enjoyed flavour lifts mood by 2")
		diet_eat(taste_mood, "nutriment", 2, list("cabbage" = 1))
		diet_assert(taste_mood.mood == 52, "taste mood shift respects cooldown")
		taste_mood.diet_taste_mood_at = world.time - 6000
		diet_eat(taste_mood, "nutriment", 2, list("carrot" = 3, "cabbage" = 2))
		diet_assert(taste_mood.mood == 52, "mixed flavour below threshold leaves mood unchanged")
		diet_eat(taste_mood, "nutriment", 2, list("cabbage" = 1))
		diet_assert(taste_mood.mood == 50, "a disliked flavour lowers mood by 2 after cooldown")
		diet_assert(!("diet_taste_mood_at" in taste_mood.get_saved_vars()), "taste mood cooldown is excluded from saves")

		// Taste generation: one distinct like and dislike per valid category; bad categories fail validation.
		var/list/categories = diet_taste_categories_valid()
		diet_assert(categories.len == diet_taste_categories.len, "every shipped taste category validates")
		for (var/i in 1 to 40)
			var/datum/mind/fresh = new("fresh-[i]")
			fresh.diet_ensure_tastes()
			for (var/category in categories)
				var/likes = 0
				var/dislikes = 0
				for (var/descriptor in categories[category])
					if (fresh.diet_tastes[descriptor] == 1)
						likes++
					else if (fresh.diet_tastes[descriptor] == -1)
						dislikes++
				diet_assert(likes == 1 && dislikes == 1, "category [category] has one like and one dislike")
			diet_assert(!fresh.diet_tastes_known.len && !fresh.learned_discoveries, "new character starts with no revealed tastes")
		var/list/bad = diet_validate_categories(list("a" = list("x", "y"), "b" = list("x", "z"), "c" = list("w", "w")))
		diet_assert(bad.len == 1 && bad["a"] && !bad["b"] && !bad["c"], "overlapping or insufficient categories are rejected")
		var/datum/mind/stable = new("stable")
		stable.diet_ensure_tastes()
		var/token = stable.diet_taste_token
		var/list/before_tastes = stable.diet_tastes.Copy()
		stable.diet_ensure_tastes()
		diet_assert(stable.diet_taste_token == token && stable.diet_tastes ~= before_tastes, "existing tastes never reroll")

		// Legacy bodies start once at a neutral reserve, never at zero.
		var/mob/living/human/legacy = diet_subject(site)
		legacy.diet_reserves = null
		legacy.diet_ensure()
		diet_assert(legacy.diet_adequate_groups() == 4, "legacy body initialises without a surprise penalty")
		legacy.diet_reserves["fat"] = 7
		legacy.diet_ensure()
		diet_assert(legacy.diet_reserves["fat"] == 7, "initialisation is not repeated")

		// Brief imbalance is tolerated; sustained imbalance warns, then (only if enabled) mildly slows recovery.
		var/mob/living/human/drift = diet_subject(site, 80)
		drift.nutrition = 200
		for (var/i in 1 to 300)
			drift.handle_diet()
		diet_assert(drift.diet_adequate_groups() == 4 && drift.diet_imbalance_ticks == 0, "a missed meal does not cause imbalance")

		// Sleeping keeps reserves (Sleep) or uses them ten times more slowly, and never builds imbalance.
		var/mob/living/human/sleeper = diet_subject(site, 80)
		sleeper.diet_reserves = list("carbohydrate" = 120, "protein" = 0, "fat" = 0, "vitamins" = 0)
		sleeper.inducedSSD = TRUE
		for (var/i in 1 to 100)
			sleeper.handle_diet()
		diet_assert(sleeper.diet_reserves["carbohydrate"] == 120 && sleeper.diet_imbalance_ticks == 0, "Sleep keeps diet reserves and imbalance as they were")
		sleeper.inducedSSD = FALSE
		sleeper.stat = UNCONSCIOUS
		for (var/i in 1 to 100)
			sleeper.handle_diet()
		var/slept = sleeper.diet_reserves["carbohydrate"]
		diet_assert(slept < 120 && slept > 120 * (1 - DIET_DECAY * 0.1 * 100) - 0.01 && sleeper.diet_imbalance_ticks == 0, "other sleep decays slowly without imbalance")
		sleeper.stat = CONSCIOUS
		sleeper.handle_diet()
		diet_assert(sleeper.diet_imbalance_ticks == 1, "waking resumes the imbalance count")

		// A brief dip below adequate is silent both ways; recovery is announced only after a warning.
		var/mob/living/human/diet_tester/dip = diet_subject(site, 80)
		dip.diet_reserves = list("carbohydrate" = 120, "protein" = 0, "fat" = 0, "vitamins" = 0)
		for (var/i in 1 to 5)
			dip.handle_diet()
		dip.diet_reserves = list("carbohydrate" = 120, "protein" = 120, "fat" = 120, "vitamins" = 120)
		for (var/i in 1 to 5)
			dip.handle_diet()
		diet_assert(dip.diet_imbalance_ticks == 0 && !dip.diet_heard.len, "recovery is announced only after a warning")
		dip.diet_reserves = list("carbohydrate" = 120, "protein" = 0, "fat" = 0, "vitamins" = 0)
		for (var/i in 1 to DIET_WARN_TICKS)
			dip.handle_diet()
		diet_assert(dip.diet_heard.len == 1 && findtext(dip.diet_heard[1], "narrow"), "sustained imbalance warns once")
		dip.diet_reserves = list("carbohydrate" = 120, "protein" = 120, "fat" = 120, "vitamins" = 120)
		for (var/i in 1 to DIET_WARN_TICKS / 3 + 1)
			dip.handle_diet()
		diet_assert(dip.diet_imbalance_ticks == 0 && dip.diet_heard.len == 2 && findtext(dip.diet_heard[2], "restored"), "recovery after a warning is announced once")
		drift.diet_reserves = list("carbohydrate" = 120, "protein" = 0, "fat" = 0, "vitamins" = 0)
		for (var/i in 1 to 2800)
			drift.handle_diet()
		drift.malnourishment = 0 // diet/calories.dm has its own slower track; only diet fatigue is tested here
		diet_assert(diet_penalties_enabled && !map.diet_penalties, "penalties are on globally but gated per map")
		diet_assert(drift.diet_imbalance_ticks >= DIET_FATIGUE_TICKS && drift.diet_recovery_factor() == 1, "penalties stay off on maps without the diet gate")
		map.diet_penalties = TRUE
		diet_assert(drift.diet_recovery_factor() == 0.75, "enabled fatigue is mild")
		// Scurvy on top leaves a low maximum less than a point a tick, which must not be rounded away.
		drift.scurvy = 5000
		drift.stats["stamina"] = list(20, 85)
		drift.diet_recover_stamina()
		diet_assert(diet_close(drift.stats["stamina"][1], 20 + 85 * 0.02 * 0.75 * 0.75), "stamina still comes back with scurvy and a narrow diet")
		drift.scurvy = 0
		drift.stats["stamina"] = list(100, 100)
		drift.calories = 0 // starvation is an empty calorie store (diet/calories.dm), with its own slower recovery
		diet_assert(drift.diet_recovery_factor() == drift.malnourish_recovery_factor() && drift.diet_recovery_factor() == 0.75, "fatigue never stacks with starvation")
		drift.nutrition = 200
		diet_eat(drift, "protein", 4)
		diet_eat(drift, "nutriment", 3, list("carrot" = 1))
		drift.handle_diet()
		diet_assert(drift.diet_adequate_groups() >= 3 && drift.diet_imbalance_ticks > DIET_FATIGUE_TICKS - 50 && drift.diet_recovery_factor() == 0.75, "recovery is gradual, not instant")
		for (var/i in 1 to 60)
			drift.handle_diet()
		diet_assert(drift.diet_recovery_factor() == 1, "balanced meals restore normal recovery")
		map.diet_penalties = FALSE
		var/status = drift.diet_status_text()
		diet_assert(findtext(status, "Well fed:"), "status explains the well-fed bonuses")

		// One-second Life ticks: 100 stays adequate for about 51 minutes, the narrow-diet
		// warning comes after about 15 minutes and fatigue after about 45.
		diet_assert(DIET_WARN_TICKS == 900 && DIET_FATIGUE_TICKS == 2700, "narrow-diet timers count one-second ticks")
		var/mob/living/human/fade = diet_subject(site, 100)
		fade.nutrition = 200
		for (var/i in 1 to 3000)
			fade.handle_diet()
		diet_assert(fade.diet_reserves["protein"] >= DIET_ADEQUATE, "a full reserve stays adequate for 50 minutes awake")
		for (var/i in 1 to 120)
			fade.handle_diet()
		diet_assert(fade.diet_reserves["protein"] < DIET_ADEQUATE, "and drops below adequate by 52 minutes")
		fade.diet_reserves = list("carbohydrate" = 100, "protein" = 100, "fat" = 100, "vitamins" = 100)
		fade.diet_enjoyment = 100
		fade.handle_diet()
		diet_assert(diet_close(fade.diet_enjoyment, 100 * (1 - DIET_ENJOY_DECAY)) && diet_close(fade.diet_reserves["fat"], 100 * (1 - DIET_DECAY)), "enjoyment keeps its own fade rate")

		// Well fed: a bonus only. Ordinary reserves give nothing; plenty in every group gives the full 10%.
		var/mob/living/human/fed = diet_subject(site, DIET_NOURISHED_FROM)
		diet_assert(fed.diet_nourishment() == 0 && fed.diet_practice_bonus() == 0 && fed.diet_work_refund_share() == 0, "an ordinary diet keeps normal practice and work")
		fed.diet_reserves = list("carbohydrate" = 100, "protein" = 100, "fat" = 100, "vitamins" = 100)
		diet_assert(diet_close(fed.diet_practice_bonus(), 0.10) && diet_close(fed.diet_work_refund_share(), 0.10), "plenty in every group gives the full bonus")
		fed.diet_reserves["vitamins"] = 0
		diet_assert(diet_close(fed.diet_practice_bonus(), 0.075), "a missing group caps the bonus at three quarters")
		fed.diet_reserves["vitamins"] = 80
		diet_assert(diet_close(fed.diet_nourishment(), 0.875), "the bonus blends in between normal and plenty")
		fed.diet_reserves = list("carbohydrate" = 0, "protein" = 0, "fat" = 0, "vitamins" = 0)
		diet_assert(fed.diet_practice_bonus() == 0 && fed.diet_recovery_factor() == 1, "a poor diet adds no new penalty")
		fed.diet_reserves = list("carbohydrate" = 150, "protein" = 150, "fat" = 150, "vitamins" = 150)
		fed.calories = 0
		diet_assert(fed.diet_nourishment() == 0, "a starving body gets no bonus")
		fed.calories = 10000

		// Practice skill gain scales the rounded gain, so small gains keep the bonus.
		var/mob/living/human/ordinary_eater = diet_subject(site, DIET_NOURISHED_FROM)
		ordinary_eater.stats["farming"] = list(100, 100)
		fed.stats["farming"] = list(100, 100)
		ordinary_eater.stats["strength"] = list(100, 100)
		fed.stats["strength"] = list(100, 100)
		ordinary_eater.adaptStat("farming", 1)
		fed.adaptStat("farming", 1)
		diet_assert(fed.stats["farming"][1] > ordinary_eater.stats["farming"][1] && diet_close((fed.stats["farming"][1] - 100) / (ordinary_eater.stats["farming"][1] - 100), 1.10, 0.0001), "a well-fed character gains 10% more practice")
		ordinary_eater.adaptStat("strength", 1)
		fed.adaptStat("strength", 1)
		diet_assert(fed.stats["strength"][1] == ordinary_eater.stats["strength"][1], "fitness stats keep only their own diet bonus")
		var/before_farming = fed.stats["farming"][1]
		fed.adaptStat("farming", 0)
		diet_assert(fed.stats["farming"][1] == before_farming, "no gain earns no bonus")

		// Finished mining or chopping returns up to a tenth of what it cost.
		fed.stats["stamina"] = list(100, 100)
		fed.set_stamina_weight("Power", "Push")
		resource_power_delay(fed, 60, 6)
		diet_assert(fed.stats["stamina"][1] == 88 && fed.resource_stamina_paid == 12, "Push still pays double at the start")
		diet_assert(fed.resource_stamina_until > world.time && fed.survival_food_workload(3) == 2 && ordinary_eater.survival_food_workload(3) == 3, "paid mining burns its food through stamina recovery, not the heavy rate")
		diet_assert(diet_close(resource_work_finished(fed), 1.2) && diet_close(fed.stats["stamina"][1], 89.2), "a finished action returns a tenth of what Push paid")
		diet_assert(resource_work_finished(fed) == 0, "the refund is paid once")
		resource_power_delay(fed, 60, 6)
		resource_power_delay(fed, 60, 6) // a cancelled action is replaced by the next one
		diet_assert(diet_close(resource_work_finished(fed), 1.2), "a cancelled action never adds to the refund")
		ordinary_eater.stats["stamina"] = list(100, 100)
		resource_power_delay(ordinary_eater, 60, 4)
		diet_assert(resource_work_finished(ordinary_eater) == 0 && ordinary_eater.stats["stamina"][1] == 96, "an ordinary diet pays the normal cost")
		diet_assert(findtext(status, "Energy capacity:") && findtext(status, "Carbohydrate:"), "status explains reserves and capacity")

		// Durable state is saved with the body and the character mind.
		diet_assert(("diet_reserves" in liker.get_saved_vars()) && ("diet_enjoyment" in liker.get_saved_vars()), "body diet state is saved")
		diet_assert(("calories" in drift.get_saved_vars()) && ("malnourishment" in drift.get_saved_vars()) && !("recent_meals" in drift.get_saved_vars()) && !("kidney_recent" in drift.get_saved_vars()), "calories and malnourishment are saved; meal history and kidney load are not")
		diet_assert(!("diet_last_check" in drift.get_saved_vars()), "status snapshot is not saved")
		var/list/mind_vars = liker.mind.get_saved_vars()
		diet_assert(("diet_tastes" in mind_vars) && ("diet_taste_token" in mind_vars) && ("diet_tastes_known" in mind_vars) && ("learned_discoveries" in mind_vars), "character tastes and notes are saved")
		liker.mind.current = null // detached mind graph; full-body reclaim is outside this probe
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/savefile/S = new("mind.sav")
		S["/format_version"] << 2
		var/entry = map_storage.BuildVarDirectory(S, liker.mind, 1)
		S.Flush()
		S = null
		S = new("mind.sav")
		map_storage.clear_bookkeeping()
		var/datum/mind/restored = map_storage.Load_Entry(S, entry, starting_loc = site)
		liker.mind.current = liker
		diet_assert(istype(restored) && restored.diet_taste_token == liker.mind.diet_taste_token && restored.diet_tastes ~= liker.mind.diet_tastes && restored.diet_tastes_known["carrot"] == 1, "tastes survive a native save and load")
		restored.diet_ensure_tastes()
		diet_assert(restored.diet_taste_token == liker.mind.diet_taste_token && findtext(restored.discoveries_html(), "enjoy the taste of carrot"), "restored character keeps tastes and readable notes without a reroll")
		// Full body round trip: the saved character body carries its diet state and its mind.
		var/mob/living/human/diet_tester/saved_body = diet_subject(site)
		saved_body.mind.diet_tastes = list("carrot" = 1, "cabbage" = -1)
		diet_eat(saved_body, "nutriment", 4, list("carrot" = 1))
		saved_body.diet_reserves = list("carbohydrate" = 12.5, "protein" = 61, "fat" = 7, "vitamins" = 140)
		saved_body.diet_enjoyment = 37
		saved_body.diet_imbalance_ticks = 512
		saved_body.diet_status_text() // populates the runtime trend snapshot
		saved_body.persistence_owner_ckey = "dietfixture" // an owned character body is reclaimed, not rejuvenated
		var/saved_bonus = saved_body.diet_capacity_bonus()
		var/saved_token = saved_body.mind.diet_taste_token
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/savefile/B = new("body.sav")
		B["/format_version"] << 2
		var/body_entry = map_storage.BuildVarDirectory(B, saved_body, 1)
		B.Flush()
		B = null
		B = new("body.sav")
		map_storage.clear_bookkeeping()
		var/mob/living/human/diet_tester/reclaimed = map_storage.Load_Entry(B, body_entry, starting_loc = site)
		diet_assert(istype(reclaimed) && reclaimed != saved_body, "saved body loads as a new body")
		diet_assert(reclaimed.diet_reserves ~= saved_body.diet_reserves && reclaimed.diet_enjoyment == 37 && reclaimed.diet_imbalance_ticks == 512, "body diet reserves, enjoyment and imbalance survive a body save and load")
		diet_assert(!reclaimed.diet_last_check, "runtime trend snapshot is not restored")
		diet_assert(diet_close(reclaimed.diet_capacity_bonus(), saved_bonus), "reclaimed body keeps its diet capacity bonus")
		diet_assert(istype(reclaimed.mind) && reclaimed.mind != saved_body.mind && reclaimed.mind.diet_taste_token == saved_token && reclaimed.mind.diet_tastes ~= saved_body.mind.diet_tastes && reclaimed.mind.diet_tastes_known["carrot"] == 1, "saved body carries its character tastes")
		reclaimed.mind.current = reclaimed
		reclaimed.mind.diet_ensure_tastes()
		diet_assert(reclaimed.mind.diet_taste_token == saved_token && findtext(reclaimed.mind.discoveries_html(), "enjoy the taste of carrot"), "reclaimed character keeps notes without a taste reroll")
		var/before_enjoyment = reclaimed.diet_enjoyment
		var/before_bowels = reclaimed.bowels
		var/before_vitamins = reclaimed.diet_reserves["vitamins"]
		diet_eat(reclaimed, "nutriment", 2, list("carrot" = 1))
		// Vitamins are already at plenty, so the carrot's vitamins pass instead (diet/calories.dm).
		diet_assert(reclaimed.diet_enjoyment > before_enjoyment && reclaimed.diet_reserves["vitamins"] >= before_vitamins && reclaimed.bowels > before_bowels, "reclaimed body keeps eating and enjoying liked food")
		text2file("PASS: balanced diet", "result.txt")
	catch (var/exception/E)
		world.log << "DIET exception: [E] at [E.file]:[E.line]"
		text2file("FAIL: [E.name]", "result.txt")
	shutdown()
