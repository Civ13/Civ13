// Pine bark tea against scurvy (Val, 2026-12-01).
//
// The old northern remedy (the "annedda" that cured Cartier's crew in 1536):
// pine needles and the green inner bark boiled in water.
//
// - Strip a living pine with a knife (any intent but harm, like willow bark),
//   or with the pine's right-click Strip Needles and Bark verb (grab intent
//   with an empty hand climbs trees, tree_climbing.dm): after a short
//   wait you get PINE_STRIP_HANDFULS handfuls of pine bark and needles. The
//   same tree can be stripped again after PINE_STRIP_WAIT (runtime only,
//   world_time_stamps.dm). Pines stay green all year, so this works in winter.
// - Put a handful in an open pot or mug (PINE_NEEDLE_UNITS units of pine
//   needles), add water and boil it: a small pot that finishes boiling on a
//   lit campfire, stove or oven (oven.dm), or a wooden mug boiled with a hot
//   stone (stone_boiling.dm). Each unit of needles turns PINE_TEA_WATER units
//   of water into PINE_TEA_WATER + 1 units of pine bark tea.
// - Drinking the tea restores PINE_TEA_VITAMINS of the vitamin reserve
//   (diet.dm) per unit, but never past PINE_TEA_VITAMIN_CAP: enough to hold
//   off and slowly cure scurvy (naval/life_aboard.dm), never a full diet. Fresh
//   fruit and vegetables stay the better cure. Sawn bark (no inner bark, no
//   needles) still only makes tannin.
//
// Nothing here sleeps outside the do_after wait.

#define PINE_STRIP_TIME 50
#define PINE_STRIP_WAIT 6000 // ten minutes of world.time
#define PINE_STRIP_HANDFULS 2
#define PINE_NEEDLE_UNITS 2
#define PINE_TEA_WATER 4
#define PINE_TEA_VITAMINS 1.5
#define PINE_TEA_VITAMIN_CAP 50

/obj/structure/wild/tree/live_tree/var/tmp/pine_stripped_at = null // world.time of the last stripping

/obj/structure/wild/tree/live_tree/proc/pine_strippable()
	return istype(src, /obj/structure/wild/tree/live_tree/pine) && health > 0 && radiation < 15

/obj/structure/wild/tree/live_tree/proc/pine_stripped_recently()
	return !isnull(pine_stripped_at) && world.time < pine_stripped_at + PINE_STRIP_WAIT

// The wait, as a proc so a test fixture can stand in for do_after.
/obj/structure/wild/tree/live_tree/proc/pine_strip_wait(mob/living/human/H)
	return do_after(H, PINE_STRIP_TIME, src)

// A knife on a pine, any intent but harm (wild.dm tree/attackby). TRUE when it
// was handled. willow_bark_tool is the same knife list willows take.
/// Handles a player stripping needles and bark from a pine tree with a knife. Returns TRUE if handled.
/proc/pine_strip_attackby(obj/structure/wild/W, obj/item/I, mob/user)
	if (!istype(W, /obj/structure/wild/tree/live_tree/pine) || !ishuman(user) || user.a_intent == I_HARM || !willow_bark_tool(I))
		return FALSE
	pine_strip_by(W, user, I)
	return TRUE

/obj/structure/wild/tree/live_tree/pine/verb/strip_pine_verb()
	set name = "Strip Needles and Bark"
	set category = null
	set src in view(1)
	if (!ishuman(usr) || !usr.Adjacent(src) || usr.incapacitated())
		return
	pine_strip_by(src, usr)

/// Strips needles and inner bark from pine P for H, by hand or with knife I (kept in hand through the wait).
/proc/pine_strip_by(obj/structure/wild/tree/live_tree/pine/P, mob/living/human/H, obj/item/I = null)
	H.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if (!P.pine_strippable())
		to_chat(H, SPAN_NOTICE("\The [P] is dead. Its needles and bark are no good for tea."))
		return
	if (P.pine_stripped_recently())
		to_chat(H, SPAN_NOTICE("\The [P] has already been stripped. Try another pine, or come back later."))
		return
	H.visible_message(SPAN_NOTICE("[H] starts stripping needles and inner bark from \the [P]."), SPAN_NOTICE("You start stripping needles and green inner bark from \the [P]."))
	if (!P.pine_strip_wait(H) || QDELETED(P) || QDELETED(H) || !P.pine_strippable() || P.pine_stripped_recently() || !H.Adjacent(P))
		return
	if (I && (QDELETED(I) || H.get_active_hand() != I))
		return
	P.pine_stripped_at = world.time
	var/obj/item/stack/pine_needles/N = new(get_turf(H), PINE_STRIP_HANDFULS, FALSE)
	H.put_in_hands(N)
	to_chat(H, SPAN_NOTICE("You strip some pine needles and inner bark. Boil them in water for a tea that keeps scurvy away."))

