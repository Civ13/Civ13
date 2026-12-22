// Requests that wait for approval on a faction's work board, and Discord
// (docs/agent-control.md, "discord_bridge"). A plan or order proposed by a member
// without the "plans" power waits for the leader or an officer who has it
// (game/mob/groups/faction_plans.dm). They hear of it in chat while they play,
// and on Discord, if they turned that notice on, while they are away. From
// Discord they can approve it or take it down, with the standing they have on
// the board: the leader, or a house appointed to such an office. A seal counts
// only in the hand of somebody there.

#define DISCORD_REQUESTS_SHOWN 25
#define DISCORD_REQUEST_TEXT 400

/// The short name Discord knows a plan by. Plan ids hold player keys, which never leave the game.
/proc/faction_plan_ticket(list/row)
	return copytext(md5("[row["id"]]"), 1, 9)

/// Tells whoever may approve the faction's proposed plan row that it waits for them.
/obj/map_metadata/proc/announce_faction_plan(faction, list/row)
	if (row["status"] != "proposed")
		return
	var/text = "[row["by"]] proposes a plan for [faction]: [row["name"]].[row["auto"] ? " [row["auto"]]" : ""]"
	var/list/told = list()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !faction_power_standing(H, faction, "plans"))
			continue
		if (H.client)
			to_chat(H, SPAN_NOTICE("[text] Approve it or take it down at the work board."))
			continue
		var/account = discord_notice_account(H.persistence_owner_ckey)
		if (!account || told[account])
			continue
		told[account] = TRUE
		discord_notice(H.persistence_owner_ckey, "plan_waiting", "[text] It waits for your approval.", H.real_name, list("plan" = faction_plan_ticket(row)))

/// TRUE when H, there or not, may approve the plans on board B.
/proc/agent_discord_plans_officer(mob/living/human/H, obj/structure/noticeboard/B)
	return B.work_orders_remote_member(H) && map.faction_power_standing(H, B.work_order_faction, "plans")

/// Agent action: the account's characters here, and what waits for the approval of those who may give it.
/datum/agent_control/proc/act_plans_list(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/list/rows = list()
	var/list/characters = agent_discord_characters(id)
	for (var/slot in characters)
		var/mob/living/human/H = characters[slot]
		var/list/answer = list("slot" = text2num(slot), "name" = H.real_name, "faction" = null, "board" = FALSE, "officer" = FALSE, "requests" = list(), "more" = 0)
		if (map && (H.civilization in map.custom_civs))
			answer["faction"] = H.civilization
			var/obj/structure/noticeboard/B = faction_work_board(H.civilization)
			if (B && B.work_orders_remote_member(H))
				answer["board"] = TRUE
				answer["officer"] = !!agent_discord_plans_officer(H, B)
			if (answer["officer"])
				var/list/requests = list()
				for (var/list/row in map.faction_plans(H.civilization))
					if (row["status"] != "proposed")
						continue
					if (requests.len >= DISCORD_REQUESTS_SHOWN)
						answer["more"]++
						continue
					requests += list(list("id" = faction_plan_ticket(row), "name" = row["name"], "what" = faction_plan_sheet_name(row), "wanted" = row["wanted"], "text" = copytext_char(faction_plan_text(row), 1, DISCORD_REQUEST_TEXT + 1)))
				answer["requests"] = requests
		rows += list(answer)
	audit_read(A, "plans_list", "[rows.len] character(s)")
	return list("characters" = rows)

/// Agent action: approves a request on the board, or takes it down, as the account's leader or officer.
/datum/agent_control/proc/act_plans_answer(datum/agent_identity/A, list/req)
	var/id = agent_discord_request_id(req)
	var/mob/living/human/H = agent_discord_order_character(id, req["slot"])
	var/obj/structure/noticeboard/B = agent_discord_order_board(H)
	var/answer = req["answer"]
	if (!(answer in list("approve", "decline")))
		agent_fail("invalid_args", "answer must be approve or decline")
	if (!agent_discord_plans_officer(H, B))
		agent_fail("refused", "Only the faction leader or an officer who keeps the plans can answer requests.")
	if (persistence_admission_blocked())
		agent_fail("refused", "This land is saving or closing. Try again later.")
	var/faction = B.work_order_faction
	var/list/found = null
	for (var/list/row in map.faction_plans(faction))
		if (faction_plan_ticket(row) == req["plan"])
			found = row
			break
	if (!found)
		agent_fail("not_found", "That request is no longer on the board.")
	if (found["status"] != "proposed")
		agent_fail("refused", "That request was already approved.")
	var/name = found["name"]
	if (answer == "approve")
		map.open_faction_plan(faction, found)
	else
		map.remove_faction_plan(faction, found)
	audit(A, "plans_answer", "[key_name(H)] [answer == "approve" ? "approved" : "took down"] [name] on the [faction] board", FALSE)
	return list("name" = name, "answer" = answer)

#undef DISCORD_REQUESTS_SHOWN
#undef DISCORD_REQUEST_TEXT
