// Faction work orders are physical. A work board keeps each order's reserved
// coins in its own packet and holds the actual delivered goods for officers.
// Orders, coins and goods use the ordinary world contents save.
#define WORK_ORDER_LIMIT 8
#define WORK_ORDER_UNITS 100
#define WORK_ORDER_UNIT_COINS 50
#define WORK_ORDER_DELIVERY_STACKS 40

var/global/list/faction_work_boards

/obj/structure/noticeboard
	var/work_order_faction
	var/work_order_serial = 0
	var/tmp/work_order_busy = FALSE

// A packet has no player-facing use. Only its enclosing board exposes actions.
/obj/item/faction_work_order
	name = "sealed work order"
	desc = "This coin escrow is hidden inside a faction work board."
	invisibility = 101
	var/order_id
	var/commodity
	var/denomination
	var/remaining
	var/unit_pay
	var/urgent = FALSE
	var/order_kind = "delivery" // delivery (paid) or haul (unpaid stockpile work)
	var/stockpile_name
	var/poster_owner // the posting character's owner key, for the "order filled" Discord notice
	var/poster_name

// The stack loader constructs children before applying their saved counts.
// A packet keeps each delivered stack from merging with a sibling on reload.
/obj/item/faction_work_delivery
	name = "sealed delivery"
	desc = "This delivered stock is hidden inside a faction work board."
	invisibility = 101

/proc/faction_work_commodities()
	return list("logs" = "Logs", "planks" = "Sawmill planks", "flint" = "Unworked flint")

/proc/faction_work_currencies()
	return list("copper" = "Copper coins", "silver" = "Silver coins", "gold" = "Gold coins", "credit" = "Credit (tally sticks)")

/proc/faction_work_coin_type(denomination)
	switch (denomination)
		if ("copper")
			return /obj/item/stack/money/coppercoin
		if ("silver")
			return /obj/item/stack/money/silvercoin
		if ("gold")
			return /obj/item/stack/money/goldcoin

/proc/faction_work_item_units(obj/item/I, commodity)
	if (QDELETED(I) || I.anchored || I.nodrop || I.nodrop_special_check() || I.extraction_surface_source || I.magic_repo_id || I.woodwork_owner)
		return 0
	var/obj/item/stack/material/wood/logs = I
	if (istype(logs) && (logs.onfire || logs.splitting_in_progress))
		return 0
	var/obj/item/stack/material/woodplank/planks = I
	if (istype(planks) && planks.onfire)
		return 0
	var/obj/item/stack/ore/uranium/uranium = I
	if (istype(uranium) && (uranium.uranium_extracting || uranium.uranium_retired))
		return 0
	switch (commodity)
		if ("flint")
			var/obj/item/weapon/flint/F = I
			return I.type == /obj/item/weapon/flint && !F.sharpened ? 1 : 0
		if ("logs")
			if (!istype(logs))
				return 0
		if ("planks")
			if (!istype(planks))
				return 0
		else
			var/datum/research_work_good/good = faction_research_order_good(commodity)
			return good ? good.units(I) : 0
	var/obj/item/stack/S = I
	return isnum(S.amount) && S.amount == round(S.amount) && S.amount > 0 ? S.amount : 0

/// Returns TRUE when O is an unpaid hauling order to a stockpile.
/proc/faction_work_order_is_haul(obj/item/faction_work_order/O)
	return istype(O) && !QDELETED(O) && O.order_kind == "haul"

/// Returns the shown title of a work order row from work_orders_read().
/proc/faction_work_order_name(list/row)
	if (!islist(row))
		return "Work order"
	if (row["kind"] == "haul")
		var/kind = row["item"]
		var/what = kind == "anything" ? "goods" : kind
		return "#[row["id"]] Haul [what] to the [row["stockpile"]] stockpile"
	var/list/labels = faction_work_commodities()
	var/label = labels[row["item"]]
	if (!label)
		var/datum/research_work_good/good = faction_research_order_good(row["item"])
		label = good?.label || "Unavailable research good"
	return "#[row["id"]] [label][row["urgent"] ? " (Urgent)" : ""]"

/// Returns the row kind stored on an order packet.
/proc/faction_work_order_kind(obj/item/faction_work_order/O)
	return faction_work_order_is_haul(O) ? "haul" : "delivery"

/proc/faction_work_board(faction)
	if (!length(faction))
		return null
	for (var/obj/structure/noticeboard/B in faction_work_boards)
		if (!QDELETED(B) && B.work_order_faction == faction && isturf(B.loc))
			return B
	return null

