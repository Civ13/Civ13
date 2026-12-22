// Laws, courts and warrants (docs/faction-justice.md). A faction's leader
// writes its laws in a criminal and a civil book (faction_law_books.dm). Anyone with the justice power (faction_offices.dm: the
// leader, an appointed Judge, or whoever carries the seal of such an office)
// holds trials at a gavel block, issues warrants and pardons. A trial ends in
// a written judgment: a fine (paid into the strongbox), custody (lawful
// holding counted in the prisoner's play time, faction_custody.dm), exile
// from the faction's lands, outlawry, or a warning, never heavier than the law
// charged allows. Warrants and outlaws show
// when anyone examines the person, and a warrant prints as a wanted poster.
// Players guard their own jails; the court says how long holding is lawful.
//
// State in map.faction_recruitment["justice"] (durable, renamed with the
// faction):
//   court (a faction, or "nation:<id>") ->
//              list("laws" = list(law rows, faction_law_books.dm),
//                   "allowance" = list(book = laws allowed),
//                   "proposals" = list(nation law proposals),
//                   "warrants" = list(account = list(name, charge, issued by, time)),
//                   "outlaws" = list(account = list(name, reason, time)),
//                   "fines" = list(account = list(name, silver owed)),
//                   "record" = list(text, newest last))
// Nothing sleeps except the prompts, which recheck after.

#define JUSTICE_TEXT_MAX 160
#define JUSTICE_RECORD_MAX 40
#define JUSTICE_FINE_MAX 500
#define JUSTICE_JAIL_MAX 30

// --- State -------------------------------------------------------------------

/// Returns the saved justice state, creating it when missing.
/obj/map_metadata/proc/justice_state()
	var/list/S = recruitment_state()
	if (!islist(S["justice"]))
		S["justice"] = list()
	return S["justice"]

/// Returns a faction's justice record with its laws, warrants, outlaws, fines and log, creating it when needed.
/obj/map_metadata/proc/justice_record(faction)
	var/list/S = justice_state()
	var/list/R = S[faction]
	if (!islist(R))
		R = list()
		S[faction] = R
	for (var/key in list("laws", "warrants", "outlaws", "fines", "exiles", "record", "allowance", "proposals", "cases", "heard", "charged", "judgments", "held", "keepoff", "garnish", "marks", "bounties", "fine_due", "incidents", "perjury", "signals", "death", "death_day", "ward_sentences"))
		if (!islist(R[key]))
			R[key] = list()
	return R

/// Removes malformed justice records from the saved state.
/obj/map_metadata/proc/justice_normalize()
	var/list/S = justice_state()
	for (var/faction in S.Copy())
		if (!istext(faction) || !islist(S[faction]))
			S -= faction
			continue
		var/list/R = justice_record(faction)
		justice_laws_normalize(R) // faction_law_books.dm
		justice_cases_normalize(R) // faction_court_cases.dm
		justice_civil_normalize(R) // faction_civil.dm
		justice_binding_normalize(R) // faction_binding.dm
		justice_witness_normalize(R) // faction_witness.dm
		justice_death_normalize(R) // faction_death.dm
		justice_appeals_normalize(R) // faction_appeals.dm
		justice_magic_normalize(R) // faction_magic_law.dm
		justice_offices_normalize(R) // faction_court_offices.dm
		var/list/record = R["record"]
		for (var/line in record.Copy())
			if (!istext(line))
				record -= line
		var/list/rows = list("warrants" = 4, "outlaws" = 3, "fines" = 2, "exiles" = 3)
		for (var/key in rows)
			var/list/L = R[key]
			for (var/account in L.Copy())
				var/list/row = L[account]
				if (!istext(account) || !islist(row) || row.len != rows[key] || !istext(row[1]))
					L -= account
				else if (key == "fines" && (!isnum(row[2]) || row[2] <= 0))
					L -= account
				else if (key == "exiles" && (!isnum(row[3]) || row[3] <= recruitment_now()))
					L -= account

