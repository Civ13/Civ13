// Death sentences, what follows a player after death, the shared ledger of
// other lands and extradition (binding law plan PR 7; docs/faction-justice.md).
//
// Death sentence (Val, 2026-12-01). A court kills no one: a death sentence
// marks the character for death. It may be passed in absence, but the mark
// only starts when someone serves the death warrant on the character in
// person (attack them with it), inside the court's land. If the marked
// character dies, by any means, inside that court's land within the window,
// it is wiped: nothing it knew is kept for a next character (death_legacy.dm)
// and it cannot be revived. A death elsewhere is an ordinary death and the
// mark stands (Val, 2026-12-01: warrants are executed only in the province). Records keyed by the
// account (warrants, fines, marks, the custody cap) still follow the player,
// who carries on with a new character.
// Caps against abuse:
// - only courts whose holder holds a Town or City (province_ranks.dm), and
//   only after the lawmaker turns it on for the court ("Death sentences");
// - only under a violence law that allows it, and only on a case with
//   evidence entered;
// - one live death sentence per account in the whole land, and at most
//   JUSTICE_DEATH_PER_DAY per court a real day;
// - an unserved sentence lapses after JUSTICE_DEATH_SERVE_DAYS;
// - the window is staff-set (Admin > Courts), JUSTICE_DEATH_DAYS_DEFAULT days
//   unless changed, never above JUSTICE_DEATH_DAYS_MAX;
// - staff are told of every sentence, service and death under one.
// The mark is on the character, so it travels with them between regions
// (region_travel_condition.dm), and so does a brand.
//
// After death: when a debtor dies, distraint opens on their unpaid civil
// judgments (the estate pays first). Members and citizens of a court see on
// a new character of the account that it is known to the court.
//
// Other lands: every JUSTICE_LEDGER_MINUTES this land writes, per account,
// whether it is wanted, outlawed, exiled or owes a judgment here into the
// account's shared file (account_files.dm). Anyone holding justice power in
// another land sees it when examining that person. Nothing else crosses.
//
// Extradition: a treaty can carry an extradition clause. Its parties honour
// each other's warrants (take into custody), exiles (on their land and at
// their doors) and civil judgments (distraint on their land).
//
// State, in the court's record: "death" = list(account -> list(name, charge,
// state ("pending", "marked", "carried out"), until, judge)), "death_day" =
// list(day, count), "death_allowed" (TRUE/null).
// recruitment_state(): "justice_death_days", "justice_ledger_accounts".

#define JUSTICE_DEATH_DAYS_DEFAULT 7
#define JUSTICE_DEATH_DAYS_MAX 14
#define JUSTICE_DEATH_SERVE_DAYS 14
#define JUSTICE_DEATH_PER_DAY 2
#define JUSTICE_DEATH_RANK 3 // Town
#define JUSTICE_LEDGER_MINUTES 10
#define JUSTICE_LEDGER_BATCH 200

/mob/living/human
	var/justice_death_court = null // saved: the name of the court whose death mark this body carries
	var/justice_death_key = null // saved: that court's key in the land that marked it
	var/justice_death_until = 0 // saved: when the mark lapses (recruitment_now())
	var/justice_executed = null // saved: the court whose death mark ended this body

/obj/map_metadata
	var/tmp/list/justice_ledger_cache = null // account -> list(read at, lines)
	var/tmp/justice_ledger_minutes = 0

/proc/justice_death_days()
	var/list/S = map.recruitment_state()
	var/days = S["justice_death_days"]
	return isnum(days) ? clamp(round(days), 1, JUSTICE_DEATH_DAYS_MAX) : JUSTICE_DEATH_DAYS_DEFAULT

/proc/justice_set_death_days(days)
	var/list/S = map.recruitment_state()
	S["justice_death_days"] = clamp(round(days), 1, JUSTICE_DEATH_DAYS_MAX)
	return S["justice_death_days"]

// The best settlement rank the court's holder holds in this land.
/proc/justice_court_rank(court)
	. = 0
	if (!map || !istext(court))
		return
	var/group = findtext(court, "nation:") == 1 ? court : "faction:[court]"
	for (var/c in map.province_holders())
		if (province_holder_of(c) == group)
			. = max(., province_rank_of(c))

