// Appeals and staff oversight (binding law plan PR 8; docs/faction-justice.md).
//
// - Either side of a guilty or liable ruling may appeal it once, within
//   JUSTICE_APPEAL_HOURS real hours, from anywhere (Court Summons > Appeal a
//   ruling). The nation's court hears it when the court's faction is in a
//   nation (Faction Justice > Hear appeals); otherwise staff do (Admin >
//   Courts). An appeal nobody decides in JUSTICE_APPEAL_DAYS stands upheld.
// - While an appeal is pending, or the court is frozen by staff, the ruling's
//   exile, outlawry and bounty, court mark, keep-off order, distraint and
//   death warrant are paused. Fines and damages stay owed.
// - Overturning undoes what the ruling did: owed silver is struck, silver
//   already paid on a fine is held for the convict at the strongbox, the
//   exile, outlawry, mark, keep-off order, judgment or death sentence ends and
//   anyone still in its custody is released. A brand stays on the body.
//   Reducing lowers a fine, damages or the days of an exile.
// - Staff (Admin > Courts) see every ruling, decide appeals, void or reduce
//   any ruling, freeze a court (no hearings, warrants or laws, and its
//   binding effects paused) and lift a judge's immunity for corruption.
// - Staff are pinged when a court rules against more than
//   JUSTICE_FOREIGN_PING accounts from outside it in a real day.
//
// State: each case gains "sentence", "amount", "costs", "judgment" and
// "appeal" = list("state", "by", "reason", "filed", "heard_by"); the court's
// record gains "frozen_until" and "foreign_day" = list(day, accounts, pinged).
// recruitment_state()["justice_corrupt"] = list(account -> list(by, reason, at)).

#define JUSTICE_APPEAL_HOURS 24
#define JUSTICE_APPEAL_DAYS 3
#define JUSTICE_FOREIGN_PING 5

// --- Pauses and freezes -----------------------------------------------------------------------

/obj/map_metadata/proc/justice_frozen(court)
	var/list/S = justice_state()
	var/list/R = S[court]
	return islist(R) && isnum(R["frozen_until"]) && R["frozen_until"] > recruitment_now()

// Whether court's binding effects on account wait: a pending appeal or a freeze.
/proc/justice_paused(court, account)
	if (!map || !istext(court))
		return FALSE
	if (map.justice_frozen(court))
		return TRUE
	if (!account)
		return FALSE
	var/list/S = map.justice_state()
	if (!islist(S[court]))
		return FALSE
	for (var/id in map.justice_cases(court))
		var/list/C = map.justice_case(court, id)
		var/list/A = C["appeal"]
		if (C["state"] == "closed" && islist(A) && A["state"] == "pending" && faction_house_same(C["account"], account))
			return TRUE
	return FALSE

// --- Who hears an appeal ------------------------------------------------------------------------

// The nation court that hears appeals from court, or null for staff.
/proc/justice_appeal_court(court)
	if (findtext(court, "nation:") == 1)
		return null
	return justice_nation_court_of(court)

/proc/justice_appealable(list/C)
	return islist(C) && C["state"] == "closed" && (C["verdict"] in list("Guilty", "Liable")) && !islist(C["appeal"]) && isnum(C["ruled"]) && C["ruled"] > recruitment_now() - JUSTICE_APPEAL_HOURS * 36000

/obj/map_metadata/proc/justice_appeal_file(court, id, filer_name, reason)
	var/list/C = justice_case(court, id)
	if (!justice_appealable(C))
		return FALSE
	var/hearer = justice_appeal_court(court)
	C["appeal"] = list("state" = "pending", "by" = filer_name, "reason" = reason, "filed" = recruitment_now(), "heard_by" = hearer || "staff")
	justice_log(court, "[filer_name] appealed the ruling on case [id] to [hearer ? justice_court_name(hearer) : "staff"].")
	message_admins("Court appeal: [html_encode(filer_name)] appealed case [id] of [html_encode(justice_court_name(court))] ([html_encode(C["ruling"])]) to [hearer ? html_encode(justice_court_name(hearer)) : "staff"]. Admin > Courts.")
	if (hearer)
		for (var/member in justice_nation_members_here(justice_court_nation(hearer)))
			office_announce(member, "An appeal from the court of [justice_court_name(court)] waits for the court of [justice_court_name(hearer)].")
	return TRUE

// Appeals nobody decided in time stand upheld (justice_normalize()).
/obj/map_metadata/proc/justice_appeals_normalize(list/R)
	if (!islist(R["cases"]))
		return
	for (var/id in R["cases"])
		var/list/C = R["cases"][id]
		var/list/A = islist(C) ? C["appeal"] : null
		if (islist(A) && A["state"] == "pending" && (!isnum(A["filed"]) || A["filed"] < recruitment_now() - JUSTICE_APPEAL_DAYS * 864000))
			A["state"] = "upheld (not heard in time)"

