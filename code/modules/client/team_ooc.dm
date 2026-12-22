// Team OOC: out-of-character chat for one faction in this region. Only living members
// of the same faction (voice_team(), the faction a character belongs to) read it; staff
// read every team's lines. In-character team talk stays on radios and languages.
//
// Each line also goes to CivilizationBot ("teammessage"), which posts it into that team's
// private Discord voice lobby (the same lobby team voice uses, whose members follow the
// game's voice roster), so launcher players see it. Lines written in the launcher come
// back as SQL/discord2team.txt (ckey:::team:::message) and are shown here only while that
// player is still a living member of that team. When team chat to the launcher is over
// Discord's message budget, the bot writes ckey:::team:::message:::notice instead; that
// message is a plain system line for the team, not attributed to anyone.

#define TEAM_OOC_MAX_LENGTH 1024

/// The team mob M chats with in Team OOC: its faction while alive, or null.
/proc/team_ooc_team(mob/M)
	if (!M || M.stat == DEAD)
		return null
	return voice_team(M)

/// Shows a Team OOC line to every living member of team and to staff. Returns how many read it.
/proc/team_ooc_show(team, display_name, msg, sender_key = null, from_discord = FALSE)
	. = 0
	if (!team || !msg)
		return
	var/tag = from_discord ? "<IMG src='\ref[text_tag_icons]' class='text_tag' iconstate='discord' alt='Discord'>" : ""
	for (var/client/C in clients)
		if (!C.is_preference_enabled(/datum/client_preference/show_tooc))
			continue
		var/member = team_ooc_team(C.mob) == team
		if (!member && !(C.holder && C.holder.rights & (R_ADMIN|R_MOD)))
			continue
		var/label = member ? "TEAM:" : "TEAM ([team]):"
		var/text = chat_translate_mark(msg, TRUE, C.key == sender_key ? null : chat_translate_ooc_sender(display_name), TRUE)
		to_chat(C, "<span class='ooc'><span class='tooc'>[tag][create_text_tag("tooc", label, C)] <EM>[display_name]:</EM> [text]</span></span>")
		.++

/// Player verb: sends msg to your own faction in out-of-character chat.
/client/verb/team_ooc(msg as text)
	set name = "Team OOC"
	set desc = "Out-of-character chat with your own faction."
	set category = "OOC"

	if (say_disabled)
		to_chat(src, "<span class='warning'>Speech is currently admindisabled.</span>")
		return
	if (!mob)
		return
	if (IsGuestKey(key))
		to_chat(src, "Guests may not use OOC.")
		return
	if (!is_preference_enabled(/datum/client_preference/show_tooc))
		to_chat(src, "<span class='warning'>You have Team OOC hidden.</span>")
		return
	if (quickBan_isbanned("OOC"))
		to_chat(src, "<span class='danger'>You're banned from OOC.</span>")
		return
	var/team = team_ooc_team(mob)
	if (!team)
		to_chat(src, "<span class='warning'>You need to be alive and in a faction to use Team OOC.</span>")
		return

	msg = sanitize(copytext_char(msg, 1, TEAM_OOC_MAX_LENGTH + 1))
	if (!msg)
		return
	if (!holder)
		if (!config.tooc_allowed)
			to_chat(src, "<span class='danger'>Team OOC is globally muted.</span>")
			return
		if (prefs.muted & MUTE_OOC)
			to_chat(src, "<span class='danger'>You cannot use OOC (muted).</span>")
			return
		if (handle_spam_prevention(msg, MUTE_OOC))
			return
		if (findtext(msg, "byond://"))
			to_chat(src, "<b>Advertising other servers is not allowed.</b>")
			log_admin("[key_name(src)] has attempted to advertise in Team OOC: [msg]")
			message_admins("[key_name_admin(src)] has attempted to advertise in Team OOC: [msg]", key_name_admin(src))
			return

	var/display_name = holder && holder.fakekey ? holder.fakekey : key
	log_ooc("(TEAM [team]) [mob.name]/[key] : [msg]")
	team_ooc_show(team, display_name, msg, key)
	webhook_send_team(ckey, key, team, msg)

/// Sends a Team OOC line to the bot for the team's Discord lobby.
/proc/webhook_send_team(ckey, key, team, message)
	var/list/query = list("ckey" = ckey, "key" = key, "team" = team, "message" = message)
	webhook_add_region(query)
	webhook_send("teammessage", query)

/// One line from SQL/discord2team.txt: ckey:::team:::message. Shown only while that player
/// is a living member of that team. ckey:::team:::message:::notice is a bot notice shown to
/// the team as a system line. Returns TRUE when it was shown.
/proc/team_ooc_from_discord(line)
	var/list/parts = splittext(line, ":::")
	if (parts.len == 4 && parts[4] == "notice")
		return team_ooc_notice(parts[2], parts[3])
	if (parts.len != 3)
		return FALSE
	var/sender_ckey = ckey(parts[1])
	var/team = parts[2]
	var/text = sanitize(copytext_char(parts[3], 1, TEAM_OOC_MAX_LENGTH + 1), 0)
	if (!sender_ckey || !text || !istext(team) || !length(team) || length(team) > 64)
		return FALSE
	if (!config.tooc_allowed)
		return FALSE
	var/client/sender = directory[sender_ckey]
	if (!sender || team_ooc_team(sender.mob) != team)
		return FALSE // only a current member of that team may write into it
	if (sender.prefs && (sender.prefs.muted & MUTE_OOC))
		return FALSE
	log_ooc("(TEAM [team], launcher) [sender.mob ? sender.mob.name : ""]/[sender.key] : [text]")
	team_ooc_show(team, sender.key, text, sender.key, TRUE)
	return TRUE

/// Shows a bot notice (e.g. team chat to the launcher is paused) as a plain system line to
/// every living member of team who shows Team OOC. Never attributed to a player, so no
/// sender has to be online. Returns TRUE when the notice was valid and Team OOC is on.
/proc/team_ooc_notice(team, message)
	var/text = sanitize(copytext_char(message, 1, TEAM_OOC_MAX_LENGTH + 1), 0)
	if (!text || !istext(team) || !length(team) || length(team) > 64)
		return FALSE
	if (!config.tooc_allowed)
		return FALSE
	for (var/client/C in clients)
		if (!C.is_preference_enabled(/datum/client_preference/show_tooc))
			continue
		if (team_ooc_team(C.mob) != team)
			continue
		to_chat(C, "<span class='ooc'><span class='tooc'>TEAM: [text]</span></span>")
	return TRUE

/// Reads and clears SQL/discord2team.txt (called from the Discord messaging loop).
/proc/team_ooc_poll_discord()
	var/F = file("SQL/discord2team.txt")
	if (!fexists(F))
		return
	for (var/line in splittext(file2text(F), "\n"))
		team_ooc_from_discord(line)
	fdel(F)

/// Admin verb: turns Team OOC on or off for everyone.
/datum/admins/proc/toggletooc()
	set category = "Server"
	set desc = "Globally Toggles Team OOC"
	set name = "Toggle Team OOC"

	if (!check_rights(R_ADMIN))
		return
	config.tooc_allowed = !config.tooc_allowed
	to_chat(world, "<b>The Team OOC channel has been globally [config.tooc_allowed ? "enabled" : "disabled"]!</b>")
	log_and_message_admins("toggled Team OOC.")

#undef TEAM_OOC_MAX_LENGTH
