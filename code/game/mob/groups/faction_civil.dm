// Civil suits (binding law plan PR 4; docs/faction-justice.md).
//
// Anyone who was wronged, member or not, can sue anyone before a court at its
// gavel block, under one of its civil laws in force. A suit can be brought over
// a criminal act whatever the criminal verdict; both rulings stand. The court
// may set a filing fee (0 to JUSTICE_FEE_MAX silver), owed to its treasury.
// Courts levy fees and costs only, never taxes.
//
// A suit is a case in the civil book (faction_court_cases.dm) with the
// plaintiff as complainant, heard like any case. Remedies, never above the
// law's maximum:
// - Damages: a judgment of up to 500 silver owed to the plaintiff. Paid by
//   anyone at the court's strongbox; the court holds it for the plaintiff, who
//   collects it there ("Collect what the court holds for me").
// - Return of goods: up to 5 named items or 200 silver from the defendant, who
//   must be present, to the plaintiff.
// - Keep-off order: one registered plot of the court's for up to 14 days.
// - Distraint: lets the creditor of an unpaid judgment take goods from
//   containers on plots held in the debtor's name, up to the debt, each item
//   logged; and lets the court garnish company stakes (below).
//
// Garnishment of stakes (Val, 2026-12-01): at most 49% of one company per
// order, never more than the debtor holds there. The court lists the stake on
// the stock market at a price it sets; when it sells, the price goes to the
// creditor instead of the debtor. Unsold after 7 days, the stake passes to the
// creditor's character at that price. A minimum is always left: distraint
// never takes the coins or tools a person carries.
//
// State, in the court's record:
//   "judgments" = list(id -> list(debtor, debtor name, creditor, creditor name, silver, at, distraint))
//   "held" = list(creditor -> silver the court holds for them)
//   "keepoff" = list(account -> list(name, plot id, until))
//   "garnish" = list(list(token, company, percent, debtor, creditor, judgment id, price, listed at))
//   "civil_fee" = silver

#define JUSTICE_FEE_MAX 50
#define JUSTICE_DAMAGES_MAX 500
#define JUSTICE_KEEPOFF_DAYS 14
#define JUSTICE_GARNISH_PERCENT 49
#define JUSTICE_GARNISH_DAYS 7

/obj/map_metadata/proc/justice_civil_normalize(list/R)
	for (var/key in list("judgments", "held", "keepoff", "garnish"))
		if (!islist(R[key]))
			R[key] = list()
	var/list/J = R["judgments"]
	for (var/id in J.Copy())
		var/list/row = J[id]
		if (!istext(id) || !islist(row) || row.len != 7 || !istext(row[1]) || !istext(row[3]) || !isnum(row[5]) || row[5] <= 0)
			J -= id
	var/list/H = R["held"]
	for (var/account in H.Copy())
		if (!istext(account) || !isnum(H[account]) || H[account] <= 0)
			H -= account
	var/list/K = R["keepoff"]
	for (var/account in K.Copy())
		var/list/row = K[account]
		if (!islist(row) || row.len != 3 || !isnum(row[3]) || row[3] <= recruitment_now())
			K -= account
	var/list/G = R["garnish"]
	for (var/list/row in G.Copy())
		if (!islist(row) || row.len != 8)
			G -= list(row)
	if (!isnum(R["civil_fee"]))
		R["civil_fee"] = 0

/obj/map_metadata/proc/justice_judgment_add(court, debtor, debtor_name, creditor, creditor_name, silver)
	var/list/R = justice_record(court)
	if (!isnum(R["next_case"]))
		R["next_case"] = 1
	var/id = "j[R["next_case"]]"
	R["next_case"]++
	R["judgments"][id] = list(debtor, debtor_name, creditor, creditor_name, round(silver, 0.1), recruitment_now(), FALSE)
	justice_log(court, "[debtor_name] owes [creditor_name] [silver] silver by judgment [id].")
	return id

