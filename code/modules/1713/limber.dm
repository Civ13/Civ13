// Horse artillery limbers (docs/limbers.md).
//
// A limber is a two-wheeled ammunition cart a field gun hooks onto by its
// trail. It hitches behind a horse, an ox or a carriage like any hand cart
// (cart_hitch.dm), so a team can draw a cannon at a trot and drop it into
// action where it is needed:
//
// - Limber up: drag a field gun onto the limber (or use Limber Up Gun next to
//   both). The gun rides on the limber and adds its weight to the load.
// - Unlimber: an empty hand on the limber (or Unlimber Gun) sets the gun down
//   on the tile behind it, its muzzle pointing away from the team, braced
//   and ready to aim.
//
// Cannon (1713) makes it. Siege guns, ship and tank guns, mortars and rocket
// frames do not go on a limber.

#define LIMBER_TIME (5 SECONDS)
#define LIMBER_GUN_WEIGHT 80

/obj/structure/closet/crate/cart/limber
	name = "gun limber"
	desc = "A two-wheeled cart with an ammunition chest and a hook for a field gun's trail. Hitch it behind a horse, an ox or a carriage, limber a cannon onto it, and the team draws the gun wherever it goes."
	icon = 'icons/obj/limber.dmi'
	icon_state = "limber"
	icon_opened = "limber"
	icon_closed = "limber"
	storagecap = 0
	var/tmp/busy = FALSE

/obj/structure/closet/crate/cart/limber/persistence_runtime_var(key)
	return key == "busy" || ..()

/obj/structure/closet/crate/cart/limber/after_load()
	..()
	update_icon()

// The gun riding on this limber, or null.
/// Returns the cannon carried on the limber, or null.
/obj/structure/closet/crate/cart/limber/proc/limbered_gun()
	return locate(/obj/structure/cannon) in contents

/obj/structure/closet/crate/cart/limber/update_icon()
	icon_state = limbered_gun() ? "limber_hooked" : "limber"

// A limber never opens: its chest is not a crate, and opening would drop the gun.
/obj/structure/closet/crate/cart/limber/open()
	return FALSE

/obj/structure/closet/crate/cart/limber/close()
	return FALSE

/obj/structure/closet/crate/cart/limber/cart_load()
	. = ..()
	if (limbered_gun())
		. += LIMBER_GUN_WEIGHT

/obj/structure/closet/crate/cart/limber/Destroy()
	var/obj/structure/cannon/C = limbered_gun()
	if (C && isturf(loc))
		C.forceMove(loc)
		C.anchored = TRUE
	return ..()

// TRUE for a gun light enough to ride on a limber: a field cannon.
/// Returns TRUE when cannon C can be attached to a limber.
/proc/limberable_gun(obj/structure/cannon/C)
	if (!istype(C))
		return FALSE
	if (C.type == /obj/structure/cannon || C.type == /obj/structure/cannon/modern)
		return TRUE
	if (istype(C, /obj/structure/cannon/hooped))
		return TRUE
	var/list/field_guns = list(
		/obj/structure/cannon/modern/tank/german88/field,
		/obj/structure/cannon/modern/tank/russian45/field,
		/obj/structure/cannon/modern/tank/russian85/field,
		/obj/structure/cannon/modern/tank/russian76/americanfield,
		)
	return (C.type in field_guns) ? TRUE : FALSE

// Why C cannot be limbered onto this limber (a sentence), or null.
/// Returns the reason cannon C cannot be limbered up, or null if it can.
/obj/structure/closet/crate/cart/limber/proc/limber_refusal(obj/structure/cannon/C)
	if (!isturf(loc))
		return "\The [src] has to stand on the ground."
	if (limbered_gun())
		return "\The [src] already carries a gun."
	if (!limberable_gun(C))
		return "Only a field gun goes on a limber."
	if (!isturf(C.loc) || C.z != z || !within_reach(C, src))
		return "Bring \the [C] next to \the [src] first."
	if (C.user)
		return "Someone is manning \the [C]."
	for (var/mob/living/M in C.contents)
		return "Someone is inside \the [C]."
	return null

// Hooks C onto the limber. TRUE once it rides on it.
/// Loads cannon C onto the limber. Returns TRUE on success.
/obj/structure/closet/crate/cart/limber/proc/limber_up(obj/structure/cannon/C)
	if (limber_refusal(C))
		return FALSE
	C.anchored = FALSE
	C.forceMove(src)
	update_icon()
	return TRUE

// The tile the gun is set down on: behind the limber, away from its team.
/// Returns the turf behind the limber where the gun would be set down.
/obj/structure/closet/crate/cart/limber/proc/unlimber_turf()
	if (!isturf(loc))
		return null
	return get_step(loc, turn(dir, 180))

