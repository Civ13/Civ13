// Mortar and pestle: the stone-age grinder.
//
// Crafted from 2 stone. Hold an ingredient and click the mortar to grind it
// into the bowl, then pour the result like any other container:
// - wheat, oat or barley: 5 flour (half a mill's yield, no mill needed)
// - shelled sunflower seeds: 5 sunflower oil
// - one flax seed: 2 linseed oil
// - olives: 6 olive oil
// - red pepper: 5 paprika
// - charcoal, iron ore, clay or bone: a painting pigment (paintings.dm)
// Sunflower and linseed oil burn in lamps and torches like other plant oils.

#define MORTAR_GRIND_TIME 30

/obj/item/weapon/reagent_containers/glass/mortar
	name = "mortar and pestle"
	desc = "A heavy stone bowl and a grinding stone. Grind grain into flour, or press seeds and olives into oil."
	icon = 'icons/obj/herbalism.dmi'
	icon_state = "mortar_pestle"
	item_state = null
	volume = 30
	amount_per_transfer_from_this = 5
	possible_transfer_amounts = list(5,10,15,30)
	w_class = ITEM_SIZE_NORMAL
	dropsound = 'sound/effects/drop_default.ogg'
	flammable = FALSE
	value = 3
	var/tmp/grinding = FALSE

/obj/item/weapon/reagent_containers/glass/mortar/persistence_runtime_var(key)
	return key == "grinding" || ..()

/obj/item/weapon/reagent_containers/glass/mortar/on_reagent_change()
	..()
	update_icon()

/obj/item/weapon/reagent_containers/glass/mortar/update_icon()
	icon_state = (reagents && reagents.total_volume > 0) ? "mortar_pestle_full" : "mortar_pestle"

// What one ingredient grinds into: list(reagent id = amount), or null.
// The rows live in processing_recipes.dm (station "mortar").
/// Returns a list of the mortar result and amount for ground item I, or null if it cannot be ground.
/proc/mortar_grind_result(obj/item/I)
	var/datum/processing_recipe/R = processing_recipe_for_input("mortar", I)
	if (!R)
		return null
	return list("[R.output]" = R.amount)

/obj/item/weapon/reagent_containers/glass/mortar/attackby(obj/item/W, mob/user)
	if (mortar_pigment_result(W))
		grind_pigment(W, user)
		return TRUE
	var/list/result = grind_result(W)
	if (!result)
		return ..()
	start_grinding(W, user)
	return TRUE

// The coffee mill (clockwork_kitchen.dm) grinds its own rows.
/// Returns list(reagent id = amount) that W grinds into in this grinder, or null.
/obj/item/weapon/reagent_containers/glass/mortar/proc/grind_result(obj/item/W)
	return mortar_grind_result(W)

/// Begins grinding W in the mortar for user. Returns TRUE if the grinding finished.
/obj/item/weapon/reagent_containers/glass/mortar/proc/start_grinding(obj/item/W, mob/user)
	if (grinding || !user || QDELETED(W))
		return FALSE
	if (!can_grind(W, user))
		return FALSE
	if (!wait_for_grinding(W, user, "You start grinding \the [W] in \the [src]."))
		return FALSE
	return finish_grinding(W, user)

/// Runs the timed grinding action and returns TRUE if it completed with the mortar and item intact.
/obj/item/weapon/reagent_containers/glass/mortar/proc/wait_for_grinding(obj/item/W, mob/user, start_message)
	grinding = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts grinding \the [W] in \the [src]."), SPAN_NOTICE(start_message))
	var/grind_time = MORTAR_GRIND_TIME
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.religious_clergy == "Shamans")
			grind_time = round(MORTAR_GRIND_TIME * 0.8)
	var/completed = do_after(user, grind_time, src)
	grinding = FALSE
	return completed && !QDELETED(src) && !QDELETED(W)

// Same access as the inventory and adjacent floor-storage item click branches.
// do_after() watches src.loc, which does not change when a carrier takes a bag.
/// Returns TRUE when user may use the mortar, for example the lid is open.
/obj/item/weapon/reagent_containers/glass/mortar/proc/grind_access(mob/user)
	if (QDELETED(src) || QDELETED(user))
		return FALSE
	if (!is_open_container())
		to_chat(user, SPAN_WARNING("Open the lid before grinding."))
		return FALSE
	var/depth = storage_depth(user)
	if (depth != -1 && depth <= 1)
		return TRUE
	if (isturf(user.loc))
		depth = storage_depth_turf()
		if ((isturf(loc) || (depth != -1 && depth <= 1)) && Adjacent(user))
			return TRUE
	to_chat(user, SPAN_WARNING("You cannot reach the mortar to grind in it."))
	return FALSE

/// Returns TRUE when W can be ground in the mortar by user right now.
/obj/item/weapon/reagent_containers/glass/mortar/proc/can_grind(obj/item/W, mob/user)
	if (!grind_access(user))
		return FALSE
	var/list/result = grind_result(W)
	if (!result)
		return FALSE
	var/total = 0
	for (var/id in result)
		total += result[id]
	if (reagents.get_free_space() < total)
		to_chat(user, SPAN_WARNING("\The [src] is too full. Pour it out first."))
		return FALSE
	return TRUE

// The grinding itself, after the wait: one ingredient becomes its reagents.
/// Completes grinding W into its ground result for user. Refused during persistence operations.
/obj/item/weapon/reagent_containers/glass/mortar/proc/finish_grinding(obj/item/W, mob/user)
	if (!can_grind(W, user))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		to_chat(user, SPAN_WARNING("You cannot grind during persistence operations."))
		return FALSE
	var/list/result = grind_result(W)
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		if (!S.use(1))
			return FALSE
	else
		qdel(W)
	for (var/id in result)
		reagents.add_reagent(id, result[id])
	to_chat(user, SPAN_NOTICE("You grind it down in \the [src]."))
	return TRUE

/////////////////////////////// Plant oils ///////////////////////////////

/datum/reagent/drink/olive_oil/sunflower_oil
	name = "Sunflower Oil"
	id = "sunflower_oil"
	description = "A light golden oil pressed from sunflower seeds. Good for cooking and lamps."
	taste_description = "sunflower seeds"
	color = "#E8C547"

/datum/reagent/drink/olive_oil/linseed_oil
	name = "Linseed Oil"
	id = "linseed_oil"
	description = "A thick amber oil pressed from flax seeds. It burns in lamps."
	taste_description = "bitter oil"
	color = "#B07A2A"

#undef MORTAR_GRIND_TIME
