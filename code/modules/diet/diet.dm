// Balanced diet (issue #3313). See docs/balanced-diet.md for the design and numbers.
// Actual metabolized nutrition feeds four bounded, slowly decaying nutrient reserves.
// Balanced reserves and enjoyed foods raise the stamina ceiling, the energy that
// running and physical work already spend. Calories, the stomach and malnourishment
// are in calories.dm.

#define DIET_RESERVE_CAP 150
#define DIET_RESERVE_START 80
#define DIET_ADEQUATE 40
#define DIET_PLENTY 100
#define DIET_DECAY 0.0003 // fraction of each reserve lost per one-second Life tick, about a 38-minute half-life
#define DIET_ENJOY_DECAY 0.0004 // food enjoyment fades at its own rate, about a 29-minute half-life
#define DIET_GROUP_BONUS 0.05
#define DIET_ENJOY_CAP 100
#define DIET_ENJOY_RATE 0.5
#define DIET_ENJOY_BONUS 0.1
#define DIET_BONUS_CAP 0.25
#define DIET_TASTE_SHARE 0.25 // minimum flavour share that counts for tastes
#define DIET_TASTE_EXPOSURE 1 // units of a flavour eaten before its taste is learned
#define DIET_WARN_TICKS 900 // about 15 minutes of sustained imbalance (one-second Life ticks)
#define DIET_FATIGUE_TICKS 2700 // about 45 minutes
#define DIET_FATIGUE_FACTOR 0.75
#define DIET_DISH_BONUS 0.25
#define DIET_DISH_POINTS 30 // nutrition per unit of nutriment
#define DIET_NOURISHED_FROM 60 // a reserve above this starts to count toward being well fed
#define DIET_PRACTICE_BONUS 0.10 // most extra practice skill gain from being well fed
#define DIET_WORK_REFUND 0.10 // most stamina returned for finished mining or chopping
#define DIET_TASTE_MOOD_GAP 6000 // deciseconds between taste-driven mood shifts

// Global switch for the mild fatigue penalty. It applies only on maps that set
// diet_penalties (the Nomads maps, where every nutrient group has a renewable
// route in every season; docs/balanced-diet.md).
var/global/diet_penalties_enabled = TRUE

/obj/map_metadata
	var/diet_penalties = FALSE

/obj/map_metadata/nomads
	diet_penalties = TRUE

// Author policy: the map gate comes from code on load, not from a saved copy.
/obj/map_metadata/persistence_runtime_var(var/key)
	if (key == "diet_penalties")
		return TRUE
	return ..(key)

/// Returns TRUE when diet penalties are enabled and the map uses them.
/proc/diet_penalties_active()
	return diet_penalties_enabled && map && map.diet_penalties

var/global/list/diet_groups = list("carbohydrate", "protein", "fat", "vitamins")

var/global/list/diet_group_sources = list(
	"carbohydrate" = "bread, grain, potatoes, corn or honey",
	"protein" = "meat, eggs, beans or mushrooms",
	"fat" = "meat, eggs, cheese, coconut or cooking oil",
	"vitamins" = "vegetables, fruit, citrus juice, berries, wild greens, turnips, mushrooms or pine bark tea")

