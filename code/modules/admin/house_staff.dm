// Houses (Admin tab): staff view of player houses in this land
// (faction_houses.dm, docs/player-houses.md "Staff tools"). Lists every house the land
// knows, its characters, faction, roster place, leadership, offices and
// rejoin cooldowns. Staff can clear a house's rejoin cooldown, take a house
// out of its faction, or put a house into a faction (past the member limit).
// Every act needs a reason and is logged, and the faction's recruitment audit
// records it. Moves use faction_house_move(), so a house's characters always
// share its faction. Nothing here sleeps except the prompts, which recheck.

#define HOUSE_STAFF_REASON_MAX 200

// The houses this land knows: on a roster, under a cooldown, or with a living
// character here. Sorted by display name.
/// Returns the list of house names known to staff tools, from faction rosters and house cooldowns.
/obj/map_metadata/proc/house_staff_keys()
	var/list/keys = list()
	var/list/rosters = faction_rosters()
	for (var/faction in rosters)
		if (!(faction in custom_civs))
			continue
		for (var/house in faction_roster(faction))
			keys |= house
	var/list/cooldowns = faction_house_cooldowns()
	for (var/house in cooldowns)
		var/list/row = cooldowns[house]
		if (!islist(row))
			continue
		for (var/faction in row)
			if (isnum(row[faction]) && row[faction] > world.realtime)
				keys |= house
				break
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD)
			continue
		var/house = faction_house_key(H)
		if (house)
			keys |= house
	return keys

// One row per house for the panel:
// list("house" = key, "name" = display name, "faction" = pledge or null,
//      "joined" = realtime or 0, "seen" = realtime or 0, "leader" = TRUE/FALSE,
//      "offices" = list(office names), "characters" = list(list(name, online, faction)),
//      "cooldowns" = list(faction = hours left))
/// Returns one row of staff-facing data for each known house, including its members, pledge and cooldowns.
/obj/map_metadata/proc/house_staff_rows()
	var/list/rows = list()
	var/list/cooldowns = faction_house_cooldowns()
	for (var/house in house_staff_keys())
		var/list/kin = faction_house_characters(house)
		var/mob/living/human/first = kin.len ? kin[1] : null
		var/faction = faction_house_pledge(house)
		var/list/roster_row = faction ? faction_roster(faction)[house] : null
		var/list/characters = list()
		var/leader = FALSE
		var/list/offices = list()
		for (var/mob/living/human/H in kin)
			characters += list(list(H.real_name, H.client ? TRUE : FALSE, H.civilization && H.civilization != "none" ? H.civilization : null))
			if (faction && H.civilization == faction)
				if (is_faction_leader(H, faction))
					leader = TRUE
				offices |= offices_held(H)
		var/list/left = list()
		var/list/cool = cooldowns[house]
		if (islist(cool))
			for (var/f in cool)
				if (isnum(cool[f]) && cool[f] > world.realtime)
					left[f] = max(1, round((cool[f] - world.realtime) / 36000))
		rows += list(list("house" = house, "name" = faction_house_name(house, first), "faction" = faction,
			"joined" = islist(roster_row) ? roster_row[1] : 0, "seen" = islist(roster_row) ? roster_row[2] : 0,
			"leader" = leader, "offices" = offices, "characters" = characters, "cooldowns" = left))
	return sortTim(rows, /proc/house_staff_row_cmp)

/// Comparison function that orders house staff rows by name and house. Used for sorting.
/proc/house_staff_row_cmp(list/a, list/b)
	return sorttext(b["name"] + "|" + b["house"], a["name"] + "|" + a["house"])

// --- Acts ------------------------------------------------------------------------

// Clears house's rejoin cooldown for faction, on the house and its characters.
/// Clears the cooldown that keeps house from rejoining faction. Returns TRUE when something was cleared.
/obj/map_metadata/proc/house_staff_clear_cooldown(house, faction)
	if (!istext(house) || !istext(faction))
		return FALSE
	var/list/cooldowns = faction_house_cooldowns()
	var/list/row = cooldowns[house]
	var/cleared = FALSE
	if (islist(row) && (faction in row))
		row -= faction
		cleared = TRUE
		if (!row.len)
			cooldowns -= house
	for (var/mob/living/human/H in faction_house_characters(house))
		for (var/list/entry in H.left_factions.Copy())
			if (entry.len >= 2 && entry[1] == faction)
				H.left_factions -= list(entry)
				cleared = TRUE
	return cleared

