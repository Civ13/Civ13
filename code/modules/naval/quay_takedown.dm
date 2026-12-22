// Taking down a mooring post or a freight depot with a crowbar or a pickaxe.
// Anyone may take down one nobody has claimed; a claimed one must be given up
// by its owners first. It stays up while a ship lies at it or is making for
// it, while contracts or rewards wait on its board, and while a crate is on
// its way to it under a freight contract. The wood it was built from comes
// back, never more than it cost (dismantle_refund.dm).

#define QUAY_TAKEDOWN_TIME 50

/obj/structure/berth/quay/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_CROWBAR) && !is_tool(W, TOOL_PICKAXE))
		return ..()
	var/mob/living/human/H = user
	if (!istype(H) || H.a_intent == I_HARM)
		return ..()
	var/why = takedown_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	H.visible_message(SPAN_NOTICE("[H] starts taking down \the [src]."), SPAN_NOTICE("You start taking down \the [src]."))
	playsound(loc, 'sound/items/Crowbar.ogg', 75, TRUE)
	if (!do_after(H, QUAY_TAKEDOWN_TIME, src) || QDELETED(src))
		return
	why = takedown_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	take_down(H)

/// Removes the post, leaving the wood it was built from. Returns TRUE when it was taken down.
/obj/structure/berth/quay/proc/take_down(mob/living/human/H)
	var/turf/T = get_turf(src)
	var/stack = crafted_refund_stack(type)
	var/units = crafted_refund_units(type)
	if (T && stack && units > 0)
		new stack(T, units)
	log_game("[key_name(H)] took down the [post_word] at [x],[y],[z].")
	H.visible_message(SPAN_NOTICE("[H] takes down \the [src]."), SPAN_NOTICE("You take down \the [src]."))
	qdel(src)
	return TRUE

/// Returns why H may not take this post down now, or null when they may.
/obj/structure/berth/quay/proc/takedown_refusal(mob/living/human/H)
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return "Wait until the world has finished saving."
	if (owner_party)
		if (party_train_party_of(H) == owner_party)
			return "Give up the berth first: click the [post_word] and choose \"Give up the berth\"."
		return "It belongs to [party_train_party_name(owner_party)]. Only they can take it down."
	if (occupant)
		return "The [occupant.name] is moored here. She has to cast off first."
	if (reserved && reserved.craft)
		return "The [reserved.craft.name] is making for it."
	for (var/obj/craft_contract/C in contents)
		return "Its board still holds contracts or rewards. They have to be taken or withdrawn first."
	if (length(bales_waiting()))
		return "Bales from other lands are waiting here to be collected."
	for (var/obj/craft_contract/freight/F in craft_contracts)
		if (F.state == CONTRACT_TAKEN && F.destination() == src)
			return "A crate is on its way here under a freight contract."
	return null

#undef QUAY_TAKEDOWN_TIME
