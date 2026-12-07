// Letters between faction members (Val, 2026-12-07, Discord gameplay plan):
// a member writes to a fellow member of the same faction by name from
// Discord (/civ mail, agent_discord_bridge.dm). The letter travels for a while
// that depends on the land's era, then waits at the faction's work board for
// its addressee. Only the addressee collects it, as a sealed envelope with the
// letter inside, using "Collect letters" on the board. Replies go the same way.
//
// Letters never leave the faction or the land, never reach a stranger and
// never move goods or coin. They are kept on the board as plain text, so they
// save with it, and they do not take one of its five pinned spots.

#define FACTION_LETTER_TEXT 1000 // characters in one letter
#define FACTION_LETTERS_BOARD_MAX 60 // letters on one board, waiting and on the way
#define FACTION_LETTERS_WAITING_MAX 10 // letters waiting for one addressee
#define FACTION_LETTERS_SENT_PER_DAY 5 // letters one character sends a day
#define FACTION_LETTER_KEEP 25920000 // 30 days of world.realtime a delivered letter waits

/obj/structure/noticeboard
	var/list/board_letters = null // letters waiting or on the way: one list per letter
	var/board_letter_serial = 0

// Saved deadlines need wall-clock time, not time since DreamDaemon started.
/obj/structure/noticeboard/proc/letters_clock()
	return world.realtime

/// Deciseconds a letter takes to arrive in the current era.
/proc/faction_letter_delay()
	var/era = current_era()
	if (!isnum(era) || era <= 1)
		return 36000 // a runner: an hour
	if (era <= 3)
		return 18000 // a rider: half an hour
	if (era <= 4)
		return 6000 // the post: ten minutes
	return 1200 // the telegraph and after: two minutes

/// Returns the letter text with control characters and markup removed, or null when empty.
/proc/faction_letter_clean(text)
	if (!istext(text))
		return null
	text = replacetext(replacetext(text, ascii2text(13), ""), "\t", " ")
	text = sanitize(text, FACTION_LETTER_TEXT + 1, FALSE, TRUE, FALSE)
	return length(text) ? text : null

/// Returns the living members of this board's faction in the land by owner key, leaving out except.
/obj/structure/noticeboard/proc/letters_members(mob/living/human/except = null)
	var/list/found = list()
	if (!length(work_order_faction))
		return found
	for (var/mob/living/human/H in human_mob_list)
		if (H == except || QDELETED(H) || H.stat == DEAD || !istext(H.persistence_owner_ckey) || !length(H.persistence_owner_ckey))
			continue
		if (H.civilization == work_order_faction && discord_notice_account(H.persistence_owner_ckey))
			found[H.persistence_owner_ckey] = H
	return found

/// Drops letters that waited too long. Returns the board's letters.
/obj/structure/noticeboard/proc/letters_current()
	if (!islist(board_letters))
		return list()
	var/now = letters_clock()
	for (var/list/L in board_letters.Copy())
		if (!islist(L) || !isnum(L["due"]) || (L["due"] <= now && now - L["due"] > FACTION_LETTER_KEEP))
			board_letters -= list(L)
	return board_letters

/// Returns null when sender may write to name now, else the reason not.
/obj/structure/noticeboard/proc/letters_send_refusal(mob/living/human/sender, name, text)
	if (persistence_admission_blocked())
		return "The land is busy saving. Try again in a minute."
	if (!work_orders_remote_member(sender))
		return "Your character is not a member of this board's faction."
	if (!faction_letter_clean(text))
		return "Write something in the letter."
	if (!istext(name) || !length(name))
		return "Choose who the letter is for."
	var/list/matches = list()
	var/list/members = letters_members(sender)
	for (var/owner in members)
		var/mob/living/human/H = members[owner]
		if (ckey(H.real_name) == ckey(name))
			matches += owner
	if (!matches.len)
		return "No member of [work_order_faction] by that name lives in this land."
	if (matches.len > 1)
		return "More than one member of [work_order_faction] has that name."
	var/list/letters = letters_current()
	if (letters.len >= FACTION_LETTERS_BOARD_MAX)
		return "The board holds as many letters as it can. Some must be collected first."
	var/waiting = 0
	var/sent = 0
	var/now = letters_clock()
	for (var/list/L in letters)
		if (L["to"] == matches[1])
			waiting++
		if (L["from"] == sender.persistence_owner_ckey && isnum(L["sent"]) && now - L["sent"] < 864000)
			sent++
	if (waiting >= FACTION_LETTERS_WAITING_MAX)
		return "[members[matches[1]]:real_name] already has [FACTION_LETTERS_WAITING_MAX] letters waiting."
	if (sent >= FACTION_LETTERS_SENT_PER_DAY)
		return "Your character has sent [FACTION_LETTERS_SENT_PER_DAY] letters today. Write again tomorrow."
	return null

