// Court cases (binding law plan PR 3; docs/faction-justice.md).
//
// A case is opened with a summons naming a law in force. The court posts it
// (a written notice where the judge knows papermaking, a crier's call before
// that) and the accused is told in chat if they are playing in this land.
// Until the hearing the accused may send a written defence from anywhere and
// name an advocate (Court Summons verb), and may read every entry and piece of
// evidence on the case.
//
// Magistrates (anyone who may judge for the court) add entries to an open
// case: evidence entries attach transcribed evidence (papers whose facts the
// game wrote, such as a fingerprint register search; see court_evidence) and
// are marked "evidence presented"; plain notes are marked "no evidence
// presented". Entries are append-only. A warrant records the entries it rests
// on and is marked "issued without evidence" when none carry evidence; it is
// still valid, and the hearing judge can review it and note a finding (sound,
// insufficient, or issued without evidence), or quash it.
//
// A hearing is held at a gavel block from JUSTICE_HEARING_WAIT after the
// summons, or at once if the accused is present and agrees. The accused does
// not have to be there; rulings given in absence cannot take custody, the
// pillory or goods, which need the body. A judge who opened the case, signed
// its warrant, complained or is the accused cannot hear it. Per account and
// court: one hearing per real hour, and at most JUSTICE_DAILY_SILVER in fines
// and court costs a day.
//
// Judicial immunity: a charge against someone holding the justice power must
// be attested as not about a ruling, warrant or finding made in office, and
// the attestation is on the record. Immunity ends for acts outside the office
// and for corruption proven on appeal or by staff.
//
// State: in the court's record (faction_justice.dm), "cases" = list(id -> case),
// "next_case" = number, "heard" = list(account -> realtime of the last hearing),
// "charged" = list(account -> list(day, silver)).

#define JUSTICE_HEARING_WAIT 18000 // 30 minutes
#define JUSTICE_HEARING_GAP 36000 // one hour
#define JUSTICE_DAILY_SILVER 1000
#define JUSTICE_COSTS_MAX 50
#define JUSTICE_CLOSED_KEPT 40
#define JUSTICE_DEFENCE_MAX 600
#define JUSTICE_CONFISCATE_ITEMS 5
#define JUSTICE_CONFISCATE_SILVER 200
#define JUSTICE_CASE_FINE_MAX 500
#define JUSTICE_CASE_RANGE 5

// What the game wrote about an evidence paper, never what a player typed:
// list("kind", "facts", "at"). Set only by the mechanic that makes the paper.
/obj/item/var/list/court_evidence = null

/// Returns a new evidence record of the given kind and facts, stamped with the current time.
/proc/justice_evidence_record(kind, facts)
	return list("kind" = kind, "facts" = facts, "at" = recruitment_now())

/// Returns TRUE when E is a well formed evidence record.
/proc/justice_evidence_valid(list/E)
	return islist(E) && istext(E["kind"]) && istext(E["facts"]) && isnum(E["at"])

// --- State ------------------------------------------------------------------------------

/obj/map_metadata/proc/justice_cases(court)
	var/list/R = justice_record(court)
	if (!islist(R["cases"]))
		R["cases"] = list()
	return R["cases"]

/obj/map_metadata/proc/justice_case(court, id)
	var/list/cases = justice_cases(court)
	return cases[id]

/// Returns TRUE when C is a well formed court case record.
/proc/justice_case_valid(list/C)
	return islist(C) && (C["book"] in justice_books()) && istext(C["account"]) && istext(C["name"]) && justice_law_row_valid(C["law"]) && isnum(C["opened"]) && (C["state"] in list("open", "closed")) && islist(C["entries"])

/obj/map_metadata/proc/justice_cases_normalize(list/R)
	if (!islist(R["cases"]))
		R["cases"] = list()
	var/list/cases = R["cases"]
	for (var/id in cases.Copy())
		if (!istext(id) || !justice_case_valid(cases[id]))
			cases -= id
	for (var/key in list("heard", "charged"))
		if (!islist(R[key]))
			R[key] = list()
	if (!isnum(R["next_case"]))
		R["next_case"] = 1

/obj/map_metadata/proc/justice_case_open(court, book, account, name, list/law, list/by_row, complainant = null, complainant_name = null)
	var/list/R = justice_record(court)
	var/list/cases = justice_cases(court)
	if (!isnum(R["next_case"]))
		R["next_case"] = 1
	var/id = "[R["next_case"]]"
	R["next_case"]++
	cases[id] = list(
		"book" = book, "account" = account, "name" = name, "law" = law.Copy(),
		"by" = by_row[1], "by_account" = by_row[2], "complainant" = complainant, "complainant_name" = complainant_name,
		"opened" = recruitment_now(), "state" = "open", "defence" = null, "advocate" = null,
		"entries" = list(), "warrant" = null, "immunity" = null, "ruling" = null)
	justice_log(court, "[by_row[1]] summoned [name] under [law["text"]] (case [id]).")
	justice_cases_prune(court)
	return id

