// ============================================================
// Taboo magic core (docs/taboo-magic-plan.md, PR 2). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Forbidden or costly acts are counted per character on five paths. Acts
// unlock thresholds and powers in later PRs; here they are recorded, held to
// the anti-farming rules and earn per-character titles. Followers feel a
// one-line stir when an act counts; everyone else is recorded silently and
// sees their titles once a god takes them in (Beseech > Look inward).
//
// Every number lives in config/taboo_balance.json (taboo_balance()), which
// also holds the kill switch and per-path switches. Acts count only on
// persistent maps, for a played, Discord-verified character. Victim acts need
// another account with at least 5 hours played, no shared computer, at most
// one count per pair per path per week (account ledger in the shared
// taboo_ledger.json) and at most 2 counted acts per character per real day.
// NPCs and animals count only as ritual sacrifice, once a day.
//
// Taboo state is character state: it dies with the character and travels
// with them once region travel carries divine fields.
// ============================================================

#define TABOO_LEDGER_FILE "data/taboo_ledger.json"
#define TABOO_SEEN_MAX 200
#define TABOO_RECENT_MAX 60
#define TABOO_DAY 864000 // deciseconds in a real day

// Runtime caches, filled on first use.
var/global/list/taboo_balance_cache = null
var/global/list/taboo_ledger = null
var/global/list/taboo_recent = null // staff log lines, newest last

/mob/living/human
	var/list/taboo_acts = null          // saved: act id -> counted times
	var/list/taboo_seen = null          // saved: "path|victim or occasion" keys already counted, for distinct counts
	var/list/taboo_nodes = null         // saved: accepted threshold ids (thresholds PR)
	var/list/taboo_refused = null       // saved: refused threshold ids (thresholds PR)
	var/list/taboo_titles = null        // saved: earned title ids
	var/taboo_stain = 0                 // saved: 0 to 100
	var/list/taboo_ruin = null          // saved: ruin id -> world.realtime it ends (powers PRs)
	var/taboo_hoard = 0                 // saved: Stolen Fire's hoard (powers PRs)
	var/list/taboo_last_threshold_at = null // saved: path id -> world.realtime of its last threshold
	var/taboo_day = null                // saved: the real day of taboo_day_count
	var/taboo_day_count = 0             // saved: acts counted that day
	var/taboo_sacrifice_day = null      // saved: the real day a sacrifice last counted
	var/taboo_last_act_at = 0           // saved: world.realtime of the last counted act
	var/taboo_stain_checked_at = 0      // saved: world.realtime Stain decay was last applied
	var/list/taboo_stain_by = null      // saved: the act that last raised Stain: list("ckey", "act", "at"); ckey is the victim's account or null

// ---- Balance -------------------------------------------------------------------

/proc/taboo_balance(key)
	if (!islist(taboo_balance_cache))
		taboo_balance_cache = list()
		if (fexists("config/taboo_balance.json"))
			try
				var/list/L = json_decode(file2text("config/taboo_balance.json"))
				if (islist(L))
					taboo_balance_cache = L
			catch(var/exception/e)
				log_debug("taboo_balance.json ignored: [e]")
	return taboo_balance_cache[key]

/proc/taboo_balance_num(key, fallback)
	var/v = taboo_balance(key)
	return isnum(v) ? v : fallback

/proc/taboo_enabled(path = null)
	if (taboo_balance("enabled") != TRUE || !magic_access_applies())
		return FALSE
	if (!path)
		return TRUE
	var/list/paths = taboo_balance("paths")
	return islist(paths) && paths[path] == TRUE

// ---- Definitions -------------------------------------------------------------------

// Path id -> shown name (staff and the walker only).
/proc/taboo_paths()
	var/static/list/paths
	if(!paths)
		paths = list(
			"severed" = "the Severed Thread",
			"grave" = "the Open Grave",
			"vow" = "the Broken Vow",
			"hunger" = "the Gnawing Hunger",
			"fire" = "the Stolen Fire",
		)
	return paths

