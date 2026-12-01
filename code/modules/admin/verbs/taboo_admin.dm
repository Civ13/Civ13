// Divine Patron > List the stained: every character in this world with taboo
// acts, titles or Stain, plus the recent taboo log (code/modules/divine/taboo_core.dm).
// Hidden mechanic: keep it out of changelog lines and the wiki.

/client/proc/taboo_list_stained()
	if (!check_rights(R_ADMIN))
		return
	var/list/lines = list()
	var/list/path_names = taboo_paths()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || (!length(H.taboo_acts) && !length(H.taboo_titles) && H.taboo_stain <= 0))
			continue
		var/list/paths = list()
		for (var/path in path_names)
			var/count = H.taboo_path_acts(path)
			if (count)
				paths += "[path_names[path]] [count] ([H.taboo_path_distinct(path)] distinct)"
		var/list/titles = list()
		for (var/id in H.taboo_titles)
			titles += taboo_title_name(id)
		lines += "[H.real_name] ([H.ckey ? H.ckey : "no player"])[H.divine_patron ? ", follows [H.divine_patron]" : ""]: Stain [H.taboo_stain]; [paths.len ? english_list(paths) : "no acts"]; titles: [titles.len ? english_list(titles) : "none"]"
	var/list/ledger = taboo_ledger_load()
	var/list/flagged = list()
	for (var/account in ledger)
		var/list/row = ledger[account]
		if (islist(row) && islist(row["flags"]))
			for (var/other in row["flags"])
				flagged += "[account] / [other]"
	to_chat(src, "<b>Taboo walkers in this world[taboo_enabled() ? "" : " (taboo is switched off in config/taboo_balance.json)"]:</b><br>[lines.len ? jointext(lines, "<br>") : "none"]")
	if (flagged.len)
		to_chat(src, "<b>Accounts flagged for counting acts against each other:</b> [jointext(flagged, ", ")]")
	if (length(taboo_recent))
		to_chat(src, "<b>Recent taboo acts:</b><br>[jointext(taboo_recent, "<br>")]")