/obj/map_metadata/proc/justice_cases_prune(court)
	var/list/cases = justice_cases(court)
	var/closed = 0
	for (var/i = cases.len, i >= 1, i--)
		var/list/C = cases[cases[i]]
		if (C["state"] == "closed" && ++closed > JUSTICE_CLOSED_KEPT)
			cases.Cut(i, i + 1)

/obj/map_metadata/proc/justice_open_case_of(court, account)
	var/list/cases = justice_cases(court)
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["account"] == account && C["state"] == "open")
			return id
	return null

// --- Entries and warrants ------------------------------------------------------------------

// Adds an append-only entry. evidence is a list of evidence records (or empty).
/obj/map_metadata/proc/justice_case_enter(court, id, by, by_account, text, list/evidence)
	var/list/C = justice_case(court, id)
	if (!justice_case_valid(C) || C["state"] != "open")
		return FALSE
	var/list/kept = list()
	for (var/list/E in evidence)
		if (justice_evidence_valid(E))
			kept += list(E.Copy())
	C["entries"] += list(list("by" = by, "by_account" = by_account, "at" = recruitment_now(), "kind" = kept.len ? "evidence" : "text", "text" = text, "evidence" = kept))
	justice_log(court, "[by] entered [kept.len ? "evidence" : "a note"] on case [id] ([C["name"]]).")
	return TRUE

/// Returns the text line describing one case entry.
/proc/justice_entry_line(list/entry)
	. = "[faction_seal_date(entry["at"])], [entry["by"]]: [entry["kind"] == "evidence" ? "evidence presented" : "no evidence presented"]."
	if (istext(entry["text"]) && length(entry["text"]))
		. += " \"[entry["text"]]\""
	for (var/list/E in entry["evidence"])
		. += "<br>- [E["kind"]]: [E["facts"]]"

/// Returns TRUE when case C has an entry with evidence.
/proc/justice_case_has_evidence(list/C)
	for (var/list/entry in C["entries"])
		if (entry["kind"] == "evidence")
			return TRUE
	return FALSE

// Signs the case's warrant, resting on every entry so far.
/obj/map_metadata/proc/justice_case_warrant(court, id, by, by_account)
	var/list/C = justice_case(court, id)
	if (!justice_case_valid(C) || C["state"] != "open")
		return FALSE
	var/list/rests = list()
	for (var/i in 1 to length(C["entries"]))
		rests += i
	C["warrant"] = list("by" = by, "by_account" = by_account, "at" = recruitment_now(), "entries" = rests, "evidence" = justice_case_has_evidence(C), "finding" = null)
	justice_warrant(court, C["account"], C["name"], C["law"]["text"], by)
	if (!C["warrant"]["evidence"])
		justice_log(court, "The warrant for [C["name"]] was issued without evidence.")
	return TRUE

/// Returns the text describing warrant W, or a note that there is none.
/proc/justice_warrant_line(list/W)
	if (!islist(W))
		return "No warrant."
	. = "Warrant signed by [W["by"]] on [faction_seal_date(W["at"])], resting on [length(W["entries"])] entries: [W["evidence"] ? "evidence presented" : "issued without evidence"]."
	if (W["finding"])
		. += " Reviewed: [W["finding"]]."

// --- Recusal, immunity and limits ------------------------------------------------------------

// Why this judge may not hear the case, or null.
/// Returns the reason judge_account must step aside from case C, or null if they may sit.
/proc/justice_recusal(list/C, judge_account)
	if (!judge_account)
		return "you have no place on the roll"
	if (faction_house_same(judge_account, C["account"]))
		return "you are the accused"
	if (faction_house_same(judge_account, C["by_account"]))
		return "you opened this case"
	if (islist(C["warrant"]) && faction_house_same(judge_account, C["warrant"]["by_account"]))
		return "you signed its warrant"
	if (C["complainant"] && faction_house_same(judge_account, C["complainant"]))
		return "you brought the complaint"
	return justice_office_recusal(C, judge_account) // master and public advocate: faction_court_offices.dm

// TRUE when this character holds the justice power of any court here.
/// Returns TRUE when M holds a justice office in their civilization.
/proc/justice_holds_office(mob/living/human/M)
	if (!map || !istype(M) || !M.civilization || M.civilization == "none")
		return FALSE
	return map.faction_power(M, M.civilization, "justice") || justice_holds_court_office(M) // faction_court_offices.dm

/obj/map_metadata/proc/justice_heard_recently(court, account)
	var/list/R = justice_record(court)
	var/list/heard = R["heard"]
	return isnum(heard[account]) && heard[account] > recruitment_now() - JUSTICE_HEARING_GAP

/obj/map_metadata/proc/justice_silver_room(court, account)
	var/list/R = justice_record(court)
	var/list/charged = R["charged"]
	var/list/row = charged[account]
	var/today = round(recruitment_now() / 864000)
	if (!islist(row) || row.len != 2 || row[1] != today || !isnum(row[2]))
		return JUSTICE_DAILY_SILVER
	return max(0, JUSTICE_DAILY_SILVER - row[2])

