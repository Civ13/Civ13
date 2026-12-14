// Food keeps by the temperature around it. Each 10 degrees C cooler than a
// mild room halves how fast it ages, heat speeds it up to twice as fast, and
// below freezing it keeps as well as a freezer until it thaws. The temperature
// is get_temp() at the food (weather.dm), so cellars (cool_cellars.dm), winter
// air, heated rooms and air conditioning all count. Fridges, freezers and cold
// ice houses make their own cold and keep their own steps.

#define FOOD_TEMP_MILD 20          // degrees C at which food ages at its place's own step
#define FOOD_TEMP_HALVING 10       // every this many degrees cooler halves the step
#define FOOD_TEMP_BAND 5           // temperature rounded to this before use, so small swings change nothing
#define FOOD_TEMP_FASTEST 2        // heat never more than doubles the step
#define FOOD_TEMP_FROZEN_STEP 50   // frozen food keeps like a freezer
#define FOOD_TEMP_CACHE 600        // world time a measured temperature is reused at one place

/obj/item/weapon/reagent_containers/food
	var/tmp/decay_temp = null       // last temperature measured for keeping
	var/tmp/decay_temp_at = -1      // world.time it was measured
	var/tmp/decay_temp_ref = null   // ref() of the loc it was measured in

/// Returns the temperature food keeps at, measured at most once a minute per place.
/obj/item/weapon/reagent_containers/food/proc/food_keeping_temperature()
	var/where = "\ref[loc]"
	if (isnum(decay_temp) && where == decay_temp_ref && decay_temp_at >= 0 && world.time - decay_temp_at < FOOD_TEMP_CACHE)
		return decay_temp
	decay_temp = get_temp(src)
	decay_temp_at = world.time
	decay_temp_ref = where
	return decay_temp

/// Returns TRUE when food is cold enough to be frozen.
/obj/item/weapon/reagent_containers/food/proc/food_frozen()
	return food_keeping_temperature() <= 0

/// Returns the decay step for a place's step at temperature temp.
/proc/food_temperature_scaled_step(step, temp)
	if (step <= 0)
		return step
	if (temp <= 0)
		return min(step, FOOD_TEMP_FROZEN_STEP)
	var/band = max(FOOD_TEMP_BAND, round(temp, FOOD_TEMP_BAND))
	var/factor = min(FOOD_TEMP_FASTEST, 2 ** ((band - FOOD_TEMP_MILD) / FOOD_TEMP_HALVING))
	return max(min(step, FOOD_TEMP_FROZEN_STEP), round(step * factor))

/// Returns food's decay step at its place, scaled by the temperature there.
/// own_cold: the place makes its own cold (a powered fridge, freezer or cold ice house).
/proc/food_temperature_step(obj/item/weapon/reagent_containers/food/food, step, own_cold = FALSE)
	if (own_cold || step <= 0 || !istype(food))
		return step
	return food_temperature_scaled_step(step, food.food_keeping_temperature())

#undef FOOD_TEMP_MILD
#undef FOOD_TEMP_HALVING
#undef FOOD_TEMP_BAND
#undef FOOD_TEMP_FASTEST
#undef FOOD_TEMP_FROZEN_STEP
#undef FOOD_TEMP_CACHE
