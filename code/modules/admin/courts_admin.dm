// Admin > Courts (binding law plan; docs/faction-justice.md). Every court in
// this world, its laws and allowances, and the requests for more laws. Staff
// set a court's allowance for either book; every change is logged and shown to
// staff. Later plan steps add rulings, appeals and freezes here.
/// Shows an admin the faction courts, their law allowances and pending requests.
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
	var/choice = input(src, "What do you want to do?", "Courts") as null|anything in list("Set a law allowance", "Set the death mark window", "Nothing")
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
