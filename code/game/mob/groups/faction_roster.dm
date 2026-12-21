// Faction rosters, member limits and member starts (docs/land-stages.md,
// "Faction members"). Val's rules (2026-11-14):
// - A faction has a member limit. It grows with the faction's hall and
//   colonies (faction_hall.dm), up to the server's FACTION_MEMBER_LIMIT.
// - Joining a faction in character puts the player's account on its roster.
//   From then on that account's new characters may start with the faction.
// - Nobody may start with a faction before joining it in play.
//
// The roster counts accounts, alive or waiting to start again, so a limit
// holds through deaths. Leaving the faction takes the account off; an account
// that has not played a member for FACTION_ROSTER_IDLE_DAYS drops off, so
// inactive accounts do not fill a faction. Rosters and leader-set limits live
// in map.faction_recruitment (durable, keyed by faction name, renamed with it).
//
// Member starts, stations and the leader verb are in faction_start.dm.
// Nothing here sleeps.

/// Returns the default maximum number of faction members.
/proc/faction_member_limit_default()
	return config && isnum(config.faction_member_limit) ? config.faction_member_limit : 50

/// Returns how long a roster member may be idle before removal, in deciseconds.
/proc/faction_roster_idle_time()
	var/days = config && isnum(config.faction_roster_idle_days) ? config.faction_roster_idle_days : 14
	return days * 24 * 60 * 60 * 10

// The account a character's membership belongs to, or null (guests have none).
/// Returns the roster account name of H, or null.
/proc/faction_roster_account(mob/living/human/H)
	if (!istype(H))
		return null
	if (H.persistence_owner_ckey)
		return H.persistence_owner_ckey
	if (H.client && !IsGuestKey(H.client.key))
		return H.client.owner_key()
	return null

// faction -> list(account -> list(joined, seen)); created on first use.
/// Returns the saved faction rosters, creating them when missing.
/obj/map_metadata/proc/faction_rosters()
	var/list/S = recruitment_state()
	if (!islist(S["rosters"]))
		S["rosters"] = list()
	return S["rosters"]

/// Returns the saved per-faction member limits, creating them when missing.
/obj/map_metadata/proc/faction_limits()
	var/list/S = recruitment_state()
	if (!islist(S["limits"]))
		S["limits"] = list()
	return S["limits"]

// Drops malformed roster rows and limits (a damaged save is never trusted).
/// Repairs the saved rosters, converting old entries to house rows.
/obj/map_metadata/proc/faction_roster_normalize()
	// Older saves: slot rows become house rows, one roster per house.
	faction_house_normalize()
	var/list/rosters = faction_rosters()
	for (var/faction in rosters.Copy())
		var/list/roster = rosters[faction]
		if (!istext(faction) || !islist(roster))
			rosters -= faction
			continue
		for (var/account in roster.Copy())
			var/list/row = roster[account]
			if (!istext(account) || ckey(account) != account || !islist(row) || row.len != 2 || !isnum(row[1]) || !isnum(row[2]))
				roster -= account
	var/list/limits = faction_limits()
	for (var/faction in limits.Copy())
		if (!istext(faction) || !isnum(limits[faction]) || limits[faction] < 1 || limits[faction] != round(limits[faction]))
			limits -= faction
	colony_normalize()
	faction_seal_normalize()
	treasury_normalize()
	land_normalize()
	office_normalize()
	justice_normalize()
	bill_normalize()
	papers_normalize()
	treaty_normalize()
	stockpile_normalize()
	faction_labour_normalize()

// The faction's roster with idle accounts removed.
/// Returns the faction's roster after dropping malformed or long idle entries.
/obj/map_metadata/proc/faction_roster(faction)
	var/list/rosters = faction_rosters()
	var/list/roster = rosters[faction]
	if (!islist(roster))
		return list()
	var/cutoff = world.realtime - faction_roster_idle_time()
	for (var/account in roster.Copy())
		var/list/row = roster[account]
		if (!islist(row) || row.len != 2 || !isnum(row[2]) || row[2] < cutoff)
			roster -= account
	return roster

