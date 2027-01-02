// Calories, the stomach, malnourishment and waste (docs/calories.md).
//
// The body keeps a calorie store (kcal). Work burns it, sleep does not, and
// only an empty store starves. `nutrition` is the stomach: it fills as food is
// digested and empties over time. Hunger warnings follow the calorie store,
// not stomach fullness. Malnourishment is tracked on its own and builds while the
// store is lean or the diet narrow. The body keeps to equilibrium: food it no
// longer needs is not stored but passed, and the kidneys spend water filtering
// protein and salt it does not want.
// Defines: code/__defines/calories.dm.

#define CALORIE_NOTICE_GAP (3 MINUTES)
#define HUNGER_NOTICE_GAP (5 MINUTES)
#define STARVE_TOX_PER_TICK 0.05 // about 3 toxin damage a minute at an empty store
#define MALNOURISH_RISE (1 / 60) // a point a minute while lean or the diet is narrow
#define MALNOURISH_STARVE_RISE (1 / 6) // a point every six seconds at an empty store
#define MALNOURISH_FALL (1 / 60)
#define KIDNEY_RECENT_MAX 200
#define KIDNEY_RECENT_NOTE 20 // Body Status notes busy kidneys above this
#define RECENT_MEALS_MAX 5

/mob/living/human
	var/calories = CALORIE_START // kcal stored in the body
	var/malnourishment = 0 // 0 to MALNOURISH_MAX
	var/bowel_pending = 0 // digested food waste still in transit to the bowels
	var/tmp/next_calorie_notice = 0
	var/tmp/next_hunger_notice = 0
	var/tmp/malnourish_told = 0 // highest stage announced: 0, MALNOURISH_MILD or MALNOURISH_SEVERE
	var/tmp/kidney_recent = 0 // recent kidney load, fading; shown in Body Status
	var/tmp/list/recent_meals // list(name, kcal, nutrients text, world.time), newest last

/mob/living/human/persistence_runtime_var(key)
	if (key == "next_calorie_notice" || key == "next_hunger_notice" || key == "malnourish_told" || key == "kidney_recent" || key == "recent_meals")
		return TRUE
	return ..()

/// Spends points of food energy (the old hunger units) from the calorie store.
/mob/living/human/proc/burn_food(points)
	if (points > 0)
		burn_calories(points * KCAL_PER_FOOD_POINT)

/// Spends kcal from the calorie store, never below empty.
/mob/living/human/proc/burn_calories(kcal)
	if (kcal > 0)
		calories = max(0, calories - kcal)

/// Returns the share of digested food the body keeps at the current store.
/mob/living/human/proc/calorie_absorb_share()
	if (calories <= CALORIE_SET_POINT)
		return 1
	var/over = (calories - CALORIE_SET_POINT) / (CALORIE_MAX - CALORIE_SET_POINT)
	return max(CALORIE_MIN_ABSORB, 1 - (1 - CALORIE_MIN_ABSORB) * over)

/// Digests points of food into the calorie store and queues waste for the bowels. Returns the points absorbed.
/mob/living/human/proc/digest_food(points)
	if (points <= 0 || stat == DEAD)
		return 0
	var/waste = (calories < CALORIE_LEAN ? 0.5 : 1) * WASTE_PER_FOOD_POINT // a hungry body keeps nearly everything
	var/kept = points * calorie_absorb_share()
	kept = min(kept, max(0, CALORIE_MAX - calories) / KCAL_PER_FOOD_POINT)
	calories += kept * KCAL_PER_FOOD_POINT
	waste *= kept
	queue_bowel_waste(waste + pass_excess_food(points - kept))
	return kept

/// Queues waste from digested food so it reaches the bowels over time rather than immediately.
/mob/living/human/proc/queue_bowel_waste(amount)
	if (amount <= 0 || stat == DEAD)
		return
	bowel_pending += amount

/// Moves one life tick of digesting food waste into the bowels.
/mob/living/human/proc/tick_bowel_digestion()
	if (bowel_pending <= 0)
		bowel_pending = 0
		return
	var/rate = BOWEL_DIGEST_RATE * (stat == UNCONSCIOUS ? STOMACH_ASLEEP_SHARE : 1)
	var/moved = min(bowel_pending, rate)
	bowel_pending -= moved
	bowels += moved

/// Returns the bowels that points of food the body does not want add.
/mob/living/human/proc/pass_excess_food(points)
	if (points <= 0)
		return 0
	return points * WASTE_PER_FOOD_POINT * WASTE_EXCESS_MULT

/// The kidneys filter load: it costs that much water and fills the bladder by it.
/mob/living/human/proc/kidney_filter(load)
	if (load <= 0 || stat == DEAD)
		return
	if (water > 0)
		water = max(0, water - load)
	bladder += load
	kidney_recent = min(KIDNEY_RECENT_MAX, kidney_recent + load)

/// Returns the stomach's limit, above full when stuffed.
/mob/living/human/proc/stomach_capacity()
	return max_nutrition * STOMACH_STUFFED_SHARE

