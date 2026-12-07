// ============================================================
// Taboo thresholds, threshold titles and faith stances (taboo magic plan,
// PR 5). Hidden mechanic: keep it out of changelog lines, the wiki and the
// public Crafting Atlas.
// ------------------------------------------------------------
// Each path has three thresholds (Glimpse, Grasp, Dominion) that open in order
// once the character has enough acts on the path, enough different accounts or
// occasions, enough magic and has waited long enough since the last one
// ("thresholds" in config/taboo_balance.json). A follower is told on waking
// that something waits, and answers through Beseech > Look inward; nothing
// blocks a life tick. Accepting adds Stain, earns the threshold title, writes
// a line in a sealed journal the walker carries and tells the god. Refusing
// keeps it on offer from Look inward. Non-followers are never offered; on
// taking a god they learn the titles they hold and are offered on next waking.
//
// Faith stance: each god marks each path forbidden (default), tolerated or
// sanctioned (Divine Patron > Taboo stances). Tolerated halves that path's
// Stain and keeps the god from being told of thresholds; sanctioned also feeds
// a tied repository of that god for each counted act on the path ("devotion").
// Acts in stance_exempt are never softened.
// ============================================================

#define TABOO_STANCES_FILE "data/taboo_stances.json"
#define TABOO_SANCTIONED_FEED 5

// god key -> list(path -> "tolerated" or "sanctioned"). Loaded on first use.
var/global/list/taboo_stances = null

/proc/taboo_tier_names()
	var/static/list/names
	if(!names)
		names = list("Glimpse", "Grasp", "Dominion")
	return names

/proc/taboo_node_id(path, tier)
	return "[path]_[tier]"

// ---- Faith stances --------------------------------------------------------------------

/proc/taboo_stances_load(fresh = FALSE)
	var/path = account_shared_whole_file("taboo_stances.json", TABOO_STANCES_FILE)
	if (islist(taboo_stances) && !account_whole_file_stale(path, fresh))
		return taboo_stances
	taboo_stances = list()
	if (!fexists(path))
		return taboo_stances
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return taboo_stances
	var/list/paths = taboo_paths()
	for (var/god in raw)
		var/list/row = raw[god]
		if (!istext(god) || !islist(row))
			continue
		var/list/clean = list()
		for (var/p in row)
			if (paths[p] && (row[p] in list("tolerated", "sanctioned")))
				clean[p] = row[p]
		if (clean.len)
			taboo_stances[god] = clean
	return taboo_stances

/proc/taboo_stances_save()
	var/list/L = islist(taboo_stances) ? taboo_stances : taboo_stances_load()
	return account_whole_file_save(account_shared_whole_file("taboo_stances.json", TABOO_STANCES_FILE), json_encode(L))

// "forbidden", "tolerated" or "sanctioned".
/proc/taboo_stance(god, path)
	var/list/L = taboo_stances_load()
	var/list/row = istext(god) ? L[god] : null
	var/stance = islist(row) ? row[path] : null
	return istext(stance) ? stance : "forbidden"

/mob/living/human/proc/taboo_my_stance(path)
	return taboo_follower() ? taboo_stance(divine_book_key(divine_patron), path) : "forbidden"

// Stain from a path or act after the god's stance.
/mob/living/human/proc/taboo_stance_stain(path, amount, act = null)
	if (amount <= 0 || (act && taboo_stance_exempt(act)) || taboo_my_stance(path) == "forbidden")
		return amount
	return round(amount / 2)

// A sanctioned path's acts feed one of the walker's tied repositories of the god.
/mob/living/human/proc/taboo_sanctioned_feed(path)
	if (taboo_my_stance(path) != "sanctioned")
		return 0
	var/god = divine_book_key(divine_patron)
	for (var/obj/O in magic_registered_repositories()) // repository.dm
		if (O.magic_repo_deity == god)
			return ward_refill(O, magic_era_power(TABOO_SANCTIONED_FEED), "devotion", src)
	return 0

// ---- Thresholds ----------------------------------------------------------------------

/proc/taboo_threshold_row(tier)
	var/list/T = taboo_balance("thresholds")
	if (!islist(T) || tier < 1 || tier > T.len)
		return null
	var/list/row = T[tier]
	return islist(row) ? row : null

// The next tier on path, or 0 when all are taken.
/mob/living/human/proc/taboo_next_tier(path)
	for (var/tier in 1 to 3)
		if (!(taboo_node_id(path, tier) in taboo_nodes))
			return tier
	return 0