// The server ceiling, what the faction's hall and colonies support
// (faction_hall.dm), and any lower limit its leader set.
/// Returns the highest member count the faction may have, from the default and its infrastructure.
/obj/map_metadata/proc/faction_member_cap(faction)
	return min(faction_member_limit_default(), faction_infrastructure_limit(faction))

/// Returns the member limit of a faction, honouring any lower limit it set.
/obj/map_metadata/proc/faction_member_limit(faction)
	var/limit = faction_member_cap(faction)
	var/list/limits = faction_limits()
	if (isnum(limits[faction]))
		limit = min(limit, limits[faction])
	return limit

// Roster places belong to houses (faction_houses.dm): a character-slot key
// asks about its house.
/// Returns TRUE when the account's house is on the faction's roster.
/obj/map_metadata/proc/faction_on_roster(faction, account)
	account = faction_house_of_key(account)
	if (!account)
		return FALSE
	var/list/roster = faction_roster(faction)
	return islist(roster[account])

// TRUE when account may not take a new place in faction: the roster is at
// its limit and the account is not already on it.
/// Returns TRUE when the faction is at its member limit and the account is not already on its roster.
/obj/map_metadata/proc/faction_full_for(faction, account)
	account = faction_house_of_key(account)
	if (faction_on_roster(faction, account))
		return FALSE
	var/list/roster = faction_roster(faction)
	return roster.len >= faction_member_limit(faction)

/// Adds the account's house to the faction roster. Returns FALSE when the arguments are invalid.
/obj/map_metadata/proc/faction_roster_add(faction, account)
	account = faction_house_of_key(account)
	if (!istext(faction) || faction == "none" || !account)
		return FALSE
	var/list/rosters = faction_rosters()
	var/list/roster = rosters[faction]
	if (!islist(roster))
		roster = list()
		rosters[faction] = roster
	var/list/row = roster[account]
	if (islist(row) && row.len == 2)
		row[2] = world.realtime
	else
		roster[account] = list(world.realtime, world.realtime)
	return TRUE

/// Removes the account's house from the faction roster.
/obj/map_metadata/proc/faction_roster_remove(faction, account)
	account = faction_house_of_key(account)
	var/list/rosters = faction_rosters()
	var/list/roster = rosters[faction]
	if (islist(roster) && account)
		roster -= account

// A member played: keep the house from going idle. A character whose house is
// pledged to another faction (an older save, a new character) follows it
// (faction_houses.dm). A character that was already a member before rosters
// existed (or before it went idle) is put back: it is in the faction in play,
// which is what earns the place.
/// Refreshes H's roster entry and moves them into the faction their house has pledged to.
/obj/map_metadata/proc/faction_roster_touch(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD)
		return
	var/house = faction_house_key(H)
	var/pledge = faction_house_pledge(house)
	if (pledge && H.civilization != pledge)
		faction_house_follow(H, pledge)
		return
	if (!H.civilization || H.civilization == "none" || !(H.civilization in custom_civs))
		return
	faction_roster_add(H.civilization, house)

/// Renames a faction in rosters, limits and every record that stores faction names.
/obj/map_metadata/proc/faction_roster_rename(old_name, new_name)
	faction_rename_assoc_key(faction_rosters(), old_name, new_name)
	faction_rename_assoc_key(faction_limits(), old_name, new_name)
	faction_house_rename(old_name, new_name)
	colony_rename(old_name, new_name)
	faction_seal_rename(old_name, new_name)
	coin_issuer_rename(old_name, new_name)
	treasury_rename(old_name, new_name)
	var/obj/structure/noticeboard/work_board = faction_work_board(old_name)
	if (work_board)
		work_board.work_order_faction = new_name
		work_board.work_orders_register()
	land_rename(old_name, new_name)
	office_rename(old_name, new_name)
	justice_rename(old_name, new_name)
	bill_rename(old_name, new_name)
	papers_rename(old_name, new_name)
	treaty_rename(old_name, new_name)
	faction_stockpile_rename(old_name, new_name)
	faction_labour_rename(old_name, new_name)
