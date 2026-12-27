// Admin help tickets (Val, 2026-12-19). An adminhelp or mentorhelp opens a
// ticket for the player, or adds to the one they already have open, and admin
// PMs in either direction join it. CivilizationBot keeps one private Discord
// thread per ticket and closes tickets from Discord. The tickets themselves are
// the shared core's (core/core/modules/discord/discord_tickets.dm); this file
// says who staff are and tells players and staff in game. The older ahelp relay
// keeps running beside them, so admin helps still reach Discord when the bot
// has no ticket channel.

/datum/discord_tickets/civ13

/datum/discord_tickets/civ13/round_id()
	return istext(game_id) && length(game_id) ? game_id : ..()

/datum/discord_tickets/civ13/staff_online()
	return webhook_staff_online()

/datum/discord_tickets/civ13/proc/player_online_here(account)
	var/as_ckey = ckey(account)
	if (!length(as_ckey))
		return FALSE
	for (var/client/C in clients)
		if (C.ckey == as_ckey)
			return TRUE
	return discord_play_mob_for_account(account) ? TRUE : FALSE

/datum/discord_tickets/civ13/notify_player(ckey, message)
	for (var/client/C in clients)
		if (C.ckey == ckey)
			to_chat(C, "<span class='notice'>[message]</span>")
			return
	var/mob/M = discord_play_mob_for_account(ckey)
	if (M)
		to_chat(M, "<span class='notice'>[message]</span>")

/datum/discord_tickets/civ13/close_from_discord(closer, account, how, ticket_id)
	var/clean_account = ckey(account)
	var/clean_id = trim(ticket_id)
	var/datum/discord_ticket/existing = length(clean_account) ? ticket_of(clean_account) : null
	var/closed = ..()
	if (closed)
		// If this ticket was opened here on behalf of a player in another region (e.g. via
		// relay-ahelp), relay the close so the player's actual region closes its mirror and notifies them.
		if (region_ooc_linked() && !player_online_here(clean_account))
			region_staff_relay_ticket_close(closer, clean_account, how, clean_id)
		return TRUE
	if (!region_ooc_linked() || !length(clean_account) || !length(clean_id))
		return FALSE
	// Never relay stale or already-closed buttons belonging to this world's own round.
	if (existing && (existing.id == clean_id || findtext(clean_id, "[round_id()]-") == 1))
		return FALSE
	return region_staff_relay_ticket_close(closer, clean_account, how, clean_id)

/// Applies a Discord ticket close relayed from the Discord region without re-relaying.
/datum/discord_tickets/civ13/proc/close_from_discord_remote(closer, account, how, ticket_id)
	closer = html_encode(trim(copytext_char(closer, 1, 46)))
	account = ckey(account)
	ticket_id = trim(ticket_id)
	how = lowertext(trim(how))
	if (how != "resolved" && how != "rejected")
		how = "closed"
	if (!length(closer) || !length(account) || !length(ticket_id))
		return FALSE
	var/datum/discord_ticket/T = ticket_of(account)
	if (T && T.state == "open" && (T.id == ticket_id || !webhook_enabled()))
		return close(account, "[closer] (Discord)", how, TRUE)
	if (!T && player_online_here(account))
		notify_player(account, "[closer] (Discord) marked your admin help as [how]. Ask for help again if you still need it.")
		return TRUE
	return FALSE

/datum/discord_tickets/civ13/notify_staff(message)
	message_admins(message)
	log_admin("TICKET: [message]")

/// Adds a line to the ticket of the player C, opening or reopening it when open is TRUE, and tells the bot. Returns the ticket or null.
/proc/ahelp_ticket_note(client/C, kind, author, text, from_staff = FALSE, open = TRUE)
	return istype(C) ? discord_tickets().note(C.ckey, C.key, kind, author, text, from_staff, open) : null

/// Admin verb: closes an open admin help. Mentors may close mentor helps only.
/client/proc/cmd_ticket_close()
	set category = "Admin"
	set name = "Close Admin Help"
	if (!holder)
		return
	var/full = (holder.rights & (R_ADMIN|R_MOD)) ? TRUE : FALSE
	var/list/choices = list()
	for (var/datum/discord_ticket/T in discord_tickets().open_tickets())
		if (!full && T.kind != "mhelp")
			continue
		choices["#[T.id] [T.key] ([T.kind == "mhelp" ? "mentor help" : "admin help"])"] = T.ckey
	if (!choices.len)
		to_chat(src, "There are no open admin helps.")
		return
	var/pick = input(src, "Which admin help?", "Close Admin Help") as null|anything in choices
	if (!pick || !holder)
		return
	var/how = input(src, "How did it end?", "Close Admin Help") as null|anything in list("resolved", "closed", "rejected")
	if (!how)
		return
	discord_tickets().close(choices[pick], key, how)
