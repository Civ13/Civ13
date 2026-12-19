// Proc browser: lists every proc and verb an admin can call on a target, or the
// admin's own verbs, with the argument list and description of each.
// The names come from the compiled world itself (typesof("<type>/proc") up the
// parent_type chain), so the list is always complete. Arguments and descriptions
// come from proc_index.json, which scripts/build_proc_index.py builds from the
// same `///` doc comments the API reference reads; it is embedded in the .rsc
// and decoded the first time an admin opens the browser.

/// The decoded description index, keyed "<type>:<proc name>" ("" type for global procs); null until first use.
/var/list/proc_browser_index = null

/// Returns the proc description index, loading it on first use. Each value is `list(args, description)`, with the display name third for verbs that set one.
/proc/proc_browser_index()
	if (!proc_browser_index)
		var/list/decoded = null
		var/text = file2text('code/modules/admin/callproc/proc_index.json')
		if (text)
			decoded = json_decode(text)
		proc_browser_index = islist(decoded) ? decoded : list()
	return proc_browser_index

/// The type itself, then each parent type up to the root, most derived first.
/proc/proc_browser_type_chain(type)
	var/list/chain = list()
	var/current = type
	while (current && chain.len < 64)
		chain += current
		if (!ispath(current, /datum) || current == /datum)
			break
		var/datum/probe = current
		current = initial(probe.parent_type)
	return chain

/// The indexed entry for proc `name` seen from `chain`: the most derived documented definition wins.
/proc/proc_browser_lookup(list/chain, name)
	var/list/index = proc_browser_index()
	for (var/type in chain)
		var/list/entry = index["[type]:[name]"]
		if (entry)
			return entry
	return null

/// The last path segment of a proc path: "/obj/proc/open" -> "open".
/proc/proc_browser_proc_name(path)
	var/text = "[path]"
	var/slash = findlasttext(text, "/")
	return slash ? copytext(text, slash + 1) : text

/// One browser row as the window's script reads it.
/proc/proc_browser_row(name, display, group, kind, args, desc, href)
	return list("n" = name, "d" = display, "t" = group, "k" = kind, "a" = args, "x" = desc, "h" = href)

/// Rows for every proc and verb callable on `target`, grouped by the type that first declares it.
/proc/proc_browser_target_rows(datum/target)
	var/list/rows = list()
	var/list/seen = list()
	var/list/chain = proc_browser_type_chain(target.type)
	var/ref = "\ref[target]"
	for (var/type in chain)
		for (var/kind in list("proc", "verb"))
			for (var/path in typesof("[type]/[kind]"))
				var/name = proc_browser_proc_name(path)
				if (seen[name])
					continue
				seen[name] = TRUE
				var/list/entry = proc_browser_lookup(chain, name)
				var/href = "byond://?_src_=vars;[HrefToken()];proc_browser_call=[ref];proc_name=[url_encode(name)]"
				rows += list(proc_browser_row(name, entry && entry.len >= 3 ? entry[3] : "", "[type]", kind,
					entry ? entry[1] : null, entry ? entry[2] : "", href))
	return rows

/// Rows for every global proc.
/proc/proc_browser_global_rows()
	var/list/rows = list()
	var/list/index = proc_browser_index()
	for (var/path in typesof("/proc"))
		var/name = proc_browser_proc_name(path)
		var/list/entry = index[":[name]"]
		var/href = "byond://?_src_=vars;[HrefToken()];proc_browser_call=global;proc_name=[url_encode(name)]"
		rows += list(proc_browser_row(name, "", "", "proc", entry ? entry[1] : null, entry ? entry[2] : "", href))
	return rows

/// Rows for the admin verbs `C` has, grouped by verb category.
/proc/proc_browser_verb_rows(client/C)
	var/list/rows = list()
	var/list/seen = list()
	for (var/procpath/P in C.verbs)
		if (seen["[P]"])
			continue
		seen["[P]"] = TRUE
		var/text = "[P]"
		var/owner_end = findtext(text, "/proc/")
		if (!owner_end)
			owner_end = findtext(text, "/verb/")
		if (!owner_end)
			continue
		var/owner = copytext(text, 1, owner_end)
		if (owner != "/client" && owner != "/datum/admins")
			continue
		var/category = P.category ? "[P.category]" : "Other"
		var/name = proc_browser_proc_name(text)
		var/list/entry = proc_browser_index()["[owner]:[name]"]
		var/desc = P.desc && P.desc != P.name ? "[P.desc]" : ""
		if (!desc && entry)
			desc = entry[2]
		var/href = "byond://?_src_=vars;[HrefToken()];proc_browser_verb=[url_encode(text)]"
		rows += list(proc_browser_row(name, P.name ? "[P.name]" : "", category, "verb", entry ? entry[1] : null, desc, href))
	return rows

