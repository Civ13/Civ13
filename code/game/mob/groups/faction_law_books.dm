// Law books and jurisdiction (binding law plan, PR 1; docs/faction-justice.md).
//
// Every law sits in one of two books. The criminal book covers offences
// against the faction's order and is brought by the court; the civil book
// covers disputes between people and is brought by whoever was wronged. Each
// law names its class and the heaviest remedy a ruling under it may give, and
// takes effect JUSTICE_LAW_DELAY after it passes, so nobody is charged under a
// law that did not exist when they acted.
//
// A faction starts with an allowance of 20 laws in each book. Its leader can
// ask staff for more, and staff grant any number from Admin > Courts.
//
// Nation laws: a nation keeps one more book per land (court "nation:<id>").
// Under a personal government the ruler writes them; otherwise a member
// faction's leader proposes and the law passes when leaders of more than half
// of the nation's member factions here agree. Nation laws bind in the
// provinces the nation holds and on every member faction's own land.
//
// Jurisdiction: a court binds only where its side rules - the provinces it
// holds, its registered plots, the reach of its halls, and its claimed island.
// justice_courts_at(turf) lists the courts that bind there, strongest first:
// the province holder, then the plot owner, then a hall's faction, then the
// island's claimant. Elsewhere the court keeps records only.
//
// Who makes the law and who judges come from justice_can_enact() and
// justice_can_judge(). Until faction governments exist they keep the old rule:
// the leader enacts, the justice power judges. Nations use their government.
//
// Law row (in a record's "laws"): list("text", "book", "class", "max",
// "passed", "effective", "by"); times are world.realtime.

#define JUSTICE_LAW_DELAY 432000 // 12 real hours
#define JUSTICE_ALLOWANCE_START 20
#define JUSTICE_PROPOSAL_DAYS 3

/// Returns the two law books, criminal and civil.
/proc/justice_books()
	return list("criminal", "civil")

/// Returns the classes of law available in book.
/proc/justice_law_classes(book)
	if (book == "civil")
		return list("debt", "property damage", "broken agreement", "land and boundary", "injury")
	return list("violence", "theft", "trespass", "damage", "contraband", "public order")

// Remedies from lightest to heaviest. A law's "max" caps a ruling under it.
/// Returns the remedies or sentences available in book.
/proc/justice_remedies(book)
	if (book == "civil")
		return list("Damages", "Return of goods", "Keep-off order", "Distraint")
	return list("Warning", "Fine", "Confiscation", "Custody", "Pillory", "Exile", "Outlawry", "Brand", "Death")

// TRUE when a law of this book and class may carry this remedy at most.
// Death is only for violence.
/// Returns TRUE when remedy may be set for a law of the given book and class.
/proc/justice_remedy_allowed(book, class, remedy)
	if (!(book in justice_books()) || !(class in justice_law_classes(book)) || !(remedy in justice_remedies(book)))
		return FALSE
	if (remedy == "Death" && class != "violence")
		return FALSE
	return TRUE

// TRUE when remedy is no heavier than the law allows.
/// Returns TRUE when remedy is no harsher than the maximum of law.
/proc/justice_remedy_within(list/law, remedy)
	if (!justice_law_row_valid(law))
		return FALSE
	var/list/order = justice_remedies(law["book"])
	var/at = order.Find(remedy)
	return at && at <= order.Find(law["max"])

/// Returns TRUE when row is a well formed law record.
/proc/justice_law_row_valid(list/row)
	if (!islist(row) || !istext(row["text"]) || !length(row["text"]) || !isnum(row["passed"]) || !isnum(row["effective"]))
		return FALSE
	return justice_remedy_allowed(row["book"], row["class"], row["max"])

/// Returns a new law record with the given text, book, class and maximum remedy, taking effect after a delay.
/proc/justice_law_make(text, book, class, max, by, now)
	return list("text" = text, "book" = book, "class" = class, "max" = max, "passed" = now, "effective" = now + JUSTICE_LAW_DELAY, "by" = by)

/// Returns TRUE when law is valid and already in force at when (default now).
/proc/justice_law_in_force(list/law, when = null)
	if (!justice_law_row_valid(law))
		return FALSE
	return law["effective"] <= (isnum(when) ? when : recruitment_now())

/// Returns a readable label for law, with its start date if not yet in force.
/proc/justice_law_label(list/law)
	. = "[law["text"]] ([law["book"]], [law["class"]], up to [lowertext(law["max"])])"
	if (!justice_law_in_force(law))
		. += ", in force from [time2text(law["effective"], "DD Month hh:mm")]"

/// Returns TRUE when laws a and b have the same text, book, class, maximum and date.
/proc/justice_law_same(list/a, list/b)
	if (!islist(a) || !islist(b))
		return FALSE
	for (var/key in list("text", "book", "class", "max", "passed"))
		if (a[key] != b[key])
			return FALSE
	return TRUE

// A law written before the books: criminal public order, in force already.
/// Returns a law record built from old plain law text.
/proc/justice_law_from_text(text)
	return list("text" = text, "book" = "criminal", "class" = "public order", "max" = "Outlawry", "passed" = 0, "effective" = 0, "by" = "an older court")