/// Sends a letter from sender to the member called name. Returns the letter, or null.
/obj/structure/noticeboard/proc/letters_send(mob/living/human/sender, name, text)
	if (letters_send_refusal(sender, name, text))
		return null
	var/mob/living/human/to_mob
	var/list/members = letters_members(sender)
	for (var/owner in members)
		var/mob/living/human/H = members[owner]
		if (ckey(H.real_name) == ckey(name))
			to_mob = H
	var/delay = faction_letter_delay()
	board_letter_serial++
	var/list/letter = list(
		"id" = board_letter_serial,
		"to" = to_mob.persistence_owner_ckey,
		"to_name" = copytext(to_mob.real_name, 1, 81),
		"from" = sender.persistence_owner_ckey,
		"from_name" = copytext(sender.real_name, 1, 81),
		"text" = faction_letter_clean(text),
		"sent" = letters_clock(),
		"due" = letters_clock() + delay,
		"notice" = "pending",
	)
	LAZYINITLIST(board_letters)
	board_letters += list(letter)
	addtimer(CALLBACK(src, PROC_REF(letters_arrived), board_letter_serial), delay, TIMER_UNIQUE | TIMER_NO_HASH_WAIT)
	return letter

// Restore pending timers from their original deadlines. Legacy letters that
// were already due may have notified before the save; do not replay them.
/obj/structure/noticeboard/proc/letters_rearm()
	var/now = letters_clock()
	for (var/list/L in letters_current())
		if (!isnum(L["id"]) || L["notice"] == "handled" || (L["notice"] != "pending" && L["due"] <= now))
			continue
		L["notice"] = "pending"
		addtimer(CALLBACK(src, PROC_REF(letters_arrived), L["id"]), max(1, L["due"] - now), TIMER_UNIQUE | TIMER_NO_HASH_WAIT)

/// Timer: tells the addressee that letter id has arrived.
/obj/structure/noticeboard/proc/letters_arrived(id)
	if (QDELETED(src))
		return
	for (var/list/L in letters_current())
		if (L["id"] != id)
			continue
		if (L["notice"] == "handled")
			return
		if (L["due"] > letters_clock() || persistence_admission_blocked())
			addtimer(CALLBACK(src, PROC_REF(letters_arrived), id), max(10, L["due"] - letters_clock()), TIMER_UNIQUE | TIMER_NO_HASH_WAIT)
			return
		L["notice"] = "handled"
		var/text = "A letter from [L["from_name"]] waits for [L["to_name"]] at the [work_order_faction] board."
		for (var/mob/living/human/H in human_mob_list)
			if (H.persistence_owner_ckey == L["to"] && H.client)
				to_chat(H, SPAN_NOTICE(text))
				return
		discord_notice(L["to"], "letter", text, L["to_name"])
		return

/// Returns the letters that have arrived for owner key, oldest first.
/obj/structure/noticeboard/proc/letters_for(owner)
	var/list/found = list()
	var/now = letters_clock()
	for (var/list/L in letters_current())
		if (L["to"] == owner && L["due"] <= now)
			found += list(L)
	return found

/// Returns how many letters from owner key are still on the way.
/obj/structure/noticeboard/proc/letters_on_the_way(owner)
	var/count = 0
	var/now = letters_clock()
	for (var/list/L in letters_current())
		if (L["from"] == owner && L["due"] > now)
			count++
	return count

/// Hands H a sealed envelope for each letter waiting for them. Returns how many.
/obj/structure/noticeboard/proc/letters_collect(mob/living/human/H)
	if (!istype(H) || persistence_admission_blocked() || !noticeboard_can_handle(H) || !istext(H.persistence_owner_ckey))
		return 0
	var/count = 0
	for (var/list/L in letters_for(H.persistence_owner_ckey))
		board_letters -= list(L)
		var/obj/item/weapon/storage/envelope/E = new /obj/item/weapon/storage/envelope(get_turf(H))
		var/obj/item/weapon/paper/P = new /obj/item/weapon/paper(E)
		P.name = "letter from [L["from_name"]]"
		P.info = "[replacetext(html_encode(L["text"]), "\n", "<br>")]<br><br>- [html_encode(L["from_name"])]"
		P.update_icon()
		E.addressee = html_encode(L["to_name"])
		E.sender = html_encode(L["from_name"])
		E.desc += "<br>= = = = =<br><u><b>TO:</b></u> [E.addressee]<br>- - - - -<br><u><b>FROM:</b></u> [E.sender]<br>= = = = ="
		E.close_all()
		E.opened = FALSE
		E.apply_wax_seal("red")
		E.icon_state = "envelope_closed"
		H.put_in_hands(E)
		count++
	return count

/obj/structure/noticeboard/verb/collect_letters()
	set name = "Collect letters"
	set category = null
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || !length(work_order_faction) || !noticeboard_can_handle(H))
		return
	var/count = letters_collect(H)
	if (count)
		to_chat(H, SPAN_NOTICE("You take [count == 1 ? "a sealed letter" : "[count] sealed letters"] addressed to you from the board."))
	else
		to_chat(H, SPAN_NOTICE("There are no letters for you on the board."))

#undef FACTION_LETTER_TEXT
#undef FACTION_LETTERS_BOARD_MAX
#undef FACTION_LETTERS_WAITING_MAX
#undef FACTION_LETTERS_SENT_PER_DAY
#undef FACTION_LETTER_KEEP