// The next tier on path when every requirement is met now, else 0.
/mob/living/human/proc/taboo_tier_ready(path)
	if (!taboo_follower() || !taboo_enabled(path))
		return 0
	var/tier = taboo_next_tier(path)
	var/list/row = tier ? taboo_threshold_row(tier) : null
	if (!row)
		return 0
	var/acts = isnum(row["acts"]) ? row["acts"] : 1
	if (taboo_path_acts(path, acts) < acts)
		return 0
	if (taboo_path_distinct(path) < (isnum(row["distinct"]) ? row["distinct"] : 1))
		return 0
	if (magic_skill() < (isnum(row["magic"]) ? row["magic"] : 0))
		return 0
	var/wait = isnum(row["wait_days"]) ? row["wait_days"] : 0
	var/last = islist(taboo_last_threshold_at) && isnum(taboo_last_threshold_at[path]) ? taboo_last_threshold_at[path] : 0
	if (tier > 1 && wait > 0 && world.realtime - last < wait * 864000)
		return 0
	return tier

// Path -> ready tier, for every path with one ready.
/mob/living/human/proc/taboo_ready_thresholds()
	. = list()
	for (var/path in taboo_paths())
		var/tier = taboo_tier_ready(path)
		if (tier)
			.[path] = tier

// Called from divine_rested() (covenant.dm): a quiet word, never a prompt.
/mob/living/human/proc/taboo_rested()
	var/list/ready = taboo_ready_thresholds()
	var/news = taboo_unspoken_ready() && !(islist(taboo_refused) && ("unspoken" in taboo_refused)) // taboo_stain.dm
	for (var/path in ready)
		if (!(taboo_node_id(path, ready[path]) in taboo_refused))
			news = TRUE
			break
	if (news)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You wake with the sense that a door has opened in you. Beseech, and look inward.</i></span>"))

// Look inward offers each ready threshold in turn.
/mob/living/human/proc/taboo_offer_thresholds()
	var/list/ready = taboo_ready_thresholds()
	var/list/paths = taboo_paths()
	var/list/tiers = taboo_tier_names()
	for (var/path in ready)
		var/tier = ready[path]
		var/id = taboo_node_id(path, tier)
		var/list/row = taboo_threshold_row(tier)
		var/stain = taboo_stance_stain(path, isnum(row["stain"]) ? row["stain"] : 0)
		var/answer = WWinput(src, "[tiers[tier]] of [paths[path]] waits for you. Taking it marks you (Stain +[stain]) and your god may learn of it.", "Look inward", "Not now", list("Take it", "Not now"))
		if (answer != "Take it")
			if (!islist(taboo_refused))
				taboo_refused = list()
			taboo_refused |= id
			continue
		if (taboo_tier_ready(path) != tier) // things changed while they thought
			continue
		taboo_accept_threshold(path, tier)

/mob/living/human/proc/taboo_accept_threshold(path, tier)
	var/list/row = taboo_threshold_row(tier)
	var/id = taboo_node_id(path, tier)
	if (!row || (id in taboo_nodes))
		return FALSE
	if (!islist(taboo_nodes))
		taboo_nodes = list()
	taboo_nodes += id
	if (islist(taboo_refused))
		taboo_refused -= id
		if (!taboo_refused.len)
			taboo_refused = null
	if (!islist(taboo_last_threshold_at))
		taboo_last_threshold_at = list()
	taboo_last_threshold_at[path] = world.realtime
	var/stain = taboo_stance_stain(path, isnum(row["stain"]) ? row["stain"] : 0)
	if (stain > 0)
		taboo_add_stain(stain)
	var/list/paths = taboo_paths()
	var/list/tiers = taboo_tier_names()
	var/label = "[tiers[tier]] of [paths[path]]"
	taboo_grant_title("t[tier]_[path]")
	taboo_journal(label, "Taken on [time2text(world.realtime, "DD Month YYYY")]. Stain [taboo_stain].")
	taboo_staff_note("[key_name(src)] took [label] (Stain [taboo_stain]).")
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You step through. [label] is yours.</i></span>"))
	if (taboo_my_stance(path) == "forbidden")
		for (var/client/C in divine_online_operators(divine_patron)) // covenant.dm
			to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='warning'>[divine_patron]: [real_name] ([ckey]) has taken [label].</span>"))
	taboo_refresh_verbs() // taboo_powers.dm
	taboo_threshold_accepted(path, tier)
	return TRUE

// Hook for other systems: accepting a threshold ends sanctity (faith_sanctity.dm).
/mob/living/human/proc/taboo_threshold_accepted(path, tier)
	faith_sanct_lose()

// A line in the first sealed journal the walker carries, if any.
/mob/living/human/proc/taboo_journal(title, note)
	for (var/obj/item/weapon/book/B in GetAllContents(3))
		if (B.record_divine_advancement(src, copytext(title, 1, 81), copytext(note, 1, 1025))) // journal.dm
			return TRUE
	return FALSE

// Called from divine_joined() (divine_permissions.dm): held titles come to light.
/mob/living/human/proc/taboo_on_joined()
	if (!length(taboo_titles))
		return
	var/list/names = list()
	for (var/id in taboo_titles)
		var/name = taboo_title_name(id)
		if (name)
			names += name
			taboo_journal(name, "Held before taking a god.")
	if (names.len)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Your new god sees what you already are: [english_list(names)].</i></span>"))

#undef TABOO_STANCES_FILE
#undef TABOO_SANCTIONED_FEED
