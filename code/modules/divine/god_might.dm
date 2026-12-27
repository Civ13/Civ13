// ============================================================
// A god's might and strictness (clergy rebuild, PR 7).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Might is one multiplier per god from its worshippers. Active followers are
// initiated, verified, whitelisted followers who played 5 hours in the last 7
// days and share no account, computer or address with another counted
// follower; a god's own characters, dormant followers and renounced followers
// never count. Active faiths are faiths the god has taken up with 3 active
// members who attended worship in the last 7 days. Martyrs add 2 each for 30
// days (at most 6).
//   score = followers + 3 x faiths (at most 5) + martyrs
//   might = 1 + 0.25 x log2(1 + score / 4), at most 1.75
// Strictness: each requirement weighs 1 to 3 and counts by the share of the
// god's active followers who kept it over the last 7 days, and only once it
// has been in force for the 3 days of grace. The total multiplies might by
// 1 + 0.04 x strictness, at most 1.4. A god with no active followers gets 1.
//
// Each region writes its own counts per god into the shared divine_might.json
// once an hour, keyed by region and stamped with the time; every region sums
// the fresh entries (under a day old), counting each account once.
// magic_god_power(x, god) scales what a god gives (invocations, blessings,
// imbued charges and charge fed to its repositories) beside the land's era.
// Costs are never divided by might. Taboo powers ignore it.
//
// Follower conduct (the "follower" requirements) is sampled on the character
// every 10 minutes while they play, and recorded by day for 8 days. It travels
// with them between regions in the divine block.
// ============================================================

#define GOD_MIGHT_FILE "data/divine_might.json"
#define GOD_MIGHT_DAY 864000
#define GOD_MIGHT_HOUR 36000
#define GOD_MIGHT_SAMPLE 6000               // 10 minutes
#define GOD_MIGHT_ACTIVE_MINUTES 300        // 5 hours in 7 days
#define GOD_MIGHT_FAITH_MEMBERS 3
#define GOD_MIGHT_CAP 1.75
#define GOD_MIGHT_STRICT_CAP 1.4
#define GOD_MIGHT_MARTYR_DAYS 30
#define GOD_MIGHT_DAYS_KEPT 8
#define GOD_MIGHT_GRACE_DAYS 3               // as FAITH_GOD_GRACE_DAYS (faith_gods.dm)

// god -> list("regions" = region -> list("at", "followers" = key -> row, "faiths" = names), "martyrs" = account -> at)
var/global/list/god_might_data = null
var/global/god_might_read_at = 0          // world.realtime of the last read and write
var/global/list/god_might_cache = null    // god -> list("might", "followers", "faiths", "strictness", "score")

/mob/living/human
	var/list/faith_days = null            // saved: day number -> list("min", "worship", "broke" = list(rule ids)); travels
	var/faith_link_cid = null             // saved: hashed computer id last seen playing, for the alt guard
	var/faith_link_ip = null              // saved: hashed address last seen playing
	var/tmp/faith_next_sample = 0

// ---- Follower requirements ----------------------------------------------------------

// Added to faith_god_catalogue() (faith_gods.dm). Scope "follower": counted by
// compliance, never deciding association.
/proc/god_conduct_catalogue()
	return list(
		"worship_weekly" = list("kind" = "Devotion", "text" = "Attend worship each week at least", "weight" = 1, "scope" = "follower", "choices" = list("once", "twice", "three times"), "one" = TRUE),
		"carry_talisman" = list("kind" = "Dress", "text" = "Carry the faith's talisman", "weight" = 1, "scope" = "follower"),
		"cover_head" = list("kind" = "Dress", "text" = "Keep the head covered", "weight" = 1, "scope" = "follower"),
		"abstain" = list("kind" = "Diet", "text" = "Never eat", "weight" = 2, "scope" = "follower", "choices" = list("meat", "fish"), "many" = TRUE),
		"no_taboo" = list("kind" = "Conduct", "text" = "Commit no taboo acts", "weight" = 3, "scope" = "follower"),
		"no_harm_member" = list("kind" = "Conduct", "text" = "Never harm a fellow member", "weight" = 3, "scope" = "follower"),
	)

