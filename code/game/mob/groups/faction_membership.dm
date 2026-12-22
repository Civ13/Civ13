// Faction membership and recruitment authority.
//
// One place decides who may recruit for a faction and how a character joins
// one, so the direct "Recruit" invite and later recruitment-station
// applications share the same checks (#4237). Recruitment is not leadership:
// holding it grants no treasury, tax, title or permission-management power.

#define FACTION_PERM_MANAGEMENT 1
#define FACTION_PERM_RECRUITMENT 4

// The faction's actual leader, or a current member holding the Recruitment
// permission, may invite and (later) review applications for that faction.
/mob/living/human
	/// Why this character can belong to no faction or house at all, or null (the usual).
	var/tmp/faction_barred = null

/// Returns TRUE when H may recruit members into faction.
/obj/map_metadata/proc/can_recruit_for_faction(mob/living/human/H, faction)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return FALSE
	if (!faction || faction == "none" || H.civilization != faction)
		return FALSE
	if (is_faction_leader(H, faction))
		return TRUE
	return islist(H.faction_perms) && H.faction_perms.len >= FACTION_PERM_RECRUITMENT && H.faction_perms[FACTION_PERM_RECRUITMENT] == 1

// Who may change member permissions. perm is the faction_perms index being
// changed, or 0 to ask whether they may open the menu at all. Only the actual
// leader grants or removes Permission Management and Recruitment; a member
// holding Permission Management may manage Announcements and Giving Titles.
// The mob's own leader flag is not enough: it used to be set by granting
// Recruitment, so old saves can carry it on ordinary members.
/// Returns TRUE when H may manage the faction's permissions for perm.
/obj/map_metadata/proc/can_manage_faction_permissions(mob/living/human/H, faction, perm = 0)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return FALSE
	if (is_faction_leader(H, faction))
		return TRUE
	if (perm == FACTION_PERM_MANAGEMENT || perm == FACTION_PERM_RECRUITMENT)
		return FALSE
	return H.civilization == faction && islist(H.faction_perms) && H.faction_perms.len >= FACTION_PERM_MANAGEMENT && H.faction_perms[FACTION_PERM_MANAGEMENT] == 1

// TRUE while this character or its house (faction_houses.dm) is inside the
// rejoin cooldown for faction.
/// Returns TRUE when this human may not yet rejoin faction after leaving it.
/mob/living/human/proc/faction_rejoin_blocked(faction)
	for (var/list/entry in left_factions)
		if (entry.len >= 2 && entry[1] == faction && entry[2] > world.realtime)
			return TRUE
	return map ? map.faction_house_rejoin_blocked(faction_house_key(src), faction) : FALSE

// Returns null when this character may join faction now, otherwise a short
// player-facing reason. allow_switch lets a consenting member of another
// faction leave it on the way in (direct invites); without it they must
// leave their current faction first.
/// Returns the reason this human cannot be enrolled in faction, or an empty value when they can.
/mob/living/human/proc/faction_enrollment_block(faction, allow_switch = FALSE)
	if (QDELETED(src) || stat == DEAD)
		return "They are not alive."
	if (faction_barred)
		return faction_barred
	if (!faction || faction == "none")
		return "There is no faction to join."
	if (civilization == faction)
		return "They are already a member of [faction]."
	if (civilization && civilization != "none" && !allow_switch)
		return "They must leave [civilization] first."
	if (faction_rejoin_blocked(faction))
		return "They left [faction] recently and cannot rejoin yet."
	if (map && map.faction_full_for(faction, faction_house_key(src)))
		return "[faction] is full ([map.faction_member_limit(faction)] members)."
	return map ? map.faction_house_join_block(faction_house_key(src), faction, allow_switch, src) : null

// The one membership transition into a faction. Rechecks eligibility, then
// moves the character's whole house (faction_houses.dm): each character leaves
// any previous faction (recording its rejoin cooldown), loses every privilege
// it carried and joins as an ordinary member, and the house takes its roster
// place. Nothing here sleeps, so the checks and the change happen in the same
// tick.
/// Enrols this human in faction. Returns TRUE when it worked.
/mob/living/human/proc/enroll_in_faction(faction, allow_switch = FALSE)
	if (faction_enrollment_block(faction, allow_switch))
		return FALSE
	if (map)
		map.faction_house_move(faction_house_key(src), faction, src, TRUE)
	else
		if (civilization && civilization != "none")
			faction_depart(TRUE)
		clear_faction_privileges()
		civilization = faction
	player_activity.faction_event(src, "faction_join", faction)
	return TRUE

// Strip leadership, permissions, title, research appointment and the role
// verbs that come with them. Used when leaving and when joining a faction.
/// Removes this human's faction title, leadership and privilege verbs.
/mob/living/human/proc/clear_faction_privileges()
	if (title)
		name = replacetext(real_name, "[title] ", "")
	title = ""
	leader = FALSE
	faction_perms = list(0,0,0,0)
	research_role = null
	remove_commander()
	remove_title_changer()
	remove_faction_symbol_editor()