// Flavour descriptors carried in nutriment data (ingredient lineage) to nutrient shares.
var/global/list/diet_descriptor_profiles = diet_descriptor_profiles_table()
/// Returns the table mapping food descriptors to nutrient group shares.
/proc/diet_descriptor_profiles_table()
	return list(
	"bread" = list("carbohydrate" = 1), "toasted bread" = list("carbohydrate" = 1),
	"bun" = list("carbohydrate" = 1), "dough" = list("carbohydrate" = 1),
	"wheat" = list("carbohydrate" = 1), "oats" = list("carbohydrate" = 1),
	"barley" = list("carbohydrate" = 1), "rice" = list("carbohydrate" = 1),
	"corn" = list("carbohydrate" = 1), "potato" = list("carbohydrate" = 0.8, "vitamins" = 0.2),
	"potatoes" = list("carbohydrate" = 0.8, "vitamins" = 0.2), "noodles" = list("carbohydrate" = 1),
	"biscuits" = list("carbohydrate" = 1), "sugar" = list("carbohydrate" = 1),
	"sweetness" = list("carbohydrate" = 0.5, "vitamins" = 0.5),
	"carrot" = list("vitamins" = 0.8, "carbohydrate" = 0.2), "cabbage" = list("vitamins" = 1),
	"tomato" = list("vitamins" = 1), "turnip" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"vegetables" = list("vitamins" = 1), "canned vegetables" = list("vitamins" = 1),
	"fruit" = list("vitamins" = 0.7, "carbohydrate" = 0.3), "apple" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"beans" = list("protein" = 0.5, "carbohydrate" = 0.5),
	"mushroom" = list("vitamins" = 0.5, "protein" = 0.5), "mushrooms" = list("vitamins" = 0.5, "protein" = 0.5),
	"earthy mushroom" = list("vitamins" = 0.5, "protein" = 0.5),
	"greens" = list("vitamins" = 1), "stinging greens" = list("vitamins" = 1), "bitter greens" = list("vitamins" = 1),
	"garlic" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"meat" = list("protein" = 0.7, "fat" = 0.3), "canned meat" = list("protein" = 0.7, "fat" = 0.3),
	"fish" = list("protein" = 0.8, "fat" = 0.2), "salmon" = list("protein" = 0.7, "fat" = 0.3),
	"egg" = list("protein" = 0.6, "fat" = 0.4), "tofu" = list("protein" = 0.8, "fat" = 0.2),
	"fried eggs" = list("protein" = 0.6, "fat" = 0.4),
	"fried egg white and egg yolk" = list("protein" = 0.6, "fat" = 0.4),
	"chicken" = list("protein" = 0.7, "fat" = 0.3),
	"baked potato" = list("carbohydrate" = 0.8, "vitamins" = 0.2),
	"raw potato" = list("carbohydrate" = 0.8, "vitamins" = 0.2),
	"pumpkin" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"orange" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"lemon" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"lime" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"cherry" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"chocolate" = list("fat" = 0.5, "carbohydrate" = 0.5),
	"cheese" = list("fat" = 0.5, "protein" = 0.5), "cream" = list("fat" = 1),
	"olive oil" = list("fat" = 1), "olives" = list("fat" = 0.7, "vitamins" = 0.3),
	"seafood" = list("protein" = 0.8, "fat" = 0.2))

// Texture and seasoning words in flavour data are not ingredients. They are left out
// of the nutrient profile, so jerky ("meat", "jaw tension") is not mostly carbohydrate.
var/global/list/diet_neutral_descriptors = list("jaw tension", "spices", "salt", "vinegar", "sourness")

// Reagents whose own identity fixes the profile, regardless of carried flavour.
var/global/list/diet_reagent_profiles = diet_reagent_profiles_table()
/// Returns the table mapping reagent ids to nutrient group shares.
/proc/diet_reagent_profiles_table()
	return list(
	"protein" = list("protein" = 0.7, "fat" = 0.3), "egg" = list("protein" = 0.6, "fat" = 0.4),
	"cornoil" = list("fat" = 1), "butter" = list("fat" = 1), "lard" = list("fat" = 1),
	"honey" = list("carbohydrate" = 1),
	"flour" = list("carbohydrate" = 1), "barleyflour" = list("carbohydrate" = 1),
	"oatflour" = list("carbohydrate" = 1), "rice" = list("carbohydrate" = 1),
	"glucose" = list("carbohydrate" = 1), "sugar" = list("carbohydrate" = 1), "tomato" = list("vitamins" = 1),
	"milk" = list("protein" = 0.5, "fat" = 0.3, "carbohydrate" = 0.2),
	"bmilk" = list("protein" = 0.5, "fat" = 0.3, "carbohydrate" = 0.2),
	"cream" = list("fat" = 0.8, "protein" = 0.2),
	"carrotjuice" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"tomatojuice" = list("vitamins" = 0.9, "carbohydrate" = 0.1),
	"berryjuice" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"applejuice" = list("vitamins" = 0.6, "carbohydrate" = 0.4),
	"grapejuice" = list("vitamins" = 0.6, "carbohydrate" = 0.4),
	"watermelonjuice" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	"banana" = list("carbohydrate" = 0.6, "vitamins" = 0.4),
	"sapodillajuice" = list("carbohydrate" = 0.5, "vitamins" = 0.5),
	"zucchinijuice" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"sapotejuice" = list("carbohydrate" = 0.5, "vitamins" = 0.5),
	"ale" = list("carbohydrate" = 1), "beer" = list("carbohydrate" = 1),
	"wheatbeer" = list("carbohydrate" = 1), "mead" = list("carbohydrate" = 1),
	"cider" = list("carbohydrate" = 0.7, "vitamins" = 0.3),
	"coconutmilk" = list("fat" = 0.6, "carbohydrate" = 0.4), "apricotjuice" = list("vitamins" = 0.7, "carbohydrate" = 0.3),
	// Citrus juice: squeezed from the fruit (grown.dm), mostly vitamins and a little sugar.
	"lemonjuice" = list("vitamins" = 0.8, "carbohydrate" = 0.2), "limejuice" = list("vitamins" = 0.8, "carbohydrate" = 0.2),
	"orangejuice" = list("vitamins" = 0.7, "carbohydrate" = 0.3))