// A rule's weight, by its blanks where they matter.
/proc/god_rule_weight(id, list/values)
	var/list/rule = faith_god_catalogue()[id]
	if (!rule)
		return 0
	if (id == "worship_weekly" && islist(values) && values.len && values[1] != "once")
		return 2
	if (id == "stolen_power")
		return repo_theft_weight(values) // repository_theft.dm
	return rule["weight"]

// When each rule of a new draft starts counting: an unchanged or loosened rule
// keeps its old start, a new or tightened one starts now (after its grace).
/proc/god_rules_since(list/old_row, list/draft)
	. = list()
	var/list/old_rules = islist(old_row) && islist(old_row["rules"]) ? old_row["rules"] : list()
	var/list/old_since = islist(old_row) && islist(old_row["since"]) ? old_row["since"] : list()
	for (var/id in draft)
		var/started = isnum(old_since[id]) ? old_since[id] : (islist(old_row) && isnum(old_row["published"]) ? old_row["published"] : world.realtime)
		if (!(id in old_rules) || god_rule_tighter(id, old_rules[id], draft[id]))
			started = world.realtime
		.[id] = started

/proc/god_rule_tighter(id, list/before, list/after)
	if (id == "worship_weekly")
		return god_worship_needed(after) > god_worship_needed(before)
	var/list/rule = faith_god_catalogue()[id]
	if (!rule || !islist(rule["choices"]))
		return FALSE
	if (id == "abstain") // more banned foods is stricter
		return length(after - before) > 0
	return length(before - after) > 0 // fewer allowed choices is stricter

/proc/god_worship_needed(list/values)
	if (!islist(values) || !values.len)
		return 1
	switch (values[1])
		if ("twice")
			return 2
		if ("three times")
			return 3
	return 1

// ---- Days on the character -----------------------------------------------------------

/proc/god_might_today()
	return round(world.realtime / GOD_MIGHT_DAY)

/mob/living/human/proc/faith_day(day = null)
	if (isnull(day))
		day = god_might_today()
	if (!islist(faith_days))
		faith_days = list()
	var/key = "[day]"
	if (!islist(faith_days[key]))
		faith_days[key] = list("min" = 0, "worship" = 0)
		for (var/old in faith_days.Copy())
			if (text2num(old) <= day - GOD_MIGHT_DAYS_KEPT)
				faith_days -= old
	return faith_days[key]

// The day records as they travel (region_travel_faith.dm), or null.
/proc/god_might_days_clean(list/days)
	if (!islist(days))
		return null
	. = list()
	var/list/catalogue = faith_god_catalogue()
	var/today = god_might_today()
	for (var/key in days)
		var/list/D = days[key]
		var/day = istext(key) ? text2num(key) : null
		if (!isnum(day) || day <= today - GOD_MIGHT_DAYS_KEPT || day > today + 1 || !islist(D) || length(.) >= GOD_MIGHT_DAYS_KEPT + 1)
			continue
		var/list/row = list("min" = isnum(D["min"]) ? clamp(round(D["min"]), 0, 1440) : 0, "worship" = isnum(D["worship"]) ? clamp(round(D["worship"]), 0, 100) : 0)
		if (isnum(D["draws"]) && D["draws"] > 0)
			row["draws"] = clamp(round(D["draws"]), 0, 100) // repository_theft.dm
		if (islist(D["broke"]))
			var/list/broke = list()
			for (var/id in D["broke"])
				if (istext(id) && catalogue[id])
					broke |= id
			if (broke.len)
				row["broke"] = broke
		.["[day]"] = row
	if (!length(.))
		return null

/mob/living/human/proc/faith_days_sum(field, days = 7)
	. = 0
	var/today = god_might_today()
	for (var/key in faith_days)
		var/list/D = faith_days[key]
		if (islist(D) && isnum(D[field]) && text2num(key) > today - days)
			. += D[field]

