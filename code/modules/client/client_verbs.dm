/// Player verb: clears the client's cache and closes open interface windows.
/client/verb/clear_cache()
	set category = "OOC"
	set name = "Clear Cache"
	if (mob)
		GLOB.nanomanager.close_uis(mob)
	cache.Cut()
	sending.Cut()
	to_chat(src, "<span class = 'good'>Cache successfully cleared!</span>")

/// Player verb: reloads the chat and stat panel, for use after a broken reconnect.
/client/verb/reload_chat()
	set category = "OOC"
	set name = "Reload Chat"
	// Reloads the stat panel too: after a broken reconnect it can be blank,
	// and typing Reload-Chat is then the only way to reach this verb.
	init_statpanel()
	if (chat)
		chat.load()
		to_chat(src, "<span class = 'good'>Chat reloaded!</span>")

/// Player verb: clears the chat window.
/client/verb/clear_chat_verb()
	set category = "OOC"
	set name = "Clear Chat"
	src << output(null, "browser_chat:clearChat")
	to_chat(src, "<span class = 'good'>Chat cleared!</span>")

/// Player verb: opens the wiki in an embedded browser window.
/client/verb/open_embed_wiki()
	set category = "Help!"
	set name = "Open Wiki"
	if (mob)
		var/htmlfile = "<!DOCTYPE html><HTML><HEAD><TITLE>Civ13 Wiki</TITLE><META http-equiv=\"X-UA-Compatible\" content=\"IE=edge\"></HEAD> \
		<BODY><iframe src=\"https://civ13.github.io/Civ13/wiki/\" style=\"position: absolute; height: 97%; width: 97%; border: none\"></iframe></BODY></HTML>"
		src << browse(htmlfile,"window=wiki;size=820x650")

/// Player verb: opens the web Crafting Atlas in the browser.
/client/verb/open_web_crafting_atlas()
	set category = "Help!"
	set name = "Open Web Crafting Atlas"
	src << link("https://civ13.github.io/Civ13/crafting/")


/// Player verb: shows the message of the day again.
/client/verb/MOTD()
	set category = "OOC"
	set name = "See MOTD"
	if (mob) // sanity
		mob.see_personalized_MOTD()

/// Player verb: lists the players currently connected.
/client/verb/who()
	set name = "Who"
	set category = "OOC"

	var/msg = "<b>Current Players:</b>\n"

	var/list/Lines = list()

	if (holder && (R_ADMIN & holder.rights || R_MOD & holder.rights))
		for (var/client/C in clients)
			var/entry = "\t[C.key]"
			if (C.holder && C.holder.fakekey)
				entry += " <i>(as [C.holder.fakekey])</i>"
			entry += " - Playing as [C.mob.real_name]"
			switch(C.mob.stat)
				if (UNCONSCIOUS)
					entry += " - <font color='red'><b>Unconscious</b></font>"
				if (DEAD)
					if (isghost(C.mob))
						var/mob/observer/ghost/O = C.mob
						if (O.started_as_observer)
							entry += " - <font color='gray'>Observing</font>"
						else
							entry += " - <font color='red'><b>DEAD</b></font>"
					else
						entry += " - <font color='gray'>In Lobby</font>"

			var/age
			if (isnum(C.player_age))
				if (player_age >= 864000)
					age = "[round(player_age/864000)] days"
				else
					age = "[round(player_age/360000)] hours"

				if (player_age <= (864000*2))
					age = "<font color='#ff0000'><b>[age]</b></font>"
				else
					age = "<font color='#ff8c00'><b>[age]</b></font>"
			else
				age = FALSE
//			entry += " - [age]"

			if (C.is_afk())
				entry += " (AFK - [C.inactivity2text()])"
			entry += " (<A HREF='?_src_=holder;adminmoreinfo=\ref[C.mob]'>?</A>)"
			Lines += entry
	else
		for (var/client/C in clients)
			var/entry = "<b>[C.key]</b>"
			Lines += entry

	for (var/line in sortList(Lines))
		msg += "[line]\n"

	msg += "<b>Total Players: [length(Lines)]</b>"
	to_chat(src, msg)

