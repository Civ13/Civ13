// Poisoned food and drink (poisons plan, PR 3).
//
// - Pouring a poison into food or drink, or lacing a solid meal with one from an
//   open glass container, is for Discord-verified accounts (the verified soft
//   whitelist). The food records who poisoned it, and every lacing is logged.
// - Most poisons can be tasted: a swallow that carries one may warn the eater
//   that something tastes wrong. Arsenic, sugar of lead and rat poison are
//   tasteless, which is why poisoners liked them.
// - Cyanide smells of bitter almonds to anyone who examines an open container
//   up close.
// - Silver darkens when it touches arsenic, sugar of lead or mercury, so a
//   silver knife pushed into a dish or a drink shows it.

#define POISON_LACE_UNITS 5
#define POISON_SMELL_UNITS 1
#define POISON_TARNISH_UNITS 0.5

/// TRUE when R is a poison someone would put in food or drink to hurt the eater.
/proc/poison_is_murder_poison(datum/reagent/R)
	if (!R)
		return FALSE
	return R.id in list("hemlock", "aconite", "nightshade", "foxglove", "curare", "snake_venom", "lead_acetate", "strychnine", "rat_poison", "cyanide", "batrachotoxin", "arsenic", "amatoxin", "chloralhydrate", "mercury", "ricin", "bleach")

/// TRUE when R cannot be tasted in food.
/proc/poison_is_tasteless(datum/reagent/R)
	if (!R || !R.taste_mult)
		return TRUE
	return R.id in list("arsenic", "lead_acetate", "rat_poison", "chloralhydrate")

/// TRUE when R darkens silver.
/proc/poison_tarnishes_silver(datum/reagent/R)
	if (!R)
		return FALSE
	return R.id in list("arsenic", "lead_acetate", "mercury")

/// The poisons in R, as a list of ids.
/proc/murder_poisons_in(datum/reagents/R)
	. = list()
	if (!R)
		return
	for (var/datum/reagent/each in R.reagent_list)
		if (each.volume > 0 && poison_is_murder_poison(each))
			. += each.id

/// TRUE when A is something people eat or drink: food, or a container of drink, water or broth.
/proc/poison_target_is_food(atom/A)
	if (istype(A, /obj/item/weapon/reagent_containers/food))
		return TRUE
	if (!A || !A.reagents)
		return FALSE
	for (var/datum/reagent/each in A.reagents.reagent_list)
		if (istype(each, /datum/reagent/drink) || istype(each, /datum/reagent/nutriment) || istype(each, /datum/reagent/ethanol) || istype(each, /datum/reagent/water))
			return TRUE
	return FALSE

/// Checks a pour from C into target. Returns FALSE when user may not pour a poison into food or drink.
/// Called from /obj/item/weapon/reagent_containers/proc/standard_pour_into().
/proc/poison_pour_check(obj/item/weapon/reagent_containers/C, atom/target, mob/user)
	if (!C || !target)
		return TRUE
	// Either order makes poisoned food or drink: poison into a drink, or a drink into poison.
	var/list/ids = list()
	if (poison_target_is_food(target))
		ids = murder_poisons_in(C.reagents)
	if (!ids.len && poison_target_is_food(C))
		ids = murder_poisons_in(target.reagents)
	if (!ids.len)
		return TRUE
	if (!poison_prep_allowed(user))
		return FALSE
	poison_food_record(target, user, "[jointext(ids, ", ")] poured in from [C.name]")
	return TRUE

/// Notes who poisoned food or drink target, for the swallow log, and logs it.
/proc/poison_food_record(atom/target, mob/user, what)
	if (isobj(target))
		var/obj/O = target
		O.note_food_toxin("[what] by [user ? key_name(user) : "unknown"]")
	poison_prep_log(user, "poisoned food or drink: [what] into [target]", target)