/obj/map_metadata/proc/justice_laws_normalize(list/R)
	var/list/laws = R["laws"]
	for (var/i = laws.len, i >= 1, i--)
		var/law = laws[i]
		if (istext(law) && length(law))
			laws[i] = justice_law_from_text(law)
		else if (!justice_law_row_valid(law))
			laws.Cut(i, i + 1)
	if (!islist(R["allowance"]))
		R["allowance"] = list()
	var/list/A = R["allowance"]
	for (var/book in A.Copy())
		if (!(book in justice_books()) || !isnum(A[book]) || A[book] < 0)
			A -= book
	if (!islist(R["proposals"]))
		R["proposals"] = list()
	var/list/P = R["proposals"]
	for (var/list/row in P.Copy())
		if (!islist(row) || !(row["kind"] in list("enact", "repeal")) || !justice_law_row_valid(row["law"]) || !islist(row["agreed"]) || !isnum(row["at"]))
			P -= list(row)
	if (!islist(R["allowance_request"]) || !(R["allowance_request"]["book"] in justice_books()))
		R -= "allowance_request"

// --- Allowance ------------------------------------------------------------------------

/obj/map_metadata/proc/justice_allowance(court, book)
	var/list/R = justice_record(court)
	var/list/A = R["allowance"]
	return islist(A) && isnum(A[book]) ? A[book] : JUSTICE_ALLOWANCE_START

/obj/map_metadata/proc/justice_law_count(court, book)
	. = 0
	var/list/R = justice_record(court)
	for (var/list/law in R["laws"])
		if (law["book"] == book)
			.++

/obj/map_metadata/proc/justice_allowance_grant(court, book, total, staff)
	if (!(book in justice_books()) || !isnum(total))
		return FALSE
	total = max(0, round(total))
	var/list/R = justice_record(court)
	R["allowance"][book] = total
	R -= "allowance_request"
	justice_log(court, "Staff set the [book] law allowance of [court] to [total].")
	log_game("[staff] set the [book] law allowance of [court] to [total].")
	return TRUE

// --- Enacting -------------------------------------------------------------------------

// Who may write and repeal laws in this court directly. Faction governments
// (a later plan) replace the faction rule; nations use their government.
/// Returns TRUE when H may enact laws of book for court.
/proc/justice_can_enact(court, mob/living/human/H, book)
	if (!map || !istype(H) || H.stat != CONSCIOUS || !istext(court) || map.justice_frozen(court)) // frozen by staff: faction_appeals.dm
		return FALSE
	var/nid = justice_court_nation(court)
	if (nid)
		return H.nation_rules(nid)
	return H.civilization == court && map.is_faction_leader(H, court)

// A nation's member faction leader may propose nation laws when the nation has
// no ruler to write them.
/// Returns TRUE when H may propose laws for the nation court.
/proc/justice_can_propose(court, mob/living/human/H)
	var/nid = justice_court_nation(court)
	if (!nid || !map || !istype(H) || H.stat != CONSCIOUS || !H.civilization || H.civilization == "none")
		return FALSE
	var/list/G = nation_government_of(nid)
	if (G["personal"])
		return FALSE
	return (H.civilization in justice_nation_members_here(nid)) && map.is_faction_leader(H, H.civilization)

// Who may hear cases and sign warrants for this court. kind is the book.
/// Returns TRUE when H may judge cases of the given kind for court.
/proc/justice_can_judge(court, mob/living/human/H, kind = "criminal")
	if (!map || !istype(H) || H.stat != CONSCIOUS || !istext(court) || map.justice_frozen(court)) // frozen by staff: faction_appeals.dm
		return FALSE
	var/nid = justice_court_nation(court)
	if (nid)
		if (H.nation_rules(nid))
			return TRUE
		var/list/G = nation_government_of(nid)
		return !G["personal"] && (H.civilization in justice_nation_members_here(nid)) && map.faction_power(H, H.civilization, "justice")
	return H.civilization == court && map.faction_power(H, court, "justice")

/obj/map_metadata/proc/justice_enact(court, list/law)
	if (!justice_law_row_valid(law))
		return FALSE
	var/list/R = justice_record(court)
	if (justice_law_count(court, law["book"]) >= justice_allowance(court, law["book"]))
		return FALSE
	R["laws"] += list(law)
	justice_log(court, "[law["by"]] made a [law["book"]] law: [law["text"]] (in force from [time2text(law["effective"], "DD Month hh:mm")]).")
	return TRUE

// --- Nations ----------------------------------------------------------------------------

/// Returns the nation id of a nation court id, or null for an ordinary court.
/proc/justice_court_nation(court)
	if (!istext(court) || findtext(court, "nation:") != 1)
		return null
	return copytext(court, 8)

/// Returns the display name of court.
/proc/justice_court_name(court)
	var/nid = justice_court_nation(court)
	if (!nid)
		return court
	var/list/N = nation_registry[nid]
	return islist(N) && istext(N["name"]) ? N["name"] : "the nation"

