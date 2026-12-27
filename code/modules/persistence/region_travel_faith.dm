// A character's religion and everything a god gave them travel between
// regions: the faith, clergy rank and title; the patron god, taught
// invocations, which of them need approval, and the day's spent slot; apostate state; taboo acts,
// titles and Stain; attunement and
// communion rests; a god-granted true form. Cleaned on both sides: an entry
// the destination does not know is dropped, never the character.
//
// Altars stand in one land, so the spots a character dedicated there are set
// aside under that land's region id when they leave and handed back when they
// return. Repositories may travel (a worn or carried one goes as an item), so
// each kept repository id carries the land it was last seen in, or "carried"
// when it goes with the character; one in another land is never judged lost.
// Kept repositories and dedicated altars elsewhere still count against the
// character's limits. A tied character's tie id travels too, so ties on them
// hold, and ties on them in the land they leave wait for their return.
//
// Hidden mechanic (the "divine" block): keep it out of changelog lines and
// the wiki. The "faith" block is the public religion.

#define REGION_TRAVEL_FAITH_TEXT 64
#define REGION_TRAVEL_DIVINE_IDS 40     // ids in any one carried list
#define REGION_TRAVEL_DIVINE_LANDS 40   // regions with set-aside repositories or altars

/mob/living/human/var/list/magic_elsewhere = null // saved: region id -> list("kept", "registered", "altars") left in that land

/proc/region_travel_faith_text(value, max_length = REGION_TRAVEL_FAITH_TEXT)
	return istext(value) && length(value) && length(value) <= max_length

/proc/region_travel_faith_colour(value)
	return istext(value) && length(value) == 7 && copytext(value, 1, 2) == "#"

// Short text ids, unique, at most max_entries (only those in allowed when given).
/proc/region_travel_faith_ids(value, list/allowed = null, max_entries = REGION_TRAVEL_DIVINE_IDS, max_length = REGION_TRAVEL_FAITH_TEXT)
	. = list()
	if (!islist(value))
		return
	for (var/id in value)
		if (length(.) >= max_entries)
			break
		if (region_travel_faith_text(id, max_length) && !(id in .) && (!allowed || (id in allowed)))
			. += id

// id -> number, ids as above, numbers clamped to [0, high].
/proc/region_travel_faith_numbers(value, list/allowed, high)
	. = list()
	if (!islist(value))
		return
	for (var/id in value)
		if (length(.) >= REGION_TRAVEL_DIVINE_IDS)
			break
		var/n = value[id]
		if (region_travel_faith_text(id) && (!allowed || (id in allowed)) && isnum(n))
			.[id] = clamp(n, 0, high)

/proc/region_travel_faith_time(value)
	return isnum(value) ? clamp(value, 0, 1e12) : 0

// ---------- the public religion ----------

/proc/region_travel_faith_clean(list/F)
	. = list()
	if (!islist(F))
		return
	if (region_travel_faith_text(F["religion"]) && F["religion"] != "none")
		.["religion"] = F["religion"]
		for (var/field in list("type", "style"))
			if (region_travel_faith_text(F[field], 32))
				.[field] = F[field]
		if (region_travel_faith_text(F["clergy"], 32))
			.["clergy"] = F["clergy"]
		if (F["leader"] == 1)
			.["leader"] = 1
		if (F["rank"] in list("member", "novice", "clergy", "head"))
			.["rank"] = F["rank"]
		if (region_travel_faith_text(F["title"], 32))
			.["title"] = F["title"]
		if (isnum(F["uplifted"]) && F["uplifted"] > 0)
			.["uplifted"] = region_travel_faith_time(F["uplifted"]) // faith_worship.dm
		// How the faith looks, so a land that has never heard of it can know it.
		var/list/look = F["look"]
		if (islist(look) && region_travel_faith_text(look["focus"], 32) && region_travel_faith_text(look["symbol"], 32) \
			&& region_travel_faith_colour(look["color1"]) && region_travel_faith_colour(look["color2"]) && region_travel_faith_text(look["clergy"], 32))
			.["look"] = list("focus" = look["focus"], "symbol" = look["symbol"], "color1" = look["color1"], "color2" = look["color2"], "clergy" = look["clergy"])
	if (isnum(F["insight"]) && F["insight"] > 0)
		.["insight"] = region_travel_faith_time(F["insight"]) // faith_offering.dm: an heir's blessing
	var/list/points = faith_points_clean(F["points"]) // faith_houses.dm
	if (points)
		.["points"] = points
	if (isnum(F["offering_seen_at"]) && F["offering_seen_at"] > 0)
		.["offering_seen_at"] = region_travel_faith_time(F["offering_seen_at"]) // faith_offering.dm
	if (isnum(F["offering_played"]) && F["offering_played"] > 0)
		.["offering_played"] = clamp(round(F["offering_played"]), 0, 1e9)
	if (region_travel_faith_text(F["burial_faction_seen"]))
		.["burial_faction_seen"] = F["burial_faction_seen"] // death_burial.dm
	if (isnum(F["burial_faction_since"]) && F["burial_faction_since"] > 0)
		.["burial_faction_since"] = region_travel_faith_time(F["burial_faction_since"])

