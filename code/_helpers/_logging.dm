//print an error message to world.log

//wrapper macros for easier grepping
#define DIRECT_INPUT(A, B) A >> B
#define SEND_IMAGE(target, image) DIRECT_OUTPUT(target, image)
#define SEND_SOUND(target, sound) DIRECT_OUTPUT(target, sound)
#define WRITE_FILE(file, text) DIRECT_OUTPUT(file, text)
#define READ_FILE(file, text) DIRECT_INPUT(file, text)
///This is an external call, "true" and "false" are how rust parses out booleans
#define WRITE_LOG(log, text) rustg_log_write(log, text, "true")
#define WRITE_LOG_NO_FORMAT(log, text) rustg_log_write(log, text, "false")


// On Linux/Unix systems the line endings are LF, on windows it's CRLF, admins that don't use notepad++
// will get logs that are one big line if the system is Linux and they are using notepad.  This solves it by adding CR to every line ending
// in the logs.  ascii character 13 = CR

/var/global/log_end= world.system_type == UNIX ? ascii2text(13) : ""


/// Logs an error message to the world log and sends it to the runtime webhook.
/proc/error(msg)
	webhook_send_runtime("## ERROR: [msg][log_end]")
	world.log << "## ERROR: [msg][log_end]"


#define WARNING(MSG) warning("[MSG] in [__FILE__] at line [__LINE__] src: [src] usr: [usr].")
///print a warning message to world.log
/proc/warning(msg)
	webhook_send_runtime("## WARNING: [msg][log_end]")
	world.log << "## WARNING: [msg][log_end]"

///print a testing-mode debug message to world.log
/proc/testing(msg)
	webhook_send_runtime("## TESTING: [msg][log_end]")
	world.log << "## TESTING: [msg][log_end]"

/// Writes a timestamped line with the given category and text to the game log.
/proc/game_log(category, text)
	diary << "\[[time_stamp()]] [game_id] [category]: [text][log_end]"

///sends OOC to a file readable by a bot, who then sends it to the Discord
/proc/discord_log(name,text)
	var/oocdiary = file("ooc.log")
	if (map)
		oocdiary << "__**\[[time_stamp()]] ([map.ID]) OOC:**__ **[name]** [text]"

/// Logs an admin help message to the admin log and relays it to the Discord admin channel.
/proc/discord_ahelp_log(name,text,from_staff = FALSE)
	var/admindiary = file("admin.log")
	if (map)
		admindiary << "__**\[[time_stamp()]] ([map.ID]) AHELP:**__ **[name]** [text]"
		webhook_send_asay(name, "__**\[[time_stamp()]] ([map.ID]) AHELP:**__ **[name]** [text]", "ahelp", from_staff)
	else webhook_send_asay(name, "__**\[[time_stamp()]] (NULL) AHELP:**__ **[name]** [text]", "ahelp", from_staff)

/// Logs a mentor help message to the admin log and relays it to the Discord admin channel.
/proc/discord_mentorhelp_log(name,text,from_staff = FALSE)
	var/admindiary = file("admin.log")
	if (map)
		admindiary << "__**\[[time_stamp()]] ([map.ID]) MENTORHELP:**__ **[name]** [text]"
		webhook_send_asay(name, "__**\[[time_stamp()]] ([map.ID]) MHELP:**__ **[name]** [text]", "mhelp", from_staff)
	else webhook_send_asay(name, "__**\[[time_stamp()]] (NULL) MHELP:**__ **[name]** [text]", "mhelp", from_staff)

/// Logs an admin private message to aname and relays it to Discord.
/proc/discord_adminpm_log(name,text,aname,from_staff = FALSE)
	var/admindiary = file("admin.log")
	if (map)
		admindiary << "__**\[[time_stamp()]] ([map.ID]) ADMINPM TO **[aname]**:**__ **[name]** [text]"
		webhook_send_asay(name, "__**\[[time_stamp()]] ([map.ID]) ADMINPM TO **[aname]**:**__ **[name]** [text]", "adminpm", from_staff)
	else webhook_send_asay(name, "__**\[[time_stamp()]] (NULL) ADMINPM TO **[aname]**:**__ **[name]** [text]", "adminpm", from_staff)

