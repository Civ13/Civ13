// Admin tools for antagonists (code/modules/antagonists): the Antagonists panel (see, add and remove
// roles and objectives), the overlay that marks antagonists for admins, and
// the round-end report.

/// The one panel object whose Topic() handles the Antagonists window's links.
/proc/antagonist_panel()
	var/static/datum/antagonist_panel/panel = null
	if (!panel)
		panel = new
	return panel

/datum/antagonist_panel

/client/proc/cmd_admin_antagonists()
	set category = "Special"
	set name = "Antagonists"
	set desc = "See every antagonist and their objectives; add or remove roles and objectives."
	if (!check_rights(R_ADMIN))
		return
	antagonist_panel().show(src)

/// Every antagonist role an admin can hand out, by name.
/proc/antagonist_admin_kinds()
	. = list()
	for (var/path in subtypesof(/datum/antagonist))
		var/datum/antagonist/A = path
		if (initial(A.admin_addable))
			.["[initial(A.name)] ([path])"] = path
	.["Custom"] = /datum/antagonist/custom

/// Every objective kind an admin can add, by name.
/proc/antagonist_admin_objectives()
	. = list()
	for (var/path in subtypesof(/datum/objective))
		var/datum/objective/O = path
		if (initial(O.admin_addable))
			.[initial(O.name)] = path

/datum/antagonist_panel/proc/show(client/C)
	var/list/html = list("<html><head><title>Antagonists</title></head><body>")
	html += "<a href='?src=\ref[src];add_role=1'>Make someone an antagonist</a> | "
	html += "<a href='?src=\ref[src];hud=1'>[C.antagonist_hud ? "Hide" : "Show"] antagonist overlay</a> | "
	html += "<a href='?src=\ref[src];refresh=1'>Refresh</a><hr>"
	var/list/roles = antagonist_roles()
	if (!roles.len)
		html += "Nobody is an antagonist this round."
	for (var/datum/antagonist/A in roles)
		var/mob/living/L = A.owner?.current
		var/state = !L ? "no body" : (L.stat == DEAD ? "dead" : "alive")
		html += "<b>[html_encode(A.name)]</b>: [html_encode(A.owner?.name || "nobody")] ([A.owner?.key || "no key"], [state])"
		if (A.team)
			html += " - team [html_encode(A.team.name)]"
		if (L)
			html += " <a href='?_src_=holder;adminplayeropts=\ref[L]'>PP</a> <a href='?_src_=holder;adminplayerobservejump=\ref[L]'>JMP</a>"
		html += " <a href='?src=\ref[src];remove_role=[A.antag_id]'>Remove role</a>"
		html += " <a href='?src=\ref[src];add_objective=[A.antag_id]'>Add objective</a>"
		html += " <a href='?src=\ref[src];announce=[A.antag_id]'>Tell them their objectives</a>"
		var/extra = A.admin_panel_data()
		if (extra)
			html += "<br>[extra]"
		html += "<ol>"
		for (var/datum/objective/O in A.all_objectives())
			var/key = "[A.antag_id];objective=\ref[O]"
			html += "<li>[html_encode(O.explanation_text)] - [O.check_completion() ? "<font color='green'>done</font>" : "<font color='red'>not done</font>"]"
			html += " <a href='?src=\ref[src];edit_objective=[key]'>Edit</a>"
			html += " <a href='?src=\ref[src];toggle_objective=[key]'>Mark [O.check_completion() ? "not done" : "done"]</a>"
			if (O in A.objectives)
				html += " <a href='?src=\ref[src];delete_objective=[key]'>Delete</a>"
			html += "</li>"
		html += "</ol>"
	html += "</body></html>"
	C << browse(html.Join(), "window=antagonists;size=820x560")

/datum/antagonist_panel/Topic(href, list/href_list)
	if (!usr?.client || !check_rights(R_ADMIN))
		return
	var/client/C = usr.client
	if (href_list["hud"])
		C.antagonist_hud = !C.antagonist_hud
		antagonist_hud_update(C)
	else if (href_list["add_role"])
		admin_add_role(usr)
	else
		var/datum/antagonist/A = antagonist_repository().get(href_list["remove_role"] || href_list["add_objective"] || href_list["announce"] || href_list["edit_objective"] || href_list["toggle_objective"] || href_list["delete_objective"])
		if (A)
			var/datum/objective/O = locate(href_list["objective"])
			if (O && !(O in A.all_objectives()))
				O = null
			if (href_list["remove_role"])
				if (alert(usr, "Remove [A.name] from [A.owner?.name]?", "Antagonists", "Remove", "Cancel") == "Remove" && !QDELETED(A))
					A.admin_remove(usr)
			else if (href_list["add_objective"])
				admin_add_objective(usr, A)
			else if (href_list["announce"])
				A.announce_objectives()
			else if (O && href_list["edit_objective"])
				O.admin_edit(usr)
				A.update_notes()
			else if (O && href_list["toggle_objective"])
				var/was = O.check_completion()
				O.admin_forced = TRUE
				O.completed = !was
				log_admin("[key_name(usr)] marked [A.owner?.name]'s objective '[O.explanation_text]' [O.completed ? "done" : "not done"].")
			else if (O && href_list["delete_objective"])
				A.remove_objective(O)
				qdel(O)
	show(C)

