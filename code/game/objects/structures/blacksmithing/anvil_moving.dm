// Moving an anvil or a great bell, bolting it down, and breaking up a stone anvil.

#define ANVIL_BREAK_TIME 8 SECONDS
#define ANVIL_BREAK_RETURN 0.5 // part of the stone that is still in usable blocks

// Heavy things that stand by their own weight: an anvil, a great bell.
// Nobody bolted them down when they were made, so bare hands can drag them off.
// Only a wrench that fastened one makes a wrench necessary to free it.

/obj/structure
	/// TRUE when it stands by its own weight until a wrench bolts it down.
	var/stands_by_weight = FALSE
	/// TRUE once a wrench fastened such a thing to the floor. Saved.
	var/wrenched_down = FALSE

/// Whether pulling this frees it from where it stands. It is still anchored until then.
/atom/movable/proc/pulls_free()
	return FALSE

/obj/structure/pulls_free()
	return stands_by_weight && !wrenched_down && !in_use

/// Called when user starts to pull this and pulls_free() allowed it. Returns FALSE (after telling them) when it stays.
/atom/movable/proc/pulled_free(mob/user)
	return FALSE

/obj/structure/pulled_free(mob/user)
	if (!may_shift(user))
		return FALSE
	anchored = FALSE
	anchor_toggled()
	to_chat(user, SPAN_NOTICE("You drag \the [src] off its spot."))
	return TRUE

/// Whether user may drag this off or destroy it. Tells them why not.
/obj/structure/proc/may_shift(mob/user)
	if (magic_repo_id && (magic_repo_move_refused(user) || magic_repo_unfasten_refused(user))) // repository_wards.dm
		return FALSE
	return !barracks_safe_room_take_refused(user, src) // barracks_safe_rooms.dm

/// Lets H make a loose heavy thing stand firmly again without a tool.
/obj/structure/proc/settle_in_place(mob/living/human/H)
	if (!istype(H) || H.incapacitated() || !isturf(loc) || !within_reach(H, src))
		return
	if (anchored)
		to_chat(H, SPAN_NOTICE("\The [src] already stands firmly."))
		return
	if (H.pulling == src)
		H.stop_pulling()
	anchored = TRUE
	anchor_toggled()
	H.visible_message(SPAN_NOTICE("[H] sets \the [src] in place."), SPAN_NOTICE("You set \the [src] in place."))

/// Bolts a heavy thing down, or frees it when it is bolted or loose, for user holding a wrench.
/obj/structure/proc/wrench_down(mob/user)
	if (in_use)
		to_chat(user, SPAN_WARNING("Someone is working at \the [src]."))
	else if (anchored && !wrenched_down)
		wrenched_down = TRUE
		playsound(loc, 'sound/items/Ratchet.ogg', 100, TRUE)
		to_chat(user, SPAN_NOTICE("You bolt \the [src] to the floor."))
	else if (toggle_anchor(user))
		wrenched_down = anchored

/// Tells user how this heavy thing stands and how to move it.
/obj/structure/proc/examine_standing(mob/user)
	if (wrenched_down && anchored)
		to_chat(user, SPAN_NOTICE("It is bolted to the floor. A wrench frees it."))
	else if (anchored)
		to_chat(user, SPAN_NOTICE("It stands by its own weight. Pull it to move it, or bolt it down with a wrench."))
	else
		to_chat(user, SPAN_NOTICE("It is loose. Right-click it to set it in place, or bolt it down with a wrench."))

/obj/structure/anvil
	stands_by_weight = TRUE

/obj/structure/anvil/verb/set_in_place()
	set name = "Set Anvil in Place"
	set category = null
	set src in oview(1)
	settle_in_place(usr)

/obj/structure/anvil/examine(mob/user, distance)
	..(user, distance)
	examine_standing(user)

/obj/structure/bell
	stands_by_weight = TRUE

/obj/structure/bell/verb/set_in_place()
	set name = "Set Bell in Place"
	set category = null
	set src in oview(1)
	settle_in_place(usr)

/obj/structure/bell/examine(mob/user, distance)
	..(user, distance)
	examine_standing(user)

/obj/structure/bell/attackby(obj/item/P, mob/user, icon_x, icon_y)
	if (is_tool(P, TOOL_WRENCH))
		wrench_down(user)
		return
	return ..()

/// Handles a wrench or hammer used on the anvil by user. Returns TRUE when P was one of them.
/obj/structure/anvil/proc/handle_anvil_tool(obj/item/P, mob/user)
	if (is_tool(P, TOOL_WRENCH))
		wrench_down(user)
		return TRUE
	if (is_tool(P, TOOL_HAMMER))
		break_up(P, user)
		return TRUE
	return FALSE

/// A hammer used on an anvil that it cannot break.
/obj/structure/anvil/proc/break_up(obj/item/P, mob/user)
	to_chat(user, SPAN_WARNING("A hammer can't break \a [src]."))

/obj/structure/anvil/stone/break_up(obj/item/P, mob/user)
	if (user.a_intent != I_HARM) // so a slip while smithing breaks nothing
		to_chat(user, SPAN_NOTICE("To break up \the [src], use the hammer on it with harm intent."))
		return
	if (!can_break_up(user))
		return
	user.visible_message(SPAN_WARNING("[user] starts breaking up \the [src]."), SPAN_NOTICE("You start breaking up \the [src]."))
	playsound(loc, 'sound/effects/clang.ogg', 100, TRUE)
	if (!do_after(user, ANVIL_BREAK_TIME, src) || QDELETED(src) || !can_break_up(user))
		return
	var/turf/site = get_turf(src)
	var/stone = crafted_refund_stack(type)
	var/units = round(crafted_refund_units(type) * ANVIL_BREAK_RETURN)
	user.visible_message(SPAN_WARNING("[user] breaks up \the [src]."), SPAN_NOTICE("You break up \the [src]."))
	if (stone && units > 0)
		spawn_stack(stone, site, units)
	qdel(src)

/// Whether user may break this up now. Tells them why not.
/obj/structure/anvil/stone/proc/can_break_up(mob/user)
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || !isturf(loc))
		return FALSE
	if (in_use)
		to_chat(user, SPAN_WARNING("Someone is working at \the [src]."))
		return FALSE
	return may_shift(user)

#undef ANVIL_BREAK_TIME
#undef ANVIL_BREAK_RETURN