/obj/map_metadata/proc/justice_silver_spend(court, account, silver)
	var/list/R = justice_record(court)
	var/list/charged = R["charged"]
	var/today = round(recruitment_now() / 864000)
	var/list/row = charged[account]
	if (!islist(row) || row.len != 2 || row[1] != today || !isnum(row[2]))
		row = list(today, 0)
		charged[account] = row
	row[2] += silver
	for (var/other in charged.Copy())
		var/list/old = charged[other]
		if (!islist(old) || old.len != 2 || old[1] != today)
			charged -= other

// The sentences open to this hearing: within the law, and those that need the
// body only when the accused is there.
// judge, when given, limits sentences to their era: fines need metal coinage
// (bronze working) and brands need iron smithing (faction_binding.dm).
/// Returns the sentences a judge may pass under law given present.
/proc/justice_hearing_sentences(list/law, present, mob/living/human/judge = null)
	. = list()
	for (var/sentence in list("Warning", "Fine", "Confiscation", "Custody", "Pillory", "Exile", "Outlawry", "Brand", "Death"))
		if (!justice_remedy_within(law, sentence))
			continue
		if (!present && (sentence in list("Confiscation", "Custody", "Pillory", "Brand")))
			continue
		if (judge && sentence == "Fine" && !research_node_known(judge, "bronze_working"))
			continue
		if (judge && sentence == "Brand" && !research_node_known(judge, "iron_smithing"))
			continue
		. += sentence

/obj/map_metadata/proc/justice_case_close(court, id, ruling, judge)
	var/list/C = justice_case(court, id)
	if (!justice_case_valid(C))
		return
	C["state"] = "closed"
	C["ruling"] = ruling
	C["judge"] = judge
	C["ruled"] = recruitment_now()
	var/list/R = justice_record(court)
	var/list/heard = R["heard"]
	heard[C["account"]] = recruitment_now()

// --- People ----------------------------------------------------------------------------------

// The playing character of an account in this land, or null.
/// Returns the living player human with the given roster account, or null.
/proc/justice_character_of(account)
	for (var/mob/living/human/H in human_mob_list)
		if (H.client && H.stat != DEAD && faction_roster_account(H) == account)
			return H
	return null

// --- Faction Justice: cases --------------------------------------------------------------------

/// Returns the roster account this human sits as a judge under.
/mob/living/human/proc/justice_judge_account()
	return faction_roster_account(src)

// Opens a case with a summons against someone nearby or in the court's books.
/// Lets this human summon a nearby person to court in faction under the given book.
/mob/living/human/proc/justice_summon(faction, book = "criminal")
	var/list/people = justice_people(7)
	var/list/R = map.justice_record(faction)
	for (var/key in list("warrants", "outlaws", "fines"))
		for (var/account in R[key])
			var/name = R[key][account][1]
			if (!(name in people))
				people[name] = account
	if (!people.len)
		to_chat(src, SPAN_NOTICE("Summon someone you can see, or someone already in the court's books."))
		return null
	var/pick = WWinput(src, "Summon whom?", "Summons", "Cancel", people + "Cancel")
	if (!(pick in people))
		return null
	var/list/law = justice_charge(faction, "Under which law?", book)
	if (!law || civilization != faction || !justice_can_judge(faction, src, book))
		return null
	var/target = people[pick]
	var/account = ismob(target) ? faction_roster_account(target) : target
	if (!istext(account))
		return null
	if (map.justice_open_case_of(faction, account))
		to_chat(src, SPAN_NOTICE("[pick] already has an open case before [faction]. Add to it instead."))
		return null
	var/immunity = null
	var/list/lifted = justice_immunity_lifted(account) // faction_appeals.dm
	if (lifted)
		immunity = "judicial immunity lifted by staff for corruption ([lifted[2]])"
	else if (ismob(target) && justice_holds_office(target))
		if (WWinput(src, "[pick] holds judicial office. Judges and magistrates cannot be charged for rulings, warrants or findings made in office. Is this charge about something else?", "Judicial immunity", "Cancel", list("It is about something else", "Cancel")) != "It is about something else")
			return null
		immunity = "[real_name] attested the charge is not about an act in office"
	var/id = map.justice_case_open(faction, book, account, pick, law, list(real_name, justice_judge_account()))
	var/list/C = map.justice_case(faction, id)
	C["immunity"] = immunity
	if (immunity)
		map.justice_log(faction, "Case [id]: [immunity].")
	var/notice = "[pick] is summoned before the court of [faction] under its law: [law["text"]]. The hearing may be held from [time2text(C["opened"] + JUSTICE_HEARING_WAIT, "hh:mm")]."
	if (research_node_known(src, "papermaking"))
		var/obj/item/weapon/paper/P = justice_paper(get_turf(src), "summons: [pick]", "<center><b>SUMMONS</b><hr>Court of [html_encode(faction)]</center><br>[html_encode(notice)]<br><br>A written defence may be sent to the court from anywhere until the hearing (Court Summons).<br><br>Issued by [html_encode(real_name)], [faction_seal_date(recruitment_now())].")
		put_in_hands(P)
		to_chat(src, SPAN_NOTICE("You write out the summons. Post it where people will see it."))
	else
		visible_message(SPAN_NOTICE("<b>[src] cries out:</b> [notice]"))
	var/mob/living/human/A = justice_character_of(account)
	if (A)
		to_chat(A, SPAN_WARNING("[notice] Use Court Summons to send a written defence or name an advocate."))
	map.office_announce(faction, notice)
	log_game("[key_name(src)] summoned [pick] ([account]) before [faction] under '[law["text"]]'.")
	return id

