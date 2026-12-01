// Court offices (binding law plan PR 10; docs/faction-justice.md). Val,
// 2026-12-01: optional offices beside the judges. A court that appoints none
// keeps working through its judges alone.
//
// Office powers (given to offices in Faction Offices, faction_offices.dm):
// - "warrants", a bailiff or marshal: serves the court's death warrants and
//   takes people into custody for it. Only judges and these officers serve a
//   death warrant.
// - "records", a clerk: enters evidence and the court's witness records on a
//   case and reads cases. A clerk files no plain notes, signs no warrants and
//   hears nothing.
// - "advocacy", a public advocate: speaks for an accused who has no advocate,
//   and may send their written defence when they have sent none.
//
// Per case:
// - Special master: a judge appoints a member of the court's faction to one
//   open case, for complex or technical matters (company disputes, stock
//   garnishment, piles of forensic reports). The master files one finding: a
//   recommended verdict, reasons and the evidence in their hands. The hearing
//   judge accepts or rejects it on the record; accepted, the verdict follows it.
// - Jury: the lawmaker of a Town or City court may require juries in criminal
//   cases ("Jury trials"). A judge calls the jury on a case; for
//   JUSTICE_JURY_MINUTES real minutes the court's members who are playing may
//   sit and vote, one vote per house, never the accused, the complainant, the
//   case's opener, its master or the judge who called it. With at least
//   JUSTICE_JURY_MIN votes the majority decides the verdict and a tie acquits;
//   with fewer the judge decides alone and the record says so.
//
// Office holders and masters share judicial immunity for acts in office
// (justice_holds_office(), faction_court_cases.dm).
//
// State, on each case: "master" = list(account, name, appointed by),
// "master_finding" = list("by", "verdict", "text", "evidence", "at",
// "decision"), "advocate_account", "jury" = list("closes", "called_by",
// "votes" = list(house -> verdict)), "jury_result"; the court's record gains
// "jury_trials" (TRUE or null).

#define JUSTICE_JURY_MINUTES 10
#define JUSTICE_JURY_MIN 3
#define JUSTICE_FINDING_MAX 600

/proc/justice_office_power_labels()
	return list(
		"warrants" = "serve the court's warrants and take people into custody",
		"records" = "keep the court's records and enter evidence on cases",
		"advocacy" = "speak for the accused as public advocate")

// Whether H holds power for court (a faction court; nations have judges only).
/proc/justice_court_power(court, mob/living/human/H, power)
	if (!map || !istype(H) || H.stat != CONSCIOUS || !istext(court) || justice_court_nation(court) || H.civilization != court || map.justice_frozen(court))
		return FALSE
	return map.faction_power(H, court, power)

// Whether H may serve court's death warrant: its judges and its bailiffs.
/proc/justice_can_serve(court, mob/living/human/H)
	return justice_can_judge(court, H, "criminal") || justice_court_power(court, H, "warrants")

// Whether H may enter evidence on court's cases: its judges and its clerks.
/proc/justice_can_record(court, mob/living/human/H)
	return justice_can_judge(court, H, "criminal") || justice_court_power(court, H, "records")

// The open case of court on which H is the special master, or null.
/proc/justice_master_case(court, mob/living/human/H)
	var/account = faction_roster_account(H)
	if (!map || !account)
		return null
	var/list/cases = map.justice_cases(court)
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["state"] == "open" && islist(C["master"]) && faction_house_same(C["master"][1], account) && !C["master_finding"])
			return id
	return null

// TRUE when H is the special master of any open case.
/proc/justice_is_master(mob/living/human/H)
	if (!map || !istype(H))
		return FALSE
	var/account = faction_roster_account(H)
	if (!account)
		return FALSE
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/cases = map.justice_cases(court)
		for (var/id in cases)
			var/list/C = cases[id]
			if (C["state"] == "open" && islist(C["master"]) && faction_house_same(C["master"][1], account))
				return TRUE
	return FALSE