/obj/item/stack/pine_needles
	name = "pine bark and needles"
	desc = "Fresh pine needles with strips of the green inner bark, stripped from a living pine. Put a handful in an open pot or mug, add water, and boil it over a fire or with a hot stone to brew pine bark tea, an old remedy for scurvy."
	icon = 'icons/obj/bark.dmi'
	icon_state = "pine_needles"
	singular_name = "handful of pine bark and needles"
	max_amount = 20
	can_stack = TRUE
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE

/obj/item/stack/pine_needles/attackby(obj/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		put_in_vessel(user, W)
		return TRUE
	return ..()

/obj/item/stack/pine_needles/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (istype(A, /obj/item/weapon/reagent_containers) && A.reagents)
		return attackby(A, user)
	return ..()

/obj/item/stack/pine_needles/proc/put_in_vessel(mob/user, obj/item/weapon/reagent_containers/V)
	if (!istype(user) || QDELETED(V) || !V.reagents || amount < 1)
		return FALSE
	if (!V.is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [V] first."))
		return FALSE
	if (V.loc != user && !user.Adjacent(V))
		return FALSE
	if (V.reagents.get_free_space() < PINE_NEEDLE_UNITS)
		to_chat(user, SPAN_WARNING("\The [V] is too full to take a handful of needles."))
		return FALSE
	if (!use(1))
		return FALSE
	V.reagents.add_reagent("pine_needles", PINE_NEEDLE_UNITS)
	to_chat(user, SPAN_NOTICE("You put a handful of pine needles and bark in \the [V]. Add water ([PINE_TEA_WATER] units for each unit of needles) and boil it to brew pine bark tea."))
	return TRUE

/datum/reagent/pine_needles
	name = "Pine Needles"
	id = "pine_needles"
	description = "Pine needles and green inner bark. Boil them in water to brew pine bark tea."
	taste_description = "resinous pine"
	reagent_state = SOLID
	color = "#4F6B2A"

/datum/reagent/drink/pine_tea
	name = "Pine Bark Tea"
	id = "pine_tea"
	description = "A sharp, resinous tea of pine needles and inner bark boiled in water. It keeps scurvy away when there is no fresh fruit."
	taste_description = "sour resinous pine"
	color = "#A08F3C"
	adj_temp = 15

/datum/reagent/drink/pine_tea/affect_ingest(var/mob/living/human/M, var/alien, var/removed)
	..()
	if (istype(M))
		M.pine_tea_vitamins(removed)

// The tea's vitamins: a steady trickle that never makes a full diet.
/// Gives this mob vitamin reserves from drinking pine tea, up to a cap.
/mob/living/human/proc/pine_tea_vitamins(removed)
	if (stat == DEAD || removed <= 0)
		return
	diet_ensure()
	var/now = diet_reserves["vitamins"]
	if (now >= PINE_TEA_VITAMIN_CAP)
		return
	diet_reserves["vitamins"] = min(PINE_TEA_VITAMIN_CAP, now + removed * PINE_TEA_VITAMINS)

// Brew any pine needles in this holder with its water. Returns the tea made.
/// Brews pine needles and water in these reagents into pine tea. Returns the amount made.
/datum/reagents/proc/brew_pine_tea()
	var/needles = get_reagent_amount("pine_needles")
	var/water = get_reagent_amount("water")
	if (needles <= 0 || water <= 0)
		return 0
	var/batches = min(needles, water / PINE_TEA_WATER)
	if (batches <= 0)
		return 0
	remove_reagent("pine_needles", batches)
	remove_reagent("water", batches * PINE_TEA_WATER)
	var/made = batches * (PINE_TEA_WATER + 1)
	add_reagent("pine_tea", made)
	return made

/// Shows messages at where about the result of brewing pine tea in holder.
/proc/pine_tea_brew_notice(datum/reagents/holder, atom/where, made)
	if (!holder || !where)
		return
	if (made > 0)
		where.visible_message(SPAN_NOTICE("The water in \the [holder.my_atom] turns a cloudy gold: the pine bark tea is brewed."))
	if (holder.get_reagent_amount("pine_needles") > 0)
		where.visible_message(SPAN_NOTICE("Some pine needles are left in \the [holder.my_atom]: brew them with more water ([PINE_TEA_WATER] units for each unit of needles)."))

// The doctor's handbook (doctor_handbook.dm): scurvy and how to treat it.
/// Returns handbook lines about scurvy and its treatment for H, shown to user.
/proc/handbook_scurvy_lines(mob/user, mob/living/human/H)
	. = list()
	if (!istype(H) || !H.has_scurvy())
		return
	. += "<span class='warning'><b>* Scurvy: bleeding gums and aching bruises.</b></span>"
	for (var/line in treatment_care_lines(user, "scurvy"))
		. += "<span class='notice'>* [line]</span>"

#undef PINE_STRIP_TIME
#undef PINE_STRIP_WAIT
#undef PINE_STRIP_HANDFULS
#undef PINE_NEEDLE_UNITS
#undef PINE_TEA_WATER
#undef PINE_TEA_VITAMINS
#undef PINE_TEA_VITAMIN_CAP
