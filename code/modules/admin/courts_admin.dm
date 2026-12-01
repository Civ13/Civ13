// Admin > Courts (binding law plan; docs/faction-justice.md). Every court in
// this world, its laws and allowances, and the requests for more laws. Staff
// set a court's allowance for either book, the death mark window, decide
// appeals, void or reduce rulings, freeze courts and lift a judge's immunity
// for corruption (faction_appeals.dm). Every change is logged and shown to staff.
/client/proc/courts_admin()
	set name = "Courts"
	set category = "Admin"
	set desc = "Faction courts: law allowances and requests."
	if(!check_rights(R_ADMIN))
		return
	if(!map)
		return
	var/list/S = map.justice_state()
	var/list/lines = list("<b>Courts</b>")
	var/list/named = list()
	for(var/court in S)
		var/list/R = map.justice_record(court)
		var/name = justice_court_name(court)
		named[name] = court
		var/line = "[html_encode(name)]: [map.justice_law_count(court, "criminal")]/[map.justice_allowance(court, "criminal")] criminal, [map.justice_law_count(court, "civil")]/[map.justice_allowance(court, "civil")] civil laws"
		var/list/ask = R["allowance_request"]
		if(islist(ask))
			line += ". <b>Asks for [ask["wanted"]] [ask["book"]] laws</b> ([html_encode(ask["by"])])"
		lines += line
	if(lines.len == 1)
		lines += "No court has written anything yet."
	lines += "Death mark window: [justice_death_days()] days."
	to_chat(src, jointext(lines, "<br>"))
	if(!named.len)
		return
	var/choice = input(src, "What do you want to do?", "Courts") as null|anything in list("Rulings and appeals", "Decide an appeal", "Void or reduce a ruling", "Freeze or unfreeze a court", "Lift a judge's immunity", "Switch a warded law off", "Set a law allowance", "Set the death mark window", "Nothing")
	if(choice == "Switch a warded law off")
		var/list/warded = justice_magic_laws_listing() // faction_magic_law.dm
		var/pick = warded.len ? input(src, "Switch off which warded law?", "Courts") as null|anything in warded : null
		if(!pick || !check_rights(R_ADMIN))
			return
		var/list/law = warded[pick]
		law -= "ward"
		message_admins("[key_name_admin(usr)] switched off the warded law [html_encode(pick)].")
		log_admin("[key_name(usr)] switched off the warded law [pick].")
		return
	if(choice in list("Rulings and appeals", "Decide an appeal", "Void or reduce a ruling", "Freeze or unfreeze a court", "Lift a judge's immunity"))
		courts_admin_oversight(choice, named)
		return
	if(choice == "Set the death mark window")
		var/days = input(src, "Real days a served death warrant marks a character for death (1 to 14; now [justice_death_days()]):", "Courts", justice_death_days()) as null|num
		if(!isnum(days) || !check_rights(R_ADMIN))
			return
		days = justice_set_death_days(days)
		message_admins("[key_name_admin(usr)] set the court death mark window to [days] days.")
		log_admin("[key_name(usr)] set the court death mark window to [days] days.")
		return
	if(choice != "Set a law allowance")
		return
	var/pick = input(src, "Which court?", "Courts") as null|anything in named
	if(!pick)
		return
	var/court = named[pick]
	var/book = input(src, "Which book?", "Courts") as null|anything in justice_books()
	if(!book)
		return
	var/total = input(src, "How many [book] laws may [pick] keep in all? (now [map.justice_allowance(court, book)])", "Courts", map.justice_allowance(court, book)) as null|num
	if(!isnum(total))
		return
	if(map.justice_allowance_grant(court, book, total, key_name(usr)))
		message_admins("[key_name_admin(usr)] set the [book] law allowance of [html_encode(pick)] to [max(0, round(total))].")

