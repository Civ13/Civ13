// Player houses in factions (Val, 2026-11-19 and 2026-11-29): factions take
// houses as members, not single characters. A house is the account behind a
// character, so every character an account plays in this land belongs to it.
// - The roster (faction_roster.dm) is keyed by house: a house holds one place
//   however many of its characters are in the faction.
// - Joining, leaving and the 24-hour rejoin cooldown move the whole house, and
//   all of a house's characters share its faction.
// - The leader's seat is held by the house. Whichever of its characters is in
//   the faction exercises it; faction permissions are granted to the house.
//   Titles and research roles stay with each character.
// Older saves keep working: a roster row under a character-slot key becomes
// its house's row, an account on several rosters keeps the one it played most
// recently, and an individual member is simply a one-character house.
// Nothing here sleeps.

#define FACTION_HOUSE_REJOIN_COOLDOWN (24 * 60 * 60 * 10)

// The house behind an owner key or account: the account with any character
// slot taken off. A key that is not a slot key is its own house.
/// Returns the house a player key belongs to, or the key itself when it has none.
/proc/faction_house_of_key(key)
	if (!istext(key) || !length(key))
		return null
	return owner_key_account(key) || key

/// Returns the house key of human H.
/proc/faction_house_key(mob/living/human/H)
	if (istype(H) && H.faction_barred) // faction_membership.dm
		return null
	return faction_house_of_key(faction_roster_account(H))

// TRUE when two owner keys or accounts belong to the same house. Older
// records may still hold a character-slot key.
/// Returns TRUE when keys a and b belong to the same house.
/proc/faction_house_same(a, b)
	var/house = faction_house_of_key(a)
	return house && house == faction_house_of_key(b)

// TRUE when A and B are characters of the same house.
/// Returns TRUE when humans A and B belong to the same house.
/proc/faction_house_shares(mob/living/human/A, mob/living/human/B)
	if (!istype(A) || !istype(B))
		return FALSE
	var/house = faction_house_key(A)
	return house && house == faction_house_key(B)

// The living characters of house in this world, online or not.
/// Returns the player characters belonging to house.
/proc/faction_house_characters(house)
	. = list()
	if (!house)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && faction_house_key(H) == house)
			. += H

// The house's display name: its registered name (player_houses.dm), else the
// surname of the character asked about. Never the BYOND key.
/// Returns the display name of house, using the bound player house record when there is one.
/proc/faction_house_name(house, mob/living/human/H)
	if (map && house)
		var/id = map.player_house_bound_id(house)
		var/list/record = id ? map.player_houses_state[id] : null
		if (islist(record) && istext(record["name"]) && length(record["name"]))
			return "House [record["name"]]"
	if (istype(H) && istext(H.real_name) && length(H.real_name))
		var/list/words = splittext(H.real_name, " ")
		return "House [words[words.len]]"
	return "Your house"

// The faction house is pledged to in this land: the roster it is on, or the
// one it played most recently if an older save left it on several.
/// Returns the faction that a house is pledged to, or null.
/obj/map_metadata/proc/faction_house_pledge(house)
	if (!house)
		return null
	var/list/rosters = faction_rosters()
	var/found = null
	var/seen = 0
	for (var/faction in rosters)
		if (!(faction in custom_civs))
			continue
		var/list/roster = faction_roster(faction)
		var/list/row = roster[house]
		if (islist(row) && (!found || row[2] > seen))
			found = faction
			seen = row[2]
	return found

// --- Rejoin cooldown --------------------------------------------------------

// house -> list(faction -> realtime the house may rejoin); created on first use.
/// Returns the saved list of house leave cooldowns, creating it when missing.
/obj/map_metadata/proc/faction_house_cooldowns()
	var/list/S = recruitment_state()
	if (!islist(S["house_left"]))
		S["house_left"] = list()
	return S["house_left"]

/// Returns TRUE when the house recently left faction and cannot rejoin yet.
/obj/map_metadata/proc/faction_house_rejoin_blocked(house, faction)
	if (!house || !faction)
		return FALSE
	var/list/cooldowns = faction_house_cooldowns()
	var/list/row = cooldowns[house]
	return islist(row) && isnum(row[faction]) && row[faction] > world.realtime