/obj/structure/noticeboard/proc/work_orders_register()
	if (length(work_order_faction))
		name = "[work_order_faction] work board"
		LAZYINITLIST(faction_work_boards)
		faction_work_boards |= src

/obj/structure/noticeboard/proc/work_orders_salvage()
	if (faction_work_boards)
		faction_work_boards -= src
	if (!length(work_order_faction))
		return
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/obj/item/I in contents.Copy())
		if (istype(I, /obj/item/faction_work_order) || istype(I, /obj/item/faction_work_delivery))
			for (var/obj/item/held in I.contents.Copy())
				held.forceMove(T)

/obj/structure/noticeboard/proc/work_orders_local(mob/living/human/H)
	return istype(H) && noticeboard_can_handle(H) && H.can_use_hands() && !H.incapacitated() && !H.travel_held() && isturf(H.loc) && H.z == z && !storey_out_of_reach(H, src) && isturf(loc) && anchored && (src in view(1, H))

/obj/structure/noticeboard/proc/work_orders_member(mob/living/human/H)
	return work_orders_local(H) && length(work_order_faction) && H.civilization == work_order_faction && (work_order_faction in map?.custom_civs)

/obj/structure/noticeboard/proc/work_orders_officer(mob/living/human/H)
	return work_orders_member(H) && map.faction_power(H, work_order_faction, "treasury")

// A letter from an absent member or officer (agent_discord_bridge.dm): the body
// is in this land, alive and not travelling, but need not stand at the board or
// be awake. Officers count by standing only; a seal must be held in game.
/obj/structure/noticeboard/proc/work_orders_remote_member(mob/living/human/H)
	return istype(H) && !QDELETED(H) && H.stat != DEAD && !H.travel_held() && isturf(loc) && anchored && length(work_order_faction) && H.civilization == work_order_faction && (work_order_faction in map?.custom_civs)

/obj/structure/noticeboard/proc/work_orders_remote_officer(mob/living/human/H)
	return work_orders_remote_member(H) && map.faction_power_standing(H, work_order_faction, "treasury")

/obj/structure/noticeboard/proc/work_orders_can_designate(mob/living/human/H)
	return !work_order_faction && work_orders_local(H) && map && (H.civilization in map.custom_civs) && map.faction_power(H, H.civilization, "treasury") && !faction_work_board(H.civilization)

/obj/structure/noticeboard/proc/work_orders_designate(mob/living/human/H)
	if (persistence_admission_blocked() || !work_orders_can_designate(H))
		return FALSE
	work_order_faction = H.civilization
	work_orders_register()
	return TRUE

/obj/structure/noticeboard/proc/work_orders_treasury()
	var/obj/structure/closet/crate/faction_strongbox/B = map.faction_strongbox(work_order_faction)
	return B && !B.opened && B.z == z ? B : null

/obj/structure/noticeboard/proc/work_order_find(id)
	for (var/obj/item/faction_work_order/O in contents)
		if (O.order_id == id && O.remaining > 0 && !QDELETED(O))
			return O
	return null

/// Reads a copy of the locally visible orders without exposing escrow or a writable object.
/obj/structure/noticeboard/proc/work_orders_read(mob/living/human/H, remote = FALSE)
	if (!(remote ? work_orders_remote_member(H) : work_orders_member(H)))
		return null
	var/list/rows = list()
	for (var/obj/item/faction_work_order/O in contents)
		if (O.order_id > 0 && O.remaining > 0 && !QDELETED(O))
			rows += list(list("id" = O.order_id, "item" = O.commodity, "remaining" = O.remaining, "pay" = O.unit_pay, "coin" = O.denomination, "urgent" = O.urgent, "kind" = faction_work_order_kind(O), "stockpile" = O.stockpile_name))
	return rows

// Within one denomination there is no conversion or rounding. Callers plan
// the exact number of physical coins before moving any.
/proc/faction_work_coin_plan(atom/holder, denomination, count)
	var/coin_type = faction_work_coin_type(denomination)
	if (!coin_type || count < 1 || count != round(count))
		return null
	var/list/reserve = list()
	for (var/obj/item/stack/money/C in holder.contents)
		if (QDELETED(C) || !istype(C, coin_type) || C.amount < 1 || C.amount != round(C.amount) || C.value != initial(C.value))
			continue
		var/take = min(count, C.amount)
		reserve[C] = take
		count -= take
		if (!count)
			return reserve
	return null