// TRUE when H holds any court office here, for judicial immunity.
/proc/justice_holds_court_office(mob/living/human/H)
	if (!map || !istype(H) || !H.civilization || H.civilization == "none")
		return FALSE
	for (var/power in justice_office_power_labels())
		if (map.faction_power(H, H.civilization, power))
			return TRUE
	return justice_is_master(H)

// Why judge_account may not hear the case for its offices, or null.
/proc/justice_office_recusal(list/C, judge_account)
	if (islist(C["master"]) && faction_house_same(judge_account, C["master"][1]))
		return "you are its special master"
	if (C["advocate_account"] && faction_house_same(judge_account, C["advocate_account"]))
		return "you speak for the accused"
	return null

// --- State ------------------------------------------------------------------------------------

/obj/map_metadata/proc/justice_offices_normalize(list/R)
	if (R["jury_trials"] != TRUE)
		R["jury_trials"] = null
	var/list/cases = R["cases"]
	for (var/id in cases)
		var/list/C = cases[id]
		if (!islist(C))
			continue
		var/list/M = C["master"]
		if (!isnull(M) && (!islist(M) || M.len != 3 || !istext(M[1]) || !istext(M[2])))
			C["master"] = null
		var/list/F = C["master_finding"]
		if (!isnull(F) && (!islist(F) || !istext(F["by"]) || !istext(F["verdict"]) || !islist(F["evidence"])))
			C["master_finding"] = null
		if (!isnull(C["advocate_account"]) && !istext(C["advocate_account"]))
			C["advocate_account"] = null
		var/list/J = C["jury"]
		if (!isnull(J) && (!islist(J) || !isnum(J["closes"]) || !islist(J["votes"])))
			C["jury"] = null
		if (!isnull(C["jury_result"]) && !istext(C["jury_result"]))
			C["jury_result"] = null

// Whether court tries criminal cases by jury now: turned on, and a Town or City court.
/proc/justice_jury_required(court)
	if (!map || !istext(court) || justice_court_nation(court))
		return FALSE
	var/list/R = map.justice_record(court)
	return R["jury_trials"] == TRUE && justice_court_rank(court) >= 3 // faction_death.dm

/obj/map_metadata/proc/justice_jury_call(court, id, by_account)
	var/list/C = justice_case(court, id)
	if (!justice_case_valid(C) || C["state"] != "open" || C["book"] != "criminal" || islist(C["jury"]))
		return FALSE
	C["jury"] = list("closes" = recruitment_now() + JUSTICE_JURY_MINUTES * 600, "called_by" = by_account, "votes" = list())
	return TRUE

// Who may not sit on this case's jury.
/proc/justice_jury_barred(list/C, account)
	if (!account)
		return "you have no place on the roll"
	for (var/other in list(C["account"], C["complainant"], C["by_account"], C["advocate_account"]))
		if (other && faction_house_same(account, other))
			return "you are a party to this case"
	if (islist(C["master"]) && faction_house_same(account, C["master"][1]))
		return "you are its special master"
	if (islist(C["jury"]) && faction_house_same(account, C["jury"]["called_by"]))
		return "you called this jury"
	return null

/obj/map_metadata/proc/justice_jury_vote(court, id, account, verdict)
	var/list/C = justice_case(court, id)
	if (!justice_case_valid(C) || C["state"] != "open" || !islist(C["jury"]) || recruitment_now() >= C["jury"]["closes"] || justice_jury_barred(C, account) || !(verdict in list("Guilty", "Not guilty")))
		return FALSE
	var/list/votes = C["jury"]["votes"]
	for (var/house in votes)
		if (faction_house_same(house, account))
			return FALSE
	votes[account] = verdict
	return TRUE

// The jury's verdict: "Guilty", "Not guilty", "few" (too few sat), "open" or null.
/proc/justice_jury_verdict(list/C)
	var/list/J = C["jury"]
	if (!islist(J))
		return null
	if (recruitment_now() < J["closes"])
		return "open"
	var/list/votes = J["votes"]
	if (votes.len < JUSTICE_JURY_MIN)
		return "few"
	var/guilty = 0
	for (var/house in votes)
		if (votes[house] == "Guilty")
			guilty++
	return guilty * 2 > votes.len ? "Guilty" : "Not guilty"

