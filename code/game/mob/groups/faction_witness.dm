// Mechanical laws, crime signals, witness records and testimony pages
// (binding law plan PR 6; docs/faction-justice.md).
//
// - A criminal law in force can carry a crime signal: a trigger the game
//   watches for where the court binds (justice_courts_at()). The lawmaker
//   turns it on or off per law ("Crime signals"). Triggers and the law
//   classes they fit are in justice_signal_triggers().
// - When someone sets one off, everyone with a line of sight to them, and
//   they themselves, see a short notice naming the law broken. Nobody out of
//   sight is told. It is an alert, never a verdict.
// - Exempt: the court's own officers (justice_can_judge) and, for goods,
//   members and goods licence holders (as regulated goods already are).
//   Harming the court's outlaw on its land signals nothing.
// - Each signal writes an incident to the court's record: who was seen (the
//   name the witnesses saw; the account only when the face was seen), the
//   law, place, time and the witnesses. Rate caps: one signal per offender,
//   court and trigger a minute; JUSTICE_SIGNALS_PER_MINUTE per court.
// - A witness on an incident may write one testimony page on it within
//   JUSTICE_TESTIMONY_DAYS ("Write Testimony", blank paper in hand). The game
//   fills in the facts from the incident; the witness adds only a narrative.
//   The page carries court_evidence (faction_court_cases.dm), and the court's
//   record keeps the testimony even if the page is lost.
// - A judge can find testimony false. Two findings within
//   JUSTICE_PERJURY_DAYS bar the witness from testifying to that court for
//   JUSTICE_PERJURY_DAYS; the findings stay on the record for a charge.
// - Forensic reports (forensics.dm) become court evidence too.
//
// State, in the court's record: "incidents" = list(id -> incident),
// "perjury" = list(account -> list(times)), "signals" = list(minute, count).

#define JUSTICE_SIGNAL_GAP 600 // deciseconds between signals for one offender, court and trigger
#define JUSTICE_SIGNALS_PER_MINUTE 20
#define JUSTICE_INCIDENTS_MAX 100
#define JUSTICE_INCIDENT_DAYS 7
#define JUSTICE_TESTIMONY_DAYS 3
#define JUSTICE_TESTIMONY_MAX 600
#define JUSTICE_PERJURY_DAYS 30

/mob/living/human
	var/tmp/list/justice_signal_at = null // "court|trigger" -> world.time

// trigger -> list(description, law classes it fits). A proc, not a global list.
/proc/justice_signal_triggers()
	return list(
		"harm" = list("harming a person", list("violence")),
		"lockpick" = list("picking a lock", list("theft", "trespass")),
		"contraband" = list("carrying banned or unlicensed goods", list("contraband")),
		"keepoff" = list("breaking a keep-off order", list("trespass", "public order")))

/proc/justice_signal_fits(list/law, trigger)
	var/list/T = justice_signal_triggers()
	var/list/row = T[trigger]
	return islist(law) && law["book"] == "criminal" && islist(row) && (law["class"] in row[2])

/obj/map_metadata/proc/justice_witness_normalize(list/R)
	for (var/key in list("incidents", "perjury", "signals"))
		if (!islist(R[key]))
			R[key] = list()
	for (var/list/law in R["laws"])
		if (law["trigger"] && !justice_signal_fits(law, law["trigger"]))
			law -= "trigger"
	var/list/I = R["incidents"]
	var/oldest = recruitment_now() - JUSTICE_INCIDENT_DAYS * 864000
	for (var/id in I.Copy())
		var/list/inc = I[id]
		if (!islist(inc) || !istext(inc["name"]) || !istext(inc["law"]) || !isnum(inc["at"]) || inc["at"] < oldest || !islist(inc["witnesses"]) || !islist(inc["testimony"]))
			I -= id
	while (I.len > JUSTICE_INCIDENTS_MAX)
		I.Cut(1, 2)
	var/list/P = R["perjury"]
	for (var/account in P.Copy())
		var/list/times = P[account]
		if (!islist(times))
			P -= account
			continue
		for (var/when in times.Copy())
			if (!isnum(when) || when < recruitment_now() - JUSTICE_PERJURY_DAYS * 864000)
				times -= when
		if (!times.len)
			P -= account

// --- Crime signals ------------------------------------------------------------------------------

// The laws of court in force that trigger signals, or an empty list.
/proc/justice_signal_laws(court, trigger)
	. = list()
	var/list/R = map.justice_record(court)
	for (var/list/law in R["laws"])
		if (law["trigger"] == trigger && justice_signal_fits(law, trigger) && justice_law_in_force(law))
			. += list(law)

