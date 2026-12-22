// Trading in a safe room (barracks_safe_rooms.dm). Only the owner opens a
// trade, with someone in their room. The owner offers things from the room
// or their hands, the other side things in their hands. Any change takes
// back both acceptances; when both accept, the things change hands: the
// owner's go to the other's hands (or bag, or the corridor), the other's
// stay in the room.

#define SAFE_ROOM_TRADE_OFFER 8 // things per side

var/global/list/barracks_safe_room_trades = null

/datum/barracks_safe_room_trade
	var/datum/barracks_safe_room/room = null
	var/mob/living/human/owner = null
	var/mob/living/human/partner = null
	var/list/owner_offer = list()
	var/list/partner_offer = list()
	var/owner_ok = FALSE
	var/partner_ok = FALSE
	var/closed = FALSE

/// Opens a trade between C, the owner of room R, and someone in the room.
/proc/barracks_safe_room_start_trade(client/C, datum/barracks_safe_room/R)
	var/mob/living/human/H = C ? C.mob : null
	if (!istype(H) || R.owner != C.ckey || !R.contains(get_turf(H)))
		to_chat(C, SPAN_WARNING("Stand in your safe room to trade."))
		return
	var/list/options = list()
	for (var/turf/T in R.turfs())
		for (var/mob/living/human/other in storey_contents(T, H))
			if (other != H && other.client && other.stat == CONSCIOUS)
				options[other.name] = other
	if (!options.len)
		to_chat(C, SPAN_NOTICE("Nobody else is in your room to trade with."))
		return
	var/choice = WWinput(C, "Trade with who?", "Safe room trade", options[1], options + "Cancel")
	var/mob/living/human/partner = options[choice]
	if (!partner || !R.contains(get_turf(partner)) || R.owner != C.ckey)
		return
	for (var/datum/barracks_safe_room_trade/old in barracks_safe_room_trades)
		if (old.owner == H || old.partner == H || old.owner == partner || old.partner == partner)
			to_chat(C, SPAN_WARNING("One of you is already trading."))
			return
	var/datum/barracks_safe_room_trade/trade = new
	trade.room = R
	trade.owner = H
	trade.partner = partner
	LAZYADD(barracks_safe_room_trades, trade)
	to_chat(partner, SPAN_NOTICE("[H] opens a trade with you."))
	trade.show()

/// Closes the trades of room R, or only those with member when given.
/proc/barracks_safe_room_close_trades(datum/barracks_safe_room/R, member = null)
	for (var/datum/barracks_safe_room_trade/trade in barracks_safe_room_trades)
		if (trade.room == R && (!member || trade.partner?.ckey == member))
			trade.close("The trade was called off.")

/// Returns TRUE while both sides are still in the room and conscious.
/datum/barracks_safe_room_trade/proc/current()
	return !closed && room && room.owner && owner && partner && owner.ckey == room.owner && owner.stat == CONSCIOUS && partner.stat == CONSCIOUS && room.contains(get_turf(owner)) && room.contains(get_turf(partner))

/// Returns the things side may offer: for the owner the room and their hands, for the partner their hands.
/datum/barracks_safe_room_trade/proc/offerable(mob/living/human/side)
	. = list()
	if (side == owner)
		. += room.stored_items()
	for (var/obj/item/I in list(side.l_hand, side.r_hand))
		if (!istype(I, /obj/item/weapon/grab) && I.canremove)
			. += I

/// Returns TRUE when I is still where side can give it.
/datum/barracks_safe_room_trade/proc/still_offerable(mob/living/human/side, obj/item/I)
	return !QDELETED(I) && (I in offerable(side))

/// Takes back both acceptances.
/datum/barracks_safe_room_trade/proc/changed()
	owner_ok = FALSE
	partner_ok = FALSE

/// Closes the trade window for both sides with an optional message.
/datum/barracks_safe_room_trade/proc/close(message = null)
	if (closed)
		return
	closed = TRUE
	LAZYREMOVE(barracks_safe_room_trades, src)
	for (var/mob/M in list(owner, partner))
		if (M && M.client)
			show_browse(M, null, "window=safe_room_trade")
			if (message)
				to_chat(M, SPAN_NOTICE(message))

/// Lists one side's offer as HTML for viewer.
/datum/barracks_safe_room_trade/proc/offer_html(list/offer, mob/viewer, mine)
	if (!offer.len)
		return "<i>nothing</i>"
	var/list/rows = list()
	for (var/obj/item/I in offer)
		rows += "[html_encode(I.name)][mine ? " <a href='byond://?src=\ref[src];take_back=\ref[I]'>take back</a>" : ""]"
	return jointext(rows, "<br>")