/// Logs a ban issued from Discord by banner against banned, with duration and reason.
/proc/discord_admin_ban(banner,banned,duration,reason)
	var/admindiary = file("admin.log")
	if (map)
		admindiary << "__**\[[time_stamp()]] ([map.ID])** [banner] **HAS BANNED** [banned] for [duration], with the reason \"[reason]\""

/// Lifts the ban on the ckey banned on behalf of banner, as requested from Discord, and logs it.
/proc/discord_admin_unban(banner,banned)
	banned = record_account(banned)
	if (!banned)
		return
	quickBan_lift_ckey(banned, banner)
	log_admin("[banner] unbanned '[banned]' using the Discord.")
	message_admins("[banner] unbanned '[banned]' using the Discord.")
/// Writes a timestamped line with the given category and text to the attack log.
/proc/attack_log(category, text)
	attack_log << "\[[time_stamp()]] [game_id] [category]: [text][log_end]"

#define ADMIN_HISTORY_RECENT_LIMIT 1024
#define ADMIN_HISTORY_ARCHIVE_BATCH 64
#define ADMIN_HISTORY_ARCHIVE_RETRY 600

// No retained list or timer: failed archival only owns these cooldown scalars.
var/admin_history_archive_retry_at = 0
var/admin_history_archive_warning_at = 0

/// Writes older admin history entries to the game log as one archived record. Returns whether it was written.
/proc/archive_admin_history(list/entries)
	if (!diary)
		return FALSE
	// Like mob attack history, retiring the in-memory history preserves the exact
	// older rows even when optional ordinary event logging is disabled.
	var/payload = json_encode(list("category" = "ARCHIVED_ADMIN_HISTORY", "time" = time_stamp(), "game_id" = game_id, "entries" = entries))
	return text2file("\n[payload]", diary)

/// Records text in the admin log and, when enabled, the game log, archiving old rows once the history grows large.
/proc/log_admin(text)
	admin_log.Add(text)
	if (config.log_admin)
		game_log("ADMIN", text)
	if (admin_log.len <= ADMIN_HISTORY_RECENT_LIMIT || world.time < admin_history_archive_retry_at)
		return

	// Bound the work per event, including a backlog retained during disk failure.
	// Keep list identity for any active reader; archive before releasing the rows.
	var/archive_count = min(ADMIN_HISTORY_ARCHIVE_BATCH, admin_log.len - 1)
	var/list/entries = admin_log.Copy(1, archive_count + 1)
	var/archived = FALSE
	try
		archived = archive_admin_history(entries)
	catch
		archived = FALSE
	if (!archived)
		admin_history_archive_retry_at = world.time + ADMIN_HISTORY_ARCHIVE_RETRY
		if (world.time >= admin_history_archive_warning_at)
			admin_history_archive_warning_at = world.time + ADMIN_HISTORY_ARCHIVE_RETRY
			world.log << "Admin history archive unavailable; older entries retained in memory. Further attempts and warnings are limited to once per minute."
		return
	admin_log.Cut(1, archive_count + 1)

/// Logs text from Discord to the game log when admin logging is enabled.
/proc/log_discord(text)
	if (config.log_admin)
		game_log("DISCORD", text)

/// Logs a Discord admin chat message to the game log when admin logging is enabled.
/proc/log_discord_asay(text)
	if (config.log_admin)
		game_log("DISCORD-ASAY", text)

/// Logs a debug message to the game log and shows it to admins who enabled debug logs.
/proc/log_debug(text)
	if (config.log_debug)
		game_log("DEBUG", text)

	for (var/client/C in admins)
		if (C.is_preference_enabled(/datum/client_preference/admin/show_debug_logs))
			to_chat(C, "<span class=\"log_message\">DEBUG: [text]</span>")

/// Logs a general game event when game logging is enabled.
/proc/log_game(text)
	if (config.log_game)
		game_log("GAME", text)

