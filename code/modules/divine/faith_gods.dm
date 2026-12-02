// ============================================================
// Gods and faiths (clergy rebuild plan, PR 4). Hidden mechanic: keep it out
// of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// A god may take up many faiths; a faith has at most one god. Each god keeps
// a set of requirements from a fixed catalogue (Divine Patron > Set
// requirements, saved in the shared god_requirements.json beside the divine
// customs). A faith must meet every faith-level requirement to be taken up,
// and stays only while it does: a faith that falls short gets 3 real days of
// grace, then it is dropped and becomes an ordinary religion again. The check
// runs when the requirements are published and again whenever the faith's
// god is read after a day has passed. Rules about followers' own conduct are
// counted by compliance (PR 7) and never decide association.
//
// Players never see which god answers a faith; only followers learn it
// through their god. The faith record (faith_registry.dm) keeps "god",
// "god_since", "grace_from", "missing", "checked" and "seeking".
// ============================================================

#define FAITH_GOD_RULES_FILE "data/god_requirements.json"
#define FAITH_GOD_RULES_MAX 12
#define FAITH_GOD_COMMANDMENTS_MAX 5
#define FAITH_GOD_DAY 864000
#define FAITH_GOD_GRACE_DAYS 3

// god key -> list("rules" = list(id -> list(blank values)), "commandments", "published"). Loaded on first use.
var/global/list/faith_god_rules_cache = null

/mob/living/human
	var/faith_dormant_of = null // saved: god key whose gifts lie dormant since this character left that god's faith

// ---- The catalogue ----------------------------------------------------------

// id -> list(kind, text, weight, scope, blank choices or null). Later PRs add
// the rules their systems can check (holy sites, houses, sanctity, conduct).
/proc/faith_god_catalogue()
	. = list(
		"traditions" = list("kind" = "Faith shape", "text" = "The faith's tradition is one of", "weight" = 1, "scope" = "faith", "choices" = faith_styles(), "many" = TRUE),
		"symbols" = list("kind" = "Faith shape", "text" = "The faith's symbol is one of", "weight" = 1, "scope" = "faith", "choices" = faith_symbols(), "many" = TRUE),
		"head_follower" = list("kind" = "Faith shape", "text" = "The faith's head follows me", "weight" = 1, "scope" = "faith"),
		"no_other_god" = list("kind" = "Faith shape", "text" = "No member follows another god", "weight" = 1, "scope" = "faith"),
		"tradition_titles" = list("kind" = "Faith shape", "text" = "The faith keeps its tradition's own rank titles", "weight" = 1, "scope" = "faith"),
	)
	var/list/conduct = god_conduct_catalogue() // god_might.dm: followers' own conduct
	for (var/id in conduct)
		.[id] = conduct[id]
	var/list/sanctity = faith_sanct_catalogue() // faith_sanctity.dm: sanctity and redemption
	for (var/id in sanctity)
		.[id] = sanctity[id]
	var/list/sites = faith_site_catalogue() // faith_site_rules.dm: kinds of holy site
	var/list/theft = repo_theft_catalogue() // repository_theft.dm: stolen power
	for (var/id in theft)
		.[id] = theft[id]
	for (var/id in sites)
		.[id] = sites[id]

/proc/faith_god_rule_text(id, list/values)
	var/list/rule = faith_god_catalogue()[id]
	if (!rule)
		return id
	return islist(values) && values.len ? "[rule["text"]] [english_list(values, "nothing", " or ")]" : rule["text"]

// ---- The requirements file ----------------------------------------------------

/proc/faith_god_rules_path()
	return account_shared_whole_file("god_requirements.json", FAITH_GOD_RULES_FILE)