/obj/map_metadata/proc/justice_death_normalize(list/R)
	if (!islist(R["death"]))
		R["death"] = list()
	if (!islist(R["death_day"]))
		R["death_day"] = list()
	var/list/D = R["death"]
	for (var/account in D.Copy())
		var/list/row = D[account]
		if (!islist(row) || row.len != 5 || !istext(row[1]) || !(row[3] in list("pending", "marked", "carried out")) || !isnum(row[4]) || row[4] <= recruitment_now())
			D -= account

// A live (pending or marked) death sentence on account in any court here, or null.
/proc/justice_death_live(account)
	if (!map || !account)
		return null
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		var/list/row = R["death"][account]
		if (islist(row) && (row[3] in list("pending", "marked")) && row[4] > recruitment_now())
			return court
	return null

// Why court cannot sentence the accused of case C to death, or null.
/proc/justice_death_refusal(court, list/C)
	var/list/R = map.justice_record(court)
	if (!R["death_allowed"])
		return "[justice_court_name(court)] does not pass death sentences"
	if (justice_court_rank(court) < JUSTICE_DEATH_RANK)
		return "only the court of a Town or City may pass a death sentence"
	if (!justice_case_has_evidence(C))
		return "a death sentence needs evidence entered on the case"
	if (justice_death_live(C["account"]))
		return "[C["name"]] is already under a death sentence"
	var/list/day = R["death_day"]
	if (day.len == 2 && day[1] == round(recruitment_now() / 864000) && day[2] >= JUSTICE_DEATH_PER_DAY)
		return "the court has passed [JUSTICE_DEATH_PER_DAY] death sentences today"
	return null

/obj/map_metadata/proc/justice_death_sentence(court, account, name, charge, judge)
	var/list/R = justice_record(court)
	R["death"][account] = list(name, charge, "pending", recruitment_now() + JUSTICE_DEATH_SERVE_DAYS * 864000, judge)
	var/today = round(recruitment_now() / 864000)
	var/list/day = R["death_day"]
	if (day.len == 2 && day[1] == today)
		day[2]++
	else
		R["death_day"] = list(today, 1)
	R["warrants"] -= account
	justice_log(court, "[judge] sentenced [name] to death for [charge]. The mark starts when the warrant is served.")
	message_admins("Court: [html_encode(judge)] of [html_encode(justice_court_name(court))] sentenced [html_encode(name)] ([account]) to death for [html_encode(charge)]. Admin > Courts can void it.")
	log_game("COURT: [judge] of [court] sentenced [name] ([account]) to death for [charge].")

/obj/item/weapon/paper/death_warrant
	name = "death warrant"
	var/court = null
	var/account = null

/obj/item/weapon/paper/death_warrant/attack(mob/living/human/M, mob/living/human/user)
	if (istype(M) && istype(user) && M != user && account)
		justice_serve_death(user, M, src)
		return TRUE
	return ..()

/proc/justice_death_warrant(atom/where, court, account, name, charge, judge)
	var/obj/item/weapon/paper/death_warrant/P = new(where)
	P.court = court
	P.account = account
	P.name = "death warrant: [name]"
	P.info = "<center><b>DEATH WARRANT</b><hr>Court of [html_encode(justice_court_name(court))]</center><br>[html_encode(name)], found guilty of [html_encode(charge)], is sentenced to death.<br><br>Served on them in person, it marks them for death for [justice_death_days()] days.<br><br>Given by [html_encode(judge)], [faction_seal_date(recruitment_now())]."
	P.update_icon()
	return P