/// Player verb: lists the staff currently online.
/client/verb/adminwho()
	set category = "Help!"
	set name = "Staff Who"

	var/highstaff_message = ""
	var/adminmsg = ""
	var/modmsg = ""
	var/mentmsg = ""
//	var/devmsg = ""

	var/num_highstaff_online = 0
	var/num_mods_online = 0
	var/num_admins_online = 0
	var/num_mentors_online = 0
//	var/num_devs_online = FALSE

	if (holder)
		for (var/client/C in admins)
			if (!C.visible_in_who)
				continue

			if (R_PERMISSIONS & C.holder.rights)
				highstaff_message += "\t[C] is a [C.holder.rank]"

				if (isobserver(C.mob))
					highstaff_message += " - Observing"
				else if (istype(C.mob,/mob/new_player))
					highstaff_message += " - Lobby"
				else
					highstaff_message += " - Playing"

				if (C.is_afk())
					highstaff_message += " (AFK - [C.inactivity2text()])"
				highstaff_message += "\n"
				num_highstaff_online++

			else if (R_ADMIN & C.holder.rights || (!(R_MOD & C.holder.rights) && !(R_MENTOR & C.holder.rights)))	//Used to determine who shows up in admin rows

				if (C.holder.fakekey && (!(R_ADMIN & holder.rights) && !(R_MOD & holder.rights)))		//Mentors can't see stealthmins
					continue

				adminmsg += "\t[C] is a [C.holder.rank]"

				if (C.holder.fakekey)
					adminmsg += " <i>(as [C.holder.fakekey])</i>"

				if (isobserver(C.mob))
					adminmsg += " - Observing"
				else if (istype(C.mob,/mob/new_player))
					adminmsg += " - Lobby"
				else
					adminmsg += " - Playing"

				if (C.is_afk())
					adminmsg += " (AFK - [C.inactivity2text()])"
				adminmsg += "\n"

				num_admins_online++

			else if ((R_MOD & C.holder.rights)/* && C.holder.rank != "Developer"*/)				//Who shows up in mod/mentor rows.
				modmsg += "\t[C] is a [C.holder.rank]"

				if (isobserver(C.mob))
					modmsg += " - Observing"
				else if (istype(C.mob,/mob/new_player))
					modmsg += " - Lobby"
				else
					modmsg += " - Playing"

				if (C.is_afk())
					modmsg += " (AFK - [C.inactivity2text()])"
				modmsg += "\n"
				num_mods_online++


	/*		else if ((R_MOD & C.holder.rights) && C.holder.rank == "Developer")				//Who shows up in mod/mentor rows.
				devmsg += "\t[C] is a [C.holder.rank]"

				if (isobserver(C.mob))
					devmsg += " - Observing"
				else if (istype(C.mob,/mob/new_player))
					devmsg += " - Lobby"
				else
					devmsg += " - Playing"

				if (C.is_afk())
					devmsg += " (AFK - [C.inactivity2text()])"
				devmsg += "\n"
				num_devs_online++*/

			else if (R_MENTOR & C.holder.rights)
				mentmsg += "\t[C] is a [C.holder.rank]"
				if (isobserver(C.mob))
					mentmsg += " - Observing"
				else if (istype(C.mob,/mob/new_player))
					mentmsg += " - Lobby"
				else
					mentmsg += " - Playing"

				if (C.is_afk())
					mentmsg += " (AFK - [C.inactivity2text()])"
				mentmsg += "\n"
				num_mentors_online++

	else
		for (var/client/C in admins)
			if (R_ADMIN & C.holder.rights || (!(C.holder.rights & R_MOD) && !(C.holder.rights & R_MENTOR)))
				if (!C.holder.fakekey)
					adminmsg += "\t[C] is a [C.holder.rank]\n"
					num_admins_online++
			else if (R_MOD & C.holder.rights)
				modmsg += "\t[C] is a [C.holder.rank]\n"
				num_mods_online++
			else if (R_MENTOR & C.holder.rights)
				mentmsg += "\t[C] is a [C.holder.rank]\n"
				num_mentors_online++