/proc/faith_god_rules_load(fresh = FALSE)
	var/path = faith_god_rules_path()
	if (islist(faith_god_rules_cache) && !account_whole_file_stale(path, fresh))
		return faith_god_rules_cache
	var/list/read = list()
	if (fexists(path))
		var/list/raw = null
		try
			raw = json_decode(file2text(path))
		catch
			raw = null
		if (!islist(raw))
			if (islist(faith_god_rules_cache))
				return faith_god_rules_cache
			return list() // half-written: read again later, never saved over
		for (var/god in raw)
			var/list/row = faith_god_clean(raw[god])
			if (istext(god) && row)
				read[god] = row
	faith_god_rules_cache = read
	return faith_god_rules_cache

/proc/faith_god_clean(list/row)
	if (!islist(row))
		return null
	var/list/catalogue = faith_god_catalogue()
	var/list/rules = list()
	if (islist(row["rules"]))
		for (var/id in row["rules"])
			var/list/rule = catalogue[id]
			if (!rule || rules.len >= FAITH_GOD_RULES_MAX)
				continue
			var/list/values = list()
			if (islist(rule["choices"]) && islist(row["rules"][id]))
				for (var/value in row["rules"][id])
					if (value in rule["choices"])
						values |= value
				if (!values.len)
					continue
			rules[id] = values
	var/list/commandments = list()
	if (islist(row["commandments"]))
		for (var/line in row["commandments"])
			if (istext(line) && length(line) && length(line) <= 200 && commandments.len < FAITH_GOD_COMMANDMENTS_MAX)
				commandments += line
	var/list/since = list() // god_might.dm: when each rule began to count towards strictness
	if (islist(row["since"]))
		for (var/id in rules)
			if (isnum(row["since"][id]))
				since[id] = row["since"][id]
	return list("rules" = rules, "commandments" = commandments, "published" = isnum(row["published"]) ? row["published"] : 0, "since" = since)

/proc/faith_god_rules_save()
	if (!islist(faith_god_rules_cache))
		return FALSE
	return account_whole_file_save(faith_god_rules_path(), json_encode(faith_god_rules_cache))

/proc/faith_god_rules_of(god)
	var/list/L = faith_god_rules_load()
	var/list/row = L[god]
	return islist(row) ? row["rules"] : list()

// Called by faith_clean() (faith_registry.dm): copies the god fields that are well formed.
/proc/faith_clean_god(list/F, list/clean)
	for (var/key in list("god", "seeking", "head_follows", "head_follows_of"))
		if (istext(F[key]) && length(F[key]) && length(F[key]) <= 64)
			clean[key] = F[key]
	for (var/key in list("god_since", "checked", "grace_from"))
		if (isnum(F[key]) && F[key] > 0)
			clean[key] = F[key]
	if (islist(F["missing"]))
		var/list/missing = list()
		for (var/text in F["missing"])
			if (istext(text) && length(text) <= 300 && missing.len < FAITH_GOD_RULES_MAX)
				missing += text
		if (missing.len)
			clean["missing"] = missing
	faith_clean_temples(F, clean) // faith_temples.dm
	faith_clean_sanctity(F, clean) // faith_sanctity.dm

// ---- Checking a faith ----------------------------------------------------------

// Living members of a faith in this world.
/proc/faith_god_members(name)
	. = list()
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && H.religion == name)
			. += H

// Faith-level rules the faith does not meet under these rules (texts).
/proc/faith_god_missing(name, god, list/rules = null)
	. = list()
	var/list/F = faith_get(name)
	if (!F)
		. += "the faith is unknown"
		return
	if (!islist(rules))
		rules = faith_god_rules_of(god)
	for (var/id in rules)
		var/list/values = rules[id]
		switch (id)
			if ("traditions")
				if (!(F["style"] in values))
					. += faith_god_rule_text(id, values)
			if ("symbols")
				if (!(F["symbol"] in values))
					. += faith_god_rule_text(id, values)
			if ("head_follower")
				if (!faith_god_head_follows(F, god))
					. += faith_god_rule_text(id, values)
			if ("no_other_god")
				for (var/mob/living/human/H in faith_god_members(name))
					var/theirs = divine_book_key(H.divine_patron)
					if (theirs && theirs != god)
						. += faith_god_rule_text(id, values)
						break
			if ("tradition_titles")
				if (islist(F["titles"]) && F["titles"].len)
					. += faith_god_rule_text(id, values)
			if ("sanctified_clergy")
				if (!faith_clergy_all_sanctified(F))
					. += faith_god_rule_text(id, values)

