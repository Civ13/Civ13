// What a survivor did before, and what kind of person they are. Both are
// chosen once, on the survivor sheet (survivor_sheet.dm), against points: an
// occupation gives or takes some, good traits cost them and bad ones pay.
//
// These traits exist beside those of Character Setup, which every map has; a
// trait that is already there (eyesight, asthma, appetite) is not repeated.

/// Returns every occupation: name -> list(points, words, skills, traits, knows, clothes, things, places).
/// knows are research nodes whose recipes they know from the start; places are building kinds they may start in.
/proc/outbreak_occupations()
	var/static/list/occupations
	if (!occupations)
		occupations = outbreak_occupation_table()
	return occupations

/proc/outbreak_occupation_table()
	return list(
		"Out of work" = list("points" = 8, "about" = "No trade, and the most points to spend on traits."),
		"Police officer" = list("points" = -4, "about" = "Used to handguns and to trouble.",
			"skills" = list("pistol" = 3, "swords" = 1, "stamina" = 1), "places" = list("police"),
			"clothes" = list(/obj/item/clothing/under/police, /obj/item/clothing/shoes/leather), "things" = list(/obj/item/weapon/melee/classic_baton, /obj/item/flashlight/flashlight)),
		"Firefighter" = list("points" = -2, "about" = "Strong, fit and good with an axe.",
			"skills" = list("strength" = 1, "stamina" = 2, "swords" = 1), "places" = list("fire"),
			"clothes" = list(/obj/item/clothing/under/firefighter, /obj/item/clothing/shoes/workboots), "things" = list(/obj/item/weapon/material/hatchet/steel)),
		"Soldier on leave" = list("points" = -8, "about" = "Good with rifles, and does not panic.",
			"skills" = list("rifle" = 3, "machinegun" = 2, "stamina" = 1), "traits" = list("Steady nerves"),
			"clothes" = list(/obj/item/clothing/under/modern4, /obj/item/clothing/shoes/workboots), "things" = list(/obj/item/weapon/material/kitchen/utensil/knife/survival)),
		"Security guard" = list("points" = -2, "about" = "Long nights have taught them to go with little sleep.",
			"skills" = list("stamina" = 1, "swords" = 1), "traits" = list("Light sleeper"),
			"things" = list(/obj/item/flashlight/flashlight, /obj/item/weapon/radio/walkietalkie)),
		"Doctor" = list("points" = 0, "about" = "Knows wounds, stitches and medicines.",
			"skills" = list("medical" = 5), "places" = list("medical", "pharmacy"),
			"clothes" = list(/obj/item/clothing/under/scrubs, /obj/item/clothing/shoes/leather), "things" = list(/obj/item/clothing/accessory/stethoscope, /obj/item/stack/medical/bruise_pack/gauze)),
		"Nurse" = list("points" = 2, "about" = "First aid, and quiet on their feet.",
			"skills" = list("medical" = 3, "sneaking" = 1), "places" = list("medical"),
			"clothes" = list(/obj/item/clothing/under/scrubs/blue, /obj/item/clothing/shoes/leather), "things" = list(/obj/item/stack/medical/bruise_pack/gauze)),
		"Carpenter" = list("points" = -2, "about" = "Boards up a house faster, and the boards hold longer.",
			"skills" = list("carpentry" = 4, "crafting" = 1, "upkeep" = 1),
			"things" = list(/obj/item/weapon/hammer/modern)),
		"Builder" = list("points" = -2, "about" = "Strong, and handy with wood, stone and heavy tools.",
			"skills" = list("carpentry" = 1, "crafting" = 1, "strength" = 1, "swords" = 1),
			"clothes" = list(/obj/item/clothing/under/modern2, /obj/item/clothing/shoes/workboots, /obj/item/clothing/head/helmet/modern/hardhat/yellow), "things" = list(/obj/item/weapon/hammer/modern)),
		"Handyman" = list("points" = -4, "about" = "A little of every trade, and looks after tools.",
			"skills" = list("carpentry" = 1, "mechanics" = 1, "electrical" = 1, "crafting" = 1, "upkeep" = 2),
			"things" = list(/obj/item/weapon/screwdriver, /obj/item/weapon/wrench)),
		"Electrician" = list("points" = -2, "about" = "Gets more parts out of appliances, and knows generators.",
			"skills" = list("electrical" = 5), "things" = list(/obj/item/weapon/screwdriver, /obj/item/weapon/wirecutters)),
		"Engineer" = list("points" = -4, "about" = "Good at making things, from traps to machines.",
			"skills" = list("crafting" = 3, "electrical" = 1, "mechanics" = 1), "things" = list(/obj/item/weapon/screwdriver)),
		"Mechanic" = list("points" = -2, "about" = "Gets more metal out of a wreck, and keeps cars running.",
			"skills" = list("mechanics" = 5, "crafting" = 1), "places" = list("garage"),
			"clothes" = list(/obj/item/clothing/under/mechanic_outfit, /obj/item/clothing/shoes/workboots), "things" = list(/obj/item/weapon/wrench, /obj/item/weapon/screwdriver)),
		"Metalworker" = list("points" = -6, "about" = "Cuts and welds, and knows how plate armour is made.",
			"skills" = list("mechanics" = 2, "crafting" = 2, "strength" = 1), "knows" = list("mail_plate", "trench_warfare"), "places" = list("garage"),
			"clothes" = list(/obj/item/clothing/under/mechanic_outfit, /obj/item/clothing/shoes/workboots, /obj/item/clothing/gloves/thick/leather), "things" = list(/obj/item/weapon/hammer)),
		"Gunsmith" = list("points" = -6, "about" = "Keeps guns in order, and makes them.",
			"skills" = list("crafting" = 3, "upkeep" = 2, "pistol" = 1), "places" = list("guns"),
			"things" = list(/obj/item/weapon/screwdriver)),
		"Tailor" = list("points" = 0, "about" = "Mends clothes so that they stop teeth, and makes new ones.",
			"skills" = list("tailoring" = 5), "knows" = list("classical_dress", "tailoring", "haberdashery", "ready_made"), "places" = list("clothes", "laundry"),
			"things" = list(/obj/item/outbreak_sewing_kit, /obj/item/stack/material/cloth)),
		"Farmer" = list("points" = 0, "about" = "Knows crops and hard work.",
			"skills" = list("farming" = 4, "strength" = 1), "places" = list("farm"),
			"clothes" = list(/obj/item/clothing/under/farmer_outfit, /obj/item/clothing/shoes/workboots), "things" = list(/obj/item/stack/farming/seeds/potato, /obj/item/weapon/material/shovel/steel)),
		"Rancher" = list("points" = -2, "about" = "Lives with animals and a rifle.",
			"skills" = list("farming" = 1, "hunting" = 1, "rifle" = 1, "strength" = 1), "places" = list("farm"),
			"clothes" = list(/obj/item/clothing/under/farmer_outfit, /obj/item/clothing/shoes/workboots, /obj/item/clothing/head/cowboyhat)),
		"Fishing guide" = list("points" = 0, "about" = "Feeds themselves from any water.",
			"skills" = list("hunting" = 3, "swimming" = 2), "things" = list(/obj/item/weapon/fishing/modern)),
		"Lumberjack" = list("points" = 0, "about" = "Strong, and at home with an axe.",
			"skills" = list("swords" = 2, "strength" = 2, "upkeep" = 1), "things" = list(/obj/item/weapon/material/hatchet/steel)),
		"Park ranger" = list("points" = -4, "about" = "Reads tracks, moves quietly and lives outdoors.",
			"skills" = list("hunting" = 3, "sneaking" = 1, "swords" = 1, "medical" = 1), "things" = list(/obj/item/weapon/material/kitchen/utensil/knife/survival, /obj/item/weapon/cartography_map)),
		"Cook" = list("points" = 2, "about" = "Good with knives, and sure of what is fit to eat.",
			"skills" = list("crafting" = 1, "swords" = 1), "traits" = list("Iron stomach"), "places" = list("diner", "grocery"),
			"clothes" = list(/obj/item/clothing/under/modern1, /obj/item/clothing/shoes/leather, /obj/item/clothing/head/chefhat), "things" = list(/obj/item/weapon/material/kitchen/utensil/knife/butcher)),
		"Burglar" = list("points" = -6, "about" = "Quiet, quick, and not easily noticed.",
			"skills" = list("sneaking" = 3, "dexterity" = 2), "clothes" = list(/obj/item/clothing/under/modern3, /obj/item/clothing/shoes/leather, /obj/item/clothing/head/black_beanie),
			"things" = list(/obj/item/weapon/crowbar)),
		"Fitness coach" = list("points" = -6, "about" = "Runs far, and tires late.",
			"skills" = list("stamina" = 4, "strength" = 1, "dexterity" = 1), "clothes" = list(/obj/item/clothing/under/blue_shorts, /obj/item/clothing/shoes/leather)))

