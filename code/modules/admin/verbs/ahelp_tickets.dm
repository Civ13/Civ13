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

/datum/discord_tickets/civ13/notify_player(ckey, message)
	for (var/client/C in clients)
		if (C.ckey == ckey)
			to_chat(C, "<span class='notice'>[message]</span>")
			return
	var/mob/M = discord_play_mob_for_account(ckey)
	if (M)
		to_chat(M, "<span class='notice'>[message]</span>")

/datum/discord_tickets/civ13/close_from_discord(closer, account, how, ticket_id)
	if (..())
		return TRUE
	if (region_ooc_linked())
		return region_staff_relay_ticket_close(closer, account, how, ticket_id)
	return FALSE

/// Applies a Discord ticket close relayed from the Discord region without re-relaying.
/datum/discord_tickets/civ13/proc/close_from_discord_remote(closer, account, how, ticket_id)
	closer = html_encode(trim(copytext_char(closer, 1, 46)))
	account = ckey(account)
	if (!length(closer) || !length(account))
		return FALSE
	var/datum/discord_ticket/T = ticket_of(account)
	if (!T || T.id != trim(ticket_id))
		return FALSE
	return close(account, "[closer] (Discord)", lowertext(trim(how)), TRUE)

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