/// Renames a faction's justice records from old_name to new_name.
/obj/map_metadata/proc/justice_rename(old_name, new_name)
	faction_rename_assoc_key(justice_state(), old_name, new_name)

/// Adds text to a faction's dated justice record, trimming the oldest lines.
/obj/map_metadata/proc/justice_log(faction, text)
	var/list/R = justice_record(faction)
	var/list/record = R["record"]
	record += "[faction_seal_date(recruitment_now())]: [text]"
	while (record.len > JUSTICE_RECORD_MAX)
		record.Cut(1, 2)

/// Returns value sanitized and trimmed to the court text limit, or an empty string.
/proc/justice_text_clean(value)
	if (!istext(value))
		return ""
	var/clean = sanitize(value, JUSTICE_TEXT_MAX + 1, FALSE)
	if (!istext(clean))
		return ""
	clean = trim(clean)
	return length(clean) <= JUSTICE_TEXT_MAX ? clean : ""

// Numbered labels are menu choices, never the law text or a reserved control.
/// Returns an assoc of numbered law labels to their indexes in laws.
/proc/justice_law_choices(list/laws)
	var/list/choices = list()
	for (var/i in 1 to laws.len)
		var/list/law = laws[i]
		choices["[i]. [islist(law) ? justice_law_label(law) : law]"] = i
	return choices

// An open prompt cannot repeal a different row after the list changes.
/// Returns the law at index when laws still matches the offered list, else null.
/proc/justice_repeal_law_at(list/laws, list/offered, index)
	if (!isnum(index) || index < 1 || index > offered.len || laws.len != offered.len)
		return null
	for (var/i in 1 to offered.len)
		if (laws[i] != offered[i])
			return null
	var/law = laws[index]
	laws.Cut(index, index + 1)
	return law

// --- Rulings -----------------------------------------------------------------------

/// Issues a warrant against the account for the charge. Returns TRUE when issued.
/obj/map_metadata/proc/justice_warrant(faction, account, name, charge, issuer)
	if (!istext(account) || !length(account))
		return FALSE
	var/list/R = justice_record(faction)
	R["warrants"][account] = list(name, charge, issuer, recruitment_now())
	justice_log(faction, "[issuer] issued a warrant for [name]: [charge].")
	return TRUE

/// Adds a fine of silver to the account's debt to the faction. Returns the amount fined.
/obj/map_metadata/proc/justice_fine(faction, account, name, silver)
	silver = clamp(round(silver), 1, JUSTICE_FINE_MAX)
	var/list/R = justice_record(faction)
	var/list/row = R["fines"][account]
	if (islist(row))
		row[2] += silver
		row[1] = name
	else
		R["fines"][account] = list(name, silver)
	return silver

/// Reduces the account's fine by worth. Returns the silver still owed, 0 when cleared, or -1 when there is no fine.
/obj/map_metadata/proc/justice_pay_fine(faction, account, worth)
	var/list/R = justice_record(faction)
	var/list/row = R["fines"][account]
	if (!islist(row) || worth <= 0)
		return -1
	row[2] = round(max(0, row[2] - worth), 0.1)
	if (row[2] <= 0)
		R["fines"] -= account
		return 0
	return row[2]

// Carries out a guilty verdict. sentence is one of the JUSTICE sentence names;
// amount is silver for a fine and minutes for jail. Returns the judgment line.
/// Applies a sentence from judge to the account, clearing its warrant and recording the outcome.
/obj/map_metadata/proc/justice_sentence(faction, account, name, charge, sentence, amount, judge)
	var/list/R = justice_record(faction)
	R["warrants"] -= account
	var/line
	switch (sentence)
		if ("Fine")
			var/silver = justice_fine(faction, account, name, amount)
			line = "fined [silver] silver, to be paid into the treasury of [faction]"
		if ("Custody", "Jail")
			line = "sentenced to [clamp(round(amount), 1, JUSTICE_JAIL_MAX)] minutes in custody"
		if ("Exile", "Banishment")
			var/days = clamp(round(amount), 1, 7)
			R["exiles"][account] = list(name, charge, recruitment_now() + days * 864000)
			line = "exiled from the lands of [justice_court_name(faction)] for [days] days"
		if ("Outlawry")
			R["outlaws"][account] = list(name, charge, recruitment_now())
			line = "declared an outlaw of [faction]"
		else
			line = "warned"
	justice_log(faction, "[judge] found [name] guilty of [charge]: [line].")
	return line