/// Returns every trait of this mode: name -> list(points, words, traits it excludes, skills it changes).
/// Points below 0 are what a good trait costs, above 0 what a bad one pays. 0 is only earned.
/proc/outbreak_traits()
	var/static/list/traits
	if (!traits)
		traits = outbreak_trait_table()
	return traits

/proc/outbreak_trait_table()
	return list(
		// Good.
		"Brave" = list(-4, "Panics a third as much.", list("Cowardly")),
		"Thrill seeker" = list(-4, "Runs faster while in a panic."),
		"Light on their feet" = list(-4, "The dead hear their steps from half as far.", list("Clumsy")),
		"Easily overlooked" = list(-4, "The dead notice them from less far.", list("Hard to miss")),
		"Keen ears" = list(-5, "Hears the dead come, and from where."),
		"Athletic" = list(-9, "Fitness +4.", list("Fit", "Out of shape", "Heavy"), list("stamina" = 4)),
		"Fit" = list(-5, "Fitness +2.", list("Athletic", "Out of shape"), list("stamina" = 2)),
		"Strong" = list(-9, "Strength +4.", list("Sturdy", "Weak", "Thin"), list("strength" = 4)),
		"Sturdy" = list(-5, "Strength +2.", list("Strong", "Weak"), list("strength" = 2)),
		"Pack mule" = list(-4, "Carries a third more before it slows them.", list("Badly packed")),
		"Fast reader" = list(-2, "Reads skill books a third faster.", list("Slow reader", "Cannot read")),
		"Crafty" = list(-3, "Learns every trade a third faster."),
		"Handy" = list(-6, "Carpentry +1, making things +1, weapon care +1.", null, list("carpentry" = 1, "crafting" = 1, "upkeep" = 1)),
		"Weekend mechanic" = list(-3, "Mechanics +2.", null, list("mechanics" = 2)),
		"Tinkers with radios" = list(-3, "Electrical work +2.", null, list("electrical" = 2)),
		"Sews" = list(-3, "Tailoring +2.", null, list("tailoring" = 2)),
		"First aid course" = list(-2, "First aid +1.", null, list("medical" = 1)),
		"Keeps a garden" = list(-2, "Farming +1.", null, list("farming" = 1)),
		"Hunter" = list(-7, "Hunting +1, rifles +1, quiet movement +1, hand weapons +1.", null, list("hunting" = 1, "rifle" = 1, "sneaking" = 1, "swords" = 1)),
		"Ball player" = list(-4, "Hand weapons +1, throwing +1.", null, list("swords" = 1, "throwing" = 1)),
		"Brawler" = list(-6, "Hand weapons +1, bare hands +2.", list("Gentle"), list("swords" = 1, "unarmed" = 2)),
		"Gymnast" = list(-5, "Quiet movement +1, dexterity +2.", list("Heavy"), list("sneaking" = 1, "dexterity" = 2)),
		"Tough hide" = list(-7, "One in three scratches, cuts and bites does not break the skin.", list("Thin-skinned")),
		"Fast healer" = list(-5, "Wounds close on their own.", list("Slow healer")),
		"Iron stomach" = list(-2, "Rarely sick from bad food."),
		"Light sleeper" = list(-3, "Needs a third less sleep, and wakes at a noise.", list("Sleepyhead", "Restless sleeper")),
		"Steady nerves" = list(0, "Never panics at the sight of the dead."),
		"Used to death" = list(0, "Bodies and blood no longer cause stress. Comes with 250 of the dead put down."),
		// Bad.
		"Cowardly" = list(3, "Panics twice as much. Goes after putting down 60 of the dead.", list("Brave", "Steady nerves")),
		"Clumsy" = list(3, "The dead hear their steps from half as far again.", list("Light on their feet")),
		"Hard to miss" = list(4, "The dead notice them from further away.", list("Easily overlooked")),
		"Fear of blood" = list(4, "Panics near bodies and when bleeding.", list("Used to death")),
		"Fear of open places" = list(4, "Panics outdoors, away from walls.", list("Fear of small rooms")),
		"Fear of small rooms" = list(4, "Panics indoors.", list("Fear of open places")),
		"Restless sleeper" = list(5, "Sleep does them half as much good.", list("Light sleeper")),
		"Sleepyhead" = list(4, "Tires a third faster.", list("Light sleeper")),
		"Bad dreams" = list(2, "Often wakes in a panic."),
		"Slow reader" = list(2, "Reads skill books a third slower.", list("Fast reader", "Cannot read")),
		"Cannot read" = list(7, "Skill books are of no use to them.", list("Fast reader", "Slow reader")),
		"Out of shape" = list(6, "Fitness -2. Goes with exercise.", list("Athletic", "Fit"), list("stamina" = -2)),
		"Weak" = list(6, "Strength -2. Goes with hard work.", list("Strong", "Sturdy"), list("strength" = -2)),
		"Heavy" = list(4, "A little slower, but lives long on what they ate before.", list("Thin", "Athletic", "Gymnast")),
		"Thin" = list(4, "Starts underfed, and hits less hard.", list("Heavy", "Strong")),
		"Badly packed" = list(4, "Carries a third less before it slows them.", list("Pack mule")),
		"Thin-skinned" = list(7, "Scratches more often go deep.", list("Tough hide")),
		"Slow healer" = list(4, "Is sore for twice as long.", list("Fast healer")),
		"Smoker" = list(3, "Without cigarettes, stress builds up. Goes after 20 game days without one."),
		"Easily bored" = list(2, "Gets bored twice as fast."),
		"Gentle" = list(3, "Learns to fight and shoot a quarter slower.", list("Brawler")),
		"All thumbs" = list(4, "Dexterity -2.", list("Gymnast"), list("dexterity" = -2)))