// The head follows the god, as far as this world can tell: their character
// here, or (when they are away) the head record the god's own followers keep.
/proc/faith_god_head_follows(list/F, god)
	if (!account_file_account_valid(F["head"]))
		return FALSE
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.ckey == F["head"] && H.religion == F["name"])
			return divine_book_key(H.divine_patron) == god
	return F["head_follows"] == god && F["head_follows_of"] == F["head"] // the observation is only of this head

// ---- Taking up and letting go ----------------------------------------------------

/proc/faith_god_set(list/F, god, why)
	if (god)
		F["god"] = god
		F["god_since"] = world.realtime
		F["checked"] = world.realtime
	else
		F -= "god"
		F -= "god_since"
		F -= "checked"
	F -= "grace_from"
	F -= "missing"
	F -= "seeking"
	if (why)
		faith_log(F, why)
	return TRUE

/proc/faith_god_mark(list/F, list/missing)
	F["checked"] = world.realtime
	if (!missing.len)
		F -= "grace_from"
		F -= "missing"
		return TRUE
	if (!isnum(F["grace_from"]))
		F["grace_from"] = world.realtime
	F["missing"] = missing.Copy()
	if (world.realtime - F["grace_from"] >= FAITH_GOD_GRACE_DAYS * FAITH_GOD_DAY)
		faith_god_set(F, null, null) // dropped: an ordinary religion again
	return TRUE

/proc/faith_god_seek(list/F, god)
	F["seeking"] = god
	return TRUE

/proc/faith_god_head_note(list/F, god)
	if (god)
		F["head_follows"] = god
		F["head_follows_of"] = F["head"]
	else
		F -= "head_follows"
		F -= "head_follows_of"
	return TRUE

// The god that has taken up a faith, after the daily check when it is due.
/proc/faith_god_of(name)
	var/list/F = faith_get(name)
	if (!F || !istext(F["god"]))
		return null
	if (!isnum(F["checked"]) || world.realtime - F["checked"] >= FAITH_GOD_DAY)
		faith_god_check(name)
		F = faith_get(name)
	return F && istext(F["god"]) ? F["god"] : null

// Checks one faith against its god's rules now. Returns the missing texts.
/proc/faith_god_check(name)
	var/list/F = faith_get(name)
	if (!F || !istext(F["god"]))
		return list()
	var/god = F["god"]
	var/list/missing = faith_god_missing(name, god)
	faith_change(name, /proc/faith_god_mark, missing)
	F = faith_get(name)
	if (F && !istext(F["god"]))
		faith_god_tell(god, "The faith [name] no longer keeps your requirements and has fallen away from you.")
	return missing

// Every faith a god has taken up.
/proc/faith_god_faiths(god)
	. = list()
	var/list/R = faith_registry()
	for (var/name in R)
		var/list/F = R[name]
		if (F["god"] == god)
			. += name

// Tells everyone speaking as the god, and logs it for staff.
/proc/faith_god_tell(god, text)
	if (!god)
		return
	for (var/client/C in divine_online_operators(god))
		to_chat(C, SPAN_NOTICE("<b>[divine_label_for(god)]:</b> [text]"))
	log_game("Faith news for [god]: [text]")

// ---- Hooks from the public faith code (faith_ranks.dm, religions.dm) ----

// A god's own Nomad who founds a faith has it taken up at once.
/mob/living/human/proc/faith_god_founded(name)
	if (!divine_is_own_god()) // repository_nations.dm
		return
	var/god = divine_book_key(divine_patron)
	if (god)
		faith_change(name, /proc/faith_god_set, god, null)
		faith_change(name, /proc/faith_god_head_note, god)

