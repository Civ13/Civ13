// The Art of the Deal work week (Val, 2026-12-19): the round is a five-day work
// week, as in Sub Rosa's Round mode. Each day the companies get deal missions by
// e-mail, payday comes at the close, share prices move, and the company worth the
// most at Friday's close wins. Reaching the valuation cap still ends it early.

/// Deciseconds in one working day (12 minutes).
#define AOTD_DAY_LENGTH 7200
/// Deciseconds between deal missions during a day (4 minutes).
#define AOTD_MISSION_GAP 2400
/// Days in the work week.
#define AOTD_WEEK_DAYS 5
/// Shares each company lists on the JUNGLE Bank.
#define AOTD_SHARES_PER_COMPANY 10
/// Highest daily salary a CEO can set, in dollars.
#define AOTD_MAX_SALARY 500
/// Dollars each company's safe gets when Monday opens.
#define AOTD_OPENING_CAPITAL 2000

/obj/map_metadata/art_of_the_deal
	/// Current day of the week, 0 before Monday opens.
	var/week_day = 0
	/// Missions sent today.
	var/missions_today = 0
	/// Company name -> daily salary in dollars.
	var/list/salaries = null
	/// Mission counter, used to tag mission disks.
	var/mission_serial = 0

/// The company e-mail address the deal programs read.
/proc/aotd_company_mail(company)
	switch (company)
		if ("Rednikov Industries")
			return "mail@rednikov.ug"
		if ("Giovanni Blu Stocks")
			return "mail@blu.ug"
		if ("Kogama Kraftsmen")
			return "mail@kogama.ug"
		if ("Goldstein Solutions")
			return "mail@goldstein.ug"
	return null

/// The colour word a company's disks, keys and radios use.
/proc/aotd_company_colour(company)
	switch (company)
		if ("Rednikov Industries")
			return "red"
		if ("Giovanni Blu Stocks")
			return "blue"
		if ("Kogama Kraftsmen")
			return "green"
		if ("Goldstein Solutions")
			return "yellow"
	return null

/// Weekday name for a day number.
/proc/aotd_day_name(day)
	var/list/names = list("Monday", "Tuesday", "Wednesday", "Thursday", "Friday")
	if (day >= 1 && day <= names.len)
		return names[day]
	return "the weekend"

/// Returns the safes belonging to a company.
/proc/aotd_company_safes(company)
	. = list()
	for (var/obj/structure/closet/safe/SF in all_safes)
		if (SF.faction == company)
			. += SF

/// A company's valuation: the dollars in its safe plus its points.
/obj/map_metadata/art_of_the_deal/proc/company_valuation(company)
	var/total = scores[company]
	for (var/obj/structure/closet/safe/SF in aotd_company_safes(company))
		for (var/obj/item/stack/money/M in SF)
			total += M.amount * M.value / 4
	return total

/// Removes up to `dollars` from a company's safes and returns how many dollars were taken.
/proc/aotd_take_from_safe(company, dollars)
	var/wanted = dollars * 4
	var/taken = 0
	for (var/obj/structure/closet/safe/SF in aotd_company_safes(company))
		for (var/obj/item/stack/money/M in SF)
			if (taken >= wanted)
				break
			var/coins = min(M.amount, ceil((wanted - taken) / M.value))
			if (coins <= 0)
				continue
			M.amount -= coins
			taken += coins * M.value
			if (M.amount <= 0)
				qdel(M)
			else
				M.update_icon()
	return taken / 4

/// Mails `message` to a company's inbox.
/proc/aotd_mail_company(company, subject, message, sender = "deals@monkeysoft.ug")
	var/address = aotd_company_mail(company)
	if (!address || !map)
		return
	var/datum/email/E = new /datum/email
	E.subject = subject
	E.sender = sender
	E.receiver = address
	E.message = message
	E.date = roundduration2text()
	E.read = FALSE
	if (!map.emails[address])
		map.emails[address] = list()
	map.emails[address] += list(E)

