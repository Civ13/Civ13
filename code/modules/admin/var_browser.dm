// Searchable browsers for the world's global variables and world variables,
// plus the Game Panel's proc and debug entries. The rows use the proc browser
// window (proc_browser.html) in its "vars" mode.

/// The kind label a variable browser row shows for `value`.
/proc/var_browser_kind(value)
	if (isnull(value))
		return "Null"
	if (isnum(value))
		return "Number"
	if (istext(value))
		return "Text"
	if (islist(value))
		return "List"
	if (ispath(value))
		return "Type path"
	if (isdatum(value) || isclient(value))
		return "Datum"
	return "Other"

/// A short plain-text preview of `value` for a variable browser row.
/proc/var_browser_preview(value)
	var/text
	if (isnull(value))
		text = "null"
	else if (istext(value))
		text = "\"[value]\""
	else if (islist(value))
		var/list/L = value
		text = "list ([L.len] item[L.len == 1 ? "" : "s"])"
	else if (isdatum(value))
		var/datum/D = value
		text = "[D] ([D.type])"
	else
		text = "[value]"
	if (length(text) > 160)
		text = copytext(text, 1, 158) + "..."
	return text

/// Rows for every global variable, or every world variable when `world_vars` is set.
/datum/admins/proc/var_browser_rows(world_vars)
	var/list/rows = list()
	var/list/source = world_vars ? world.vars : global.vars
	var/key = world_vars ? "modify_world_var" : "modify_global"
	for (var/name in source)
		var/value = source[name]
		var/kind = var_browser_kind(value)
		var/view = "byond://?src=\ref[src];var_browser_view=[world_vars ? "world" : "global"];var_name=[url_encode(name)]"
		var/edit = ""
		if (!islist(value) && !isdatum(value) && !isclient(value) && !(world_vars && new_z_dimension_variable(name)))
			edit = "byond://?src=\ref[src];[key]=1;var_name=[url_encode(name)]"
		rows += list(list("n" = "[name]", "t" = kind, "k" = kind, "x" = var_browser_preview(value), "h" = view, "e" = edit))
	return rows

/// Shows the global (or world, when `world_vars` is set) variable browser to the admin.
/datum/admins/proc/var_browser_show(world_vars)
	if (!check_rights(R_DEBUG)) return
	var/title = world_vars ? "World variables" : "Global variables"
	var/subtitle = world_vars ? "Every variable of the world object" : "Every global variable in the game"
	var/manual = "byond://?src=\ref[src];[world_vars ? "modify_world_var" : "debug_global"]=1"
	proc_browser_show(usr, title, subtitle, "vars", "Kind", var_browser_rows(world_vars), manual)

/// Opens or prints the global or world variable `name` for the admin, as a browser row click does.
/datum/admins/proc/var_browser_view(world_vars, name)
	if (!check_rights(R_DEBUG)) return
	var/list/source = world_vars ? world.vars : global.vars
	if (!(name in source))
		to_chat(usr, "There is no [world_vars ? "world" : "global"] variable called [html_encode(name)].")
		return
	var/value = source[name]
	if (isdatum(value) || isclient(value) || islist(value))
		usr.client.debug_variables(value)
		return
	to_chat(usr, "[world_vars ? "world." : ""][html_encode(name)] = [html_encode(var_browser_preview(value))]")

/// Opens the proc browser on the admin's own mob or on something within seven tiles, picked from a list.
/client/proc/game_panel_proc_target()
	if (!check_rights(R_DEBUG)) return
	if (config.debugparanoid && !check_rights(R_ADMIN)) return
	var/list/choices = list("Myself ([mob])" = mob, "My client" = src)
	for (var/atom/A in range(7, mob))
		if (A == mob)
			continue
		var/label = "[A] ([A.type])"
		while (choices[label])
			label += " "
		choices[label] = A
	var/pick = input(usr, "Browse the procs of what?", "Proc Browser") as null|anything in choices
	if (!pick)
		return
	proc_browser_open(choices[pick])

/// The Game Panel's sections for this admin, leaving out the ones their rights do not cover.
/datum/admins/proc/game_panel_sections()
	var/list/sections = list()
	var/self = "byond://?src=\ref[src]"
	if (check_rights(R_SPAWN, FALSE))
		sections += list(list("title" = "Spawn", "items" = list(
			list("label" = "Create Object", "desc" = "Search every object type and spawn one or more where you stand.",
				"href" = "[self];create_object=1", "alt" = list(list("label" = "Quick", "href" = "[self];quick_create_object=1"))),
			list("label" = "Create Turf", "desc" = "Search turf types and place one under you.", "href" = "[self];create_turf=1"),
			list("label" = "Create Mob", "desc" = "Search mob types and spawn one beside you.", "href" = "[self];create_mob=1"))))
	if (check_rights(R_DEBUG, FALSE))
		sections += list(list("title" = "Procs and verbs", "items" = list(
			list("label" = "Proc Browser", "desc" = "Pick yourself or something near you, then browse and call its procs.", "href" = "[self];gp_proc_target=1"),
			list("label" = "Debug Menu", "desc" = "Every admin and debug verb you have, by category, with descriptions.", "href" = "[self];gp_debug_menu=1"),
			list("label" = "Global Proc Browser", "desc" = "Every global proc with its arguments and description; call one.", "href" = "[self];gp_global_procs=1"))))
		sections += list(list("title" = "Variables", "items" = list(
			list("label" = "Global Variable Browser", "desc" = "Search every global variable, view it, or edit a plain value.", "href" = "[self];var_browser=global"),
			list("label" = "World Variable Browser", "desc" = "Search the world object's variables, view them, or edit a plain value.", "href" = "[self];var_browser=world"),
			list("label" = "View/Debug a Global by Name", "desc" = "Type a global variable's name to inspect it.", "href" = "[self];debug_global=1"),
			list("label" = "Modify a Global by Name", "desc" = "Type a global variable's name to set it to text, a number or an empty list.", "href" = "[self];modify_global=1"),
			list("label" = "Modify a World Variable by Name", "desc" = "Type a world variable's name to change it. World dimensions cannot be changed here.", "href" = "[self];modify_world_var=1"))))
	return sections
