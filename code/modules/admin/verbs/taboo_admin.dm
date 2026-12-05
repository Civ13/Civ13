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

// Divine Patron > Taboo stances: how this god regards each taboo path
// (code/modules/divine/taboo_thresholds.dm). Forbidden is the default.
/client/proc/taboo_edit_stances(claim)
	if (!check_rights(R_ADMIN) || !claim)
		return
	var/list/paths = taboo_paths()
	var/list/current = list()
	for (var/path in paths)
		current[path] = taboo_stance(claim, path)
	while (TRUE)
		var/list/menu = list()
		for (var/path in paths)
			menu["[paths[path]] - [current[path]]"] = path
		menu["Done"] = "done"
		var/pick = input(usr, "How [divine_label_for(claim)] regards each taboo path. Tolerated halves its Stain and you are not told of its thresholds; sanctioned also feeds a tied repository of yours for each act.", "Taboo stances") as null|anything in menu
		var/path = menu[pick]
		if (!path || path == "done")
			break
		var/how = input(usr, "[paths[path]] is...", "Taboo stances") as null|anything in list("forbidden", "tolerated", "sanctioned")
		if (how)
			current[path] = how
	if (!check_rights(R_ADMIN) || divine_claim_of(src) != claim)
		return
	var/list/L = taboo_stances_load(TRUE)
	var/list/row = list()
	for (var/path in current)
		if (current[path] != "forbidden")
			row[path] = current[path]
	if (row.len)
		L[claim] = row
	else
		L -= claim
	taboo_stances_save()
	to_chat(src, SPAN_NOTICE("Taboo stances saved."))
	log_admin("[key_name(src)] as [claim] set taboo stances: [json_encode(row)].")

// Divine Patron > Renounce a follower (taboo magic plan, PR 8): the god turns
// away from a follower for any reason. Like Release they keep what they were
// taught, their repositories, ties and altars; everything that needs a god
// lies dormant until the same or another god takes them in. Taboo paths and
// Stain are not god-given and keep working. They are told only that their god
// has turned away.
/client/proc/taboo_renounce_follower(claim)
	if (!claim || !check_rights(R_ADMIN))
		return
	var/mob/living/human/H = divine_pick_human("Renounce which follower of [divine_label_for(claim)]?", claim)
	if (!H || divine_claim_of(src) != claim || divine_book_key(H.divine_patron) != claim)
		return
	if (alert(usr, "Renounce [H.real_name]? They keep what they were taught, unused until a god takes them in.", "Renounce a follower", "Renounce", "Cancel") != "Renounce")
		return
	if (QDELETED(H) || divine_claim_of(src) != claim || divine_book_key(H.divine_patron) != claim)
		return
	if (H.divine_covenant)
		H.divine_break_covenant()
	H.divine_patron = null
	H.divine_renounced_by = claim // divine_favour.dm: it may still send disfavour
	H.divine_refresh_verbs()
	to_chat(H, CHAT_TYPED(CHAT_PRAYER, "<span class='warning'><i>You feel your god turn away from you.</i></span>"))
	to_chat(src, SPAN_NOTICE("You have renounced [H.real_name]."))
	taboo_staff_note("[key_name(H)] was renounced by [claim] (Stain [H.taboo_stain]).")
	log_admin("[key_name(src)] as [claim] renounced [key_name(H)].")