/// Returns the reason the carried gun cannot be unlimbered, or null if it can.
/obj/structure/closet/crate/cart/limber/proc/unlimber_refusal()
	var/obj/structure/cannon/C = limbered_gun()
	if (!C)
		return "\The [src] carries no gun."
	var/turf/T = unlimber_turf()
	if (!T || T.density || !cart_hitch_cell_clear(T, src, hitched_to))
		return "There is no room behind \the [src] to set the gun down."
	for (var/mob/living/M in storey_contents(T, src))
		return "Someone stands where the gun would go."
	return null

// Sets the gun down behind the limber, muzzle away from the team. Returns
// the gun, or null.
/// Sets the carried gun down behind the limber and returns it, or null if refused.
/obj/structure/closet/crate/cart/limber/proc/unlimber()
	if (unlimber_refusal())
		return null
	var/obj/structure/cannon/C = limbered_gun()
	C.forceMove(unlimber_turf())
	C.face_dir(turn(dir, 180))
	C.anchored = TRUE
	update_icon()
	return C

// ---- Player actions ----

/// Lets user limber up cannon C, with a timed action. Returns TRUE on success.
/obj/structure/closet/crate/cart/limber/proc/player_limber(mob/living/human/user, obj/structure/cannon/C)
	if (!istype(user) || user.incapacitated() || !Adjacent(user) || busy)
		return FALSE
	var/why = limber_refusal(C)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts hooking \the [C] onto \the [src]."), SPAN_NOTICE("You start hooking \the [C] onto \the [src]."))
	var/done = do_after(user, LIMBER_TIME, src)
	busy = FALSE
	if (!done || !Adjacent(user))
		return FALSE
	why = limber_refusal(C)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	if (!limber_up(C))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] limbers up \the [C]."), SPAN_NOTICE("You limber up \the [C]. It rides on \the [src] now."))
	return TRUE

/// Lets user unlimber the carried gun, with a timed action. Returns TRUE on success.
/obj/structure/closet/crate/cart/limber/proc/player_unlimber(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || !Adjacent(user) || busy)
		return FALSE
	var/why = unlimber_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts unhooking the gun from \the [src]."), SPAN_NOTICE("You start unhooking the gun from \the [src]."))
	var/done = do_after(user, LIMBER_TIME, src)
	busy = FALSE
	if (!done || !Adjacent(user))
		return FALSE
	why = unlimber_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	var/obj/structure/cannon/C = unlimber()
	if (!C)
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] unlimbers \the [C] and swings it into action."), SPAN_NOTICE("You set \the [C] down behind \the [src], ready to aim."))
	return TRUE

/obj/structure/closet/crate/cart/limber/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user))
		return
	if (limbered_gun())
		player_unlimber(user)
	else
		to_chat(user, SPAN_NOTICE("\The [src] is empty. Drag a field gun onto it to limber it up."))

/obj/structure/closet/crate/cart/limber/attackby(obj/item/W, mob/user)
	return FALSE

// Dragging a field gun onto the limber hooks it on.
/obj/structure/closet/crate/cart/limber/MouseDrop_T(atom/movable/M, mob/living/human/user)
	if (istype(M, /obj/structure/cannon) && istype(user))
		player_limber(user, M)
		return
	return ..()

/obj/structure/closet/crate/cart/limber/verb/limber_up_verb()
	set category = null
	set name = "Limber Up Gun"
	set desc = "Hook a field gun next to this limber onto it."
	set src in view(1)
	var/mob/living/human/user = usr
	if (!istype(user) || user.incapacitated() || !Adjacent(user))
		return
	var/list/choices = list()
	for (var/obj/structure/cannon/C in range(1, src))
		if (limberable_gun(C) && !storey_out_of_reach(src, C))
			choices += C
	if (!choices.len)
		to_chat(user, SPAN_WARNING("There is no field gun next to \the [src]."))
		return
	var/obj/structure/cannon/C = choices[1]
	if (choices.len > 1)
		C = WWinput(user, "Limber up which gun?", "Limber Up Gun", choices[1], choices)
	if (C)
		player_limber(user, C)

/obj/structure/closet/crate/cart/limber/verb/unlimber_verb()
	set category = null
	set name = "Unlimber Gun"
	set desc = "Set the gun on this limber down behind it, ready to fire."
	set src in view(1)
	player_unlimber(usr)

/obj/structure/closet/crate/cart/limber/examine(mob/user)
	. = ..()
	var/obj/structure/cannon/C = limbered_gun()
	if (C)
		to_chat(user, SPAN_NOTICE("\A [C] is limbered up on it. An empty hand sets it down behind the limber, ready to fire."))
	else
		to_chat(user, SPAN_NOTICE("Drag a field gun onto it to limber the gun up."))

#undef LIMBER_TIME
#undef LIMBER_GUN_WEIGHT