/// Asks which of faction's cases to use and returns its id, or null.
/mob/living/human/proc/justice_pick_case(faction, question, book = null)
	var/list/cases = map.justice_cases(faction)
	var/list/options = list()
	for (var/id in cases)
		var/list/C = cases[id]
		if (C["state"] == "open" && (!book || C["book"] == book))
			options["Case [id]: [C["name"]], [C["law"]["text"]]"] = id
	if (!options.len)
		to_chat(src, SPAN_NOTICE("[faction] has no open case."))
		return null
	var/pick = WWinput(src, question, "Cases", "Cancel", options + "Cancel")
	return (pick in options) ? options[pick] : null

/// Returns the lines of text describing case id in court.
/proc/justice_case_text(court, id, list/C)
	. = list("<b>Case [id] before [justice_court_name(court)]</b>: [C["name"]], under [C["law"]["text"]] ([C["law"]["book"]], up to [lowertext(C["law"]["max"])]).")
	. += "Opened by [C["by"]] on [faction_seal_date(C["opened"])][C["complainant_name"] ? ", on the complaint of [C["complainant_name"]]" : ""]."
	if (C["immunity"])
		. += "Judicial immunity: [C["immunity"]]."
	. += justice_warrant_line(C["warrant"])
	. += C["defence"] ? "Written defence: \"[C["defence"]]\"" : "No written defence."
	if (C["advocate"])
		. += "Advocate: [C["advocate"]]."
	. += justice_office_case_lines(C) // faction_court_offices.dm
	var/list/entries = C["entries"]
	if (!entries.len)
		. += "No entries."
	for (var/list/entry in entries)
		. += justice_entry_line(entry)
	if (C["state"] == "closed")
		. += "Ruling by [C["judge"]]: [C["ruling"]]"

// Evidence papers the magistrate holds.
/// Returns the evidence items held in this human's hands.
/mob/living/human/proc/justice_held_evidence()
	. = list()
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (justice_evidence_valid(I.court_evidence))
			. += I

/// Lets this human enter evidence or a plea on one of faction's cases.
/mob/living/human/proc/justice_enter_on_case(faction)
	var/id = justice_pick_case(faction, "Enter on which case?")
	if (!id)
		return
	var/list/held = justice_held_evidence()
	var/list/case_row = map.justice_case(faction, id)
	var/list/records = justice_incident_evidence(faction, case_row["account"]) // faction_witness.dm
	var/list/choices = list("A plain note (no evidence presented)")
	if (!justice_can_judge(faction, src, "criminal"))
		choices.Cut() // clerks enter evidence only: faction_court_offices.dm
	if (held.len)
		choices += "The evidence in my hands"
	if (records.len)
		choices += "The court's witness records of the accused"
	if (!choices.len)
		to_chat(src, SPAN_NOTICE("A clerk enters evidence: hold it, or wait for the court's witness records of the accused."))
		return
	var/how = WWinput(src, "What do you enter? Entries cannot be changed once filed.", "Case [id]", "Cancel", choices + "Cancel")
	if (!(how in choices))
		return
	var/text = justice_text_clean(player_input(src, how == "The evidence in my hands" ? "A note beside the evidence (optional):" : "Your note:", "Case [id]", "", "text", null, TRUE))
	if (how == "A plain note (no evidence presented)" && !length(text))
		return
	if (civilization != faction || !justice_can_record(faction, src)) // judges and clerks: faction_court_offices.dm
		return
	if (how == "A plain note (no evidence presented)" && !justice_can_judge(faction, src, "criminal"))
		return
	var/list/evidence = list()
	if (how == "The evidence in my hands")
		for (var/obj/item/I in justice_held_evidence())
			evidence += list(I.court_evidence)
		if (!evidence.len)
			return
	if (how == "The court's witness records of the accused")
		evidence = justice_incident_evidence(faction, case_row["account"])
		if (!evidence.len)
			return
	if (map.justice_case_enter(faction, id, real_name, justice_judge_account(), text, evidence))
		to_chat(src, SPAN_NOTICE("You enter [evidence.len ? "the evidence" : "your note"] on case [id]."))

/// Shows this human one of faction's cases to read.
/mob/living/human/proc/justice_read_case(faction)
	var/id = justice_pick_case(faction, "Read which case?")
	if (!id)
		return
	var/list/C = map.justice_case(faction, id)
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(faction, id, C), "<br>")))

