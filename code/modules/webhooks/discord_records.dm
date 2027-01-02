// What the Discord bot sends into the world. It appends lines to SQL/discord2<name>.txt; the
// messaging loop (world.dm) has the shared core read them (discord_bridge.dm), and each record
// with the right number of fields comes to its proc here. Tickets register their own
// (discord_tickets.dm), and Team OOC reads its file itself, since its lines have three or four
// fields (team_ooc.dm).
//
// Discord text is untrusted: it is escaped like in-game OOC, and cut to the same 45 and 1024
// characters.

/datum/discord_bridge/civ13/New()
	..()
	on_record("ooc", null, GLOBAL_PROC_REF(discord_record_ooc), 2)
	on_record("lobby", null, GLOBAL_PROC_REF(discord_record_lobby), 2)
	on_record("admin", null, GLOBAL_PROC_REF(discord_record_admin), 2)
	on_record("dm", null, GLOBAL_PROC_REF(discord_record_dm), 3)
	on_record("ban", null, GLOBAL_PROC_REF(discord_record_ban), 4)
	on_record("unban", null, GLOBAL_PROC_REF(discord_record_unban), 2)

/// Returns a Discord sender's name, cut and escaped.
/proc/discord_record_name(name)
	return sanitize(copytext_char(name, 1, 46), 0)

/// Returns a Discord message, cut and escaped.
/proc/discord_record_text(text)
	return sanitize(copytext_char(text, 1, 1025), 0)

/// Returns the ckey staff typed in Discord, without its spaces and underscores. A Discord account key keeps its colon.
/proc/discord_record_ckey(typed)
	return replacetext(replacetext(lowertext(typed), " ", ""), "_", "")

/// A line for OOC: sender, message.
/proc/discord_record_ooc(sender, text)
	sender = discord_record_name(sender)
	text = discord_record_text(text)
	if (!sender || !text)
		return
	discord_ooc_show(sender, text)
	// The bot writes this file for one world only; that world hands the line on (region_ooc.dm).
	if (region_ooc_outbound_discord(sender, text))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(region_ooc_tick)), 0)

/// A line for the join screen (lobby_relay.dm): sender, message.
/proc/discord_record_lobby(sender, text)
	sender = discord_record_name(sender)
	text = discord_record_text(text)
	if (sender && text)
		discord_lobby_show(sender, text)

/// A line for staff chat, shown to every admin like in-game ASAY (adminsay.dm): sender, message.
/proc/discord_record_admin(sender, text)
	var/raw = "[sender]:::[text]"
	sender = discord_record_name(sender)
	text = discord_record_text(text)
	if (!sender || !text)
		return
	admin_say_show(sender, text, "", "", TRUE)
	log_discord_asay(raw)
	// The bot writes this file for one world only; that world hands the line on (region_asay.dm).
	if (region_asay_outbound_discord(sender, text))
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(region_asay_tick)), 0)

/// Returns the mob of an active browser/Discord play session owned by account, or null.
/proc/discord_play_mob_for_account(account)
	if (!istext(account) || !length(account) || !agent_characters.len)
		return null
	var/lower = lowertext(account)
	var/as_ckey = ckey(account)
	for (var/mob/M in agent_characters)
		var/datum/agent_character/discord/play = discord_play_session(M)
		if (!play)
			continue
		var/owner_acct = owner_key_account(play.owner)
		if (istext(owner_acct) && length(owner_acct) && (lowertext(owner_acct) == lower || ckey(owner_acct) == as_ckey))
			return M
		var/discord_key = "d:[play.discord]"
		if (lowertext(discord_key) == lower || ckey(discord_key) == as_ckey)
			return M
		var/linked = discord_linked_ckey(play.discord)
		if (istext(linked) && length(linked) && (lowertext(linked) == lower || ckey(linked) == as_ckey))
			return M
	return null