/proc/faction_work_coin_move(list/plan, atom/destination)
	var/list/moved = list()
	for (var/obj/item/stack/money/C in plan)
		var/count = plan[C]
		var/obj/item/stack/money/out = count == C.amount ? C : C.split(count)
		if (!out)
			return moved
		if (!out.forceMove(destination))
			if (out != C)
				C.amount += out.amount
				C.update_icon()
				qdel(out)
			return moved
		C.update_icon()
		out.update_icon()
		moved += out
	return moved

/// Returns why an order cannot be posted now, or null when it can.
/obj/structure/noticeboard/proc/work_orders_post_refusal(mob/living/human/H, commodity, quantity, denomination, pay, remote = FALSE)
	if (work_order_busy)
		return "The board is busy with another order. Try again in a moment."
	if (persistence_admission_blocked())
		return "This land is saving or closing. Try again later."
	if (!(remote ? work_orders_remote_officer(H) : work_orders_officer(H)))
		return "Only the faction leader or an officer with treasury power can post orders."
	var/credit = faction_work_pays_credit(denomination) // faction_credit.dm
	if (!credit && !faction_work_coin_type(denomination))
		return "That payment is not accepted."
	if (!isnum(quantity) || quantity != round(quantity) || quantity < 1 || quantity > WORK_ORDER_UNITS)
		return "The quantity must be a whole number from 1 to [WORK_ORDER_UNITS]."
	if (!isnum(pay) || pay != round(pay) || pay < 1 || pay > WORK_ORDER_UNIT_COINS)
		return "The pay per unit must be a whole number from 1 to [WORK_ORDER_UNIT_COINS]."
	if (!(commodity in faction_work_commodities()))
		var/datum/research_work_good/good = faction_research_order_good(commodity)
		if (!good)
			return "The board does not take orders for that good."
		if (quantity < good.minimum_delivery())
			return "That good needs an order of at least [good.minimum_delivery()]."
	var/orders = 0
	for (var/obj/item/faction_work_order/O in contents)
		if (++orders >= WORK_ORDER_LIMIT)
			return "The board already holds [WORK_ORDER_LIMIT] orders."
	if (credit)
		return null
	var/obj/structure/closet/crate/faction_strongbox/B = work_orders_treasury()
	if (!B)
		return "The faction strongbox must be closed and on the same level as the board."
	if (!faction_work_coin_plan(B, denomination, quantity * pay))
		return "The strongbox does not hold [quantity * pay] [denomination] coins."
	return null

/// Returns the bounds a remote caller needs to build an order form.
/proc/faction_work_order_limits()
	return list("orders" = WORK_ORDER_LIMIT, "units" = WORK_ORDER_UNITS, "unit_pay" = WORK_ORDER_UNIT_COINS)

/obj/structure/noticeboard/proc/work_orders_post(mob/living/human/H, commodity, quantity, denomination, pay, urgent, remote = FALSE)
	if (work_orders_post_refusal(H, commodity, quantity, denomination, pay, remote))
		return FALSE
	var/credit = faction_work_pays_credit(denomination) // faction_credit.dm
	var/obj/structure/closet/crate/faction_strongbox/B = credit ? null : work_orders_treasury()
	var/list/reserve = credit ? list() : (B ? faction_work_coin_plan(B, denomination, quantity * pay) : null)
	if (!reserve)
		return FALSE
	work_order_busy = TRUE
	var/obj/item/faction_work_order/O = new(src)
	var/list/moved = faction_work_coin_move(reserve, O)
	if (moved.len != reserve.len)
		for (var/obj/item/C in moved)
			C.forceMove(B)
		qdel(O)
		work_order_busy = FALSE
		return FALSE
	O.order_id = ++work_order_serial
	O.commodity = commodity
	O.denomination = denomination
	O.remaining = quantity
	O.unit_pay = pay
	O.urgent = !!urgent
	O.order_kind = "delivery"
	O.posted_tick = noticeboard_tick() // notice_board_sections.dm
	O.poster_owner = H.persistence_owner_ckey
	O.poster_name = H.real_name
	work_order_busy = FALSE
	map.treasury_log(work_order_faction, credit ? "[H.real_name] promised [quantity * pay] credits for work order #[O.order_id]." : "[H.real_name] reserved [quantity * pay] [denomination] coins for work order #[O.order_id].")
	return TRUE