/// Pardons the account's warrants, outlawry and fines. Returns the pardoned name, or null.
/obj/map_metadata/proc/justice_pardon(faction, account, judge)
	var/list/R = justice_record(faction)
	var/name = null
	for (var/key in list("warrants", "outlaws", "fines", "exiles", "bounties", "marks", "ward_sentences"))
		var/list/row = R[key][account]
		if (islist(row))
			name = row[1]
			R[key] -= account
	if (name)
		justice_log(faction, "[judge] pardoned [name].")
	return name

// Every roster account of the person behind account: a court mark on one of
// a player's characters marks their kin too (docs/character-slots.md).
/// Returns the account and its kin accounts as a list.
/proc/justice_kin_accounts(account)
	. = list(account)
	var/person = owner_key_account(account)
	if (!person)
		return
	for (var/slot = 1 to character_slots_max)
		var/key = owner_key_for(person, slot)
		if (key)
			. |= key

// Lines for examining someone: warrants and outlawry against them, or their
// kin, anywhere.
/// Returns the examine lines about H's standing with the courts.
/proc/justice_examine_lines(mob/living/human/H)
	var/list/lines = list()
	if (!map || !istype(H))
		return lines
	var/own = faction_roster_account(H)
	if (!own)
		return lines
	var/list/S = map.justice_state()
	for (var/account in justice_kin_accounts(own))
		var/kin = account != own
		for (var/faction in S)
			var/list/R = S[faction]
			if (!islist(R))
				continue
			if (islist(R["outlaws"]) && islist(R["outlaws"][account]))
				lines += kin ? "[H.real_name] is kin to [R["outlaws"][account][1]], an outlaw of [faction]." : "[H.real_name] is an outlaw of [faction]."
			else if (islist(R["warrants"]) && islist(R["warrants"][account]))
				lines += kin ? "[faction] has a warrant out for [R["warrants"][account][1]], kin to [H.real_name]." : "[faction] has a warrant out for [H.real_name]."
	return lines

/mob/living/human/examine(mob/user)
	. = ..()
	if (user && user != src)
		for (var/line in justice_examine_lines(src))
			to_chat(user, SPAN_WARNING(line))
		var/mob/living/human/viewer = user
		if (istype(viewer))
			for (var/line in justice_mark_lines(src, viewer)) // faction_binding.dm
				to_chat(user, SPAN_WARNING(line))
		var/custody = justice_custody_examine_line(src) // faction_custody.dm
		if (custody)
			to_chat(user, SPAN_NOTICE(custody))

// --- Papers -------------------------------------------------------------------------

/// Creates a paper at where with the given title and body text, and returns it.
/proc/justice_paper(atom/where, title, body)
	var/obj/item/weapon/paper/P = new /obj/item/weapon/paper(where)
	P.name = title
	P.info = body
	P.update_icon()
	return P

/// Returns the text of a wanted notice for name, charged with charge by issuer, from faction.
/proc/justice_warrant_text(faction, name, charge, issuer)
	return "<center><b>WANTED</b><hr>by order of [html_encode(faction)]</center><br>[html_encode(name)] is to be brought before the court of [html_encode(faction)] for [html_encode(charge)].<br><br>Issued by [html_encode(issuer)], [faction_seal_date(recruitment_now())]."

/// Returns the text of a judgment for name, charged with charge, with the verdict from judge.
/proc/justice_judgment_text(faction, name, charge, verdict, judge)
	return "<center><b>JUDGMENT</b><hr>Court of [html_encode(faction)]</center><br>In the matter of [html_encode(name)], charged with [html_encode(charge)]:<br><br>[html_encode(verdict)].<br><br>Given by [html_encode(judge)], [faction_seal_date(recruitment_now())]."