// Joining, leaving and rank changes reach the faith's god.
/mob/living/human/proc/faith_god_member_news(name, text)
	var/god = faith_god_of(name)
	if (!god)
		return
	faith_god_tell(god, "[real_name] [text] ([name]).")

/mob/living/human/proc/faith_god_joined(name)
	if (faith_dormant_of && faith_god_of(name) == faith_dormant_of)
		faith_dormant_of = null // back in a faith of their god
	faith_god_member_news(name, "joined the faith")

// Leaving a faith a god has taken up: if they follow that god, its gifts
// sleep until they rejoin one of its faiths or any god takes them in.
/mob/living/human/proc/faith_god_left(name, why)
	var/god = faith_god_of(name)
	if (!god)
		return
	if (divine_book_key(divine_patron) == god)
		faith_dormant_of = god
		if (divine_covenant)
			divine_break_covenant()
		to_chat(src, SPAN_WARNING("A silence falls where your god's voice was."))
	faith_god_tell(god, "[real_name] [why] ([name]).")

/mob/living/human/proc/faith_god_rank_changed(name, rank)
	var/god = faith_god_of(name)
	if (!god)
		return
	if (rank == "head")
		faith_change(name, /proc/faith_god_head_note, divine_book_key(divine_patron))
	faith_god_tell(god, "[real_name] is now [rank] of [name].")
	faith_god_teach_rank(god, rank)

// Whether this character's god-given gifts are asleep.
/mob/living/human/proc/faith_god_dormant()
	return faith_dormant_of && divine_book_key(divine_patron) == faith_dormant_of

// ---- Rank rows in the god's permission policy ----------------------------------

// The rank of a follower in a faith their own god has taken up, or null.
/mob/living/human/proc/faith_god_rank_for(god)
	if (!istext(religion) || religion == "none" || faith_god_of(religion) != god)
		return null
	return faith_rank_now()

/proc/faith_god_rank_row(god, rank)
	return rank ? divine_policy_of(god, "rank:[rank]") : null

// Abilities the god teaches automatically when a whitelisted follower reaches a rank.
/mob/living/human/proc/faith_god_teach_rank(god, rank)
	if (divine_book_key(divine_patron) != god || !magic_allowed() || faith_god_dormant())
		return
	var/list/row = faith_god_rank_row(god, rank)
	if (!row || !islist(row["teach"]))
		return
	if (!islist(divine_known))
		divine_known = list()
	var/list/taught = list()
	for (var/spell in row["teach"])
		if (spell in divine_known)
			continue
		divine_known |= spell
		divine_set_mode(spell, divine_default_mode(spell, god))
		taught += divine_invocation_names[spell]
	if (!taught.len)
		return
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("With your new rank you understand new prayers: [english_list(taught)].")))
	log_game("[key_name(src)] was taught [english_list(taught)] by [god]'s rank policy for [rank].")
	if (divine_invocation_names["repository"] in taught)
		magic_grant_received() // repository.dm: skill floor and withdrawn repositories, as when taught by hand
	divine_refresh_verbs()

// Holy books of a faith a god has taken up carry the god's commandments.
/proc/faith_god_show_commandments(mob/user, name)
	var/god = faith_god_of(name)
	var/list/row = god ? faith_god_rules_load()[god] : null
	if (!islist(row) || !islist(row["commandments"]) || !row["commandments"].len)
		return FALSE
	var/list/lines = list()
	for (var/line in row["commandments"])
		lines += "<i>[html_encode(line)]</i>"
	to_chat(user, "<div class='examine'>[jointext(lines, "<br>")]</div>")
	return TRUE

// ---- Divine Patron pages ----------------------------------------------------------

