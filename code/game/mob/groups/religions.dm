/mob/living/human/make_nomad()
	..()
	if (map.nomads)
		verbs += /mob/living/human/proc/create_religion
		verbs += /mob/living/human/proc/abandon_religion
		verbs += /mob/living/human/proc/clergy

///////////////////////RELIGION/////////////////////////
/proc/religion_membership_allowed()
	return map && (map.nomads == TRUE || map.tribes || map.nationsrp)

/proc/religion_name_registered(religion_name)
	return faith_get(religion_name) != null // faith_registry.dm

/mob/living/human/proc/create_religion()
	set name = "Create Religion"
	set category = "Faction"
	var/mob/living/human/U

	if (istype(src, /mob/living/human))
		U = src
	else
		return
	if (religion_membership_allowed())
		if (U.religion != "none")
			to_chat(usr, SPAN_WARNING("You are already member of a religion. Abandon it first."))
			return
		else
			if (U.getStatCoeff("philosophy") < 2.49)
				to_chat(usr, SPAN_WARNING("Your philosophy skill is too low. You need 2.5 or more to create a religion."))
				return
			var/choosename = player_input(src, "Choose a name for the new religion:", null, null, "text", null, TRUE)
			create_religion_pr(choosename)
			return
	else
		to_chat(usr, SPAN_WARNING("You cannot create a religion in this map."))
		return

/mob/living/human/proc/create_religion_pr(var/newname = "none")
	if (!ishuman(src))
		return
	var/mob/living/human/H = src
	if (religion_name_registered(newname))
		to_chat(H, SPAN_WARNING("That religion already exists. Choose another name."))
		return
	if (newname != null && newname != "none")
		var/list/clergychoices = list("Cancel","Shamans","Priests")
		if (map.ordinal_age == 1)
			clergychoices = list("Cancel","Shamans","Cultists","Priests")
		else if (map.ordinal_age >= 2)
			clergychoices = list("Cancel","Shamans","Cultists","Priests","Monks","Clerics")

		var/chooseclergy = WWinput(src, "Choose the tradition of your new religion. It names the ranks of its clergy:", "Religion Creation", "Cancel", clergychoices)
		if (chooseclergy == "Cancel")
			return
		var/choosesymbol = WWinput(src, "Choose a symbol for the new religion:", "Religion Creation", "Cancel", list("Cancel","Star","Sun","Moon","Skull","Hammer","Scales","Cross","Tree"))
		if (choosesymbol == "Cancel")
			return
		var/choosecolor1 = WWinput(H, "Choose main/symbol color:", "Color" , "#000000", "color")
		if (choosecolor1 == null || choosecolor1 == "")
			return

		var/choosecolor2 = WWinput(H, "Choose the secondary/background color:", "Color" , "#FFFFFF", "color")
		if (choosecolor2 == null || choosecolor2 == "")
			return

		complete_religion_founding(newname, null, chooseclergy, choosesymbol, choosecolor1, choosecolor2)

/mob/living/human/proc/complete_religion_founding(newname, choosetype, chooseclergy, choosesymbol, choosecolor1, choosecolor2)
	var/mob/living/human/H = src
	if (!religion_membership_allowed() || H.religion != "none" || !newname || newname == "none")
		return FALSE
	if (religion_name_registered(newname))
		to_chat(H, SPAN_WARNING("That religion already exists. Choose another name."))
		return FALSE

	if (!faith_register(newname, choosetype, chooseclergy, choosesymbol, choosecolor1, choosecolor2, H))
		to_chat(H, SPAN_WARNING("That religion cannot be founded. Choose another name."))
		return FALSE
	H.religion = newname
	var/list/F = faith_get(newname)
	H.religion_type = F ? F["focus"] : "none"
	H.faith_set_rank("head")
	H.faith_god_founded(newname) // faith_gods.dm (hidden)
	to_chat(H, "<big>You are now the head of the <b>[newname]</b> religion.</big>")
	return TRUE

// Anyone may leave a faith at any time, the clergy and the head included.
/mob/living/human/proc/abandon_religion()
	set name = "Abandon Religion"
	set category = "Faction"
	if (!religion_membership_allowed())
		to_chat(src, SPAN_WARNING("You cannot leave your religion in this map."))
		return
	if (religion == "none")
		to_chat(src, SPAN_WARNING("You are not part of any religion."))
		return
	var/warning = religious_leader ? " You are its head: your named successor takes your place, or the clergy choose a new head." : ""
	if (WWinput(src, "Leave the [religion] religion?[warning]", "Abandon Religion", "Stay", list("Leave", "Stay")) != "Leave")
		return
	complete_religion_leave()

/mob/living/human/proc/complete_religion_leave()
	if (!religion_membership_allowed() || religion == "none")
		return FALSE
	var/name = religion
	faith_leave()
	to_chat(src, "You left the [name] religion.")
	return TRUE

// Joins a faith as an ordinary member, leaving any other first.
/mob/living/human/proc/faith_join(name)
	if (!istext(name) || name == "none" || religion == name || faith_barred(name, src))
		return FALSE
	var/list/F = faith_get(name)
	if (!F)
		return FALSE
	if (religion != "none")
		faith_leave("left for the [name] faith")
	religion = name
	religion_type = F["focus"]
	religion_style = F["style"]
	religious_leader = FALSE
	religious_clergy = FALSE
	faith_rank = "member"
	religious_title = faith_title(name, "member", gender)
	faith_god_joined(name) // faith_gods.dm (hidden)
	return TRUE