// Called by the game where trigger happens: offender did it at their turf,
// to victim (a person, or null). Returns how many courts were signalled.
/proc/justice_crime_signal(mob/living/human/offender, trigger, atom/victim = null)
	if (!map || !istype(offender) || !offender.client || offender.stat == DEAD)
		return 0
	var/turf/T = get_turf(offender)
	if (!T)
		return 0
	. = 0
	for (var/court in justice_courts_at(T))
		var/list/laws = justice_signal_laws(court, trigger)
		if (!laws.len || map.justice_frozen(court) || justice_can_judge(court, offender, "criminal"))
			continue
		var/mob/living/human/V = victim
		if (istype(V) && justice_outlaw_at(V, get_turf(V)) == court) // faction_binding.dm
			continue
		var/key = "[court]|[trigger]"
		if (!offender.justice_signal_at)
			offender.justice_signal_at = list()
		if (isnum(offender.justice_signal_at[key]) && world.time < offender.justice_signal_at[key] + JUSTICE_SIGNAL_GAP)
			continue
		if (!map.justice_signal_room(court))
			continue
		offender.justice_signal_at[key] = world.time
		var/list/law = laws[1]
		justice_signal_show(offender, court, law)
		. += 1

/obj/map_metadata/proc/justice_signal_room(court)
	var/list/R = justice_record(court)
	var/list/S = R["signals"]
	var/minute = round(world.time / 600)
	if (S.len != 2 || S[1] != minute || !isnum(S[2]))
		R["signals"] = list(minute, 1)
		return TRUE
	if (S[2] >= JUSTICE_SIGNALS_PER_MINUTE)
		return FALSE
	S[2]++
	return TRUE

/proc/justice_signal_show(mob/living/human/offender, court, list/law)
	// Where names are learned in character the record keeps what was seen (recognition.dm).
	var/seen = names_masked() ? offender.name : offender.get_visible_name()
	var/list/witnesses = list()
	for (var/mob/living/human/W in viewers(world.view, offender))
		if (W == offender || !W.client || W.stat != CONSCIOUS)
			continue
		var/account = faction_roster_account(W)
		if (account)
			witnesses[account] = W.real_name
		to_chat(W, SPAN_DANGER("You see [W.known_name_of(offender)] break the law of [justice_court_name(court)]: [law["text"]]."))
	to_chat(offender, SPAN_DANGER("You break the law of [justice_court_name(court)]: [law["text"]]. Anyone who saw it may testify."))
	if (witnesses.len)
		var/account = (names_masked() ? !offender.face_hidden() : seen == offender.real_name) ? faction_roster_account(offender) : null
		map.justice_incident(court, account, seen, law["text"], get_turf(offender), witnesses)

/obj/map_metadata/proc/justice_incident(court, account, name, law_text, turf/T, list/witnesses)
	var/list/R = justice_record(court)
	var/list/I = R["incidents"]
	var/id = "i[round(recruitment_now())]"
	while (I[id])
		id += "+"
	var/area/A = T ? get_area(T) : null
	I[id] = list("account" = account, "name" = name, "law" = law_text, "place" = T ? "[A ? A.name : "open ground"] ([T.x], [T.y])" : "unknown", "at" = recruitment_now(), "witnesses" = witnesses, "testimony" = list())
	while (I.len > JUSTICE_INCIDENTS_MAX)
		I.Cut(1, 2)
	return id

/proc/justice_incident_facts(id, list/inc)
	var/list/witnesses = inc["witnesses"]
	return "Incident [id]: [inc["name"]] was seen breaking [inc["law"]] at [inc["place"]] on [faction_seal_date(inc["at"])]; [witnesses.len] witness[witnesses.len == 1 ? "" : "es"]."

// The once-a-minute checks for goods and keep-off orders (justice_binding_tick()).
/proc/justice_signal_tick()
	if (!map)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (!H.client || H.stat == DEAD)
			continue
		var/turf/T = get_turf(H)
		if (!T)
			continue
		var/list/courts = justice_courts_at(T)
		if (!courts.len)
			continue
		var/account = faction_roster_account(H)
		for (var/court in courts)
			var/list/R = map.justice_record(court)
			var/list/order = R["keepoff"][account]
			if (account && islist(order) && order[3] > recruitment_now() && map.land_plot_at(T) && !justice_paused(court, account))
				var/list/at = map.land_plot_at(T)
				if (at[1] == court && at[2] == order[2])
					justice_crime_signal(H, "keepoff")
			if (justice_signal_laws(court, "contraband").len && justice_contraband_on(H, court, T))
				justice_crime_signal(H, "contraband")

