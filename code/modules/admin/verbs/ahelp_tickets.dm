// Admin help tickets (Val, 2026-12-19). An adminhelp or mentorhelp opens a
// ticket for the player, or adds to the one they already have open, and admin
// PMs in either direction join it. Every change goes to CivilizationBot as a
// "ticket" webhook; the bot keeps one private Discord thread per ticket and
// closes tickets from Discord through SQL/discord2ticket.txt (world.dm).
// Tickets live in memory only. The older ahelp relay keeps running beside them,
// so admin helps still reach Discord when the bot has no ticket channel.
//
// A closed ticket reopens when its player writes again within
// AHELP_TICKET_REOPEN; an open ticket with no activity for AHELP_TICKET_IDLE
// closes the next time anyone looks it up, so nothing runs on a timer.

#define AHELP_TICKET_REOPEN (5 MINUTES)
#define AHELP_TICKET_IDLE (60 MINUTES)

/// ckey -> that player's latest /datum/ahelp_ticket. Lazy, like every new global (civ13-global-init-limit).
var/global/list/ahelp_tickets = null
/// Tickets opened this round; part of each ticket's id.
var/global/ahelp_ticket_count = 0

/datum/ahelp_ticket
	/// "<round>-<n>", unique per world for the round.
	var/id
	var/ckey
	var/key
	/// "ahelp" or "mhelp".
	var/kind = "ahelp"
	/// "open", "resolved", "closed", "rejected" or "expired".
	var/state = "open"
	/// world.time of the last line.
	var/last_activity = 0
	/// world.time it stopped being open.
	var/closed_at = 0
	var/closed_by

/datum/ahelp_ticket/New(ckey, key, kind)
	..()
	ahelp_ticket_count++
	id = "[(istext(game_id) && length(game_id)) ? game_id : "round"]-[ahelp_ticket_count]"
	src.ckey = ckey
	src.key = key
	src.kind = (kind == "mhelp") ? "mhelp" : "ahelp"
	last_activity = world.time

/// Returns ckey's ticket when it is open or closed recently enough to reopen, else null. An idle open ticket expires here.
/proc/ahelp_ticket_of(ckey)
	var/datum/ahelp_ticket/T = LAZYACCESS(ahelp_tickets, ckey)
	if (!T)
		return null
	if (T.state == "open")
		if (world.time - T.last_activity <= AHELP_TICKET_IDLE)
			return T
		T.state = "expired"
		T.closed_at = world.time
		T.closed_by = "nobody (no reply for an hour)"
		webhook_send_ticket("expired", T, "", "", TRUE)
		return null
	if (T.state != "expired" && world.time - T.closed_at <= AHELP_TICKET_REOPEN)
		return T
	return null

/// Adds a line to the ticket of the player C, opening or reopening it when open is TRUE, and tells the bot. Returns the ticket or null.
/proc/ahelp_ticket_note(client/C, kind, author, text, from_staff = FALSE, open = TRUE)
	if (!istype(C) || !C.ckey || !text)
		return null
	var/datum/ahelp_ticket/T = ahelp_ticket_of(C.ckey)
	var/event = "message"
	if (!T)
		if (!open)
			return null
		T = new /datum/ahelp_ticket(C.ckey, C.key, kind)
		LAZYSET(ahelp_tickets, C.ckey, T)
		event = "open"
	else if (T.state != "open")
		if (!open)
			return null
		T.state = "open"
		T.closed_at = 0
		T.closed_by = null
		event = "reopen"
	T.last_activity = world.time
	webhook_send_ticket(event, T, author, text, from_staff)
	return T

/// Closes ckey's open ticket as how ("resolved", "closed" or "rejected") on behalf of closer. Returns TRUE when a ticket closed.
/proc/ahelp_ticket_close(ckey, closer, how = "resolved", from_discord = FALSE)
	var/datum/ahelp_ticket/T = ahelp_ticket_of(ckey)
	if (!T || T.state != "open")
		return FALSE
	if (how != "resolved" && how != "rejected")
		how = "closed"
	T.state = how
	T.closed_at = world.time
	T.closed_by = closer
	for (var/client/C in clients)
		if (C.ckey == T.ckey)
			to_chat(C, "<span class='notice'>[closer] marked your admin help as [how]. Use Adminhelp again if you still need help.</span>")
	message_admins("[closer] marked [T.key]'s admin help #[T.id] as [how][from_discord ? " from Discord" : ""].")
	log_admin("TICKET: [closer] marked [T.key]'s admin help #[T.id] as [how][from_discord ? " (Discord)" : ""].")
	// Discord already knows what it did; only in-game closes go back to the bot.
	if (!from_discord)
		webhook_send_ticket(how, T, closer, "", TRUE)
	return TRUE

/// Sends one ticket event to the bot.
/proc/webhook_send_ticket(event, datum/ahelp_ticket/T, author, text, from_staff = FALSE)
	if (!T)
		return
	var/list/query = list(
		"event" = event,
		"id" = T.id,
		"kind" = T.kind,
		"ckey" = T.ckey,
		"key" = T.key,
		"author" = author,
		"from_staff" = from_staff ? TRUE : FALSE,
		"message" = text,
		"staff_online" = webhook_staff_online())
	webhook_add_region(query)
	webhook_send("ticket", query)

/// Admin verb: closes an open admin help. Mentors may close mentor helps only.
/client/proc/cmd_ticket_close()
	set category = "Admin"
	set name = "Close Admin Help"
	if (!holder)
		return
	var/full = (holder.rights & (R_ADMIN|R_MOD)) ? TRUE : FALSE
	var/list/choices = list()
	for (var/ck in ahelp_tickets)
		var/datum/ahelp_ticket/T = ahelp_ticket_of(ck)
		if (!T || T.state != "open")
			continue
		if (!full && T.kind != "mhelp")
			continue
		choices["#[T.id] [T.key] ([T.kind == "mhelp" ? "mentor help" : "admin help"])"] = ck
	if (!choices.len)
		to_chat(src, "There are no open admin helps.")
		return
	var/pick = input(src, "Which admin help?", "Close Admin Help") as null|anything in choices
	if (!pick || !holder)
		return
	var/how = input(src, "How did it end?", "Close Admin Help") as null|anything in list("resolved", "closed", "rejected")
	if (!how)
		return
	ahelp_ticket_close(choices[pick], key, how)

/// Reads Discord's ticket closes from the bot: lines of "closer:::ckey:::how:::id". Called from the messaging loop in world.dm.
/proc/ahelp_ticket_read_discord()
	var/F = file("SQL/discord2ticket.txt")
	if (!fexists(F))
		return
	for (var/line in splittext(file2text(F), "\n"))
		var/list/parts = splittext(line, ":::")
		if (parts.len != 4)
			continue
		var/closer = sanitize(copytext_char(parts[1], 1, 46), 0)
		var/ck = ckey(parts[2])
		var/how = lowertext(trim(parts[3]))
		if (!closer || !ck)
			continue
		// Only the ticket the button belongs to: a stale button never closes a newer ticket.
		var/datum/ahelp_ticket/T = ahelp_ticket_of(ck)
		if (!T || T.id != trim(parts[4]))
			continue
		ahelp_ticket_close(ck, "[closer] (Discord)", how, TRUE)
	fdel(F)

#undef AHELP_TICKET_REOPEN
#undef AHELP_TICKET_IDLE