// Pays worth toward a judgment; the court holds it for the creditor.
// Returns what is still owed, or -1 for no such judgment.
/obj/map_metadata/proc/justice_judgment_pay(court, id, worth)
	var/list/R = justice_record(court)
	var/list/row = R["judgments"][id]
	if (!islist(row) || worth <= 0)
		return -1
	var/paid = min(worth, row[5])
	row[5] = round(row[5] - paid, 0.1)
	R["held"][row[3]] = (isnum(R["held"][row[3]]) ? R["held"][row[3]] : 0) + paid
	if (row[5] <= 0)
		R["judgments"] -= id
		justice_log(court, "[row[2]]'s judgment to [row[4]] is paid.")
		return 0
	return row[5]

/// Returns the silver still owed on a judgment, or 0 when it is paid or gone.
/obj/map_metadata/proc/justice_judgment_owed(court, id)
	var/list/row = justice_record(court)["judgments"][id]
	return islist(row) ? row[5] : 0

// Pays toward a judgment in goods or shares the creditor already has: the debt
// falls, and the court holds no coin for it.
/// Settles worth of a judgment without holding coins for the creditor. Returns the silver credited.
/obj/map_metadata/proc/justice_judgment_settle(court, id, worth)
	var/list/row = justice_record(court)["judgments"][id]
	if (!islist(row) || worth <= 0)
		return 0
	. = min(worth, row[5])
	justice_judgment_pay(court, id, .)
	var/list/held = justice_record(court)["held"]
	held[row[3]] = round(held[row[3]] - ., 0.1)
	if (held[row[3]] <= 0)
		held -= row[3]

// Pays out what the court holds for an account. Returns the silver handed over.
/obj/map_metadata/proc/justice_collect(court, account, atom/where)
	var/list/R = justice_record(court)
	var/held = round(isnum(R["held"][account]) ? R["held"][account] : 0)
	if (held <= 0)
		return 0
	R["held"][account] -= held
	if (R["held"][account] <= 0)
		R["held"] -= account
	company_pay_coins(where, held)
	return held

/obj/map_metadata/proc/justice_keepoff(court, account, name, plot_id, days)
	var/list/R = justice_record(court)
	days = clamp(round(days), 1, JUSTICE_KEEPOFF_DAYS)
	R["keepoff"][account] = list(name, plot_id, recruitment_now() + days * 864000)
	return days

// The judgments one account may distrain for: unpaid, with distraint ordered.
/obj/map_metadata/proc/justice_distrainable(court, creditor)
	. = list()
	var/list/R = justice_record(court)
	for (var/id in R["judgments"])
		var/list/row = R["judgments"][id]
		if (row[7] && faction_house_same(row[3], creditor) && !justice_paused(court, row[1])) // appeals: faction_appeals.dm
			. += id

// --- Garnishment of company stakes -----------------------------------------------------------

// What percent of company the debtor's character holds.
/// Returns the stake debtor holds in company.
/proc/justice_stake_of(company, mob/living/human/debtor)
	. = 0
	if (!map || !istype(debtor))
		return
	for (var/list/row in map.custom_company[company])
		if (row[1] == debtor)
			. += row[2]

// Lists part of the debtor's stake for sale toward a judgment. Returns the
// percent listed, or 0.
/obj/map_metadata/proc/justice_garnish(court, judgment_id, company, percent, price, mob/living/human/debtor)
	var/list/R = justice_record(court)
	var/list/J = R["judgments"][judgment_id]
	if (!islist(J) || !istype(debtor) || price <= 0)
		return 0
	percent = min(round(percent), JUSTICE_GARNISH_PERCENT, justice_stake_of(company, debtor))
	if (percent < 1 || !company_has_stake(company, debtor, percent))
		return 0
	price = round(price)
	var/token = md5("garnish-[world.realtime]-[world.time]-[rand(1, 1000000000)]")
	// The stock market's own listing row: company, percent, price/10, seller,
	// live, currency, token, price in coppers (10 to the silver).
	map.sales_registry += list(list(company, percent, price / 10, debtor, 1, "standard", token, price * 10))
	R["garnish"] += list(list(token, company, percent, J[1], J[3], judgment_id, price, recruitment_now()))
	justice_log(court, "The court garnished [percent]% of [company] from [J[2]] for sale at [price] silver toward judgment [judgment_id].")
	return percent