// Serving the warrant starts the mark. Returns TRUE when served.
/proc/justice_serve_death(mob/living/human/user, mob/living/human/H, obj/item/weapon/paper/death_warrant/P)
	if (!map || !istype(H) || H.stat == DEAD || !user.Adjacent(H) || user.get_active_hand() != P)
		return FALSE
	if (faction_roster_account(H) != P.account)
		to_chat(user, SPAN_WARNING("This warrant does not name [H]."))
		return FALSE
	var/list/R = map.justice_record(P.court)
	var/list/row = R["death"][P.account]
	if (!islist(row) || row[3] != "pending" || row[4] <= recruitment_now() || justice_paused(P.court, P.account))
		to_chat(user, SPAN_WARNING("This death warrant is spent, voided or waiting on an appeal."))
		return FALSE
	if (!justice_can_serve(P.court, user)) // judges and bailiffs: faction_court_offices.dm
		to_chat(user, SPAN_WARNING("Only the judges and bailiffs of [justice_court_name(P.court)] may serve its death warrant."))
		return FALSE
	if (!justice_binds(P.court, get_turf(H)))
		to_chat(user, SPAN_WARNING("A death warrant can only be served in the land of the court of [justice_court_name(P.court)]."))
		return FALSE
	var/until = recruitment_now() + justice_death_days() * 864000
	row[3] = "marked"
	row[4] = until
	H.justice_death_court = justice_court_name(P.court)
	H.justice_death_key = P.court
	H.justice_death_until = until
	user.visible_message(SPAN_DANGER("[user] serves a death warrant of [H.justice_death_court] on [H]."))
	to_chat(H, SPAN_DANGER("You are marked for death by the court of [H.justice_death_court] until [faction_seal_date(until)]. If you die before then, this character is gone for good: nothing it knew is kept and it cannot be revived."))
	map.justice_log(P.court, "[user.real_name] served the death warrant on [row[1]]: marked for death until [faction_seal_date(until)].")
	message_admins("Court: [key_name_admin(user)] served [html_encode(justice_court_name(P.court))]'s death warrant on [key_name_admin(H)]; marked for [justice_death_days()] days.")
	log_game("COURT: [key_name(user)] served [P.court]'s death warrant on [key_name(H)].")
	user.drop_from_inventory(P)
	if (!H.put_in_hands(P))
		P.forceMove(get_turf(H))
	return TRUE

// Called by death() before anything of the character is kept.
/proc/justice_on_death(mob/living/human/H)
	if (!map || !istype(H))
		return
	var/account = faction_roster_account(H)
	if (H.justice_death_until > recruitment_now() && H.justice_death_key && !justice_binds(H.justice_death_key, get_turf(H)))
		to_chat(H, SPAN_WARNING("You died outside the land of the court of [H.justice_death_court]: its death mark does not take."))
	else if (H.justice_death_until > recruitment_now() && justice_death_mark_stands(H, account))
		H.justice_executed = H.justice_death_court || "a court"
		H.justice_death_until = 0
		if (H.justice_death_key && account)
			var/list/S = map.justice_state()
			if (islist(S[H.justice_death_key]))
				var/list/R = map.justice_record(H.justice_death_key)
				var/list/row = R["death"][account]
				if (islist(row))
					row[3] = "carried out"
					row[4] = recruitment_now() + JUSTICE_DEATH_SERVE_DAYS * 864000 // kept on the record a while
				map.justice_log(H.justice_death_key, "[H.real_name] died while marked for death: the sentence is carried out.")
		to_chat(H, SPAN_DANGER("You died marked for death by the court of [H.justice_executed]. This character is gone for good."))
		message_admins("Court: [key_name_admin(H)] died while marked for death by [html_encode(H.justice_executed)]; the character is wiped.")
		log_game("COURT: [key_name(H)] died marked for death by [H.justice_executed]; character wiped.")
	if (account)
		justice_estate_opens(account, H.real_name)

// A mark from this land stands only while its court still has it marked
// (an appeal or staff may have voided it); one from another land stands.
/proc/justice_death_mark_stands(mob/living/human/H, account)
	if (!H.justice_death_key)
		return TRUE
	var/list/S = map.justice_state()
	if (!islist(S[H.justice_death_key]))
		return FALSE
	var/list/R = map.justice_record(H.justice_death_key)
	var/list/row = R["death"][account]
	return islist(row) && row[3] == "marked"

// The estate pays first: unpaid judgments against the dead open to distraint.
/proc/justice_estate_opens(account, name)
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/id in R["judgments"])
			var/list/row = R["judgments"][id]
			if (islist(row) && row[1] == account && !row[7] && row[5] > 0)
				row[7] = TRUE
				map.justice_log(court, "[name] died owing judgment [id]: distraint on their estate is open to [row[4]].")

// --- Examine: what a court's members and officers know -------------------------------------

