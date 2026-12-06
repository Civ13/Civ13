// Discord bridge: the Civilizationbot reads and posts faction work orders for a
// verified player (docs/agent-control.md, "discord_bridge"). The bot names the
// player by Discord user ID; the game acts only through that account's own
// characters in this land, and only through the work board's own procs, so the
// board, its escrow and the delivered goods stay physical. Collecting goods
// stays in game. Nothing here moves, wakes, spawns or travels a body.

/// Returns the accounts of Discord user id: its account key and every ckey verified to it.
/proc/agent_discord_accounts(id)
	var/list/accounts = list()
	if (!is_discord_id(id))
		return accounts
	accounts += "d:[id]"
	if (!agent_player_links_current())
		return accounts
	for (var/key in approved_discord_ids)
		if (approved_discord_ids[key] == id && agent_player_discord_link(key) == id)
			accounts |= key
	return accounts

/// Returns slot -> human for the living characters of Discord user id in this land.
/proc/agent_discord_characters(id)
	var/list/found = list()
	var/list/owners = list()
	for (var/account in agent_discord_accounts(id))
		for (var/slot in 1 to character_slots_max)
			var/owner = owner_key_for(account, slot)
			if (owner)
				owners[owner] = slot
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !isturf(H.loc) || !istext(H.persistence_owner_ckey))
			continue
		var/slot = owners[H.persistence_owner_ckey]
		if (slot && !found["[slot]"])
			found["[slot]"] = H
	return found

/// Returns the Discord ID from an agent request, or fails the request.
/proc/agent_discord_request_id(list/req)
	var/id = req["discord"]
	if (!is_discord_id(id))
		agent_fail("invalid_args", "discord must be a Discord user ID")
	return id

/// Returns the character in slot of Discord user id with a work board here, or fails.
/proc/agent_discord_order_character(id, slot)
	slot = text2num("[slot]")
	if (!isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max)
		agent_fail("invalid_args", "slot must be a character slot number")
	var/list/characters = agent_discord_characters(id)
	var/mob/living/human/H = characters["[slot]"]
	if (!H)
		agent_fail("not_found", "That character is not living in this land.")
	return H

/// Returns the work board of H's faction in this land, or fails.
/proc/agent_discord_order_board(mob/living/human/H)
	var/obj/structure/noticeboard/B = faction_work_board(H.civilization)
	if (!B || !B.work_orders_remote_member(H))
		agent_fail("not_found", "Your faction has no work board in this land.")
	return B

/// Agent action: the account's characters here, their faction's board and its open orders.
/datum/agent_control/proc/act_orders_list(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/list/rows = list()
	var/list/characters = agent_discord_characters(id)
	for (var/slot in characters)
		var/mob/living/human/H = characters[slot]
		var/list/row = list("slot" = text2num(slot), "name" = H.real_name, "faction" = null, "board" = FALSE, "officer" = FALSE, "orders" = list())
		if (map && (H.civilization in map.custom_civs))
			row["faction"] = H.civilization
			var/obj/structure/noticeboard/B = faction_work_board(H.civilization)
			var/list/orders = B?.work_orders_read(H, TRUE)
			if (islist(orders))
				row["board"] = TRUE
				row["orders"] = orders
				row["officer"] = B.work_orders_remote_officer(H)
				if (row["officer"])
					row["treasury"] = B.work_orders_treasury() ? "ready" : "unavailable"
		rows += list(row)
	audit_read(A, "orders_list", "[rows.len] character(s)")
	return list(
		"characters" = rows,
		"commodities" = faction_work_commodities(),
		"currencies" = faction_work_currencies(),
		"limits" = faction_work_order_limits(),
	)

/// Agent action: posts a funded order on the board as the account's officer.
/datum/agent_control/proc/act_orders_post(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/mob/living/human/H = agent_discord_order_character(id, req["slot"])
	var/obj/structure/noticeboard/B = agent_discord_order_board(H)
	var/commodity = istext(req["commodity"]) ? copytext(req["commodity"], 1, 65) : null
	var/denomination = istext(req["denomination"]) ? req["denomination"] : null
	var/quantity = text2num("[req["quantity"]]")
	var/pay = text2num("[req["pay"]]")
	var/urgent = req["urgent"] == TRUE || req["urgent"] == 1
	var/refusal = B.work_orders_post_refusal(H, commodity, quantity, denomination, pay, TRUE)
	if (refusal)
		agent_fail("refused", refusal)
	var/serial = B.work_order_serial
	if (!B.work_orders_post(H, commodity, quantity, denomination, pay, urgent, TRUE))
		agent_fail("refused", "The board refused the order.")
	audit(A, "orders_post", "[key_name(H)] posted [B.work_order_faction] order #[B.work_order_serial]: [quantity] [commodity] at [pay] [denomination]", FALSE)
	return list("id" = B.work_order_serial > serial ? B.work_order_serial : null, "orders" = B.work_orders_read(H, TRUE))

/// Agent action: cancels an order and returns its unused coins to the strongbox.
/datum/agent_control/proc/act_orders_cancel(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/mob/living/human/H = agent_discord_order_character(id, req["slot"])
	var/obj/structure/noticeboard/B = agent_discord_order_board(H)
	var/order = text2num("[req["order"]]")
	if (!isnum(order) || order < 1 || order != round(order))
		agent_fail("invalid_args", "order must be an order number")
	if (!B.work_orders_remote_officer(H))
		agent_fail("refused", "Only the faction leader or an officer with treasury power can cancel orders.")
	if (!B.work_order_find(order))
		agent_fail("not_found", "That order is no longer open.")
	if (!faction_work_pays_credit(B.work_order_find(order).denomination) && !B.work_orders_treasury())
		agent_fail("refused", "The faction strongbox must be closed and on the same level as the board.")
	if (!B.work_orders_cancel(H, order, TRUE))
		agent_fail("refused", "The board could not cancel that order now. Try again in a moment.")
	audit(A, "orders_cancel", "[key_name(H)] cancelled [B.work_order_faction] order #[order]", FALSE)
	return list("orders" = B.work_orders_read(H, TRUE))
