// ============================================================
// The god's ledger (clergy rebuild, PR 12).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Divine Patron > Faiths > Ledger: one browser window with seven tabs that shows
// a god everything about its faiths, and hosts the requirements editor. The
// server sends one data snapshot when the window opens and after each action;
// nothing refreshes on a timer. The page itself (god_ledger_page.dm) was laid
// out by the art and UI designer; this file only builds its data and answers
// its links.
//
//   Overview      might and its parts, 14 days of might
//   Requirements  the catalogue as a draft, compliance, what-if projections
//   Faiths        each faith, grace, best house, temples; 14 days of members
//   Houses        each house's measures and the dedicated sites here
//   Stolen power  the stance, draws, might seized and lost per rival god
//   Redemption    settings, sanctified clergy, followers by Stain band
//   Trials        each faith's open trials, their progress, and Close trial
//
// History: once a day, each region adds a small snapshot per god to the
// shared might file (god_might.dm), L[god]["history"][day] = list(might, own,
// followers, seized, lost, kept = rule -> share, faiths = name -> active,
// rivals = god -> seized minus lost), kept for 14 days. No follower names
// appear anywhere in the ledger: every figure is a count or a share. The Trials
// tab keeps to that: it counts the accounts in a trial's record, never lists them.
// ============================================================

#define GOD_LEDGER_WINDOW "godledger"
#define GOD_LEDGER_DAYS 14
#define GOD_LEDGER_DAY 864000
#define GOD_LEDGER_GRACE_DAYS 3          // as FAITH_GOD_GRACE_DAYS (faith_gods.dm)
#define GOD_LEDGER_TRIALS_CLOSED 8       // closed trials listed on the Trials tab

/client/var/tmp/datum/god_ledger/god_ledger = null

/datum/god_ledger
	var/client/viewer = null
	var/claim = null
	var/tab = "overview"
	var/list/draft = null          // rule id -> values, while editing
	var/list/commandments = null
	var/whatif = null              // the rule id the what-if panel looks at

/datum/god_ledger/New(client/C, god)
	..()
	viewer = C
	claim = god
	draft_reset()

/datum/god_ledger/Destroy()
	if (viewer && viewer.god_ledger == src)
		viewer.god_ledger = null
	viewer = null
	return ..()

/datum/god_ledger/proc/draft_reset()
	var/list/L = faith_god_rules_load(TRUE)
	var/list/row = islist(L[claim]) ? L[claim] : list()
	draft = islist(row["rules"]) ? row["rules"].Copy() : list()
	for (var/id in draft)
		draft[id] = islist(draft[id]) ? draft[id].Copy() : list()
	commandments = islist(row["commandments"]) ? row["commandments"].Copy() : list()
	whatif = null

// Divine Patron > Faiths > Ledger.
/client/proc/god_ledger_open(claim)
	if (!istext(claim) || divine_claim_of(src) != claim)
		return FALSE
	if (!god_ledger || god_ledger.claim != claim)
		if (god_ledger)
			qdel(god_ledger)
		god_ledger = new /datum/god_ledger(src, claim)
	god_ledger.show()
	return TRUE

/datum/god_ledger/proc/show()
	if (!viewer)
		return
	var/list/halves = splittext(god_ledger_page(), "@@DATA@@") // god_ledger_page.dm
	show_browse(viewer, halves[1] + god_ledger_json(data()) + halves[2], "window=[GOD_LEDGER_WINDOW];size=1180x760")

/datum/god_ledger/proc/push()
	if (viewer)
		viewer << output(list2params(list(god_ledger_json(data()))), "[GOD_LEDGER_WINDOW].browser:ledgerData")

// JSON safe to put inside a script tag.
/proc/god_ledger_json(list/D)
	return replacetext(json_encode(D), "</", "<\\/")

// ---- The data ---------------------------------------------------------------------------

/proc/god_ledger_tabs()
	return list(
		list("id" = "overview", "name" = "Overview"),
		list("id" = "requirements", "name" = "Requirements"),
		list("id" = "faiths", "name" = "Faiths"),
		list("id" = "houses", "name" = "Houses and sites"),
		list("id" = "stolen", "name" = "Stolen power"),
		list("id" = "redemption", "name" = "Redemption"),
		list("id" = "trials", "name" = "Trials"),
	)

