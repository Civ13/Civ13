// The survivor sheet: a window in which someone new picks what they did before
// and what kind of person they are, and later sees how they are doing. It is
// the shared panel (nano/tgui_panel.dm).

/datum/outbreak
	/// Owner key -> what someone in the lobby is choosing or has chosen.
	var/list/choices = list()

/// What one player picks before their character exists.
/datum/outbreak_choice
	should_save = FALSE
	var/occupation = "Out of work"
	var/list/traits = list()
	/// The page shown: "work", "good", "bad" or "rules".
	var/page = "work"

/// Returns the choice of key, a new one when they have none.
/datum/outbreak/proc/choice_of(key)
	if (!choices[key])
		choices[key] = new /datum/outbreak_choice
	return choices[key]

/datum/outbreak_choice/ui_actions(ui_key)
	return list("page", "work", "trait", "clear", "begin")

/// The points as the sheet puts them.
/datum/outbreak_choice/proc/points_text()
	var/left = outbreak_points(occupation, traits)
	return left < 0 ? "[-left] short" : "[left] left"

/datum/outbreak_choice/proc/sections()
	var/left = outbreak_points(occupation, traits)
	var/problem = outbreak_choice_problem(occupation, traits)
	. = list()
	var/list/names = list()
	for (var/name in traits)
		names += name
	. += list(panel_section("Your survivor", rows = list(
		panel_row("Occupation", occupation),
		panel_row("Traits", names.len ? jointext(names, ", ") : "None"),
		panel_row("Points", points_text(), left < 0 ? "warn" : "good")),
		notes = problem ? list(problem) : null,
		buttons = list(panel_button("Begin", "begin", 1, !!problem), panel_button("Start over", "clear"))))
	. += list(panel_section(null, buttons = list(
		panel_button("Occupation", "page", "work", FALSE, page == "work"),
		panel_button("Good traits", "page", "good", FALSE, page == "good"),
		panel_button("Bad traits", "page", "bad", FALSE, page == "bad"),
		panel_button("This world's rules", "page", "rules", FALSE, page == "rules"))))
	if (page == "rules")
		. += outbreak().rules_page()
		return
	var/list/items = list()
	if (page == "work")
		for (var/name in outbreak_occupations())
			var/list/work = outbreak_occupations()[name]
			items += list(panel_item(name, outbreak_work_text(work), list(panel_button(occupation == name ? "Chosen" : "Choose", "work", name, FALSE, occupation == name))))
		. += list(panel_section("What did you do before?", items = items))
		return
	for (var/name in outbreak_traits())
		var/list/trait = outbreak_traits()[name]
		if (page == "good" ? trait[1] >= 0 : trait[1] <= 0)
			continue
		var/taken = traits.Find(name)
		var/refused = taken ? null : outbreak_trait_problem(name, occupation, traits)
		var/text = "[trait[2]] [trait[1] < 0 ? "Costs [-trait[1]]" : "Gives [trait[1]]"] point\s."
		items += list(panel_item(name, refused ? "[text] [refused]" : text, list(panel_button(taken ? "Leave out" : "Take", "trait", name, !!refused, taken > 0))))
	. += list(panel_section(page == "good" ? "Good traits cost points" : "Bad traits give points", items = items))

/// Returns what an occupation is, in one line.
/proc/outbreak_work_text(list/work)
	var/list/parts = list(work["about"])
	var/list/skills = list()
	for (var/skill in work["skills"])
		skills += "[lowertext(outbreak_skills()[skill][1])] +[work["skills"][skill]]"
	if (skills.len)
		parts += "[capitalize(jointext(skills, ", "))]."
	if (length(work["traits"]))
		parts += "Comes with [lowertext(jointext(work["traits"], ", "))]."
	var/points = work["points"]
	parts += points > 0 ? "Gives [points] points." : (points < 0 ? "Costs [-points] points." : "Costs nothing.")
	return jointext(parts, " ")

/datum/outbreak_choice/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	open_panel(user, "New survivor", 560, 720, sections(), ui = ui, force_open = force_open, state = /datum/topic_state/outbreak_choice)

/datum/outbreak_choice/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/value = params["value"]
	switch (action)
		if ("page")
			if (value in list("work", "good", "bad", "rules"))
				page = value
		if ("work")
			if (value in outbreak_occupations())
				occupation = value
				// What came to clash with it goes.
				for (var/name in traits.Copy())
					if (outbreak_trait_problem(name, occupation, traits - name))
						traits -= name
		if ("trait")
			if (value in traits)
				traits -= value
			else if (!outbreak_trait_problem(value, occupation, traits))
				traits += value
		if ("clear")
			traits = list()
			occupation = "Out of work"
		if ("begin")
			var/mob/new_player/lobby = user
			if (!istype(lobby) || outbreak_choice_problem(occupation, traits))
				return
			GLOB.nanomanager.close_user_uis(user, src, "main")
			lobby.AttemptLateSpawn("Survivor")
			return
	ui_interact(user, "main", ui, FALSE)