// --- Faction Justice verb ------------------------------------------------------------

/// Returns a gavel block within one tile of user, or null.
/proc/justice_court_near(mob/user)
	for (var/obj/item/weapon/gavelblock/G in range(1, user))
		if (!storey_out_of_reach(user, G))
			return G
	return null

/// Returns the lines of text listing the key records of faction's court record R.
/proc/justice_list_text(faction, list/R, key)
	var/list/lines = list()
	for (var/account in R[key])
		var/list/row = R[key][account]
		switch (key)
			if ("warrants")
				lines += "Warrant: [row[1]], for [row[2]] (issued by [row[3]])."
			if ("outlaws")
				lines += "Outlaw: [row[1]], for [row[2]]."
			if ("fines")
				lines += "Fine owed: [row[1]], [row[2]] silver."
	return lines

/// Verb that opens the justice menu of the faction this human belongs to.
/mob/living/human/proc/faction_justice()
	set name = "Faction Justice"
	set category = "Faction"
	var/faction = civilization
	if (!map || !faction || faction == "none")
		to_chat(src, SPAN_NOTICE("You belong to no faction."))
		return
	var/nation = justice_nation_court_of(faction)
	var/leader = justice_can_enact(faction, src, "criminal")
	var/judge = justice_can_judge(faction, src, "criminal")
	var/nation_law = nation && (justice_can_enact(nation, src, "criminal") || justice_can_propose(nation, src))
	var/list/choices = list("Read the laws", "Read warrants, outlaws and fines", "Read the court record", "Take into custody")
	if (leader)
		choices += list("Write a law", "Repeal a law", "Ask staff for more laws", "Set court fees", "Crime signals", "Death sentences")
	if (nation_law)
		choices += "Nation laws"
	if (judge)
		choices += list("Open a case", "Enter on a case", "Read a case", "Sign a warrant", "Hear a case", "Pardon", "Post a bounty", "Find testimony false")
	if (nation && justice_can_judge(nation, src, "criminal"))
		choices += "Hear appeals"
	if (leader && magic_allowed())
		choices += "Warded laws"
	if (nation && magic_allowed() && justice_can_enact(nation, src, "criminal"))
		choices += "Blessings and banes"
	choices += justice_office_choices(faction, judge, leader) // faction_court_offices.dm
	choices += "Cancel"
	var/choice = WWinput(src, "Justice of [faction]", "Faction justice", "Read the laws", choices)
	if (!choice || choice == "Cancel" || !(choice in choices) || civilization != faction || stat != CONSCIOUS)
		return
	if ((choice in list("Write a law", "Repeal a law", "Ask staff for more laws", "Set court fees", "Crime signals", "Death sentences")) && !justice_can_enact(faction, src, "criminal"))
		return
	if ((choice in list("Open a case", "Enter on a case", "Read a case", "Sign a warrant", "Hear a case", "Pardon", "Post a bounty", "Find testimony false")) && !justice_can_judge(faction, src, "criminal") && !justice_office_allows(faction, src, choice)) // clerks and advocates: faction_court_offices.dm
		return
	var/list/R = map.justice_record(faction)
	switch (choice)
		if ("Read the laws")
			var/list/lines = justice_law_lines(faction)
			if (nation)
				lines += justice_law_lines(nation)
			lines += map.substance_rule_lines(faction) // faction_substances.dm
			var/list/here = justice_courts_at(get_turf(src))
			var/list/names = list()
			for (var/court in here)
				names += justice_court_name(court)
			lines += names.len ? "Where you stand, the laws of [english_list(names)] bind." : "Where you stand, no court's laws bind."
			to_chat(src, SPAN_NOTICE(jointext(lines, "<br>")))
		if ("Read warrants, outlaws and fines")
			var/list/lines = list("<b>Justice of [faction]</b>") + justice_list_text(faction, R, "warrants") + justice_list_text(faction, R, "outlaws") + justice_list_text(faction, R, "fines")
			if (lines.len == 1)
				lines += "Nobody is wanted, outlawed or owes a fine."
			to_chat(src, SPAN_NOTICE(jointext(lines, "<br>")))
		if ("Read the court record")
			var/list/record = R["record"]
			to_chat(src, SPAN_NOTICE(record.len ? "<b>Court record of [faction]</b><br>[jointext(record, "<br>")]" : "The court of [faction] has no record yet."))
		if ("Take into custody")
			justice_take_into_custody(faction) // faction_custody.dm
		if ("Write a law")
			justice_write_law(faction)
		if ("Repeal a law")
			justice_repeal_law(faction)
		if ("Ask staff for more laws")
			justice_ask_allowance(faction)
		if ("Set court fees")
			justice_set_fee(faction) // faction_civil.dm
		if ("Nation laws")
			justice_nation_laws(nation)
		// faction_court_cases.dm
		if ("Open a case")
			justice_summon(faction)
		if ("Enter on a case")
			justice_enter_on_case(faction)
		if ("Read a case")
			justice_read_case(faction)
		if ("Sign a warrant")
			justice_sign_warrant(faction)
		if ("Hear a case")
			justice_hold_hearing(faction)
		if ("Post a bounty")
			justice_post_bounty(faction) // faction_binding.dm
		if ("Find testimony false")
			justice_find_false(faction) // faction_witness.dm
		if ("Crime signals")
			justice_signal_menu(faction) // faction_witness.dm
		if ("Death sentences")
			justice_death_toggle(faction) // faction_death.dm
		if ("Hear appeals")
			justice_hear_appeals(faction) // faction_appeals.dm
		if ("Warded laws")
			justice_magic_menu(faction) // faction_magic_law.dm
		if ("Blessings and banes")
			justice_nation_effects_menu(nation) // faction_magic_law.dm
		if ("Speak for an accused", "Appoint a special master", "File a master's finding", "Call a jury", "Sit on a jury", "Jury trials")
			justice_office_choice(faction, choice) // faction_court_offices.dm
		if ("Pardon")
			var/list/options = list()
			for (var/key in list("warrants", "outlaws", "fines"))
				for (var/account in R[key])
					options[R[key][account][1]] = account
			if (!options.len)
				to_chat(src, SPAN_NOTICE("Nobody is wanted, outlawed or fined by [faction]."))
				return
			var/pick = WWinput(src, "Pardon whom? This clears their warrant, outlawry and fines.", "Pardon", "Cancel", options + "Cancel")
			if (!pick || pick == "Cancel" || !(pick in options) || !justice_can_judge(faction, src, "criminal"))
				return
			if (map.justice_pardon(faction, options[pick], real_name))
				map.office_announce(faction, "[real_name] pardons [pick].")