///////////////////////////// THE WEEK /////////////////////////////

/// Starts the work week once the grace wall lifts.
/obj/map_metadata/art_of_the_deal/proc/start_week()
	salaries = list()
	for (var/company in aotd_companies())
		salaries[company] = 20
	list_company_shares()
	addtimer(CALLBACK(src, PROC_REF(open_day)), max(10, grace_wall_timer - world.time))

/// Opens the next day: new disks on Monday, then missions through the day.
/obj/map_metadata/art_of_the_deal/proc/open_day()
	if (ticker && ticker.finished)
		return
	week_day++
	missions_today = 0
	to_chat(world, "<font size=3 color='yellow'><b>[aotd_day_name(week_day)], 9 AM. The market is open.</b></font>")
	if (week_day == 1)
		spawn_disks(FALSE)
		for (var/company in aotd_companies())
			for (var/obj/structure/closet/safe/SF in aotd_company_safes(company))
				aotd_pay_dollars(SF.opened ? SF.loc : SF, AOTD_OPENING_CAPITAL)
				break
	send_mission()
	addtimer(CALLBACK(src, PROC_REF(close_day)), AOTD_DAY_LENGTH)

/// Sends one deal mission, then schedules the next for later in the day.
/obj/map_metadata/art_of_the_deal/proc/send_mission()
	if (ticker && ticker.finished)
		return
	missions_today++
	switch ((mission_serial % 3) + 1)
		if (1)
			mission_transaction()
		if (2)
			mission_acquisition()
		if (3)
			mission_three_way()
	if (missions_today * AOTD_MISSION_GAP < AOTD_DAY_LENGTH - AOTD_MISSION_GAP / 2)
		addtimer(CALLBACK(src, PROC_REF(send_mission)), AOTD_MISSION_GAP)

/// Closes the day: payday, share prices, a recap, and on Friday the winner.
/obj/map_metadata/art_of_the_deal/proc/close_day()
	if (ticker && ticker.finished)
		return
	pay_salaries()
	update_share_prices()
	var/list/lines = list("<font size=3 color='yellow'><b>The Daily Ledger - [aotd_day_name(week_day)] close</b></font>")
	for (var/company in aotd_companies())
		lines += "<font color='yellow'>[company]: $[round(company_valuation(company))] ([aotd_share_price(company)] a share)</font>"
	lines += "<font color='yellow'>Sheriff Office: [police_score()] points (needs [police_target()] to hold the county)</font>"
	to_chat(world, jointext(lines, "<br>"))
	if (week_day >= AOTD_WEEK_DAYS)
		end_week()
		return
	addtimer(CALLBACK(src, PROC_REF(open_day)), 10)

/// Friday's close: the most valuable company wins and the richest people are named.
/obj/map_metadata/art_of_the_deal/proc/end_week()
	var/best = null
	var/best_value = -INFINITY
	for (var/company in aotd_companies())
		var/value = company_valuation(company)
		if (value > best_value)
			best_value = value
			best = company
	if (best)
		to_chat(world, SPAN_NOTICE("<font size=4>The week is over. [best] closes Friday worth $[round(best_value)] and wins!</font>"))
	if (police_score() >= police_target())
		to_chat(world, SPAN_NOTICE("<font size=3>The Sheriff's Office held the county with [police_score()] points.</font>"))
	else
		to_chat(world, SPAN_WARNING("<font size=3>The Sheriff's Office lost the county: [police_score()] of the [police_target()] points it needed.</font>"))
	announce_rich_list()
	win_condition_spam_check = TRUE
	ticker.finished = TRUE

/// Points the Sheriff's Office needs by Friday: half the leading company's worth, and at least 1,000.
/obj/map_metadata/art_of_the_deal/proc/police_target()
	var/best = 0
	for (var/company in aotd_companies())
		best = max(best, company_valuation(company))
	return max(1000, round(best / 2))

///////////////////////////// MISSIONS /////////////////////////////