// Taste identity for reagents that carry no flavour data of their own.
var/global/list/diet_reagent_descriptors = diet_reagent_descriptors_table()
/// Returns the table mapping reagent ids to fallback flavour descriptors.
/proc/diet_reagent_descriptors_table()
	return list(
	"protein" = "meat", "egg" = "egg", "honey" = "honey",
	"sugar" = "sweetness", "ale" = "barley", "beer" = "barley",
	"wheatbeer" = "wheat", "mead" = "honey", "cider" = "fruit")

// Taste categories are separate from nutrients. Every listed flavour is carried by a
// reachable food; tests/balanced_diet checks this against the food sources.
var/global/list/diet_taste_categories = diet_taste_categories_table()
/// Returns the table of taste categories and the food descriptors in each.
/proc/diet_taste_categories_table()
	return list(
	"grain" = list("wheat", "oats", "barley", "rice", "corn"),
	"vegetable" = list("potato", "carrot", "cabbage", "tomato", "turnip", "beans", "mushroom"),
	"animal" = list("meat", "egg"),
	"fruit and sweet" = list("fruit", "honey", "sweetness"))

var/global/list/diet_validated_category_cache

// A category needs two distinct flavours not claimed by an earlier category, or it
// is left out (and logged) rather than generating overlapping preferences.
/// Returns the categories with invalid or duplicated descriptors removed.
/proc/diet_validate_categories(list/categories)
	var/list/valid = list()
	var/list/claimed = list()
	for (var/category in categories)
		var/list/options = list()
		for (var/descriptor in categories[category])
			if (istext(descriptor) && length(descriptor) && !(descriptor in claimed) && !(descriptor in options))
				options += descriptor
		if (options.len < 2)
			log_debug("Diet taste category [category] has fewer than two distinct reachable flavours and is skipped.")
			continue
		claimed += options
		valid[category] = options
	return valid

/// Returns the validated taste categories, caching them on first use.
/proc/diet_taste_categories_valid()
	if (!islist(diet_validated_category_cache))
		diet_validated_category_cache = diet_validate_categories(diet_taste_categories)
	return diet_validated_category_cache

// descriptor => share (0..1) of a reagent's carried flavour lineage.
/// Returns the share of each flavour descriptor in reagent R.
/proc/diet_flavor_shares(datum/reagent/R)
	var/list/shares = list()
	if (!R)
		return shares
	var/total = 0
	if (islist(R.data))
		var/list/flavours = R.data
		for (var/descriptor in flavours)
			if (!istext(descriptor))
				continue
			var/weight = flavours[descriptor]
			if (isnum(weight) && weight > 0)
				shares[descriptor] = weight
				total += weight
	if (total <= 0)
		shares = list()
		var/fallback = diet_reagent_descriptors[R.id]
		if (fallback)
			shares[fallback] = 1
		return shares
	for (var/descriptor in shares)
		shares[descriptor] = shares[descriptor] / total
	return shares