/// Returns the lines of text listing the laws of court.
/proc/justice_law_lines(court)
	var/list/R = map.justice_record(court)
	var/name = justice_court_name(court)
	. = list()
	for (var/book in justice_books())
		var/list/lines = list()
		var/i = 0
		for (var/list/law in R["laws"])
			if (law["book"] == book)
				lines += "[++i]. [justice_law_label(law)]"
		. += "<b>[capitalize(book)] laws of [name]</b> ([i] of [map.justice_allowance(court, book)])"
		. += i ? lines : list("None written.")
	var/list/P = R["proposals"]
	for (var/list/row in P)
		. += "Proposed: [row["kind"] == "repeal" ? "repeal " : ""][row["law"]["text"]] (agreed by [english_list(row["agreed"])])."

// A new law, its book, class and heaviest remedy. Returns a law row or null.
/// Asks this human to draft a new law for court. Returns the law, or null if cancelled.
/mob/living/human/proc/justice_draft_law(court)
	var/book = WWinput(src, "Which book is the law for? Criminal laws are brought by the court; civil laws by whoever was wronged.", "New law", "Cancel", list("criminal", "civil", "Cancel"))
	if (!(book in justice_books()))
		return null
	var/class = WWinput(src, "What kind of [book] law?", "New law", "Cancel", justice_law_classes(book) + "Cancel")
	if (!(class in justice_law_classes(book)))
		return null
	var/list/remedies = list()
	for (var/remedy in justice_remedies(book))
		if (justice_remedy_allowed(book, class, remedy))
			remedies += remedy
	var/max = WWinput(src, "The heaviest remedy a ruling under this law may give:", "New law", "Cancel", remedies + "Cancel")
	if (!(max in remedies))
		return null
	var/text = justice_text_clean(player_input(src, "Write the law, in at most [JUSTICE_TEXT_MAX] letters:", "New law", "", "text", null, TRUE))
	if (!length(text))
		return null
	return justice_law_make(text, book, class, max, real_name, recruitment_now())