/// Shows the browser window with `rows` to `user`.
/proc/proc_browser_show(mob/user, title, subtitle, mode, group_label, list/rows, manual)
	var/list/data = list("title" = title, "subtitle" = subtitle, "mode" = mode, "rows" = rows,
		"manual" = manual ? manual : "", "group_label" = group_label)
	var/page = file2text('code/modules/admin/callproc/proc_browser.html')
	// The JSON sits inside a script block, so "</" must not close it early.
	var/json = replacetext(json_encode(data), "</", "<\\/")
	page = replacetext(page, "/*PROC_BROWSER_DATA*/null", json)
	user << browse(page, "window=proc_browser;size=640x760")

/// Opens the proc browser on `target` for this admin.
/client/proc/proc_browser_open(datum/target)
	if (!check_rights(R_DEBUG)) return
	if (config.debugparanoid && !check_rights(R_ADMIN)) return
	if (!target)
		return
	var/list/rows = proc_browser_target_rows(target)
	var/manual = "byond://?_src_=vars;[HrefToken()];proc_browser_manual=\ref[target]"
	proc_browser_show(usr, "[target] ([target.type])", "Procs and verbs callable on this object, nearest type first", "procs", "Defined on", rows, manual)

/// Lists every global proc with its arguments and description, and calls the one picked.
/client/proc/proc_browser_global()
	set category = "Debug"
	set name = "Global Proc Browser"
	set desc = "Browse every global proc with its arguments and description, and call one."
	if (!check_rights(R_DEBUG)) return
	if (config.debugparanoid && !check_rights(R_ADMIN)) return
	proc_browser_show(usr, "Global procs", "Every global proc in the game", "global", "", proc_browser_global_rows(), "byond://?_src_=vars;[HrefToken()];proc_browser_manual=global")

/// Lists every admin verb you have, by category, with its description, and runs the one picked.
/client/proc/proc_browser_debug_menu()
	set category = "Debug"
	set name = "Debug Menu"
	set desc = "Browse all your admin and debug verbs with their descriptions, and run one."
	if (!check_rights(0)) return
	proc_browser_show(usr, "Admin and debug verbs", "Every admin verb you have, by category", "verbs", "Category", proc_browser_verb_rows(src), "")

/// Handles the browser's links; called from the View Variables Topic handler.
/client/proc/proc_browser_topic(list/href_list)
	if (href_list["proc_browser_call"])
		if (!check_rights(R_DEBUG)) return
		var/name = href_list["proc_name"]
		if (href_list["proc_browser_call"] == "global")
			var/list/entry = proc_browser_index()[":[name]"]
			callproc_targetpicked(0, null, name, entry ? entry[1] : "")
			return
		var/datum/D = locate(href_list["proc_browser_call"])
		if (!istype(D) && !istype(D, /client))
			to_chat(usr, "That target no longer exists.")
			return
		var/list/entry = proc_browser_lookup(proc_browser_type_chain(D.type), name)
		callproc_targetpicked(1, D, name, entry ? entry[1] : "")
		return
	if (href_list["proc_browser_manual"])
		if (!check_rights(R_DEBUG)) return
		if (href_list["proc_browser_manual"] == "global")
			callproc_targetpicked(0, null)
			return
		var/datum/D = locate(href_list["proc_browser_manual"])
		if (!istype(D) && !istype(D, /client))
			to_chat(usr, "That target no longer exists.")
			return
		callproc_targetpicked(1, D)
		return
	if (href_list["proc_browser_verb"])
		var/procpath/P = text2path(href_list["proc_browser_verb"])
		if (!P || !(P in verbs) || !P.name)
			to_chat(usr, "You do not have that verb.")
			return
		// Run it as if typed, so BYOND asks for its arguments the usual way.
		winset(src, null, list2params(list("command" = replacetext("[P.name]", " ", "-"))))