/// Puts a real and a fake mission disk of `owner` in its vault, both meant for `buyer`.
/obj/map_metadata/art_of_the_deal/proc/vault_mission_disks(owner, buyer, value)
	var/colour = aotd_company_colour(owner)
	if (!colour)
		return
	var/real_path = text2path("/obj/item/weapon/disk/[colour]")
	var/fake_path = text2path("/obj/item/weapon/disk/[colour]/fake")
	for (var/obj/structure/closet/safe/SF in aotd_company_safes(owner))
		var/atom/where = SF.opened ? SF.loc : SF
		var/obj/item/weapon/disk/real = new real_path(where)
		var/obj/item/weapon/disk/fake = new fake_path(where)
		for (var/obj/item/weapon/disk/D in list(real, fake))
			D.mission_buyer = buyer
			D.mission_value = value
		return

/// Transaction: one company holds a disk another company will pay for.
/obj/map_metadata/art_of_the_deal/proc/mission_transaction()
	mission_serial++
	var/list/companies = shuffle(aotd_companies())
	var/seller = companies[1]
	var/buyer = companies[2]
	var/value = rand(4, 8) * 100
	vault_mission_disks(seller, buyer, value)
	aotd_mail_company(seller, "Transaction", "A [aotd_company_colour(seller)] disk in your vault is wanted by [buyer]. It is worth $[value] to them once it is in one of their computers. Sell it for what you can get. Only you can tell your real disk from your fake.")
	aotd_mail_company(buyer, "Transaction", "[seller] holds a [aotd_company_colour(seller)] disk meant for you. Put the real one in your computer for $[value] and [value] points; a fake costs you [value / 2] points. Agree a price with them.")

/// Acquisition: a courier dropped a disk at a postbox; the recipient and one rival hear of it.
/obj/map_metadata/art_of_the_deal/proc/mission_acquisition()
	mission_serial++
	if (!delivery_locations.len)
		mission_transaction()
		return
	var/list/companies = shuffle(aotd_companies())
	var/recipient = companies[1]
	var/owner = companies[2]
	var/rival = companies[3]
	var/list/spot = pick(delivery_locations)
	var/turf/T = locate(spot[2], spot[3], 1)
	if (!T)
		return
	var/colour = aotd_company_colour(owner)
	var/disk_path = text2path("/obj/item/weapon/disk/[colour]")
	var/obj/item/weapon/disk/D = new disk_path(T)
	var/value = rand(6, 10) * 100
	D.mission_buyer = recipient
	D.mission_value = value
	var/where = "the [spot[4]] [spot[1]] postbox ([spot[2]],[spot[3]])"
	aotd_mail_company(recipient, "Acquisition", "A courier left a [colour] disk for you at [where]. Get it into one of your computers for $[value] and [value] points. Word may have got out.")
	aotd_mail_company(rival, "Rumour", "A courier dropped a [colour] disk for [recipient] at [where]. It is worth $[value] to them.", "friend@monkeysoft.ug")

/// 3-Way Deal: three companies each hold the disk the next one needs.
/obj/map_metadata/art_of_the_deal/proc/mission_three_way()
	mission_serial++
	var/list/companies = shuffle(aotd_companies())
	var/a = companies[1]
	var/b = companies[2]
	var/c = companies[3]
	var/value = rand(5, 9) * 100
	vault_mission_disks(a, b, value)
	vault_mission_disks(b, c, value)
	vault_mission_disks(c, a, value)
	var/list/pairs = list(list(a, b, c), list(b, c, a), list(c, a, b))
	for (var/list/P in pairs)
		aotd_mail_company(P[1], "3-Way Deal", "Your vault holds a [aotd_company_colour(P[1])] disk meant for [P[2]]. You need the [aotd_company_colour(P[3])] disk [P[3]] holds, worth $[value] and [value] points in your computer. Three companies, three disks: trade, or take.")

///////////////////////////// PAYROLL /////////////////////////////