/// Lets this human write a new law for court, if allowed and within the law allowance.
/mob/living/human/proc/justice_write_law(court)
	var/list/law = justice_draft_law(court)
	if (!law || !justice_can_enact(court, src, law["book"]))
		return
	if (map.justice_law_count(court, law["book"]) >= map.justice_allowance(court, law["book"]))
		to_chat(src, SPAN_WARNING("[justice_court_name(court)] already has [map.justice_allowance(court, law["book"])] [law["book"]] laws. Repeal one, or ask staff for more."))
		return
	if (!map.justice_enact(court, law))
		return
	var/announce = "A new [law["book"]] law of [justice_court_name(court)], in force in 12 hours: [law["text"]]"
	if (justice_court_nation(court))
		for (var/member in justice_nation_members_here(justice_court_nation(court)))
			map.office_announce(member, announce)
	else
		map.office_announce(court, announce)
	log_game("[key_name(src)] made a [law["book"]] law for [court]: [law["text"]]")

/// Lets this human repeal one of court's laws.
/mob/living/human/proc/justice_repeal_law(court)
	var/list/R = map.justice_record(court)
	var/list/laws = R["laws"]
	if (!laws.len)
		to_chat(src, SPAN_NOTICE("[justice_court_name(court)] has no laws to repeal."))
		return
	var/list/offered = laws.Copy()
	var/list/options = justice_law_choices(offered)
	var/pick = WWinput(src, "Repeal which law?", "Repeal", "Cancel", options + "Cancel")
	if (!pick || !(pick in options) || !justice_can_enact(court, src, "criminal"))
		return
	var/list/current = map.justice_record(court)
	var/list/law = justice_repeal_law_at(current["laws"], offered, options[pick])
	if (isnull(law))
		return
	map.justice_log(court, "[real_name] repealed a law: [law["text"]]")
	if (justice_court_nation(court))
		for (var/member in justice_nation_members_here(justice_court_nation(court)))
			map.office_announce(member, "[justice_court_name(court)] repeals a law: [law["text"]]")
	else
		map.office_announce(court, "[court] repeals a law: [law["text"]]")

/// Lets this human ask for a larger law allowance for court.
/mob/living/human/proc/justice_ask_allowance(court)
	var/book = WWinput(src, "More laws for which book?", "Ask staff", "Cancel", list("criminal", "civil", "Cancel"))
	if (!(book in justice_books()))
		return
	var/wanted = player_input(src, "How many [book] laws should [court] be allowed in all? (now [map.justice_allowance(court, book)])", "Ask staff", map.justice_allowance(court, book) + 5, "num", null, TRUE)
	if (!isnum(wanted) || !justice_can_enact(court, src, book))
		return
	wanted = clamp(round(wanted), 1, 500)
	var/list/R = map.justice_record(court)
	R["allowance_request"] = list("book" = book, "wanted" = wanted, "by" = real_name, "at" = recruitment_now())
	message_admins("[key_name_admin(src)] asks for [court] to be allowed [wanted] [book] laws (now [map.justice_allowance(court, book)]). Admin > Courts.")
	to_chat(src, SPAN_NOTICE("You ask staff to allow [court] [wanted] [book] laws."))