/proc/justice_jury_tally(list/C)
	var/list/votes = C["jury"]["votes"]
	var/guilty = 0
	for (var/house in votes)
		if (votes[house] == "Guilty")
			guilty++
	return "[guilty] guilty, [votes.len - guilty] not guilty"

// --- The hearing -------------------------------------------------------------------------------

// The verdicts open to this hearing after the jury and the special master,
// or null (and judge told why) when the hearing must wait.
/mob/living/human/proc/justice_office_verdicts(court, id, list/C, found, cleared)
	. = list(found, cleared)
	if (C["book"] == "criminal" && justice_jury_required(court))
		var/jury = justice_jury_verdict(C)
		if (!jury)
			to_chat(src, SPAN_WARNING("[court] tries criminal cases by jury. Call a jury on case [id] first (Faction Justice > Call a jury)."))
			return null
		if (jury == "open")
			to_chat(src, SPAN_WARNING("The jury on case [id] sits until [time2text(C["jury"]["closes"], "hh:mm")]."))
			return null
		if (jury == "few")
			C["jury_result"] = "too few jurors sat ([length(C["jury"]["votes"])]); the judge decided alone"
		else
			C["jury_result"] = "the jury found [lowertext(jury)] ([justice_jury_tally(C)])"
			. = list(jury)
	var/list/F = C["master_finding"]
	if (islist(F) && !F["decision"])
		to_chat(src, SPAN_NOTICE("<b>Special master [F["by"]] recommends:</b> [F["verdict"]]. [F["text"]][length(F["evidence"]) ? " ([length(F["evidence"])] pieces of evidence attached)" : ""]"))
		var/decision = WWinput(src, "Accept the special master's finding ([F["verdict"]])?", "Special master", "Reject it", list("Accept it", "Reject it"))
		C = map.justice_case(court, id)
		if (!justice_case_valid(C) || C["state"] != "open" || C["master_finding"] != F)
			return null
		F["decision"] = decision == "Accept it" ? "accepted by [real_name]" : "rejected by [real_name]"
		map.justice_log(court, "[real_name] [decision == "Accept it" ? "accepted" : "rejected"] the special master's finding on case [id].")
	if (islist(F) && findtext(F["decision"], "accepted") == 1)
		if (!(F["verdict"] in .))
			to_chat(src, SPAN_WARNING("The jury's verdict stands over the special master's finding."))
		else
			. = list(F["verdict"])

// Lines about the case's offices for its text.
/proc/justice_office_case_lines(list/C)
	. = list()
	if (islist(C["master"]))
		. += "Special master: [C["master"][2]], appointed by [C["master"][3]]."
	var/list/F = C["master_finding"]
	if (islist(F))
		. += "Master's finding ([faction_seal_date(F["at"])]): [F["verdict"]]. [F["text"]][length(F["evidence"]) ? " ([length(F["evidence"])] pieces of evidence)" : ""][F["decision"] ? " - [F["decision"]]" : ""]"
	if (islist(C["jury"]))
		. += C["jury_result"] ? "Jury: [C["jury_result"]]." : "Jury called; it sits until [time2text(C["jury"]["closes"], "hh:mm")] ([length(C["jury"]["votes"])] sat so far)."

// --- Faction Justice ---------------------------------------------------------------------------

// The court office choices H has in the Faction Justice menu.
/mob/living/human/proc/justice_office_choices(faction, judge, leader)
	. = list()
	if (!judge && (justice_court_power(faction, src, "records") || justice_court_power(faction, src, "advocacy")))
		. += list("Enter on a case", "Read a case")
	if (justice_court_power(faction, src, "advocacy"))
		. += "Speak for an accused"
	if (judge)
		. += "Appoint a special master"
		if (justice_jury_required(faction))
			. += "Call a jury"
	if (leader && justice_court_rank(faction) >= 3)
		. += "Jury trials"
	if (justice_master_case(faction, src))
		. += "File a master's finding"
	var/list/cases = map.justice_cases(faction)
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["state"] == "open" && justice_jury_verdict(C) == "open")
			. += "Sit on a jury"
			break
	if ("Enter on a case" in .)
		. -= "Read a case"
		. += "Read a case"