/// Returns the points left with this occupation and these traits. Below 0 it is not allowed.
/proc/outbreak_points(occupation, list/traits)
	var/list/work = outbreak_occupations()[occupation]
	. = work ? work["points"] : 0
	for (var/name in traits)
		var/list/trait = outbreak_traits()[name]
		if (trait)
			. += trait[1]

/// Returns why trait name cannot join this occupation and these traits, or null when it can.
/proc/outbreak_trait_problem(name, occupation, list/traits)
	var/list/trait = outbreak_traits()[name]
	if (!trait || !trait[1])
		return "This one cannot be chosen."
	var/list/work = outbreak_occupations()[occupation]
	if (name in work["traits"])
		return "It comes with the occupation."
	for (var/other in traits + work["traits"])
		var/list/theirs = outbreak_traits()[other]
		if ((length(trait) >= 3 && (other in trait[3])) || (length(theirs) >= 3 && (name in theirs[3])))
			return "It does not go with [lowertext(other)]."
	return null

/// Returns what is wrong with a choice as a whole, or null when somebody may start with it.
/proc/outbreak_choice_problem(occupation, list/traits)
	if (!(occupation in outbreak_occupations()))
		return "Choose an occupation."
	var/list/so_far = list()
	for (var/name in traits)
		var/problem = outbreak_trait_problem(name, occupation, so_far)
		if (problem)
			return "[name]: [problem]"
		so_far += name
	var/left = outbreak_points(occupation, traits)
	if (left < 0)
		return "You are [-left] point\s short. Take a bad trait, or leave out a good one."
	return null

