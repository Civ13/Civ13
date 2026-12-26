// Who may play from the page inside Discord (tools/discord_activity; docs/accounts/discord-play.md).
// Discord hides a player's address and there is no computer id, so a ban is looked for on every
// account of the person and on the page's own device id, a random id kept in Discord's browser.
// Someone without a BYOND key also needs the bot's word that their Discord account may play: it
// knows the account's age, how long they have been in the server, its bans and what staff decided.

#define DISCORD_ENTRY_CHECK 600 // deciseconds between two looks while they play
#define DISCORD_ENTRY_KEEP 6000 // deciseconds a "yes" from the bot lasts
#define DISCORD_ENTRY_RETRY 150 // deciseconds any other answer lasts
#define DISCORD_ENTRY_GRACE 36000 // how long a "yes" holds while the bot is away

/// Returns the device id of a page as it stands beside the game's computer ids, or null.
/proc/discord_device(value)
	var/static/regex/hex = regex(@"^[0-9a-f]{32}$")
	return istext(value) && hex.Find(value) ? "discord-[value]" : null

/// Returns the ban that keeps Discord user id on device from playing, or null. Watching is refused only by a server ban.
/proc/discord_ban(id, device, watching = FALSE)
	var/list/accounts = list("d:[id]") | shared_records.accounts_with(device)
	for (var/type in (watching ? list("Server") : list("Server", "Playing")))
		for (var/account in accounts)
			var/list/ban = quickBan_find_ban(account, device, null, type, any_info = TRUE)
			if (ban)
				return ban
	return null

/// Returns ban in words for the player.
/proc/discord_ban_text(list/ban)
	var/reason = istext(ban["reason"]) && ban["reason"] != "nil" ? " Reason: [html_decode(ban["reason"])]." : ""
	return "You are banned from playing.[reason] [istext(ban["expire_info"]) && ban["expire_info"] != "nil" ? "[ban["expire_info"]]." : ""]"

/datum/agent_control
	var/list/discord_entries // Discord user id -> list(state, message, when it was answered)

/// Asks the bot whether Discord user id may play without a BYOND key. Returns list(state, message): "yes",
/// "review" when staff must decide, "asked" once they were, or "no". ask puts the question to staff.
/datum/agent_control/proc/discord_entry(id, device, ask = FALSE)
	LAZYINITLIST(discord_entries)
	var/list/held = discord_entries[id]
	if (held && !ask && world.time - held[3] < (held[1] == "yes" ? DISCORD_ENTRY_KEEP : DISCORD_ENTRY_RETRY))
		return held
	var/url = discord_bot_endpoint("discord_entry")
	var/list/answer
	var/fail_reason = null
	if (!url)
		fail_reason = discord_bot_address() && discord_bot_key() ? "unsafe_bot_url" : "no_bot_config"
	else
		var/list/known = list()
		for (var/account in shared_records.accounts_with(device))
			if (account != "d:[id]")
				known += account
		var/body = discord_bot_post(url, list("discord" = id, "ask" = ask ? 1 : 0, "same_device" = known))
		if (!istext(body))
			fail_reason = "http_[core_http_client().last_error || "no_reply"]"
		else if (length(body) > 4096)
			fail_reason = "reply_too_large"
		else
			try
				answer = json_decode(body)
			catch
				answer = null
	if (!islist(answer) || !(answer["state"] in list("yes", "review", "asked", "no")) || !istext(answer["message"]))
		game_log("AGENT", "discord_entry unavailable for [id]: [fail_reason || "invalid_reply"]")
		held = discord_entries[id]
		if (held && held[1] == "yes" && world.time - held[3] < DISCORD_ENTRY_GRACE)
			return held
		return list("no", "Your Discord account can't be checked right now. Try again in a few minutes.", world.time)
	held = list(answer["state"], copytext_char(answer["message"], 1, 401), world.time)
	discord_entries[id] = held
	return held

/// Whether the character under owner may only be played while the bot vouches for its Discord account.
/proc/discord_entry_needed(owner)
	return is_account_key(owner_key_account(owner))

/// Returns why Discord user id may not play the character under owner without the bot's word, or null.
/datum/agent_control/proc/discord_entry_refusal(id, owner, device)
	if (!discord_entry_needed(owner))
		return null
	if (!device)
		return "This page needs its cookie to know this device. Allow it, then open the page again."
	var/list/entry = discord_entry(id, device)
	return entry[1] == "yes" ? null : entry[2]

/// Ends the play of everyone a ban now covers.
/datum/agent_control/proc/discord_play_end_banned()
	for (var/mob/M in agent_characters.Copy())
		var/datum/agent_character/discord/play = discord_play_session(M)
		var/list/ban = play ? discord_ban(play.discord, play.device) : null
		if (ban)
			play.finish(discord_ban_text(ban))

/// Looks again, while they play, at what let the player in: bans made in another land, and the bot's word.
/datum/agent_character/discord/proc/recheck_entry()
	set waitfor = FALSE
	next_recheck = world.time + DISCORD_ENTRY_CHECK
	var/list/ban = discord_ban(discord, device)
	if (ban)
		return finish(discord_ban_text(ban))
	discord_character_settle_for(discord) // linked while they played: the character takes its slot
	if (!discord_entry_needed(owner))
		return
	var/list/entry = agent_control.discord_entry(discord, device)
	if (entry[1] != "yes")
		finish(entry[2])

#undef DISCORD_ENTRY_CHECK
#undef DISCORD_ENTRY_KEEP
#undef DISCORD_ENTRY_RETRY
#undef DISCORD_ENTRY_GRACE