// Whether H may use choice without the justice power (the guard in Faction Justice).
/proc/justice_office_allows(faction, mob/living/human/H, choice)
	switch (choice)
		if ("Enter on a case")
			return justice_court_power(faction, H, "records")
		if ("Read a case")
			return justice_court_power(faction, H, "records") || justice_court_power(faction, H, "advocacy")
	return FALSE

/mob/living/human/proc/justice_office_choice(faction, choice)
	switch (choice)
		if ("Speak for an accused")
			justice_speak_for_accused(faction)
		if ("Appoint a special master")
			justice_appoint_master(faction)
		if ("File a master's finding")
			justice_file_finding(faction)
		if ("Call a jury")
			justice_call_jury(faction)
		if ("Sit on a jury")
			justice_sit_on_jury(faction)
		if ("Jury trials")
			if (!justice_can_enact(faction, src, "criminal") || justice_court_rank(faction) < 3)
				return
			var/list/R = map.justice_record(faction)
			R["jury_trials"] = R["jury_trials"] == TRUE ? null : TRUE
			map.justice_log(faction, "[real_name] [R["jury_trials"] ? "requires juries in criminal cases" : "ends jury trials"].")
			to_chat(src, SPAN_NOTICE(R["jury_trials"] ? "Criminal cases of [faction] are now tried by jury." : "[faction]'s judges now decide criminal cases alone."))

/mob/living/human/proc/justice_speak_for_accused(faction)
	var/list/cases = map.justice_cases(faction)
	var/list/options = list()
	var/account = justice_judge_account()
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["state"] == "open" && !C["advocate"] && !faction_house_same(C["account"], account))
			options["Case [id]: [C["name"]], [C["law"]["text"]]"] = id
	if (!options.len)
		to_chat(src, SPAN_NOTICE("Every accused before [faction] has an advocate, or none waits."))
		return
	var/pick = WWinput(src, "Speak for whom?", "Public advocate", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/id = options[pick]
	var/text = null
	var/list/C = map.justice_case(faction, id)
	if (!C["defence"])
		text = justice_text_clean(player_input(src, "A written defence for [C["name"]] (optional):", "Public advocate", "", "text", null, TRUE))
	C = map.justice_case(faction, id)
	if (!justice_case_valid(C) || C["state"] != "open" || C["advocate"] || !justice_court_power(faction, src, "advocacy"))
		return
	C["advocate"] = "[real_name], public advocate"
	C["advocate_account"] = account
	if (length(text) && !C["defence"])
		C["defence"] = text
	map.justice_log(faction, "[real_name] speaks for [C["name"]] on case [id] as public advocate.")
	to_chat(src, SPAN_NOTICE("You speak for [C["name"]] on case [id]."))
	var/mob/living/human/A = justice_character_of(C["account"])
	if (A)
		to_chat(A, SPAN_NOTICE("[real_name], public advocate of [faction], speaks for you on case [id]."))

/mob/living/human/proc/justice_appoint_master(faction)
	var/id = justice_pick_case(faction, "Appoint a special master on which case?")
	if (!id)
		return
	var/list/people = list()
	var/list/near = justice_people(7)
	for (var/name in near)
		var/mob/living/human/M = near[name]
		if (M.civilization == faction)
			people[name] = M
	if (!people.len)
		to_chat(src, SPAN_NOTICE("A special master must be a member of [faction] you can see."))
		return
	var/pick = WWinput(src, "Who is the special master?", "Special master", "Cancel", people + "Cancel")
	if (!(pick in people))
		return
	var/mob/living/human/M = people[pick]
	var/list/C = map.justice_case(faction, id)
	var/account = faction_roster_account(M)
	if (!justice_case_valid(C) || C["state"] != "open" || C["master_finding"] || !account || !justice_can_judge(faction, src, "criminal") || QDELETED(M) || M.civilization != faction)
		return
	if (justice_jury_barred(C, account) == "you are a party to this case")
		to_chat(src, SPAN_WARNING("[pick] is a party to this case."))
		return
	C["master"] = list(account, M.real_name, real_name)
	map.justice_log(faction, "[real_name] appointed [M.real_name] special master on case [id].")
	to_chat(M, SPAN_NOTICE("You are special master on case [id] of [faction]. File your finding with Faction Justice > File a master's finding."))
	to_chat(src, SPAN_NOTICE("[M.real_name] is special master on case [id]."))

/mob/living/human/proc/justice_file_finding(faction)
	var/id = justice_master_case(faction, src)
	if (!id)
		return
	var/list/C = map.justice_case(faction, id)
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(faction, id, C), "<br>")))
	var/civil = C["book"] == "civil"
	var/list/verdicts = civil ? list("Liable", "Not liable") : list("Guilty", "Not guilty")
	var/verdict = WWinput(src, "Your recommended verdict on case [id]? A finding cannot be changed once filed.", "Special master", "Cancel", verdicts + "Cancel")
	if (!(verdict in verdicts))
		return
	var/text = justice_text_clean(copytext(player_input(src, "Your reasons, in at most [JUSTICE_FINDING_MAX] letters:", "Special master", "", "message", null, TRUE), 1, JUSTICE_FINDING_MAX + 1))
	if (!length(text) || justice_master_case(faction, src) != id)
		return
	var/list/evidence = list()
	for (var/obj/item/I in justice_held_evidence())
		evidence += list(I.court_evidence)
	C = map.justice_case(faction, id)
	if (!justice_case_valid(C) || C["state"] != "open")
		return
	C["master_finding"] = list("by" = real_name, "verdict" = verdict, "text" = text, "evidence" = evidence, "at" = recruitment_now(), "decision" = null)
	map.justice_log(faction, "Special master [real_name] filed a finding on case [id]: [lowertext(verdict)].")
	to_chat(src, SPAN_NOTICE("Your finding is on case [id][evidence.len ? ", with the evidence in your hands" : ""]."))