/// Lets this human sign a warrant on one of faction's criminal cases.
/mob/living/human/proc/justice_sign_warrant(faction)
	var/id = justice_pick_case(faction, "Sign a warrant on which case?", "criminal")
	if (!id)
		return
	var/list/C = map.justice_case(faction, id)
	if (!justice_case_has_evidence(C) && WWinput(src, "No evidence has been entered on this case. A warrant without evidence is valid but marked as such, and the hearing judge may quash it. Sign anyway?", "Warrant", "Cancel", list("Sign", "Cancel")) != "Sign")
		return
	if (civilization != faction || !justice_can_judge(faction, src, "criminal") || !map.justice_case_warrant(faction, id, real_name, justice_judge_account()))
		return
	var/obj/item/weapon/paper/P = justice_paper(get_turf(src), "wanted: [C["name"]]", justice_warrant_text(faction, C["name"], C["law"]["text"], real_name) + "<br><br><i>[html_encode(justice_warrant_line(C["warrant"]))]</i>")
	put_in_hands(P)
	map.office_announce(faction, "[real_name] issues a warrant for [C["name"]]: [C["law"]["text"]].")

// --- Hearings ------------------------------------------------------------------------------------

/// Lets this human hold a hearing at a gavel block for faction.
/mob/living/human/proc/justice_hold_hearing(faction)
	var/obj/item/weapon/gavelblock/G = justice_court_near(src)
	if (!G)
		to_chat(src, SPAN_WARNING("Hearings are held at a gavel block. Stand beside one."))
		return
	var/id = justice_pick_case(faction, "Hear which case?")
	if (!id)
		return
	var/list/C = map.justice_case(faction, id)
	var/book = C["book"]
	var/civil = book == "civil"
	var/found = civil ? "Liable" : "Guilty"
	var/cleared = civil ? "Not liable" : "Not guilty"
	var/why = justice_recusal(C, justice_judge_account())
	if (why)
		to_chat(src, SPAN_WARNING("You cannot hear this case: [why]."))
		return
	if (map.justice_heard_recently(faction, C["account"]))
		to_chat(src, SPAN_WARNING("[faction] heard a case against [C["name"]] within the last hour."))
		return
	var/mob/living/human/A = null
	for (var/mob/living/human/M in range(JUSTICE_CASE_RANGE, src))
		if (M.stat != DEAD && faction_roster_account(M) == C["account"])
			A = M
			break
	if (recruitment_now() < C["opened"] + JUSTICE_HEARING_WAIT)
		if (!A || !A.client)
			to_chat(src, SPAN_WARNING("The hearing may be held from [time2text(C["opened"] + JUSTICE_HEARING_WAIT, "hh:mm")], or now if [C["name"]] is here and agrees."))
			return
		if (WWinput(A, "The court of [faction] would hear your case now rather than wait. Agree?", "Hearing", "Wait", list("Be heard now", "Wait")) != "Be heard now")
			to_chat(src, SPAN_NOTICE("[A] asks for the full wait before the hearing."))
			return
	var/plea = "no plea (absent)"
	if (A && A.client)
		plea = WWinput(A, "You stand before the court of [faction] under its law: [C["law"]["text"]]. Your plea?", "Plea", "Not guilty", list("Not guilty", "Guilty", "I stay silent"))
		plea = (plea in list("Not guilty", "Guilty", "I stay silent")) ? lowertext(plea) : "no plea"
	else if (A)
		plea = "no plea (present)"
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(faction, id, C), "<br>") + "<br>Plea: [plea]."))
	if (islist(C["warrant"]) && !C["warrant"]["finding"])
		var/finding = WWinput(src, "Review the warrant: [justice_warrant_line(C["warrant"])]", "Warrant review", "Not now", list("Sound", "Insufficient", "Issued without evidence", "Quash it", "Not now"))
		if (finding in list("Sound", "Insufficient", "Issued without evidence", "Quash it"))
			C["warrant"]["finding"] = "[lowertext(finding)], by [real_name]"
			map.justice_log(faction, "[real_name] reviewed the warrant on case [id]: [lowertext(finding)].")
			if (finding == "Quash it")
				var/list/R = map.justice_record(faction)
				R["warrants"] -= C["account"]
	var/list/verdicts = justice_office_verdicts(faction, id, C, found, cleared) // jury and special master: faction_court_offices.dm
	if (!verdicts)
		return
	var/verdict = WWinput(src, "[C["name"]], under [C["law"]["text"]][civil ? ", sued by [C["complainant_name"]]" : ""]. Your verdict?", "Hearing", "Cancel", verdicts + "Cancel")
	if (!(verdict in verdicts))
		return
	var/present = A && !QDELETED(A) && get_dist(src, A) <= JUSTICE_CASE_RANGE
	var/sentence = civil ? "Damages" : "Warning"
	var/amount = 0
	var/costs = 0
	var/list/items = null
	if (verdict == found)
		var/list/sentences = civil ? justice_civil_remedies(C["law"], present) : justice_hearing_sentences(C["law"], present, src)
		if (("Death" in sentences) && justice_death_refusal(faction, C)) // faction_death.dm
			sentences -= "Death"
		sentence = WWinput(src, "The [civil ? "remedy" : "sentence"]? This law allows up to [lowertext(C["law"]["max"])][present ? "" : "; the accused is absent"].", "Hearing", sentences[1], sentences)
		if (!(sentence in sentences))
			return
		var/room = map.justice_silver_room(faction, C["account"])
		switch (sentence)
			if ("Fine")
				amount = player_input(src, "Fine in silver (1 to [min(JUSTICE_CASE_FINE_MAX, room)]):", "Fine", 10, "num", null, TRUE)
				if (!isnum(amount))
					return
				amount = clamp(round(amount), 1, min(JUSTICE_CASE_FINE_MAX, room))
			if ("Custody", "Pillory")
				amount = player_input(src, "Minutes of their play time (1 to 30):", sentence, 5, "num", null, TRUE)
				if (!isnum(amount))
					return
			if ("Confiscation", "Return of goods")
				items = justice_pick_confiscation(A)
				if (!items)
					return
			if ("Damages")
				amount = player_input(src, "Damages in silver (1 to [min(500, room)]):", "Damages", 10, "num", null, TRUE)
				if (!isnum(amount) || room < 1)
					return
				amount = clamp(round(amount), 1, min(500, room))
			if ("Keep-off order")
				amount = player_input(src, "Days (1 to 14):", "Keep-off order", 7, "num", null, TRUE)
				if (!isnum(amount))
					return
			if ("Exile")
				amount = player_input(src, "Days of exile (1 to 7):", "Exile", 3, "num", null, TRUE)
				if (!isnum(amount))
					return
		var/left = map.justice_silver_room(faction, C["account"]) - ((sentence in list("Fine", "Damages")) ? amount : 0)
		if (left > 0)
			var/asked = player_input(src, "Court costs on the convicted, in silver (0 to [min(JUSTICE_COSTS_MAX, left)]):", "Costs", 0, "num", null, TRUE)
			costs = isnum(asked) ? clamp(round(asked), 0, min(JUSTICE_COSTS_MAX, left)) : 0
	// Everything is checked again after the prompts.
	C = map.justice_case(faction, id)
	if (!justice_case_valid(C) || C["state"] != "open" || !justice_court_near(src) || civilization != faction || !justice_can_judge(faction, src, book) || justice_recusal(C, justice_judge_account()))
		return
	present = A && !QDELETED(A) && get_dist(src, A) <= JUSTICE_CASE_RANGE && faction_roster_account(A) == C["account"]
	if (!present && (sentence in list("Confiscation", "Custody", "Pillory", "Return of goods", "Brand")))
		to_chat(src, SPAN_WARNING("[C["name"]] is no longer before the court."))
		return
	if (sentence == "Death" && justice_death_refusal(faction, C))
		to_chat(src, SPAN_WARNING("No death sentence: [justice_death_refusal(faction, C)]."))
		return
	var/obj/item/weapon/branding_iron/iron = get_active_hand()
	if (sentence == "Brand" && (!istype(iron) || !iron.is_branding_hot()))
		to_chat(src, SPAN_WARNING("Hold a hot branding iron in your hand to carry out a brand."))
		return
	var/line
	var/list/record_now = map.justice_record(faction)
	var/judgment_next = isnum(record_now["next_case"]) ? record_now["next_case"] : 1
	if (verdict == found)
		if (civil)
			line = "Liable: [C["name"]] is [justice_civil_carry_out(faction, id, C, sentence, amount, items, A)]" // faction_civil.dm
		else
			line = "Guilty: [C["name"]] is [justice_carry_out(faction, C, sentence, amount, items, A)]"
		if (costs > 0)
			map.justice_fine(faction, C["account"], C["name"], costs)
			map.justice_silver_spend(faction, C["account"], costs)
			line += ", and owes [costs] silver in court costs"
	else if (civil)
		map.justice_log(faction, "[real_name] found [C["name"]] not liable to [C["complainant_name"]] under [C["law"]["text"]].")
		line = "Not liable: the suit of [C["complainant_name"]] fails"
	else
		var/list/R = map.justice_record(faction)
		R["warrants"] -= C["account"]
		map.justice_log(faction, "[real_name] found [C["name"]] not guilty of [C["law"]["text"]].")
		line = "Not guilty: [C["name"]] goes free"
	map.justice_case_close(faction, id, "[line] (plea: [plea][present ? "" : ", heard in absence"])", real_name)
	if (verdict == found && !civil)
		var/ward_days = justice_magic_sentence_offer(faction, C) // faction_magic_law.dm
		if (ward_days)
			C["ward_days"] = ward_days
	map.justice_ruling_note(faction, id, verdict, verdict == found ? sentence : null, amount, costs, (verdict == found && sentence == "Damages") ? "j[judgment_next]" : null) // faction_appeals.dm
	playsound(get_turf(G), 'sound/effects/gavel.ogg', 90, 1)
	visible_message(SPAN_NOTICE("<b>The court of [faction] finds [C["name"]] [lowertext(verdict)] [civil ? "under" : "of"] [C["law"]["text"]].</b>"))
	var/obj/item/weapon/paper/P = justice_paper(get_turf(src), "judgment on [C["name"]]", justice_judgment_text(faction, C["name"], C["law"]["text"], line, real_name))
	put_in_hands(P)
	to_chat(src, SPAN_NOTICE("You write out the judgment. Seal it to make it official. A ruling can be appealed within a day."))
	var/mob/living/human/told = present ? A : justice_character_of(C["account"])
	if (told && told != A)
		to_chat(told, SPAN_WARNING("The court of [faction] ruled on your case in your absence: [line]."))
	log_game("[key_name(src)] heard case [id] of [faction] against [C["name"]] ([C["account"]]) on '[C["law"]["text"]]': [line].")
	if (present)
		accolade_judged(A) // accolades.dm: Magistrate

