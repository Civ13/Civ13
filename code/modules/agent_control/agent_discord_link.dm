// Linking a BYOND account from the page inside Discord (docs/accounts/discord-play.md). Discord's
// signature already says who the player is, so the bot only has to see that the BYOND account is
// theirs: it gives a code, the player saves that in their BYOND profile, and the bot looks for it
// (Civilizationbot docs/ingame-verification.md). The link comes back with the next verified list.

#define DISCORD_LINK_WAIT 250 // deciseconds the bot may take: it reads the player's BYOND profile

/datum/agent_control
	var/list/discord_links // Discord user id -> list(when it was asked, the bot's answer once it came)

/// Returns the ckey Discord user id is linked to, or null.
/proc/discord_linked_ckey(id)
	for (var/account in agent_discord_accounts(id) - "d:[id]")
		return account
	return null

/// Tells the page whether Discord user id has a verified BYOND account. With a name in req it asks the bot for a
/// code, or with check to look for it; the page asks again until the answer is there.
/datum/agent_control/proc/discord_account_link(id, list/req)
	if (!agent_player_links_current())
		agent_fail("wait", "Linked accounts can't be checked right now. Try again in a minute.")
	var/linked = discord_linked_ckey(id)
	if (linked)
		return list("linked" = linked)
	LAZYINITLIST(discord_links)
	var/list/asked = discord_links[id]
	var/busy = asked && !asked[2] && world.time - asked[1] < DISCORD_LINK_WAIT + 50
	if (!isnull(req["name"]) && !busy)
		var/name = istext(req["name"]) ? copytext_char(req["name"], 1, 65) : ""
		var/ckey = ckey(name)
		if (!ckey || length(ckey) > 32 || IsGuestKey(name))
			agent_fail("refused", "That is not a BYOND name.")
		var/device = discord_device(req["device"])
		var/list/ban = discord_ban(id, device)
		if (ban)
			agent_fail("banned", discord_ban_text(ban))
		asked = list(world.time, null)
		discord_links[id] = asked
		discord_link_send(id, ckey, device, req["check"] ? 1 : 0, asked)
		busy = !asked[2]
	. = list("linked" = null, "busy" = busy ? 1 : 0)
	if (asked?[2])
		.["answer"] = asked[2]
		discord_links -= id

/// Asks the bot, and leaves its answer in asked.
/datum/agent_control/proc/discord_link_send(id, ckey, device, check, list/asked)
	set waitfor = FALSE
	var/list/answer = list("ok" = 0, "message" = "The Discord bot did not answer. Try again in a minute.")
	var/url = webhook_enabled() ? discord_link().endpoint_for(config.webhook_address, "discord_link") : null
	if (url)
		var/list/known = shared_records.accounts_with(device) - "d:[id]"
		var/list/reply = null
		var/body = discord_bot_post(url, list("discord" = id, "ckey" = ckey, "check" = check, "same_device" = known), DISCORD_LINK_WAIT)
		if (istext(body) && length(body) <= 4096)
			try
				reply = json_decode(body)
			catch
				reply = null
		if (islist(reply) && istext(reply["message"]))
			answer = list("ok" = reply["ok"] ? 1 : 0, "message" = copytext_char(reply["message"], 1, 401), "ckey" = ckey)
			var/static/regex/code = regex(@"^[A-Za-z0-9]{1,64}$")
			if (istext(reply["token"]) && code.Find(reply["token"]))
				answer["code"] = reply["token"]
	if (check)
		log_admin("[id] asked from Discord to link [ckey]: [answer["ok"] ? "verified" : "refused"].")
	asked[2] = answer

#undef DISCORD_LINK_WAIT