/* todo: discord bot
	if (config.admin_irc)
		to_chat(src, "<span class='info'>Adminhelps are also sent to IRC. If no admins are available in game try anyway and an admin on IRC may see it and respond.</span>"*/

	var/msg = "<b>Current High Staff ([num_highstaff_online]):</b>\n" + highstaff_message

	msg += "\n<b>Current Admins ([num_admins_online]):</b>\n" + adminmsg

	if (config.show_mods)
		msg += "\n<b> Current Moderators ([num_mods_online]):</b>\n" + modmsg

	if (config.show_mentors)
		msg += "\n<b> Current Mentors ([num_mentors_online]):</b>\n" + mentmsg

//	msg += "\n<b> Current Developers ([num_devs_online]):</b>\n" + devmsg

	to_chat(src, msg)

// OOC

/// Player verb: sends msg to everyone in out-of-character chat.
/client/verb/ooc(msg as text)
	set name = "OOC"
	set category = "OOC"

	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, "<span class='warning'>Speech is currently admindisabled.</span>")
		return

	if (!mob)	return
	if (IsGuestKey(key))
		to_chat(src, "Guests may not use OOC.")
		return

	if (!is_preference_enabled(/datum/client_preference/show_ooc))
		to_chat(src, "<span class='warning'>You have OOC muted.</span>")
		return

	if (quickBan_isbanned("OOC"))
		to_chat(src, "<span class = 'danger'>You're banned from OOC.</span>")
		return

	var/msg_prefix = ""


	msg = sanitize(msg)
	msg = "[msg_prefix][msg]"
	if (!msg)	return

	if (!holder)
		if (!config.ooc_allowed)
			to_chat(src, "<span class='danger'>OOC is globally muted.</span>")
			return
		if (!config.dooc_allowed && (mob.stat == DEAD))
			to_chat(usr, "<span class='danger'>OOC for dead mobs has been turned off.</span>")
			return
		if (prefs.muted & MUTE_OOC)
			to_chat(src, "<span class='danger'>You cannot use OOC (muted).</span>")
			return
		if (handle_spam_prevention(msg,MUTE_OOC))
			return
		if (findtext(msg, "byond://"))
			to_chat(src, "<b>Advertising other servers is not allowed.</b>")
			log_admin("[key_name(src)] has attempted to advertise in OOC: [msg]")
			message_admins("[key_name_admin(src)] has attempted to advertise in OOC: [msg]", key_name_admin(src))
			return

	// The other regions of a region group get the line before highlighting (region_ooc.dm).
	var/region_msg = msg

	/* mentioning clients with @key or @ckey */
	msg = ooc_ping_clients(msg)

	/* mentioning @everyone: staff only */
	if (holder && holder.rights & R_ADMIN)
		var/imsg = msg
		msg = replacetext(msg, "@everyone", "<span class='ping'>@everyone</span>")
		if (msg != imsg)
			for (var/client/C in clients)
				winset(C, "mainwindow", "flash=2;")
				C << sound('sound/machines/ping.ogg')

	/* mentioning specific roles: */

	// @admins: ping secondary admins, primary admins, and the head admin.
	var/imsg = msg
	msg = replacetext(msg, "@admins", "<span class='ping'>@admins</span>")
	msg = replacetext(msg, "@Admins", "<span class='ping'>@admins</span>")
	if (msg != imsg)
		for (var/client/C in clients)
			if (C.holder && C.holder.rights & R_MOD && !(C.holder.rights & R_PERMISSIONS))
				winset(C, "mainwindow", "flash=2;")
				C << sound('sound/machines/ping.ogg')

	// @highstaff: ping managers, hosts, and senators
	imsg = msg
	msg = replacetext(msg, "@highstaff", "<span class='ping'>@highstaff</span>")
	msg = replacetext(msg, "@Highstaff", "<span class='ping'>@highstaff</span>")
	if (msg != imsg)
		for (var/client/C in clients)
			if (C.holder && C.holder.rights & R_PERMISSIONS)
				winset(C, "mainwindow", "flash=2;")
				C << sound('sound/machines/ping.ogg')

	log_ooc("[mob.name]/[key] : [msg]")
	webhook_send_ooc(key, "__**\[[time_stamp()]] ([map.ID]) OOC:**__ **[mob.name]/[key]:** [msg]")
	discord_log("[mob.name]/[key]:","[msg]")

	var/ooc_style = "everyone"
	if (holder && !holder.fakekey && holder.rank != "HHost")
		ooc_style = "elevated"
		if (holder.rights & R_MENTOR)
			ooc_style = "mentor"
		if (holder.rights & R_MOD)
			ooc_style = "moderator"
		if (holder.rights & R_DEBUG)
			ooc_style = "developer"
		if (holder.rights & R_ADMIN)
			ooc_style = "admin"
		if (holder.rights & R_PERMISSIONS)
			ooc_style = "highstaff"

	var/public_sender = chat_translate_ooc_sender(holder && holder.rank != "HHost" && holder.fakekey ? holder.fakekey : key)
	for (var/client/target in clients)
		if (target.is_preference_enabled(/datum/client_preference/show_ooc))
			var/display_name = key
			if (holder && holder.rank != "HHost")
				if (holder.fakekey)
					if (target.holder)
						display_name = "[holder.fakekey]/([key])"
					else
						display_name = holder.fakekey
				else
					display_name = "<span class = 'ping'>[holder.OOC_rank()]</span> [display_name]"

			to_chat(target, "<span class='ooc'><span class='[ooc_style]'>" + create_text_tag("ooc", "OOC:", target) + " <EM>[display_name]:</EM> [chat_translate_mark(msg, TRUE, target == src ? null : public_sender, TRUE)]</span></span>")

	if (agent_characters.len)
		var/discord_name = key
		if (holder && holder.rank != "HHost")
			if (holder.fakekey)
				discord_name = holder.fakekey
			else
				discord_name = "<span class = 'ping'>[holder.OOC_rank()]</span> [discord_name]"
		discord_players_hear("<span class='ooc'><span class='[ooc_style]'><b>OOC:</b> <EM>[discord_name]:</EM> [chat_translate_mark(msg, TRUE, public_sender, TRUE)]</span></span>")

	region_ooc_outbound(src, region_msg, ooc_style)