/// Records that the house left faction, starting its rejoin cooldown.
/obj/map_metadata/proc/faction_house_record_leave(house, faction)
	if (!house || !faction || faction == "none")
		return
	var/list/cooldowns = faction_house_cooldowns()
	var/list/row = cooldowns[house]
	if (!islist(row))
		row = list()
		cooldowns[house] = row
	row[faction] = world.realtime + FACTION_HOUSE_REJOIN_COOLDOWN

/// Renames a faction in the house cooldown records.
/obj/map_metadata/proc/faction_house_rename(old_name, new_name)
	var/list/cooldowns = faction_house_cooldowns()
	for (var/house in cooldowns)
		faction_rename_assoc_key(cooldowns[house], old_name, new_name)

// --- Older saves --------------------------------------------------------------

// Called by faction_roster_normalize before rows are checked. Rows under a
// character-slot key join their house's row (earliest join, latest visit),
// and a house on several rosters keeps only the one it played most recently,
// so every character of the house follows that faction when next played.
/// Normalizes faction rosters so entries are stored by house.
/obj/map_metadata/proc/faction_house_normalize()
	var/list/rosters = faction_rosters()
	for (var/faction in rosters)
		var/list/roster = rosters[faction]
		if (!islist(roster))
			continue
		for (var/key in roster.Copy())
			var/house = faction_house_of_key(key)
			if (!house || house == key)
				continue
			var/list/row = roster[key]
			roster -= key
			if (!faction_house_row_valid(row))
				continue
			var/list/kept = roster[house]
			if (faction_house_row_valid(kept))
				kept[1] = min(kept[1], row[1])
				kept[2] = max(kept[2], row[2])
			else
				roster[house] = list(row[1], row[2])
	var/list/best = list()
	for (var/faction in rosters)
		var/list/roster = rosters[faction]
		if (!islist(roster))
			continue
		for (var/house in roster)
			var/list/row = roster[house]
			if (!istext(house) || !faction_house_row_valid(row))
				continue
			var/list/best_row = best[house]
			if (!islist(best_row) || row[2] > best_row[2])
				best[house] = list(faction, row[2])
	for (var/faction in rosters)
		var/list/roster = rosters[faction]
		if (!islist(roster))
			continue
		for (var/house in roster.Copy())
			var/list/best_row = istext(house) ? best[house] : null
			if (islist(best_row) && best_row[1] != faction)
				roster -= house
	var/list/cooldowns = faction_house_cooldowns()
	for (var/house in cooldowns.Copy())
		var/list/row = cooldowns[house]
		if (!istext(house) || !islist(row))
			cooldowns -= house
			continue
		for (var/faction in row.Copy())
			if (!istext(faction) || !isnum(row[faction]) || row[faction] <= world.realtime)
				row -= faction
		if (!row.len)
			cooldowns -= house

/// Returns TRUE when row is a list of two numbers.
/proc/faction_house_row_valid(list/row)
	return islist(row) && row.len == 2 && isnum(row[1]) && isnum(row[2])

// --- Moving a house -----------------------------------------------------------

// Puts every living character of house into faction ("none" leaves). mover is
// the character who acted and is moved even without a house (a guest).
// cooldown records the rejoin cooldown on the factions the house leaves.
// The house's roster place follows. Returns the characters that changed.
/// Moves a house and its characters into faction, optionally starting a cooldown. Returns the list of those affected.
/obj/map_metadata/proc/faction_house_move(house, faction, mob/living/human/mover, cooldown = TRUE)
	. = list()
	if (!faction)
		faction = "none"
	var/list/kin = faction_house_characters(house)
	if (istype(mover) && !(mover in kin))
		kin += mover
	var/list/left = list()
	for (var/mob/living/human/H in kin)
		if (H.civilization == faction)
			continue
		if (H.civilization && H.civilization != "none")
			left |= H.civilization
			H.faction_depart(cooldown)
		H.clear_faction_privileges()
		H.civilization = faction
		. += H
		if (H != mover)
			if (faction == "none")
				to_chat(H, SPAN_NOTICE("Your house left its faction, so this character is no longer a member."))
			else
				to_chat(H, SPAN_NOTICE("Your house joined [faction], so this character is now one of its members."))
	if (!house)
		return
	for (var/old in left)
		if (cooldown)
			faction_house_record_leave(house, old)
	var/list/rosters = faction_rosters()
	for (var/other in rosters)
		if (other != faction)
			faction_roster_remove(other, house)
	if (faction != "none")
		faction_roster_add(faction, house)

