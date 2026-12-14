// Sealed food (Val 2026-12-14): keeping air off food makes it last longer.
//
// - Wax sealing, any era with beeswax: use a piece of food on a cake of
//   beeswax (or the cake on the food) to dip it in wax, as cheese is waxed.
//   One cake coats WAX_SEALS_PER_CAKE pieces. Food keeps about twice as long.
// - Vacuum sealing (Industrial Plastics): a vacuum sealer on a powered cable
//   draws the air out of a plastic bag around the food and heat-seals it.
//   Load it with a roll of vacuum bags; each seal uses one bag and a moment of
//   power. Food keeps about four times as long.
//
// The pack only slows decay: it multiplies the step of wherever the pack sits,
// so a vacuum pack in a freezer keeps longer than one in a pocket (hook in
// food_decay_step(), reagent_containers/food.dm). Sealed cans still stop decay
// outright. Use a pack in hand to open it; the seal is used up.
// Sprites by Fable: tests/sprites/create_sealed_food.py (icons/obj/sealed_food.dmi).

#define WAX_SEAL_FACTOR 2
#define VACUUM_SEAL_FACTOR 4
#define WAX_SEALS_PER_CAKE 3
#define VACUUM_BAGS_PER_ROLL 10
#define VACUUM_SEALER_POWER 5
#define SEAL_TIME 20

/obj/item/weapon/beeswax
	var/wax_seals_left = WAX_SEALS_PER_CAKE // food dips left in the cake (sealed_food.dm)

/obj/item/sealed_food
	name = "sealed food"
	desc = "Food sealed away from the air."
	icon = 'icons/obj/sealed_food.dmi'
	icon_state = "blank"
	w_class = ITEM_SIZE_SMALL
	var/seal_factor = WAX_SEAL_FACTOR
	var/seal_overlay = "wax_coat"
	var/seal_word = "wax-sealed"

/obj/item/sealed_food/wax
	name = "wax-sealed food"
	desc = "Food dipped in beeswax until the coat closed all round it."

/obj/item/sealed_food/vacuum
	name = "vacuum-sealed food"
	desc = "Food in a clear plastic bag with the air drawn out and the end heat-sealed."
	seal_factor = VACUUM_SEAL_FACTOR
	seal_overlay = "vacuum_film"
	seal_word = "vacuum-sealed"

/// The food inside, or null.
/obj/item/sealed_food/proc/sealed_food()
	return locate(/obj/item/weapon/reagent_containers/food) in contents

/// The decay step for the food inside, given the step of the place the pack is in.
/obj/item/sealed_food/proc/sealed_step(outer_step)
	if (outer_step <= 0)
		return 0
	return max(1, round(outer_step / seal_factor))

/// The food inside measures its decay again (the pack moved or its place changed).
/obj/item/sealed_food/proc/sealed_recheck()
	var/obj/item/weapon/reagent_containers/food/F = sealed_food()
	if (F && F.decay > 0)
		F.food_decay_recheck()

/obj/item/sealed_food/Move()
	. = ..()
	if (.)
		sealed_recheck()

/obj/item/sealed_food/forceMove(atom/destination)
	. = ..()
	if (.)
		sealed_recheck()

/obj/item/sealed_food/persistence_set_loc(atom/destination)
	. = ..()
	if (.)
		sealed_recheck()

/obj/item/sealed_food/after_load()
	..()
	sealed_update()

/// Takes food in, names the pack after it and draws it under the seal.
/obj/item/sealed_food/proc/seal_around(obj/item/weapon/reagent_containers/food/F)
	F.forceMove(src)
	w_class = F.w_class
	sealed_update()
	F.food_decay_recheck()

/// Redraws and renames the pack for the food inside.
/obj/item/sealed_food/proc/sealed_update()
	var/obj/item/weapon/reagent_containers/food/F = sealed_food()
	underlays.Cut()
	overlays.Cut()
	if (!F)
		return
	name = "[seal_word] [F.name]"
	var/mutable_appearance/inside = new(F)
	inside.layer = FLOAT_LAYER
	inside.plane = FLOAT_PLANE
	inside.pixel_x = 0
	inside.pixel_y = 0
	inside.transform = null
	if (seal_factor == WAX_SEAL_FACTOR)
		inside.color = "#f2c96a" // the wax coat tints the food gold
	underlays += inside
	overlays += image(icon, seal_overlay)

/obj/item/sealed_food/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE("Food sealed like this keeps about [seal_factor] times as long. Use it in hand to open it."))

/obj/item/sealed_food/attack_self(mob/user)
	var/obj/item/weapon/reagent_containers/food/F = sealed_food()
	user.drop_from_inventory(src)
	if (F)
		to_chat(user, SPAN_NOTICE(seal_factor == WAX_SEAL_FACTOR ? "You crack the wax off \the [F]." : "You tear open the bag around \the [F]."))
		F.forceMove(get_turf(user))
		user.put_in_hands(F)
	qdel(src)

/obj/item/sealed_food/Destroy()
	var/turf/T = get_turf(src)
	for (var/obj/item/I in contents)
		if (T)
			I.forceMove(T)
		else
			qdel(I)
	return ..()

/// Why F cannot be sealed, or null when it can.
/proc/food_seal_refusal(obj/item/weapon/reagent_containers/food/snacks/F)
	if (!istype(F))
		return "Only food can be sealed."
	if (F.decay <= 0)
		return "\The [F] does not spoil, so there is no need to seal it."
	if (F.rotten)
		return "\The [F] has already gone bad."
	if (F.w_class > ITEM_SIZE_NORMAL)
		return "\The [F] is too big to seal."
	return null