// decision: "Uphold", "Overturn" or "Reduce" (with amount). Returns the line, or null.
/obj/map_metadata/proc/justice_appeal_decide(court, id, decision, by, amount = null)
	var/list/C = justice_case(court, id)
	var/list/A = islist(C) ? C["appeal"] : null
	if (!islist(A) || A["state"] != "pending")
		return null
	var/line
	switch (decision)
		if ("Uphold")
			line = "upheld"
		if ("Overturn")
			line = justice_ruling_undo(court, id, by)
		if ("Reduce")
			line = justice_ruling_reduce(court, id, amount, by)
	if (!line)
		return null
	A["state"] = "[line] by [by]"
	justice_log(court, "[by] decided the appeal on case [id]: [line].")
	var/mob/living/human/H = justice_character_of(C["account"])
	if (H)
		to_chat(H, SPAN_NOTICE("Your appeal on case [id] before [justice_court_name(court)] was decided: [line]."))
	return line

// --- Undoing and reducing rulings ---------------------------------------------------------------

// Strikes up to silver of what account owes court in fines; the rest is
// what they already paid, held for them at the strongbox.
/obj/map_metadata/proc/justice_fine_strike(court, account, silver)
	var/list/R = justice_record(court)
	var/list/row = R["fines"][account]
	var/owed = islist(row) ? row[2] : 0
	var/struck = min(owed, silver)
	if (islist(row))
		row[2] = round(owed - struck, 0.1)
		if (row[2] <= 0)
			R["fines"] -= account
	var/refund = round(silver - struck, 0.1)
	if (refund > 0)
		R["held"][account] = (isnum(R["held"][account]) ? R["held"][account] : 0) + refund
	return refund

/obj/map_metadata/proc/justice_ruling_undo(court, id, by)
	var/list/C = justice_case(court, id)
	if (!islist(C) || C["state"] != "closed" || !(C["verdict"] in list("Guilty", "Liable")) || C["voided"])
		return null
	var/list/R = justice_record(court)
	var/account = C["account"]
	var/refund = 0
	switch (C["sentence"])
		if ("Fine")
			refund += justice_fine_strike(court, account, isnum(C["amount"]) ? C["amount"] : 0)
		if ("Custody", "Pillory")
			var/mob/living/human/H = justice_character_of(account)
			if (H && H.justice_custody_court == court)
				justice_custody_release(H, by)
		if ("Exile")
			R["exiles"] -= account
		if ("Outlawry")
			R["outlaws"] -= account
			R["bounties"] -= account
		if ("Brand")
			R["marks"] -= account
		if ("Death")
			R["death"] -= account
		if ("Keep-off order")
			R["keepoff"] -= account
		if ("Damages")
			if (istext(C["judgment"]))
				R["judgments"] -= C["judgment"]
	if (C["ward_days"])
		R["ward_sentences"] -= account // faction_magic_law.dm
	if (isnum(C["costs"]) && C["costs"] > 0)
		refund += justice_fine_strike(court, account, C["costs"])
	C["voided"] = by
	C["ruling"] = "[C["ruling"]] - overturned by [by]"
	var/line = "overturned"
	if (refund > 0)
		line += "; [refund] silver already paid is held for [C["name"]] at the strongbox"
	if (C["sentence"] in list("Confiscation", "Return of goods"))
		line += "; the goods wait in the evidence locker for the court to return"
	return line

/obj/map_metadata/proc/justice_ruling_reduce(court, id, amount, by)
	var/list/C = justice_case(court, id)
	if (!islist(C) || C["voided"] || !isnum(amount) || !isnum(C["amount"]))
		return null
	amount = round(amount)
	if (amount < 1 || amount >= C["amount"])
		return null
	var/list/R = justice_record(court)
	var/account = C["account"]
	switch (C["sentence"])
		if ("Fine")
			justice_fine_strike(court, account, C["amount"] - amount)
		if ("Exile")
			var/list/row = R["exiles"][account]
			if (islist(row))
				row[3] = C["ruled"] + amount * 864000
		if ("Damages")
			var/list/row = R["judgments"][C["judgment"]]
			if (!islist(row))
				return null
			row[5] = max(0, row[5] - (C["amount"] - amount))
		else
			return null
	var/line = "reduced from [C["amount"]] to [amount] by [by]"
	C["ruling"] = "[C["ruling"]] - [line]"
	C["amount"] = amount
	return line

// --- Records the hearing keeps (faction_court_cases.dm) ----------------------------------------

/obj/map_metadata/proc/justice_ruling_note(court, id, verdict, sentence, amount, costs, judgment)
	var/list/C = justice_case(court, id)
	if (!islist(C))
		return
	C["verdict"] = verdict
	C["sentence"] = sentence
	C["amount"] = isnum(amount) ? amount : 0
	C["costs"] = isnum(costs) ? costs : 0
	if (judgment)
		C["judgment"] = judgment
	if (!(verdict in list("Guilty", "Liable")) || justice_house_member(court, C["account"]))
		return
	var/list/R = justice_record(court)
	var/today = round(recruitment_now() / 864000)
	var/list/F = R["foreign_day"]
	if (!islist(F) || F.len != 3 || F[1] != today || !islist(F[2]))
		F = list(today, list(), FALSE)
		R["foreign_day"] = F
	var/list/accounts = F[2]
	accounts |= C["account"]
	if (accounts.len > JUSTICE_FOREIGN_PING && !F[3])
		F[3] = TRUE
		message_admins("Court: [html_encode(justice_court_name(court))] has ruled against [accounts.len] accounts from outside it today. Admin > Courts.")