// The banned or unlicensed goods H carries on court's land, or null.
/proc/justice_contraband_on(mob/living/human/H, court, turf/T)
	if (H.civilization == court)
		return null
	for (var/obj/item/I in H.get_contents())
		var/list/rule = item_substance_rule(I, T)
		if (!rule || rule[1] != court)
			continue
		if (rule[2] == "banned" || !permit_held(H, court, "substance"))
			return I
	return null

// --- Testimony ---------------------------------------------------------------------------------

/obj/map_metadata/proc/justice_perjury_barred(court, account)
	var/list/R = justice_record(court)
	var/list/times = R["perjury"][account]
	return islist(times) && times.len >= 2

/obj/map_metadata/proc/justice_testify(court, id, account, name, narrative)
	var/list/R = justice_record(court)
	var/list/inc = R["incidents"][id]
	if (!islist(inc) || !inc["witnesses"][account] || islist(inc["testimony"][account]))
		return FALSE
	if (inc["at"] < recruitment_now() - JUSTICE_TESTIMONY_DAYS * 864000 || justice_perjury_barred(court, account))
		return FALSE
	inc["testimony"][account] = list(name, copytext(narrative, 1, JUSTICE_TESTIMONY_MAX + 1), recruitment_now(), null)
	return TRUE

/proc/justice_testimony_text(court, id, list/inc, name, narrative)
	return "<center><b>WITNESS TESTIMONY</b><hr>before the court of [html_encode(justice_court_name(court))]</center><br><b>Transcribed from the witness record:</b> [html_encode(justice_incident_facts(id, inc))]<br><br><b>Witness:</b> [html_encode(name)]<br><b>In the witness's words:</b> [narrative ? html_encode(narrative) : "<i>none</i>"]<br><br>[faction_seal_date(recruitment_now())]."

/mob/living/human/verb/write_testimony()
	set name = "Write Testimony"
	set category = "IC"
	set desc = "Testify about a crime you saw, on a blank page in your hand."
	if (!map || stat != CONSCIOUS)
		return
	var/account = faction_roster_account(src)
	var/obj/item/weapon/paper/P = get_active_hand()
	if (!account || !istype(P) || length(P.info) || P.court_evidence)
		to_chat(src, SPAN_NOTICE("Hold a blank page in your hand to write testimony on it."))
		return
	var/list/options = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/id in R["incidents"])
			var/list/inc = R["incidents"][id]
			if (inc["witnesses"][account] && !islist(inc["testimony"][account]) && inc["at"] >= recruitment_now() - JUSTICE_TESTIMONY_DAYS * 864000)
				options["[justice_court_name(court)]: [inc["name"]], [inc["law"]] ([faction_seal_date(inc["at"])])"] = list(court, id)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("You have seen no crime you can still testify about. Testimony is for crimes you saw yourself, within [JUSTICE_TESTIMONY_DAYS] days."))
		return
	var/pick = WWinput(src, "Testify about which crime you saw? The page records the facts as you saw them; you add your account of it.", "Testimony", "Cancel", options + "Cancel")
	if (!(pick in options))
		return
	var/list/which = options[pick]
	var/narrative = sanitize(player_input(src, "In your own words (up to [JUSTICE_TESTIMONY_MAX] characters, optional):", "Testimony", "", "message", null, TRUE), JUSTICE_TESTIMONY_MAX + 1, FALSE)
	narrative = istext(narrative) ? copytext(trim(narrative), 1, JUSTICE_TESTIMONY_MAX + 1) : ""
	if (get_active_hand() != P || length(P.info) || stat != CONSCIOUS)
		return
	var/court = which[1]
	var/id = which[2]
	if (map.justice_perjury_barred(court, account))
		to_chat(src, SPAN_WARNING("The court of [justice_court_name(court)] found your testimony false twice; it takes none from you for now."))
		return
	if (!map.justice_testify(court, id, account, real_name, narrative))
		return
	var/list/R = map.justice_record(court)
	var/list/inc = R["incidents"][id]
	P.info = justice_testimony_text(court, id, inc, real_name, narrative)
	P.name = "testimony on [inc["name"]]"
	P.court_evidence = justice_evidence_record("witness testimony", "[justice_incident_facts(id, inc)] Witness [real_name]: \"[narrative]\"")
	P.update_icon()
	to_chat(src, SPAN_NOTICE("You write your testimony. The court keeps it on record; a magistrate enters it on a case from the page or the record."))
	log_game("[key_name(src)] testified on incident [id] of [court].")