/client/proc/faith_god_menu(claim)
	var/list/options = list("Faiths", "Set requirements", "Take up a faith", "Let a faith go", "Rank policy", "Consecrations and petitions")
	var/pick = player_input(src, "Faiths that worship [divine_label_for(claim)].", "Faiths", null, "anything", options, TRUE)
	if (!pick || divine_claim_of(src) != claim)
		return
	switch (pick)
		if ("Faiths")
			faith_god_page(claim)
		if ("Set requirements")
			faith_god_edit_rules(claim)
		if ("Take up a faith")
			faith_god_take_up_menu(claim)
		if ("Let a faith go")
			var/list/mine = faith_god_faiths(claim)
			if (!mine.len)
				to_chat(src, SPAN_WARNING("No faith worships you."))
				return
			var/name = player_input(src, "Let which faith go? It becomes an ordinary religion; its followers keep following you.", "Faiths", null, "anything", mine, TRUE)
			if (name && divine_claim_of(src) == claim && faith_god_of(name) == claim)
				faith_change(name, /proc/faith_god_set, null, "Its god let the faith go.")
				to_chat(src, SPAN_NOTICE("You let [name] go."))
				log_admin("[key_name(src)] as [claim] let the faith [name] go.")
		if ("Rank policy")
			faith_god_edit_rank_policy(claim)
		if ("Consecrations and petitions")
			faith_god_asks(claim) // faith_sanctity.dm

/client/proc/faith_god_page(claim)
	var/list/lines = list("<b>Faiths of [divine_label_for(claim)]</b>")
	for (var/name in faith_god_faiths(claim))
		faith_god_of(name) // the daily check, when due
		var/list/F = faith_get(name)
		if (!F || F["god"] != claim)
			continue
		var/line = "[html_encode(name)] ([F["style"]]): head [F["head_name"] ? html_encode(F["head_name"]) : "none"], [faith_members_here(name)] living members here"
		if (islist(F["missing"]) && isnum(F["grace_from"]))
			var/left = max(0, round((F["grace_from"] + FAITH_GOD_GRACE_DAYS * FAITH_GOD_DAY - world.realtime) / 36000))
			line += " - <font color='red'>out of compliance ([html_encode(english_list(F["missing"]))]); [left] hours of grace left</font>"
		var/list/temples = faith_temple_lines(name) // faith_temples.dm
		if (temples.len)
			line += "<br>&nbsp;&nbsp;Temples: [jointext(temples, "; ")]"
		lines += line
	lines += god_might_line(claim) // god_might.dm
	for (var/text in god_compliance_lines(claim))
		lines += "&nbsp;&nbsp;[html_encode(text)]"
	var/list/R = faith_registry()
	for (var/name in R)
		var/list/F = R[name]
		if (F["seeking"] == claim && F["god"] != claim)
			lines += "<i>[html_encode(name)] seeks you.</i> Take it up from this menu."
	if (lines.len == 2)
		lines += "No faith worships you yet."
	to_chat(src, "<div class='examine'>[jointext(lines, "<br>")]</div>")

/client/proc/faith_god_take_up_menu(claim)
	var/list/choices = list()
	var/list/R = faith_registry()
	for (var/name in R)
		var/list/F = R[name]
		if (!istext(F["god"]))
			choices["[name][F["seeking"] == claim ? " (seeks you)" : ""]"] = name
	if (!choices.len)
		to_chat(src, SPAN_WARNING("Every faith already has a god, or there are none."))
		return
	var/pick = player_input(src, "Take up which faith?", "Faiths", null, "anything", choices, TRUE)
	var/name = choices[pick]
	if (!name || divine_claim_of(src) != claim)
		return
	faith_god_take_up(claim, name, src)