/datum/god_ledger/proc/data()
	. = list("ref" = "\ref[src]", "god" = "[divine_label_for(claim)]", "tab" = tab, "tabs" = god_ledger_tabs())
	switch (tab)
		if ("requirements")
			.["requirements"] = god_ledger_requirements(claim, draft, commandments, whatif)
		if ("faiths")
			.["faiths"] = god_ledger_faiths(claim)
		if ("houses")
			.["houses"] = god_ledger_houses(claim)
		if ("stolen")
			.["stolen"] = god_ledger_stolen(claim)
		if ("redemption")
			.["redemption"] = god_ledger_redemption(claim)
		if ("trials")
			.["trials"] = god_ledger_trials(claim)
		else
			.["overview"] = god_ledger_overview(claim)

/proc/god_ledger_day_text(day)
	return time2text(day * GOD_LEDGER_DAY, "YYYY-MM-DD")

// The last 14 days of history for god, oldest first: list(day number -> row).
/proc/god_ledger_history(god)
	. = list()
	var/list/G = islist(god_might_data) ? god_might_data[god] : null
	if (!islist(G) || !islist(G["history"]))
		return
	var/today = god_might_today()
	for (var/day in today - GOD_LEDGER_DAYS + 1 to today)
		var/list/row = G["history"]["[day]"]
		if (islist(row))
			.["[day]"] = row

/proc/god_ledger_overview(god)
	var/list/M = god_might_of(god)
	var/list/parts = list(
		list("name" = "Active followers", "count" = M["followers"], "score" = M["followers"]),
		list("name" = "Active faiths", "count" = M["faiths"], "score" = 3 * min(5, M["faiths"])),
		list("name" = "Martyrs", "count" = M["martyrs"], "score" = min(6, 2 * M["martyrs"])),
	)
	var/houses = max(0, M["score"] - M["followers"] - 3 * min(5, M["faiths"]) - min(6, 2 * M["martyrs"]))
	if (houses)
		parts += list(list("name" = "Houses of worship", "count" = houses, "score" = houses))
	var/list/history = list()
	var/list/H = god_ledger_history(god)
	for (var/day in H)
		var/list/row = H[day]
		history += list(list("day" = god_ledger_day_text(text2num(day)), "might" = row["might"], "own" = row["own"], "followers" = row["followers"]))
	return list("might" = M["might"], "own" = isnum(M["own"]) ? M["own"] : M["might"], "base" = M["base"], "strictness" = M["strictness"], "strict_mult" = M["strict_mult"], \
		"seized" = M["seized"] || 0, "lost" = M["lost"] || 0, "score" = M["score"], "era_mult" = round(magic_era_mult(), 0.01), "parts" = parts, "history" = history)

// The share of god's active followers keeping each rule, from the might file.
/proc/god_ledger_compliance(god)
	. = list()
	var/list/M = god_might_of(god)
	var/list/rows = M["rows"]
	if (!islist(rows) || !rows.len)
		return
	var/list/counted = list()
	for (var/key in rows)
		var/list/F = rows[key]
		if (islist(F) && !F["out"])
			counted += list(F)
	if (!counted.len)
		return
	for (var/list/F in counted)
		for (var/id in F["kept"])
			.[id] = (.[id] || 0) + 1
	for (var/id in .)
		.[id] = round(.[id] / counted.len, 0.01)

// Online followers of god in this land who would keep rule id with values.
/proc/god_ledger_keeping(god, id, list/values)
	var/list/rule = faith_god_catalogue()[id]
	. = list("keep" = 0, "of" = 0)
	if (!rule)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !H.client || divine_book_key(H.divine_patron) != god || H.faith_god_dormant())
			continue
		.["of"]++
		if (rule["scope"] == "faith")
			var/list/F = faith_get(H.religion)
			if (!F || faith_god_of(H.religion) != god || !(faith_god_rule_text(id, values) in faith_god_missing(H.religion, god, list("[id]" = values))))
				.["keep"]++
		else if (H.god_kept(id, values, rule))
			.["keep"]++