// The nation court whose laws bind this faction too, or null.
/// Returns the nation court id of faction, or null when it is in no nation.
/proc/justice_nation_court_of(faction)
	var/nid = nation_of_id(nation_faction_id(faction))
	return nid ? "nation:[nid]" : null

// Member factions of the nation founded or settled in this land.
/// Returns the factions of nation nid present in this world.
/proc/justice_nation_members_here(nid)
	. = list()
	if (!map || !nid)
		return
	for (var/faction in map.custom_civs)
		if (nation_of_id(nation_faction_id(faction)) == nid)
			. += faction

/obj/map_metadata/proc/justice_propose(court, kind, list/law, faction, by)
	var/list/R = justice_record(court)
	var/list/row = list("kind" = kind, "law" = law, "agreed" = list(faction), "by" = by, "at" = recruitment_now())
	R["proposals"] += list(row)
	justice_log(court, "[by] of [faction] proposed to [kind == "repeal" ? "repeal" : "make"] a nation law: [law["text"]].")
	return justice_proposal_settle(court, row)

// Agreement from one member faction. Returns TRUE when the proposal carried.
/obj/map_metadata/proc/justice_proposal_agree(court, list/row, faction, by)
	if (!islist(row) || (faction in row["agreed"]))
		return FALSE
	row["agreed"] += faction
	justice_log(court, "[by] of [faction] agreed to [row["kind"] == "repeal" ? "repeal" : "make"] the nation law: [row["law"]["text"]].")
	return justice_proposal_settle(court, row)

/obj/map_metadata/proc/justice_proposal_settle(court, list/row)
	var/nid = justice_court_nation(court)
	var/list/members = justice_nation_members_here(nid)
	var/count = 0
	for (var/faction in row["agreed"])
		if (faction in members)
			count++
	if (count * 2 <= members.len)
		return FALSE
	var/list/R = justice_record(court)
	R["proposals"] -= list(row)
	if (row["kind"] == "repeal")
		var/list/laws = R["laws"]
		for (var/i in 1 to laws.len)
			if (justice_law_same(laws[i], row["law"]))
				laws.Cut(i, i + 1)
				justice_log(court, "The nation repealed a law: [row["law"]["text"]].")
				return TRUE
		return FALSE
	var/list/law = row["law"]
	law["passed"] = recruitment_now()
	law["effective"] = law["passed"] + JUSTICE_LAW_DELAY
	return justice_enact(court, law)

/obj/map_metadata/proc/justice_proposals_prune(court)
	var/list/R = justice_record(court)
	var/list/P = R["proposals"]
	for (var/list/row in P.Copy())
		if (row["at"] < recruitment_now() - JUSTICE_PROPOSAL_DAYS * 864000)
			P -= list(row)

// --- Laws a court can try under ---------------------------------------------------------------

// The laws in force for a court in a book: its own, then its nation's.
/obj/map_metadata/proc/justice_laws_in_force(court, book, when = null)
	. = list()
	var/list/courts = list(court)
	var/nation = justice_court_nation(court) ? null : justice_nation_court_of(court)
	if (nation)
		courts += nation
	for (var/source in courts)
		var/list/R = justice_record(source)
		for (var/list/law in R["laws"])
			if (law["book"] == book && justice_law_in_force(law, when))
				. += list(law)

// --- Jurisdiction ---------------------------------------------------------------------------

// The courts whose rulings bind at T, strongest first.
/proc/justice_courts_at(turf/T)
	. = list()
	if (!map || !istype(T))
		return
	var/c = magic_repo_province_at(T)
	if (c)
		var/holder = province_holder_of(c)
		if (istext(holder))
			if (findtext(holder, "nation:") == 1)
				. += holder
			else if (findtext(holder, "faction:") == 1)
				var/faction = copytext(holder, 9)
				if (faction in map.custom_civs)
					. += faction
	var/list/plot = map.land_plot_at(T)
	if (islist(plot) && istext(plot[1]) && (plot[1] in map.custom_civs))
		. |= plot[1]
	. |= province_seat_factions_at(T)
	var/parent = island_claim_parent()
	if (parent)
		var/list/colonies = map.faction_colonies()
		for (var/faction in colonies)
			var/list/row = colonies[faction]
			if (islist(row) && row[1] == parent)
				. |= faction
	// A member faction's land is also bound by its nation's laws.
	var/list/found = .
	for (var/court in found.Copy())
		if (!justice_court_nation(court))
			var/nation = justice_nation_court_of(court)
			if (nation)
				. |= nation

/// Returns the first court with jurisdiction over T, or null.
/proc/justice_jurisdiction(turf/T)
	var/list/courts = justice_courts_at(T)
	return courts.len ? courts[1] : null

/// Returns TRUE when court has jurisdiction over T.
/proc/justice_binds(court, turf/T)
	return istext(court) && (court in justice_courts_at(T))

#undef JUSTICE_LAW_DELAY
#undef JUSTICE_ALLOWANCE_START
#undef JUSTICE_PROPOSAL_DAYS