/obj/structure/noticeboard/proc/work_orders_cancel(mob/living/human/H, id, remote = FALSE)
	if (work_order_busy || persistence_admission_blocked())
		return FALSE
	var/obj/item/faction_work_order/O = work_order_find(id)
	if (!O)
		return FALSE
	if (faction_work_order_is_haul(O))
		if (!(remote ? work_orders_remote_officer(H) : noticeboard_officer(H)))
			return FALSE
		var/haul_name = O.stockpile_name
		qdel(O) // hauling orders never reserved coins
		map.treasury_log(work_order_faction, "[H.real_name] cancelled hauling order #[id] for the [haul_name] stockpile.")
		return TRUE
	if (!(remote ? work_orders_remote_officer(H) : work_orders_officer(H)))
		return FALSE
	if (faction_work_pays_credit(O.denomination))
		qdel(O) // nothing was reserved, so nothing goes back
		map.treasury_log(work_order_faction, "[H.real_name] cancelled credit work order #[id].")
		return TRUE
	var/obj/structure/closet/crate/faction_strongbox/B = work_orders_treasury()
	if (!B)
		return FALSE
	var/list/reserve = faction_work_coin_plan(O, O.denomination, O.remaining * O.unit_pay)
	if (!reserve)
		return FALSE
	work_order_busy = TRUE
	var/list/moved = faction_work_coin_move(reserve, B)
	if (moved.len != reserve.len)
		for (var/obj/item/C in moved)
			C.forceMove(O)
		work_order_busy = FALSE
		return FALSE
	qdel(O)
	work_order_busy = FALSE
	map.treasury_log(work_order_faction, "[H.real_name] cancelled work order #[id] and returned its unused coins.")
	return TRUE

/obj/structure/noticeboard/proc/work_order_delivery_space()
	var/stacks = 0
	for (var/obj/item/faction_work_delivery/D in contents)
		if (++stacks >= WORK_ORDER_DELIVERY_STACKS)
			return FALSE
	return TRUE

/obj/structure/noticeboard/proc/work_order_move_goods(mob/living/human/H, obj/item/I, obj/item/faction_work_delivery/D, count, held, commodity)
	if (count == held)
		return H.transfer_held_item_to(I, D)
	var/obj/item/stack/S = I
	if (!istype(S) || S.amount != held)
		return FALSE // Vessels and singly counted goods must travel whole.
	var/obj/item/stack/part = S.split(count)
	if (!part)
		return FALSE
	if (faction_work_item_units(part, commodity) != count || !part.forceMove(D))
		S.amount += part.amount
		qdel(part)
		S.update_icon()
		S.update_strings()
		return FALSE
	S.update_icon()
	S.update_strings()
	part.update_icon()
	part.update_strings()
	return TRUE

/// Turns in held goods. Optionally records the coins paid into the worker's hands. Returns the units accepted, or zero.
/obj/structure/noticeboard/proc/work_orders_deliver(mob/living/human/H, id, obj/item/I, list/held_payment)
	if (work_order_busy || persistence_admission_blocked() || !work_orders_member(H) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I) || !work_order_delivery_space())
		return 0
	var/obj/item/faction_work_order/O = work_order_find(id)
	if (!O || faction_work_order_is_haul(O))
		return 0
	var/held = faction_work_item_units(I, O.commodity)
	var/count = min(held, O.remaining)
	if (count < 1 || O.unit_pay < 1 || O.unit_pay > WORK_ORDER_UNIT_COINS)
		return 0
	if (count < held && !istype(I, /obj/item/stack))
		return 0 // Reject an oversized vessel before moving the escrow.
	if (count < O.remaining && !istype(I, /obj/item/stack))
		var/datum/research_work_good/good = faction_research_order_good(O.commodity)
		if (good && O.remaining - count < good.minimum_delivery())
			return 0 // Leave a quantity that an eligible sample can still fill.
	var/credit = faction_work_pays_credit(O.denomination)
	var/pay = O.unit_pay
	if (credit && credit_book_full())
		return 0
	var/list/reserve = credit ? list() : faction_work_coin_plan(O, O.denomination, count * O.unit_pay)
	if (!reserve)
		return 0
	var/turf/pickup = get_turf(H)
	work_order_busy = TRUE
	// Secure payment before accepting goods. This packet is never saved mid-transaction.
	var/obj/item/faction_work_order/payout = new(src)
	var/list/moved = faction_work_coin_move(reserve, payout)
	var/obj/item/faction_work_delivery/D = new(src)
	if (moved.len != reserve.len || !work_order_move_goods(H, I, D, count, held, O.commodity))
		for (var/obj/item/C in moved)
			C.forceMove(O)
		qdel(payout)
		qdel(D)
		work_order_busy = FALSE
		return 0
	O.remaining -= count
	if (!O.remaining)
		discord_notice_order_filled(O, work_order_faction) // discord_notices.dm
		qdel(O)
	if (credit)
		var/obj/item/tally_stick/stick = credit_cut(H, count * pay, "work order #[id], [count] delivered by [H.real_name]")
		if (stick && held_payment)
			held_payment += stick
	for (var/obj/item/stack/money/C in moved)
		if (!H.put_in_hands(C))
			C.forceMove(pickup)
		else if (held_payment)
			held_payment += C
	qdel(payout)
	work_order_busy = FALSE
	map.treasury_log(work_order_faction, "[H.real_name] delivered [count] units to work order #[id].")
	return count