// Might from strictness: what god_might_of would give at this strictness.
/proc/god_ledger_might_at(list/M, strictness)
	var/base = isnum(M["base"]) ? M["base"] : 1
	var/mult = M["followers"] ? min(1.4, 1 + 0.04 * strictness) : 1
	return round(base * mult + (M["seized"] || 0) - (M["lost"] || 0), 0.01)

/proc/god_ledger_requirements(god, list/draft, list/commandments, whatif)
	var/list/catalogue = faith_god_catalogue()
	var/list/published = faith_god_rules_of(god)
	var/list/compliance = god_ledger_compliance(god)
	var/list/M = god_might_of(god)
	var/list/rules = list()
	var/strict_now = isnum(M["strictness"]) ? M["strictness"] : 0
	var/strict_draft = 0
	var/strict_full = 0
	var/list/L = faith_god_rules_load()
	var/list/row = islist(L[god]) ? L[god] : list()
	var/list/since = islist(row["since"]) ? row["since"] : list()
	for (var/id in catalogue)
		var/list/rule = catalogue[id]
		var/in_draft = (id in draft)
		var/list/values = in_draft ? draft[id] : list()
		var/weight = god_rule_weight(id, values)
		var/share = (id in published) ? (compliance[id] || 0) : null
		if (in_draft)
			strict_draft += weight * (isnum(share) && list2params(values) == list2params(published[id]) ? share : god_ledger_share(god, id, values))
			strict_full += weight
		var/grace = null
		if ((id in published) && isnum(since[id]))
			var/left = since[id] + GOD_LEDGER_GRACE_DAYS * GOD_LEDGER_DAY - world.realtime
			grace = left > 0 ? round(left / 36000, 1) : null
		rules += list(list("id" = id, "kind" = rule["kind"], "text" = rule["text"], "weight" = weight, "base_weight" = rule["weight"], \
			"choices" = islist(rule["choices"]) ? rule["choices"] : list(), "many" = !!rule["many"], "one" = !!rule["one"], "setting" = rule["scope"] == "setting", \
			"draft" = in_draft, "values" = values, "published" = (id in published), "published_values" = (id in published) ? published[id] : list(), \
			"compliance" = share, "adds_now" = isnum(share) ? round(weight * share * 0.04, 0.01) : 0, "adds_full" = round(weight * 0.04, 0.01), "grace_hours" = grace))
	var/list/changes = god_ledger_changes(published, draft)
	. = list("rules" = rules, "commandments" = commandments, "draft_count" = draft.len, "max" = 12, \
		"strictness_now" = round(strict_now, 0.1), "strictness_draft" = round(strict_draft, 0.1), "strictness_full" = strict_full, \
		"might_now" = M["might"], "might_draft" = god_ledger_might_at(M, strict_draft), "changes" = changes, "changed" = changes.len > 0, \
		"faiths_out" = god_ledger_faiths_out(god, draft), "whatif" = whatif && catalogue[whatif] ? god_ledger_whatif(god, whatif, draft, published, M) : null)

// The share of followers expected to keep a rule not yet measured.
/proc/god_ledger_share(god, id, list/values)
	var/list/K = god_ledger_keeping(god, id, values)
	return K["of"] ? K["keep"] / K["of"] : 0

/proc/god_ledger_changes(list/published, list/draft)
	. = list()
	for (var/id in draft)
		if (!(id in published))
			. += "Adds: [faith_god_rule_text(id, draft[id])]"
		else if (list2params(draft[id]) != list2params(published[id]))
			. += "Changes: [faith_god_rule_text(id, draft[id])]"
	for (var/id in published)
		if (!(id in draft))
			. += "Drops: [faith_god_rule_text(id, published[id])]"

// Faiths that would fall out of compliance under the draft, with grace.
/proc/god_ledger_faiths_out(god, list/draft)
	. = list()
	for (var/name in faith_god_faiths(god))
		var/list/missing = faith_god_missing(name, god, draft)
		if (missing.len)
			. += list(list("name" = name, "missing" = missing))

