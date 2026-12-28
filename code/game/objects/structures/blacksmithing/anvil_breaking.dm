// Breaking up a stone anvil. Moving one is in firm_hold.dm.

#define ANVIL_BREAK_TIME 8 SECONDS
#define ANVIL_BREAK_RETURN 0.5 // part of the stone that is still in usable blocks

/// Handles a wrench or hammer used on the anvil by user. Returns TRUE when P was one of them.
/obj/structure/anvil/proc/handle_anvil_tool(obj/item/P, mob/user)
	if (is_tool(P, TOOL_WRENCH))
		if (in_use)
			to_chat(user, SPAN_WARNING("Someone is working at \the [src]."))
		else
			toggle_anchor(user)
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