/// Makes H the survivor of this choice: skills, traits, clothes and what they have on them.
/mob/living/human/proc/outbreak_become(occupation, list/traits)
	survivor = new
	survivor.occupation = (occupation in outbreak_occupations()) ? occupation : "Out of work"
	survivor.smoked_at = ground_minute()
	// Everybody starts untrained, whatever the body was made with.
	for (var/skill in outbreak_skills())
		if (length(outbreak_skills()[skill]) < 3)
			stats[skill] = list(100, 100)
	var/list/work = outbreak_occupations()[survivor.occupation]
	var/list/raise = list()
	for (var/skill in work["skills"])
		raise[skill] += work["skills"][skill]
	// A list plus null holds a null, which would be a trait without a name.
	for (var/name in traits + (work["traits"] || list()))
		survivor.traits[name] = TRUE
		var/list/trait = outbreak_traits()[name]
		if (length(trait) >= 4)
			for (var/skill in trait[4])
				raise[skill] += trait[4][skill]
	for (var/skill in raise)
		outbreak_raise(skill, raise[skill])
		if (raise[skill] > 0)
			survivor.head_start[skill] = raise[skill]
	if (length(work["knows"]))
		known_recipe_nodes = clean_recipe_node_ids(known_recipe_nodes) | clean_recipe_node_ids(work["knows"])
	if (survivor.has("Heavy"))
		calories = CALORIE_SET_POINT
	else if (survivor.has("Thin"))
		calories = CALORIE_LEAN + 500