// The what-if panel for one rule: now against after Publish, and plain pros and cons.
/proc/god_ledger_whatif(god, id, list/draft, list/published, list/M)
	var/list/rule = faith_god_catalogue()[id]
	var/list/values = (id in draft) ? draft[id] : (islist(rule["choices"]) && rule["choices"].len ? list(rule["choices"][1]) : list())
	var/list/K = god_ledger_keeping(god, id, values)
	var/weight = god_rule_weight(id, values)
	var/share = K["of"] ? K["keep"] / K["of"] : 0
	var/list/with = draft.Copy()
	with[id] = values
	var/list/out = list()
	for (var/name in faith_god_faiths(god))
		var/list/missing = faith_god_missing(name, god, list("[id]" = values))
		if (missing.len)
			out += name
	var/now = isnum(M["strictness"]) ? M["strictness"] : 0
	return list("id" = id, "text" = faith_god_rule_text(id, values), "weight" = weight, "in_draft" = (id in draft), \
		"might_now" = M["might"], "might_after" = god_ledger_might_at(M, now + weight * share), \
		"keeping" = K["keep"], "breaking" = K["of"] - K["keep"], "of" = K["of"], "faiths_out" = out, \
		"pros" = god_ledger_notes(id, values, TRUE), "cons" = god_ledger_notes(id, values, FALSE), \
		"estimate" = "An estimate from the followers playing here now and the last 7 days.")

// Plain pros and cons of a rule or stance.
/proc/god_ledger_notes(id, list/values, pros)
	var/first = islist(values) && values.len ? values[1] : null
	switch (id)
		if ("stolen_power")
			switch (first)
				if ("Encouraged")
					return pros ? list("Counts as a requirement of weight 2 when followers draw each week.", "Draws seize a little of the victim's might.", "Draws earn faith points.") : list("Rival gods may answer in kind.", "Nothing is recorded as taboo, so thieves carry no Stain.")
				if ("Targeted")
					return pros ? list("Weight 2 for followers who draw from the named gods.", "Seizes might from the named gods only.") : list("Draws on any other god are taboo.", "The named gods may answer in kind.")
				if ("Tolerated")
					return pros ? list("Stolen charge may pay for the kinds of act you tick.", "Draws are not taboo.") : list("No strictness from it.", "Rivals' draws on your repositories still seize your might.")
			return pros ? list("Every thief gains Stain.", "Followers keep to honest power.") : list("Stolen charge can never be spent.", "No might is seized.")
		if ("stolen_uses", "stolen_targets", "consecration", "redemption")
			return pros ? list("A setting: it weighs nothing towards strictness.") : list()
	var/list/rule = faith_god_catalogue()[id]
	if (!rule)
		return list()
	if (rule["scope"] == "faith")
		return pros ? list("Weighs [god_rule_weight(id, values)] towards strictness once the grace ends.") : list("A faith that falls short gets [GOD_LEDGER_GRACE_DAYS] days of grace, then loses you.")
	return pros ? list("Weighs [god_rule_weight(id, values)] towards strictness, counted by the share who keep it.") : list("Followers who break it count against the share.")

/proc/god_ledger_faiths(god)
	var/list/M = god_might_of(god)
	var/list/members = islist(M["members"]) ? M["members"] : list()
	var/list/faiths = list()
	for (var/name in faith_god_faiths(god))
		faith_god_of(name) // the daily check, when due
		var/list/F = faith_get(name)
		if (!F || F["god"] != god)
			continue
		var/grace = null
		if (islist(F["missing"]) && isnum(F["grace_from"]))
			grace = max(0, round((F["grace_from"] + GOD_LEDGER_GRACE_DAYS * GOD_LEDGER_DAY - world.realtime) / 36000))
		var/list/temples = list()
		if (islist(F["temples"]))
			for (var/land in F["temples"])
				var/list/T = F["temples"][land]
				var/list/entry = list("land" = land, "name" = T["name"], "tier" = magic_repo_tier_name(T["tier"]), "charge" = null, "capacity" = null)
				var/obj/R = land == faith_temple_land() ? faith_temple_here(name) : null
				if (R)
					entry["charge"] = round(ward_charge(R))
					entry["capacity"] = R.magic_repo_capacity
				temples += list(entry)
		var/grade = faith_house_grade(name) // faith_houses.dm
		faiths += list(list("name" = name, "style" = F["style"], "head" = F["head_name"] || "none", "members_here" = faith_members_here(name), \
			"active" = members[name] || 0, "missing" = islist(F["missing"]) ? F["missing"] : list(), "grace_hours" = grace, \
			"grade" = grade >= 0 ? faith_house_grade_names()[grade + 1] : null, "temples" = temples))
	var/list/seeking = list()
	var/list/R = faith_registry()
	for (var/name in R)
		var/list/F = R[name]
		if (F["seeking"] == god && F["god"] != god)
			seeking += name
	var/list/days = list()
	var/list/series = list()
	var/list/H = god_ledger_history(god)
	for (var/day in H)
		days += god_ledger_day_text(text2num(day))
	for (var/list/F in faiths)
		var/list/line = list()
		for (var/day in H)
			var/list/row = H[day]
			line += islist(row["faiths"]) && isnum(row["faiths"][F["name"]]) ? row["faiths"][F["name"]] : 0
		series[F["name"]] = line
	return list("faiths" = faiths, "seeking" = seeking, "history" = list("days" = days, "series" = series))

