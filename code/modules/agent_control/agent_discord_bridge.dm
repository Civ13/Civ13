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
	var/obj/item/faction_work_order/O = B.work_order_find(order)
	if (!O)
		agent_fail("not_found", "That order is no longer open.")
	if (faction_work_order_is_haul(O))
		if (!map.faction_power_standing(H, B.work_order_faction, "works") && !map.faction_power_standing(H, B.work_order_faction, "treasury") && !map.faction_power_standing(H, B.work_order_faction, "registry"))
			agent_fail("refused", "Only the faction leader or an officer with works, treasury or registry power can cancel hauling orders.")
	else
		if (!B.work_orders_remote_officer(H))
			agent_fail("refused", "Only the faction leader or an officer with treasury power can cancel orders.")
		if (!faction_work_pays_credit(O.denomination) && !B.work_orders_treasury())
			agent_fail("refused", "The faction strongbox must be closed and on the same level as the board.")
	if (!B.work_orders_cancel(H, order, TRUE))
		agent_fail("refused", "The board could not cancel that order now. Try again in a moment.")
	audit(A, "orders_cancel", "[key_name(H)] cancelled [B.work_order_faction] order #[order]", FALSE)
	return list("orders" = B.work_orders_read(H, TRUE))

// ---------------------------------------------------------------------------
// Letters between members of one faction (faction_letters.dm). The bot names
// the addressee by character name; the board finds them among its faction's
// members in this land. Owner keys never leave the game.