// A character played whose house is pledged to another faction (an older
// save, or a new character): it takes the house's faction, with the house's
// permissions, and no rejoin cooldown, since the house did not move.
/// Makes H follow their house into faction. Returns TRUE when they changed faction.
/obj/map_metadata/proc/faction_house_follow(mob/living/human/H, faction)
	if (!istype(H) || !faction || H.civilization == faction)
		return FALSE
	var/house = faction_house_key(H)
	if (H.civilization && H.civilization != "none")
		H.faction_depart(FALSE)
	H.clear_faction_privileges()
	H.civilization = faction
	for (var/mob/living/human/K in faction_house_characters(house))
		if (K != H && K.civilization == faction && islist(K.faction_perms) && K.faction_perms.len >= 4)
			H.faction_perms = K.faction_perms.Copy()
			break
	faction_roster_add(faction, house)
	H.restore_faction_privilege_verbs()
	to_chat(H, SPAN_NOTICE("[faction_house_name(house, H)] is pledged to [faction], so this character is one of its members."))
	return TRUE

// Why house may not join faction now, or null. Checked for every character
// of the house, so a captive cannot be freed by another character joining.
/// Returns a message explaining why the house cannot join faction, or null when it may.
/obj/map_metadata/proc/faction_house_join_block(house, faction, allow_switch, mob/living/human/mover)
	if (!house)
		return null
	if (faction_house_rejoin_blocked(house, faction))
		return "Their house left [faction] recently and cannot rejoin yet."
	for (var/mob/living/human/H in faction_house_characters(house))
		if (H == mover)
			continue
		if (H.restrained())
			return "Someone of their house is held captive."
		if (!allow_switch && H.civilization && H.civilization != "none" && H.civilization != faction)
			return "Their house belongs to [H.civilization]; it must leave first."
	return null

// Sets one faction permission for H and every character of H's house in the
// same faction, with the verbs that come with it.
/// Sets permission index to value for this human and their house members.
/mob/living/human/proc/faction_house_set_perm(index, value)
	var/list/kin = map ? faction_house_characters(faction_house_key(src)) : list()
	if (!(src in kin))
		kin += src
	for (var/mob/living/human/H in kin)
		if (H.civilization != civilization)
			continue
		if (!islist(H.faction_perms) || H.faction_perms.len < 4)
			H.faction_perms = list(0,0,0,0)
		H.faction_perms[index] = value ? 1 : 0
		switch (index)
			if (2)
				if (value)
					H.make_commander()
				else
					H.remove_commander()
			if (3)
				if (value)
					H.make_title_changer()
				else
					H.remove_title_changer()

// Who belongs to the player's house here, and its faction, for the Player
// Houses verb.
/// Shows this human a summary of their house and its pledge.
/mob/living/human/proc/faction_house_summary()
	var/house = faction_house_key(src)
	if (!house || !map)
		return
	var/pledge = map.faction_house_pledge(house) || (civilization != "none" ? civilization : null)
	var/list/names = list()
	for (var/mob/living/human/H in faction_house_characters(house))
		names += H.real_name
	to_chat(src, SPAN_NOTICE("[faction_house_name(house, src)]: [names.len ? jointext(names, ", ") : real_name]. [pledge ? "The house is a member of [pledge]." : "The house belongs to no faction."] Your house joins and leaves factions together."))

#undef FACTION_HOUSE_REJOIN_COOLDOWN
