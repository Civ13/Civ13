// Weeds and slugs in the gardens of an Outbreak county. Weeds come up beside a
// crop and take what the earth feeds it; slugs come on wet nights and eat it.
// An empty hand pulls the weeds and picks the slugs off. Pesticide
// (green_revolution.dm) keeps slugs away, and salt round a plant kills them.

/// Chance, each minute a crop grows, that weeds spread, and that slugs come when it is wet or dark.
#define WEED_CHANCE 3
#define SLUG_CHANCE 3
/// The most of either on one plant.
#define PEST_MOST 3

/obj/structure/farming/plant
	/// How overgrown its plot is, and how many slugs are on it: 0 to 3 each. Only in an Outbreak world.
	var/weeds = 0
	var/slugs = 0

/// One minute of weeds and slugs.
/obj/structure/farming/plant/proc/outbreak_garden_minute()
	if (!outbreak() || vstatic || wild || stage > readyStageMax || istype(src, /obj/structure/farming/plant/tree))
		return
	var/wet = findtext(weather_look_at(src), "rain") ? TRUE : FALSE
	if (weeds < PEST_MOST && season != SEASON_WINTER && prob(WEED_CHANCE * (wet ? 2 : 1)))
		weeds++
	if (slugs < PEST_MOST && !pest_proof && season != SEASON_WINTER && (wet || time_of_day == "Night") && prob(SLUG_CHANCE * (wet ? 2 : 1) * (weeds ? 1.5 : 1)))
		slugs++
	if (pest_proof)
		slugs = 0
	outbreak_pests_bite()
	draw_pests()

/// Lets the weeds and slugs on it do their harm for a minute.
/obj/structure/farming/plant/proc/outbreak_pests_bite()
	if (weeds)
		var/turf/floor/dirt/D = loc
		if (istype(D))
			D.soil_nutrition = max(D.min_soil_nutrition, D.soil_nutrition - weeds)
	if (!slugs || !prob(6 * slugs))
		return
	// They eat a growing plant back, and a seedling whole.
	if (stage <= 2 && slugs >= PEST_MOST)
		set_dead("eaten")
		slugs = 0
	else if (stage > 1 && stage < readyStageMin)
		stage--
	else if (readyHarvest())
		thirsty_minutes += 2 // part of the harvest is gone (crop_watering.dm)

/// Draws its weeds and slugs.
/obj/structure/farming/plant/proc/draw_pests()
	for (var/n in 1 to PEST_MOST)
		overlays -= image('icons/farming/garden_pests.dmi', "weeds[n]")
		overlays -= image('icons/farming/garden_pests.dmi', "slugs[n]")
	if (weeds)
		overlays += image('icons/farming/garden_pests.dmi', "weeds[weeds]")
	if (slugs)
		overlays += image('icons/farming/garden_pests.dmi', "slugs[slugs]")

/// Lets user pull the weeds and pick off the slugs with an empty hand. Returns TRUE when there was something to do.
/obj/structure/farming/plant/proc/outbreak_tend(mob/living/human/user)
	if (!istype(user) || user.a_intent == I_HARM || user.get_active_hand() || !(weeds || slugs))
		return FALSE
	to_chat(user, SPAN_NOTICE(weeds && slugs ? "You start pulling the weeds and picking off the slugs." : (weeds ? "You start pulling the weeds." : "You start picking off the slugs.")))
	if (do_after(user, 12 * (weeds + slugs) / max(0.5, user.getStatCoeff("farming")), src) && !QDELETED(src))
		weeds = 0
		slugs = 0
		draw_pests()
		user.adaptStat("farming", 0.3)
		to_chat(user, SPAN_NOTICE("[src] stands in clean earth again."))
	return TRUE

/// Sprinkles salt from C round it. Returns TRUE when that killed slugs.
/obj/structure/farming/plant/proc/outbreak_salt(obj/item/weapon/reagent_containers/C, mob/user)
	if (!slugs || !istype(C) || !C.reagents?.has_reagent("sodiumchloride", 1))
		return FALSE
	C.reagents.remove_reagent("sodiumchloride", 1)
	slugs = 0
	draw_pests()
	to_chat(user, SPAN_NOTICE("You sprinkle salt round [src]. The slugs shrivel up."))
	return TRUE

/// Returns what anyone sees of weeds and slugs on it.
/obj/structure/farming/plant/proc/outbreak_garden_lines()
	. = list()
	if (weeds)
		. += SPAN_WARNING(weeds == 1 ? "A few weeds grow round it." : "Weeds are choking it. Pull them with an empty hand.")
	if (slugs)
		. += SPAN_WARNING(slugs == 1 ? "There is a slug on it." : "Slugs are eating it. Pick them off with an empty hand, or sprinkle salt round it.")

#undef WEED_CHANCE
#undef SLUG_CHANCE
#undef PEST_MOST
