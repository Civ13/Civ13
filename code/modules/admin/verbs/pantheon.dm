// Divine Patron > Pantheon: the gods, their domains and standing, handover,
// retiring and the divine log (code/modules/divine/pantheon.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/pantheon_menu()
	if (!divine_rights())
		return
	var/list/mine = divine_identity_of(ckey)
	var/god = mine ? divine_book_key(mine["name"]) : null
	if (god)
		pantheon_god(god)
	// A God-role player (divine_god_role.dm) shapes only their own god: no list
	// of who plays which god, no handover or retiring.
	var/staff = divine_staff_client(src)
	var/list/actions = staff ? list("List the pantheon", "Divine log") : list("Divine log")
	if (god && !pantheon_god_fallen(god))
		actions += list("Set my domains", "Set my ethos", "Set my sigil", "Set my colour", "Set my avatar look", "Name alerts", "Set a relation")
		if (staff)
			actions += list("Hand over my god", "Retire my god")
	if (check_rights(R_PERMISSIONS, FALSE))
		actions += list("Answer a rising", "Give a god player a god", "Hand over a god", "Retire a god", "Restore a god")
	if (!staff && !god)
		to_chat(src, SPAN_WARNING("Staff have not given you a god yet."))
		return
	var/action = input(src, god ? "You play [divine_label_for(god)] ([pantheon_status(god)])." : "You play no god. Set your divine name first.", "Pantheon") as null|anything in actions
	if (!action || !divine_rights())
		return
	switch (action)
		if ("List the pantheon")
			pantheon_list_page()
		if ("Divine log")
			var/list/options = staff ? list("Every god") : list()
			for (var/key in pantheon_all_gods())
				if (staff || key == god)
					options[divine_label_for(key)] = key
			var/picked = input(src, "Whose acts?", "Divine log") as null|anything in options
			if (!picked)
				return
			var/list/lines = list()
			for (var/list/row in divine_log_entries(options[picked], 40))
				lines += divine_log_line(row, staff)
			to_chat(src, "<b>Divine log, newest first ([picked]):</b><br>[lines.len ? jointext(lines, "<br>") : "nothing yet"]")
		if ("Set my domains")
			var/wait = pantheon_domains_wait(god)
			if (wait)
				to_chat(src, SPAN_WARNING("You chose your domains recently. You can change them again in [wait] day\s."))
				return
			var/list/row = pantheon_god(god)
			var/list/domains = islist(row["domains"]) ? row["domains"].Copy() : list()
			var/most = pantheon_domain_limit(god)
			while (TRUE)
				var/list/options = list("Done")
				for (var/d in pantheon_domains())
					options["[(d in domains) ? "\[x\]" : "\[ \]"] [d]"] = d
				var/picked = input(src, "Pick up to [most] domain\s. Each gives you an act no other domain has, and you keep your choice for [god_balance_num("domain_change_days", 30)] days. Players see them beside your name when they pray. Now: [domains.len ? english_list(domains) : "none"].", "Domains") as null|anything in options
				if (!picked || !divine_rights())
					return
				if (picked == "Done")
					break
				var/d = options[picked]
				if (d in domains)
					domains -= d
				else if (domains.len < most)
					domains += d
				else
					to_chat(src, SPAN_WARNING("You can have at most [most] domain\s. Untick one first."))
			if (pantheon_set(god, "domains", domains, ckey))
				to_chat(src, SPAN_NOTICE("Domains saved: [domains.len ? english_list(domains) : "none"]."))
		if ("Set my ethos", "Set my sigil", "Set my colour")
			var/field = action == "Set my ethos" ? "ethos" : (action == "Set my sigil" ? "sigil" : "colour")
			var/list/options = field == "ethos" ? pantheon_ethos_list() : (field == "sigil" ? pantheon_sigils() : pantheon_colours())
			var/picked = input(src, field == "ethos" ? "Players see your ethos at altars. A benevolent god pays less to help and more to harm, a malign god the reverse." : "Shown to staff and in the god's own windows.", "Pantheon") as null|anything in options
			if (picked && divine_rights() && pantheon_set(god, field, picked, ckey))
				to_chat(src, SPAN_NOTICE("Your [field] is now [picked]."))
		if ("Set my avatar look")
			pantheon_look_menu(god) // divine_avatar_look.dm
		if ("Name alerts")
			var/list/row = pantheon_god(god)
			var/list/modes = list("Off" = "off", "Only when followers say it" = "followers", "When anyone says it" = "all")
			var/picked = input(src, "Get a quiet line when someone says [row["name"]] aloud or in a prayer? Now: [row["alerts"] ? row["alerts"] : "off"].", "Name alerts") as null|anything in modes
			if (picked && divine_rights() && pantheon_set(god, "alerts", modes[picked], ckey))
				to_chat(src, SPAN_NOTICE("Name alerts: [lowertext(picked)]."))
		if ("Set a relation")
			var/list/options = list()
			for (var/key in pantheon_all_gods())
				if (key != god && !pantheon_god_fallen(key))
					options["[divine_label_for(key)] (now [pantheon_relation(god, key)])"] = key
			if (!options.len)
				to_chat(src, SPAN_NOTICE("There is no other god."))
				return
			var/picked = input(src, "Which god?", "Relations") as null|anything in options
			var/other = options[picked]
			if (!other)
				return
			var/want = input(src, "Rival and neutral take effect at once. Allied and feud need [divine_label_for(other)] to ask the same.", "Relations") as null|anything in pantheon_relation_states()
			if (!want || !divine_rights())
				return
			var/now = pantheon_want_relation(god, other, want, ckey)
			to_chat(src, SPAN_NOTICE(now == want ? "You are now [want] with [divine_label_for(other)]." : "You asked to be [want] with [divine_label_for(other)]. You stay [now] until it agrees."))
		if ("Hand over my god", "Hand over a god")
			var/target_god = god
			if (action == "Hand over a god")
				var/list/options = list()
				for (var/key in pantheon_all_gods())
					options[divine_label_for(key)] = key
				var/picked = input(src, "Hand over which god?", "Pantheon") as null|anything in options
				target_god = options[picked]
			if (!target_god)
				return
			var/list/takers = list()
			for (var/client/C in clients)
				if (divine_client_allowed(C) && C.ckey != pantheon_player(target_god)) // staff or God-role players
					var/list/theirs = divine_identity_of(C.ckey)
					if (!theirs || divine_book_key(theirs["name"]) == target_god)
						takers["[C.key][divine_staff_client(C) ? "" : " (god player)"]"] = C.ckey
			if (!takers.len)
				to_chat(src, SPAN_WARNING("No online staff member or god player without a god of their own can take it."))
				return
			var/picked = input(src, "Who plays [divine_label_for(target_god)] from now on? They keep its faiths, followers, book and reserve.", "Hand over") as null|anything in takers
			if (!picked || !divine_rights() || alert(src, "Hand [divine_label_for(target_god)] to [picked]? You stop playing it.", "Hand over", "Hand over", "Cancel") != "Hand over")
				return
			if (pantheon_handover(target_god, takers[picked], ckey))
				to_chat(src, SPAN_NOTICE("[divine_label_for(target_god)] is now played by [picked]."))
				var/client/C = directory[takers[picked]]
				if (C)
					to_chat(C, SPAN_NOTICE("[key] handed you the god [divine_label_for(target_god)]. Divine Patron > Speak as a god to take it up."))
			else
				to_chat(src, SPAN_WARNING("The handover failed."))
		if ("Answer a rising")
			divine_rising_staff_menu() // divine_rising.dm
		if ("Give a god player a god")
			pantheon_give_god_player() // a new god for a God-role player
		if ("Retire my god", "Retire a god")
			var/target_god = god
			if (action == "Retire a god")
				var/list/options = list()
				for (var/key in pantheon_all_gods())
					if (!pantheon_god_fallen(key))
						options[divine_label_for(key)] = key
				var/picked = input(src, "Retire which god?", "Pantheon") as null|anything in options
				target_god = options[picked]
			if (!target_god || alert(src, "Retire [divine_label_for(target_god)]? Its faiths fall away after 3 days and its followers' gifts go dormant (they keep what they know).", "Retire", "Retire", "Cancel") != "Retire" || !divine_rights())
				return
			if (pantheon_fall(target_god, ckey))
				to_chat(src, SPAN_NOTICE("[divine_label_for(target_god)] has fallen."))
		if ("Restore a god")
			var/list/options = list()
			for (var/key in pantheon_all_gods())
				if (pantheon_god_fallen(key))
					options[divine_label_for(key)] = key
			if (!options.len)
				to_chat(src, SPAN_NOTICE("No god has fallen."))
				return
			var/picked = input(src, "Restore which god? Faiths that already fell away stay ordinary religions.", "Pantheon") as null|anything in options
			if (picked && check_rights(R_PERMISSIONS) && pantheon_restore(options[picked], ckey))
				to_chat(src, SPAN_NOTICE("[picked] is back in the pantheon."))