// Act id -> list(path, kind, staff label). Kind: "victim" (another player's
// character), "sacrifice" (an animal or NPC on an altar) or "deed".
/proc/taboo_acts_table()
	var/static/list/acts
	if(!acts)
		acts = list(
			"kill_helpless" = list("severed", "victim", "killed someone helpless"),
			"ritual_sacrifice" = list("severed", "sacrifice", "made a sacrifice on an altar"),
			"kinslaying" = list("vow", "victim", "killed their own kin or faithful"),
			"renounce" = list("vow", "deed", "renounced their god"),
			"sworn_deed" = list("vow", "deed", "broke a sworn judgment"),
			"open_grave" = list("grave", "deed", "opened a grave"),
			"bargain_dead" = list("grave", "victim", "bargained with the dead"),
			"eat_forbidden" = list("hunger", "deed", "ate human flesh"),
			"desecrate_altar" = list("fire", "deed", "desecrated an altar"),
			"unbinding" = list("fire", "deed", "worked an Unbinding"),
			"rob_repository" = list("fire", "deed", "robbed a repository"),
			"burn_word" = list("fire", "deed", "burned the written word"),
			"desecrate_dead" = list("grave", "victim", "desecrated the dead"),
			"unwilling_offering" = list("severed", "victim", "offered someone against their will"), // offering_unwilling.dm
		)
	return acts

// Stain an act carries by itself (config "act_stain"), before any power or threshold.
/proc/taboo_act_stain(act)
	var/list/L = taboo_balance("act_stain")
	return islist(L) && isnum(L[act]) ? clamp(round(L[act]), 0, 100) : 0

// Acts no faith stance ever excuses (config "stance_exempt"); faith stances
// arrive with the thresholds PR and the clergy plan.
/proc/taboo_stance_exempt(act)
	var/list/L = taboo_balance("stance_exempt")
	return islist(L) && (act in L)

/proc/taboo_act_path(act)
	var/list/table = taboo_acts_table()
	var/list/row = table[act]
	return islist(row) ? row[1] : null

// Title id -> default name; the balance JSON "titles" map may rename any.
/proc/taboo_title_names()
	var/static/list/names
	if(!names)
		names = list(
			"first_severed" = "One Who Cut the Thread",
			"first_grave" = "One Who Opened the Earth",
			"first_vow" = "One Who Broke Faith",
			"first_hunger" = "One Who Knew Hunger",
			"first_fire" = "One Who Stole the Flame",
			"deeds1_severed" = "Thread-Cutter",
			"deeds1_grave" = "Grave-Wright",
			"deeds1_vow" = "Oathbreaker",
			"deeds1_hunger" = "Hollow-Belly",
			"deeds1_fire" = "Flame-Thief",
			"deeds2_severed" = "Severer of Many Threads",
			"deeds2_grave" = "Keeper of Opened Graves",
			"deeds2_vow" = "Thousand-Faced",
			"deeds2_hunger" = "The Unfed",
			"deeds2_fire" = "Ash-Handed",
			"t1_severed" = "Glimpse of the Severed Thread",
			"t1_grave" = "Glimpse of the Open Grave",
			"t1_vow" = "Glimpse of the Broken Vow",
			"t1_hunger" = "Glimpse of the Gnawing Hunger",
			"t1_fire" = "Glimpse of the Stolen Fire",
			"t2_severed" = "Grasp of the Severed Thread",
			"t2_grave" = "Grasp of the Open Grave",
			"t2_vow" = "Grasp of the Broken Vow",
			"t2_hunger" = "Grasp of the Gnawing Hunger",
			"t2_fire" = "Grasp of the Stolen Fire",
			"t3_severed" = "Dominion of the Severed Thread",
			"t3_grave" = "Dominion of the Open Grave",
			"t3_vow" = "Dominion of the Broken Vow",
			"t3_hunger" = "Dominion of the Gnawing Hunger",
			"t3_fire" = "Dominion of the Stolen Fire",
			"crossing" = "Walker of Many Paths",
			"return" = "One Who Came Back",
			"unspoken" = "The Unspoken",
		)
	return names

/proc/taboo_title_name(id)
	var/list/custom = taboo_balance("titles")
	if (islist(custom) && istext(custom[id]) && length(custom[id]))
		return copytext(custom[id], 1, 61)
	var/list/names = taboo_title_names()
	return names[id]