/// Returns TRUE when the stomach is past full.
/mob/living/human/proc/is_stuffed()
	return nutrition > max_nutrition

/// Returns how many hours of ordinary work the calorie store covers.
/mob/living/human/proc/calorie_work_hours()
	// ordinary work: 0.27 x 0.32 food points a second (human_life.dm)
	return calories / (0.27 * 0.32 * KCAL_PER_FOOD_POINT * 3600)

/// Returns a word for the calorie store.
/mob/living/human/proc/calorie_word()
	if (calories <= 0)
		return "starving"
	if (calories < CALORIE_LOW)
		return "nearly spent"
	if (calories < CALORIE_LEAN)
		return "lean"
	if (calories < CALORIE_SET_POINT)
		return "healthy"
	return "well stocked"

/// Returns 1 (well fed) to 4 (starving) for the hunger HUD icon.
/mob/living/human/proc/calorie_severity()
	if (calories >= CALORIE_HEALTHY)
		return 1
	if (calories >= CALORIE_LEAN)
		return 2
	if (calories > CALORIE_LOW)
		return 3
	return 4

/// Returns the stamina recovery share malnourishment leaves.
/mob/living/human/proc/malnourish_recovery_factor()
	if (malnourishment >= MALNOURISH_MILD || calories <= 0)
		return 0.75
	return 1

/// Returns the stamina cap share malnourishment leaves.
/mob/living/human/proc/malnourish_stamina_factor()
	if (malnourishment >= MALNOURISH_SEVERE || calories <= 0)
		return 0.75
	return 1

/// Returns the walking slowdown from the calorie store, malnourishment and a stuffed stomach.
/mob/living/human/proc/food_slowdown()
	. = 0
	if (calories <= 0)
		. += 2.5
	else if (calories < CALORIE_LOW)
		. += 0.75
	if (malnourishment >= MALNOURISH_SEVERE)
		. += 0.75
	if (is_stuffed())
		. += 0.5

/// Returns a word for the malnourishment stage, or null when there is none.
/mob/living/human/proc/malnourish_word()
	if (malnourishment >= MALNOURISH_SEVERE)
		return "severely malnourished"
	if (malnourishment >= MALNOURISH_MILD)
		return "malnourished"
	return null

/// One life tick of malnourishment, called from handle_diet while awake.
/mob/living/human/proc/handle_malnourishment()
	god_conduct_tick() // god_might.dm
	if (kidney_recent > 0)
		kidney_recent = kidney_recent < 0.5 ? 0 : kidney_recent * 0.99 // fades over a few minutes
	if (calories <= 0)
		malnourishment = min(MALNOURISH_MAX, malnourishment + MALNOURISH_STARVE_RISE)
	else if (calories < CALORIE_LEAN || diet_depleted_groups() >= 3)
		malnourishment = min(MALNOURISH_MAX, malnourishment + MALNOURISH_RISE)
	else if (malnourishment > 0 && calories > CALORIE_HEALTHY && diet_adequate_groups() >= 3)
		malnourishment = max(0, malnourishment - MALNOURISH_FALL)
	var/stage = malnourishment >= MALNOURISH_SEVERE ? MALNOURISH_SEVERE : (malnourishment >= MALNOURISH_MILD ? MALNOURISH_MILD : 0)
	if (stage == malnourish_told)
		return
	if (stage > malnourish_told)
		if (stage == MALNOURISH_SEVERE)
			to_chat(src, SPAN_DANGER("You are severely malnourished. You tire quickly and your legs feel heavy. Eat well and varied food; see Body Status in the IC tab."))
		else
			to_chat(src, SPAN_WARNING("You are malnourished, and your strength is slow to come back. Eat well and varied food; see Body Status in the IC tab."))
	else if (!stage)
		to_chat(src, SPAN_NOTICE("You have recovered from malnourishment."))
	malnourish_told = stage

// Hunger warns when the calorie store is lean; only an empty store causes starvation.
/// Hunger messages and starvation for one life tick.
/mob/living/human/proc/handle_starvation()
	if (sleeping)
		return
	if (calories <= 0)
		adjustToxLoss(STARVE_TOX_PER_TICK)
		if (world.time >= next_calorie_notice)
			next_calorie_notice = world.time + 1 MINUTE
			to_chat(src, SPAN_DANGER(pick("You are starving. Your body is consuming itself; eat something now!", \
				"You are starving to death. Any food at all will help.")))
		if (prob(1))
			Weaken(5)
			to_chat(src, SPAN_DANGER("You're starving! The lack of strength makes you stumble."))
		return
	if (calories < CALORIE_LOW)
		if (world.time >= next_calorie_notice)
			next_calorie_notice = world.time + CALORIE_NOTICE_GAP
			to_chat(src, SPAN_DANGER("Your body is running out of energy. You feel weak; eat a proper meal soon."))
		return
	if (calories < CALORIE_LEAN && world.time >= next_hunger_notice)
		next_hunger_notice = world.time + HUNGER_NOTICE_GAP
		to_chat(src, SPAN_WARNING("You're hungry. Your calorie reserves are getting low."))