/mob/living/human/proc/faith_broke_within(id, days = 7)
	var/today = god_might_today()
	for (var/key in faith_days)
		var/list/D = faith_days[key]
		if (islist(D) && islist(D["broke"]) && (id in D["broke"]) && text2num(key) > today - days)
			return TRUE
	return FALSE

/mob/living/human/proc/faith_break(id)
	var/list/D = faith_day()
	if (!islist(D["broke"]))
		D["broke"] = list()
	D["broke"] |= id

// The god's follower rules this character lives under, or null.
/mob/living/human/proc/god_conduct_rules()
	var/god = divine_book_key(divine_patron)
	if (!god || faith_god_dormant())
		return null
	return faith_god_rules_of(god)

// Called from faith_hold_worship's hidden hook (faith_altars.dm).
/mob/living/human/proc/faith_note_worship()
	var/list/D = faith_day()
	D["worship"] = (D["worship"] || 0) + 1

// calories.dm, each life tick: samples play time and dress every 10 minutes.
/mob/living/human/proc/god_conduct_tick()
	if (!divine_patron || !client || world.time < faith_next_sample)
		return
	faith_next_sample = world.time + GOD_MIGHT_SAMPLE
	if (stat != CONSCIOUS || sleeping || inducedSSD || client.inactivity > GOD_MIGHT_SAMPLE)
		return
	var/list/D = faith_day()
	D["min"] = (D["min"] || 0) + GOD_MIGHT_SAMPLE / 600
	faith_link_cid = md5("civ13-might|[client.computer_id]")
	faith_link_ip = md5("civ13-might|[client.address]")
	god_flock_note() // divine_portents.dm
	var/list/rules = god_conduct_rules()
	if (!rules)
		return
	if (("carry_talisman" in rules) && !god_conduct_has_talisman())
		faith_break("carry_talisman")
	if (("cover_head" in rules) && !head)
		faith_break("cover_head")

/mob/living/human/proc/god_conduct_has_talisman()
	for (var/obj/item/clothing/accessory/armband/talisman/T in GetAllContents(3))
		if (T.religion == religion)
			return TRUE
	return FALSE

// taboo_hooks.dm: a bite of food.
/mob/living/human/proc/god_conduct_eat(obj/item/F)
	var/list/rules = god_conduct_rules()
	if (!rules || !("abstain" in rules))
		return
	var/list/banned = rules["abstain"]
	var/list/shares = diet_lineage_shares(F.reagents)
	var/meat = istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat) || (shares["meat"] || 0) + (shares["canned meat"] || 0) >= 0.2
	var/fish = (shares["fish"] || 0) + (shares["salmon"] || 0) >= 0.2
	if ((meat && ("meat" in banned)) || (fish && ("fish" in banned)))
		faith_break("abstain")

// round_facts.dm: a human hurt another.
/proc/god_conduct_hit(mob/living/human/victim, mob/living/human/attacker)
	if (!istype(victim) || !istype(attacker) || victim == attacker || !attacker.divine_patron)
		return
	if (!istext(victim.religion) || victim.religion == "none" || victim.religion != attacker.religion)
		return
	var/list/rules = attacker.god_conduct_rules()
	if (rules && ("no_harm_member" in rules))
		attacker.faith_break("no_harm_member")

// Whether this follower kept a requirement over the last 7 days.
/mob/living/human/proc/god_kept(id, list/values, list/rule)
	if (rule["scope"] == "faith")
		var/list/F = faith_get(religion)
		return !F || !islist(F["missing"]) || !(faith_god_rule_text(id, values) in F["missing"])
	switch (id)
		if ("worship_weekly")
			return faith_days_sum("worship") >= god_worship_needed(values)
		if ("no_taboo")
			return !taboo_last_act_at || world.realtime - taboo_last_act_at >= 7 * GOD_MIGHT_DAY
		if ("stolen_power")
			return repo_theft_kept(values) // repository_theft.dm
	return !faith_broke_within(id)

// ---- Counting in this region --------------------------------------------------------