/// Hook from snacks attackby: a cake of beeswax used on food dips it. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/food/snacks/proc/seal_food_attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/beeswax))
		return FALSE
	wax_seal_food(src, W, user)
	return TRUE

/// user dips F in the beeswax cake B. Returns the pack, or null.
/proc/wax_seal_food(obj/item/weapon/reagent_containers/food/snacks/F, obj/item/weapon/beeswax/B, mob/user)
	var/refusal = food_seal_refusal(F)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return null
	to_chat(user, SPAN_NOTICE("You warm \the [B] and work the wax all over \the [F]..."))
	if (!do_after(user, SEAL_TIME, F) || QDELETED(F) || QDELETED(B) || food_seal_refusal(F))
		return null
	return finish_food_seal(F, /obj/item/sealed_food/wax, user, B)

/// Seals F into a new pack of pack_type where F was, using up a dip from wax if given.
/proc/finish_food_seal(obj/item/weapon/reagent_containers/food/F, pack_type, mob/user, obj/item/weapon/beeswax/wax)
	var/was_held = user && F.loc == user
	var/atom/place = was_held ? get_turf(user) : get_turf(F)
	if (was_held)
		user.drop_from_inventory(F)
	var/obj/item/sealed_food/P = new pack_type(place)
	P.seal_around(F)
	if (was_held)
		user.put_in_hands(P)
	if (wax)
		wax.wax_seals_left--
		if (wax.wax_seals_left <= 0)
			if (ismob(wax.loc))
				var/mob/M = wax.loc
				M.drop_from_inventory(wax)
			qdel(wax)
			if (user)
				to_chat(user, SPAN_NOTICE("That used up the last of the beeswax."))
	if (user)
		to_chat(user, SPAN_NOTICE("You seal \the [F]."))
	return P

/obj/item/weapon/beeswax/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE("There is enough wax left to seal [wax_seals_left] piece\s of food."))

// A roll of plastic bags for the vacuum sealer.
/obj/item/vacuum_bag_roll
	name = "roll of vacuum bags"
	desc = "A roll of clear, ribbed plastic bags for a vacuum sealer."
	icon = 'icons/obj/sealed_food.dmi'
	icon_state = "vacuum_roll"
	w_class = ITEM_SIZE_SMALL
	var/bags = VACUUM_BAGS_PER_ROLL

/obj/item/vacuum_bag_roll/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE("[bags] bag\s left."))

// The sealer: a countertop machine that runs from a powered cable.
/obj/structure/vacuum_sealer
	name = "vacuum sealer"
	desc = "A countertop machine that draws the air out of a plastic bag and heat-seals it shut. It runs from a powered cable and takes rolls of vacuum bags."
	icon = 'icons/obj/sealed_food.dmi'
	icon_state = "vacuum_sealer"
	anchored = FALSE
	density = FALSE
	flags = CONDUCT
	powerneeded = 0
	var/bags = 0
	var/tmp/sealing = FALSE

/obj/structure/vacuum_sealer/persistence_runtime_var(key)
	return key == "powerneeded" || key == "icon_state" || ..()

/obj/structure/vacuum_sealer/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE(bags ? "It holds [bags] bag\s." : "It has no bags loaded."))

// The grid behind it: a test can stand in for it.
/// Returns TRUE when the sealer can draw its power for one seal.
/obj/structure/vacuum_sealer/proc/sealer_powered()
	powerneeded = VACUUM_SEALER_POWER
	return powersource && draw_cable_power()

/// Lets go of the power the sealer drew.
/obj/structure/vacuum_sealer/proc/sealer_release_power()
	if (powersource && powerneeded)
		powerneeded = 0
		draw_cable_power()
	powerneeded = 0

/obj/structure/vacuum_sealer/Destroy()
	sealer_release_power()
	return ..()

/obj/structure/vacuum_sealer/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	if (istype(W, /obj/item/vacuum_bag_roll))
		var/obj/item/vacuum_bag_roll/R = W
		bags += R.bags
		to_chat(user, SPAN_NOTICE("You load \the [R] into \the [src]. It now holds [bags] bag\s."))
		user.drop_from_inventory(R)
		qdel(R)
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food))
		vacuum_seal(W, user)
		return
	return ..()

/// user vacuum-seals F. Returns the pack, or null.
/obj/structure/vacuum_sealer/proc/vacuum_seal(obj/item/weapon/reagent_containers/food/F, mob/user)
	if (sealing)
		return null
	var/refusal = food_seal_refusal(F)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return null
	if (bags <= 0)
		to_chat(user, SPAN_WARNING("\The [src] has no bags. Load a roll of vacuum bags first."))
		return null
	if (!sealer_powered())
		sealer_release_power()
		to_chat(user, SPAN_WARNING("\The [src] needs a powered cable."))
		return null
	sealing = TRUE
	icon_state = "vacuum_sealer_on"
	playsound(src, 'sound/machines/click.ogg', 50, TRUE)
	to_chat(user, SPAN_NOTICE("\The [src] hums as it draws the air out of the bag around \the [F]..."))
	var/done = do_after(user, SEAL_TIME, src) && !QDELETED(F) && !food_seal_refusal(F) && bags > 0
	sealing = FALSE
	icon_state = "vacuum_sealer"
	sealer_release_power()
	if (!done)
		return null
	bags--
	return finish_food_seal(F, /obj/item/sealed_food/vacuum, user)

#undef WAX_SEAL_FACTOR
#undef VACUUM_SEAL_FACTOR
#undef WAX_SEALS_PER_CAKE
#undef VACUUM_BAGS_PER_ROLL
#undef VACUUM_SEALER_POWER
#undef SEAL_TIME