/// Returns this human's calorie, stomach and malnourishment lines for Check Diet and the hunger icon.
/mob/living/human/proc/calorie_status_lines()
	. = list()
	. += "Calories: [round(calories)] kcal ([calorie_word()]), about [round(calorie_work_hours(), 0.5)] hours of ordinary work."
	var/full = round(100 * nutrition / max(1, max_nutrition))
	. += "Stomach: [full]% full[is_stuffed() ? ", stuffed" : ""]."
	var/mal = malnourish_word()
	if (mal)
		. += "<span class='warning'>You are [mal].</span>"

// Body Status keeps the last few things eaten; bites of one food within two minutes are one meal.
/// Records a bite of food worth points for Body Status.
/mob/living/human/proc/note_meal(food_name, points, nutrients)
	if (points <= 0 || !istext(food_name))
		return
	if (!islist(recent_meals))
		recent_meals = list()
	var/kcal = points * KCAL_PER_FOOD_POINT
	if (recent_meals.len)
		var/list/last = recent_meals[recent_meals.len]
		if (last[1] == food_name && world.time - last[4] < 2 MINUTES)
			last[2] += kcal
			last[4] = world.time
			return
	recent_meals += list(list(food_name, kcal, nutrients, world.time))
	if (recent_meals.len > RECENT_MEALS_MAX)
		recent_meals.Cut(1, 2)

/// Returns 0 to 3 for the bladder or bowels: no urge, need to go, really need to go, urgent.
/mob/living/human/proc/excrement_stage_of(kind)
	if (kind == "bowels")
		return excrement_stage(bowels, 250, 400, 450)
	return excrement_stage(bladder, 100, 250, 400)

/// Returns everything the Body Status window shows, as plain data.
/mob/living/human/proc/body_status_data()
	diet_ensure()
	var/list/data = list()
	data["calories"] = round(calories)
	data["calories_max"] = CALORIE_MAX
	data["calories_marks"] = list("low" = CALORIE_LOW, "lean" = CALORIE_LEAN, "healthy" = CALORIE_HEALTHY, "set_point" = CALORIE_SET_POINT)
	data["calories_word"] = calorie_word()
	data["work_hours"] = round(calorie_work_hours(), 0.5)
	data["stomach_percent"] = round(100 * nutrition / max(1, max_nutrition))
	data["stomach_max_percent"] = round(100 * STOMACH_STUFFED_SHARE)
	data["stuffed"] = is_stuffed() ? TRUE : FALSE
	var/list/groups = list()
	for (var/group in diet_groups)
		var/value = diet_reserve(group)
		var/trend = "steady"
		if (islist(diet_last_check) && isnum(diet_last_check[group]))
			var/delta = value - diet_last_check[group]
			trend = delta > 1 ? "rising" : (delta < -1 ? "falling" : "steady")
		groups += list(list("name" = group, "value" = round(value), "max" = 150, "adequate" = 40, "plenty" = 100,
			"level" = diet_level_word(value), "trend" = trend, "sources" = diet_group_sources[group]))
	data["groups"] = groups // trends compare with the last Check Diet; the window keeps its own baseline
	data["adequate_groups"] = diet_adequate_groups()
	data["stamina_bonus"] = round(diet_capacity_bonus() * 100)
	data["practice_bonus"] = round(diet_practice_bonus() * 100) // diet/diet.dm, well fed
	data["work_refund"] = round(diet_work_refund_share() * 100)
	data["enjoying"] = diet_enjoyment >= 100 / 3 ? TRUE : FALSE
	data["malnourishment"] = round(malnourishment)
	data["malnourish_word"] = malnourish_word()
	data["scurvy"] = scurvy_text()
	data["bladder"] = list("value" = round(bladder), "stage" = excrement_stage_of("bladder"), "urgent" = 400, "certain" = 550)
	data["bowels"] = list("value" = round(bowels), "stage" = excrement_stage_of("bowels"), "urgent" = 450, "certain" = 550)
	data["kidney_busy"] = kidney_recent >= KIDNEY_RECENT_NOTE ? TRUE : FALSE
	var/list/meals = list()
	if (islist(recent_meals))
		for (var/i = recent_meals.len, i >= 1, i--)
			var/list/meal = recent_meals[i]
			meals += list(list("name" = meal[1], "kcal" = round(meal[2]), "nutrients" = meal[3], "minutes_ago" = round((world.time - meal[4]) / (1 MINUTE))))
	data["meals"] = meals
	return data

#undef CALORIE_NOTICE_GAP
#undef HUNGER_NOTICE_GAP
#undef STARVE_TOX_PER_TICK
#undef MALNOURISH_RISE
#undef MALNOURISH_STARVE_RISE
#undef MALNOURISH_FALL
#undef KIDNEY_RECENT_MAX
#undef KIDNEY_RECENT_NOTE
#undef RECENT_MEALS_MAX
