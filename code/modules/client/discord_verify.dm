// Verify Discord from inside the game.
//
// In Discord, Get in-game code in /civ verify gives the player a private single-use
// code (CivilizationBot docs/ingame-verification.md). They type it here; BYOND
// has already signed them in, so the game vouches for the ckey and the code
// vouches for the Discord account. The game POSTs both to its own bot's
// discord_verify webhook (key in a header) and shows the bot's answer. A desktop bot
// relays the request to CivilizationBot, which does the actual registration.
// The link reaches this world with the next verified-list refresh. The checks,
// the request and the answer are the shared core's (core/core/modules/discord/discord_link.dm).

#define DISCORD_BOT_WAIT 150 // deciseconds the bot may take to answer

/datum/discord_link/civ13

// Config is read on every call, so a reloaded or withdrawn address holds at once.
/// Bot webhook base address for authenticated bot queries (entry, link, verify), or null.
/// Returns null when WEBHOOK_CAN_FIRE is disabled. Uses WEBHOOK_ADDRESS when webhooks are enabled, else DISCORD_BOT_ADDRESS when paired with DISCORD_BOT_KEY.
/proc/discord_bot_address()
	if (!config || !config.webhook_can_fire)
		return null
	if (webhook_enabled())
		return config.webhook_address
	return config.discord_bot_address && config.discord_bot_key ? config.discord_bot_address : null

/// Bot webhook secret key matching discord_bot_address(), or null.
/proc/discord_bot_key()
	if (!config || !config.webhook_can_fire)
		return null
	if (webhook_enabled())
		return config.webhook_key
	return config.discord_bot_address && config.discord_bot_key ? config.discord_bot_key : null

/// Returns <bot address>/<path> after the loopback/https safety check, or null.
/proc/discord_bot_endpoint(path = "discord_verify")
	var/address = discord_bot_address()
	return address && discord_bot_key() ? discord_link().endpoint_for(address, path) : null

/datum/discord_link/civ13/enabled()
	endpoint = discord_bot_endpoint()
	key = endpoint ? discord_bot_key() : null
	return ..()

/datum/discord_link/civ13/linked_id(account)
	return verified_discord_id(account)

/datum/discord_link/civ13/post(body)
	return discord_bot_post(endpoint, body)

// POST with the key in a header and everything else in the JSON body, so no
// secret is ever part of a URL that a proxy or access log could keep. The
// address comes from endpoint_for(): https, or http on this machine only.
/// Posts body (JSON text, or a list to encode) to the bot with the webhook key in a header. Waits up to wait deciseconds and returns the reply body, or null.
/proc/discord_bot_post(url, body, wait = DISCORD_BOT_WAIT)
	var/bot_key = discord_bot_key()
	if (!bot_key)
		return null
	if (islist(body))
		body = json_encode(body)
	return core_http_request(RUSTG_HTTP_METHOD_POST, url, body, list("Content-Type" = "application/json", "X-Webhook-Key" = bot_key), wait, "discord")

/// Player verb: links this BYOND account to a Discord account using a code from the Discord bot.
/client/verb/verify_discord()
	set name = "Verify Discord"
	set category = "OOC"
	set desc = "Link this BYOND account to your Discord account with a code from /civ verify."
	if(IsGuestKey(key))
		to_chat(src, "<span class='warning'>Guest accounts cannot be verified. Sign in to BYOND first.</span>")
		return
	if(device_session) // only BYOND's own login may tie the key to a Discord account (device_login.dm)
		to_chat(src, "<span class='warning'>This computer signed you in. Sign in to BYOND to verify Discord.</span>")
		return
	if(discord_link().linked_id(ckey))
		to_chat(src, "<span class='notice'>This BYOND account is already linked to Discord.</span>")
		return
	if(!discord_link().enabled())
		to_chat(src, "<span class='warning'>You cannot verify from this server. Use /civ verify with your ckey in Discord instead.</span>")
		return
	var/code = input(src, "In the Civ13 Discord, run /civ verify and click Get in-game code. CivilizationBot sends you a private code like ABCD-EFGH. Type it here.\n\nNever type a code someone else gave you: it would link your BYOND account to their Discord.", "Verify Discord") as text|null
	if(!code)
		return
	to_chat(src, "<span class='notice'>Checking your code with the Discord bot...</span>")
	var/list/answer = discord_link().verify(ckey, code)
	if(!src)
		return
	to_chat(src, "<span class='[answer["ok"] ? "good" : "warning"]'>[html_encode(answer["message"])]</span>")

#undef DISCORD_BOT_WAIT