// Up to JUSTICE_CONFISCATE_ITEMS items the accused carries. Banned goods may
// be destroyed on the record; the rest go to the court's evidence locker.
/// Asks this human to choose items to confiscate from A and returns them.
/mob/living/human/proc/justice_pick_confiscation(mob/living/human/A)
	if (!istype(A))
		return null
	var/list/picked = list()
	var/worth = 0
	while (picked.len < JUSTICE_CONFISCATE_ITEMS)
		var/list/options = list()
		for (var/obj/item/I in A.get_contents())
			if (!(I in picked) && !istype(I, /obj/item/organ))
				options["[I.name] ([I])"] = I
		if (!options.len)
			break
		var/pick = WWinput(src, "Confiscate what? ([picked.len] of [JUSTICE_CONFISCATE_ITEMS] chosen, worth [worth] of [JUSTICE_CONFISCATE_SILVER] silver; banned goods do not count)", "Confiscation", "Done", options + "Done")
		if (!(pick in options))
			break
		var/obj/item/I = options[pick]
		var/value = justice_item_worth(I)
		var/banned = justice_item_banned(I, get_turf(A))
		if (!banned && worth + value > JUSTICE_CONFISCATE_SILVER)
			to_chat(src, SPAN_WARNING("That would take more than [JUSTICE_CONFISCATE_SILVER] silver of goods."))
			continue
		picked += I
		if (!banned)
			worth += value
	return picked.len ? picked : null