// Takes house out of its faction (no rejoin cooldown) or puts it into faction.
// Returns the faction it left, "" if it had none, or null if nothing changed.
/// Moves house to faction (or to none). Returns null if the move is invalid or changes nothing, otherwise a result describing the move.
/obj/map_metadata/proc/house_staff_move(house, faction)
	if (!istext(house) || !length(house))
		return null
	if (!faction)
		faction = "none"
	if (faction != "none" && !(faction in custom_civs))
		return null
	var/old = faction_house_pledge(house)
	if ((old || "none") == faction)
		return null
	faction_house_move(house, faction, null, FALSE)
	if (faction == "none")
		var/list/rosters = faction_rosters()
		for (var/other in rosters)
			faction_roster_remove(other, house)
	return old || ""

/// Asks M for a reason (trimmed to the maximum length) for a house action. Returns null if empty.
/proc/house_staff_reason(mob/M, title)
	var/reason = input(M, "Why? This goes in the admin log and the faction's audit.", title) as text|null
	reason = trim(copytext(replacetext(replacetext(reason || "", "\n", " "), "\t", " "), 1, HOUSE_STAFF_REASON_MAX + 1))
	return length(reason) ? reason : null

// --- Verb ------------------------------------------------------------------------

/// Admin verb showing every player house with its characters, faction and cooldowns, with controls to clear or move one.
/datum/admins/proc/house_staff_panel()
	set category = "Admin"
	set name = "Houses"
	set desc = "See every player house in this land, its characters, faction and cooldowns; clear a cooldown or move a house."
	if (!check_rights(R_ADMIN)) return
	var/mob/M = usr
	if (!M || !M.client || !map) return
	var/obj/map_metadata/land = map
	var/list/rows = land.house_staff_rows()
	var/datum/browser/popup = new(M, "house_staff", "Houses", 860, 520)
	popup.add_head_content(house_staff_style())
	popup.set_content(house_staff_html(rows))
	popup.open(FALSE)
	if (!rows.len)
		return
	var/list/houses = list()
	for (var/list/R in rows)
		houses["[R["name"]] ([R["house"]])"] = R["house"]
	var/pick = WWinput(M, "Which house?", "Houses", "Cancel", houses + "Cancel")
	var/house = houses[pick]
	if (!house || !M.client || !check_rights(R_ADMIN) || land != map)
		return
	var/faction = land.faction_house_pledge(house)
	var/list/acts = list()
	var/list/cool = land.faction_house_cooldowns()[house]
	if (islist(cool) && cool.len)
		acts += "Clear a rejoin cooldown"
	if (faction)
		acts += "Remove from [faction]"
	acts += list("Put into a faction", "Cancel")
	var/act = WWinput(M, "What should staff do with [pick]?", "Houses", "Cancel", acts)
	if (!act || act == "Cancel" || !(act in acts) || !M.client || !check_rights(R_ADMIN) || land != map)
		return
	var/target = null
	if (act == "Clear a rejoin cooldown")
		var/list/factions = list()
		for (var/f in cool)
			factions += f
		target = WWinput(M, "Clear the cooldown for which faction?", "Houses", "Cancel", factions + "Cancel")
		if (!target || target == "Cancel" || !(target in factions))
			return
	else if (act == "Put into a faction")
		var/list/factions = list()
		for (var/f in land.custom_civs)
			if (f != faction)
				factions += f
		if (!factions.len)
			to_chat(M, SPAN_WARNING("There is no other faction in this land."))
			return
		target = WWinput(M, "Put the house into which faction? This ignores its member limit and any cooldown.", "Houses", "Cancel", factions + "Cancel")
		if (!target || target == "Cancel" || !(target in factions))
			return
	var/reason = house_staff_reason(M, "Houses")
	if (!reason || !M.client || !check_rights(R_ADMIN) || land != map)
		return
	var/what = null
	switch (act)
		if ("Clear a rejoin cooldown")
			if (land.house_staff_clear_cooldown(house, target))
				what = "cleared the rejoin cooldown of house [house] for [target]"
				land.recruitment_audit(target, "Staff cleared a house's rejoin cooldown: [reason]", house)
		if ("Put into a faction")
			var/old = land.house_staff_move(house, target)
			if (!isnull(old))
				what = "put house [house] into [target][length(old) ? " from [old]" : ""]"
				land.recruitment_audit(target, "Staff put a house into the faction: [reason]", house)
				if (length(old))
					land.recruitment_audit(old, "Staff moved a house out of the faction: [reason]", house)
		else
			var/old = land.house_staff_move(house, "none")
			if (length(old))
				what = "removed house [house] from [old]"
				land.recruitment_audit(old, "Staff removed a house from the faction: [reason]", house)
	if (!what)
		to_chat(M, SPAN_WARNING("Nothing changed; the house may have moved meanwhile."))
		return
	log_admin("[key_name(M)] [what]. Reason: [reason]")
	message_admins("[key_name_admin(M)] [html_encode(what)]. Reason: [html_encode(reason)]")

#undef HOUSE_STAFF_REASON_MAX
