// Trading with another player: what the shared core's trade table (core/core/modules/trade/trade_table.dm) asks of Civ13.
// The barter mat (code/modules/1713/barter.dm) is for goods laid out in the open; this needs nothing but two people.

/// Player verb on a nearby person that asks them to trade, or takes up what they asked.
/mob/living/human/verb/trade_with()
	set name = "Trade"
	set desc = "Offer to swap things. Nothing changes hands until you both agree."
	set category = null
	set src in oview(1)

	if (ishuman(usr))
		trade_desk().ask(usr, src)

/datum/core_hooks/civ13/trade_refusal(mob/M, mob/other)
	var/mob/living/human/H = M
	var/mob/living/human/them = other
	if (!istype(H) || !istype(them) || QDELETED(H) || QDELETED(them))
		return "You can't trade with that."
	if (H.incapacitated())
		return "You can't trade like this."
	if (them.incapacitated() || !control_session(them))
		return "[them] doesn't answer."
	if (!within_reach(H, them))
		return "You need to stand next to [them] to trade."
	return null

/// What H holds, has in the pockets and keeps in open bags. What is worn has to be taken off first.
/datum/core_hooks/civ13/trade_goods(mob/M)
	. = list()
	var/mob/living/human/H = M
	if (!istype(H))
		return
	for (var/obj/item/I in list(H.r_hand, H.l_hand, H.r_store, H.l_store))
		if (trade_can_give(I) && H.canUnEquip(I))
			. |= I
	for (var/obj/item/weapon/storage/bag as anything in storage_window_carried_holders(H))
		if (!bag.storage_contents_accessible())
			continue
		for (var/obj/item/I in bag)
			if (trade_can_give(I))
				. |= I

/// Whether I is a thing of its own, and not a hold on somebody or the wheel of something.
/proc/trade_can_give(obj/item/I)
	return !istype(I, /obj/item/weapon/grab) && !istype(I, /obj/item/vehicleparts/wheel) && !I.nodrop && !I.nodrop_special_check() && !I.extraction_surface_source && !I.haul_from

/// What lies in a thing that holds things, for its name in a trade: " with bread, rope and 2 more".
/proc/trade_inside(obj/item/weapon/storage/bag)
	if (!istype(bag))
		return ""
	var/list/names = list()
	for (var/obj/item/I in bag)
		names += I.name
	if (!length(names))
		return " (empty)"
	var/more = length(names) - 3
	if (more > 1)
		names.Cut(4)
		names += "[more] more"
	return " with [english_list(names)]"

/datum/core_hooks/civ13/trade_name(atom/movable/thing)
	var/obj/item/stack/stack = thing
	return "[istype(stack) ? "[stack.amount] " : ""][thing.name][trade_inside(thing)]"

/datum/core_hooks/civ13/trade_words(list/offer)
	var/list/names = list()
	for (var/thing in offer)
		names += trade_name(thing)
	return length(names) ? english_list(names) : "nothing"

/// Where traded things are for the moment between two people. A turf would let stacks merge with what lies there.
/obj/trade_hold

/datum/core_hooks/civ13/trade_take(mob/M, atom/movable/thing)
	var/static/obj/trade_hold/hold
	if (!hold)
		hold = new
	var/mob/living/human/H = M
	var/obj/item/I = thing
	if (!istype(H) || QDELETED(I) || !istype(I))
		return FALSE
	if (I.loc != H)
		var/obj/item/weapon/storage/bag = I.loc
		usr = H // whoever takes a thing from a bag is told by it
		return istype(bag) && bag.remove_from_storage(I, hold) && !QDELETED(I) && I.loc == hold
	if (!H.canUnEquip(I))
		return FALSE
	if (H.item_is_in_hands(I))
		return H.transfer_held_item_to(I, hold)
	if (!I.forceMove(hold))
		return FALSE
	H.remove_from_slot_to_hold(I)
	return !QDELETED(I) && I.loc == hold

/// Clears I, which has left a pocket already, from what H wears.
/mob/living/human/proc/remove_from_slot_to_hold(obj/item/I)
	u_equip(I)
	if (client)
		client.screen -= I
	I.layer = initial(I.layer)
	I.plane = GAME_PLANE
	I.screen_loc = null
	hud_unscale_item(I)
	I.dropped(src)
	update_icons()

/datum/core_hooks/civ13/trade_give(mob/M, atom/movable/thing)
	var/mob/living/human/H = M
	var/obj/item/I = thing
	if (!istype(H) || QDELETED(I))
		return
	if (H.put_in_active_hand(I) || H.put_in_inactive_hand(I))
		return
	usr = H
	for (var/obj/item/weapon/storage/bag as anything in storage_window_carried_holders(H))
		if (bag == I || !bag.can_be_inserted(I, TRUE))
			continue
		// Straight into the bag: handle_item_insertion() would lay it on the ground first.
		if (bag.merge_stack_in(I, H, TRUE) || QDELETED(I))
			return
		if (I.forceMove(bag))
			storage_note_inserted(I, H)
			I.on_enter_storage(bag)
			return
	H.put_in_hands(I) // at their feet

/datum/core_hooks/civ13/trade_shown(mob/A, mob/B, list/from_a, list/from_b)
	for (var/mob/living/human/H in list(A, B))
		H.face_atom(H == A ? B : A)
		H.limb_act("give")

/datum/core_hooks/civ13/trade_done(mob/A, mob/B, words_a, words_b)
	log_game("Trade at ([A.x],[A.y],[A.z]): [key_name(A)] gave [words_a]; [key_name(B)] gave [words_b].")

/datum/core_hooks/civ13/trade_window(mob/M, html)
	show_browse(M, html, html ? "window=trade;size=440x480" : "window=trade")

/datum/discord_activity/civ13/page_item(datum/discord_watch/W, atom/movable/thing)
	. = page_thing(W, thing)
	.[3] += trade_inside(thing)