// Lines for viewer about H beyond the brand and court mark (justice_mark_lines()).
/proc/justice_known_lines(mob/living/human/H, mob/living/human/viewer)
	. = list()
	var/account = faction_roster_account(H)
	if (H.justice_death_until > recruitment_now() && (viewer.civilization == H.justice_death_key || papers_admit(viewer, H.justice_death_key, PAPERS_ADMIT_CITIZENS)))
		. += "[H.real_name] is marked for death by the court of [H.justice_death_court] until [faction_seal_date(H.justice_death_until)]."
	if (!account)
		return
	var/list/S = map.justice_state()
	for (var/court in S)
		if (viewer.civilization != court && !papers_admit(viewer, court, PAPERS_ADMIT_CITIZENS))
			continue
		var/list/R = map.justice_record(court)
		var/list/row = R["death"][account]
		if (islist(row) && row[3] == "pending")
			. += "The court of [justice_court_name(court)] has sentenced [H.real_name] to death; the warrant is not yet served."
		else if (islist(R["fines"][account]) || justice_row_live(R["exiles"][account], 3) || justice_owes_judgment(R, account))
			. += "[H.real_name] is known to the court of [justice_court_name(court)]."
	if (justice_holds_office(viewer))
		. += justice_ledger_lines(account)

/proc/justice_owes_judgment(list/R, account)
	for (var/id in R["judgments"])
		var/list/row = R["judgments"][id]
		if (islist(row) && row[1] == account && row[5] > 0)
			return TRUE
	return FALSE

// --- The shared ledger of other lands ---------------------------------------------------------

// What this land says about account: short texts, or an empty list.
/proc/justice_ledger_entries(account)
	. = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		var/name = justice_court_name(court)
		if (islist(R["outlaws"][account]))
			. += "outlawed by [name]"
		else if (islist(R["warrants"][account]))
			. += "wanted by [name]"
		if (justice_row_live(R["exiles"][account], 3))
			. += "exiled by [name]"
		if (justice_owes_judgment(R, account))
			. += "owes a judgment of [name]"

/proc/justice_ledger_tick()
	if (!map || !account_files_shared())
		return
	if (++map.justice_ledger_minutes < JUSTICE_LEDGER_MINUTES)
		return
	map.justice_ledger_minutes = 0
	var/list/state = map.recruitment_state()
	var/list/published = state["justice_ledger_accounts"]
	if (!islist(published))
		published = list()
		state["justice_ledger_accounts"] = published
	var/list/accounts = published.Copy()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/key in list("warrants", "outlaws", "exiles"))
			for (var/account in R[key])
				accounts[account] = TRUE
		for (var/id in R["judgments"])
			var/list/row = R["judgments"][id]
			if (islist(row) && istext(row[1]))
				accounts[row[1]] = TRUE
	var/done = 0
	for (var/account in accounts)
		if (++done > JUSTICE_LEDGER_BATCH)
			break
		var/list/entries = justice_ledger_entries(account)
		justice_ledger_write(account, entries)
		if (entries.len)
			published[account] = TRUE
		else
			published -= account

/proc/justice_ledger_write(account, list/entries)
	var/path = account_shared_path("court-ledger", account, "json")
	if (!path)
		return FALSE
	var/list/ledger = fexists(path) ? json_decode(file2text(path)) : list()
	if (!islist(ledger))
		ledger = list()
	if (entries.len)
		ledger[shard_group.region] = list("land" = shard_group.name || shard_group.region, "entries" = entries, "at" = recruitment_now())
	else if (ledger[shard_group.region])
		ledger -= shard_group.region
	else
		return TRUE
	return account_file_write(path, json_encode(ledger))

// What other lands say about account, for officers here. Read at most once a minute.
/proc/justice_ledger_lines(account)
	. = list()
	if (!account_files_shared() || !account_file_account_valid(account))
		return
	if (!map.justice_ledger_cache)
		map.justice_ledger_cache = list()
	var/list/cached = map.justice_ledger_cache[account]
	if (islist(cached) && cached[1] > world.time - 600)
		return cached[2]
	var/path = account_shared_path("court-ledger", account, "json")
	var/list/ledger = path && fexists(path) ? json_decode(file2text(path)) : null
	if (islist(ledger))
		for (var/region in ledger)
			var/list/land = ledger[region]
			if (region == shard_group.region || !islist(land) || !islist(land["entries"]))
				continue
			for (var/entry in land["entries"])
				if (istext(entry) && length(entry) <= 120)
					. += "In [istext(land["land"]) ? copytext(land["land"], 1, 41) : "another land"]: [entry]."
	map.justice_ledger_cache[account] = list(world.time, .)