/datum/antagonist_panel/proc/admin_add_role(mob/admin)
	var/list/people = list()
	for (var/datum/mind/M in ticker?.minds)
		if (M.current && !QDELETED(M.current))
			people["[M.name] ([M.key || "no key"])"] = M
	if (!people.len)
		to_chat(admin, SPAN_WARNING("Nobody is playing."))
		return
	var/pick = input(admin, "Who?", "Make an antagonist") as null|anything in people
	var/datum/mind/M = people[pick]
	if (!M)
		return
	var/list/kinds = antagonist_admin_kinds()
	var/kind = input(admin, "Which role?", "Make an antagonist") as null|anything in kinds
	var/path = kinds[kind]
	if (!path)
		return
	var/datum/antagonist/A = new path
	if (!A.admin_add(M, admin))
		if (!A.owner)
			qdel(A)

/datum/antagonist_panel/proc/admin_add_objective(mob/admin, datum/antagonist/A)
	var/list/kinds = antagonist_admin_objectives()
	var/kind = input(admin, "Which kind of objective?", "Add objective") as null|anything in kinds
	var/path = kinds[kind]
	if (!path || QDELETED(A))
		return
	var/datum/objective/O = new path
	O.owner = A.owner
	O.admin_edit(admin)
	if (QDELETED(A))
		qdel(O)
		return
	O.update_explanation_text()
	A.add_objective(O)
	log_admin("[key_name(admin)] gave [A.owner?.name] ([A.name]) the objective '[O.explanation_text]'.")

// ---------------------------------------------------------------- admin edits of roles and objectives

/// Asks admin for a target among the round's people.
/datum/objective/proc/admin_pick_target(mob/admin)
	var/list/choices = list("Random" = "Random", "Nobody" = "Nobody")
	for (var/datum/mind/M in ticker?.minds)
		if (M.current && !(M in get_owners()))
			choices["[M.name] ([M.key])"] = M
	var/pick = input(admin, "Choose the target:", name) as null|anything in choices
	if (!pick)
		return
	var/chosen = choices[pick]
	if (chosen == "Random")
		find_target()
	else if (chosen == "Nobody")
		target = null
		update_explanation_text()
	else
		target = chosen
		update_explanation_text()

/datum/objective/assassinate/admin_edit(mob/admin)
	admin_pick_target(admin)

/datum/objective/protect/admin_edit(mob/admin)
	admin_pick_target(admin)

/datum/objective/steal/admin_edit(mob/admin)
	var/path = text2path(input(admin, "Type path of the item to steal:", "Steal objective", steal_type) as text|null)
	if (!ispath(path, /obj/item))
		return
	var/item_name = input(admin, "What the objective calls it:", "Steal objective", initial(path:name)) as text|null
	set_item(path, item_name ? sanitize(item_name) : null)

/datum/objective/custom/admin_edit(mob/admin)
	var/text = input(admin, "Objective text:", "Custom objective", explanation_text) as message|null
	if (text)
		explanation_text = sanitize(text)
/datum/antagonist/custom/admin_add(datum/mind/new_owner, mob/admin)
	var/custom_name = sanitize(input(admin, "Name of this antagonist role:", "Custom antagonist", "Antagonist") as text|null)
	if (!custom_name)
		return FALSE
	name = custom_name
	return ..()

// ---------------------------------------------------------------- admin overlay

/client/var/antagonist_hud = FALSE
/client/var/list/antagonist_hud_images = null

/// Rebuilds the antagonist overlay for every admin who has it on.
/proc/antagonist_hud_refresh()
	for (var/client/C in clients)
		if (C.antagonist_hud)
			antagonist_hud_update(C)

/// Rebuilds C's antagonist overlay: a label over each antagonist's body.
/proc/antagonist_hud_update(client/C)
	if (C.antagonist_hud_images)
		C.images -= C.antagonist_hud_images
		C.antagonist_hud_images = null
	if (!C.antagonist_hud || !C.holder)
		return
	for (var/datum/antagonist/A in antagonist_roles())
		var/mob/living/L = A.owner?.current
		if (!L || QDELETED(L))
			continue
		var/image/I = image(loc = L, layer = FLY_LAYER)
		I.maptext = "<span style='font-family: \"Small Fonts\"; font-size: 6px; color: [A.hud_colour]; -dm-text-outline: 1px black; text-align: center'>[html_encode(A.hud_label || A.name)]</span>"
		I.maptext_width = 96
		I.maptext_x = -32
		I.maptext_y = 30
		I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM | KEEP_APART
		LAZYADD(C.antagonist_hud_images, I)
	if (C.antagonist_hud_images)
		C.images += C.antagonist_hud_images

// ---------------------------------------------------------------- round end

/// The round-end report of every antagonist and team, or null when there were none.
/proc/antagonist_roundend_report()
	var/list/roles = antagonist_roles()
	var/list/teams = antagonist_team_repository().all()
	if (!roles.len && !teams.len)
		return null
	var/list/report = list()
	for (var/datum/team/T in teams)
		var/text = T.roundend_report()
		if (text)
			report += text
	var/list/by_category = list()
	for (var/datum/antagonist/A in roles)
		if (!A.show_in_roundend)
			continue
		LAZYADD(by_category[A.roundend_category], A)
	for (var/category in by_category)
		report += "<big><b>[capitalize(category)]</b></big>"
		for (var/datum/antagonist/A in by_category[category])
			report += A.roundend_report()
	return report.len ? report.Join("<br><br>") : null

/// Round end hook that shows every antagonist, team and objective to everyone.
/hook/roundend/proc/antagonist_roundend()
	var/report = antagonist_roundend_report()
	if (report)
		to_chat(world, "<br><span class='notice'><big><b>Antagonists</b></big></span><br>[report]")
	return TRUE