// ---------- Manage Faith (faith_ranks.dm keeps the records) ----------

// Members of the same faith in view, for a menu.
/mob/living/human/proc/faith_people_here(list/ranks = null)
	. = list()
	for (var/mob/living/human/M in view(7, src))
		if (M == src || M.stat == DEAD || M.religion != religion)
			continue
		if (ranks && !(M.faith_rank_now() in ranks))
			continue
		.["[M.real_name] ([M.faith_rank_now()])"] = M

/mob/living/human/proc/clergy()
	set name = "Manage Faith"
	set category = "Faction"
	if (!religion_membership_allowed())
		to_chat(src, SPAN_WARNING("There are no religions on this map."))
		return
	if (religion == "none")
		faith_appeal_menu()
		return
	if (!faith_sync())
		return
	var/list/F = faith_get(religion)
	if (!F)
		to_chat(src, SPAN_WARNING("Your religion is not registered on this world."))
		return
	var/rank = faith_rank_now()
	var/list/options = list("Roster", "Private prayer")
	var/list/mine = faith_step_on(F, ckey)
	if (mine && !mine["appealed"])
		options += "Appeal to the head"
	if (rank == "clergy" || rank == "head")
		options += list("Make a novice", "Admonish", "Minor excommunication", "Major excommunication", "Lift an admonition or minor step", "Survey the house", "Hold a service", "Last rites", "Pastoral counsel", "Witness an oath", "Lay a cornerstone", "Canon holy book")
		options += "Dedicate a holy site here"
		if (religion_style == "Clerics")
			options += "Missionary conversion"
		options += "Formal schism"
	if (faith_may_vote(F, src))
		options += "Vote for a new head"
	options += faith_sanctity_options(rank) // faith_sanctity.dm (hidden)
	if (rank == "head")
		options += list("Appoint clergy", "Return to member", "Name a successor", "Rename a rank", "Anathema", "Lay an interdict here", "Lift the interdict here", "Lift any step", "Charter an order", "Faith record")
	options += "Cancel"
	var/choice = WWinput(src, "What do you want to do?", "[religion]", "Cancel", options)
	if (faith_sanctity_choice(choice))
		return
	switch (choice)
		if ("Roster")
			faith_show_roster()
		if ("Private prayer")
			faith_private_prayer()
		if ("Hold a service")
			var/obj/structure/altar/A = locate() in range(2, src)
			if (!A || A.religion != religion)
				to_chat(src, SPAN_WARNING("Stand near an altar of [religion] to lead a service."))
				return
			var/form = WWinput(src, "Which service?", "[religion]", "Cancel", list("Liturgy", "Procession", "Cancel"))
			if (form != "Cancel")
				faith_hold_worship(A, form)
		if ("Last rites")
			var/mob/living/human/M = faith_pick(faith_nearby_humans(2), "Give last rites to whom?")
			if (M)
				faith_last_rites(M)
		if ("Pastoral counsel")
			var/mob/living/human/M = faith_pick(faith_nearby_humans(2), "Offer counsel to whom?")
			if (M)
				faith_pastoral_counsel(M)
		if ("Witness an oath")
			var/list/near = faith_nearby_humans(3)
			var/mob/living/human/A = faith_pick(near, "First person swearing the oath?")
			if (!A)
				return
			near -= "[A.real_name]"
			var/mob/living/human/B = faith_pick(near, "Second person swearing the oath?")
			if (!B)
				return
			var/oath = sanitize(player_input(src, "Write the oath text:", "Witness an oath", null, "text", null, TRUE), 240)
			if (oath)
				faith_witness_oath(A, B, oath)
		if ("Lay a cornerstone")
			faith_place_cornerstone()
		if ("Canon holy book")
			faith_canon_menu()
		if ("Missionary conversion")
			if (faith_sanct_blocks())
				return
			var/list/targets = list()
			for (var/mob/living/human/M in orange(2, src))
				if (!storey_out_of_reach(src, M) && M.religion != religion && !faith_barred(religion, M))
					targets[M.real_name] = M
			var/mob/living/human/T = faith_pick(targets, "Convert whom?")
			if (!T)
				return
			visible_message(SPAN_NOTICE("[src] speaks earnestly with [T] about [religion]."))
			if (!do_after(src, 200, T) || QDELETED(T) || !within_reach(src, T, 2))
				return
			if (WWinput(T, "[src] invites you to join the [religion] religion. Do you accept?", "[religion]", "Yes", list("Yes", "No")) == "Yes" && T.faith_join(religion))
				to_chat(src, "[T] joins the [religion] religion.")
				to_chat(T, "You join the [religion] religion.")
		if ("Charter an order")
			if (faith_house_grade(religion) < 2)
				to_chat(src, SPAN_WARNING("A faith needs a sanctuary of at least church grade (2) to charter an order."))
				return
			var/oname = sanitize(player_input(src, "Name the new order:", "Charter an order", null, "text", null, TRUE), 48)
			if (!oname)
				return
			var/mob/living/human/prior = faith_pick(faith_people_here(list("clergy", "novice", "member")) + list("[real_name] (you)" = src), "Who serves as Prior?")
			if (!prior)
				return
			if (faith_change(religion, /proc/faith_charter_order, oname, prior.real_name, faith_house_land()))
				to_chat(src, SPAN_NOTICE("You charter the order [oname] under [prior.real_name]."))
		if ("Formal schism")
			faith_schism_start()
		if ("Dedicate a holy site here")
			faith_dedicate_site() // faith_holy_sites.dm
		if ("Appeal to the head")
			faith_appeal_step(religion)
		if ("Make a novice")
			var/mob/living/human/M = faith_pick(faith_people_here(list("member")), "Who becomes a novice?")
			if (M)
				faith_appoint(M, "novice")
		if ("Appoint clergy")
			var/mob/living/human/M = faith_pick(faith_people_here(list("member", "novice")), "Who joins the clergy?")
			if (M)
				faith_appoint(M, "clergy")
		if ("Return to member")
			var/mob/living/human/M = faith_pick(faith_people_here(list("novice", "clergy")), "Who returns to an ordinary member?")
			if (M)
				faith_appoint(M, "member")
		if ("Admonish", "Minor excommunication", "Major excommunication", "Anathema")
			var/step = list("Admonish" = "admonition", "Minor excommunication" = "minor", "Major excommunication" = "major", "Anathema" = "anathema")[choice]
			var/mob/living/human/M = faith_pick(faith_people_here(), "On whom?")
			if (!M)
				return
			var/reason = sanitize(player_input(src, "Give the reason. [M.real_name] is told it and may appeal once.", "[faith_step_name(step)]", null, "text", null, TRUE), 120)
			if (reason)
				faith_step(M, step, reason)
		if ("Lift an admonition or minor step", "Lift any step")
			faith_lift_menu(choice == "Lift any step")
		if ("Vote for a new head")
			var/mob/living/human/M = faith_pick(faith_people_here(list("clergy", "novice", "member")) + list("[real_name] (you)" = src), "Who should lead the faith?")
			if (M)
				faith_vote(M)
		if ("Name a successor")
			var/mob/living/human/M = faith_pick(faith_people_here(), "Who succeeds you?")
			if (M)
				faith_name_successor(M)
		if ("Rename a rank")
			var/which = WWinput(src, "Which rank?", "[religion]", "Cancel", list("Cancel", "head", "clergy", "novice", "member"))
			if (which == "Cancel")
				return
			var/title = player_input(src, "The new title (leave empty for the tradition's own):", "Rename a rank", null, "text", null, TRUE)
			if (isnull(title))
				return
			faith_rename_title(which, sanitize(title, 32))
		if ("Lay an interdict here")
			var/days = player_input(src, "For how many days (1 to 7) will no worship or rite be held here?", "Interdict", 7, "num", null, TRUE)
			if (days)
				faith_interdict(clamp(round(days), 1, 7))
		if ("Lift the interdict here")
			faith_interdict(0)
		if ("Faith record")
			faith_show_record()
		if ("Survey the house")
			faith_survey_house() // faith_houses.dm