/mob/living/human/proc/justice_call_jury(faction)
	var/id = justice_pick_case(faction, "Call a jury on which case?", "criminal")
	if (!id || !justice_can_judge(faction, src, "criminal") || !justice_jury_required(faction))
		return
	if (!map.justice_jury_call(faction, id, justice_judge_account()))
		to_chat(src, SPAN_NOTICE("Case [id] already has a jury."))
		return
	var/list/C = map.justice_case(faction, id)
	map.justice_log(faction, "[real_name] called a jury on case [id].")
	map.office_announce(faction, "A jury is called on case [id] ([C["name"]], [C["law"]["text"]]). Members may sit with Faction Justice > Sit on a jury until [time2text(C["jury"]["closes"], "hh:mm")].")

/mob/living/human/proc/justice_sit_on_jury(faction)
	var/list/cases = map.justice_cases(faction)
	var/list/options = list()
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["state"] == "open" && justice_jury_verdict(C) == "open")
			options["Case [id]: [C["name"]], [C["law"]["text"]]"] = id
	if (!options.len)
		return
	var/pick = WWinput(src, "Sit on which jury?", "Jury", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/id = options[pick]
	var/list/C = map.justice_case(faction, id)
	var/account = justice_judge_account()
	var/why = justice_jury_barred(C, account)
	if (why)
		to_chat(src, SPAN_WARNING("You cannot sit on this jury: [why]."))
		return
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(faction, id, C), "<br>")))
	var/verdict = WWinput(src, "Your verdict on [C["name"]]?", "Jury", "Cancel", list("Guilty", "Not guilty", "Cancel"))
	if (!(verdict in list("Guilty", "Not guilty")) || civilization != faction || !client)
		return
	if (map.justice_jury_vote(faction, id, account, verdict))
		to_chat(src, SPAN_NOTICE("Your verdict is with the court. Votes stay secret until the hearing."))
	else
		to_chat(src, SPAN_WARNING("Your vote was not taken: the jury has closed or your house has voted."))

#undef JUSTICE_JURY_MINUTES
#undef JUSTICE_JURY_MIN
#undef JUSTICE_FINDING_MAX