/// Agent action: the account's characters here, who they can write to, and letters waiting for them.
/datum/agent_control/proc/act_mail_list(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/list/rows = list()
	var/list/characters = agent_discord_characters(id)
	for (var/slot in characters)
		var/mob/living/human/H = characters[slot]
		var/list/row = list("slot" = text2num(slot), "name" = H.real_name, "faction" = null, "board" = FALSE, "members" = list(), "letters" = list(), "on_the_way" = 0)
		if (map && (H.civilization in map.custom_civs))
			row["faction"] = H.civilization
			var/obj/structure/noticeboard/B = faction_work_board(H.civilization)
			if (B && B.work_orders_remote_member(H))
				row["board"] = TRUE
				var/list/names = list()
				var/list/members = B.letters_members(H)
				for (var/owner in members)
					var/mob/living/human/M = members[owner]
					names |= M.real_name
					if (names.len >= 25)
						break
				row["members"] = sortList(names)
				var/list/letters = list()
				for (var/list/L in B.letters_for(H.persistence_owner_ckey))
					letters += list(list("id" = L["id"], "from" = L["from_name"], "text" = L["text"]))
				row["letters"] = letters
				row["on_the_way"] = B.letters_on_the_way(H.persistence_owner_ckey)
		rows += list(row)
	audit_read(A, "mail_list", "[rows.len] character(s)")
	return list("characters" = rows, "delay" = round(faction_letter_delay() / 600))

/// Agent action: sends a letter from the account's character to a fellow member.
/datum/agent_control/proc/act_mail_send(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/mob/living/human/H = agent_discord_order_character(id, req["slot"])
	var/obj/structure/noticeboard/B = agent_discord_order_board(H)
	var/name = istext(req["to"]) ? copytext(req["to"], 1, 81) : null
	var/text = istext(req["text"]) ? req["text"] : null
	var/refusal = B.letters_send_refusal(H, name, text)
	if (refusal)
		agent_fail("refused", refusal)
	var/list/letter = B.letters_send(H, name, text)
	if (!letter)
		agent_fail("refused", "The board could not take the letter now. Try again in a moment.")
	audit(A, "mail_send", "[key_name(H)] sent letter #[letter["id"]] to [letter["to_name"]] on the [B.work_order_faction] board", FALSE)
	return list("to" = letter["to_name"], "minutes" = round((letter["due"] - letter["sent"]) / 600))

// ---------------------------------------------------------------------------
// AI jobs for inactive characters. The request travels the same private
// transfer dispatch as the Characters window, so the character's home land
// checks custody, the account's single grant, the Discord link and the job's
// own rules. The owner does not need to be online. Nothing here wakes a land:
// a home that is asleep answers OFFLINE.

/// Returns the one ckey verified to Discord user id, or fails.
/proc/agent_discord_ai_account(id)
	var/list/keys = agent_discord_accounts(id) - "d:[id]"
	if (!keys.len)
		agent_fail("not_found", "No BYOND key is verified to this Discord account. Use Verify Discord in game first.")
	if (keys.len > 1)
		agent_fail("refused", "More than one BYOND key is verified to this Discord account. Use Characters in game.")
	return keys[1]

/// Discord job name -> the Characters dispatch action it sends.
/proc/agent_discord_ai_jobs()
	return list(
		"status" = "status",
		"reclaim" = "reclaim",
		"study" = "study_toolmaking",
		"faction_work" = "complete_work_orders",
		"wood" = "wood_orders",
		"resume" = "resume_workshop",
		"planks" = "queue_planks",
		"bricks" = "queue_work",
	)

/// Agent action: the account's character slots and whether this land can send AI jobs.
/datum/agent_control/proc/act_ai_slots(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/account = agent_discord_ai_account(id)
	var/list/state = character_slot_state(account, TRUE)
	var/list/names = state["names"]
	var/list/slots = list()
	for (var/slot in 1 to character_slots_max)
		if (!character_slot_open(state, slot))
			continue
		var/list/named = names["[slot]"]
		var/wait = character_slot_return_wait(state, slot)
		slots += list(list("slot" = slot, "name" = islist(named) ? named[1] : null, "active" = slot == state["active"], "return_wait" = isnum(wait) ? max(0, round(wait)) : 0))
	audit_read(A, "ai_slots", "[slots.len] slot(s)")
	return list(
		"slots" = slots,
		"jobs" = !inactive_slot_local_world() && !!transfer_bridge?.enabled(),
		"starts" = !inactive_slot_local_world() && !!inactive_slot_world_key() && !!agent_control.inactive_slot_controller(),
	)

/// Agent action: sends one AI job request for an inactive slot. Returns a job to poll with ai_result.
/datum/agent_control/proc/act_ai_request(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/list/jobs = agent_discord_ai_jobs()
	var/job = req["job"]
	if (!istext(job) || !(job in jobs))
		agent_fail("invalid_args", "job must be one of [jobs.Join(", ")]")
	var/action = jobs[job]
	var/slot = text2num("[req["slot"]]")
	if (!isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max)
		agent_fail("invalid_args", "slot must be a character slot number")
	var/account = agent_discord_ai_account(id)
	var/list/state = character_slot_state(account, TRUE)
	if (!character_slot_open(state, slot))
		agent_fail("refused", "That character slot is not unlocked.")
	if (slot == state["active"])
		agent_fail("refused", "That is the character you play now. AI jobs are for your other characters.")
	if (inactive_slot_local_world())
		agent_fail("refused", "Use Characters in game for AI jobs in this world.")
	var/remote = action in list("status", "reclaim")
	if (remote ? !transfer_bridge?.enabled() : !inactive_slot_world_key())
		agent_fail("refused", "This land cannot send AI job requests right now.")
	if (!remote)
		reload()
		var/refusal = agent_player_link_refusal(account, null, TRUE)
		if (refusal || !inactive_slot_controller())
			agent_fail("refused", refusal || "AI jobs are switched off on this server.")
	var/owner = owner_key_for(account, slot)
	var/list/command = list("id" = md5("discord-dispatch|[world.realtime]|[owner]|[rand(1, 1000000000)]"), "owner" = owner, "active" = owner_key_for(account, state["active"]), "action" = action, "selection" = state["selection"])
	if (action in list("wood_orders", "queue_planks", "queue_work"))
		var/quantity = text2num("[req["quantity"]]")
		if (action == "queue_work" ? !inactive_work_recipe_quantity("stone_bricks", quantity) : !inactive_work_quantity(quantity, 40))
			agent_fail("invalid_args", action == "queue_work" ? "Choose an even number of bricks from 2 to 40." : "Choose a whole number from 1 to 40.")
		command["quantity"] = quantity
		if (action == "queue_work")
			command["recipe"] = "stone_bricks"
	audit(A, "ai_request", "[account] slot [slot]: [job]", FALSE)
	return run_job(A, "ai:[job]", "global", /proc/agent_discord_ai_submit, list(command))

/// Sends command through the transfer dispatch and returns its state and a player message.
/proc/agent_discord_ai_submit(list/command)
	if (command["action"] == "reclaim" && agent_control.reclaim_inactive_slot(command["owner"]))
		return list("state" = "RECLAIMED", "message" = inactive_dispatch_message("RECLAIMED"))
	var/list/result = inactive_dispatch_submit_result(command)
	var/state = istext(result?["state"]) ? result["state"] : "UNCONFIRMED"
	return list("state" = state, "message" = istext(result?["detail"]) ? copytext(result["detail"], 1, 1001) : inactive_dispatch_message(state))

/// Agent action: the outcome of an ai_request job, once it has finished.
/datum/agent_control/proc/act_ai_result(datum/agent_identity/A, list/req)
	var/datum/agent_job/J = jobs["[req["job"]]"]
	if (!J || J.agent != A.name || copytext(J.label, 1, 4) != "ai:")
		agent_fail("not_found", "no such job")
	return act_job(A, req)