/mob/living/human/proc/faith_nearby_humans(dist = 2)
	. = list()
	for (var/mob/living/human/M in orange(dist, src))
		if (M == src || M.stat == DEAD || storey_out_of_reach(src, M))
			continue
		.[M.real_name] = M

/proc/faith_canon_add(list/F, page_text)
	var/list/canon = islist(F["canon"]) ? F["canon"] : list()
	if (canon.len >= 8)
		return FALSE
	var/clean = copytext(trim("[page_text]"), 1, 601)
	if (!length(clean))
		return FALSE
	canon += clean
	F["canon"] = canon
	faith_log(F, "Added page [canon.len] to the canon holy book.")
	return TRUE

/mob/living/human/proc/faith_canon_menu()
	var/list/F = faith_get(religion)
	if (!F)
		return
	var/list/opts = list("Read canon", "Cancel")
	if (faith_rank_now() == "head" || religion_style == "Clerics")
		opts.Insert(1, "Write canon page")
	var/choice = WWinput(src, "Canon Holy Book of [religion]", "Canon", "Cancel", opts)
	if (choice == "Write canon page")
		var/text = sanitize(player_input(src, "Write a passage for the canon (up to 600 characters):", "Canon", null, "text", null, TRUE), 600)
		if (text && faith_change(religion, /proc/faith_canon_add, text))
			to_chat(src, SPAN_NOTICE("Your passage is recorded in the canon of [religion]."))
	else if (choice == "Read canon")
		var/list/canon = islist(F["canon"]) ? F["canon"] : null
		if (!canon || !canon.len)
			to_chat(src, SPAN_NOTICE("The canon of [religion] has no written passages yet."))
			return
		var/list/lines = list("<b>Canon of [html_encode(religion)]</b>")
		for (var/i = 1, i <= canon.len, i++)
			lines += "<b>[i].</b> [html_encode(canon[i])]"
		to_chat(src, "<div class='examine'>[jointext(lines, "<br>")]</div>")