// group => share, summing to 1. Unknown flavours count as generic carbohydrate.
/// Returns the nutrient group profile of reagent R.
/proc/diet_profile_for(datum/reagent/R)
	var/list/profile = list()
	if (!R)
		return profile
	var/list/fixed = diet_reagent_profiles[R.id]
	if (islist(fixed))
		return fixed.Copy()
	var/list/flavours = diet_flavor_shares(R)
	if (!flavours.len)
		profile["carbohydrate"] = 1
		return profile
	var/counted = 0
	for (var/descriptor in flavours)
		if (descriptor in diet_neutral_descriptors)
			continue
		counted += flavours[descriptor]
		var/list/known = diet_descriptor_profiles[descriptor]
		if (!islist(known))
			known = list("carbohydrate" = 1)
		for (var/group in known)
			profile[group] = (profile[group] || 0) + known[group] * flavours[descriptor]
	if (counted <= 0)
		return list("carbohydrate" = 1)
	for (var/group in profile)
		profile[group] = profile[group] / counted
	return profile

// descriptor => share of a whole container's food lineage, weighted by the nutrition
// each reagent carries. Meat and eggs are their own reagents rather than nutriment
// flavours, so a dish's lineage must read every nutritious reagent, not just nutriment.
/// Returns the share of each flavour descriptor across the reagents in holder.
/proc/diet_lineage_shares(datum/reagents/holder)
	var/list/lineage = list()
	if (!holder)
		return lineage
	var/total = 0
	for (var/datum/reagent/ingredient in holder.reagent_list)
		var/points = diet_reagent_points(ingredient, ingredient.volume)
		if (points <= 0)
			continue
		total += points
		var/list/shares = diet_flavor_shares(ingredient)
		for (var/descriptor in shares)
			lineage[descriptor] = (lineage[descriptor] || 0) + shares[descriptor] * points
	if (total <= 0)
		return list()
	for (var/descriptor in lineage)
		lineage[descriptor] = lineage[descriptor] / total
	return lineage

/// Returns the reagent with the given id in holder, or null.
/proc/diet_find_reagent(datum/reagents/holder, id)
	if (!holder)
		return null
	for (var/datum/reagent/R in holder.reagent_list)
		if (R.id == id)
			return R
	return null

/// Returns the nutrition points that amount of reagent R gives.
/proc/diet_reagent_points(datum/reagent/R, amount)
	if (istype(R, /datum/reagent/nutriment))
		var/datum/reagent/nutriment/N = R
		return max(0, N.nutriment_factor * amount)
	if (istype(R, /datum/reagent/drink))
		var/datum/reagent/drink/D = R
		return max(0, D.nutrition * amount)
	if (istype(R, /datum/reagent/ethanol))
		var/datum/reagent/ethanol/E = R
		return max(0, E.nutriment_factor * amount)
	if (istype(R, /datum/reagent/sugar))
		return max(0, 2 * amount)
	return 0

/* Character tastes: hidden, per character life (mind), learned only by eating. */

/datum/mind
	var/list/diet_tastes // descriptor => 1 (liked) or -1 (disliked); never shown
	var/diet_taste_token // identifies this character's taste generation in notes
	var/list/diet_taste_exposure
	var/list/diet_tastes_known // only the facts this character has learned

/// Makes sure this mind has its taste preference lists set up.
/datum/mind/proc/diet_ensure_tastes()
	if (islist(diet_tastes) && istext(diet_taste_token) && length(diet_taste_token))
		return
	diet_tastes = list()
	diet_taste_exposure = list()
	diet_tastes_known = list()
	diet_taste_token = md5("[world.realtime]-[world.time]-[rand(1, 999999999)]-[key]")
	var/list/categories = diet_taste_categories_valid()
	for (var/category in categories)
		var/list/options = categories[category]
		options = options.Copy()
		var/liked = pick_n_take(options)
		var/disliked = pick(options)
		diet_tastes[liked] = 1
		diet_tastes[disliked] = -1