// marketplace.dm, after a listing sells: a garnished listing pays the creditor.
/// Updates court garnishments when a market listing is sold by seller for price.
/proc/justice_garnish_sold(list/listing, price, currency, mob/living/human/seller)
	if (!map || !islist(listing) || listing.len < 7 || currency != "standard")
		return
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/list/order in R["garnish"])
			if (order[1] != listing[7])
				continue
			R["garnish"] -= list(order)
			// The market credited the seller; the creditor gets the price up to
			// what is still owed, and the seller keeps the rest.
			var/taken = min(price, map.justice_judgment_owed(court, order[6]))
			if (taken <= 0)
				map.justice_log(court, "A garnished stake of [order[2]] sold for [price] silver. The judgment was already paid, so the seller keeps it.")
				return
			for (var/list/row in map.custom_company[order[2]])
				if (row[1] == seller)
					row[3] = max(0, row[3] - taken)
					break
			map.justice_judgment_pay(court, order[6], taken)
			map.justice_log(court, "A garnished stake of [order[2]] sold for [price] silver, [taken] of it held for the creditor.")
			return

// Garnished stakes unsold after JUSTICE_GARNISH_DAYS pass to the creditor's
// playing character at their price. Called when someone collects.
/obj/map_metadata/proc/justice_garnish_settle(court)
	var/list/R = justice_record(court)
	var/list/G = R["garnish"]
	for (var/list/order in G.Copy())
		var/list/listing = null
		for (var/list/L in sales_registry)
			if (L.len >= 7 && L[7] == order[1])
				listing = L
				break
		if (!listing || !listing[5])
			R["garnish"] -= list(order) // withdrawn or gone
			continue
		var/worth = min(order[7], justice_judgment_owed(court, order[6]))
		if (worth <= 0) // paid some other way: the debtor keeps the stake
			sales_registry -= list(listing)
			R["garnish"] -= list(order)
			justice_log(court, "The garnished stake of [order[2]] is off the market: its judgment is paid.")
			continue
		if (order[8] > recruitment_now() - JUSTICE_GARNISH_DAYS * 864000)
			continue
		var/mob/living/human/creditor = justice_character_of(order[5])
		var/mob/living/human/debtor = listing[4]
		if (!creditor || !istype(debtor))
			continue
		sales_registry -= list(listing)
		R["garnish"] -= list(order)
		// Only as much of the stake as the debt still calls for.
		var/share = min(order[3], ceil(order[3] * worth / order[7]))
		if (company_move_stake(order[2], debtor, share, creditor))
			justice_judgment_settle(court, order[6], worth)
			justice_log(court, "An unsold garnished stake of [share]% of [order[2]] passed to [creditor.real_name].")

// --- Suits -------------------------------------------------------------------------------------