/mob/living/human/proc/faith_schism_start()
	var/old_name = religion
	var/list/F = faith_get(old_name)
	if (!F || !(faith_rank_now() in list("clergy", "head")))
		return FALSE
	var/total_here = max(1, faith_members_here(old_name))
	var/clergy_here = 0
	var/supporters = 0
	for (var/mob/living/human/M in range(7, src))
		if (M.stat == CONSCIOUS && M.religion == old_name)
			supporters++
			if (M.faith_rank_now() in list("clergy", "head"))
				clergy_here++
	if (clergy_here < 2 && supporters * 4 < total_here)
		to_chat(src, SPAN_WARNING("A schism needs at least 2 clergy here or a quarter of the faith's local members."))
		return FALSE
	var/new_name = sanitize(player_input(src, "Name the new faith breaking from [old_name]:", "Formal schism", null, "text", null, TRUE), 64)
	if (stat != CONSCIOUS || religion != old_name || !(faith_rank_now() in list("clergy", "head")))
		return FALSE
	if (!new_name || new_name == "none" || religion_name_registered(new_name))
		to_chat(src, SPAN_WARNING("Choose an unused faith name."))
		return FALSE
	var/style = F["style"]
	if (!faith_register(new_name, F["focus"], style, F["symbol"], F["color1"], F["color2"], src))
		return FALSE
	faith_change(new_name, /proc/faith_record_schism, old_name)
	faith_leave("departed in schism to found [new_name]")
	religion = new_name
	religion_type = F["focus"]
	faith_set_rank("head")
	faith_god_founded(new_name)
	to_chat(src, "<big>You lead a schism from [old_name], founding <b>[new_name]</b>.</big>")
	return TRUE

/mob/living/human/proc/faith_pick(list/people, question)
	if (!people.len)
		to_chat(src, SPAN_WARNING("Nobody here fits."))
		return null
	var/choice = WWinput(src, question, "[religion]", "Cancel", list("Cancel") + people)
	if (choice == "Cancel" || !(choice in people))
		return null
	return people[choice]

// Appointments. The head appoints clergy; clergy and the head make novices.
/mob/living/human/proc/faith_appoint(mob/living/human/M, rank)
	var/mine = faith_rank_now()
	if (!M || M.religion != religion || M == src || !(rank in list("member", "novice", "clergy")))
		return FALSE
	var/theirs = M.faith_rank_now()
	if (theirs == "head" || !M.faith_may_worship())
		to_chat(src, SPAN_WARNING("[M.real_name] cannot take that rank now."))
		return FALSE
	if (rank == "novice" ? !(mine in list("clergy", "head")) || theirs != "member" : mine != "head")
		to_chat(src, SPAN_WARNING("Your rank cannot do that."))
		return FALSE
	if (rank == "clergy" && M.getStatCoeff("philosophy") < 1.5)
		to_chat(src, SPAN_WARNING("[M.real_name] needs philosophy 1.5 or more to join the clergy."))
		return FALSE
	if (rank == "clergy" && theirs == "novice" && !faith_points_ready_for_clergy(M)) // faith_houses.dm
		return FALSE
	M.faith_set_rank(rank)
	faith_change(religion, /proc/faith_log_change, "[real_name] made [M.real_name] [rank == "member" ? "an ordinary member" : rank].")
	to_chat(src, "[M.real_name] is now [rank == "member" ? "an ordinary member" : "\a [rank]"] of the [religion] faith.")
	to_chat(M, "<big>You are now [rank == "member" ? "an ordinary member" : "\a [rank]"] of the [religion] faith[M.religious_title ? ", [M.religious_title]" : ""].</big>")
	return TRUE

// An excommunication step on a member here.
/mob/living/human/proc/faith_step(mob/living/human/M, step, reason)
	if (!M || !M.ckey || M == src || M.religion != religion || !(step in faith_steps()))
		return FALSE
	var/list/F = faith_get(religion)
	var/rank = faith_rank_now()
	if (!F || !(rank in list("clergy", "head")) || (step == "anathema" && rank != "head"))
		to_chat(src, SPAN_WARNING("Your rank cannot do that."))
		return FALSE
	if (M.faith_rank_now() == "head" && step != "major")
		to_chat(src, SPAN_WARNING("The head can only be put out by a majority of the clergy."))
		return FALSE
	if (islist(F["guard"]) && F["guard"]["[ckey]|[M.ckey]|[step]"])
		to_chat(src, SPAN_WARNING("You imposed that on [M.real_name] within the last 7 days."))
		return FALSE
	if ((step in list("admonition", "minor")) && faith_sanct_blocks()) // faith_sanctity.dm
		return FALSE
	reason = copytext("[reason]", 1, 121)
	if (step == "major" && (rank != "head" || M.faith_rank_now() == "head"))
		faith_change(religion, /proc/faith_propose, M.ckey, ckey, reason)
		F = faith_get(religion)
		var/agreed = faith_agreed(F, M.ckey)
		var/needed = faith_needed(F, M.ckey)
		if (agreed < needed)
			to_chat(src, "You call for major excommunication of [M.real_name]. [agreed] of [needed] clergy agree; others have a day to agree.")
			return FALSE
	faith_change(religion, /proc/faith_impose, M.ckey, M.real_name, step, reason, ckey, real_name)
	to_chat(src, "You impose [faith_step_name(step)] on [M.real_name].")
	to_chat(M, SPAN_WARNING("<big>[real_name] imposes [faith_step_name(step)] on you in the [religion] faith: [reason]</big> You may appeal to the head once."))
	if (step != "admonition" && M.faith_rank_now() != "member")
		M.faith_set_rank("member")
	M.faith_sync()
	faith_cast_out_rite(M, step) // faith_sanctity.dm
	return TRUE