// --- Region travel (region_travel_condition.dm) -------------------------------------------------

/mob/living/human/proc/justice_travel_state()
	var/list/C = list()
	if (justice_brand)
		C["brand"] = istext(justice_brand) ? justice_court_name(justice_brand) : "a court"
	if (justice_death_until > recruitment_now())
		C["death"] = justice_death_court || "a court"
		C["until"] = justice_death_until
	return C.len ? C : null

/proc/justice_travel_clean(list/C)
	. = list()
	if (!islist(C))
		return
	if (istext(C["brand"]) && length(C["brand"]) <= 64)
		.["brand"] = C["brand"]
	if (istext(C["death"]) && length(C["death"]) <= 64 && isnum(C["until"]) && C["until"] > recruitment_now())
		.["death"] = C["death"]
		.["until"] = min(C["until"], recruitment_now() + JUSTICE_DEATH_DAYS_MAX * 864000)

/mob/living/human/proc/justice_travel_restore(list/C)
	C = justice_travel_clean(C)
	if (C["brand"])
		justice_brand = C["brand"]
	if (C["death"])
		justice_death_court = C["death"]
		justice_death_key = null // the court belongs to the land that marked them
		justice_death_until = C["until"]

// --- Extradition (faction_treaties.dm) ----------------------------------------------------------

// The factions bound to court by a treaty in force with an extradition clause.
/proc/justice_extradition_partners(court)
	. = list()
	if (!map || !istext(court))
		return
	for (var/id in map.treaty_list())
		var/list/T = map.treaty_get(id)
		if (!T || T["status"] != "in force" || !T["extradition"] || !(court in T["parties"]))
			continue
		for (var/party in T["parties"])
			if (party != court)
				. |= party

/proc/justice_binds_or_partner(court, turf/T)
	if (justice_binds(court, T))
		return TRUE
	for (var/partner in justice_extradition_partners(court))
		if (justice_binds(partner, T))
			return TRUE
	return FALSE

// The partner court (or court itself) holding a live warrant for account, or null.
/proc/justice_warrant_honoured(court, account)
	var/list/R = map.justice_record(court)
	if (islist(R["warrants"][account]))
		return court
	for (var/partner in justice_extradition_partners(court))
		var/list/P = map.justice_record(partner)
		if (islist(P["warrants"][account]))
			return partner
	return null

// Faction Justice > Death sentences (lawmaker).
/mob/living/human/proc/justice_death_toggle(faction)
	var/list/R = map.justice_record(faction)
	var/rank = justice_court_rank(faction)
	var/on = !R["death_allowed"]
	var/answer = WWinput(src, on ? "Let the court of [faction] pass death sentences? Only under violence laws, with evidence, never more than [JUSTICE_DEATH_PER_DAY] a day; staff are told of each. [rank >= JUSTICE_DEATH_RANK ? "" : "It needs a Town or City first."]" : "Stop the court of [faction] passing death sentences? Sentences already passed stand.", "Death sentences", "Cancel", list(on ? "Allow" : "Stop", "Cancel"))
	if (!(answer in list("Allow", "Stop")) || civilization != faction || !justice_can_enact(faction, src, "criminal"))
		return
	R["death_allowed"] = on ? TRUE : null
	map.justice_log(faction, "[real_name] [on ? "allowed" : "stopped"] death sentences.")
	map.office_announce(faction, "The court of [faction] [on ? "may now pass" : "no longer passes"] death sentences.")
	log_game("[key_name(src)] [on ? "allowed" : "stopped"] death sentences for [faction].")

#undef JUSTICE_DEATH_DAYS_DEFAULT
#undef JUSTICE_DEATH_DAYS_MAX
#undef JUSTICE_DEATH_SERVE_DAYS
#undef JUSTICE_DEATH_PER_DAY
#undef JUSTICE_DEATH_RANK
#undef JUSTICE_LEDGER_MINUTES
#undef JUSTICE_LEDGER_BATCH