/proc/god_ledger_houses(god)
	var/list/faiths = list()
	for (var/name in faith_god_faiths(god))
		var/list/F = faith_get(name)
		if (!F)
			continue
		var/list/houses = list()
		if (islist(F["houses"]))
			for (var/key in F["houses"])
				var/list/H = F["houses"][key]
				var/neglected = isnum(H["tended"]) && world.realtime - H["tended"] > 14 * GOD_LEDGER_DAY
				houses += list(list("land" = H["land"], "size" = H["size"], "quality" = H["quality"], "repair" = H["repair"], "furnish" = H["furnish"], \
					"score" = H["score"], "grade" = faith_house_grade_names()[clamp(H["grade"], 0, 4) + 1], "neglected" = neglected, "held_back" = god_ledger_held_back(H)))
		var/list/kinds = list()
		for (var/obj/structure/altar/A in faith_site_markers)
			if (!QDELETED(A) && A.religion == name)
				kinds[A.faith_site_kind()] = (kinds[A.faith_site_kind()] || 0) + 1
		var/list/sites = list()
		for (var/kind in kinds)
			sites += list(list("kind" = kind, "count" = kinds[kind]))
		faiths += list(list("name" = name, "houses" = houses, "sites" = sites, "land" = faith_temple_land()))
	return list("faiths" = faiths)

// Which of a house's measures holds its score back most.
/proc/god_ledger_held_back(list/H)
	var/list/shares = list()
	if (isnum(H["size"]))
		shares["size"] = min(1, sqrt(H["size"]) / 20)
	if (isnum(H["quality"]))
		shares["quality"] = H["quality"] / 3
	if (isnum(H["repair"]))
		shares["repair"] = H["repair"]
	if (isnum(H["furnish"]))
		shares["furnishings"] = min(1, H["furnish"] / 1.5)
	var/worst = null
	for (var/k in shares)
		if (!worst || shares[k] < shares[worst])
			worst = k
	return worst

/proc/god_ledger_stolen(god)
	var/list/rules = faith_god_rules_of(god)
	var/list/M = god_might_of(god)
	var/list/rows = islist(M["rows"]) ? M["rows"] : list()
	var/made = 0
	for (var/key in rows)
		var/list/F = rows[key]
		if (islist(F) && isnum(F["draws"]))
			made += F["draws"]
	var/suffered = 0
	for (var/id in magic_repo_index)
		var/obj/O = magic_repo_find(id)
		if (O && O.magic_repo_deity == god && islist(O.magic_repo_today) && O.magic_repo_day == round(world.realtime / GOD_LEDGER_DAY))
			for (var/k in O.magic_repo_today)
				if (findtext(k, "draw:") == 1)
					suffered += O.magic_repo_today[k]
	var/list/rivals = list()
	var/list/L = islist(god_might_data) ? god_might_data : list()
	var/list/names = list()
	var/list/G = L[god]
	if (islist(G) && islist(G["seized"]))
		for (var/victim in G["seized"])
			names |= victim
	for (var/other in L)
		var/list/O = L[other]
		if (other != god && islist(O) && islist(O["seized"]) && O["seized"][god])
			names |= other
	for (var/other in names)
		var/held = islist(G) && islist(G["seized"]) ? god_seized_now(G["seized"][other]) : 0
		var/list/O = L[other]
		var/lost = islist(O) && islist(O["seized"]) ? god_seized_now(O["seized"][god]) : 0
		rivals += list(list("god" = "[divine_label_for(other)]", "key" = other, "seized" = round(held, 0.001), "lost" = round(lost, 0.001)))
	var/list/days = list()
	var/list/series = list()
	var/list/H = god_ledger_history(god)
	for (var/day in H)
		days += god_ledger_day_text(text2num(day))
	for (var/list/R in rivals)
		var/list/line = list()
		for (var/day in H)
			var/list/row = H[day]
			line += islist(row["rivals"]) && isnum(row["rivals"][R["key"]]) ? row["rivals"][R["key"]] : 0
		series[R["god"]] = line
	return list("stance" = repo_theft_stance(god), "uses" = islist(rules["stolen_uses"]) ? rules["stolen_uses"] : list(), \
		"targets" = god_ledger_labels(rules["stolen_targets"]), "draws_made" = made, "draws_suffered" = suffered, \
		"seized" = M["seized"] || 0, "lost" = M["lost"] || 0, "rivals" = rivals, "history" = list("days" = days, "series" = series))