/mob/living/human/proc/region_travel_faith()
	var/list/F = list()
	if (istext(religion) && religion != "none")
		F["religion"] = religion
		F["type"] = religion_type
		F["style"] = religion_style
		F["title"] = religious_title
		if (religious_clergy)
			F["clergy"] = religious_clergy
		if (religious_leader)
			F["leader"] = 1
		F["rank"] = faith_rank_now() // faith_ranks.dm
		if (faith_uplifted_at)
			F["uplifted"] = faith_uplifted_at
		var/list/row = faith_get(religion) // faith_registry.dm
		if (row)
			F["look"] = list("focus" = row["focus"], "symbol" = row["symbol"], "color1" = row["color1"], "color2" = row["color2"], "clergy" = row["style"])
	if (inheritors_insight_until > world.realtime)
		F["insight"] = inheritors_insight_until
	if (islist(faith_points))
		F["points"] = faith_points
	if (offering_seen_at > 0)
		F["offering_seen_at"] = offering_seen_at
	if (offering_played > 0)
		F["offering_played"] = offering_played
	if (istext(burial_faction_seen) && length(burial_faction_seen))
		F["burial_faction_seen"] = burial_faction_seen
	if (burial_faction_since > 0)
		F["burial_faction_since"] = burial_faction_since
	F = region_travel_faith_clean(F)
	return F.len ? F : null

/mob/living/human/proc/region_travel_restore_faith(list/F)
	F = region_travel_faith_clean(F)
	if (!F.len)
		return
	inheritors_insight_until = F["insight"] ? F["insight"] : 0
	faith_points = F["points"]
	if (F["offering_seen_at"])
		offering_seen_at = F["offering_seen_at"]
	if (F["offering_played"])
		offering_played = F["offering_played"]
	if (F["burial_faction_seen"])
		burial_faction_seen = F["burial_faction_seen"]
	if (F["burial_faction_since"])
		burial_faction_since = F["burial_faction_since"]
	if (!F["religion"])
		return
	religion = F["religion"]
	religion_type = F["type"] ? F["type"] : "none"
	religion_style = F["style"] ? F["style"] : "none"
	religious_clergy = F["clergy"] ? F["clergy"] : FALSE
	religious_leader = F["leader"] == 1
	religious_title = F["title"] ? F["title"] : ""
	faith_rank = F["rank"]
	faith_uplifted_at = F["uplifted"] ? F["uplifted"] : 0
	// A faith this land has never heard of (a lone server, or a registry not
	// shared with the land they came from) is known from the traveller.
	var/list/look = F["look"]
	if (islist(look) && !religion_name_registered(religion))
		faith_register(religion, look["focus"], look["clergy"], look["symbol"], look["color1"], look["color2"], religious_leader ? src : null)
	faith_sync() // faith_ranks.dm: rank changes and steps made while they were away

// ---------- what a god gave them (hidden) ----------

/proc/region_travel_divine_clean(list/D)
	. = list()
	if (!islist(D))
		return
	if (region_travel_faith_text(D["patron"]))
		.["patron"] = D["patron"]
	var/list/known = region_travel_faith_ids(D["known"], divine_invocation_names_get())
	if (known.len || ("patron" in .))
		.["known"] = known
	// Uses that need the god's approval, and the policy last applied (divine_permissions.dm).
	var/list/ask = region_travel_faith_ids(D["ask"], divine_invocation_names_get())
	if (ask.len)
		.["ask"] = ask
	if (isnum(D["joined_at"]) && D["joined_at"] > 0)
		.["joined_at"] = region_travel_faith_time(D["joined_at"])
	if (isnum(D["policy_version"]) && D["policy_version"] > 0)
		.["policy_version"] = clamp(round(D["policy_version"]), 0, 1e9)
	if (D["spent"] == 1)
		.["spent"] = 1
	if (isnum(D["spent_at"]) && D["spent_at"] > 0)
		.["spent_at"] = region_travel_faith_time(D["spent_at"])
	// Apostates (arcane_apostate.dm).
	if (D["renounced"] == 1)
		.["renounced"] = 1
	var/list/days = god_might_days_clean(D["faith_days"]) // god_might.dm
	if (days)
		.["faith_days"] = days
	for (var/field in list("link_cid", "link_ip"))
		if (region_travel_faith_text(D[field], 32))
			.[field] = D[field]
	var/list/sanctity = faith_sanct_travel_clean(D["sanctity"]) // faith_sanctity.dm
	if (sanctity.len)
		.["sanctity"] = sanctity
	var/list/favour = divine_favour_clean(D["favour"]) // divine_favour.dm
	if (favour)
		.["favour"] = favour
	if (isnum(D["offered_day"]) && D["offered_day"] > 0 && isnum(D["offered_today"]) && D["offered_today"] > 0)
		.["offered_day"] = clamp(round(D["offered_day"]), 0, 1e9)
		.["offered_today"] = clamp(round(D["offered_today"]), 0, 100000)
	var/list/marks = divine_marks_clean(D["marks"]) // divine_avatar.dm
	if (marks)
		.["marks"] = marks
	var/list/gifts = divine_gifts_clean(D["gifts"]) // divine_domains.dm
	if (gifts)
		.["gifts"] = gifts
	var/list/drafts = spellwork_clean_drafts(D["spellwork_drafts"]) // spellwork_engine.dm
	if (drafts)
		.["spellwork_drafts"] = drafts
	if (region_travel_faith_text(D["renounced_by"]))
		.["renounced_by"] = D["renounced_by"]
	if (region_travel_faith_text(D["faith_dormant"]))
		.["faith_dormant"] = D["faith_dormant"] // faith_gods.dm: gifts asleep since they left their god's faith
	if (region_travel_faith_text(D["apostate_of"]))
		.["apostate_of"] = D["apostate_of"]
		.["apostate_at"] = region_travel_faith_time(D["apostate_at"])
		var/list/uses = region_travel_faith_numbers(D["apostate_uses"], arcane_apostate_keepable_get(), 1000)
		if (uses.len)
			.["apostate_uses"] = uses
		var/list/fades = region_travel_faith_numbers(D["apostate_fades"], arcane_apostate_keepable_get(), 1e12)
		if (fades.len)
			.["apostate_fades"] = fades
	// Attunement and communion rests (arcane_materials.dm, arcane_spirits.dm).
	if (isnum(D["gathers"]) && D["gathers"] > 0)
		.["gathers"] = clamp(round(D["gathers"]), 0, 1000)
		.["gathers_since"] = region_travel_faith_time(D["gathers_since"])
	if (isnum(D["communed_at"]) && D["communed_at"] > 0)
		.["communed_at"] = region_travel_faith_time(D["communed_at"])
	// Taboo acts, titles and Stain (taboo_core.dm).
	var/list/taboo = taboo_travel_clean(D["taboo"])
	if (taboo)
		.["taboo"] = taboo
	// A god-granted true form (heteromorph.dm).
	var/datum/heteromorph/K = heteromorph_kind(D["form"])
	if (K)
		.["form"] = K.id
		.["form_colour"] = (islist(K.colours) && (D["form_colour"] in K.colours)) ? D["form_colour"] : K.default_colour()
		if (region_travel_faith_text(D["form_by"], 32))
			.["form_by"] = D["form_by"]
		if (isnum(D["form_cooldown"]) && D["form_cooldown"] > 0)
			.["form_cooldown"] = region_travel_faith_time(D["form_cooldown"])
	// Repositories kept and tied to (repository.dm), wherever they stand.
	for (var/field in list("kept", "registered"))
		var/list/ids = region_travel_faith_ids(D[field])
		if (ids.len)
			.[field] = ids
	// Where each kept repository was last seen (repository.dm).
	if (islist(D["repo_lands"]))
		var/list/repo_lands = list()
		for (var/id in D["repo_lands"])
			if (repo_lands.len >= REGION_TRAVEL_DIVINE_IDS)
				break
			if (region_travel_faith_text(id) && region_travel_faith_text(D["repo_lands"][id], 32))
				repo_lands[id] = D["repo_lands"][id]
		if (repo_lands.len)
			.["repo_lands"] = repo_lands
	if (region_travel_faith_text(D["tie_id"], 32))
		.["tie_id"] = D["tie_id"]
	// Altars left standing in other lands, by region id.
	if (islist(D["elsewhere"]))
		var/list/lands = list()
		for (var/region in D["elsewhere"])
			if (lands.len >= REGION_TRAVEL_DIVINE_LANDS)
				break
			var/list/held = region_travel_divine_land_clean(D["elsewhere"][region])
			if (region_travel_faith_text(region, 32) && held)
				lands[region] = held
		if (lands.len)
			.["elsewhere"] = lands

/proc/region_travel_divine_land_clean(list/L)
	if (!islist(L))
		return null
	. = list()
	for (var/field in list("kept", "registered", "altars"))
		var/list/ids = region_travel_faith_ids(L[field])
		if (ids.len)
			.[field] = ids
	if (!length(.))
		return null

// What is set aside in every land once this one's altars are added under its
// region id. The character itself is left unchanged, so
// a trip that never leaves sets nothing aside twice.
/mob/living/human/proc/region_travel_divine_lands()
	. = islist(magic_elsewhere) ? magic_elsewhere.Copy() : list()
	var/region = shard_group && shard_group.enabled ? shard_group.region : null
	if (!region_travel_faith_text(region, 32))
		return
	var/list/held = region_travel_divine_land_clean(list("altars" = arcane_altar_spots))
	if (held)
		.[region] = held
	else
		. -= region

// Hands back what was set aside in this land, if anything.
/mob/living/human/proc/region_travel_divine_take_back()
	var/region = shard_group && shard_group.enabled ? shard_group.region : null
	if (!islist(magic_elsewhere) || !region || !islist(magic_elsewhere[region]))
		return
	var/list/held = magic_elsewhere[region]
	magic_elsewhere -= region
	if (!magic_elsewhere.len)
		magic_elsewhere = null
	// Repository ids set aside by the first version of this file rejoin the lists.
	if (held["kept"])
		magic_kept_repos = (islist(magic_kept_repos) ? magic_kept_repos : list()) | held["kept"]
	if (held["registered"])
		magic_registered_repos = (islist(magic_registered_repos) ? magic_registered_repos : list()) | held["registered"]
	if (held["altars"])
		arcane_altar_spots = held["altars"].Copy()

// Repositories kept and altars dedicated in other lands.
/mob/living/human/proc/magic_elsewhere_count(field)
	. = 0
	var/here = shard_group && shard_group.enabled ? shard_group.region : null
	for (var/region in magic_elsewhere)
		var/list/held = magic_elsewhere[region]
		if (region != here && islist(held) && islist(held[field]))
			. += length(held[field])

// Where each kept repository is as this character leaves: "carried" when it
// goes with them, this land when it stands here, else as last recorded.
/mob/living/human/proc/region_travel_repo_lands()
	. = list()
	var/here = magic_region_here() // repository.dm
	for (var/id in magic_kept_repos)
		var/obj/O = magic_repo_find(id)
		if (O && (O in GetAllContents()))
			.[id] = "carried"
		else if (O && here)
			.[id] = here
		else if (islist(magic_repo_lands) && istext(magic_repo_lands[id]))
			.[id] = magic_repo_lands[id]

/mob/living/human/proc/region_travel_divine()
	magic_tie_mark_away(src) // repository_ties.dm
	var/list/D = list("kept" = magic_kept_repos, "registered" = magic_registered_repos, "repo_lands" = region_travel_repo_lands(), "tie_id" = magic_tie_id, "patron" = divine_patron, "known" = divine_known, "spent_at" = divine_spent_realtime,
		"ask" = divine_ask, "joined_at" = divine_joined_at, "policy_version" = divine_policy_version,
		"apostate_of" = arcane_apostate_of, "apostate_at" = arcane_apostate_at, "apostate_uses" = arcane_apostate_uses, "apostate_fades" = arcane_apostate_fades,
		"gathers" = arcane_gathers_spent, "gathers_since" = arcane_gathers_since, "communed_at" = arcane_communed_at,
		"form" = heteromorph_id, "form_colour" = heteromorph_colour, "form_by" = heteromorph_granted_by, "form_cooldown" = heteromorph_cooldown_until,
		"elsewhere" = region_travel_divine_lands(), "taboo" = taboo_travel())
	if (divine_slot_spent)
		D["spent"] = 1
	if (arcane_renounced)
		D["renounced"] = 1
	if (faith_dormant_of)
		D["faith_dormant"] = faith_dormant_of
	D["faith_days"] = faith_days // god_might.dm: play time, worship and conduct by day
	D["link_cid"] = faith_link_cid
	D["link_ip"] = faith_link_ip
	D["sanctity"] = faith_sanct_travel() // faith_sanctity.dm: sanctity, penance and penitence
	D["favour"] = divine_favour_now() // divine_favour.dm
	if (divine_offered_today > 0 && divine_offered_day > 0)
		D["offered_day"] = divine_offered_day
		D["offered_today"] = divine_offered_today
	D["renounced_by"] = divine_renounced_by
	D["marks"] = divine_marks // divine_avatar.dm: defiler marks
	D["gifts"] = divine_gifts // divine_domains.dm
	D["spellwork_drafts"] = spellwork_drafts // spellwork_engine.dm
	D = region_travel_divine_clean(D)
	return D.len ? D : null

/mob/living/human/proc/region_travel_restore_divine(list/D)
	D = region_travel_divine_clean(D)
	if (D["patron"])
		divine_patron = D["patron"]
		divine_known = D["known"]
	divine_ask = D["ask"]
	divine_joined_at = D["joined_at"] ? D["joined_at"] : 0
	divine_policy_version = D["policy_version"] ? D["policy_version"] : 0
	divine_slot_spent = D["spent"] == 1
	divine_spent_realtime = D["spent_at"] ? D["spent_at"] : 0
	arcane_renounced = D["renounced"] == 1
	faith_dormant_of = D["faith_dormant"]
	faith_days = D["faith_days"]
	faith_link_cid = D["link_cid"]
	faith_link_ip = D["link_ip"]
	faith_sanct_restore(D["sanctity"])
	divine_favour = D["favour"] // divine_favour.dm
	if (D["offered_day"] && D["offered_today"])
		divine_offered_day = D["offered_day"]
		divine_offered_today = D["offered_today"]
	divine_renounced_by = D["renounced_by"]
	divine_marks = D["marks"] // divine_avatar.dm
	divine_gifts = D["gifts"] // divine_domains.dm
	spellwork_drafts = D["spellwork_drafts"] // spellwork_engine.dm
	if (D["apostate_of"])
		arcane_apostate_of = D["apostate_of"]
		arcane_apostate_at = D["apostate_at"]
		arcane_apostate_uses = D["apostate_uses"]
		arcane_apostate_fades = D["apostate_fades"]
	if (D["gathers"])
		arcane_gathers_spent = D["gathers"]
		arcane_gathers_since = D["gathers_since"]
	if (D["communed_at"])
		arcane_communed_at = D["communed_at"]
	if (D["form"])
		heteromorph_id = D["form"]
		heteromorph_colour = D["form_colour"]
		heteromorph_granted_by = D["form_by"]
		heteromorph_cooldown_until = D["form_cooldown"] ? D["form_cooldown"] : 0
	if (D["kept"])
		magic_kept_repos = D["kept"]
	if (D["registered"])
		magic_registered_repos = D["registered"]
	if (D["repo_lands"])
		magic_repo_lands = D["repo_lands"]
	if (D["tie_id"])
		magic_tie_id = D["tie_id"]
	if (D["elsewhere"])
		magic_elsewhere = D["elsewhere"]
	taboo_travel_restore(D["taboo"]) // taboo_core.dm
	region_travel_divine_take_back()
	divine_refresh_verbs() // covenant.dm

#undef REGION_TRAVEL_FAITH_TEXT
#undef REGION_TRAVEL_DIVINE_IDS
#undef REGION_TRAVEL_DIVINE_LANDS