/mob/living/human/proc/god_might_active()
	if (!divine_patron || faith_god_dormant() || arcane_renounced || divine_is_own_god())
		return FALSE
	var/key = magic_key()
	if (!account_file_account_valid(key) || !magic_key_allowed(key) || !verified_discord_id(key))
		return FALSE
	return faith_days_sum("min") >= GOD_MIGHT_ACTIVE_MINUTES

// god -> list("at", "followers" = key -> list("c", "i", "faith", "worship", "kept"), "faiths" = list()) for this world.
/proc/god_might_count_here()
	. = list()
	var/list/catalogue = faith_god_catalogue()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !H.god_might_active())
			continue
		var/god = divine_book_key(H.divine_patron)
		var/list/G = .[god]
		if (!G)
			G = list("at" = world.realtime, "followers" = list(), "faiths" = list())
			.[god] = G
		var/list/kept = list()
		var/list/rules = faith_god_rules_of(god)
		for (var/id in rules)
			if (catalogue[id] && H.god_kept(id, rules[id], catalogue[id]))
				kept += id
		var/faith = (istext(H.religion) && faith_god_of(H.religion) == god) ? H.religion : null
		var/list/row = list("c" = H.faith_link_cid, "i" = H.faith_link_ip, "faith" = faith, "worship" = H.faith_days_sum("worship"), "kept" = kept, "draws" = H.faith_days_sum("draws"))
		if (faith && faith_step_on(faith_get(faith), H.ckey))
			row["out"] = 1 // faith_sanctity.dm: the excommunicated stop counting towards strictness
		G["followers"][H.magic_key()] = row

// ---- The shared file ---------------------------------------------------------------

/proc/god_might_path()
	return account_shared_whole_file("divine_might.json", GOD_MIGHT_FILE)

/proc/god_might_read()
	var/path = god_might_path()
	if (!fexists(path))
		return list()
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	return islist(raw) ? raw : null // null: torn, never saved over

// Writes this region's counts and re-reads everyone's; once an hour.
/proc/god_might_refresh(force = FALSE)
	if (!force && islist(god_might_cache) && world.realtime - god_might_read_at < GOD_MIGHT_HOUR)
		return
	god_might_read_at = world.realtime
	var/list/L = god_might_read()
	if (!islist(L))
		return
	var/region = magic_region_here() || "here"
	var/list/here = god_might_count_here()
	for (var/god in L)
		var/list/G = L[god]
		if (islist(G) && islist(G["regions"]))
			G["regions"] -= region
	for (var/god in here)
		if (!islist(L[god]))
			L[god] = list()
		var/list/G = L[god]
		if (!islist(G["regions"]))
			G["regions"] = list()
		G["regions"][region] = here[god]
	god_might_prune(L)
	god_might_data = L
	god_might_cache = list()
	god_ledger_snapshot_all(L) // god_ledger.dm: today's history, once a day
	account_whole_file_save(god_might_path(), json_encode(L))
	god_might_cache = list()

// Drops stale region entries and old martyrs.
/proc/god_might_prune(list/L)
	for (var/god in L.Copy())
		var/list/G = L[god]
		if (!istext(god) || !islist(G))
			L -= god
			continue
		if (islist(G["regions"]))
			for (var/region in G["regions"].Copy())
				var/list/R = G["regions"][region]
				if (!islist(R) || !isnum(R["at"]) || world.realtime - R["at"] >= GOD_MIGHT_DAY)
					G["regions"] -= region
		if (islist(G["martyrs"]))
			for (var/account in G["martyrs"].Copy())
				var/at = G["martyrs"][account]
				if (!isnum(at) || world.realtime - at >= GOD_MIGHT_MARTYR_DAYS * GOD_MIGHT_DAY)
					G["martyrs"] -= account
		var/seized = god_seized_prune(G) // repository_theft.dm
		god_ledger_history_prune(G) // god_ledger.dm
		if (!length(G["regions"]) && !length(G["martyrs"]) && !seized)
			L -= god

