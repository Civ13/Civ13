/client/var/showed_adminhelp_popup = FALSE

/// Player verb to send an adminhelp message to the admins, unless muted or speech is disabled.
/client/verb/adminhelp()
	set category = "Help!"
	set name = "Adminhelp"

	if (say_disabled)	//This is here to try to identify lag problems
		to_chat(usr, "<span class = 'red'>Speech is currently admin-disabled.</span>")
		return

	//handle muting and automuting
	if (prefs.muted & MUTE_ADMINHELP)
		to_chat(src, "<span class = 'red'>Error: Admin-PM: You cannot send adminhelps (Muted).</span>")
		return

	if (!showed_adminhelp_popup)
		alert(src, "If you are experiencing a bug, please try: a) relogging b) following the instructions in the MOTD and c) using the 'Clear Cache' verb in the OOC tab, before asking admins. If you are reporting a bug, please use Help > Report bug in the menu bar. Gameplay questions go in mentorhelp, not adminhelp.")
		showed_adminhelp_popup = TRUE

	adminhelped = TRUE //Determines if they get the message to reply by clicking the name.

	var/msg = input(src, "What do you need help with? Type nothing to cancel.") as text

	if (handle_spam_prevention(msg,MUTE_ADMINHELP))
		return

	//clean the input msg
	if (!msg)
		return

	msg = sanitize(msg)
	if (!msg)
		return

	if (!mob) //this doesn't happen
		return

	//show it to the person adminhelping too
	to_chat(src, "<span class = 'notice'>PM to-<b>Admins </b>: [msg]</span>")
	if (config.discordurl)
		to_chat(src, "<i>If no admins are online, please ping @Admin <a href = '[config.discordurl]'>in the discord</a>.</i>")
	log_admin("HELP: [key_name(src)]: [msg]")
	discord_ahelp_log(key_name(src),msg,holder ? TRUE : FALSE)
	ahelp_ticket_note(src, "ahelp", key_name(src), msg, holder ? TRUE : FALSE)
	msg = "<span class = 'notice'><b><font color=red>Request for Help: </span>[get_options_bar(mob, 2, TRUE, TRUE)]:</b> [msg]</span>"
	var/mentormsg = "<span class = 'notice'><b><font color=red>Request for Help:</b> [msg]</span>"

	// Admins also see the player's hidden karma; mods and mentors do not.
	var/karma_msg = msg
	var/karma_ckey = karma_mob_ckey(mob)
	if (karma_ckey)
		karma_msg = replacetext(msg, ":</b>", "[karma_staff_badge(karma_ckey)]:</b>")
	for (var/client/X in admins)
		if ((R_ADMIN|R_MOD) & X.holder.rights)

			if (X.is_preference_enabled(/datum/client_preference/holder/play_adminhelp_ping))
				X << 'sound/effects/adminhelp.ogg'
			to_chat(X, CHAT_TYPED(CHAT_ADMIN, (R_ADMIN & X.holder.rights) ? karma_msg : msg))
		else if (R_MENTOR & X.holder.rights)
			if (X.is_preference_enabled(/datum/client_preference/holder/play_adminhelp_ping))
				X << 'sound/effects/adminhelp.ogg'
			to_chat(X, CHAT_TYPED(CHAT_ADMIN, mentormsg))