// Whether account is on court's roster (a faction court) or a member faction's (a nation court).
/proc/justice_house_member(court, account)
	var/list/factions = justice_court_nation(court) ? justice_nation_members_here(justice_court_nation(court)) : list(court)
	for (var/faction in factions)
		var/list/roster = map.faction_roster(faction)
		if (islist(roster) && roster[account])
			return TRUE
	return FALSE

// --- Judicial immunity ----------------------------------------------------------------------------

/proc/justice_immunity_lifted(account)
	if (!map || !account)
		return null
	var/list/S = map.recruitment_state()
	var/list/corrupt = S["justice_corrupt"]
	if (!islist(corrupt))
		return null
	var/person = owner_key_account(account) || account
	return islist(corrupt[person]) ? corrupt[person] : null

/proc/justice_lift_immunity(account, by, reason)
	var/list/S = map.recruitment_state()
	if (!islist(S["justice_corrupt"]))
		S["justice_corrupt"] = list()
	S["justice_corrupt"][account] = list(by, reason, recruitment_now())

// --- Players ----------------------------------------------------------------------------------------

// Court Summons > Appeal a ruling.
/mob/living/human/proc/justice_appeal_menu()
	var/account = faction_roster_account(src)
	var/list/options = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		for (var/id in map.justice_cases(court))
			var/list/C = map.justice_case(court, id)
			if (!justice_appealable(C))
				continue
			if (faction_house_same(C["account"], account) || (C["complainant"] && faction_house_same(C["complainant"], account)))
				options["[justice_court_name(court)], case [id]: [C["ruling"]]"] = list(court, id)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No ruling of the last [JUSTICE_APPEAL_HOURS] hours on your cases can be appealed. A ruling can be appealed once."))
		return
	var/pick = WWinput(src, "Appeal which ruling? It is heard by the nation's court, or by staff. Its exile, outlawry, marks, keep-off orders, distraint and death warrant wait until then.", "Appeal", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/reason = justice_text_clean(player_input(src, "Why should it be changed? (up to 160 letters)", "Appeal", "", "text", null, TRUE))
	if (!length(reason))
		return
	var/list/which = options[pick]
	if (map.justice_appeal_file(which[1], which[2], real_name, reason))
		to_chat(src, SPAN_NOTICE("You appeal the ruling."))
		log_game("[key_name(src)] appealed case [which[2]] of [which[1]]: [reason]")

// Faction Justice > Hear appeals: a judge of the nation's court.
/mob/living/human/proc/justice_hear_appeals(faction)
	var/nation = justice_nation_court_of(faction)
	if (!nation || !justice_can_judge(nation, src, "criminal"))
		to_chat(src, SPAN_NOTICE("Appeals from member courts are heard by judges of the nation's court."))
		return
	var/list/options = list()
	for (var/member in justice_nation_members_here(justice_court_nation(nation)))
		var/list/S = map.justice_state()
		if (!islist(S[member]))
			continue
		for (var/id in map.justice_cases(member))
			var/list/C = map.justice_case(member, id)
			var/list/A = C["appeal"]
			if (islist(A) && A["state"] == "pending" && A["heard_by"] == nation)
				options["[member], case [id]: [C["name"]] - [C["ruling"]] (appeal of [A["by"]]: [A["reason"]])"] = list(member, id)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No appeal waits for [justice_court_name(nation)]."))
		return
	var/pick = WWinput(src, "Hear which appeal?", "Appeals", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/list/which = options[pick]
	var/list/C = map.justice_case(which[1], which[2])
	if (C["judge"] == real_name || faction_house_same(C["account"], justice_judge_account()))
		to_chat(src, SPAN_WARNING("You cannot hear an appeal from your own ruling or your own case."))
		return
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(which[1], which[2], C), "<br>")))
	var/decision = WWinput(src, "Your decision on the appeal?", "Appeals", "Cancel", list("Uphold", "Overturn", "Reduce", "Cancel"))
	if (!(decision in list("Uphold", "Overturn", "Reduce")))
		return
	var/amount = null
	if (decision == "Reduce")
		amount = player_input(src, "Reduce [C["sentence"]] from [C["amount"]] to:", "Appeals", 1, "num", null, TRUE)
	if (!justice_can_judge(nation, src, "criminal"))
		return
	var/line = map.justice_appeal_decide(which[1], which[2], decision, real_name, amount)
	if (!line)
		to_chat(src, SPAN_WARNING("That decision cannot be made on this ruling."))
		return
	map.justice_log(nation, "[real_name] decided the appeal on case [which[2]] of [which[1]]: [line].")
	map.office_announce(which[1], "The court of [justice_court_name(nation)] decided the appeal on case [which[2]]: [line].")

#undef JUSTICE_APPEAL_HOURS
#undef JUSTICE_APPEAL_DAYS
#undef JUSTICE_FOREIGN_PING