/// Lets this human manage the laws of the nation that court belongs to.
/mob/living/human/proc/justice_nation_laws(court)
	var/nid = justice_court_nation(court)
	if (!nid)
		return
	var/direct = justice_can_enact(court, src, "criminal")
	var/list/choices = list("Write a nation law", "Repeal a nation law")
	var/list/R = map.justice_record(court)
	map.justice_proposals_prune(court)
	if (!direct && length(R["proposals"]))
		choices += "Agree to a proposal"
	var/choice = WWinput(src, direct ? "You rule [justice_court_name(court)]: its laws are yours to write." : "Nation laws pass when leaders of more than half of its member factions here agree.", "Nation laws", "Cancel", choices + "Cancel")
	if (!(choice in choices))
		return
	switch (choice)
		if ("Write a nation law")
			if (direct)
				justice_write_law(court)
				return
			var/list/law = justice_draft_law(court)
			if (!law || !justice_can_propose(court, src))
				return
			if (map.justice_law_count(court, law["book"]) >= map.justice_allowance(court, law["book"]))
				to_chat(src, SPAN_WARNING("[justice_court_name(court)] already has its full allowance of [law["book"]] laws."))
				return
			var/passed = map.justice_propose(court, "enact", law, civilization, real_name)
			to_chat(src, SPAN_NOTICE(passed ? "The law passes and is in force in 12 hours." : "You propose the law. It passes when enough member factions agree."))
		if ("Repeal a nation law")
			if (direct)
				justice_repeal_law(court)
				return
			var/list/laws = R["laws"]
			var/list/offered = laws.Copy()
			var/list/options = justice_law_choices(offered)
			var/pick = WWinput(src, "Propose repealing which law?", "Repeal", "Cancel", options + "Cancel")
			if (!(pick in options) || !justice_can_propose(court, src))
				return
			var/passed = map.justice_propose(court, "repeal", offered[options[pick]], civilization, real_name)
			to_chat(src, SPAN_NOTICE(passed ? "The law is repealed." : "You propose the repeal. It passes when enough member factions agree."))
		if ("Agree to a proposal")
			var/list/options = list()
			var/i = 0
			for (var/list/row in R["proposals"])
				if (!(civilization in row["agreed"]))
					options["[++i]. [row["kind"] == "repeal" ? "Repeal: " : ""][row["law"]["text"]]"] = row
			if (!options.len)
				to_chat(src, SPAN_NOTICE("Your faction has agreed to every proposal already."))
				return
			var/pick = WWinput(src, "Agree to which proposal?", "Nation laws", "Cancel", options + "Cancel")
			if (!(pick in options) || !justice_can_propose(court, src))
				return
			if (map.justice_proposal_agree(court, options[pick], civilization, real_name))
				for (var/member in justice_nation_members_here(nid))
					map.office_announce(member, "[justice_court_name(court)] [options[pick]["kind"] == "repeal" ? "repeals" : "passes"] a law: [options[pick]["law"]["text"]]")

// The people nearby who can stand trial or be named in a warrant.
/// Returns an assoc of names to nearby living humans with a roster account, within range_tiles.
/mob/living/human/proc/justice_people(range_tiles)
	var/list/people = list()
	for (var/mob/living/human/M in range(range_tiles, src))
		if (M != src && M.stat != DEAD && faction_roster_account(M))
			people["[M.real_name]"] = M
	return people

// A law in force to charge someone under. Returns the law row or null.
/// Asks this human to pick a law in force for a charge. Returns it, or null.
/mob/living/human/proc/justice_charge(faction, question, book = "criminal")
	var/list/offered = map.justice_laws_in_force(faction, book)
	if (!offered.len)
		to_chat(src, SPAN_WARNING("A charge must name a [book] law in force, and [faction] has none yet."))
		return null
	var/list/options = justice_law_choices(offered)
	var/pick = WWinput(src, question, "Charge", "Cancel", options + "Cancel")
	if (!pick || !(pick in options))
		return null
	return offered[options[pick]]

// Sentences a ruling under this law may give, lightest first.
/// Returns the sentences that fit within the limits of law.
/proc/justice_sentences_for(list/law)
	. = list()
	for (var/sentence in list("Warning", "Fine", "Custody", "Exile", "Outlawry"))
		if (justice_remedy_within(law, sentence))
			. += sentence