/// Delivers a Discord admin PM to a local client or browser play session. Returns TRUE if delivered here.
/proc/discord_dm_deliver_local(sender, player, text, already_sanitized = FALSE)
	if (!istext(player) || !length(player) || !istext(text) || !length(text))
		return FALSE
	for (var/client/C in clients)
		if (C.ckey == player)
			if (!already_sanitized)
				cmd_admin_pm_fromdiscord(C, text, sender)
				return TRUE
			var/shown_sender = html_encode(sender)
			C.pm_sender = shown_sender
			if (C.adminhelped)
				to_chat(C, "<span class='pm'><span class='howto'><b>-- Click the Admins's name to reply --</b></span></span>\n")
				C.adminhelped = FALSE
			to_chat(C, "<span class='pm'><span class='in'>" + create_text_tag("pm_in", "", C) + " <b>\[Admin PM\]</b> <a href='?priv_msg_discord=\ref[shown_sender]'>[shown_sender] (discord)</span></a>: <span class='message'>[text]</span></span></span>")
			discord_adminpm_log(shown_sender, text, key_name(C), TRUE)
			if (C.is_preference_enabled(/datum/client_preference/holder/play_adminhelp_ping))
				to_chat(C, 'sound/effects/adminhelp.ogg')
			log_admin("FROM-DISCORD-PM: [shown_sender]->[key_name(C)]: [text]")
			for (var/client/X in admins)
				if (X.holder && (X.holder.rights & (R_ADMIN|R_MOD|R_MENTOR)))
					X.pm_sender = shown_sender
					to_chat(X, "<span class='pm'><span class='other'>" + create_text_tag("pm_other", "PM:", X) + " <span class='name'><a href='?priv_msg_discord=\ref[shown_sender]'>[shown_sender] (discord)</span></a> to <span class='name'>[key_name(C, X, FALSE)]</span>: <span class='message'>[text]</span></span></span>")
			return TRUE
	var/mob/M = discord_play_mob_for_account(player)
	if (M)
		var/shown_sender = already_sanitized ? html_encode(sender) : discord_record_name(sender)
		var/shown_text = already_sanitized ? text : discord_record_text(text)
		if (!shown_sender || !shown_text)
			return FALSE
		to_chat(M, "<span class='pm'><span class='in'><b>\[Admin PM\]</b> [shown_sender] (discord): <span class='message'>[shown_text]</span></span></span>")
		var/target_label = "[M.real_name] ([player])"
		discord_adminpm_log(shown_sender, shown_text, target_label, TRUE)
		log_admin("FROM-DISCORD-PM: [shown_sender]->[target_label]: [shown_text]")
		for (var/client/X in admins)
			if (X.holder && (X.holder.rights & (R_ADMIN|R_MOD|R_MENTOR)))
				X.pm_sender = shown_sender
				to_chat(X, "<span class='pm'><span class='other'>" + create_text_tag("pm_other", "PM:", X) + " <span class='name'><a href='?priv_msg_discord=\ref[shown_sender]'>[shown_sender] (discord)</span></a> to <span class='name'>[html_encode(target_label)]</span>: <span class='message'>[shown_text]</span></span></span>")
		return TRUE
	return FALSE

/// An admin PM: staff member, player, message. Relays to peer regions when the player is elsewhere.
/proc/discord_record_dm(sender, player, text)
	player = discord_record_ckey(player)
	if (!length(player) || !istext(text) || !length(text))
		return
	if (discord_dm_deliver_local(sender, player, text, FALSE))
		return
	if (region_ooc_linked())
		region_staff_relay_dm(sender, player, text)

/// A ban: staff member, player, duration, reason.
/proc/discord_record_ban(sender, player, duration, reason)
	player = discord_record_ckey(player)
	if (quickBan_discord(player, duration, reason, sender) == "successful.")
		discord_admin_ban(sender, player, duration, reason)

/// An unban: staff member, player.
/proc/discord_record_unban(sender, player)
	discord_admin_unban(sender, discord_record_ckey(player))

// ---------------------------------------------------------------------------
// Cross-region staff, ticket, notice and Team OOC relay over the asay ring
// (region_asay.dm dispatches rank prefix "relay-" here before ASAY display).

#define REGION_STAFF_RELAY_PREFIX "relay-"
#define REGION_STAFF_RELAY_MAX_JSON 6000

/proc/region_staff_relay_clean_name(name)
	return sanitize(copytext_char(name, 1, 46), 0, FALSE)

/proc/region_staff_relay_clean_json(list/data)
	var/payload = json_encode(data)
	if (!istext(payload) || !length(payload) || length(payload) > REGION_STAFF_RELAY_MAX_JSON)
		return null
	return replace_characters(payload, list("<" = " ", ">" = " "))

/// Relays an adminhelp from this region to staff in other regions (and to Discord via the Discord region when webhooks are off here).
/proc/region_staff_relay_ahelp(speaker_label, speaker_ckey, msg, from_staff = FALSE)
	if (!region_ooc_linked() || !istext(msg) || !length(msg))
		return FALSE
	var/clean_name = region_staff_relay_clean_name(speaker_label)
	if (!clean_name)
		clean_name = "Player"
	return region_asay_queue_system(clean_name, speaker_ckey, msg, from_staff ? "relay-ahelp-staff" : "relay-ahelp", webhook_enabled(), FALSE)

/// Queues one durable cross-region relay envelope without waking asleep targets.
/proc/region_staff_durable_enqueue(target_region, kind, name, account, msg, posted = TRUE, from_discord = FALSE)
	if (!transfer_bridge || !transfer_bridge.enabled() || !istext(target_region) || !length(target_region))
		return FALSE
	var/list/payload = list("name" = name, "ckey" = account, "message" = msg, "rank" = kind, "posted" = posted ? TRUE : FALSE, "discord" = from_discord ? TRUE : FALSE)
	return !isnull(transfer_bridge.inbox_send(target_region, kind, payload))