// The ritual offering plan: a willing martyr adds to their god's might for 30
// days, once per account per god in that time.
/proc/god_might_martyr(god, account)
	if (!istext(god) || !account_file_account_valid(account))
		return FALSE
	var/list/L = god_might_read()
	if (!islist(L))
		return FALSE
	if (!islist(L[god]))
		L[god] = list()
	var/list/G = L[god]
	if (!islist(G["martyrs"]))
		G["martyrs"] = list()
	if (isnum(G["martyrs"][account]) && world.realtime - G["martyrs"][account] < GOD_MIGHT_MARTYR_DAYS * GOD_MIGHT_DAY)
		return FALSE
	G["martyrs"][account] = world.realtime
	god_might_prune(L)
	god_might_data = L
	god_might_cache = list()
	return account_whole_file_save(god_might_path(), json_encode(L))

// ---- Might ---------------------------------------------------------------------------

// Everything known about a god's worshippers, counted across regions.
/proc/god_might_of(god)
	god_might_refresh()
	if (!islist(god_might_cache))
		god_might_cache = list()
	if (islist(god_might_cache[god]))
		return god_might_cache[god]
	var/list/G = islist(god_might_data) ? god_might_data[god] : null
	var/list/followers = list()
	var/list/seen_c = list()
	var/list/seen_i = list()
	var/list/members = list() // faith -> active members who attended worship
	if (islist(G) && islist(G["regions"]))
		for (var/region in G["regions"])
			var/list/R = G["regions"][region]
			if (!islist(R) || !islist(R["followers"]) || !isnum(R["at"]) || world.realtime - R["at"] >= GOD_MIGHT_DAY)
				continue
			for (var/key in R["followers"])
				var/list/row = R["followers"][key]
				if (!islist(row) || followers[key])
					continue
				if ((row["c"] && (row["c"] in seen_c)) || (row["i"] && (row["i"] in seen_i)))
					continue // one follower per computer and address
				followers[key] = row
				if (row["c"])
					seen_c += row["c"]
				if (row["i"])
					seen_i += row["i"]
				if (istext(row["faith"]) && isnum(row["worship"]) && row["worship"] > 0)
					members[row["faith"]] = (members[row["faith"]] || 0) + 1
	var/list/active_faiths = list()
	for (var/name in members)
		if (members[name] >= GOD_MIGHT_FAITH_MEMBERS && faith_god_of(name) == god)
			var/list/F = faith_get(name)
			// Schism anti-farm hold: daughter faiths wait 14 days (or 5 active members) for an extra faith slot.
			if (islist(F) && isnum(F["schism_at"]) && world.realtime - F["schism_at"] < 14 * GOD_MIGHT_DAY && members[name] < 5)
				continue
			active_faiths += name
	var/faiths = active_faiths.len
	var/martyrs = islist(G) && islist(G["martyrs"]) ? G["martyrs"].len : 0
	var/houses = 0 // faith_houses.dm: active faiths only, capped at 3 per faith and 12 total
	for (var/name in active_faiths)
		houses += min(3, max(0, faith_house_grade(name)))
	houses = min(12, houses)
	var/score = followers.len + 3 * min(5, faiths) + min(6, 2 * martyrs) + houses + divine_war_might_bonus(god) // divine_holy_war.dm
	var/might = min(GOD_MIGHT_CAP, 1 + 0.25 * log(2, 1 + score / 6))
	var/strictness = god_strictness(god, followers)
	var/strict_mult = followers.len ? min(GOD_MIGHT_STRICT_CAP, 1 + 0.04 * strictness) : 1
	. = list("might" = round(might * strict_mult, 0.01), "base" = round(might, 0.01), "followers" = followers.len, "faiths" = faiths, "martyrs" = martyrs, "score" = score, "strictness" = round(strictness, 0.1), "strict_mult" = round(strict_mult, 0.01))
	.["rows"] = followers // god_ledger.dm: counted rows, never names
	.["members"] = members
	god_might_seized_apply(god, .) // repository_theft.dm
	god_might_cache[god] = .

// The sum of rule weights, each counted by the share of active followers who
// kept it, and only once it has been in force for the grace.
/proc/god_strictness(god, list/followers)
	. = 0
	if (!islist(followers) || !followers.len)
		return
	var/list/L = faith_god_rules_load()
	var/list/row = L[god]
	if (!islist(row) || !islist(row["rules"]))
		return
	var/list/since = islist(row["since"]) ? row["since"] : list()
	var/list/counted = list()
	for (var/key in followers)
		var/list/F = followers[key]
		if (islist(F) && !F["out"])
			// 7-day membership floor before broken rules reduce strictness (blocks saboteur infiltration).
			if (isnum(F["joined_at"]) && world.realtime - F["joined_at"] < 7 * GOD_MIGHT_DAY)
				continue
			counted[key] = F
	followers = counted
	if (!followers.len)
		return
	for (var/id in row["rules"])
		var/started = isnum(since[id]) ? since[id] : row["published"]
		if (!isnum(started) || world.realtime - started < GOD_MIGHT_GRACE_DAYS * GOD_MIGHT_DAY)
			continue
		var/kept = 0
		for (var/key in followers)
			var/list/F = followers[key]
			if (islist(F["kept"]) && (id in F["kept"]))
				kept++
		. += god_rule_weight(id, row["rules"][id]) * kept / followers.len

/proc/magic_god_might(god)
	if (!istext(god))
		return 1
	var/list/M = god_might_of(god)
	return isnum(M["might"]) ? M["might"] : 1

// Strength or duration of something a god gives, in this land.
// Hard global cap: era_power * might <= 2.0x to prevent Stone Age snowballing.
/proc/magic_god_power(amount, god)
	if (!isnum(amount))
		return amount
	var/mult = min(2.0, magic_era_mult() * magic_god_might(god))
	return amount * mult

// Sources of repository charge that are a god's gift (ward_refill, repository.dm).
/proc/god_might_feeds(source)
	return source in list("offering", "devotion", "rite", "worship")

// A follower's own god-given effects rise by 2% per 50 faith points (faith_houses.dm), up to 10%.
/mob/living/human/proc/faith_points_gift_mult()
	return 1 + min(0.1, 0.02 * round(faith_points_now() / 50))

// The line on Divine Patron > Faiths.
/proc/god_might_line(god)
	var/list/M = god_might_of(god)
	var/seized = god_seized_line(god) // repository_theft.dm
	return "Might [M["might"]]x: [M["followers"]] active follower\s, [M["faiths"]] active faith\s[M["martyrs"] ? ", [M["martyrs"]] martyr\s" : ""]; strictness [M["strictness"]] ([M["strict_mult"]]x)[seized ? "; [seized]" : ""]."

// Rule texts with the share of active followers who kept each, no names.
/proc/god_compliance_lines(god)
	. = list()
	var/list/followers = list()
	var/list/G = islist(god_might_data) ? god_might_data[god] : null
	if (islist(G) && islist(G["regions"]))
		for (var/region in G["regions"])
			var/list/R = G["regions"][region]
			if (islist(R) && islist(R["followers"]))
				for (var/key in R["followers"])
					followers[key] = R["followers"][key]
	var/list/rules = faith_god_rules_of(god)
	for (var/id in rules)
		var/kept = 0
		for (var/key in followers)
			var/list/F = followers[key]
			if (islist(F["kept"]) && (id in F["kept"]))
				kept++
		. += "[faith_god_rule_text(id, rules[id])] (weight [god_rule_weight(id, rules[id])]): kept by [followers.len ? round(100 * kept / followers.len) : 0]%"

#undef GOD_MIGHT_FILE
#undef GOD_MIGHT_DAY
#undef GOD_MIGHT_HOUR
#undef GOD_MIGHT_SAMPLE
#undef GOD_MIGHT_ACTIVE_MINUTES
#undef GOD_MIGHT_FAITH_MEMBERS
#undef GOD_MIGHT_CAP
#undef GOD_MIGHT_STRICT_CAP
#undef GOD_MIGHT_MARTYR_DAYS
#undef GOD_MIGHT_DAYS_KEPT
#undef GOD_MIGHT_GRACE_DAYS
