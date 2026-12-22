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
	region_ooc_outbound_discord(sender, text)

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
	region_asay_outbound_discord(sender, text)

/// An admin PM: staff member, player, message.
/proc/discord_record_dm(sender, player, text)
	player = discord_record_ckey(player)
	for (var/client/C in clients)
		if (C.ckey == player)
			cmd_admin_pm_fromdiscord(C, text, sender)

/// A ban: staff member, player, duration, reason.
/proc/discord_record_ban(sender, player, duration, reason)
	player = discord_record_ckey(player)
	if (quickBan_discord(player, duration, reason, sender) == "successful.")
		discord_admin_ban(sender, player, duration, reason)

/// An unban: staff member, player.
/proc/discord_record_unban(sender, player)
	discord_admin_unban(sender, discord_record_ckey(player))