/// Enqueues a durable copy to asleep/offline peer regions (or a named target region).
/proc/region_staff_durable_broadcast(kind, name, account, msg, posted = TRUE, from_discord = FALSE, target_region = null)
	if (!region_ooc_linked() || !transfer_bridge || !transfer_bridge.enabled())
		return 0
	if (istext(target_region) && length(target_region) && target_region != shard_group.region)
		var/list/target_peer = shard_group.peers[target_region]
		if (islist(target_peer) && target_peer["state"] != "UP")
			return region_staff_durable_enqueue(target_region, kind, name, account, msg, posted, from_discord) ? 1 : 0
		return 0
	var/sent = 0
	for (var/peer_id in shard_group.order)
		if (peer_id == shard_group.region)
			continue
		var/list/peer = shard_group.peers[peer_id]
		if (islist(peer) && peer["state"] != "UP")
			if (region_staff_durable_enqueue(peer_id, kind, name, account, msg, posted, from_discord))
				sent++
	return sent

/// Relays a Discord admin PM to peer regions when the recipient is not online in the Discord region.
/proc/region_staff_relay_dm(sender, player, text)
	if (!region_ooc_linked() || !istext(player) || !length(player))
		return FALSE
	var/clean_sender = region_staff_relay_clean_name(sender)
	var/clean_text = discord_record_text(text)
	if (!clean_sender || !clean_text)
		return FALSE
	region_staff_durable_broadcast("relay-dm", clean_sender, player, clean_text, TRUE, TRUE)
	return region_asay_queue_system(clean_sender, player, clean_text, "relay-dm", TRUE, TRUE)

/// Relays a Discord ticket close to peer regions when the ticket lives in another region.
/proc/region_staff_relay_ticket_close(closer, account, how, ticket_id)
	if (!region_ooc_linked())
		return FALSE
	var/clean_closer = region_staff_relay_clean_name(closer)
	var/clean_account = ckey(account)
	var/clean_ticket = sanitize(trim(ticket_id), 64, FALSE)
	how = lowertext(trim(how))
	if (how != "resolved" && how != "rejected")
		how = "closed"
	if (!clean_closer || !length(clean_account) || !clean_ticket)
		return FALSE
	region_staff_durable_broadcast("relay-ticket-[how]", clean_closer, clean_account, clean_ticket, TRUE, TRUE)
	return region_asay_queue_system(clean_closer, clean_account, clean_ticket, "relay-ticket-[how]", TRUE, TRUE)

/// Relays an owner player_notice from a region without its own webhook to the Discord region.
/proc/region_staff_relay_notice(list/query)
	if (!region_ooc_linked() || !islist(query))
		return FALSE
	var/payload = region_staff_relay_clean_json(query)
	if (!payload)
		return FALSE
	var/kind = istext(query["kind"]) && length(query["kind"]) ? query["kind"] : "notice"
	var/account = istext(query["ckey"]) && length(query["ckey"]) ? query["ckey"] : "-"
	var/discord_reg = shard_group.discord_region()
	if (istext(discord_reg) && length(discord_reg) && discord_reg != shard_group.region)
		region_staff_durable_broadcast("relay-notice", kind, account, payload, FALSE, FALSE, discord_reg)
	return region_asay_queue_system(kind, account, payload, "relay-notice", FALSE, FALSE)

/// Relays an inbound launcher Team OOC line to peer regions when the sender is not online here.
/proc/region_staff_relay_tooc_in(sender_ckey, team, text)
	if (!region_ooc_linked() || !istext(sender_ckey) || !length(sender_ckey) || !istext(team) || !length(team) || !istext(text) || !length(text))
		return FALSE
	var/clean_team = sanitize(copytext_char(team, 1, 64), 0, FALSE)
	if (!clean_team)
		return FALSE
	region_staff_durable_broadcast("relay-tooc-in", clean_team, sender_ckey, text, TRUE, TRUE)
	return region_asay_queue_system(clean_team, sender_ckey, text, "relay-tooc-in", TRUE, TRUE)

/// Relays a bot Team OOC notice to peer regions.
/proc/region_staff_relay_tooc_notice(team, message)
	if (!region_ooc_linked() || !istext(team) || !length(team) || !istext(message) || !length(message))
		return FALSE
	var/clean_team = sanitize(copytext_char(team, 1, 64), 0, FALSE)
	var/clean_text = sanitize(copytext_char(message, 1, 1025), 0, FALSE)
	if (!clean_team || !clean_text)
		return FALSE
	region_staff_durable_broadcast("relay-tooc-notice", clean_team, "discord", clean_text, TRUE, TRUE)
	return region_asay_queue_system(clean_team, "discord", clean_text, "relay-tooc-notice", TRUE, TRUE)

