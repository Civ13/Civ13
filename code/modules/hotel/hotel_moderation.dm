// Chat moderation, mute/kick/ban, reports, and audit log for Hotel Delphine.

#define HOTEL_MOD_LOG_MAX 200
#define HOTEL_REPORT_COOLDOWN 150

/// Checks chat or whisper text against the word and link filter. Returns a plain rejection message or null.
/proc/hotel_filter_text(text)
	if (!istext(text) || !length(text))
		return null
	var/low = lowertext(text)
	var/static/list/link_bits = null
	if (!link_bits)
		link_bits = list("http://", "https://", "www.", "discord.gg/", "discord.com/invite/")
	for (var/bit in link_bits)
		if (findtext(low, bit))
			return "Links are not allowed in hotel chat."
	var/static/list/blocked = null
	if (!blocked)
		blocked = list("nigger", "faggot", "kike", "chink", "spic", "retard", "kys")
	for (var/word in blocked)
		if (findtext(low, word))
			return "Please keep hotel chat friendly."
	return null

/// Returns TRUE if player is currently banned.
/datum/hotel/proc/is_banned(player)
	player = "[player]"
	return !!(bans && bans[player])

/// Returns remaining mute time in seconds, or 0 if not muted.
/datum/hotel/proc/mute_remaining(player)
	player = "[player]"
	if (!mutes || !mutes[player])
		return 0
	var/list/M = mutes[player]
	var/until = islist(M) ? M["until"] : M
	if (!isnum(until) || world.realtime >= until)
		mutes -= player
		save_moderation()
		return 0
	return max(1, round((until - world.realtime) / 10))

/// Appends an entry to the moderation audit log and persists moderation state.
/datum/hotel/proc/log_mod(action, actor, target, detail = "")
	var/list/entry = list(
		"time" = world.realtime,
		"action" = action,
		"actor" = "[actor]",
		"target" = "[target]",
		"detail" = hotel_plain_text("[detail]", 120))
	mod_log += list(entry)
	if (mod_log.len > HOTEL_MOD_LOG_MAX)
		mod_log.Cut(1, mod_log.len - HOTEL_MOD_LOG_MAX + 1)
	save_moderation()

/// Mutes a player for `minutes` (default 10, max 1440).
/datum/hotel/proc/mod_mute(actor, target, minutes = 10, reason = "")
	var/tplayer = resolve_player_id(target) || "[target]"
	if (!length(tplayer))
		return "Guest not found."
	var/mins = isnum(minutes) ? clamp(round(minutes), 1, 1440) : 10
	var/until = world.realtime + mins * 600
	mutes[tplayer] = list("until" = until, "by" = "[actor]", "reason" = hotel_plain_text("[reason]", 100))
	log_mod("mute", actor, tplayer, "[mins]m [reason]")
	var/datum/hotel_guest/G = guest_of(tplayer)
	if (G && G.room)
		G.room.tell("muted", G.id, TRUE)
	return null

/// Removes a mute from a player.
/datum/hotel/proc/mod_unmute(actor, target)
	var/tplayer = resolve_player_id(target) || "[target]"
	if (!length(tplayer))
		return "Guest not found."
	mutes -= tplayer
	log_mod("unmute", actor, tplayer, "")
	var/datum/hotel_guest/G = guest_of(tplayer)
	if (G && G.room)
		G.room.tell("muted", G.id, FALSE)
	return null

/// Kicks an active guest from the hotel.
/datum/hotel/proc/mod_kick(actor, target, reason = "")
	var/tplayer = resolve_player_id(target)
	var/datum/hotel_guest/G = tplayer ? guest_of(tplayer) : null
	if (!G)
		return "That guest is not in the hotel."
	log_mod("kick", actor, G.player, reason)
	leave(G)
	return null

/// Bans a player from the hotel and kicks them if currently online.
/datum/hotel/proc/mod_ban(actor, target, reason = "")
	var/tplayer = resolve_player_id(target) || "[target]"
	if (!length(tplayer))
		return "Guest not found."
	if (tplayer == "[actor]")
		return "You can't ban yourself."
	bans[tplayer] = list("by" = "[actor]", "time" = world.realtime, "reason" = hotel_plain_text("[reason]", 100))
	log_mod("ban", actor, tplayer, reason)
	var/datum/hotel_guest/G = guest_of(tplayer)
	if (G)
		leave(G)
	return null

/// Unbans a player.
/datum/hotel/proc/mod_unban(actor, target)
	var/tplayer = resolve_player_id(target) || "[target]"
	if (!length(tplayer))
		return "Guest not found."
	bans -= tplayer
	log_mod("unban", actor, tplayer, "")
	return null

/// Records a guest report in the moderation log with rate limiting.
/datum/hotel/proc/log_report(datum/hotel_guest/reporter, target, reason)
	if (world.time < reporter.last_report + HOTEL_REPORT_COOLDOWN)
		return "Please wait a moment before sending another report."
	var/tplayer = resolve_player_id(target) || "[target]"
	reason = trim(hotel_plain_text("[reason]", 120))
	if (!length(reason))
		return "Write a short reason for your report."
	reporter.last_report = world.time
	log_mod("report", reporter.player, tplayer, reason)
	return null

/// Returns the moderation log and active mutes/bans for moderators.
/datum/hotel/proc/modlog_view()
	var/list/active_mutes = list()
	for (var/pid in mutes)
		var/rem = mute_remaining(pid)
		if (rem > 0)
			var/list/M = mutes[pid]
			active_mutes += list(list("player" = pid, "seconds" = rem, "by" = islist(M) ? M["by"] : null, "reason" = islist(M) ? M["reason"] : ""))
	var/list/active_bans = list()
	for (var/pid in bans)
		var/list/B = bans[pid]
		active_bans += list(list("player" = pid, "by" = islist(B) ? B["by"] : null, "reason" = islist(B) ? B["reason"] : ""))
	return list("entries" = mod_log, "mutes" = active_mutes, "bans" = active_bans)

#undef HOTEL_MOD_LOG_MAX
#undef HOTEL_REPORT_COOLDOWN