/// Laces solid food target with a poison from open container C. Returns TRUE when it handled the click.
/// Called from poison_coat_from_container().
/proc/poison_lace_food(obj/item/weapon/reagent_containers/C, obj/item/weapon/reagent_containers/food/snacks/target, mob/user)
	if (!istype(target) || !istype(C) || !C.reagents || !C.is_open_container() || !target.reagents)
		return FALSE
	var/datum/reagent/poison = null
	for (var/datum/reagent/each in C.reagents.reagent_list)
		if (each.volume > 0 && poison_is_murder_poison(each))
			poison = each
			break
	if (!poison)
		return FALSE // let the click do what it normally does
	if (!poison_prep_allowed(user))
		return TRUE
	var/id = poison.id
	var/units = min(POISON_LACE_UNITS, poison.volume)
	user.visible_message(SPAN_NOTICE("[user] drips something from \the [C] onto \the [target]."), SPAN_NOTICE("You drip [lowertext(poison.name)] from \the [C] onto \the [target]."))
	if (!do_after(user, 20, target) || QDELETED(target) || QDELETED(C))
		return TRUE
	units = min(units, C.reagents.get_reagent_amount(id))
	if (units <= 0)
		return TRUE
	var/free = target.reagents.get_free_space()
	if (free < units)
		target.reagents.maximum_volume += units - free
	C.reagents.remove_reagent(id, units)
	target.reagents.add_reagent(id, units)
	target.add_fingerprint(user)
	poison_food_record(target, user, "[units] units of [id] dripped on from [C.name]")
	return TRUE

/// Warns this human that a swallow tastes wrong when it carries a poison they can taste.
/// Called from /mob/living/human/proc/ingest() with the swallowed share.
/mob/living/human/proc/poison_taste_notice(datum/reagents/R)
	if (!R)
		return FALSE
	for (var/datum/reagent/each in R.reagent_list)
		if (each.volume < 0.2 || !poison_is_murder_poison(each) || poison_is_tasteless(each))
			continue
		if (!prob(min(95, 40 + each.volume * 10 * each.taste_mult)))
			continue
		to_chat(src, SPAN_WARNING("Something in this tastes wrong: [each.taste_description]."))
		return TRUE
	return FALSE

/// Examine line for a container that smells of a poison. Called from the reagent container examine.
/obj/item/weapon/reagent_containers/proc/poison_smell_examine(mob/user)
	if (!user || !reagents || !is_open_container() || !within_reach(user, src))
		return FALSE
	if (reagents.get_reagent_amount("bleach") >= POISON_SMELL_UNITS)
		to_chat(user, SPAN_WARNING("It smells strongly of bleach."))
		return TRUE
	if (reagents.get_reagent_amount("cyanide") < POISON_SMELL_UNITS)
		return FALSE
	to_chat(user, SPAN_WARNING("It smells faintly of bitter almonds."))
	return TRUE

/// Shows user when silver item W darkens on touching target. Never takes the click.
/// Called from /obj/item/proc/resolve_attackby() before the target's attackby.
/proc/silver_poison_test(obj/item/W, atom/target, mob/user)
	if (!istype(W, /obj/item/weapon/material) || !target || !target.reagents || !user)
		return FALSE
	if (!istype(target, /obj/item/weapon/reagent_containers/food/snacks) && !target.is_open_container())
		return FALSE // sealed: the silver cannot reach the contents
	var/obj/item/weapon/material/M = W
	if (M.get_material_name() != "silver")
		return FALSE
	for (var/datum/reagent/each in target.reagents.reagent_list)
		if (each.volume >= POISON_TARNISH_UNITS && poison_tarnishes_silver(each))
			to_chat(user, SPAN_WARNING("The silver of \the [W] darkens where it touches \the [target]."))
			return TRUE
	return FALSE

#undef POISON_LACE_UNITS
#undef POISON_SMELL_UNITS
#undef POISON_TARNISH_UNITS