/// Logs a vote event when vote logging is enabled.
/proc/log_vote(text)
	if (config.log_vote)
		game_log("VOTE", text)

/// Logs a player access event when access logging is enabled.
/proc/log_access(text)
	if (config.log_access)
		game_log("ACCESS", text)

/// Logs spoken text when say logging is enabled.
/proc/log_say(text)
	if (config.log_say)
		game_log("SAY", text)

/// Logs out-of-character chat when OOC logging is enabled.
/proc/log_ooc(text)
	if (config.log_ooc)
		game_log("OOC", text)

/// Logs whispered text when whisper logging is enabled.
/proc/log_whisper(text)
	if (config.log_whisper)
		game_log("WHISPER", text)

/// Logs an emote when emote logging is enabled.
/proc/log_emote(text)
	if (config.log_emote)
		game_log("EMOTE", text)

/// Logs an attack to the attack log when attack logging is enabled.
/proc/log_attack(text)
	if (config.log_attack)
		attack_log("ATTACK", text)

/// Logs an admin warning when admin warning logging is enabled.
/proc/log_adminwarn(text)
	if (config.log_adminwarn)
		game_log("ADMINWARN", text)

/// Writes text to the world log and, when enabled, to the game log as DreamDaemon output.
/proc/log_to_dd(text)
	world.log << text //this comes before the config check because it can't possibly runtime
	if (config && config.log_world_output)
		game_log("DD_OUTPUT", text)

/// Logs a miscellaneous event to the game log.
/proc/log_misc(text)
	game_log("MISC", text)

/// Writes text from a unit test to the world log and the debug log.
/proc/log_unit_test(text)
	world.log << "## UNIT_TEST ##: [text]"
	log_debug(text)

///more or less a logging utility
/proc/key_name(var/whom, var/include_link = null, var/include_name = TRUE, var/highlight_special_characters = TRUE)
	var/mob/M
	var/client/C
	var/key

	if (!whom)	return "*null*"
	if (istype(whom, /client))
		C = whom
		M = C.mob
		key = C.key
	else if (ismob(whom))
		M = whom
		C = M.client
		key = M.key
	else if (istype(whom, /datum/mind))
		var/datum/mind/D = whom
		key = D.key
		M = D.current
		if (D.current)
			C = D.current.client
	else if (istype(whom, /datum))
		var/datum/D = whom
		return "*invalid:[D.type]*"
	else
		return "*invalid*"

	. = ""

	if (key)
		if (include_link && C)
			. += "<a href='?priv_msg=\ref[C]'>"

		if (C && C.holder && C.holder.fakekey && !include_name)
			. += "Administrator"
		else
			. += key

		if (include_link)
			if (C)	. += "</a>"
			else	. += " (DC)"
	else
		. += "*no key*"

	if (include_name && M)
		var/name

		if (M.real_name)
			name = M.real_name
		else if (M.name)
			name = M.name


		if (include_link && is_special_character(M) && highlight_special_characters)
			. += "/(<font color='#FFA500'>[name]</font>)" //Orange
		else
			. += "/([name])"

	return .

/// Returns a key and name description of whom, for messages shown to admins.
/proc/key_name_admin(var/whom, var/include_name = TRUE)
	return key_name(whom, TRUE, include_name)


/// Helper procs for building detailed log lines
/datum/proc/log_info_line()
	return "[src] ([type])"

/atom/log_info_line()
	var/turf/t = get_turf(src)
	return "[src] ([t ? t : "NULL"]) ([t ? t.x : 0],[t ? t.y : 0],[t ? t.z : 0]) ([t ? t.type : "NULL"])"

/mob/log_info_line()
	return "[..()] ([ckey])"

/turf/log_info_line()
	return "[src] ([loc]) ([x],[y],[z]) ([loc.type])"

/// Returns the log description line of datum d, or null if it is not a datum.
/proc/log_info_line(var/datum/d)
	if(!istype(d))
		return
	return d.log_info_line()