/// Dresses H for their occupation and gives them what they had on them.
/mob/living/human/proc/outbreak_outfit()
	var/list/work = outbreak_occupations()[survivor.occupation]
	var/list/clothes = work["clothes"]
	if (!clothes)
		clothes = list(pick(/obj/item/clothing/under/modern1, /obj/item/clothing/under/modern2, /obj/item/clothing/under/modern3, /obj/item/clothing/under/modern4, /obj/item/clothing/under/modern7, /obj/item/clothing/under/modern8), /obj/item/clothing/shoes/leather)
	for (var/path in clothes)
		var/obj/item/clothing/C = new path(src)
		var/slot = slot_w_uniform
		if (istype(C, /obj/item/clothing/shoes))
			slot = slot_shoes
		else if (istype(C, /obj/item/clothing/head))
			slot = slot_head
		else if (istype(C, /obj/item/clothing/gloves))
			slot = slot_gloves
		equip_to_slot_or_del(C, slot)
	var/obj/item/weapon/storage/backpack/satchel/bag = new(src)
	equip_to_slot_or_del(bag, slot_back)
	for (var/path in work["things"])
		var/obj/item/I = new path(get_turf(src))
		if (!QDELETED(bag) && bag.can_be_inserted(I, TRUE))
			bag.handle_item_insertion(I, TRUE)
		else if (!put_in_hands(I))
			I.forceMove(get_turf(src))
	if (survivor.has("Smoker"))
		for (var/path in list(/obj/item/weapon/storage/fancy/cigarettes/randompack, /obj/item/weapon/flame/lighter/random))
			var/obj/item/I = new path(src)
			if (!equip_to_slot_if_possible(I, isnull(l_store) ? slot_l_store : slot_r_store, FALSE, TRUE, FALSE))
				I.forceMove(get_turf(src))