/// Player verb: sends msg as local OOC, seen only by those in view.
/client/verb/looc(msg as text)
	set name = "LOOC"
	set desc = "Local OOC, seen only by those in view."
	set category = "OOC"

	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, "<span class='danger'>Speech is currently admindisabled.</span>")
		return

	if (!mob)
		return

	if (IsGuestKey(key))
		to_chat(src, "Guests may not use OOC.")
		return

	msg = sanitize(msg)
	if (!msg)
		return

	if (!is_preference_enabled(/datum/client_preference/show_looc))
		to_chat(src, "<span class='danger'>You have LOOC muted.</span>")
		return

	if (quickBan_isbanned("OOC"))
		to_chat(src, "<span class = 'danger'>You're banned from OOC.</span>")
		return

	if (!holder)
		if (!config.looc_allowed)
			to_chat(src, "<span class='danger'>LOOC is globally muted.</span>")
			return
		if (!config.dooc_allowed && (mob.stat == DEAD))
			to_chat(usr, "<span class='danger'>OOC for dead mobs has been turned off.</span>")
			return
		if (prefs.muted & MUTE_OOC)
			to_chat(src, "<span class='danger'>You cannot use OOC (muted).</span>")
			return
		if (handle_spam_prevention(msg, MUTE_OOC))
			return
		if (findtext(msg, "byond://"))
			to_chat(src, "<b>Advertising other servers is not allowed.</b>")
			log_admin("[key_name(src)] has attempted to advertise in OOC: [msg]")
			message_admins("[key_name_admin(src)] has attempted to advertise in OOC: [msg]", key_name_admin(src))
			return

	log_ooc("(LOCAL) [mob.name]/[key] : [msg]")

	var/mob/source = mob.get_looc_source()

	var/display_name = key
	if (holder && holder.fakekey)
		display_name = holder.fakekey
	if (mob.stat != DEAD)
		display_name = mob.name
	var/translate_sender = null
	if (ishuman(mob) && mob.stat != DEAD)
		var/mob/living/human/H = mob
		translate_sender = H.chat_translate_ic_sender(display_name)
	else if (mob.stat == DEAD)
		translate_sender = chat_translate_ooc_sender(display_name)

	var/turf/T = get_turf(source)
	var/list/listening = list()
	var/list/listening_discord = list()
	listening |= src	// We can always hear ourselves.

		// This is essentially a copy/paste from living/say() the purpose is to get mobs inside of objects without recursing through
		// the contents of every mob and object in get_mobs_or_objects_in_view() looking for PAI's inside of the contents of a bag inside the
		// contents of a mob inside the contents of a welded shut locker we essentially get a list of turfs and see if the mob is on one of them.

	if (T)
		var/list/hear = hear(7,T)
		var/list/hearturfs = list()

		for (var/I in hear)
			if (ismob(I))
				var/mob/M = I
				if (M.client)
					listening |= M.client
				else if (discord_play_session(M))
					listening_discord |= M
				if (M.locs.len)
					hearturfs[M.locs[1]] = TRUE
			else if (isobj(I))
				var/obj/O = I
				if (O.locs.len)
					hearturfs[O.locs[1]] = TRUE

		for (var/mob/M in player_list)
			if (!M.is_preference_enabled(/datum/client_preference/show_looc))
				continue
			if (M.loc && M.locs.len && hearturfs[M.locs[1]])
				if (M.client)
					listening |= M.client
				else if (discord_play_session(M))
					listening_discord |= M

		if (agent_characters.len)
			for (var/mob/M in agent_characters)
				if (M.loc && M.locs.len && hearturfs[M.locs[1]] && discord_play_session(M))
					listening_discord |= M


	for (var/client/t in listening)
		var/admin_stuff = ""
		var/prefix = ""
		if (t in admins)
			admin_stuff += "/([key])"
			if (t != src)
				admin_stuff += "([admin_jump_link(mob, t.holder)])"
		to_chat(t, "<span class='ooc'><span class='looc'>" + create_text_tag("looc", "LOOC:", t) + " <span class='prefix'>[prefix]</span><EM>[display_name][admin_stuff]:</EM> [chat_translate_mark(msg, TRUE, t == src ? null : translate_sender, TRUE)]</span></span>")
		if (t.mob)
			t.mob.show_chat_overlay(mob, "[key] (LOOC): [msg]", "#A8D8FF")

	for (var/mob/DM in listening_discord)
		to_chat(DM, "<span class='ooc'><span class='looc'><b>LOOC:</b> <EM>[display_name]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")

	for (var/client/adm in admins)	//Now send to all admins that weren't in range.
		if (!(adm in listening))
			var/admin_stuff = "/([key])([admin_jump_link(mob, adm.holder)])"
			var/prefix = "(R)"

			to_chat(adm, "<span class='ooc'><span class='looc'>" + create_text_tag("looc", "LOOC:", adm) + " <span class='prefix'>[prefix]</span><EM>[display_name][admin_stuff]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")
			if (adm.mob)
				adm.mob.show_chat_overlay(mob, "[key] (LOOC): [msg]", "#A8D8FF")

/// Returns the mob whose location local OOC is measured from. Itself by default.
/mob/proc/get_looc_source()
	return src