/// Relays an outbound Team OOC line from a non-webhook region to the Discord region.
/proc/region_staff_relay_tooc_out(ckey, key, team, message)
	if (!region_ooc_linked() || !istext(team) || !length(team) || !istext(message) || !length(message))
		return FALSE
	var/list/data = list("team" = team, "message" = message)
	webhook_add_region(data)
	var/payload = region_staff_relay_clean_json(data)
	if (!payload)
		return FALSE
	var/clean_key = region_staff_relay_clean_name(key) || ckey
	var/discord_reg = shard_group.discord_region()
	if (istext(discord_reg) && length(discord_reg) && discord_reg != shard_group.region)
		region_staff_durable_broadcast("relay-tooc-out", clean_key, ckey, payload, FALSE, FALSE, discord_reg)
	return region_asay_queue_system(clean_key, ckey, payload, "relay-tooc-out", FALSE, FALSE)

/proc/region_staff_relay_envelope(list/envelope)
	var/rank = envelope["rank"]
	return istext(rank) && findtext(rank, REGION_STAFF_RELAY_PREFIX) == 1

/// Handles a tagged relay envelope received on the admin chat ring (source and markup already checked).
/proc/region_staff_relay_receive(list/envelope, source)
	var/rank = envelope["rank"]
	var/msg = envelope["message"]
	var/name = envelope["name"]
	var/account = envelope["ckey"]
	if (rank == "relay-ahelp" || rank == "relay-ahelp-staff")
		var/region_name = html_encode(region_ooc_region_name(source))
		var/speaker = html_encode(name)
		var/from_staff = (rank == "relay-ahelp-staff")
		log_admin("HELP: \[[region_name]\] [speaker]: [msg]")
		if (!envelope["posted"] && shard_group.region == shard_group.discord_region())
			discord_ahelp_log("\[[region_name]\] [speaker]", msg, from_staff)
			if (istext(account) && length(account) && account != "-")
				discord_tickets().note(account, speaker, "ahelp", speaker, "\[[region_name]\] [msg]", from_staff, TRUE)
		var/staff_msg = "<span class = 'notice'><b><font color=red>Request for Help:</font> <small>\[[region_name]\]</small> [speaker]:</b> [msg]</span>"
		var/shown = 0
		for (var/client/X in admins)
			if (X.holder && ((R_ADMIN|R_MOD|R_MENTOR) & X.holder.rights))
				if (X.is_preference_enabled(/datum/client_preference/holder/play_adminhelp_ping))
					X << 'sound/effects/adminhelp.ogg'
				to_chat(X, CHAT_TYPED(CHAT_ADMIN, staff_msg))
				shown++
		return shown
	if (rank == "relay-dm")
		return discord_dm_deliver_local(name, account, msg, TRUE)
	if (rank == "relay-ticket-resolved" || rank == "relay-ticket-closed" || rank == "relay-ticket-rejected")
		var/how = copytext(rank, 14)
		var/datum/discord_tickets/civ13/desk = discord_tickets()
		return istype(desk) ? desk.close_from_discord_remote(name, account, how, msg) : FALSE
	if (rank == "relay-notice")
		if (shard_group.region != shard_group.discord_region() || !webhook_enabled())
			return FALSE
		var/list/query = null
		try
			query = json_decode(msg)
		catch
			query = null
		if (!islist(query) || !istext(query["ckey"]) || !istext(query["kind"]) || !istext(query["text"]))
			return FALSE
		webhook_send("player_notice", query)
		return TRUE
	if (rank == "relay-tooc-in")
		return team_ooc_deliver_discord_local(account, name, msg, TRUE)
	if (rank == "relay-tooc-notice")
		return team_ooc_notice(name, msg)
	if (rank == "relay-tooc-out")
		if (shard_group.region != shard_group.discord_region() || !webhook_enabled())
			return FALSE
		var/list/payload = null
		try
			payload = json_decode(msg)
		catch
			payload = null
		if (!islist(payload) || !istext(payload["team"]) || !istext(payload["message"]))
			return FALSE
		var/list/query = list("ckey" = account, "key" = name, "team" = payload["team"], "message" = payload["message"])
		if (istext(payload["region"]) && length(payload["region"]))
			query["region"] = payload["region"]
		if (istext(payload["region_name"]) && length(payload["region_name"]))
			query["region_name"] = payload["region_name"]
		webhook_send("teammessage", query)
		return TRUE
	return FALSE

#undef REGION_STAFF_RELAY_PREFIX
#undef REGION_STAFF_RELAY_MAX_JSON