// Faction Justice > Find testimony false (judge).
/mob/living/human/proc/justice_find_false(faction)
	var/list/R = map.justice_record(faction)
	var/list/options = list()
	for (var/id in R["incidents"])
		var/list/inc = R["incidents"][id]
		for (var/account in inc["testimony"])
			var/list/row = inc["testimony"][account]
			if (!row[4])
				options["[row[1]] on [inc["name"]] ([id]): \"[copytext(row[2], 1, 60)]\""] = list(id, account)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("[faction] holds no testimony to review."))
		return
	var/pick = WWinput(src, "Find which testimony false? The finding goes on the record; two in [JUSTICE_PERJURY_DAYS] days bar the witness from testifying here. Charge them under a law if you wish.", "Testimony", "Cancel", options + "Cancel")
	if (!(pick in options) || civilization != faction || !justice_can_judge(faction, src, "criminal"))
		return
	var/list/which = options[pick]
	map.justice_find_false(faction, which[1], which[2], real_name)

/obj/map_metadata/proc/justice_find_false(court, id, account, judge)
	var/list/R = justice_record(court)
	var/list/inc = R["incidents"][id]
	if (!islist(inc) || !islist(inc["testimony"][account]))
		return FALSE
	var/list/row = inc["testimony"][account]
	if (row[4])
		return FALSE
	row[4] = judge
	if (!islist(R["perjury"][account]))
		R["perjury"][account] = list()
	R["perjury"][account] += recruitment_now()
	justice_log(court, "[judge] found the testimony of [row[1]] on incident [id] false.")
	return TRUE

// Faction Justice > Crime signals (lawmaker).
/mob/living/human/proc/justice_signal_menu(faction)
	var/list/R = map.justice_record(faction)
	var/list/offered = list()
	for (var/list/law in R["laws"])
		if (law["book"] != "criminal")
			continue
		for (var/trigger in justice_signal_triggers())
			if (justice_signal_fits(law, trigger))
				offered += list(law)
				break
	if (!offered.len)
		to_chat(src, SPAN_NOTICE("No criminal law of [faction] fits a crime signal. Signals fit violence, theft, trespass, contraband and public order laws."))
		return
	var/list/choices = list()
	for (var/i in 1 to offered.len)
		var/list/law = offered[i]
		var/list/T = justice_signal_triggers()
		choices["[i]. [law["text"]] - [law["trigger"] ? "signals [T[law["trigger"]][1]]" : "no signal"]"] = i
	var/pick = WWinput(src, "Which law? A signal alerts everyone who sees the crime, where your court binds, once the law is in force.", "Crime signals", "Cancel", choices + "Cancel")
	if (!(pick in choices))
		return
	var/list/law = offered[choices[pick]]
	var/list/kinds = list()
	var/list/T = justice_signal_triggers()
	for (var/trigger in T)
		if (justice_signal_fits(law, trigger))
			kinds[capitalize(T[trigger][1])] = trigger
	var/kind = WWinput(src, "Signal [law["text"]] on:", "Crime signals", "Cancel", kinds + list("No signal", "Cancel"))
	if (!(kind in kinds) && kind != "No signal")
		return
	if (civilization != faction || !justice_can_enact(faction, src, "criminal") || !(law in R["laws"]))
		return
	if (kind == "No signal")
		law -= "trigger"
		map.justice_log(faction, "[real_name] turned off the crime signal of [law["text"]].")
	else
		law["trigger"] = kinds[kind]
		map.justice_log(faction, "[real_name] set [law["text"]] to signal [T[kinds[kind]][1]].")

// Enter on a case: the court's witness records of the accused.
/proc/justice_incident_evidence(court, account)
	. = list()
	if (!account)
		return
	var/list/R = map.justice_record(court)
	for (var/id in R["incidents"])
		var/list/inc = R["incidents"][id]
		if (!inc["account"] || !faction_house_same(inc["account"], account))
			continue
		var/text = justice_incident_facts(id, inc)
		for (var/witness in inc["testimony"])
			var/list/row = inc["testimony"][witness]
			text += " Witness [row[1]]: \"[row[2]]\"[row[4] ? " (found false by [row[4]])" : ""]."
		. += list(justice_evidence_record("witness record", text))

// Forensic reports (forensics.dm): the report's text becomes court evidence.
/proc/justice_forensic_evidence(obj/item/weapon/paper/P, kind)
	if (istype(P) && P.info)
		P.court_evidence = justice_evidence_record(kind, strip_html_properly(replacetext(P.info, "<br>", " ")))

#undef JUSTICE_SIGNAL_GAP
#undef JUSTICE_SIGNALS_PER_MINUTE
#undef JUSTICE_INCIDENTS_MAX
#undef JUSTICE_INCIDENT_DAYS
#undef JUSTICE_TESTIMONY_DAYS
#undef JUSTICE_TESTIMONY_MAX
#undef JUSTICE_PERJURY_DAYS