/// Returns the worth of item I, or 0 when it has none.
/proc/justice_item_worth(obj/item/I)
	return isnum(I.value) ? max(0, I.value) : 0

/// Returns TRUE when item I is banned at T under local substance rules.
/proc/justice_item_banned(obj/item/I, turf/T)
	var/list/rule = item_substance_rule(I, T)
	return rule && rule[2] == "banned"

// The court's evidence locker: its strongbox, or the floor by the gavel.
/// Returns the strongbox of court near the given atom, or the atom's turf when none.
/proc/justice_evidence_locker(court, atom/near)
	for (var/obj/structure/closet/crate/faction_strongbox/B in faction_strongboxes)
		if (B.faction == court && !QDELETED(B) && get_dist(B, near) <= 7)
			return B
	return get_turf(near)

// Carries out a guilty verdict on a case. Returns the judgment wording.
/// Carries out sentence of the given amount and items against A in case C of court.
/mob/living/human/proc/justice_carry_out(court, list/C, sentence, amount, list/items, mob/living/human/A)
	switch (sentence)
		if ("Fine")
			map.justice_silver_spend(court, C["account"], amount)
			return map.justice_sentence(court, C["account"], C["name"], C["law"]["text"], "Fine", amount, real_name)
		if ("Custody", "Pillory")
			var/kind = sentence == "Pillory" ? "pillory" : "custody"
			if (sentence == "Pillory" && !(locate(/obj/structure/pillory) in range(3, A)))
				to_chat(src, SPAN_WARNING("There is no pillory beside [A]: the time is served as custody."))
				kind = "custody"
			var/given = justice_custody_start(A, court, "sentence", amount, real_name)
			map.justice_log(court, "[real_name] found [C["name"]] guilty of [C["law"]["text"]]: [given] minutes of [kind].")
			var/list/R = map.justice_record(court)
			R["warrants"] -= C["account"]
			return given ? "sentenced to [given] minutes of [kind], counted in their play time" : "sentenced to [kind], but the law allows no more custody today"
		if ("Confiscation")
			var/atom/locker = justice_evidence_locker(court, src)
			var/list/names = list()
			for (var/obj/item/I in items)
				if (QDELETED(I) || !(I in A.get_contents()))
					continue
				names += I.name
				A.drop_from_inventory(I)
				if (justice_item_banned(I, get_turf(A)))
					qdel(I)
				else
					I.forceMove(istype(locker, /obj/structure/closet) ? locker : get_turf(locker))
			map.justice_log(court, "[real_name] found [C["name"]] guilty of [C["law"]["text"]] and confiscated [english_list(names)].")
			var/list/R = map.justice_record(court)
			R["warrants"] -= C["account"]
			return "to forfeit [english_list(names)]"
		if ("Exile")
			return map.justice_sentence(court, C["account"], C["name"], C["law"]["text"], "Exile", amount, real_name)
		if ("Death")
			map.justice_death_sentence(court, C["account"], C["name"], C["law"]["text"], real_name) // faction_death.dm
			put_in_hands(justice_death_warrant(get_turf(src), court, C["account"], C["name"], C["law"]["text"], real_name))
			return "sentenced to death: marked for death for [justice_death_days()] days once the death warrant is served on them in person"
		if ("Brand")
			if (!justice_apply_brand(court, A)) // faction_binding.dm
				return "sentenced to a brand, but it was not carried out"
			map.justice_mark(court, C["account"], C["name"], C["law"]["text"])
			map.justice_log(court, "[real_name] found [C["name"]] guilty of [C["law"]["text"]] and branded them.")
			var/list/R = map.justice_record(court)
			R["warrants"] -= C["account"]
			return "branded, and carries the court's mark"
	return map.justice_sentence(court, C["account"], C["name"], C["law"]["text"], sentence, amount, real_name)

