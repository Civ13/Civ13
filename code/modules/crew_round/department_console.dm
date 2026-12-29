// A department console: the head (or whoever stands in for them) gives crew
// their posts, moves them between departments and keeps the task board; any
// member can read the board, mark a task done and see the crew manifest.

var/global/list/crew_department_consoles = null

/obj/structure/department_console
	name = "department console"
	desc = "A terminal for a department's posts, task board and the crew manifest."
	icon = 'icons/obj/computers.dmi'
	icon_state = "1980_computer_on"
	anchored = TRUE
	density = TRUE
	light_range = 2
	// The department this console serves; blank lets the user pick.
	var/department_id = null

/obj/structure/department_console/New()
	..()
	if (!crew_department_consoles)
		crew_department_consoles = list()
	crew_department_consoles |= src

/obj/structure/department_console/after_load()
	..()
	if (!crew_department_consoles)
		crew_department_consoles = list()
	crew_department_consoles |= src

/obj/structure/department_console/Destroy()
	if (crew_department_consoles)
		crew_department_consoles -= src
	return ..()

/obj/structure/department_console/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.mind || !within_reach(user, src))
		return
	show_console(user)

/// The department this console shows to user: its own, else the user's.
/obj/structure/department_console/proc/console_department(mob/user)
	var/datum/crew_roster/R = crew_roster()
	if (!R)
		return null
	if (department_id)
		return R.department(department_id)
	var/datum/crew_member/M = R.member(user.mind)
	return M?.department

/obj/structure/department_console/proc/show_console(mob/living/human/user)
	var/datum/crew_roster/R = crew_roster()
	if (!R)
		to_chat(user, SPAN_WARNING("The console shows no crew roster this round."))
		return
	var/datum/department/D = console_department(user)
	var/list/html = list("<html><head><title>[D ? html_encode(D.name) : "Crew"] console</title></head><body>")
	if (D)
		var/datum/crew_member/decider = R.deciding_member(D)
		html += "<h3><font color='[D.colour]'>[html_encode(D.name)]</font></h3>"
		html += "Posts handed out by: [decider ? "[html_encode(decider.mind?.name)] ([html_encode(decider.post)])" : "nobody aboard; the duty roster gives newcomers a post"]<br><br>"
		html += "<b>Members</b><br>"
		for (var/datum/crew_member/M in R.members)
			if (M.department != D)
				continue
			html += "[html_encode(M.mind?.name || "Unknown")] - [html_encode(M.post || "waiting for a post")]"
			var/list/wished = M.wished_posts()
			if (!M.post && wished.len)
				html += " <i>(would like [html_encode(english_list(wished, and_text = " or "))])</i>"
			if (R.can_assign(user.mind, M))
				html += " <a href='?src=\ref[src];assign=\ref[M]'>Give post</a>"
				if (M.post)
					html += " <a href='?src=\ref[src];unassign=\ref[M]'>Take post away</a>"
				html += " <a href='?src=\ref[src];transfer=\ref[M]'>Move department</a>"
			html += "<br>"
		html += "<br><b>Task board</b><br>"
		var/n = 0
		for (var/list/task in D.tasks)
			n++
			html += "[n]. [html_encode(task["text"])] <i>([html_encode(task["by"])])</i>"
			if (task["done"])
				html += " - done by [html_encode(task["done"])]"
			else
				html += " <a href='?src=\ref[src];finish=[n]'>Mark done</a>"
			html += "<br>"
		if (!n)
			html += "No tasks.<br>"
		var/datum/crew_member/me = R.member(user.mind)
		if (me && me.department == D && me.head || (decider && decider.mind == user.mind))
			html += "<a href='?src=\ref[src];add_task=1'>Add a task</a> <a href='?src=\ref[src];clear_tasks=1'>Clear done tasks</a><br>"
	html += "<br><a href='?src=\ref[src];manifest=1'>Crew manifest</a>"
	html += "</body></html>"
	show_browse(user, html.Join(), "window=department_console;size=520x560")

/obj/structure/department_console/Topic(href, list/href_list)
	var/mob/living/human/user = usr
	if (!istype(user) || !user.mind || !within_reach(user, src) || user.stat != CONSCIOUS)
		return
	var/datum/crew_roster/R = crew_roster()
	if (!R)
		return
	var/datum/department/D = console_department(user)
	if (href_list["manifest"])
		show_browse(user, "<html><head><title>Crew manifest</title></head><body>[R.manifest_html()]</body></html>", "window=crew_manifest;size=420x560")
		return
	if (!D)
		return
	var/datum/crew_member/target = locate(href_list["assign"] || href_list["unassign"] || href_list["transfer"])
	if (target && (!(target in R.members) || target.department != D || !R.can_assign(user.mind, target)))
		target = null
	if (target && href_list["assign"])
		var/list/wished = target.wished_posts()
		var/post = player_input(user, "Which post for [target.mind?.name]?[wished.len ? " They would like [english_list(wished, and_text = " or ")]." : ""]", D.name, null, "anything", D.posts, TRUE)
		if (post && R.can_assign(user.mind, target))
			R.assign(target, post, user.mind)
	else if (target && href_list["unassign"])
		R.unassign(target, user.mind)
	else if (target && href_list["transfer"])
		var/list/names = list()
		for (var/id in R.departments)
			var/datum/department/other = R.departments[id]
			if (other != D)
				names[other.name] = id
		var/pick = player_input(user, "Move [target.mind?.name] to which department?", D.name, null, "anything", names, TRUE)
		if (pick && R.can_assign(user.mind, target))
			R.transfer(target, names[pick], user.mind)
	else if (href_list["finish"])
		var/datum/crew_member/me = R.member(user.mind)
		if (me && me.department == D)
			R.finish_task(D, text2num(href_list["finish"]), user.mind.name)
	else if (href_list["add_task"] || href_list["clear_tasks"])
		var/datum/crew_member/me = R.member(user.mind)
		var/datum/crew_member/decider = R.deciding_member(D)
		if (!(me && me.department == D && me.head) && !(decider && decider.mind == user.mind))
			return
		if (href_list["clear_tasks"])
			R.clear_done_tasks(D)
		else
			var/text = player_input(user, "Task for [D.name]:", D.name, null, "text", null, TRUE)
			if (text && !R.add_task(D, sanitize(text), user.mind.name))
				to_chat(user, SPAN_WARNING("The task board is full."))
	show_console(user)