/// Records exposure to a flavour descriptor. Returns TRUE when the mind has a preference for it.
/datum/mind/proc/diet_expose(descriptor, units)
	if (!istext(descriptor) || units <= 0 || !islist(diet_tastes))
		return FALSE
	var/preference = diet_tastes[descriptor]
	if (!preference)
		return FALSE
	if (!islist(diet_taste_exposure))
		diet_taste_exposure = list()
	if (!islist(diet_tastes_known))
		diet_tastes_known = list()
	if (diet_tastes_known[descriptor])
		return FALSE
	diet_taste_exposure[descriptor] = min(DIET_TASTE_EXPOSURE, (diet_taste_exposure[descriptor] || 0) + units)
	if (diet_taste_exposure[descriptor] < DIET_TASTE_EXPOSURE)
		return FALSE
	diet_tastes_known[descriptor] = preference
	var/observation = preference > 0 ? "You enjoy the taste of [descriptor]." : "You dislike the taste of [descriptor]."
	learn_discovery("food_taste", descriptor, diet_taste_token, "Taste: [descriptor]", observation)
	if (current)
		to_chat(current, "<span class='notice'>[observation] You make a note of it (IC > Notes).</span>")
	return TRUE

/* Nutrient reserves and energy capacity, kept on the body. */

/mob/living/human
	var/list/diet_reserves // null until first use so legacy and new bodies start once
	var/diet_enjoyment = 0
	var/diet_imbalance_ticks = 0
	var/tmp/list/diet_last_check
	var/tmp/diet_taste_mood_at = -DIET_TASTE_MOOD_GAP

// The trend snapshot and taste-mood cooldown belong to this round, not the saved body.
/mob/living/human/persistence_runtime_var(key)
	return key == "diet_last_check" || key == "diet_taste_mood_at" || ..()

/// Makes sure this human has a valid reserve for every diet group.
/mob/living/human/proc/diet_ensure()
	if (!islist(diet_reserves))
		diet_reserves = list()
	for (var/group in diet_groups)
		var/value = diet_reserves[group]
		if (!isnum(value))
			diet_reserves[group] = DIET_RESERVE_START
		else
			diet_reserves[group] = clamp(value, 0, DIET_RESERVE_CAP)
	if (!isnum(diet_enjoyment))
		diet_enjoyment = 0
	diet_enjoyment = clamp(diet_enjoyment, 0, DIET_ENJOY_CAP)

/// Returns the reserve of one diet group, clamped to its allowed range.
/mob/living/human/proc/diet_reserve(group)
	if (!islist(diet_reserves) || !isnum(diet_reserves[group]))
		return DIET_RESERVE_START
	return clamp(diet_reserves[group], 0, DIET_RESERVE_CAP)

/// Returns how many diet groups have an adequate reserve.
/mob/living/human/proc/diet_adequate_groups()
	. = 0
	for (var/group in diet_groups)
		if (diet_reserve(group) >= DIET_ADEQUATE)
			.++

/// Returns how many diet groups are depleted.
/mob/living/human/proc/diet_depleted_groups()
	. = 0
	for (var/group in diet_groups)
		if (diet_reserve(group) < DIET_ADEQUATE / 3)
			.++

/// Returns the bonus to lasting fitness gains from digested nutrition, from 0 to 0.30.
/mob/living/human/proc/diet_fitness_bonus()
	var/protein = diet_reserve("protein")
	var/protein_bonus = 0.20 * clamp((protein - DIET_ADEQUATE) / (DIET_PLENTY - DIET_ADEQUATE), 0, 1)
	return protein_bonus + (diet_adequate_groups() == diet_groups.len ? 0.10 : 0)

// Being well fed is a bonus only: an ordinary diet keeps normal practice and work
// costs, and a poor one adds nothing beyond the existing fatigue and malnourishment.
/// Returns how well fed the body is, from 0 (ordinary) to 1 (every nutrient group at plenty).
/mob/living/human/proc/diet_nourishment()
	if (calories <= 0) // starving (diet/calories.dm)
		return 0
	. = 0
	for (var/group in diet_groups)
		. += clamp((diet_reserve(group) - DIET_NOURISHED_FROM) / (DIET_PLENTY - DIET_NOURISHED_FROM), 0, 1)
	. /= max(1, diet_groups.len)

/// Returns the extra share of practice skill gain from being well fed, from 0 to 0.10.
/mob/living/human/proc/diet_practice_bonus()
	return DIET_PRACTICE_BONUS * diet_nourishment()

/// Returns the share of stamina returned for a finished mining or chopping action, from 0 to 0.10.
/mob/living/human/proc/diet_work_refund_share()
	return DIET_WORK_REFUND * diet_nourishment()