/// Opens or refreshes the trade window for both sides.
/datum/barracks_safe_room_trade/proc/show()
	if (!current())
		close("The trade was called off.")
		return
	for (var/mob/living/human/viewer in list(owner, partner))
		if (!viewer.client)
			continue
		var/mine_owner = viewer == owner
		var/list/my_offer = mine_owner ? owner_offer : partner_offer
		var/list/their_offer = mine_owner ? partner_offer : owner_offer
		var/mob/other = mine_owner ? partner : owner
		var/my_ok = mine_owner ? owner_ok : partner_ok
		var/their_ok = mine_owner ? partner_ok : owner_ok
		var/html = "<h3>Trade with [html_encode(other.name)]</h3>"
		html += "<p><b>You give</b> ([my_ok ? "accepted" : "not accepted"]):<br>[offer_html(my_offer, viewer, TRUE)]</p>"
		html += "<p><a href='byond://?src=\ref[src];offer=1'>Offer something</a> ([mine_owner ? "from your room or hands" : "from your hands"])</p>"
		html += "<p><b>You get</b> ([their_ok ? "accepted" : "not accepted"]):<br>[offer_html(their_offer, viewer, FALSE)]</p>"
		html += "<p><a href='byond://?src=\ref[src];accept=1'>[my_ok ? "Take back acceptance" : "Accept"]</a> - <a href='byond://?src=\ref[src];cancel=1'>Call it off</a></p>"
		html += "<p class='note'>Any change takes back both acceptances. [mine_owner ? "What you get stays in your room." : "What you get goes to your hands, your bag or the corridor."]</p>"
		var/datum/browser/popup = new(viewer, "safe_room_trade", "Safe room trade", 420, 460, src)
		popup.set_content(html)
		popup.open(FALSE)

/datum/barracks_safe_room_trade/Topic(href, href_list)
	var/mob/living/human/side = usr
	if (closed || (side != owner && side != partner))
		return
	if (!current())
		close("The trade was called off.")
		return
	var/list/offer = side == owner ? owner_offer : partner_offer
	if (href_list["cancel"])
		close("[side] called the trade off.")
		return
	if (href_list["accept"])
		if (side == owner)
			owner_ok = !owner_ok
		else
			partner_ok = !partner_ok
		if (owner_ok && partner_ok)
			complete()
			return
	else if (href_list["take_back"])
		var/obj/item/I = locate(href_list["take_back"]) in offer
		if (I)
			offer -= I
			changed()
	else if (href_list["offer"])
		if (offer.len >= SAFE_ROOM_TRADE_OFFER)
			to_chat(side, SPAN_WARNING("That is as much as one trade takes."))
		else
			var/list/options = list()
			for (var/obj/item/I in offerable(side))
				if (!(I in offer))
					options["[I.name] ([I.loc == side ? "in hand" : "in the room"]) #[options.len + 1]"] = I
			if (!options.len)
				to_chat(side, SPAN_NOTICE(side == owner ? "Nothing more in your room or hands to offer." : "Hold what you want to offer in your hands."))
			else
				var/choice = WWinput(side, "Offer what?", "Safe room trade", options[1], options + "Cancel")
				var/obj/item/I = options[choice]
				if (I && !closed && still_offerable(side, I) && offer.len < SAFE_ROOM_TRADE_OFFER)
					offer |= I
					changed()
	show()

/// Swaps both offers once both accepted and everything is still there.
/datum/barracks_safe_room_trade/proc/complete()
	if (!current())
		close("The trade was called off.")
		return
	for (var/obj/item/I in owner_offer.Copy())
		if (!still_offerable(owner, I))
			owner_offer -= I
			changed()
	for (var/obj/item/I in partner_offer.Copy())
		if (!still_offerable(partner, I))
			partner_offer -= I
			changed()
	if (!owner_ok || !partner_ok)
		to_chat(owner, SPAN_WARNING("Something offered has moved; look again and accept."))
		to_chat(partner, SPAN_WARNING("Something offered has moved; look again and accept."))
		show()
		return
	var/turf/room_spot = get_turf(owner)
	for (var/obj/item/I in partner_offer)
		partner.remove_from_mob(I)
		I.forceMove(room_spot)
	var/turf/corridor = room.exit_turf()
	var/spilled = 0
	for (var/obj/item/I in owner_offer)
		if (I.loc == owner)
			owner.remove_from_mob(I)
		if (partner.put_in_any_hand_if_possible(I) || partner.equip_to_storage(I))
			continue
		if (corridor)
			I.forceMove(corridor)
			spilled++
	log_game("TDM barracks: safe room [room.id] trade, [key_name(owner)] gave [english_list(owner_offer)] to [key_name(partner)] for [english_list(partner_offer)].")
	close("Trade done.")
	if (spilled)
		to_chat(partner, SPAN_NOTICE("[spilled] thing\s did not fit on you and [spilled == 1 ? "was" : "were"] left in the corridor by the door."))

#undef SAFE_ROOM_TRADE_OFFER