/obj/structure/noticeboard/proc/work_orders_collect(mob/living/human/H)
	if (work_order_busy || persistence_admission_blocked() || !work_orders_officer(H) || !H.has_empty_hand())
		return FALSE
	for (var/obj/item/faction_work_delivery/D in contents)
		var/obj/item/I = D.contents.len == 1 ? D.contents[1] : null
		if (!I)
			continue
		H.put_in_hands(I)
		if (QDELETED(I) || I.loc != D)
			qdel(D)
			return TRUE
		return FALSE
	return FALSE

/// Returns why hauling orders cannot be posted now, or null when they can.
/obj/structure/noticeboard/proc/work_orders_post_hauling_refusal(mob/living/human/H, remote = FALSE)
	if (work_order_busy)
		return "The board is busy with another order. Try again in a moment."
	if (persistence_admission_blocked())
		return "This land is saving or closing. Try again later."
	var/allowed = remote ? work_orders_remote_officer(H) : noticeboard_officer(H)
	if (!allowed)
		return "Only the faction leader or an officer with works, treasury or registry power can post hauling orders."
	if (!length(work_order_faction))
		return "This is not a faction work board."
	return null

/// Returns the open hauling order for stockpile_name on this board, or null.
/obj/structure/noticeboard/proc/work_orders_haul_order_for(stockpile_name)
	for (var/obj/item/faction_work_order/O in contents)
		if (!QDELETED(O) && O.remaining > 0 && faction_work_order_is_haul(O) && O.stockpile_name == stockpile_name)
			return O
	return null

/// Posts unpaid hauling orders for this faction's stockpiles on the board's level. Returns how many were posted.
/obj/structure/noticeboard/proc/work_orders_post_hauling(mob/living/human/H, remote = FALSE)
	if (work_orders_post_hauling_refusal(H, remote))
		return 0
	if (!isturf(loc) || !map)
		return 0
	map.faction_stockpiles_ensure_drawn(work_order_faction)
	var/list/loose = map.faction_stockpile_loose_goods(work_order_faction, loc.z)
	if (!length(loose))
		return 0
	var/list/stockpiles = map.faction_stockpile_records(work_order_faction)
	var/orders = 0
	for (var/obj/item/faction_work_order/O in contents)
		if (!QDELETED(O))
			orders++
	var/posted = 0
	for (var/datum/faction_stockpile/S in stockpiles)
		if (S.z != loc.z || work_orders_haul_order_for(S.name))
			continue
		var/amount = 0
		if (S.kind == "anything")
			for (var/kind in loose)
				amount += loose[kind]
		else
			amount = loose[S.kind] || 0
		if (amount < faction_stockpile_haul_minimum())
			continue
		if (orders >= WORK_ORDER_LIMIT)
			break
		work_order_busy = TRUE
		var/obj/item/faction_work_order/O = new(src)
		O.order_id = ++work_order_serial
		O.order_kind = "haul"
		O.commodity = S.kind
		O.denomination = "haul"
		O.remaining = amount
		O.unit_pay = 0
		O.urgent = FALSE
		O.stockpile_name = S.name
		O.posted_tick = noticeboard_tick()
		O.poster_owner = H.persistence_owner_ckey
		O.poster_name = H.real_name
		work_order_busy = FALSE
		orders++
		posted++
		map.treasury_log(work_order_faction, "[H.real_name] posted hauling order #[O.order_id] for the [S.name] stockpile.")
		if (S.kind == "anything")
			loose = list()
		else
			loose -= S.kind
	return posted