// Bring a Suit (IC): stand by a gavel block of a court and sue someone.
/// Verb to sue someone before a court beside its gavel block.
/mob/living/human/verb/bring_suit()
	set name = "Bring a Suit"
	set category = "IC"
	set desc = "Sue someone before a court, beside its gavel block."
	if (!map || stat != CONSCIOUS)
		return
	var/obj/item/weapon/gavelblock/G = justice_court_near(src)
	if (!G)
		to_chat(src, SPAN_WARNING("Suits are brought at a court's gavel block. Stand beside one."))
		return
	var/plaintiff = faction_roster_account(src)
	if (!plaintiff)
		to_chat(src, SPAN_WARNING("You need a place on a roster to bring a suit."))
		return
	var/list/courts = justice_courts_at(get_turf(G))
	if (!courts.len)
		to_chat(src, SPAN_WARNING("No court sits here."))
		return
	var/list/court_names = list()
	for (var/court in courts)
		court_names[justice_court_name(court)] = court
	var/court = courts[1]
	if (courts.len > 1)
		var/pick_court = WWinput(src, "Before which court?", "Suit", "Cancel", court_names + "Cancel")
		if (!(pick_court in court_names))
			return
		court = court_names[pick_court]
	var/list/R = map.justice_record(court)
	if (islist(R["outlaws"][plaintiff]))
		to_chat(src, SPAN_WARNING("An outlaw of [justice_court_name(court)] cannot sue before it."))
		return
	var/list/people = justice_people(7)
	for (var/key in list("warrants", "outlaws", "fines"))
		for (var/account in R[key])
			if (!(R[key][account][1] in people))
				people[R[key][account][1]] = account
	if (!people.len)
		to_chat(src, SPAN_NOTICE("Sue someone you can see, or someone already in the court's books."))
		return
	var/pick = WWinput(src, "Sue whom?", "Suit", "Cancel", people + "Cancel")
	if (!(pick in people))
		return
	var/list/law = justice_charge(court, "Under which civil law?", "civil")
	if (!law)
		return
	var/target = people[pick]
	var/defendant = ismob(target) ? faction_roster_account(target) : target
	if (!istext(defendant) || faction_house_same(defendant, plaintiff))
		return
	var/fee = map.justice_civil_fee(court)
	if (fee > 0 && WWinput(src, "The court of [justice_court_name(court)] charges [fee] silver to hear a suit, owed to its treasury. Bring the suit?", "Suit", "Cancel", list("Bring it", "Cancel")) != "Bring it")
		return
	if (QDELETED(G) || !justice_court_near(src) || stat != CONSCIOUS)
		return
	var/id = map.justice_case_open(court, "civil", defendant, pick, law, list(real_name, plaintiff), plaintiff, real_name)
	if (fee > 0)
		map.justice_fine(court, plaintiff, real_name, fee)
		map.justice_log(court, "[real_name] owes a filing fee of [fee] silver for suit [id].")
	var/notice = "[real_name] sues [pick] before the court of [justice_court_name(court)] under its law: [law["text"]] (suit [id])."
	visible_message(SPAN_NOTICE(notice))
	var/mob/living/human/D = justice_character_of(defendant)
	if (D)
		to_chat(D, SPAN_WARNING("[notice] Use Court Summons to send a written defence or name an advocate."))
	log_game("[key_name(src)] sued [pick] ([defendant]) before [court] under '[law["text"]]'.")

/obj/map_metadata/proc/justice_civil_fee(court)
	var/list/R = justice_record(court)
	return isnum(R["civil_fee"]) ? clamp(R["civil_fee"], 0, JUSTICE_FEE_MAX) : 0

/// Asks this human for the filing fee of faction's civil court and saves it.
/mob/living/human/proc/justice_set_fee(faction)
	var/fee = player_input(src, "Filing fee for a civil suit, in silver (0 to [JUSTICE_FEE_MAX]). Courts charge fees and costs only, never taxes.", "Court fees", map.justice_civil_fee(faction), "num", null, TRUE)
	if (!isnum(fee) || !justice_can_enact(faction, src, "civil"))
		return
	var/list/R = map.justice_record(faction)
	R["civil_fee"] = clamp(round(fee), 0, JUSTICE_FEE_MAX)
	map.justice_log(faction, "[real_name] set the filing fee for suits to [R["civil_fee"]] silver.")
	to_chat(src, SPAN_NOTICE("Suits before [faction] now cost [R["civil_fee"]] silver to bring."))

// Remedies open to a civil hearing.
/// Returns the civil remedies allowed by law and present.
/proc/justice_civil_remedies(list/law, present)
	. = list()
	for (var/remedy in justice_remedies("civil"))
		if (!justice_remedy_within(law, remedy))
			continue
		if (!present && remedy == "Return of goods")
			continue
		. += remedy