// ---- Account ledger (shared across regions) ------------------------------------------

/proc/taboo_ledger_load(fresh = FALSE)
	var/path = account_shared_whole_file("taboo_ledger.json", TABOO_LEDGER_FILE)
	if (islist(taboo_ledger) && !account_whole_file_stale(path, fresh))
		return taboo_ledger
	taboo_ledger = list()
	if (!fexists(path))
		return taboo_ledger
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (islist(raw))
		for (var/account in raw)
			if (account_file_account_valid(account) && islist(raw[account]))
				taboo_ledger[account] = raw[account]
	return taboo_ledger

/proc/taboo_ledger_save()
	var/list/L = islist(taboo_ledger) ? taboo_ledger : taboo_ledger_load()
	return account_whole_file_save(account_shared_whole_file("taboo_ledger.json", TABOO_LEDGER_FILE), json_encode(L))

// world.realtime this account last counted an act against victim on path, or 0.
/proc/taboo_pair_last(account, victim, path)
	var/list/L = taboo_ledger_load()
	var/list/row = L[account]
	var/list/pairs = islist(row) ? row["pairs"] : null
	var/when = islist(pairs) ? pairs["[path]|[victim]"] : null
	return isnum(when) ? when : 0

/proc/taboo_ledger_note(account, victim, path)
	var/list/L = taboo_ledger_load(TRUE)
	if (!islist(L[account]))
		L[account] = list()
	var/list/row = L[account]
	if (!islist(row["pairs"]))
		row["pairs"] = list()
	var/list/pairs = row["pairs"]
	var/window = taboo_balance_num("mutual_days", 30) * TABOO_DAY
	for (var/key in pairs.Copy()) // forget pairs older than the mutual window
		if (!isnum(pairs[key]) || world.realtime - pairs[key] > window)
			pairs -= key
	pairs["[path]|[victim]"] = world.realtime
	// Two accounts counting acts against each other look like a farm.
	var/back = 0
	var/list/other = L[victim]
	if (islist(other) && islist(other["pairs"]))
		for (var/key in other["pairs"])
			if (findtext(key, "|[account]") && isnum(other["pairs"][key]) && world.realtime - other["pairs"][key] <= window)
				back++
	if (back >= taboo_balance_num("mutual_limit", 2) - 1 && back > 0)
		if (!islist(row["flags"]))
			row["flags"] = list()
		row["flags"][victim] = world.realtime
		taboo_staff_note("[account] and [victim] count taboo acts against each other: possible farming.")
	taboo_ledger_save()

// ---- Recording acts -------------------------------------------------------------------

/proc/taboo_today()
	return time2text(world.realtime, "YYYYMMDD")

/proc/taboo_staff_note(text)
	if (!islist(taboo_recent))
		taboo_recent = list()
	taboo_recent += "[time2text(world.realtime, "DD Month hh:mm")]: [text]"
	if (taboo_recent.len > TABOO_RECENT_MAX)
		taboo_recent.Cut(1, taboo_recent.len - TABOO_RECENT_MAX + 1)
	log_admin("Taboo: [text]")

// The account a victim belongs to: its player, or the last one for a body
// that player has left (a corpse), or null.
/proc/taboo_victim_ckey(mob/living/human/victim)
	if (!istype(victim))
		return null
	var/key = victim.ckey
	if (!istext(key) || !length(key))
		key = victim.lastKnownCkey
	return istext(key) && length(key) && copytext(key, 1, 2) != "@" ? ckey(key) : null

// Whether victim is a real, separate player whose suffering can count.
/proc/taboo_real_victim(mob/living/human/actor, mob/living/human/victim)
	var/key = taboo_victim_ckey(victim)
	if (!key || key == actor.ckey)
		return FALSE
	if (shared_records.playtime_hours(key) < taboo_balance_num("victim_hours", 5))
		return FALSE
	var/client/VC = victim.client ? victim.client : directory[key]
	if (actor.client && istype(VC) && ((actor.client.computer_id && actor.client.computer_id == VC.computer_id) || (actor.client.address && actor.client.address == VC.address)))
		taboo_staff_note("[key_name(actor)] and [key_name(victim)] share a computer or address; their act did not count.")
		return FALSE
	return TRUE