/// Pays every company member present their salary from the company safe into their JUNGLE Bank account.
/obj/map_metadata/art_of_the_deal/proc/pay_salaries()
	for (var/company in aotd_companies())
		var/salary = salaries ? salaries[company] : 0
		if (!salary)
			continue
		for (var/mob/living/human/H in player_list)
			if (H.civilization != company || H.stat == DEAD || !H.client)
				continue
			var/paid = aotd_take_from_safe(company, salary)
			if (paid <= 0)
				to_chat(H, SPAN_WARNING("Payday: [company]'s safe is empty. You are not paid today."))
				continue
			marketplaceaccounts[H.name] += paid * 4
			to_chat(H, SPAN_NOTICE("Payday: [company] paid $[paid] into your JUNGLE Bank account."))

/// Whether H runs a company.
/proc/aotd_is_ceo(mob/living/human/H)
	return istype(H) && findtext(H.original_job_title, " CEO") && (H.civilization in aotd_companies())

/// CEO verb: sets the company's daily salary.
/mob/living/human/proc/aotd_set_salary()
	set category = "IC"
	set name = "Set Salaries"
	set desc = "Set the daily salary your company pays each employee."
	if (!aotd_is_ceo(src) || !istype(map, /obj/map_metadata/art_of_the_deal))
		return
	var/obj/map_metadata/art_of_the_deal/AD = map
	var/amount = WWinput(src, "Daily salary per employee, in dollars (0 to [AOTD_MAX_SALARY]). It is paid from the safe at each day's close.", "Set Salaries", AD.salaries ? AD.salaries[civilization] : 0, "num")
	if (!isnum(amount) || stat || !aotd_is_ceo(src))
		return
	amount = clamp(round(amount), 0, AOTD_MAX_SALARY)
	if (!AD.salaries)
		AD.salaries = list()
	AD.salaries[civilization] = amount
	for (var/mob/living/human/H in player_list)
		if (H.civilization == civilization)
			to_chat(H, SPAN_NOTICE("[civilization] now pays $[amount] a day."))

/// CEO verb: offers a job to someone standing beside you.
/mob/living/human/proc/aotd_hire()
	set category = "IC"
	set name = "Hire"
	set desc = "Offer a job at your company to someone beside you."
	if (!aotd_is_ceo(src))
		return
	var/list/choices = list()
	for (var/mob/living/human/H in range(1, src))
		if (H == src || H.stat || !H.client)
			continue
		if ((H.civilization in aotd_companies()) || H.civilization == "Sheriff Office" || H.civilization == "Paramedics" || H.civilization == "Government")
			continue
		choices[H.real_name] = H
	if (!choices.len)
		to_chat(src, SPAN_WARNING("Nobody beside you is free to hire."))
		return
	var/picked = WWinput(src, "Who do you offer a job?", "Hire", "Cancel", choices + "Cancel")
	var/mob/living/human/hire = choices[picked]
	if (!hire || !aotd_is_ceo(src))
		return
	var/answer = WWinput(hire, "[real_name] offers you a job at [civilization]. Accept?", "Job Offer", "No", list("Yes", "No"))
	if (answer != "Yes" || hire.stat || get_dist(src, hire) > 1 || (hire.civilization in aotd_companies()))
		to_chat(src, SPAN_WARNING("[hire.real_name] does not take the job."))
		return
	hire.civilization = civilization
	var/colour = aotd_company_colour(civilization)
	var/key_path = text2path("/obj/item/weapon/key/civ/business[colour]")
	var/radio_path = text2path("/obj/item/weapon/radio/walkietalkie/faction[colour]")
	if (key_path)
		hire.put_in_hands(new key_path(get_turf(hire)))
	if (radio_path)
		hire.put_in_hands(new radio_path(get_turf(hire)))
	to_chat(hire, SPAN_NOTICE("You now work for [civilization]."))
	to_chat(src, SPAN_NOTICE("[hire.real_name] now works for [civilization]."))