// Carries out a finding for the plaintiff. Returns the judgment wording.
/// Carries out a civil remedy of the given amount and items against A in case case_id of court.
/mob/living/human/proc/justice_civil_carry_out(court, case_id, list/C, remedy, amount, list/items, mob/living/human/A)
	var/creditor = C["complainant"]
	var/creditor_name = C["complainant_name"]
	switch (remedy)
		if ("Damages")
			amount = clamp(round(amount), 1, JUSTICE_DAMAGES_MAX)
			map.justice_silver_spend(court, C["account"], amount)
			map.justice_judgment_add(court, C["account"], C["name"], creditor, creditor_name, amount)
			return "to pay [creditor_name] [amount] silver in damages"
		if ("Return of goods")
			var/list/names = list()
			var/mob/living/human/P = justice_character_of(creditor)
			for (var/obj/item/I in items)
				if (QDELETED(I) || !(I in A.get_contents()))
					continue
				names += I.name
				A.drop_from_inventory(I)
				if (P && get_dist(P, src) <= 7)
					I.forceMove(get_turf(P))
				else
					var/atom/locker = justice_evidence_locker(court, src)
					I.forceMove(istype(locker, /obj/structure/closet) ? locker : get_turf(locker))
			map.justice_log(court, "[real_name] ordered [C["name"]] to return [english_list(names)] to [creditor_name].")
			return "to return [english_list(names)] to [creditor_name]"
		if ("Keep-off order")
			var/list/LS = map.land_state()
			var/list/plots = islist(LS[court]) ? LS[court] : list()
			var/list/options = list()
			for (var/id in plots)
				options["[plots[id][1]] (plot [id])"] = id
			var/pick = options.len ? WWinput(src, "Keep [C["name"]] off which plot?", "Keep-off order", options[1], options) : null
			if (!(pick in options))
				return "found liable; the court has no registered plot to name in a keep-off order"
			var/days = map.justice_keepoff(court, C["account"], C["name"], options[pick], amount)
			return "ordered to keep off [pick] for [days] days"
		if ("Distraint")
			var/count = 0
			var/list/R = map.justice_record(court)
			for (var/id in R["judgments"])
				var/list/row = R["judgments"][id]
				if (row[1] == C["account"] && faction_house_same(row[3], creditor))
					row[7] = TRUE
					count++
			if (!count)
				return "found liable, but owes [creditor_name] no unpaid judgment to distrain for"
			taboo_on_sworn_broken(justice_character_of(C["account"]), "default:[court]:[case_id]") // taboo_law.dm
			justice_garnish_menu(court, C)
			return "liable to distraint of goods held in their name toward [count] unpaid judgment\s to [creditor_name]"
	return "found liable"

// Optional garnishment of a stake when distraint is ordered.
/// Opens the menu for garnishing the debtor of case C in court.
/mob/living/human/proc/justice_garnish_menu(court, list/C)
	var/mob/living/human/debtor = justice_character_of(C["account"])
	if (!debtor)
		return
	var/list/options = list()
	for (var/company in map.custom_company)
		var/held = justice_stake_of(company, debtor)
		if (held >= 1)
			options["[company] ([held]%)"] = company
	if (!options.len)
		return
	var/pick = WWinput(src, "Garnish a company stake too? At most [JUSTICE_GARNISH_PERCENT]% per order. It is listed for sale; unsold after [JUSTICE_GARNISH_DAYS] days it passes to the creditor.", "Garnishment", "No", options + "No")
	if (!(pick in options))
		return
	var/percent = player_input(src, "Percent to garnish (1 to [JUSTICE_GARNISH_PERCENT]):", "Garnishment", 10, "num", null, TRUE)
	var/price = player_input(src, "Sale price in silver:", "Garnishment", 100, "num", null, TRUE)
	if (!isnum(percent) || !isnum(price))
		return
	var/list/R = map.justice_record(court)
	for (var/id in R["judgments"])
		var/list/row = R["judgments"][id]
		if (row[1] == C["account"] && faction_house_same(row[3], C["complainant"]) && row[7])
			var/listed = map.justice_garnish(court, id, options[pick], percent, price, debtor)
			to_chat(src, listed ? SPAN_NOTICE("[listed]% of [options[pick]] is listed for sale toward the judgment.") : SPAN_WARNING("That stake cannot be garnished."))
			return