/// The sheet belongs to whoever in the lobby it was made for.
/datum/topic_state/outbreak_choice/can_use_topic(src_object, mob/user)
	var/mob/new_player/lobby = user
	if (!istype(lobby) || !lobby.client || outbreak()?.choices[lobby.client.owner_key()] != src_object)
		return STATUS_CLOSE
	return STATUS_INTERACTIVE

/// Returns the choice key has finished and forgets it, or null when they made none that may be played.
/datum/outbreak/proc/taken_choice(key)
	var/datum/outbreak_choice/choice = key ? choices[key] : null
	choices -= key
	return choice && !outbreak_choice_problem(choice.occupation, choice.traits) ? choice : null

/// Shows someone new in the lobby the sheet. Returns TRUE when it did.
/datum/outbreak/proc/ask_who(mob/new_player/lobby)
	var/key = lobby?.client?.owner_key()
	if (!key || present[key] || away(key))
		return FALSE
	choice_of(key).ui_interact(lobby)
	return TRUE

// ---------------------------------------------------------------- in play

/mob/living/human/verb/outbreak_sheet()
	set name = "Survivor Sheet"
	set category = "IC"
	set desc = "See your skills, your traits and how you are holding up."

	if (!survivor)
		to_chat(src, SPAN_NOTICE("There is no survivor sheet in this world."))
		return
	survivor.ui_interact(src)

/datum/outbreak_survivor/ui_actions(ui_key)
	return list("refresh", "rules")

/datum/outbreak_survivor
	var/tmp/rules_shown = FALSE

/datum/outbreak_survivor/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (action == "rules")
		rules_shown = !rules_shown
	ui_interact(user, "main", ui, FALSE)

/datum/outbreak_survivor/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/mob/living/human/H = user
	if (!istype(H) || H.survivor != src)
		return
	open_panel(H, H.real_name, 480, 700, sheet(H), ui = ui, force_open = force_open, state = /datum/topic_state/outbreak_survivor, auto_update = TRUE)

/// Returns the sheet of H, whose survivor this is.
/datum/outbreak_survivor/proc/sheet(mob/living/human/H)
	. = list()
	var/list/rows = list(panel_row("Occupation", occupation))
	var/list/names = list()
	for (var/name in traits)
		names += name
	rows += list(panel_row("Traits", names.len ? jointext(names, ", ") : "None"))
	rows += list(panel_row("The dead put down", "[kills]"))
	rows += list(panel_row("Days here", "[round(outbreak().days())]"))
	. += list(panel_section("Who you are", rows = rows))
	rows = list()
	for (var/list/one in H.outbreak_conditions())
		rows += list(panel_row(one[1], list("a little", "bad", "very bad")[one[2]], one[2] == 3 ? "warn" : (one[2] == 2 ? "progress" : "muted")))
	. += list(panel_section("How you are", rows = rows, empty = "You are doing well.", buttons = list(panel_button("Look again", "refresh"), panel_button(rules_shown ? "Hide the rules" : "This world's rules", "rules"))))
	if (rules_shown)
		. += outbreak().rules_page()
	rows = list(panel_row("Carrying", "[round(load * 100)]% of what you can carry before it slows you", load > 1 ? "warn" : null))
	. += list(panel_section("What you wear", list("What your clothes stop at each part of the body. Armour comes on top."), rows, table = panel_table(list("Part", "Nails", "Teeth", "Holes in"), H.outbreak_clothes_rows())))
	var/list/groups = list()
	for (var/skill in outbreak_skills())
		var/list/entry = outbreak_skills()[skill]
		var/level = H.outbreak_level(skill)
		var/learning = H.outbreak_learning(skill)
		if (!groups[entry[2]])
			groups[entry[2]] = list()
		groups[entry[2]] += list(list(entry[1], "[level] of 10", learning >= 1.95 ? "Very fast" : (learning > 1.05 ? "Fast" : (learning < 0.95 ? "Slow" : "Usual"))))
	for (var/group in groups)
		. += list(panel_section(group, table = panel_table(list("Skill", "Level", "Learning"), groups[group])))

/datum/topic_state/outbreak_survivor/can_use_topic(src_object, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.survivor != src_object || !nano_viewer_present(user))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE
