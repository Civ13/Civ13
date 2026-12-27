// ============================================================
// Grant permissions (taboo magic plan, PR 1). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Once a god teaches a follower an invocation, the follower may use it
// without a per-use prompt ("free"), unless the god said it needs approval
// ("ask"). Free uses still cost the slot, the focus and the pouch item, and
// are listed for the god (Divine Patron > Recent uses) and logged for staff.
// Ask uses go through Beseech's Grant/Refuse exactly as before. Omen is
// always asked: only the god can write what the follower sees.
//
// Each god keeps a policy (default mode per invocation) in the shared
// divine_permissions.json file, stored as rows keyed by scope so other scopes
// (such as clergy ranks) can be added later; "all" is the only scope today.
// A policy change applies to new grants, to new followers only, or to every
// follower including existing ones (offline followers catch up the next time
// they pray). The repository grant's rites follow the repository's mode.
// ============================================================

#define DIVINE_PERMISSIONS_FILE "data/divine_permissions.json"
#define DIVINE_RECENT_USES_MAX 30

// god key -> list(scope -> list("modes" = list(spell -> "ask"), "who", "since", "version")). Loaded on first use.
var/global/list/divine_permissions = null
// god key -> list of recent free-use lines, newest last. Runtime only, filled on first use.
var/global/list/divine_recent_uses = null

/mob/living/human
	var/list/divine_ask = null          // saved: invocation ids that need the god's approval each use
	var/divine_joined_at = 0            // saved: world.realtime this character last took a god
	var/divine_policy_version = 0       // saved: the god's policy version last applied to this character

// ---- Policy file -------------------------------------------------------------

/proc/divine_permissions_load(fresh = FALSE)
	var/path = account_shared_whole_file("divine_permissions.json", DIVINE_PERMISSIONS_FILE)
	if (islist(divine_permissions) && !account_whole_file_stale(path, fresh))
		return divine_permissions
	divine_permissions = list()
	if (!fexists(path))
		return divine_permissions
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return divine_permissions
	for (var/god in raw)
		var/list/rows = raw[god]
		if (!istext(god) || !islist(rows))
			continue
		var/list/clean_rows = list()
		for (var/scope in rows)
			var/list/row = divine_permissions_clean_row(rows[scope])
			if (istext(scope) && row)
				clean_rows[scope] = row
		if (clean_rows.len)
			divine_permissions[god] = clean_rows
	return divine_permissions

/proc/divine_permissions_clean_row(list/row)
	if (!islist(row))
		return null
	var/list/modes = list()
	if (islist(row["modes"]))
		for (var/spell in row["modes"])
			if (divine_invocation_names_get()[spell] && !magic_repo_rite_spell(spell) && row["modes"][spell] == "ask")
				modes[spell] = "ask"
	var/who = row["who"]
	if (!(who in list("grants", "followers", "existing")))
		who = "grants"
	var/since = isnum(row["since"]) ? row["since"] : 0
	var/version = isnum(row["version"]) ? max(0, round(row["version"])) : 0
	. = list("modes" = modes, "who" = who, "since" = since, "version" = version)
	// Rank rows (faith_gods.dm) also name invocations taught on reaching the rank.
	if (islist(row["teach"]))
		var/list/teach = list()
		for (var/spell in row["teach"])
			if (divine_invocation_names_get()[spell] && !magic_repo_rite_spell(spell) && spell != "omen")
				teach |= spell
		if (teach.len)
			.["teach"] = teach

/proc/divine_permissions_save()
	var/list/L = islist(divine_permissions) ? divine_permissions : divine_permissions_load()
	return account_whole_file_save(account_shared_whole_file("divine_permissions.json", DIVINE_PERMISSIONS_FILE), json_encode(L))

// The policy row a god applies to everyone ("all"); null when the god has none.
/proc/divine_policy_of(god, scope = "all")
	var/list/L = divine_permissions_load()
	var/list/rows = L[god]
	return islist(rows) ? rows[scope] : null

// ---- Modes on a follower -------------------------------------------------------

// The invocation whose mode governs a use: repository rites follow the grant.
/proc/divine_mode_key(spell)
	return magic_repo_rite_spell(spell) ? "repository" : spell

// The mode a newly taught invocation starts with under the god's policy.
/mob/living/human/proc/divine_default_mode(spell, god)
	var/list/rank_row = faith_god_rank_row(god, faith_god_rank_for(god)) // faith_gods.dm: the row for their rank in a faith of this god
	if (rank_row)
		return rank_row["modes"][spell] == "ask" ? "ask" : "free"
	var/list/row = divine_policy_of(god)
	if (!row)
		return "free"
	if (row["who"] == "followers" && divine_joined_at < row["since"])
		return "free"
	var/list/modes = row["modes"]
	return modes[spell] == "ask" ? "ask" : "free"

// A policy the god applied to existing followers reaches this one here.
/mob/living/human/proc/divine_policy_catch_up()
	var/god = divine_book_key(divine_patron)
	var/list/row = god ? divine_policy_of(god) : null
	if (!row || row["who"] != "existing" || divine_policy_version >= row["version"])
		return
	divine_policy_version = row["version"]
	var/list/modes = row["modes"]
	divine_ask = list()
	for (var/spell in divine_known)
		if (modes[spell] == "ask")
			divine_ask += spell
	if (!divine_ask.len)
		divine_ask = null

/mob/living/human/proc/divine_ability_mode(spell)
	if (spell == "omen")
		return "ask"
	divine_policy_catch_up()
	return (islist(divine_ask) && (divine_mode_key(spell) in divine_ask)) ? "ask" : "free"

/mob/living/human/proc/divine_set_mode(spell, mode)
	spell = divine_mode_key(spell)
	if (mode == "ask")
		if (!islist(divine_ask))
			divine_ask = list()
		divine_ask |= spell
	else if (islist(divine_ask))
		divine_ask -= spell
		if (!divine_ask.len)
			divine_ask = null

// Called when a character takes a god (initiation or an accepted invitation).
/mob/living/human/proc/divine_joined(god)
	divine_joined_at = world.realtime
	faith_dormant_of = null // faith_gods.dm: any god taking them in wakes their gifts
	var/list/row = divine_policy_of(god)
	divine_policy_version = row ? row["version"] : 0
	divine_ask = null
	for (var/spell in divine_known)
		if (divine_default_mode(spell, god) == "ask")
			divine_set_mode(spell, "ask")
	taboo_on_joined() // taboo_thresholds.dm

// ---- Free uses -------------------------------------------------------------------

// The god sees free uses afterwards instead of being asked each time.
/proc/divine_note_free_use(datum/divine_use_request/R)
	var/mob/living/human/caster = R.covenant.caster
	var/god = R.covenant.deity_id
	var/atom/target = R.target
	// Two wordings: staff see keys, a God-role player only names (divine_god_role.dm).
	var/when = time2text(world.realtime, "DD Month hh:mm")
	var/used = divine_invocation_names_get()[R.spell_id]
	var/staff_line = "[when]: [caster.real_name] ([caster.ckey]) used [used]"
	var/god_line = "[when]: [caster.real_name] used [used]"
	if (target != caster)
		var/mob/M = target
		staff_line += " on [ismob(M) ? "[M.real_name] ([M.ckey ? M.ckey : "no player"])" : "[target]"]"
		god_line += " on [ismob(M) ? M.real_name : "[target]"]"
	if (!islist(divine_recent_uses))
		divine_recent_uses = list()
	if (!islist(divine_recent_uses[god]))
		divine_recent_uses[god] = list()
	var/list/lines = divine_recent_uses[god]
	lines += list(list("staff" = staff_line, "god" = god_line))
	if (lines.len > DIVINE_RECENT_USES_MAX)
		lines.Cut(1, lines.len - DIVINE_RECENT_USES_MAX + 1)
	for (var/client/C in divine_online_operators(caster.divine_patron))
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'>[caster.divine_patron]: [divine_staff_client(C) ? staff_line : god_line].</span>"))

#undef DIVINE_PERMISSIONS_FILE
#undef DIVINE_RECENT_USES_MAX