/mob/living/human/proc/faith_lift_menu(any_step)
	var/list/F = faith_get(religion)
	if (!F || !islist(F["steps"]))
		to_chat(src, "Nobody is under a step.")
		return
	var/list/rows = list()
	for (var/account in F["steps"])
		var/list/step = faith_step_on(F, account)
		if (step && (any_step || (step["step"] in list("admonition", "minor"))))
			rows["[step["name"]]: [faith_step_name(step["step"])][step["appealed"] ? " (appealed)" : ""]"] = account
	if (!rows.len)
		to_chat(src, "Nobody is under a step you can lift.")
		return
	var/choice = WWinput(src, "Lift which step?", "[religion]", "Cancel", list("Cancel") + rows)
	if (choice in rows)
		faith_lift_step(rows[choice])

/mob/living/human/proc/faith_lift_step(account)
	var/list/F = faith_get(religion)
	var/list/step = faith_step_on(F, account)
	var/rank = faith_rank_now()
	if (!step || !(rank in list("clergy", "head")) || (rank != "head" && !(step["step"] in list("admonition", "minor"))))
		return FALSE
	faith_change(religion, /proc/faith_lift, account, real_name)
	to_chat(src, "You lift the [faith_step_name(step["step"])] on [step["name"]].")
	return TRUE

/mob/living/human/proc/faith_appeal_menu()
	var/list/faiths = list()
	var/list/R = faith_registry()
	for (var/name in R)
		var/list/step = faith_step_on(R[name], ckey)
		if (step && !step["appealed"])
			faiths += name
	if (!faiths.len)
		to_chat(src, SPAN_WARNING("You are not part of any religion."))
		return
	var/choice = WWinput(src, "Appeal your excommunication to the head of which faith?", "Appeal", "Cancel", list("Cancel") + faiths)
	if (choice in faiths)
		faith_appeal_step(choice)

/mob/living/human/proc/faith_appeal_step(name)
	if (!ckey || !faith_change(name, /proc/faith_appeal, ckey))
		return FALSE
	to_chat(src, "Your appeal is in the [name] faith's record for its head.")
	for (var/mob/living/human/M in human_mob_list)
		if (M.religion == name && M.religious_leader && M.client)
			to_chat(M, SPAN_NOTICE("[real_name] appeals their excommunication. See Manage Faith."))
	return TRUE

/mob/living/human/proc/faith_vote(mob/living/human/M)
	var/list/F = faith_get(religion)
	if (!M || !M.ckey || M.religion != religion || !faith_may_vote(F, src))
		return FALSE
	faith_change(religion, /proc/faith_cast_vote, ckey, M.ckey, M.real_name)
	to_chat(src, "You vote for [M.real_name] to lead the [religion] faith.")
	if (M != src)
		M.faith_sync()
	else
		faith_sync()
	return TRUE

/mob/living/human/proc/faith_name_successor(mob/living/human/M)
	if (!religious_leader || !M || !M.ckey || M.religion != religion || M == src)
		return FALSE
	faith_change(religion, /proc/faith_set_successor, M.ckey, M.real_name)
	to_chat(src, "[M.real_name] will succeed you as head.")
	return TRUE

/mob/living/human/proc/faith_rename_title(rank, title)
	if (!religious_leader || !(rank in faith_ranks()))
		return FALSE
	faith_change(religion, /proc/faith_set_title, rank, copytext("[title]", 1, 33))
	faith_sync()
	return TRUE

/mob/living/human/proc/faith_interdict(days)
	if (!religious_leader)
		return FALSE
	var/place = faith_interdict_place(get_turf(src))
	if (!faith_change(religion, /proc/faith_set_interdict, place, days, real_name))
		return FALSE
	to_chat(src, days > 0 ? "No worship or rite of the [religion] faith may be held here for [days] day\s." : "You lift the interdict here.")
	return TRUE

/mob/living/human/proc/faith_show_roster()
	var/list/F = faith_get(religion)
	if (!F)
		return
	var/list/lines = list("<b>[html_encode(religion)]</b> ([F["style"]])")
	lines += "Head: [F["head_name"] ? html_encode(F["head_name"]) : "none; the clergy choose a new head"]"
	if (F["successor_name"] && religious_leader)
		lines += "Successor: [html_encode(F["successor_name"])]"
	if (islist(F["ranks"]))
		for (var/rank in list("clergy", "novice"))
			var/list/names = list()
			for (var/account in F["ranks"])
				if (F["ranks"][account]["rank"] == rank)
					names += html_encode(F["ranks"][account]["name"])
			if (names.len)
				lines += "[capitalize(rank)]: [jointext(names, ", ")]"
	lines += "Living members in this land: [faith_members_here(religion)]"
	if (isnum(F["grade"]) && F["grade"] >= 0)
		lines += "House of worship: [lowertext(faith_house_grade_name(F["grade"]))]" // faith_houses.dm
	lines += faith_givers_lines(F)
	if (faith_points_now())
		lines += "Your faith points: [faith_points_now()]"
	var/list/cast_out = faith_anathema_names(religion)
	if (cast_out.len)
		lines += "Anathema: [html_encode(jointext(cast_out, ", "))]"
	var/list/mine = faith_step_on(F, ckey)
	lines += "Your rank: [faith_rank_now()][religious_title ? " ([religious_title])" : ""]"
	if (mine)
		lines += "You are under [faith_step_name(mine["step"])]: [html_encode(mine["reason"])]"
	to_chat(src, "<div class='examine'>[jointext(lines, "<br>")]</div>")