// Every god, for staff: who plays it, its standing and how recently it acted.
/client/proc/pantheon_list_page()
	var/list/lines = list()
	var/list/gods = pantheon_all_gods()
	for (var/key in gods)
		var/list/row = pantheon_god(key, FALSE)
		if (!row)
			continue
		var/list/bits = list()
		bits += pantheon_status(key)
		bits += islist(row["domains"]) && length(row["domains"]) ? english_list(row["domains"]) : "no domains"
		bits += row["ethos"]
		if (row["sigil"])
			bits += "sigil [row["sigil"]]"
		if (row["colour"])
			bits += "colour [row["colour"]]"
		var/player = pantheon_player(key)
		bits += player ? "played by [player]" : "no player"
		if (isnum(row["last_played"]))
			bits += "last acted [time2text(row["last_played"], "YYYY-MM-DD")]"
		var/list/rels = list()
		for (var/other in gods)
			if (other != key)
				var/state = pantheon_relation(key, other)
				if (state != "neutral")
					rels += "[state] with [divine_label_for(other)]"
		if (rels.len)
			bits += english_list(rels)
		lines += "<b>[divine_label_for(key)]</b>: [jointext(bits, "; ")]"
	to_chat(src, "<b>The pantheon:</b><br>[lines.len ? jointext(lines, "<br>") : "no gods yet"]")