// The leader and permission verbs (the Officer tab: Faction Announcement,
// Give/Remove Faction Title, plus Design Symbol and Rename) are granted when
// leadership or a permission changes, and verbs are never saved. Re-grant them
// from the saved leader record and faction_perms after a load or an arrival.
/// Gives back the leader or officer verbs this human's faction role entitles them to.
/mob/living/human/proc/restore_faction_privilege_verbs()
	if (!map || !civilization || civilization == "none")
		return
	var/is_leader = map.is_faction_leader(src, civilization)
	if (is_leader)
		grant_faction_symbol_editor()
	if (!islist(faction_perms) || faction_perms.len < 3)
		faction_perms = is_leader ? list(1,1,1,1) : list(0,0,0,0)
	if (is_leader || faction_perms[2] == 1)
		make_commander()
	if (is_leader || faction_perms[3] == 1)
		make_title_changer()

// Return the authoritative record without inventing a faction or leader. Maps
// without this record retain is_faction_leader()'s legacy flag fallback, but
// cannot perform a stored-record leadership transition.
/// Returns the faction's leader data list, or null.
/obj/map_metadata/proc/faction_leader_record(faction)
	if (!faction || faction == "none")
		return null
	var/list/civ_data = custom_civs[faction]
	return islist(civ_data) && civ_data.len >= 4 ? civ_data : null

// Leaving and Nomad death clear only this exact character's stored position.
// Never compare display names: unrelated characters can have identical names.
/// Clears the leader of faction when it is H. Returns TRUE when cleared.
/obj/map_metadata/proc/clear_faction_leader(mob/living/human/H, faction)
	var/list/civ_data = faction_leader_record(faction)
	if (!H || !civ_data || civ_data[4] != H)
		return FALSE
	civ_data[4] = null
	return TRUE

// One leadership seat per person (docs/character-slots.md): the person behind
// a character, its account with any character slot taken off the owner key.
/// Returns the player key of H without any guest prefix, or null.
/proc/faction_leader_person(mob/living/human/H)
	var/key = istype(H) ? (H.persistence_owner_ckey || H.ckey) : null
	if (!istext(key) || !length(key))
		return null
	return copytext(key, 1, 2) == "@" ? copytext(key, 3) : key

// The faction another character of H's account leads, or null.
/// Returns the name of another faction led by the same person as H, or null.
/obj/map_metadata/proc/faction_kin_leads_elsewhere(mob/living/human/H, faction)
	var/person = faction_leader_person(H)
	if (!person)
		return null
	for (var/other in custom_civs)
		if (other == faction)
			continue
		var/list/civ_data = faction_leader_record(other)
		var/mob/living/human/L = civ_data ? civ_data[4] : null
		if (istype(L) && L != H && !QDELETED(L) && faction_leader_person(L) == person)
			return other
	return null

// Atomic, non-yielding claim/transfer of an existing faction's leader record.
// A null previous leader means claiming a vacant position, not overriding one.
// Callers own map eligibility, proximity, prompts and player-facing messages.
/// Hands leadership of faction from previous to next. Returns TRUE when the change was made.
/obj/map_metadata/proc/change_faction_leader(faction, mob/living/human/previous, mob/living/human/next)
	var/list/civ_data = faction_leader_record(faction)
	if (!civ_data || civ_data[4] != previous)
		return FALSE
	if (faction_kin_leads_elsewhere(next, faction))
		return FALSE
	if (!istype(next) || QDELETED(next) || next.stat == DEAD || next.civilization != faction || next == previous)
		return FALSE
	if (previous && (QDELETED(previous) || previous.stat == DEAD || !is_faction_leader(previous, faction)))
		return FALSE
	civ_data[4] = next
	// The seat belongs to a house (faction_houses.dm): every character of the
	// new leader's house in the faction exercises it.
	var/list/seat_house = faction_house_characters(faction_house_key(next))
	if (!(next in seat_house))
		seat_house += next
	for (var/mob/living/human/H in seat_house)
		if (H.civilization != faction)
			continue
		H.make_commander()
		H.make_title_changer()
		H.grant_faction_symbol_editor()
		H.leader = TRUE
		H.faction_perms = list(1,1,1,1)
	if (previous && !faction_house_shares(previous, next))
		// A transfer revokes leadership powers, not titles or research roles.
		var/list/old_house = faction_house_characters(faction_house_key(previous))
		if (!(previous in old_house))
			old_house += previous
		for (var/mob/living/human/H in old_house)
			if (H.civilization != faction)
				continue
			H.leader = FALSE
			H.faction_perms = list(0,0,0,0)
			H.remove_title_changer()
			H.remove_commander()
			H.remove_faction_symbol_editor()
	return TRUE