/// Credits an existing fitness gain after an exercise action succeeds.
/mob/living/human/proc/adapt_fitness_stat(statname)
	adaptStat(statname, fitness_bonus = diet_fitness_bonus())

/// Returns the stamina capacity bonus from adequate diet groups and food enjoyment.
/mob/living/human/proc/diet_capacity_bonus()
	var/enjoyment = isnum(diet_enjoyment) ? clamp(diet_enjoyment, 0, DIET_ENJOY_CAP) : 0
	return min(DIET_BONUS_CAP, diet_adequate_groups() * DIET_GROUP_BONUS + enjoyment / DIET_ENJOY_CAP * DIET_ENJOY_BONUS)

/// Returns the stamina cap including the diet bonus.
/mob/living/human/proc/diet_stamina_cap()
	var/base = stats["stamina"][2]
	// Malnourishment lowers it (diet/calories.dm).
	return round(round((base + round(base * diet_capacity_bonus())) * justice_ward_pool) * malnourish_stamina_factor()) // faction_magic_law.dm

// Mild fatigue only after prolonged imbalance, only when enabled, never on top of starvation.
/// Returns the factor applied to stamina recovery, lowered by scurvy or a long unbalanced diet.
/mob/living/human/proc/diet_recovery_factor()
	// Scurvy slows it too (naval/life_aboard.dm).
	. = scurvy_recovery_factor() * malnourish_recovery_factor() // and malnourishment (diet/calories.dm)
	if (diet_penalties_active() && diet_imbalance_ticks >= DIET_FATIGUE_TICKS && calories > 0)
		. *= DIET_FATIGUE_FACTOR

/// Recovers some stamina, scaled by the recovery factor and limited by the diet stamina cap.
/mob/living/human/proc/diet_recover_stamina()
	// Not rounded: scurvy and a one-sided diet together leave a low maximum less than a point a tick.
	stats["stamina"][1] = min(stats["stamina"][1] + stats["stamina"][2] * 0.02 * diet_recovery_factor(), diet_stamina_cap())

// Called from metabolism with the amount actually removed this tick, so splitting,
// sharing or diluting food cannot add nutrients that were not eaten.
/// Adds the nutrients of removed units of reagent R to the diet reserves.
/mob/living/human/proc/diet_intake(datum/reagent/R, removed)
	if (!R || removed <= 0 || stat == DEAD)
		return
	var/points = diet_reagent_points(R, removed)
	if (points <= 0)
		return
	diet_ensure()
	var/list/profile = diet_profile_for(R)
	for (var/group in profile)
		if (group in diet_groups)
			diet_store_group(group, points * profile[group])
	if (!mind || mind.current != src)
		return
	mind.diet_ensure_tastes()
	var/list/flavours = diet_flavor_shares(R)
	var/liked = 0
	var/disliked = 0
	for (var/descriptor in flavours)
		var/share = flavours[descriptor]
		if (share < DIET_TASTE_SHARE)
			continue
		var/preference = mind.diet_tastes[descriptor]
		if (!preference)
			continue
		if (preference > 0)
			liked += share
		else
			disliked += share
		mind.diet_expose(descriptor, removed * share)
	if (liked || disliked)
		var/net = liked - disliked
		diet_enjoyment = clamp(diet_enjoyment + points * net * DIET_ENJOY_RATE, 0, DIET_ENJOY_CAP)
		if (stat == CONSCIOUS && world.time - diet_taste_mood_at >= DIET_TASTE_MOOD_GAP)
			if (net >= 0.3)
				diet_taste_mood_at = world.time
				adjust_mood(2, "a food you enjoy")
			else if (net <= -0.3)
				diet_taste_mood_at = world.time
				adjust_mood(-2, "a food you dislike")

// The body keeps to equilibrium: a group already at plenty is not stored but
// passed, and protein the body does not need is filtered by the kidneys (diet/calories.dm).
/// Stores gain in one diet group's reserve and passes what the body does not need.
/mob/living/human/proc/diet_store_group(group, gain)
	if (gain <= 0)
		return
	var/now = diet_reserves[group]
	var/kept = now >= DIET_PLENTY ? 0 : min(gain, DIET_RESERVE_CAP - now)
	diet_reserves[group] = now + kept
	var/excess = gain - kept
	if (excess <= 0)
		return
	queue_bowel_waste(pass_excess_food(excess))
	if (group == "protein")
		kidney_filter(excess * KIDNEY_PROTEIN_LOAD)