/mob/living/human/proc/faith_show_record()
	var/list/F = faith_get(religion)
	if (!F || !religious_leader)
		return
	var/list/lines = list("<b>The record of the [html_encode(religion)] faith</b>")
	if (islist(F["log"]))
		for (var/list/entry in F["log"])
			lines += "[time2text(entry["at"], "YYYY-MM-DD")]: [html_encode(entry["text"])]"
	to_chat(src, "<div class='examine'>[jointext(lines, "<br>")]</div>")

/obj/item/weapon/book/holybook
	name = "holy book"
	icon_state = "holybook"
	title = "Holy Book"
	desc = "A blank book."
	var/religion = "none"
	var/religion_type = "none"
	flammable = TRUE
	unique = TRUE

// The faith's record (symbol, colours, style) once it can be read: see
// faith_look() in faith_registry.dm, which waits for a world load to finish.
/proc/religion_look_data(religion)
	return faith_look(religion)

/obj/item/weapon/book/holybook/New()
	..()
	spawn(10)
		if (religion != "none")
			name = "[title]"
			desc = "This is the [title], the holy book of the [religion] religion. Written by [author]."
			var/list/look = religion_look_data(religion)
			if (!look)
				return
			var/image/overc = image("icon" = icon, "icon_state" = "holybook_o1")
			overc.color = look["color2"]
			overlays += overc
			var/image/overs = image("icon" = icon, "icon_state" = "holybook_[look["symbol"]]")
			overs.color = look["color1"]
			overlays += overs
			update_icon()

/obj/item/weapon/book/holybook/attack_self(var/mob/living/human/user as mob)
	if (user.religion == religion && religion != "none")
		var/choice = WWinput(user, "[title]", "Holy Book", "Read", list("Read", "Read aloud", "Cancel"))
		if (choice == "Read aloud")
			read_canon_aloud(user)
			return
		if (choice == "Read")
			to_chat(user, "You read the holy book of your religion.")
			faith_god_show_commandments(user, religion) // faith_gods.dm
	else if (religion != "none")
		if (faith_barred(religion, user))
			to_chat(user, SPAN_WARNING("The [religion] faith has cast you out."))
			return
		var/read_time = user.religious_clergy == "Clerics" ? 200 : 300
		to_chat(user, "You start reading the [title]...")
		if (do_after(user, read_time, src))
			var/choice = WWinput(user, "After reading the [title], you feel attracted to the [religion] religion. Do you want to convert?[user.religion != "none" ? " You would leave the [user.religion] religion." : ""]", "[title]", "Yes", list("Yes","No"))
			if (choice == "Yes" && user.faith_join(religion))
				to_chat(user, ("<big>You convert to the [religion] religion!</big>"))

/obj/item/weapon/book/holybook/proc/read_canon_aloud(mob/living/human/H)
	if (!istype(H) || religion == "none")
		return 0
	var/speaker_problem = read_aloud_speaker_problem(H)
	if (speaker_problem)
		to_chat(H, SPAN_WARNING(speaker_problem))
		return 0
	var/list/F = faith_get(religion)
	var/list/canon = F && islist(F["canon"]) ? F["canon"] : null
	var/verse = (canon && canon.len) ? pick(canon) : null
	H.visible_message(SPAN_NOTICE("[H] opens [src] and reads aloud from the scriptures of [religion]."), SPAN_NOTICE("You read aloud from [src]."))
	if (verse)
		to_chat(H, SPAN_NOTICE("\"[html_encode(verse)]\""))
	if (!do_after(H, 100, src) || QDELETED(src) || read_aloud_speaker_problem(H))
		return 0
	var/heard = 0
	for (var/mob/living/human/L in range(5, H))
		if (!L.can_hear_reading())
			continue
		if (L != H && verse)
			to_chat(L, SPAN_NOTICE("\"[html_encode(verse)]\""))
		L.need_note_prayer(NEED_VALUE_MAX)
		if (world.time >= L.faith_canon_mood_next)
			L.faith_canon_mood_next = world.time + 144000 // 4 hours
			L.adjust_mood(1, "hearing scripture read aloud")
			L.adaptStat("philosophy", 0.1)
		heard++
	return heard



/obj/item/weapon/poster/religious
	name = "rolled religious poster"
	icon = 'icons/obj/library.dmi'
	icon_state = "poster_rolled"
	desc = "A rolled poster."
	var/religion = "none"
	var/symbol = "Cross"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	flammable = TRUE
	force = 0

/obj/item/weapon/poster/religious/New()
	..()
	spawn(10)
		if (religion != "none")
			name = "rolled [religion]'s poster"
			desc = "This is a rolled [religion] religion propaganda poster. Ready to deploy."

/obj/structure/poster/religious
	name = "religious poster"
	icon = 'icons/obj/library.dmi'
	icon_state = "poster_base"
	desc = "A blank poster."
	var/religion = "none"
	var/symbol = "Cross"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	flammable = TRUE
	layer = 3.2

/obj/structure/poster/religious/New()
	..()
	invisibility = 101
	spawn(10)
		var/list/look = religion_look_data(religion)
		if (look)
			name = "[religion]'s poster"
			desc = "This is a [religion] religion propaganda poster."
			var/image/overc = image("icon" = icon, "icon_state" = "poster_base_o1")
			overc.color = look["color2"]
			overlays += overc
			var/image/overc1 = image("icon" = icon, "icon_state" = "poster_base_o2")
			overc1.color = look["color1"]
			overlays += overc1
			var/image/overs = image("icon" = icon, "icon_state" = "holybook_[look["symbol"]]")
			overs.color = look["color1"]
			overlays += overs
		transform = matrixangle(rand(-9,9))
		update_icon()
		invisibility = 0

