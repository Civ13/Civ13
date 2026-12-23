// What a survivor who knows food sees of a poison in it. Anyone smells bleach
// or bitter almonds in an open bottle (reagents/poison_food.dm); in a meal it
// takes a trained eye.

/// Skill level at which a survivor sees that food was tampered with.
#define FOOD_EYE_LEVEL 4

/// Tells user when they can see that something poisonous is in it.
/obj/item/weapon/reagent_containers/food/snacks/proc/poison_look_examine(mob/living/human/user)
	if (!outbreak() || !istype(user) || !reagents)
		return FALSE
	if (user.outbreak_level("farming") < FOOD_EYE_LEVEL && user.outbreak_level("hunting") < FOOD_EYE_LEVEL && user.outbreak_level("medical") < FOOD_EYE_LEVEL && user.survivor?.occupation != "Cook")
		return FALSE
	for (var/id in murder_poisons_in(reagents))
		to_chat(user, SPAN_WARNING("You would not eat this. Something has been put in it."))
		return TRUE
	return FALSE

#undef FOOD_EYE_LEVEL