// Rulings, appeals, voids, freezes and immunity (faction_appeals.dm).
/client/proc/courts_admin_oversight(choice, list/named)
	if(!check_rights(R_ADMIN))
		return
	var/list/rulings = list()
	var/list/S = map.justice_state()
	for(var/court in S)
		for(var/id in map.justice_cases(court))
			var/list/C = map.justice_case(court, id)
			if(!islist(C) || C["state"] != "closed" || !isnum(C["ruled"]) || C["ruled"] < recruitment_now() - 7 * 864000)
				continue
			var/list/A = C["appeal"]
			var/label = "[justice_court_name(court)] [id]: [C["name"]] - [C["ruling"]][islist(A) ? " (appeal [A["state"]] to [A["heard_by"]]: [A["reason"]])" : ""]"
			if(choice == "Decide an appeal" && !(islist(A) && A["state"] == "pending"))
				continue
			if(choice == "Void or reduce a ruling" && (C["voided"] || !(C["verdict"] in list("Guilty", "Liable"))))
				continue
			rulings[label] = list(court, id)
	switch(choice)
		if("Rulings and appeals")
			var/list/lines = list("<b>Rulings of the last 7 days</b>")
			for(var/label in rulings)
				lines += html_encode(label)
			for(var/court in S)
				if(map.justice_frozen(court))
					var/list/R = map.justice_record(court)
					lines += "<b>[html_encode(justice_court_name(court))] is frozen until [faction_seal_date(R["frozen_until"])].</b>"
			if(lines.len == 1)
				lines += "None."
			to_chat(src, jointext(lines, "<br>"))
		if("Decide an appeal", "Void or reduce a ruling")
			if(!rulings.len)
				to_chat(src, "Nothing to decide.")
				return
			var/pick = input(src, "Which ruling?", "Courts") as null|anything in rulings
			if(!pick)
				return
			var/list/which = rulings[pick]
			var/list/C = map.justice_case(which[1], which[2])
			var/list/decisions = choice == "Decide an appeal" ? list("Uphold", "Overturn", "Reduce") : list("Void", "Reduce")
			var/decision = input(src, "Decision on [pick]:", "Courts") as null|anything in decisions
			if(!decision)
				return
			var/amount = null
			if(decision == "Reduce")
				amount = input(src, "Reduce [C["sentence"]] from [C["amount"]] to:", "Courts", 1) as null|num
			var/reason = input(src, "Reason (shown on the court record):", "Courts") as null|text
			if(!length(reason) || !check_rights(R_ADMIN))
				return
			var/by = "staff ([reason])"
			var/line
			if(choice == "Decide an appeal")
				line = map.justice_appeal_decide(which[1], which[2], decision, by, amount)
			else if(decision == "Void")
				line = map.justice_ruling_undo(which[1], which[2], by)
				if(line)
					map.justice_log(which[1], "Staff voided the ruling on case [which[2]]: [reason].")
			else
				line = map.justice_ruling_reduce(which[1], which[2], amount, by)
				if(line)
					map.justice_log(which[1], "Staff reduced the ruling on case [which[2]]: [reason].")
			if(!line)
				to_chat(src, "That cannot be done on this ruling.")
				return
			message_admins("[key_name_admin(usr)] [lowertext(decision)] ruling [which[2]] of [html_encode(justice_court_name(which[1]))]: [html_encode(line)] ([html_encode(reason)]).")
			log_admin("[key_name(usr)] [lowertext(decision)] ruling [which[2]] of [which[1]]: [line] ([reason]).")
		if("Freeze or unfreeze a court")
			var/pick = input(src, "Which court?", "Courts") as null|anything in named
			if(!pick)
				return
			var/court = named[pick]
			var/days = input(src, "Freeze [pick] for how many days? 0 unfreezes. A frozen court keeps its records but holds no hearings, signs no warrants, writes no laws, and its binding effects wait.", "Courts", 3) as null|num
			var/reason = input(src, "Reason (shown on the court record):", "Courts") as null|text
			if(!isnum(days) || !length(reason) || !check_rights(R_ADMIN))
				return
			days = clamp(round(days), 0, 30)
			var/list/R = map.justice_record(court)
			R["frozen_until"] = days ? recruitment_now() + days * 864000 : null
			map.justice_log(court, days ? "Staff froze the court for [days] days: [reason]." : "Staff unfroze the court: [reason].")
			message_admins("[key_name_admin(usr)] [days ? "froze [html_encode(pick)] for [days] days" : "unfroze [html_encode(pick)]"]: [html_encode(reason)].")
			log_admin("[key_name(usr)] [days ? "froze [court] for [days] days" : "unfroze [court]"]: [reason].")
		if("Lift a judge's immunity")
			var/account = lowertext(trim(input(src, "The judge's ckey (every character of the player loses immunity):", "Courts") as null|text))
			var/reason = input(src, "The corruption proven (shown on cases against them):", "Courts") as null|text
			if(!length(account) || !length(reason) || !check_rights(R_ADMIN))
				return
			justice_lift_immunity(account, key_name(usr), copytext(reason, 1, 121))
			message_admins("[key_name_admin(usr)] lifted the judicial immunity of [account] for corruption: [html_encode(reason)].")
			log_admin("[key_name(usr)] lifted the judicial immunity of [account] for corruption: [reason].")