// Records one act. victim: the other player's character for victim acts (or
// the animal or NPC for a sacrifice); occasion: a text key that makes a deed
// distinct (a place, a grave, an altar). TRUE when it counted.
/proc/taboo_record_act(mob/living/human/H, act, mob/living/victim = null, occasion = null)
	var/list/table = taboo_acts_table()
	var/list/row = table[act]
	if (!istype(H) || QDELETED(H) || !islist(row) || !H.client || !H.ckey)
		return FALSE
	var/path = row[1]
	var/kind = row[2]
	if (!taboo_enabled(path) || !verified_discord_id(H.ckey))
		return FALSE
	var/today = taboo_today()
	if (H.taboo_day != today)
		H.taboo_day = today
		H.taboo_day_count = 0
	if (H.taboo_day_count >= taboo_balance_num("daily_cap", 2))
		return FALSE
	var/distinct = istext(occasion) && length(occasion) ? copytext(occasion, 1, 65) : "day:[today]"
	if (kind == "victim")
		var/mob/living/human/V = victim
		if (!taboo_real_victim(H, V))
			return FALSE
		var/victim_key = taboo_victim_ckey(V)
		if (world.realtime - taboo_pair_last(H.ckey, victim_key, path) < taboo_balance_num("pair_days", 7) * TABOO_DAY)
			return FALSE
		distinct = victim_key
		taboo_ledger_note(H.ckey, victim_key, path)
	else if (kind == "sacrifice")
		if (!victim || (ishuman(victim) && victim.ckey) || H.taboo_sacrifice_day == today)
			return FALSE
		H.taboo_sacrifice_day = today
		distinct = "sacrifice"
	H.taboo_stain_decay()
	H.taboo_day_count++
	H.taboo_last_act_at = world.realtime
	if (!islist(H.taboo_acts))
		H.taboo_acts = list()
	H.taboo_acts[act] = (isnum(H.taboo_acts[act]) ? H.taboo_acts[act] : 0) + 1
	if (!islist(H.taboo_seen))
		H.taboo_seen = list()
	if (H.taboo_seen.len < TABOO_SEEN_MAX)
		H.taboo_seen |= "[path]|[distinct]"
	var/list/path_names = taboo_paths()
	var/victim_note = ishuman(victim) ? taboo_victim_ckey(victim) : null
	taboo_staff_note("[key_name(H)] [row[3]][ismob(victim) ? " ([victim.real_name][victim_note ? ", [victim_note]" : ""])" : ""] on [path_names[path]].")
	// Some acts carry Stain of their own; only followers bear it.
	var/stain = H.taboo_stance_stain(path, taboo_act_stain(act), act) // taboo_thresholds.dm
	H.taboo_sanctioned_feed(path)
	if (stain > 0 && H.taboo_follower())
		H.taboo_add_stain(stain)
		H.taboo_stain_by = list("ckey" = victim_note, "act" = act, "at" = world.realtime)
	H.taboo_check_titles(path)
	if (H.taboo_follower())
		to_chat(H, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Something stirs in you that was not there before.</i></span>"))
	return TRUE

// ---- Counts, titles and Stain --------------------------------------------------------

/mob/living/human/proc/taboo_follower()
	return istext(divine_patron) && length(divine_patron) && magic_allowed()

// Counted acts on a path; sacrifices fill at most half of any requirement
// (the thresholds PR passes the requirement as cap).
/mob/living/human/proc/taboo_path_acts(path, cap = 0)
	. = 0
	var/sacrifices = 0
	for (var/act in taboo_acts)
		if (taboo_act_path(act) != path || !isnum(taboo_acts[act]))
			continue
		if (act == "ritual_sacrifice")
			sacrifices += taboo_acts[act]
		else
			. += taboo_acts[act]
	if (cap > 0)
		sacrifices = min(sacrifices, round(cap / 2))
	. += sacrifices

// Different accounts or occasions on a path; sacrifices never count here.
/mob/living/human/proc/taboo_path_distinct(path)
	. = 0
	for (var/key in taboo_seen)
		if (findtext(key, "[path]|") == 1 && key != "[path]|sacrifice")
			.++

/mob/living/human/proc/taboo_paths_walked()
	. = list()
	for (var/path in taboo_paths())
		if (taboo_path_acts(path) > 0)
			. += path

/mob/living/human/proc/taboo_grant_title(id)
	var/list/names = taboo_title_names()
	if (!names[id] || (islist(taboo_titles) && (id in taboo_titles)))
		return FALSE
	if (!islist(taboo_titles))
		taboo_titles = list()
	taboo_titles += id
	taboo_staff_note("[key_name(src)] earned the title [taboo_title_name(id)].")
	if (taboo_follower())
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>A name settles on you: [taboo_title_name(id)].</i></span>"))
	return TRUE

/mob/living/human/proc/taboo_check_titles(path)
	var/count = taboo_path_acts(path)
	if (count >= 1)
		taboo_grant_title("first_[path]")
	var/list/steps = taboo_balance("deed_titles")
	if (islist(steps))
		for (var/i = 1, i <= min(steps.len, 2), i++)
			if (isnum(steps[i]) && count >= steps[i])
				taboo_grant_title("deeds[i]_[path]")
	if (length(taboo_paths_walked()) >= 3 || taboo_stain >= 75)
		taboo_grant_title("crossing")

/mob/living/human/proc/taboo_add_stain(amount)
	taboo_stain_decay()
	var/before = taboo_stain
	taboo_stain = clamp(round(taboo_stain + amount), 0, 100)
	if (taboo_stain >= 75)
		taboo_grant_title("crossing")
	taboo_stain_changed(before) // taboo_stain.dm

// Stain fades by a little each real day with no new act.
/mob/living/human/proc/taboo_stain_decay()
	var/per_day = taboo_balance_num("stain_decay_per_day", 1)
	var/since = max(taboo_last_act_at, taboo_stain_checked_at)
	taboo_stain_checked_at = world.realtime
	if (taboo_stain <= 0 || per_day <= 0 || !since || world.realtime <= since)
		return
	var/days = round((world.realtime - since) / TABOO_DAY)
	if (days > 0)
		taboo_stain = max(0, taboo_stain - days * per_day)
		taboo_stain_checked_at = since + days * TABOO_DAY

// ---- What the walker sees ------------------------------------------------------------

// Beseech > Look inward (covenant.dm): the walker's own titles, for followers.
/mob/living/human/proc/taboo_has_record()
	return length(taboo_titles) || length(taboo_nodes) || length(taboo_ready_thresholds()) || taboo_unspoken_ready() // taboo_thresholds.dm, taboo_stain.dm

/mob/living/human/proc/taboo_look_inward()
	if (!taboo_follower())
		return
	taboo_offer_thresholds() // taboo_thresholds.dm
	taboo_offer_unspoken() // taboo_stain.dm
	taboo_offer_return()
	var/list/lines = list()
	for (var/id in taboo_titles)
		var/name = taboo_title_name(id)
		if (name)
			lines += "<i>[name]</i>"
	if (!lines.len)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You look inward and find nothing you need to hide.")))
		return
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'>You look inward. You have been called:<br>[jointext(lines, "<br>")]</span>"))

// ---- Region travel (region_travel_faith.dm) --------------------------------------------

/mob/living/human/proc/taboo_travel()
	var/list/T = list("acts" = taboo_acts, "seen" = taboo_seen, "nodes" = taboo_nodes, "refused" = taboo_refused,
		"titles" = taboo_titles, "stain" = taboo_stain, "ruin" = taboo_ruin, "hoard" = taboo_hoard,
		"last_threshold" = taboo_last_threshold_at, "day" = taboo_day, "day_count" = taboo_day_count,
		"sacrifice_day" = taboo_sacrifice_day, "last_act_at" = taboo_last_act_at, "stain_checked_at" = taboo_stain_checked_at,
		"stain_by" = taboo_stain_by, "refused_end_day" = taboo_refused_end_day,
		"faces_until" = taboo_faces_until, "allegiance_day" = taboo_allegiance_day,
		"return_state" = taboo_return_state, "unnamed_day" = taboo_unnamed_day, "unnamed_until" = taboo_unnamed_until)
	return taboo_travel_clean(T)

// Cleaned on both sides: unknown acts, paths and titles are dropped.
/proc/taboo_travel_clean(list/T)
	if (!islist(T))
		return null
	. = list()
	var/list/acts = region_travel_faith_numbers(T["acts"], taboo_acts_table(), 100000)
	if (acts.len)
		.["acts"] = acts
	var/list/seen = region_travel_faith_ids(T["seen"], null, TABOO_SEEN_MAX, 80)
	if (seen.len)
		.["seen"] = seen
	for (var/field in list("nodes", "refused"))
		var/list/ids = region_travel_faith_ids(T[field])
		if (ids.len)
			.[field] = ids
	var/list/titles = region_travel_faith_ids(T["titles"], taboo_title_names())
	if (titles.len)
		.["titles"] = titles
	if (isnum(T["stain"]) && T["stain"] > 0)
		.["stain"] = clamp(round(T["stain"]), 0, 100)
	var/list/ruin = region_travel_faith_numbers(T["ruin"], null, 1e12)
	if (ruin.len)
		.["ruin"] = ruin
	if (isnum(T["hoard"]) && T["hoard"] > 0)
		.["hoard"] = clamp(round(T["hoard"]), 0, 1000)
	var/list/last = region_travel_faith_numbers(T["last_threshold"], taboo_paths(), 1e12)
	if (last.len)
		.["last_threshold"] = last
	for (var/field in list("day", "sacrifice_day", "refused_end_day", "allegiance_day", "unnamed_day"))
		if (region_travel_faith_text(T[field], 8))
			.[field] = T[field]
	if (isnum(T["day_count"]) && T["day_count"] > 0)
		.["day_count"] = clamp(round(T["day_count"]), 0, 100)
	for (var/field in list("last_act_at", "stain_checked_at", "faces_until", "unnamed_until"))
		if (isnum(T[field]) && T[field] > 0)
			.[field] = region_travel_faith_time(T[field])
	var/list/by = T["stain_by"]
	if (islist(by) && istext(by["act"]) && (by["act"] in taboo_acts_table()) && isnum(by["at"]))
		.["stain_by"] = list("ckey" = region_travel_faith_text(by["ckey"], 32) ? ckey(by["ckey"]) : null, "act" = by["act"], "at" = region_travel_faith_time(by["at"]))
	if (T["return_state"] in list("deep", "pending"))
		.["return_state"] = T["return_state"]
	if (!length(.))
		return null

/mob/living/human/proc/taboo_travel_restore(list/T)
	T = taboo_travel_clean(T)
	if (!T)
		return
	taboo_acts = T["acts"]
	taboo_seen = T["seen"]
	taboo_nodes = T["nodes"]
	taboo_refused = T["refused"]
	taboo_titles = T["titles"]
	taboo_stain = T["stain"] ? T["stain"] : 0
	taboo_ruin = T["ruin"]
	taboo_hoard = T["hoard"] ? T["hoard"] : 0
	taboo_last_threshold_at = T["last_threshold"]
	taboo_day = T["day"]
	taboo_day_count = T["day_count"] ? T["day_count"] : 0
	taboo_sacrifice_day = T["sacrifice_day"]
	taboo_last_act_at = T["last_act_at"] ? T["last_act_at"] : 0
	taboo_stain_checked_at = T["stain_checked_at"] ? T["stain_checked_at"] : 0
	taboo_stain_by = T["stain_by"]
	taboo_refused_end_day = T["refused_end_day"]
	taboo_faces_until = T["faces_until"] ? T["faces_until"] : 0
	taboo_allegiance_day = T["allegiance_day"]
	taboo_return_state = T["return_state"]
	taboo_unnamed_day = T["unnamed_day"]
	taboo_unnamed_until = T["unnamed_until"] ? T["unnamed_until"] : 0

#undef TABOO_LEDGER_FILE
#undef TABOO_SEEN_MAX
#undef TABOO_RECENT_MAX
#undef TABOO_DAY