/obj/structure/poster/religious/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (W.sharp)
		user.visible_message("<span class ='danger'>[user] starts ripping off \the [src]!</span>", "<span class ='danger'>You start ripping off \the [src]!</span>")
		if (do_after(user, 70, src))
			user.visible_message("<span class ='warning'>[user] rips \the [src]!</span>", "<span class = 'warning'>You rip off \the [src]!</span>")
			overlays.Cut()
			icon_state = "poster_ripped"
			color = color2
			update_icon()
	else
		..()

obj/structure/altar
	name = "religious altar"
	icon = 'icons/obj/cross.dmi'
	icon_state = "wood_altar"
	desc = "A religious altar."
	var/religion = "none"
	var/symbol = "Cross"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	flammable = TRUE
	health = 70
	var/tmp/session = FALSE
/obj/structure/altar/New()
	..()
	invisibility = 101
	spawn(10)
		var/list/look = religion_look_data(religion)
		if (look)
			faith_altar_dress(look) // faith_holy_sites.dm
		update_icon()
		invisibility = 0

/obj/structure/altar/examine(mob/user, distance)
	. = ..()
	var/list/cast_out = faith_anathema_names(religion)
	if (cast_out.len)
		to_chat(user, SPAN_WARNING("A notice of anathema names: [html_encode(jointext(cast_out, ", "))]."))