// --- The accused: Court Summons -----------------------------------------------------------------

/// Verb to read cases against you, send a written defence or name an advocate.
/mob/living/human/verb/court_summons()
	set name = "Court Summons"
	set category = "IC"
	set desc = "Cases against you: read them, send a written defence or name an advocate."
	if (!map)
		return
	var/account = faction_roster_account(src)
	if (!account)
		to_chat(src, SPAN_NOTICE("No court has a case against you."))
		return
	var/side = WWinput(src, "Which matters?", "Court Summons", "Cases against me", list("Cases against me", "Judgments owed to me", "Appeal a ruling", "Claim a bounty", "Cancel"))
	if (side == "Judgments owed to me")
		justice_creditor_menu() // faction_civil.dm
		return
	if (side == "Claim a bounty")
		justice_claim_bounty() // faction_binding.dm
		return
	if (side == "Appeal a ruling")
		justice_appeal_menu() // faction_appeals.dm
		return
	if (side != "Cases against me")
		return
	var/list/options = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/cases = map.justice_cases(court)
		for (var/id in cases)
			var/list/C = cases[id]
			if (C["state"] == "open" && faction_house_same(C["account"], account))
				options["[justice_court_name(court)], case [id]: [C["law"]["text"]]"] = list(court, id)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No court has an open case against you."))
		return
	var/pick = WWinput(src, "Which case?", "Court Summons", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/court = options[pick][1]
	var/id = options[pick][2]
	var/list/C = map.justice_case(court, id)
	to_chat(src, SPAN_NOTICE(jointext(justice_case_text(court, id, C), "<br>")))
	var/what = WWinput(src, "The hearing may be held from [time2text(C["opened"] + JUSTICE_HEARING_WAIT, "hh:mm")].", "Court Summons", "Close", list("Send a written defence", "Name an advocate", "Close"))
	switch (what)
		if ("Send a written defence")
			var/text = sanitize(player_input(src, "Your defence, in at most [JUSTICE_DEFENCE_MAX] letters. It replaces any you sent before.", "Defence", C["defence"] || "", "message", null, TRUE), JUSTICE_DEFENCE_MAX + 1, FALSE)
			C = map.justice_case(court, id)
			if (!istext(text) || !length(trim(text)) || !justice_case_valid(C) || C["state"] != "open")
				return
			C["defence"] = copytext(trim(text), 1, JUSTICE_DEFENCE_MAX + 1)
			map.justice_log(court, "[C["name"]] sent a written defence on case [id].")
			to_chat(src, SPAN_NOTICE("Your defence is with the court."))
		if ("Name an advocate")
			var/name = justice_text_clean(player_input(src, "Who speaks for you?", "Advocate", "", "text", null, TRUE))
			C = map.justice_case(court, id)
			if (!length(name) || !justice_case_valid(C) || C["state"] != "open")
				return
			C["advocate"] = name
			map.justice_log(court, "[C["name"]] named [name] as advocate on case [id].")
			to_chat(src, SPAN_NOTICE("[name] is named as your advocate."))

#undef JUSTICE_HEARING_WAIT
#undef JUSTICE_HEARING_GAP
#undef JUSTICE_DAILY_SILVER
#undef JUSTICE_COSTS_MAX
#undef JUSTICE_CLOSED_KEPT
#undef JUSTICE_DEFENCE_MAX
#undef JUSTICE_CONFISCATE_ITEMS
#undef JUSTICE_CONFISCATE_SILVER
#undef JUSTICE_CASE_FINE_MAX
#undef JUSTICE_CASE_RANGE