/proc/god_ledger_labels(list/gods)
	. = list()
	if (islist(gods))
		for (var/g in gods)
			. += "[divine_label_for(g)]"

/proc/god_ledger_redemption(god)
	var/list/bands = list(0, 0, 0, 0, 0)
	var/penances = 0
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || divine_book_key(H.divine_patron) != god)
			continue
		bands[faith_band_of(H.taboo_stain) + 1]++
		if (H.faith_penance_open())
			penances++
	var/list/faiths = list()
	var/petitions = 0
	var/consecrations = 0
	for (var/name in faith_god_faiths(god))
		var/list/F = faith_get(name)
		if (!F)
			continue
		var/clergy = 0
		if (islist(F["ranks"]))
			for (var/account in F["ranks"])
				var/list/row = F["ranks"][account]
				if (islist(row) && row["rank"] == "clergy")
					clergy++
		var/asks = 0
		if (islist(F["asks"]))
			for (var/account in F["asks"])
				var/list/row = F["asks"][account]
				asks++
				if (row["kind"] == "petition")
					petitions++
				else
					consecrations++
		faiths += list(list("name" = name, "clergy" = clergy, "sanctified" = islist(F["sanctified"]) ? F["sanctified"].len : 0, "asks" = asks))
	var/list/rules = faith_god_rules_of(god)
	return list("consecration" = islist(rules["consecration"]) && rules["consecration"].len ? rules["consecration"][1] : "the faith's head", \
		"redemption" = islist(rules["redemption"]) ? rules["redemption"] : list(), "faiths" = faiths, "bands" = bands, \
		"band_names" = list("Clean", "Band 1", "Band 2", "Band 3", "Band 4"), "penances" = penances, "petitions" = petitions, "consecrations" = consecrations)

// One trial for the page (divine_trials.dm). The record keys progress and
// winners by player account: only their counts leave this proc.
/proc/god_ledger_trial(list/T)
	var/list/progress = islist(T["progress"]) ? T["progress"] : list()
	var/list/done = islist(T["done"]) ? T["done"] : list()
	var/need = isnum(T["need"]) ? T["need"] : 1
	var/winners = isnum(T["winners"]) ? T["winners"] : 1
	var/house = T["kind"] == "house"
	var/members = 0
	var/best = 0
	for (var/account in progress)
		var/n = progress[account]
		if (!isnum(n))
			continue
		if (n > 0 || house)
			members++
		best = max(best, n)
	best = min(best, need)
	var/share = need > 0 ? best / need : (members ? 1 : 0)
	var/open = divine_trial_is_open(T)
	var/ended = null
	if (!open)
		ended = T["closed"] ? "closed by you" : (done.len >= winners ? "winners found" : "ran out of time")
	return list("id" = T["id"], "faith" = T["faith"], "kind" = T["kind"], "objective" = divine_trial_kind_text(T), "story" = T["story"] || "", \
		"reward" = divine_trial_reward_text(T), "winners" = winners, "done" = done.len, "wanted" = max(0, winners - done.len), \
		"hours_left" = open ? max(0, round((T["until"] - world.realtime) / 36000, 0.1)) : null, "judged" = T["kind"] == "judged", \
		"members" = members, "best" = best, "need" = need, "share" = round(clamp(share, 0, 1), 0.01), \
		"best_text" = house ? (members ? faith_house_grade_name(best) : "none") : "[best]", "need_text" = house ? faith_house_grade_name(need) : "[need]", \
		"posted" = isnum(T["posted"]) ? time2text(T["posted"], "YYYY-MM-DD") : null, "ended" = ended)