/obj/structure/altar/attackby(obj/item/W as obj, mob/living/human/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	if (user.a_intent == I_HELP && user.religion == religion && (user.faith_rank_now() in list("clergy", "head")))
		if (istype(W, /obj/item/clothing/accessory/armband/talisman))
			var/obj/item/clothing/accessory/armband/talisman/T = W
			if (T.religion != religion)
				to_chat(user, "You start destroying \the [W] in the name of your religion, [religion]...")
				if (do_after(user, 100, src))
					to_chat(user, "You destroy \the [W]!")
					qdel(W)
					return
		else if (istype(W, /obj/item/weapon/book/holybook))
			var/obj/item/weapon/book/holybook/T = W
			if (T.religion != religion)
				to_chat(user, "You start destroying \the [W] in the name of your religion, [religion]...")
				if (do_after(user, 100, src))
					to_chat(user, "You destroy \the [W]!")
					qdel(W)
					return
		return
	var/dmg_mult = arcane_mundane_damage_mult(W)
	switch(W.damtype)
		if ("fire")
			if (flammable)
				health -= W.force * dmg_mult
			else
				health -= W.force * 0.20 * dmg_mult
		else
			health -= W.force * 0.20 * dmg_mult
	playsound(get_turf(src), 'sound/effects/wood_cutting.ogg', 100)
	user.do_attack_animation(src)
	if (health <= 0)
		faith_altar_broken(user) // faith_temples.dm
		SEND_SIGNAL(divine_signal_bus_get(), COMSIG_ALTAR_BROKEN, src, user)
	try_destroy()
	..()



obj/structure/altar/attack_hand(mob/living/human/H as mob)
	if (religion == "none" && istext(H.religion) && H.religion != "none" && (H.faith_rank_now() in list("clergy", "head")) && H.faith_may_worship())
		if (WWinput(H, "Consecrate this altar to [H.religion]?", "Consecrate", "No", list("Yes", "No")) == "Yes")
			if (QDELETED(src) || QDELETED(H) || !H.Adjacent(src) || religion != "none" || !istext(H.religion) || H.religion == "none" || !(H.faith_rank_now() in list("clergy", "head")))
				return
			H.visible_message(SPAN_NOTICE("[H] begins consecrating \the [src]."), SPAN_NOTICE("You begin consecrating \the [src]."))
			if (do_after(H, 100, src) && !QDELETED(src) && !QDELETED(H) && H.Adjacent(src) && religion == "none" && istext(H.religion) && H.religion != "none" && (H.faith_rank_now() in list("clergy", "head")))
				religion = H.religion
				var/list/look = religion_look_data(religion)
				if (look)
					faith_altar_dress(look)
				update_icon()
				to_chat(H, SPAN_NOTICE("You consecrate \the [src] to [religion]."))
		return
	if (H.religion == religion && (H.faith_rank_now() in list("clergy", "head")) && H.faith_may_worship())
		var/list/actions = list("Cancel", "Worshipping Session", "Conversion")
		if (H.religious_leader && H.divine_patron && !H.faith_god_dormant() && !faith_god_of(religion)) // faith_gods.dm (hidden)
			actions += "Seek our god"
		if (offering_enabled()) // faith_offering.dm
			actions += "Lead an offering"
		var/choice = WWinput(H, "What action do you want to perform?", "[religion]'s Altar", "Cancel", actions)
		switch(choice)
			if ("Cancel")
				return
			if ("Seek our god")
				H.faith_god_seek_here()
			if ("Lead an offering")
				H.offering_lead(src) // faith_offering.dm
			if ("Worshipping Session")
				H.faith_hold_worship(src) // faith_worship.dm

			if ("Conversion")
				if (H.faith_sanct_blocks()) // faith_sanctity.dm
					return
				var/list/closemobs = list("Cancel")
				for (var/mob/living/human/M in range(2,loc))
					if (storey_out_of_reach(H, M))
						continue
					if (M.religion != religion && !faith_barred(religion, M))
						closemobs += M
				var/choice3 = WWinput(H, "Who do you want to convert?", "[religion]'s Altar", "Cancel", closemobs)
				if (choice3 == "Cancel")
					return
				else
					var/mob/living/human/choice2 = choice3
					var/answer = WWinput(choice2, "[H] asks you to convert to his religion, [H.religion]. Will you accept?", null, "Yes", list("Yes","No"))
					if (answer == "Yes")
						if (!choice2.faith_join(religion))
							return
						to_chat(usr, ("[choice2] accepts your offer. They are worshipping [H.religion]."))
						to_chat(choice2, ("You accept [H]'s offer. You are now worshipping [H.religion]."))
						return
					else if (answer == "No")
						to_chat(usr, ("[choice2] has rejected your offer."))
						return
					else
						return
	else
		..()

/* Religious Structures*/ //(not counting monuments)
/* Wood Altars*/ //and wood-like

obj/structure/altar/wood
	name = "wood altar"
	icon_state = "wood_altar"
	flammable = TRUE
	health = 70

obj/structure/altar/bamboo
	name = "bamboo altar"
	icon_state = "bamboo_altar"
	flammable = TRUE
	health = 70

/* Stone Altars*/

obj/structure/altar/stone
	name = "stone altar"
	icon_state = "stone_altar"
	flammable = FALSE
	health = 160

obj/structure/altar/stone/material/obsidian
	name = "obsidian altar"
	icon_state = "obsidian_altar"
	flammable = FALSE
	health = 160

obj/structure/altar/darkstone
	name = "darkstone altar"
	icon_state = "blood_altar"
	flammable = FALSE
	health = 160

obj/structure/altar/sandstone
	name = "sandstone altar"
	icon_state = "sandstone_altar"
	flammable = FALSE
	health = 160

obj/structure/altar/marble
	name = "marble altar"
	icon_state = "marble_altar"
	flammable = FALSE
	health = 110

/* Metal Altars*/

obj/structure/altar/iron
	name = "iron altar"
	icon_state = "iron_altar"
	flammable = FALSE
	health = 120

/* Religious Banners*/

/obj/structure/banner/religious
	name = "religious banner"
	icon = 'icons/obj/cross.dmi'
	icon_state = "wall_banner"
	desc = "A white banner."
	var/religion = "none"
	var/symbol = "Cross"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	flammable = TRUE
	layer = 3.21

/obj/structure/banner/religious/New()
	..()
	invisibility = 101
	spawn(10)
		if (religion != "none")
			name = "[religion]'s banner"
			desc = "This is a [religion] religion banner."
			var/list/look = religion_look_data(religion)
			if (look)
				var/image/overc = image("icon" = icon, "icon_state" = "wall_banner_1")
				overc.color = look["color2"]
				overlays += overc
				var/image/overc1 = image("icon" = icon, "icon_state" = "wall_banner_2")
				overc1.color = look["color1"]
				overlays += overc1
				var/image/overs = image("icon" = icon, "icon_state" = "banner_[look["symbol"]]")
				overs.color = look["color1"]
				overlays += overs
		update_icon()
		invisibility = 0

/obj/structure/banner/religious/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (banner_wall_tool(W, user))
		return
	if (W.sharp)
		user.visible_message("<span class ='danger'>[user] starts ripping off \the [src]!</span>", "<span class ='danger'>You start ripping off \the [src]!</span>")
		if (do_after(user, 130, src))
			user.visible_message("<span class ='warning'>[user] rips \the [src]!</span>", "<span class = 'warning'>You rip off \the [src]!</span>")
			qdel(src)
	else
		..()

/mob/proc/religion_list()
	set name = "Check Religion List"
	set category = "Faction"
	set src = usr
	if (usr != src)
		return
	show_religion_list()

/mob/proc/show_religion_list()
	if (!nano_viewer_present(src) || !map || !map.civilizations)
		return
	// Only public names, traditions and living member counts enter this
	// reader, largest faith first.
	var/list/entries = list()
	var/list/R = faith_registry()
	for (var/rel in R)
		var/list/F = R[rel]
		var/members = faith_members_here(rel)
		var/list/row = list("name" = html_encode("[rel]"), "tradition" = F["style"], "members" = members, "grade" = max(-1, faith_house_grade(rel)))
		var/at = entries.len + 1
		for (var/i = 1, i <= entries.len, i++)
			var/list/other = entries[i]
			if (other["members"] < members)
				at = i
				break
		entries.Insert(at, list(row))
	var/list/data = list("religions" = entries)
	var/mob/user = src
	var/ui_key = "religion_list"
	var/datum/nanoui/ui = GLOB.nanomanager.try_update_ui(user, src, ui_key, null, data, TRUE)
	if (!ui)
		var/datum/topic_state/reader/religion_list/reader_state = new(user, user)
		ui = new /datum/nanoui/tgui/snapshot(user, src, ui_key, "religion_list.tmpl", "Religion List", 450, 450, _state = reader_state)
		ui.use_on_close_logic(FALSE)
		ui.set_initial_data(data)
		ui.open()

// The original /mob reader is also registered for observers on nomad maps.
// Do not introduce living/conscious/human or religion-membership restrictions.
/datum/topic_state/reader/religion_list/reader_allowed(mob/user)
	return map && map.civilizations
