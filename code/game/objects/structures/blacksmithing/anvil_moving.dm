// Moving an anvil, bolting it down and breaking up a stone one.
// An anvil stands by its own weight: nobody bolted it down when it was made, so bare hands can drag it off.
// Only a wrench that fastened it makes a wrench necessary to free it.

#define ANVIL_BREAK_TIME 8 SECONDS
#define ANVIL_BREAK_RETURN 0.5 // part of the stone that is still in usable blocks

/obj/structure/anvil
	/// TRUE once a wrench fastened it to the floor. Saved.
	var/bolted = FALSE

/// Whether pulling this frees it from where it stands. It is still anchored until then.
/atom/movable/proc/pulls_free()
	return FALSE

/obj/structure/anvil/pulls_free()
	return !bolted && !in_use

/// Called when user starts to pull this and pulls_free() allowed it. Returns FALSE (after telling them) when it stays.
/atom/movable/proc/pulled_free(mob/user)
	return FALSE

/obj/structure/anvil/pulled_free(mob/user)
	if (magic_repo_id && (magic_repo_move_refused(user) || magic_repo_unfasten_refused(user))) // repository_wards.dm
		return FALSE
	if (barracks_safe_room_take_refused(user, src)) // barracks_safe_rooms.dm
		return FALSE
	anchored = FALSE
	anchor_toggled()
	to_chat(user, SPAN_NOTICE("You drag \the [src] off its spot."))
	return TRUE

/obj/structure/anvil/verb/set_in_place()
	set name = "Set Anvil in Place"
	set category = null
	set src in oview(1)
	var/mob/living/human/H = usr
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

/obj/structure/anvil/examine(mob/user, distance)
	..(user, distance)
	if (bolted && anchored)
		to_chat(user, SPAN_NOTICE("It is bolted to the floor. A wrench frees it."))
	else if (anchored)
		to_chat(user, SPAN_NOTICE("It stands by its own weight. Pull it to move it, or bolt it down with a wrench."))
	else
		to_chat(user, SPAN_NOTICE("It is loose. Right-click it and choose Set Anvil in Place, or bolt it down with a wrench."))

/// Handles a wrench or hammer used on the anvil by user. Returns TRUE when P was one of them.
/obj/structure/anvil/proc/handle_anvil_tool(obj/item/P, mob/user)
	if (is_tool(P, TOOL_WRENCH))
		if (in_use)
			to_chat(user, SPAN_WARNING("Someone is working at \the [src]."))
		else if (anchored && !bolted)
			bolted = TRUE
			playsound(loc, 'sound/items/Ratchet.ogg', 100, TRUE)
			to_chat(user, SPAN_NOTICE("You bolt \the [src] to the floor."))
		else if (toggle_anchor(user))
			bolted = anchored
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
	if (magic_repo_id && magic_repo_unfasten_refused(user)) // repository_wards.dm
		return FALSE
	return !barracks_safe_room_take_refused(user, src) // barracks_safe_rooms.dm

#undef ANVIL_BREAK_TIME
#undef ANVIL_BREAK_RETURN