/// Records goods set down in a stockpile against its open hauling order. Returns units counted.
/obj/structure/noticeboard/proc/work_orders_haul_deliver(mob/living/human/H, obj/item/I, stockpile_name)
	if (persistence_admission_blocked() || !istype(H) || QDELETED(H) || H.stat == DEAD || !istext(stockpile_name) || !length(work_order_faction) || H.civilization != work_order_faction || !(work_order_faction in map?.custom_civs))
		return 0
	if (!istype(I) || QDELETED(I) || !isturf(I.loc) || faction_stockpile_item_blocked(I))
		return 0
	var/datum/faction_stockpile/S = map.faction_stockpile_named(work_order_faction, stockpile_name)
	if (!S || !S.contains(I.loc) || !S.takes(I))
		return 0
	var/obj/item/faction_work_order/O = work_orders_haul_order_for(stockpile_name)
	if (!O)
		return 0
	var/units = min(faction_stockpile_item_units(I), O.remaining)
	if (units < 1)
		return 0
	O.remaining -= units
	if (O.remaining <= 0)
		var/id = O.order_id
		discord_notice_order_filled(O, work_order_faction) // discord_notices.dm
		qdel(O)
		map.treasury_log(work_order_faction, "[H.real_name] finished hauling order #[id] for the [stockpile_name] stockpile.")
	return units

/// Cancels open hauling orders for a removed stockpile.
/obj/structure/noticeboard/proc/work_orders_cancel_haul_stockpile(stockpile_name)
	if (!istext(stockpile_name))
		return
	for (var/obj/item/faction_work_order/O in contents.Copy())
		if (!QDELETED(O) && faction_work_order_is_haul(O) && O.stockpile_name == stockpile_name)
			qdel(O)

/// Returns the shown pay of an order row: coin by its metal, credit in tally sticks, or unpaid hauling.
/proc/faction_work_pay_text(list/row)
	if (row["kind"] == "haul" || row["coin"] == "haul")
		return "unpaid hauling"
	if (faction_work_pays_credit(row["coin"]))
		return "[row["pay"]] credit(s) per unit, paid in tally sticks"
	return "[row["pay"]] [row["coin"]] coin(s) per unit"

/obj/structure/noticeboard/proc/work_orders_panel(mob/living/human/H)
	if (work_orders_can_designate(H))
		return panel_section("Faction work orders", buttons = list(panel_button("Designate as faction work board", "work_designate")))
	var/list/orders = work_orders_read(H)
	if (!islist(orders))
		return null
	var/manager = work_orders_officer(H)
	var/haul_manager = map.faction_stockpile_manager(H)
	var/list/labels = faction_work_commodities()
	var/list/items = list()
	for (var/list/row in orders)
		var/id = row["id"]
		var/haul = row["kind"] == "haul"
		var/list/buttons = list()
		if (!haul)
			buttons += list(panel_button("Deliver held goods", "work_deliver", id))
		if (manager || (haul && haul_manager))
			buttons += list(panel_button(haul ? "Cancel" : "Cancel and refund", "work_cancel", id))
		var/title = faction_work_order_name(row)
		var/detail = haul ? "[row["remaining"]] units left, [faction_work_pay_text(row)]" : "[row["remaining"]] wanted, [faction_work_pay_text(row)]"
		items += list(panel_item(title, detail, buttons))
	var/list/forms
	var/list/controls
	if (manager)
		var/list/goods = list()
		for (var/id in labels)
			goods += list(panel_option(id, labels[id]))
		var/list/coins = list()
		var/list/currencies = faction_work_currencies()
		for (var/id in currencies)
			coins += list(panel_option(id, currencies[id]))
		var/list/terms = list(
			panel_field("quantity", "Quantity (1-100)", 1),
			panel_field("denomination", "Payment", "copper", "choice", coins),
			panel_field("pay", "Pay per unit (1-50)", 1),
			panel_field("priority", "Priority", "normal", "choice", list(panel_option("normal", "Normal"), panel_option("urgent", "Urgent"))))
		forms = list(
			panel_form("Post a funded order", "work_post", 1, list(panel_field("commodity", "Item", "logs", "choice", goods)) + terms, "Reserve coins and post"),
			panel_form("Post a research order", "work_research_post", 1, list(panel_field("commodity", "Research good name", "", "text")) + terms, "Find good and post"))
		controls = list(panel_button("Collect one delivery", "work_collect"))
	return panel_section("[work_order_faction] work orders", items = items, buttons = controls, forms = forms, empty = "There are no open work orders.")

#undef WORK_ORDER_LIMIT
#undef WORK_ORDER_UNITS
#undef WORK_ORDER_UNIT_COINS
#undef WORK_ORDER_DELIVERY_STACKS