// Net liked share of a flavour lineage for this character (trace flavours ignored).
/// Returns the share of the given flavours that this human likes.
/mob/living/human/proc/diet_liked_share(list/flavours)
	if (!islist(flavours) || !mind || mind.current != src)
		return 0
	mind.diet_ensure_tastes()
	. = 0
	for (var/descriptor in flavours)
		if (flavours[descriptor] >= DIET_TASTE_SHARE)
			. += flavours[descriptor] * (mind.diet_tastes[descriptor] || 0)

// A prepared dish made from liked ingredients is better than the ingredients alone.
// The flavours are the bowl's actual lineage before the bite. Credit is limited to
// the bowl's finite paid food, so refills or dilution cannot renew it.
/// Credits a cooked dish of the given quality and food amount to the diet, when its flavours are liked.
/mob/living/human/proc/diet_credit_dish(quality, food, list/flavours)
	quality = clamp(round(quality), 0, 3)
	if (!quality || food <= 0 || stat == DEAD)
		return
	var/net = diet_liked_share(flavours)
	if (net <= 0)
		return
	diet_ensure()
	diet_enjoyment = clamp(diet_enjoyment + food * DIET_DISH_POINTS * net * DIET_ENJOY_RATE * DIET_DISH_BONUS * quality, 0, DIET_ENJOY_CAP)

// Diet messages go through one proc so the native probe can observe them.
/// Sends a diet message to this human.
/mob/living/human/proc/diet_notify(message)
	to_chat(src, message)

/// Periodic diet handling: uses up reserves and applies imbalance effects.
/mob/living/human/proc/handle_diet()
	if (stat == DEAD)
		return
	diet_ensure()
	// Sleeping through Sleep keeps reserves as they were, like hunger; any other
	// sleep or unconsciousness uses them up ten times more slowly and never builds
	// the narrow-diet warning.
	if (inducedSSD)
		return
	var/rate = stat == UNCONSCIOUS ? 0.1 : 1
	for (var/group in diet_groups)
		diet_reserves[group] = max(0, diet_reserves[group] - diet_reserves[group] * DIET_DECAY * rate)
	diet_enjoyment = max(0, diet_enjoyment - diet_enjoyment * DIET_ENJOY_DECAY * rate)
	if (stat == UNCONSCIOUS)
		return
	handle_scurvy() // naval/life_aboard.dm
	handle_malnourishment() // diet/calories.dm
	if (diet_adequate_groups() <= 2)
		diet_imbalance_ticks = min(DIET_FATIGUE_TICKS * 2, diet_imbalance_ticks + 1)
		if (diet_imbalance_ticks == DIET_WARN_TICKS)
			diet_notify("<span class='warning'>Your meals have been narrow lately. A more varied diet would restore your energy; use Check Diet in the IC tab.</span>")
		else if (diet_imbalance_ticks == DIET_FATIGUE_TICKS && diet_penalties_active())
			diet_notify("<span class='warning'>Your narrow diet leaves you tired; your stamina recovers more slowly until you eat more varied food.</span>")
	else if (diet_imbalance_ticks)
		// Announce recovery only when the narrow-diet warning was actually in effect,
		// so a brief dip below adequate never produces an unexplained message.
		var/was_warned = diet_imbalance_ticks >= DIET_WARN_TICKS
		diet_imbalance_ticks = max(0, diet_imbalance_ticks - 3)
		if (was_warned && diet_imbalance_ticks < DIET_WARN_TICKS)
			diet_notify("<span class='notice'>Your varied meals have restored your usual energy.</span>")

/// Returns a word (plenty, adequate, low or depleted) for a diet reserve value.
/proc/diet_level_word(value)
	if (value >= DIET_PLENTY)
		return "plenty"
	if (value >= DIET_ADEQUATE)
		return "adequate"
	if (value >= DIET_ADEQUATE / 3)
		return "low"
	return "depleted"