// Staff with permission rights name a new god for a God-role player
// (divine_god_role.dm) who plays none yet. An existing god goes to them with
// Hand over a god instead. The player can't rename it themselves.
/client/proc/pantheon_give_god_player()
	if (!check_rights(R_PERMISSIONS))
		return
	var/list/players = list()
	for (var/who in divine_god_role)
		if (!divine_identity_of(who))
			players[who] = who
	if (!players.len)
		to_chat(src, SPAN_WARNING("Every god player already plays a god. Give someone the God rank in the Permissions Panel first, or hand them an existing god."))
		return
	var/who = input(src, "Which god player? (God rank, no staff rights)", "Pantheon") as null|anything in sortList(players)
	if (!who)
		return
	var/name = divine_clean_name(input(src, "The god's name, as players see it when they pray.", "Pantheon") as text|null, 40)
	if (!name || !check_rights(R_PERMISSIONS))
		return
	if (pantheon_player(name) || pantheon_god_fallen(name))
		to_chat(src, SPAN_WARNING("[name] already exists. Use Hand over a god or Restore a god."))
		return
	var/title = divine_clean_name(input(src, "Its title, shown after the name (for example The Weaver). Leave empty for none.", "Pantheon") as text|null, 60)
	if (!check_rights(R_PERMISSIONS) || divine_identity_of(who) || !divine_god_role_has(who))
		return
	if (!divine_set_identity(who, name, title) || !pantheon_god(name))
		to_chat(src, SPAN_WARNING("The god could not be saved."))
		return
	divine_log_add(name, ckey, "given", who, 0, "now played by god player [who]")
	to_chat(src, SPAN_NOTICE("[who] now plays [divine_label_for(name)]."))
	log_admin("[key_name(src)] gave the god player [who] the new god [name].")
	var/client/C = directory[who]
	if (C)
		to_chat(C, SPAN_NOTICE("Staff gave you the god [divine_label_for(name)]. Divine Patron > Speak as a god to take it up."))

// Pantheon > Set my avatar look (code/modules/divine/divine_avatar_look.dm).
/client/proc/pantheon_look_menu(god)
	var/list/names = list("body" = "Body", "skin" = "Skin", "hair" = "Hair", "hair_colour" = "Hair colour", "beard" = "Beard", "eyes" = "Eyes")
	while (divine_rights() && god)
		var/list/look = divine_look_of(god) || list()
		var/list/options = list()
		for (var/field in divine_look_fields())
			options["[names[field]]: [look[field] ? look[field] : "default"]"] = field
		options["Done"] = "done"
		var/picked = input(src, "Your avatar takes this look when it next walks.", "Avatar look") as null|anything in options
		var/field = options[picked]
		if (!field || field == "done" || !divine_rights())
			return
		var/list/values
		switch (field)
			if ("body")
				values = list("male", "female")
			if ("skin")
				values = divine_look_skins()
			if ("hair")
				values = hair_styles_list
			if ("beard")
				values = facial_hair_styles_list
			else
				values = divine_look_colours()
		var/list/choices = list("Default")
		for (var/v in values)
			choices += v
		var/value = input(src, "[names[field]]:", "Avatar look") as null|anything in choices
		if (!value || !divine_rights())
			continue
		if (!divine_look_set(god, field, value == "Default" ? null : value, ckey))
			to_chat(src, SPAN_WARNING("That can't be used."))