// --- The creditor ---------------------------------------------------------------------------------

// Distraint: take goods from a container on a plot held in the debtor's name.
/// Seizes goods from a debtor to satisfy judgment id in court.
/mob/living/human/proc/justice_distrain(court, id)
	var/list/R = map.justice_record(court)
	var/list/row = R["judgments"][id]
	if (!islist(row) || !row[7])
		return
	var/obj/structure/closet/box = null
	for (var/obj/structure/closet/X in range(1, src))
		if (storey_out_of_reach(src, X))
			continue
		var/list/plot = map.land_plot_at(get_turf(X))
		if (!plot || !justice_binds_or_partner(court, get_turf(X))) // treaty partners honour judgments (faction_death.dm)
			continue
		var/list/LS = map.land_state()
		var/list/plots = LS[plot[1]]
		var/list/land = islist(plots) ? plots[plot[2]] : null
		if (islist(land) && land[10] == row[2])
			box = X
			break
	if (!box)
		to_chat(src, SPAN_WARNING("Stand beside a chest or closet on land held in [row[2]]'s name, where the court binds."))
		return
	while (row[5] > 0)
		var/list/options = list()
		for (var/obj/item/I in box)
			var/worth = justice_item_worth(I)
			if (worth > 0 && !istype(I, /obj/item/stack/money))
				options["[I.name] ([worth] silver)"] = I
		if (!options.len)
			break
		var/pick = WWinput(src, "Take what toward the [row[5]] silver still owed?", "Distraint", "Done", options + "Done")
		if (!(pick in options) || !within_reach(src, box))
			break
		var/obj/item/I = options[pick]
		if (!islist(R["judgments"][id])) // paid while they chose
			break
		if (QDELETED(I) || I.loc != box)
			continue
		var/worth = min(justice_item_worth(I), row[5])
		I.forceMove(get_turf(src))
		put_in_hands(I)
		map.justice_judgment_settle(court, id, worth)
		map.justice_log(court, "[real_name] distrained [I.name] ([worth] silver) from [row[2]] toward judgment [id].")
		log_game("[key_name(src)] distrained [I] from [box] for [court] judgment [id].")
		if (!islist(R["judgments"][id]))
			break

// Court Summons > judgments: the creditor's side.
/// Opens the menu where a creditor reviews and acts on their judgments.
/mob/living/human/proc/justice_creditor_menu()
	var/account = faction_roster_account(src)
	if (!account)
		return
	var/list/options = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/id in map.justice_distrainable(court, account))
			var/list/row = R["judgments"][id]
			options["Distrain from [row[2]] ([row[5]] silver, [justice_court_name(court)])"] = list(court, id)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No court has ordered distraint for you."))
		return
	var/pick = WWinput(src, "Which judgment?", "Distraint", "Cancel", options + "Cancel")
	if (pick in options)
		justice_distrain(options[pick][1], options[pick][2])

// At the strongbox: what the court holds for this account.
/obj/structure/closet/crate/faction_strongbox/proc/collect_judgment(mob/living/human/user)
	var/account = faction_roster_account(user)
	if (!account || !map)
		return
	map.justice_garnish_settle(faction)
	var/paid = map.justice_collect(faction, account, get_turf(user))
	if (paid <= 0)
		to_chat(user, SPAN_NOTICE("The court of [faction] holds nothing for you."))
		return
	map.justice_log(faction, "[user.real_name] collected [paid] silver the court held for them.")
	to_chat(user, SPAN_NOTICE("You collect [paid] silver the court of [faction] held for you."))

#undef JUSTICE_FEE_MAX
#undef JUSTICE_DAMAGES_MAX
#undef JUSTICE_KEEPOFF_DAYS
#undef JUSTICE_GARNISH_PERCENT
#undef JUSTICE_GARNISH_DAYS