/proc/god_ledger_trials(god)
	var/list/faiths = list()
	var/open_count = 0
	var/wanted = 0
	for (var/name in faith_god_faiths(god))
		var/list/open = list()
		for (var/list/T in divine_trials_open(god, name))
			var/list/entry = god_ledger_trial(T)
			open += list(entry)
			wanted += entry["wanted"]
		open_count += open.len
		faiths += list(list("name" = name, "open" = open))
	// Closed trials stay in the record until a later post prunes them, newest last.
	var/list/closed = list()
	var/list/row = pantheon_god(god, FALSE)
	if (row && islist(row["trials"]))
		var/list/all = row["trials"]
		for (var/i = all.len, i >= 1 && closed.len < GOD_LEDGER_TRIALS_CLOSED, i--)
			var/list/T = all[i]
			if (islist(T) && !divine_trial_is_open(T))
				closed += list(god_ledger_trial(T))
	return list("enabled" = !!god_feature_enabled("trials"), "max" = god_balance_num("trials_open", 3), "days" = god_balance_num("trial_days", 14), \
		"open" = open_count, "wanted" = wanted, "faiths" = faiths, "closed" = closed)

// ---- The links --------------------------------------------------------------------------

/datum/god_ledger/Topic(href, list/href_list)
	if (!viewer || usr != viewer.mob || divine_claim_of(viewer) != claim)
		return
	var/action = href_list["ledger"]
	var/list/catalogue = faith_god_catalogue()
	switch (action)
		if ("close")
			qdel(src)
			return
		if ("tab")
			if (href_list["tab"] in list("overview", "requirements", "faiths", "houses", "stolen", "redemption", "trials"))
				tab = href_list["tab"]
		if ("toggle")
			var/id = href_list["id"]
			var/list/rule = catalogue[id]
			if (!rule)
				return
			if (id in draft)
				draft -= id
				if (whatif == id)
					whatif = null
			else if (draft.len < 12)
				draft[id] = islist(rule["choices"]) && rule["choices"].len ? list(rule["choices"][1]) : list()
				whatif = id
		if ("value")
			var/id = href_list["id"]
			var/value = href_list["value"]
			var/list/rule = catalogue[id]
			if (!rule || !islist(rule["choices"]) || !(value in rule["choices"]) || !(id in draft))
				return
			var/list/values = draft[id]
			if (rule["one"])
				draft[id] = list(value)
			else if (value in values)
				if (values.len > 1)
					values -= value
			else
				values += value
			whatif = id
		if ("whatif")
			whatif = catalogue[href_list["id"]] ? href_list["id"] : null
		if ("commandment")
			var/line = sanitize(player_input(viewer, "Add a commandment (shown in holy books, never checked).", "Commandments", null, "text", null, TRUE), 200)
			if (line && commandments.len < 5)
				commandments += line
		if ("clear_commandments")
			commandments = list()
		if ("discard")
			draft_reset()
		if ("publish")
			publish()
		if ("take_up")
			viewer.faith_god_take_up_menu(claim)
		if ("let_go")
			viewer.faith_god_menu_let_go(claim)
		if ("rank_policy")
			viewer.faith_god_edit_rank_policy(claim)
		if ("asks")
			viewer.faith_god_asks(claim)
		if ("close_trial")
			close_trial(href_list["id"])
	if (!QDELETED(src))
		push()