// --- Fines at the strongbox ------------------------------------------------------------

/// Takes just enough coins from the stack M in user's hand to cover owed silver, and returns them.
/proc/justice_take_coins(obj/item/stack/money/M, owed, mob/living/human/user)
	var/count = max(1, ceil(owed / M.value - 0.001))
	if (count >= M.amount)
		user.drop_from_inventory(M)
		return M
	. = M.split(count)
	M.update_icon()

/// Drops worth silver of change at where, in whole silver and copper coins.
/proc/justice_pay_change(atom/where, worth)
	var/coppers = round(worth * 10 + 0.5)
	company_pay_coins(where, round(coppers / 10))
	if (coppers % 10)
		var/obj/item/stack/money/coppercoin/C = new(where)
		C.amount = coppers % 10
		C.update_icon()

/// Lets user pay a faction fine with the coins held in their hand.
/obj/structure/closet/crate/faction_strongbox/proc/pay_fine(mob/living/human/user)
	var/obj/item/stack/money/M = user.get_active_hand()
	if (!istype(M) || !M.is_metal_coin() || M.amount < 1)
		to_chat(user, SPAN_NOTICE("Hold the coins you want to pay in your hand."))
		return
	var/list/R = map.justice_record(faction)
	var/list/options = list()
	for (var/account in R["fines"])
		var/list/row = R["fines"][account]
		options["[row[1]] ([row[2]] silver owed)"] = account
	for (var/id in R["judgments"]) // faction_civil.dm
		var/list/row = R["judgments"][id]
		options["[row[2]] owes [row[4]] ([row[5]] silver, judgment)"] = id
	if (!options.len)
		to_chat(user, SPAN_NOTICE("Nobody owes [faction] a fine or a judgment."))
		return
	var/pick = WWinput(user, "Pay whose fine?", "Fine", "Cancel", options + "Cancel")
	if (!pick || pick == "Cancel" || !(pick in options) || user.get_active_hand() != M || !user.Adjacent(src))
		return
	if (islist(R["judgments"][options[pick]]))
		var/list/J = R["judgments"][options[pick]]
		var/obj/item/stack/money/given = justice_take_coins(M, J[5], user)
		var/jworth = round(given.amount * given.value, 0.1)
		qdel(given) // the court holds the sum for the creditor
		if (jworth > J[5])
			justice_pay_change(get_turf(user), jworth - J[5])
			jworth = J[5]
		var/jleft = map.justice_judgment_pay(faction, options[pick], jworth)
		map.justice_log(faction, "[user.real_name] paid [weighed_silver_text(jworth)] toward [J[2]]'s judgment to [J[4]].")
		to_chat(user, SPAN_NOTICE("You pay [weighed_silver_text(jworth)] toward [J[2]]'s judgment. [jleft > 0 ? "[jleft] silver is still owed." : "It is paid."]"))
		return
	var/list/row = R["fines"][options[pick]]
	if (!islist(row))
		return
	var/name = row[1]
	var/owed = row[2]
	var/obj/item/stack/money/coins = justice_take_coins(M, owed, user)
	var/worth = round(coins.amount * coins.value, 0.1)
	coins.forceMove(opened ? loc : src)
	if (worth > owed) // change comes out of the box, as far as its coins allow
		worth = round(worth - pay_out(worth - owed, user), 0.1)
	var/left = map.justice_pay_fine(faction, options[pick], worth)
	map.treasury_log(faction, "[user.real_name] paid [weighed_silver_text(worth)] toward [name]'s fine.")
	map.justice_log(faction, "[user.real_name] paid [weighed_silver_text(worth)] toward [name]'s fine.")
	to_chat(user, SPAN_NOTICE("You pay [weighed_silver_text(worth)] toward [name]'s fine. [left > 0 ? "[left] silver is still owed." : "It is paid."]"))

#undef JUSTICE_TEXT_MAX
#undef JUSTICE_RECORD_MAX
#undef JUSTICE_FINE_MAX
#undef JUSTICE_JAIL_MAX