// Associates a faith with a god when it meets every faith-level requirement.
/proc/faith_god_take_up(god, name, client/C)
	var/list/F = faith_get(name)
	if (!F || istext(F["god"]))
		if (C)
			to_chat(C, SPAN_WARNING("[name] already has a god."))
		return FALSE
	var/list/missing = faith_god_missing(name, god)
	if (missing.len)
		if (C)
			to_chat(C, SPAN_WARNING("[name] does not meet your requirements: [english_list(missing)]."))
		return FALSE
	faith_change(name, /proc/faith_god_set, god, null)
	if (C)
		to_chat(C, SPAN_NOTICE("You take up [name]."))
		log_admin("[key_name(C)] as [god] took up the faith [name].")
	for (var/mob/living/human/H in faith_god_members(name))
		if (divine_book_key(H.divine_patron) == god)
			if (H.faith_dormant_of == god)
				H.faith_dormant_of = null
			to_chat(H, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You feel your god's attention turn to your faith.")))
	return TRUE

// The faith's head seeks the god at one of the faith's altars (religions.dm).
/mob/living/human/proc/faith_god_seek_here()
	var/god = divine_book_key(divine_patron)
	if (!religious_leader || !god || faith_god_dormant() || faith_god_of(religion))
		return FALSE
	var/list/missing = faith_god_missing(religion, god)
	if (missing.len)
		to_chat(src, SPAN_WARNING("Your god does not answer. Your faith lacks: [english_list(missing)]."))
		return FALSE
	faith_change(religion, /proc/faith_god_seek, god)
	faith_change(religion, /proc/faith_god_head_note, god)
	faith_god_tell(god, "[real_name], head of [religion], seeks you at an altar. Divine Patron > Faiths > Take up a faith.")
	to_chat(src, SPAN_NOTICE("You lay your faith before your god and wait for an answer."))
	return TRUE

// Divine Patron > Faiths > Set requirements: a draft until Publish.
/client/proc/faith_god_edit_rules(claim)
	var/list/L = faith_god_rules_load(TRUE)
	var/list/row = islist(L[claim]) ? L[claim] : list("rules" = list(), "commandments" = list())
	var/list/draft = row["rules"] ? row["rules"].Copy() : list()
	var/list/commandments = row["commandments"] ? row["commandments"].Copy() : list()
	var/list/catalogue = faith_god_catalogue()
	while (TRUE)
		var/weight = 0
		for (var/id in draft)
			weight += catalogue[id]["weight"]
		var/list/menu = list()
		for (var/id in catalogue)
			var/list/rule = catalogue[id]
			menu["[id in draft ? "\[x\]" : "\[ \]"] [rule["kind"]]: [faith_god_rule_text(id, draft[id])] (weight [rule["weight"]])"] = id
		menu["Commandments (flavour, weight 0): [commandments.len]"] = "commandments"
		menu["Preview: which faiths would fall short"] = "preview"
		menu["Publish"] = "publish"
		var/pick = player_input(src, "Requirements for [divine_label_for(claim)]: [draft.len] of [FAITH_GOD_RULES_MAX] rules, strictness weight [weight]. A draft until you publish.", "Set requirements", null, "anything", menu, TRUE)
		var/id = menu[pick]
		if (!id || divine_claim_of(src) != claim)
			return
		if (id == "publish")
			break
		if (id == "preview")
			var/list/lines = list()
			for (var/name in faith_god_faiths(claim))
				var/list/missing = faith_god_missing(name, claim, draft)
				if (missing.len)
					lines += "[name]: [english_list(missing)]"
			to_chat(src, SPAN_NOTICE(lines.len ? "These faiths would get [FAITH_GOD_GRACE_DAYS] days of grace: [jointext(lines, "; ")]" : "Every faith that worships you would still comply."))
			continue
		if (id == "commandments")
			var/line = sanitize(player_input(src, "Add a commandment (shown in holy books, never checked). Leave empty to clear them all.", "Commandments", null, "text", null, TRUE), 200)
			if (!line)
				commandments = list()
			else if (commandments.len < FAITH_GOD_COMMANDMENTS_MAX)
				commandments += line
			continue
		var/list/rule = catalogue[id]
		if (id in draft)
			draft -= id
			continue
		if (draft.len >= FAITH_GOD_RULES_MAX)
			to_chat(src, SPAN_WARNING("At most [FAITH_GOD_RULES_MAX] rules can be active."))
			continue
		var/list/values = list()
		if (islist(rule["choices"]))
			while (TRUE)
				var/list/choices = list()
				for (var/value in rule["choices"])
					if (!(value in values))
						choices += value
				choices += "Done"
				var/value = player_input(src, "[rule["text"]]: [values.len ? english_list(values) : "nothing yet"]. Pick one, then Done.", "Set requirements", null, "anything", choices, TRUE)
				if (!value || value == "Done")
					break
				values += value
				if (rule["one"])
					break
			if (!values.len)
				continue
		draft[id] = values
	var/list/since = god_rules_since(row, draft) // god_might.dm
	var/list/clean = faith_god_clean(list("rules" = draft, "commandments" = commandments, "published" = world.realtime, "since" = since))
	if (!check_rights(R_ADMIN) || divine_claim_of(src) != claim)
		return
	L = faith_god_rules_load(TRUE)
	if (clean["rules"].len || clean["commandments"].len)
		L[claim] = clean
	else
		L -= claim
	faith_god_rules_save()
	log_admin("[key_name(src)] as [claim] published requirements: [json_encode(clean["rules"])].")
	var/list/short = list()
	for (var/name in faith_god_faiths(claim))
		var/list/missing = faith_god_check(name)
		if (missing.len)
			short += name
	to_chat(src, SPAN_NOTICE("Requirements published.[short.len ? " Out of compliance, with [FAITH_GOD_GRACE_DAYS] days of grace: [english_list(short)]." : ""]"))

// Divine Patron > Faiths > Rank policy: per rank, which abilities start free
// or ask, and which are taught when a follower reaches the rank.
/client/proc/faith_god_edit_rank_policy(claim)
	var/rank = player_input(src, "Policy for which rank of your faiths?", "Rank policy", null, "anything", list("head", "clergy", "novice", "member"), TRUE)
	if (!rank || divine_claim_of(src) != claim)
		return
	var/list/row = divine_policy_of(claim, "rank:[rank]")
	var/list/modes = row && islist(row["modes"]) ? row["modes"].Copy() : list()
	var/list/teach = row && islist(row["teach"]) ? row["teach"].Copy() : list()
	while (TRUE)
		var/list/options = list()
		for (var/spell in divine_invocation_names)
			if (magic_repo_rite_spell(spell) || spell == "omen")
				continue
			options["[divine_invocation_names[spell]]: [modes[spell] == "ask" ? "needs approval" : "free"][spell in teach ? ", taught on reaching the rank" : ""]"] = spell
		options["Save"] = "save"
		var/picked = player_input(src, "Rank [rank]: pick an invocation to change it.", "Rank policy", null, "anything", options, TRUE)
		var/spell = options[picked]
		if (!spell || divine_claim_of(src) != claim)
			return
		if (spell == "save")
			break
		var/how = player_input(src, "[divine_invocation_names[spell]] for [rank]:", "Rank policy", null, "anything", list("Free, not taught", "Free, taught on reaching the rank", "Needs approval, not taught", "Needs approval, taught on reaching the rank"), TRUE)
		if (!how)
			continue
		if (findtext(how, "Needs approval"))
			modes[spell] = "ask"
		else
			modes -= spell
		if (findtext(how, "taught on"))
			teach |= spell
		else
			teach -= spell
	var/list/L = divine_permissions_load(TRUE)
	if (!islist(L[claim]))
		L[claim] = list()
	var/list/old = L[claim]["rank:[rank]"]
	L[claim]["rank:[rank]"] = list("modes" = modes, "teach" = teach, "who" = "grants", "since" = world.realtime, "version" = (islist(old) ? old["version"] : 0) + 1)
	divine_permissions_save()
	to_chat(src, SPAN_NOTICE("Rank policy saved for [rank]."))
	log_admin("[key_name(src)] as [claim] set the [rank] rank policy: ask [json_encode(modes)], teach [json_encode(teach)].")

#undef FAITH_GOD_RULES_FILE
#undef FAITH_GOD_RULES_MAX
#undef FAITH_GOD_COMMANDMENTS_MAX
#undef FAITH_GOD_DAY
#undef FAITH_GOD_GRACE_DAYS