/datum/god_ledger/proc/publish()
	var/list/L = faith_god_rules_load(TRUE)
	var/list/row = islist(L[claim]) ? L[claim] : list("rules" = list(), "commandments" = list())
	var/list/since = god_rules_since(row, draft) // god_might.dm
	var/list/clean = faith_god_clean(list("rules" = draft, "commandments" = commandments, "published" = world.realtime, "since" = since))
	if (!divine_rights() || divine_claim_of(viewer) != claim)
		return FALSE
	L = faith_god_rules_load(TRUE)
	if (clean["rules"].len || clean["commandments"].len)
		L[claim] = clean
	else
		L -= claim
	faith_god_rules_save()
	log_admin("[key_name(viewer)] as [claim] published requirements from the ledger: [json_encode(clean["rules"])].")
	var/list/short = list()
	for (var/name in faith_god_faiths(claim))
		var/list/missing = faith_god_check(name) // faith_gods.dm
		if (missing.len)
			short += name
	draft_reset()
	to_chat(viewer, SPAN_NOTICE("Requirements published.[short.len ? " Out of compliance, with [GOD_LEDGER_GRACE_DAYS] days of grace: [english_list(short)]." : ""]"))
	return TRUE

// Trials tab: closes one open trial of this god, after a confirmation.
/datum/god_ledger/proc/close_trial(id)
	if (!istext(id) || !viewer || !divine_rights() || divine_claim_of(viewer) != claim)
		return FALSE
	var/list/found = null
	for (var/list/T in divine_trials_open(claim))
		if (T["id"] == id)
			found = T
			break
	if (!found)
		return FALSE
	if (player_alert(viewer, "Close this trial of [found["faith"]] ([divine_trial_kind_text(found)])? Nobody else can fulfil it, and it can't be reopened.", "Trials", list("Close trial", "Cancel")) != "Close trial")
		return FALSE
	if (QDELETED(src) || !viewer || !divine_rights() || divine_claim_of(viewer) != claim)
		return FALSE
	if (!divine_trial_close(claim, id, usr.ckey))
		return FALSE
	log_admin("[key_name(viewer)] as [claim] closed a trial of [found["faith"]] from the ledger.")
	to_chat(viewer, SPAN_NOTICE("Trial closed."))
	return TRUE

// ---- History ------------------------------------------------------------------------------

// god_might_refresh (god_might.dm): today's snapshot for each god, once a day.
/proc/god_ledger_snapshot_all(list/L)
	var/today = "[god_might_today()]"
	for (var/god in L)
		var/list/G = L[god]
		if (!islist(G) || !islist(G["regions"]) || !G["regions"].len)
			continue
		if (islist(G["history"]) && islist(G["history"][today]))
			continue
		var/list/M = god_might_of(god)
		var/list/faiths = islist(M["members"]) ? M["members"].Copy() : list()
		var/list/rivals = list()
		var/list/T = list()
		if (islist(G["seized"]))
			for (var/victim in G["seized"])
				T[victim] = (T[victim] || 0) + god_seized_now(G["seized"][victim])
		for (var/other in L)
			var/list/O = L[other]
			if (other != god && islist(O) && islist(O["seized"]) && O["seized"][god])
				T[other] = (T[other] || 0) - god_seized_now(O["seized"][god])
		for (var/other in T)
			rivals[other] = round(T[other], 0.001)
		if (!islist(G["history"]))
			G["history"] = list()
		G["history"][today] = list("might" = M["might"], "own" = isnum(M["own"]) ? M["own"] : M["might"], "followers" = M["followers"], \
			"seized" = M["seized"] || 0, "lost" = M["lost"] || 0, "kept" = god_ledger_compliance(god), "faiths" = faiths, "rivals" = rivals)

// god_might_prune (god_might.dm): keeps 14 days of well-formed history.
/proc/god_ledger_history_prune(list/G)
	if (!islist(G["history"]))
		return FALSE
	var/today = god_might_today()
	for (var/day in G["history"].Copy())
		var/n = text2num(day)
		if (!isnum(n) || n <= today - GOD_LEDGER_DAYS || n > today + 1 || !islist(G["history"][day]))
			G["history"] -= day
	if (!length(G["history"]))
		G -= "history"
		return FALSE
	return TRUE

#undef GOD_LEDGER_WINDOW
#undef GOD_LEDGER_DAYS
#undef GOD_LEDGER_DAY
#undef GOD_LEDGER_GRACE_DAYS
#undef GOD_LEDGER_TRIALS_CLOSED
