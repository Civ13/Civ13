// The survivor sheet: a window in which someone new picks what they did before
// and what kind of person they are, and later sees how they are doing. Both
// are drawn by tgui/src/interfaces/Survivor.tsx.

/datum/outbreak
	/// Owner key -> what someone in the lobby is choosing or has chosen.
	var/list/choices = list()

/// What one player picks before their character exists.
/datum/outbreak_choice
	should_save = FALSE
	var/occupation = "Out of work"
	var/list/traits = list()

/// Returns the choice of key, a new one when they have none.
/datum/outbreak/proc/choice_of(key)
	if (!choices[key])
		choices[key] = new /datum/outbreak_choice
	return choices[key]

/datum/outbreak_choice/ui_actions(ui_key)
	return list("work", "trait", "clear", "begin")

/// Returns what the window shows: every occupation and trait, what is chosen and the points left.
/datum/outbreak_choice/proc/sheet_data()
	var/list/chosen_work = outbreak_occupations()[occupation]
	var/list/works = list()
	for (var/name in outbreak_occupations())
		var/list/work = outbreak_occupations()[name]
		works += list(list("id" = name, "name" = name, "points" = work["points"], "text" = outbreak_work_text(work)))
	var/list/people = list()
	for (var/name in outbreak_traits())
		var/list/trait = outbreak_traits()[name]
		var/fixed = (name in chosen_work["traits"])
		// A trait worth no points is only earned, or comes with an occupation.
		if (!trait[1])
			continue
		var/taken = (name in traits)
		var/list/entry = list("id" = name, "name" = name, "points" = trait[1], "text" = trait[2])
		if (taken)
			entry["taken"] = 1
		if (fixed)
			entry["fixed"] = 1
		else if (!taken)
			var/refused = outbreak_trait_problem(name, occupation, traits)
			if (refused)
				entry["refused"] = refused
		people += list(entry)
	return list(
		"occupation" = occupation,
		"points" = outbreak_points(occupation, traits),
		"problem" = outbreak_choice_problem(occupation, traits),
		"works" = works,
		"traits" = people,
		"rules" = outbreak().rules_page()[1])

/// Returns what an occupation is, in one line. Its points have a column of their own.
/proc/outbreak_work_text(list/work)
	var/list/parts = list(work["about"])
	var/list/skills = list()
	for (var/skill in work["skills"])
		skills += "[lowertext(outbreak_skills()[skill][1])] +[work["skills"][skill]]"
	if (skills.len)
		parts += "[capitalize(jointext(skills, ", "))]."
	if (length(work["traits"]))
		parts += "Comes with [lowertext(jointext(work["traits"], ", "))]."
	return jointext(parts, " ")

/datum/outbreak_choice/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	open_tgui(user, ui_key, "survivor_choice.tmpl", "New survivor", 1000, 660, sheet_data(), ui, force_open, /datum/topic_state/outbreak_choice)

/datum/outbreak_choice/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/value = params["value"]
	switch (action)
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

/datum/outbreak_survivor/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/mob/living/human/H = user
	if (!istype(H) || H.survivor != src)
		return
	open_tgui(user, ui_key, "survivor_sheet.tmpl", H.real_name, 680, 470, sheet(H), ui, force_open, /datum/topic_state/outbreak_survivor, auto_update = TRUE)

/// Returns the sheet of H, whose survivor this is.
/datum/outbreak_survivor/proc/sheet(mob/living/human/H)
	var/list/known = list()
	for (var/name in traits)
		known += list(list("name" = name, "text" = outbreak_traits()[name][2]))
	var/list/conditions = list()
	for (var/list/one in H.outbreak_conditions())
		conditions += list(list("text" = one[1], "bad" = one[2]))
	var/list/groups = list()
	for (var/skill in outbreak_skills())
		var/list/entry = outbreak_skills()[skill]
		var/learning = H.outbreak_learning(skill)
		var/list/line = list("name" = entry[1], "level" = H.outbreak_level(skill))
		var/pace = learning >= 1.95 ? "learns very fast" : (learning > 1.05 ? "learns fast" : (learning < 0.95 ? "learns slowly" : null))
		if (pace)
			line["pace"] = pace
		if (!groups[entry[2]])
			groups[entry[2]] = list()
		groups[entry[2]] += list(line)
	var/list/skills = list()
	for (var/group in groups)
		skills += list(list("name" = group, "skills" = groups[group]))
	return list(
		"occupation" = occupation,
		"traits" = known,
		"kills" = kills,
		"days" = round(outbreak().days()),
		"load" = round(load * 100),
		"conditions" = conditions,
		"clothes" = H.outbreak_clothes_rows(),
		"skills" = skills,
		"rules" = outbreak().rules_page()[1])

/datum/topic_state/outbreak_survivor/can_use_topic(src_object, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.survivor != src_object || !nano_viewer_present(user))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE
