// ============================================================
// The pantheon (staff-played gods plan, PR 1). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// A god is its own record here, not only one admin's stand-in name
// (identity.dm keeps which staff member plays which god). The record holds
// what the god is: up to three domains, an ethos, a sigil and a colour, its
// standing with every other god, and whether it is active, asleep or fallen.
//
// - Asleep: nobody has acted as the god for GOD_BALANCE "sleep_days" (30).
//   Grants and faiths keep working; the later god PRs refuse new favours,
//   trials and avatars while it sleeps. Followers who wake from a night's
//   rest are told, at most once a day, that their god is silent. The god
//   wakes the moment its player acts as it.
// - Fallen: retired by its player or by staff with permission rights. Its
//   faiths fall away after the usual grace (faith_gods.dm) and its followers'
//   god-given gifts go dormant, keeping what they know, as with Renounce.
//
// Relations are kept per pair: allied and feud need both gods, rival needs
// one, and either god may step back to neutral (a feud a holy war set lasts
// until it ends). Everything a god does that matters goes in the divine log
// (divine_log_add), which every staff member can read in Divine Patron >
// Pantheon. Numbers and kill switches live in config/god_balance.json.
//
// Saved in shared files beside the divine names (account_files.dm), so every
// region sees the same gods. Nothing here is saved with the world.
// ============================================================

#define PANTHEON_FILE "data/pantheon.json"
#define DIVINE_LOG_FILE "data/divine_log.json"
#define PANTHEON_DAY 864000 // deciseconds of world.realtime in a day
#define PANTHEON_MAX_DOMAINS 3

var/global/list/pantheon_data = null     // the shared pantheon file, loaded on first use
var/global/list/divine_log_data = null   // the shared divine log, loaded on first use
var/global/list/god_balance_cache = null // config/god_balance.json

/mob/living/human
	var/tmp/pantheon_silence_told = 0 // world.realtime of the last "your god is silent" dream

// ---- Balance file --------------------------------------------------------------

/proc/god_balance(key)
	if (!islist(god_balance_cache))
		god_balance_cache = list()
		if (fexists("config/god_balance.json"))
			try
				var/list/L = json_decode(file2text("config/god_balance.json"))
				if (islist(L))
					god_balance_cache = L
			catch(var/exception/e)
				log_debug("god_balance.json ignored: [e]")
	return god_balance_cache[key]

/proc/god_balance_num(key, fallback)
	var/v = god_balance(key)
	return isnum(v) ? v : fallback

// Kill switch per feature ("voice", "favour", "avatar", "trials", "holy_war").
// Missing from the file means switched off.
/proc/god_feature_enabled(feature)
	var/list/F = god_balance("enabled")
	return islist(F) && F[feature] == TRUE

// ---- Fixed lists -----------------------------------------------------------------

/proc/pantheon_domains()
	var/static/list/domains
	if(!domains)
		domains = list("sea", "war", "harvest", "death", "craft", "wisdom", "wilds", "sky", "fire", "love", "trickery", "law", "night", "sun", "healing", "trade", "storms", "earth")
	return domains

/proc/pantheon_ethos_list()
	var/static/list/ethos
	if(!ethos)
		ethos = list("benevolent", "balanced", "malign")
	return ethos

// Colour name -> hex, so no god's colour ever carries markup.
/proc/pantheon_colours()
	var/static/list/colours
	if(!colours)
		colours = list("gold" = "#d4a017", "silver" = "#b8c4cc", "crimson" = "#b22234", "azure" = "#3b7dd8", "emerald" = "#2e8b57", "violet" = "#8a4fbf", "amber" = "#e08d1b", "ash" = "#8c8c8c", "ivory" = "#e8e2c8", "obsidian" = "#3a3340", "sea green" = "#3aa39a", "rose" = "#d4708c")
	return colours

/proc/pantheon_sigils()
	var/static/list/sigils
	if(!sigils)
		sigils = list("sun", "moon", "star", "eye", "hand", "flame", "wave", "tree", "skull", "crown", "spiral", "serpent", "hammer", "wheel", "feather", "key")
	return sigils

/proc/pantheon_relation_states()
	var/static/list/states
	if(!states)
		states = list("allied", "neutral", "rival", "feud")
	return states

// ---- The shared file -------------------------------------------------------------

/proc/pantheon_path()
	var/static/path = null
	if (!path || world.time < 10)
		path = account_shared_whole_file("pantheon.json", PANTHEON_FILE)
	return path

/proc/pantheon_load(fresh = FALSE)
	var/path = pantheon_path()
	if (islist(pantheon_data) && !account_whole_file_stale(path, fresh))
		return pantheon_data
	pantheon_data = list("gods" = list(), "relations" = list())
	if (!fexists(path))
		return pantheon_data
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return pantheon_data
	var/list/gods = pantheon_data["gods"]
	if (islist(raw["gods"]))
		for (var/key in raw["gods"])
			var/list/row = pantheon_clean_god(key, raw["gods"][key])
			if (row)
				gods[divine_book_key(key)] = row
	var/list/rel = pantheon_data["relations"]
	if (islist(raw["relations"]))
		for (var/pair in raw["relations"])
			var/list/row = pantheon_clean_relation(pair, raw["relations"][pair])
			if (row)
				rel[pair] = row
	var/list/wars = divine_wars_clean(raw["wars"]) // divine_holy_war.dm
	if (wars)
		pantheon_data["wars"] = wars
	var/list/council = divine_council_clean(raw["council"]) // divine_council.dm
	if (council)
		pantheon_data["council"] = council
	return pantheon_data

/proc/pantheon_save()
	var/list/L = islist(pantheon_data) ? pantheon_data : pantheon_load()
	return account_whole_file_save(pantheon_path(), json_encode(L))

/proc/pantheon_clean_god(key, list/row)
	if (!istext(key) || !islist(row))
		return null
	var/name = divine_clean_name(row["name"], 40)
	if (!name)
		return null
	. = list("name" = name)
	var/list/domains = list()
	if (islist(row["domains"]))
		for (var/d in row["domains"])
			if ((d in pantheon_domains()) && !(d in domains) && domains.len < (istext(row["patron"]) ? 1 : PANTHEON_MAX_DOMAINS))
				domains += d
	.["domains"] = domains
	.["ethos"] = (row["ethos"] in pantheon_ethos_list()) ? row["ethos"] : "balanced"
	if (row["sigil"] in pantheon_sigils())
		.["sigil"] = row["sigil"]
	if (row["colour"] in pantheon_colours())
		.["colour"] = row["colour"]
	if (row["alerts"] in list("followers", "all"))
		.["alerts"] = row["alerts"]
	var/list/saints = divine_saints_clean(row["saints"]) // divine_saints.dm
	if (saints)
		.["saints"] = saints
	var/list/look = divine_look_clean(row["look"]) // divine_avatar_look.dm
	if (look)
		.["look"] = look
	if (islist(row["daily"]))
		var/list/daily = list()
		for (var/kind in row["daily"])
			var/list/used = row["daily"][kind]
			if (istext(kind) && islist(used) && isnum(used["day"]) && isnum(used["n"]))
				daily[kind] = list("day" = used["day"], "n" = used["n"])
		if (daily.len)
			.["daily"] = daily
	.["status"] = row["status"] == "fallen" ? "fallen" : "active"
	var/list/blessings = divine_blessings_clean(row["blessings"]) // divine_domains.dm
	if (blessings)
		.["blessings"] = blessings
	var/list/trials = divine_trials_clean(row["trials"]) // divine_trials.dm
	if (trials)
		.["trials"] = trials
	if (istext(row["patron"])) // divine_rising.dm: a minor god
		.["patron"] = row["patron"]
	var/list/rising = divine_rising_clean(row["rising"])
	if (rising)
		.["rising"] = rising
	var/list/pledges = divine_pledges_clean(row["pledges"]) // divine_alliances.dm
	if (pledges)
		.["pledges"] = pledges
	var/list/joint_asks = divine_joint_clean(row["joint_asks"])
	if (joint_asks)
		.["joint_asks"] = joint_asks
	var/list/relics = divine_relics_clean(row["relics"]) // divine_relics.dm
	if (relics)
		.["relics"] = relics
	var/list/dreams = divine_dreams_clean(row["dreams"]) // divine_portents.dm
	if (dreams)
		.["dreams"] = dreams
	var/list/prophecies = divine_prophecies_clean(row["prophecies"])
	if (prophecies)
		.["prophecies"] = prophecies
	var/list/flock = god_flock_clean(row["flock"])
	if (flock)
		.["flock"] = flock
	var/list/champion = divine_champion_clean(row["champion"]) // divine_trials.dm
	if (champion)
		.["champion"] = champion
	for (var/field in list("last_played", "fell_at", "since", "domains_at", "avatar_barred", "war_ended", "war_bonus_until"))
		if (isnum(row[field]))
			.[field] = row[field]
	if (istext(row["player"]))
		.["player"] = ckey(row["player"])

/proc/pantheon_clean_relation(pair, list/row)
	if (!istext(pair) || !islist(row) || !findtext(pair, "|") || !(row["state"] in pantheon_relation_states()))
		return null
	. = list("state" = row["state"])
	if (isnum(row["until"]))
		.["until"] = row["until"]
	if (istext(row["by"]))
		.["by"] = row["by"]
	if (islist(row["wants"]))
		var/list/wants = list()
		for (var/god in row["wants"])
			if (istext(god) && (row["wants"][god] in list("allied", "feud")))
				wants[god] = row["wants"][god]
		if (wants.len)
			.["wants"] = wants
	if (.["state"] == "neutral" && !.["wants"])
		return null

// Every god the divine names know gets a record the first time it is read,
// so existing gods carry over with their names, followers and faiths.
/proc/pantheon_god(god, create = TRUE)
	var/key = divine_book_key(god)
	if (!key)
		return null
	var/list/L = pantheon_load()
	var/list/gods = L["gods"]
	var/list/row = gods[key]
	if (islist(row) || !create)
		return islist(row) ? row : null
	var/name = null
	var/player = null
	var/list/ids = divine_identities_load()
	for (var/who in ids)
		var/list/entry = ids[who]
		if (divine_book_key(entry["name"]) == key)
			name = entry["name"]
			player = who
			break
	if (!name)
		return null
	L = pantheon_load(TRUE)
	gods = L["gods"]
	if (!islist(gods[key]))
		gods[key] = list("name" = name, "domains" = list(), "ethos" = "balanced", "status" = "active", "since" = world.realtime, "last_played" = world.realtime, "player" = player)
		pantheon_save()
	return gods[key]

// Every god with a record or a staff divine name, as keys.
/proc/pantheon_all_gods()
	. = list()
	var/list/ids = divine_identities_load()
	for (var/who in ids)
		var/list/entry = ids[who]
		var/key = divine_book_key(entry["name"])
		if (key && !(key in .))
			pantheon_god(key)
			. += key
	var/list/L = pantheon_load()
	for (var/key in L["gods"])
		if (!(key in .))
			. += key

// "active", "asleep" or "fallen".
/proc/pantheon_status(god)
	var/list/row = pantheon_god(god, FALSE)
	if (!row)
		return "active"
	if (row["status"] == "fallen")
		return "fallen"
	var/last = row["last_played"]
	if (isnum(last) && world.realtime - last >= god_balance_num("sleep_days", 30) * PANTHEON_DAY)
		return "asleep"
	return "active"

/proc/pantheon_god_fallen(god)
	return pantheon_status(god) == "fallen"

/proc/pantheon_god_asleep(god)
	return pantheon_status(god) == "asleep"

// Whether the god may start a new act (favour, trial, avatar, holy war).
/proc/pantheon_god_awake(god)
	return pantheon_status(god) == "active"

// The staff ckey that plays the god now, or null.
/proc/pantheon_player(god)
	var/key = divine_book_key(god)
	if (!key)
		return null
	var/list/ids = divine_identities_load()
	for (var/who in ids)
		var/list/entry = ids[who]
		if (divine_book_key(entry["name"]) == key && divine_has_god_access(who))
			return who
	return null

// The god acted: it is awake, and its record notes who plays it.
/proc/pantheon_touch(god, who)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key))
		return FALSE
	var/was = pantheon_status(key)
	if (was == "fallen")
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	if (!islist(row))
		return FALSE
	var/last = row["last_played"]
	var/player = istext(who) ? ckey(who) : row["player"]
	if (was == "active" && isnum(last) && world.realtime - last < PANTHEON_DAY / 24 && row["player"] == player)
		return TRUE // touched within the hour: no write
	row["last_played"] = world.realtime
	if (player)
		row["player"] = player
	pantheon_save()
	if (was == "asleep")
		divine_log_add(key, player, "woke", null, 0, "the god acts again")
	return TRUE

// The god's colour as hex, gold when none is set.
/proc/pantheon_colour_hex(god)
	var/list/row = pantheon_god(god, FALSE)
	var/list/colours = pantheon_colours()
	return (row && row["colour"] && colours[row["colour"]]) ? colours[row["colour"]] : colours["gold"]

// ---- Daily limits (counted across regions in the shared file) ----------------

/proc/pantheon_today()
	return round(world.realtime / PANTHEON_DAY)

/proc/pantheon_daily_count(god, kind)
	var/list/row = pantheon_god(god, FALSE)
	if (!row || !islist(row["daily"]))
		return 0
	var/list/used = row["daily"][kind]
	return (islist(used) && used["day"] == pantheon_today()) ? used["n"] : 0

// Counts one use of kind today. FALSE (and nothing counted) at the cap.
/proc/pantheon_daily_use(god, kind, cap)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	var/list/daily = islist(row["daily"]) ? row["daily"] : list()
	var/list/used = daily[kind]
	var/today = pantheon_today()
	var/n = (islist(used) && used["day"] == today) ? used["n"] : 0
	if (n >= cap)
		return FALSE
	daily[kind] = list("day" = today, "n" = n + 1)
	row["daily"] = daily
	pantheon_save()
	return TRUE

// Days until the god may change its domains again, or 0. Each domain is a power
// (divine_domains.dm), so a god that has picked keeps its choice for a while.
/proc/pantheon_domains_wait(god)
	var/list/row = pantheon_god(god, FALSE)
	if (!row || !length(row["domains"]) || !isnum(row["domains_at"]))
		return 0
	var/days = god_balance_num("domain_change_days", 30)
	return clamp(ceil((row["domains_at"] - world.realtime) / PANTHEON_DAY + days), 0, days) // a saved time is rounded to about 17 minutes, so it can lie ahead

// How many domains god may have: a minor god (divine_rising.dm) has one.
/proc/pantheon_domain_limit(god)
	return divine_minor_patron(god) ? 1 : PANTHEON_MAX_DOMAINS

// ---- Editing a god ---------------------------------------------------------------

/proc/pantheon_set(god, field, value, actor)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	switch (field)
		if ("domains")
			var/list/clean = list()
			if (islist(value))
				for (var/d in value)
					if ((d in pantheon_domains()) && !(d in clean) && clean.len < pantheon_domain_limit(key))
						clean += d
			if (pantheon_domains_wait(key))
				return FALSE
			if (!(row["domains"] ~= clean))
				row["domains_at"] = world.realtime
			row["domains"] = clean
			value = clean.len ? jointext(clean, ", ") : "none"
		if ("ethos")
			if (!(value in pantheon_ethos_list()))
				return FALSE
			row["ethos"] = value
		if ("sigil")
			if (!(value in pantheon_sigils()))
				return FALSE
			row["sigil"] = value
		if ("colour")
			if (!(value in pantheon_colours()))
				return FALSE
			row["colour"] = value
		if ("alerts") // divine_voice.dm: name alerts
			if (!(value in list("off", "followers", "all")))
				return FALSE
			if (value == "off")
				row -= "alerts"
			else
				row["alerts"] = value
			divine_alert_gods = null
		else
			return FALSE
	pantheon_save()
	divine_log_add(key, actor, "set [field]", null, 0, "[value]")
	return TRUE

// Retires a god. Its faiths fall away after their grace; followers keep what
// they know while their god-given gifts sleep (faith_god_dormant()).
/proc/pantheon_fall(god, actor)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god(key) || pantheon_god_fallen(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	row["status"] = "fallen"
	row["fell_at"] = world.realtime
	row -= "blessings"
	pantheon_save()
	divine_blessings_load()
	var/mob/living/human/V = divine_avatar_of(key)
	if (V)
		V.divine_avatar_end("fallen")
	var/list/W = divine_war_of(key)
	if (W)
		if (W["a"] == key || W["b"] == key)
			divine_war_end(W["id"], key, "god fell", actor)
		else
			divine_war_drop_ally(W["id"], key)
	if (islist(divine_patron_claims))
		for (var/who in divine_patron_claims[key])
			var/client/C = directory[who]
			if (C)
				to_chat(C, SPAN_WARNING("[row["name"]] has fallen. You no longer speak as it."))
	if (islist(divine_patron_claims))
		divine_patron_claims -= key
	divine_log_add(key, actor, "fell", null, 0, "retired from the pantheon")
	divine_god_role_refresh_clients() // a minor god's player loses the god verbs
	return TRUE

/proc/pantheon_restore(god, actor)
	var/key = divine_book_key(god)
	if (!key || !pantheon_god_fallen(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	row["status"] = "active"
	row -= "fell_at"
	row["last_played"] = world.realtime
	pantheon_save()
	divine_log_add(key, actor, "restored", null, 0, "returned to the pantheon")
	divine_god_role_refresh_clients()
	return TRUE

// Passes a god to another staff member. They take its name and title; the
// god keeps its faiths, followers, book and everything else.
/proc/pantheon_handover(god, to_ckey, actor)
	var/key = divine_book_key(god)
	to_ckey = ckey(to_ckey)
	if (!key || !to_ckey || !divine_has_god_access(to_ckey) || !pantheon_god(key))
		return FALSE
	var/list/theirs = divine_identity_of(to_ckey)
	if (theirs && divine_book_key(theirs["name"]) != key)
		return FALSE // they play another god: one god per staff member
	var/list/ids = divine_identities_load(TRUE)
	var/list/entry = null
	var/list/old_players = list()
	for (var/who in ids)
		var/list/E = ids[who]
		if (divine_book_key(E["name"]) == key)
			entry = E
			if (who != to_ckey)
				old_players += who
	for (var/who in old_players)
		ids -= who
		for (var/k in divine_patron_claims)
			if (islist(divine_patron_claims[k]))
				divine_patron_claims[k] -= who
	var/list/row = pantheon_god(key)
	ids[to_ckey] = list("name" = entry ? entry["name"] : row["name"], "title" = entry ? entry["title"] : null)
	if (!divine_identities_save())
		return FALSE
	var/list/L = pantheon_load(TRUE)
	row = L["gods"][key]
	row["player"] = to_ckey
	row["last_played"] = world.realtime
	pantheon_save()
	divine_log_add(key, actor, "handed over", to_ckey, 0, "now played by [to_ckey]")
	divine_god_role_refresh_clients()
	return TRUE

// ---- Relations ---------------------------------------------------------------------

/proc/pantheon_pair(a, b)
	a = divine_book_key(a)
	b = divine_book_key(b)
	if (!a || !b || a == b)
		return null
	return sorttext(a, b) > 0 ? "[a]|[b]" : "[b]|[a]"

/proc/pantheon_relation(a, b)
	var/pair = pantheon_pair(a, b)
	if (!pair)
		return "neutral"
	var/list/L = pantheon_load()
	var/list/rels = L["relations"]
	var/list/row = rels[pair]
	if (!islist(row))
		return "neutral"
	if (row["state"] == "feud" && isnum(row["until"]) && world.realtime >= row["until"])
		return "rival" // a holy war's feud has run out
	return row["state"]

// God a asks for a new standing with god b. Rival and neutral take effect at
// once; allied and feud need b to want the same. Returns the standing now.
/proc/pantheon_want_relation(a, b, want, actor)
	var/pair = pantheon_pair(a, b)
	if (!pair || !(want in pantheon_relation_states()) || pantheon_god_fallen(a) || pantheon_god_fallen(b))
		return null
	a = divine_book_key(a)
	b = divine_book_key(b)
	var/list/L = pantheon_load(TRUE)
	var/list/rels = L["relations"]
	var/list/row = rels[pair]
	if (!islist(row))
		row = list("state" = "neutral")
	var/now = pantheon_relation(a, b)
	if (now == "feud" && isnum(row["until"]) && world.realtime < row["until"] && want != "feud")
		return now // a holy war's feud runs its course
	var/list/wants = islist(row["wants"]) ? row["wants"] : list()
	wants -= a
	switch (want)
		if ("neutral", "rival")
			row["state"] = want
			row -= "until"
			wants -= b
		if ("allied", "feud")
			if (wants[b] == want)
				row["state"] = want
				row -= "until"
				wants -= b
			else
				wants[a] = want
	if (wants.len)
		row["wants"] = wants
	else
		row -= "wants"
	row["by"] = a
	if (row["state"] == "neutral" && !wants.len)
		rels -= pair
	else
		rels[pair] = row
	pantheon_save()
	var/after = pantheon_relation(a, b)
	divine_log_add(a, actor, "relation", b, 0, after == want ? "now [want] with [b]" : "asks to be [want] with [b]")
	if (after != now)
		faith_god_tell(b, "[divine_label_for(a)] is now [after] with you.")
	else if (wants[a])
		faith_god_tell(b, "[divine_label_for(a)] asks to be [want] with you.")
	return after

// A holy war (staff gods plan PR 6) sets a feud that lasts until a time.
/proc/pantheon_set_feud(a, b, until, actor)
	var/pair = pantheon_pair(a, b)
	if (!pair)
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/rels = L["relations"]
	rels[pair] = list("state" = "feud", "until" = until, "by" = divine_book_key(a))
	pantheon_save()
	divine_log_add(a, actor, "relation", divine_book_key(b), 0, "feud until [time2text(until, "YYYY-MM-DD hh:mm")]")
	return TRUE

// ---- The divine log ------------------------------------------------------------------

/proc/divine_log_path()
	return account_shared_whole_file("divine_log.json", DIVINE_LOG_FILE)

/proc/divine_log_load(fresh = FALSE)
	var/path = divine_log_path()
	if (islist(divine_log_data) && !account_whole_file_stale(path, fresh))
		return divine_log_data
	divine_log_data = list()
	if (!fexists(path))
		return divine_log_data
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return divine_log_data
	for (var/list/row in raw)
		if (istext(row["god"]) && istext(row["act"]) && isnum(row["at"]))
			divine_log_data += list(row)
	return divine_log_data

// Every act a god takes that touches players or other gods. cost is reserve
// spent (0 for free acts); target is a ckey, god or place; detail is plain text.
/proc/divine_log_add(god, actor, act, target, cost, detail)
	var/key = divine_book_key(god)
	if (!key || !istext(act))
		return FALSE
	var/list/L = divine_log_load(TRUE)
	var/list/row = list("god" = key, "act" = act, "at" = world.realtime, "region" = divine_log_region())
	if (istext(actor))
		row["by"] = ckey(actor)
	if (istext(target))
		row["target"] = copytext(target, 1, 80)
	if (isnum(cost) && cost)
		row["cost"] = cost
	if (istext(detail))
		row["detail"] = copytext(detail, 1, 200)
	L += list(row)
	var/max_rows = max(50, god_balance_num("log_max", 1000))
	if (L.len > max_rows)
		L.Cut(1, L.len - max_rows + 1)
	account_whole_file_save(divine_log_path(), json_encode(L))
	log_admin("Divine log: [key] [act][target ? " ([target])" : ""][detail ? ": [detail]" : ""][row["by"] ? " by [row["by"]]" : ""]")
	return TRUE

/proc/divine_log_region()
	return map && map.ID ? "[map.ID]" : "here"

// The newest entries first, for one god or all of them.
/proc/divine_log_entries(god = null, count = 40)
	. = list()
	var/key = divine_book_key(god)
	var/list/L = divine_log_load()
	for (var/i in L.len to 1 step -1)
		var/list/row = L[i]
		if (key && row["god"] != key && row["target"] != key)
			continue
		. += list(row)
		if (length(.) >= count)
			break

// staff FALSE (a God-role player, divine_god_role.dm): no keys - targets and
// actors are often ckeys - and no detail, which can name one.
/proc/divine_log_line(list/row, staff = TRUE)
	var/when = time2text(row["at"], "YYYY-MM-DD hh:mm")
	var/god = divine_label_for(row["god"])
	if (!staff)
		return "[when] [row["region"]] - [god]: [row["act"]][row["cost"] ? ", cost [row["cost"]]" : ""]"
	return "[when] [row["region"]] - [god]: [row["act"]][row["target"] ? " ([row["target"]])" : ""][row["cost"] ? ", cost [row["cost"]]" : ""][row["detail"] ? " - [row["detail"]]" : ""][row["by"] ? " \[[row["by"]]\]" : ""]"

// ---- What players see ------------------------------------------------------------------

// " (sea, storms)" after a god's name in the Pray list, or "".
/proc/pantheon_label_suffix(god)
	var/list/row = pantheon_god(god, FALSE)
	if (!row || !islist(row["domains"]) || !length(row["domains"]))
		return ""
	return " ([jointext(row["domains"], ", ")])"

// One line per god that has not fallen: name, title, domains and ethos. Never
// shows who plays a god, whether they are online, powers or reserve.
/proc/pantheon_public_lines()
	. = list()
	for (var/key in pantheon_all_gods())
		if (pantheon_god_fallen(key))
			continue
		var/list/row = pantheon_god(key, FALSE)
		if (!row)
			continue
		var/list/bits = list()
		if (islist(row["domains"]) && length(row["domains"]))
			bits += "of [english_list(row["domains"])]"
		bits += row["ethos"]
		if (istext(row["patron"]))
			bits += "a minor god under [divine_label_for(row["patron"])]"
		if (pantheon_god_asleep(key))
			bits += "silent of late"
		. += "<b>[divine_label_for(key)]</b>: [jointext(bits, ", ")][divine_saints_line(key)]" // divine_saints.dm
	. = sortList(.)

/obj/structure/altar/verb/learn_of_the_gods()
	set name = "Learn of the gods"
	set category = null
	set src in view(1)
	if (!ishuman(usr) || usr.stat != CONSCIOUS)
		return
	var/list/lines = pantheon_public_lines()
	if (!lines.len)
		to_chat(usr, SPAN_NOTICE("No god is known by name here."))
		return
	to_chat(usr, "<b>The gods, as the faithful tell of them:</b><br>[jointext(lines, "<br>")]")
	var/mob/living/human/H = usr
	var/list/prophecies = H.divine_prophecy_lines() // divine_portents.dm
	if (prophecies.len)
		to_chat(usr, "<b>What your god has foretold:</b><br>[jointext(prophecies, "<br>")]")

// A follower wakes while their god is asleep: a quiet dream, at most once a day.
/mob/living/human/proc/pantheon_rested()
	if (!divine_patron || !client || !pantheon_god_asleep(divine_patron))
		return
	if (pantheon_silence_told && world.realtime - pantheon_silence_told < PANTHEON_DAY)
		return
	pantheon_silence_told = world.realtime
	to_chat(src, SPAN_NOTICE("<i>You dreamt of [divine_label_for(divine_patron)], and it was silent.</i>"))

#undef PANTHEON_FILE
#undef DIVINE_LOG_FILE
#undef PANTHEON_DAY
#undef PANTHEON_MAX_DOMAINS