/// Returns an HTML text describing this human's diet reserves for each group.
/mob/living/human/proc/diet_status_text()
	diet_ensure()
	var/list/lines = list("<b>Diet</b>")
	lines += calorie_status_lines() // diet/calories.dm
	var/list/low = list()
	for (var/group in diet_groups)
		var/value = diet_reserves[group]
		var/trend = ""
		if (islist(diet_last_check) && isnum(diet_last_check[group]))
			var/delta = value - diet_last_check[group]
			trend = delta > 1 ? ", rising" : (delta < -1 ? ", falling" : ", steady")
		lines += "[capitalize(group)]: [diet_level_word(value)][trend]"
		if (value < DIET_ADEQUATE)
			low += group
	diet_last_check = diet_reserves.Copy()
	var/base = stats["stamina"][2]
	var/bonus = diet_capacity_bonus()
	lines += "Energy capacity: [diet_stamina_cap()] (base [base], diet +[round(bonus * 100)]%). Available: [round(stats["stamina"][1])]."
	lines += "Fitness training: +[round(diet_fitness_bonus() * 100)]% gain from diet. Protein and balanced meals improve gains from completed workouts."
	var/practice = round(diet_practice_bonus() * 100)
	var/refund = round(diet_work_refund_share() * 100)
	if (practice || refund)
		lines += "Well fed: +[practice]% practice skill gain, and [refund]% of the stamina comes back when you finish mining or chopping."
	else
		lines += "Well fed: no bonus yet. Keep every nutrient above adequate, toward plenty, for faster practice and lighter mining and chopping."
	if (diet_enjoyment >= DIET_ENJOY_CAP / 3)
		lines += "You have been enjoying your food, which adds to your energy."
	if (diet_imbalance_ticks >= DIET_FATIGUE_TICKS && diet_penalties_active() && calories > 0)
		lines += "<span class='warning'>Your narrow diet is slowing your stamina recovery.</span>"
	else if (diet_imbalance_ticks >= DIET_WARN_TICKS)
		lines += "<span class='warning'>Your diet has been narrow for a while[diet_penalties_active() ? "; if it continues your stamina will recover more slowly" : ""].</span>"
	for (var/group in low)
		lines += "For more [group], eat [diet_group_sources[group]]."
	if (!low.len)
		lines += "Your diet is balanced. Variety keeps it that way; one missed meal will not undo it."
	// Scurvy (naval/life_aboard.dm).
	var/scurvy_line = scurvy_text()
	if (scurvy_line)
		lines += "<span class='warning'>[scurvy_line]</span>"
	return jointext(lines, "<br>")

/// Shows the user their diet reserves in chat.
/mob/living/human/verb/check_diet()
	set name = "Check Diet"
	set category = "IC"
	if (stat == DEAD)
		return
	to_chat(src, diet_status_text())

// Nutrient contributions of a food's actual contents, plus tastes this character has learned.
/// Returns a text summarising which diet groups the food F would feed.
/mob/living/human/proc/diet_food_summary(obj/item/weapon/reagent_containers/food/F)
	if (!F || !F.reagents || !F.reagents.reagent_list.len)
		return ""
	var/list/totals = list()
	var/total = 0
	var/list/known = list()
	for (var/datum/reagent/R in F.reagents.reagent_list)
		var/points = diet_reagent_points(R, R.volume)
		if (points <= 0)
			continue
		var/list/profile = diet_profile_for(R)
		for (var/group in profile)
			totals[group] = (totals[group] || 0) + points * profile[group]
			total += points * profile[group]
		if (mind && islist(mind.diet_tastes_known))
			var/list/flavours = diet_flavor_shares(R)
			for (var/descriptor in flavours)
				if (flavours[descriptor] >= DIET_TASTE_SHARE && mind.diet_tastes_known[descriptor])
					known[descriptor] = mind.diet_tastes_known[descriptor]
	if (total <= 0)
		return ""
	var/list/parts = list()
	for (var/group in diet_groups)
		var/share = (totals[group] || 0) / total
		if (share >= 0.5)
			parts += "mostly [group]"
		else if (share >= 0.2)
			parts += "some [group]"
		else if (share > 0.02)
			parts += "a little [group]"
	. = "Nutrients: [jointext(parts, ", ")]."
	for (var/descriptor in known)
		. += " You know you [known[descriptor] > 0 ? "enjoy" : "dislike"] the taste of [descriptor]."

#undef DIET_TASTE_MOOD_GAP