/// CEO verb: fires an employee, who loses the company's keys and radios.
/mob/living/human/proc/aotd_fire()
	set category = "IC"
	set name = "Fire Employee"
	set desc = "Fire someone who works for your company."
	if (!aotd_is_ceo(src))
		return
	var/list/choices = list()
	for (var/mob/living/human/H in player_list)
		if (H != src && H.civilization == civilization)
			choices[H.real_name] = H
	if (!choices.len)
		to_chat(src, SPAN_WARNING("You have nobody to fire."))
		return
	var/picked = WWinput(src, "Who do you fire?", "Fire Employee", "Cancel", choices + "Cancel")
	var/mob/living/human/fired = choices[picked]
	if (!fired || !aotd_is_ceo(src) || fired.civilization != civilization)
		return
	var/colour = aotd_company_colour(civilization)
	for (var/obj/item/I in fired.GetAllContents())
		if (istype(I, /obj/item/weapon/key/civ) && findtext("[I.type]", "business[colour]"))
			qdel(I)
		else if (istype(I, /obj/item/weapon/radio/walkietalkie) && findtext("[I.type]", "faction[colour]"))
			qdel(I)
	fired.civilization = "Unemployed"
	to_chat(fired, SPAN_WARNING("[real_name] fired you from [civilization]. Your keys and company radio are gone."))
	to_chat(src, SPAN_NOTICE("You fire [fired.real_name]."))

///////////////////////////// SHARES /////////////////////////////

/// Lists each company's shares on the JUNGLE Bank.
/obj/map_metadata/art_of_the_deal/proc/list_company_shares()
	for (var/company in aotd_companies())
		var/colour = aotd_company_colour(company)
		for (var/i = 1, i <= AOTD_SHARES_PER_COMPANY, i++)
			var/code = "[colour]share[i]"
			globalmarketplace[code] = list(company, null, 1, aotd_share_price(company) * 4, "bank", code, 1)

/// Price of one share in dollars: a tenth of a share of the company's valuation, at least $50.
/proc/aotd_share_price(company)
	if (!istype(map, /obj/map_metadata/art_of_the_deal))
		return 0
	var/obj/map_metadata/art_of_the_deal/AD = map
	return max(50, round(AD.company_valuation(company) / (AOTD_SHARES_PER_COMPANY * 10)))

/// Reprices every listed and held share after the day's trading.
/obj/map_metadata/art_of_the_deal/proc/update_share_prices()
	for (var/code in globalmarketplace)
		var/list/entry = globalmarketplace[code]
		if (entry[5] == "bank" && (entry[1] in aotd_companies()))
			entry[4] = aotd_share_price(entry[1]) * 4

/// Names the five richest people: bank account, cash carried and shares held.
/obj/map_metadata/art_of_the_deal/proc/announce_rich_list()
	var/list/worth = list()
	for (var/mob/living/human/H in player_list)
		if (!H.client)
			continue
		var/total = (marketplaceaccounts[H.name] || 0) / 4
		for (var/obj/item/stack/money/M in H.GetAllContents())
			total += M.amount * M.value / 4
		for (var/code in globalmarketplace)
			var/list/entry = globalmarketplace[code]
			if (entry[5] == "bank" && entry[2] == H && entry[7] == 0)
				total += entry[4] / 4
		if (total > 0)
			worth[H.real_name] = round(total)
	if (!worth.len)
		return
	var/list/lines = list("<font size=3 color='yellow'><b>The richest people this week:</b></font>")
	for (var/n = 1, n <= 5 && worth.len, n++)
		var/top = null
		for (var/name in worth)
			if (!top || worth[name] > worth[top])
				top = name
		lines += "<font color='yellow'>[n]. [top]: $[worth[top]]</font>"
		worth -= top
	to_chat(world, jointext(lines, "<br>"))

#undef AOTD_DAY_LENGTH
#undef AOTD_MISSION_GAP
#undef AOTD_WEEK_DAYS
#undef AOTD_SHARES_PER_COMPANY
#undef AOTD_MAX_SALARY
#undef AOTD_OPENING_CAPITAL
