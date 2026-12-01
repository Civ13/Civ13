// Peoples split after long isolation (docs/peoples.md).
//
// Splits are rare on purpose (Val, 2026-11-21): contact between factions is
// watched, and only a nation that stays out of touch for a long time becomes a
// people of its own. Research eras play no part, since they move with player
// research; time is the world calendar (world_calendar_year, peoples.dm).
//
// A community is one nation's members of one people ("Nation|people id").
// While the drift tick runs (language/drift.dm), it notes which communities
// had a member playing, and which nations had contact with another faction or
// with someone of no faction: hearing their speech (PEOPLE_CONTACT_LINES in a
// year), or standing within PEOPLE_CONTACT_RANGE tiles of them (trade, visits,
// a shared settlement). At each new calendar year, an active community of a
// nation without contact gains one year of isolation; contact halves it. With
// PEOPLE_SPLIT_YEARS years, PEOPLE_SPLIT_MIN living members and at least half
// of the nation's living members, it is ready to split, and the nation's
// Discord-verified leader names the new people (Name Our People). Living
// members of that nation and people join it; nobody else changes.
//
// Saved in map.language_lineage_state:
//   "people_isolation" = list("Nation|id" = years)
//   "people_pending"   = list("Nation|id" = year it became ready)
//   "people_year"      = list("year" = last calendar year processed)
//   "people_active", "people_contact" = this year's flags

/mob/living/human/var/tmp/next_people_contact_heard = -1

/// Builds the key for a community from nation and id, or returns null if either is missing or the nation is none.
/proc/people_community_key(nation, id)
	if (!istext(nation) || !length(nation) || nation == "none" || !istext(id) || !length(id))
		return null
	return "[nation]|[id]"

// list(nation, people id) for a key, or null.
/// Splits a community key into a list of nation and id. Returns null when the key is malformed.
/proc/people_community_parts(key)
	if (!istext(key))
		return null
	var/at = findlasttext(key, "|")
	if (at <= 1 || at >= length(key))
		return null
	return list(copytext(key, 1, at), copytext(key, at + 1))

// Called for every line a human hears (hear_say.dm): speech from another
// faction, or from someone of none, is contact for the listener's nation.
/// Counts a line heard from speaker, tracking contact between this mob's nation and the speaker's nation.
/mob/living/human/proc/people_heard(mob/speaker)
	if (civilization == "none" || !ishuman(speaker) || speaker == src || world.time < next_people_contact_heard)
		return
	var/mob/living/human/S = speaker
	if (S.civilization == civilization || !S.client)
		return
	next_people_contact_heard = world.time + LANGUAGE_DRIFT_HEAR_COOLDOWN
	var/list/heard = language_lineage_part("people_heard")
	heard[civilization] = (heard[civilization] || 0) + 1
	if (heard[civilization] >= PEOPLE_CONTACT_LINES)
		var/list/contact = language_lineage_part("people_contact")
		contact[civilization] = TRUE

// Runs with the drift tick: notes this year's activity and nearness to
// outsiders, and rolls the year over when the calendar has moved on.
/// Periodic tick that updates which communities have active players and tracks how long they have been isolated.
/proc/people_isolation_tick()
	if (!map)
		return
	var/list/active = language_lineage_part("people_active")
	var/list/contact = language_lineage_part("people_contact")
	var/list/players = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && H.client && !QDELETED(H))
			players += H
	for (var/mob/living/human/H in players)
		H.people_played_year = TRUE // peoples_blend.dm
		var/key = people_community_key(H.civilization, H.origin_id)
		if (key)
			active[key] = TRUE
		if (H.civilization == "none" || contact[H.civilization])
			continue
		var/turf/T = get_turf(H)
		if (!T)
			continue
		for (var/mob/living/human/other in players)
			if (other.civilization == H.civilization)
				continue
			var/turf/O = get_turf(other)
			if (O && O.z == T.z && max(abs(O.x - T.x), abs(O.y - T.y)) <= PEOPLE_CONTACT_RANGE)
				contact[H.civilization] = TRUE
				if (other.civilization != "none")
					contact[other.civilization] = TRUE
				break
	people_year_check(world_calendar_year())

// Closes every calendar year since the last one processed. Only the year
// just ended carries flags; years nobody played add nothing.
/// Runs once per new year, advancing the isolation and contact tallies for each community.
/proc/people_year_check(year)
	var/list/marker = language_lineage_part("people_year")
	if (!isnum(marker["year"]))
		marker["year"] = year
		return 0
	if (year <= marker["year"])
		return 0
	marker["year"] = year
	var/list/active = language_lineage_part("people_active")
	var/list/contact = language_lineage_part("people_contact")
	var/list/isolation = language_lineage_part("people_isolation")
	for (var/key in active)
		var/list/parts = people_community_parts(key)
		if (!parts)
			continue
		if (contact[parts[1]])
			isolation[key] = round((isnum(isolation[key]) ? isolation[key] : 0) / 2)
		else
			isolation[key] = (isnum(isolation[key]) ? isolation[key] : 0) + 1
		if (isolation[key] <= 0)
			isolation -= key
	people_blend_year(active, year) // peoples_blend.dm
	people_belong_year()
	active.Cut()
	contact.Cut()
	var/list/heard = language_lineage_part("people_heard")
	heard.Cut()
	return people_split_check(year)

// Living members of a nation, and of one people in it.
/// Returns a list of the living members of origin id in nation and the total living members of that nation.
/proc/people_nation_counts(nation, id)
	var/members = 0
	var/total = 0
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || H.civilization != nation)
			continue
		total++
		if (H.origin_id == id)
			members++
	return list(members, total)

// Marks every community that has been apart long enough as ready to split.
/// Yearly check that marks isolated communities which are large enough as ready to name themselves as a new people.
/proc/people_split_check(year)
	var/list/isolation = language_lineage_part("people_isolation")
	var/list/pending = language_lineage_part("people_pending")
	. = 0
	for (var/key in isolation)
		if (key in pending)
			continue
		var/list/parts = people_community_parts(key)
		if (!parts || !isnum(isolation[key]) || isolation[key] < PEOPLE_SPLIT_YEARS || !origin_by_id(parts[2]))
			continue
		var/list/counts = people_nation_counts(parts[1], parts[2])
		if (counts[1] < PEOPLE_SPLIT_MIN || counts[1] * 2 < counts[2])
			continue
		pending[key] = year
		.++
		people_split_ready_notice(parts[1], parts[2])

/// Tells the members of nation that a community can become a new people, and offers its leader the naming verb.
/proc/people_split_ready_notice(nation, id, text = null)
	var/datum/origin/O = origin_by_id(id)
	for (var/mob/living/human/H in living_mob_list)
		if (H.civilization != nation)
			continue
		if (text)
			to_chat(H, SPAN_NOTICE(text))
		else if (H.origin_id == id)
			to_chat(H, SPAN_NOTICE("Your people have lived apart from the rest of the [O ? O.name : "world"] for so long that they have become a people of their own."))
		if (map.is_faction_leader(H, nation))
			H.offer_people_naming()

/// Gives this mob the Name Our People verb and tells them how to use it.
/mob/living/human/proc/offer_people_naming()
	if (!(/mob/living/human/proc/name_our_people in verbs))
		verbs += /mob/living/human/proc/name_our_people
	to_chat(src, SPAN_NOTICE("As leader of the [civilization], you can name your new people with <b>Name Our People</b> in the IC tab. Naming them needs a Discord-verified account (OOC > Verify Discord)."))

/// Returns the list of community keys in nation that are waiting to be named.
/proc/people_pending_for(nation)
	var/list/pending = language_lineage_part("people_pending")
	var/list/keys = list()
	for (var/key in pending)
		var/list/parts = people_community_parts(key)
		if (parts && parts[1] == nation)
			keys += key
	return keys

// What a waiting key is, for menus: "Hearthlanders" or "Hearthlanders and Fjordfolk".
/// Returns the display name of the pending community with this key.
/proc/people_pending_label(key)
	var/list/parts = people_community_parts(key)
	if (!parts)
		return key
	var/list/pair = people_blend_pair(parts[2])
	if (pair)
		var/datum/origin/A = origin_by_id(pair[1])
		var/datum/origin/B = origin_by_id(pair[2])
		return "[A ? A.name : pair[1]] and [B ? B.name : pair[2]]"
	var/datum/origin/O = origin_by_id(parts[2])
	return O ? O.name : parts[2]

// Called at login (knowledge_spread.dm's Login).
/// Offers the naming verb to this mob if they lead a nation that has communities waiting to be named.
/mob/living/human/proc/offer_pending_people_naming()
	if (map && civilization != "none" && map.is_faction_leader(src, civilization) && people_pending_for(civilization).len)
		offer_people_naming()

/// Lets a nation's leader name a new people that has grown apart from its parent people.
/mob/living/human/proc/name_our_people()
	set category = "IC"
	set name = "Name Our People"
	set desc = "Name the people your nation has become."
	var/list/keys = people_pending_for(civilization)
	if (!map.is_faction_leader(src, civilization))
		verbs -= /mob/living/human/proc/name_our_people
		to_chat(src, SPAN_WARNING("Only your nation's leader can name its people."))
		return
	if (!keys.len)
		verbs -= /mob/living/human/proc/name_our_people
		to_chat(src, SPAN_WARNING("Your nation has no new people to name."))
		return
	if (!account_verified(nation_account()))
		to_chat(src, SPAN_WARNING("Naming a people needs a Discord-verified account. Use OOC > Verify Discord first."))
		return
	var/key = keys[1]
	if (keys.len > 1)
		var/list/choices = list()
		for (var/k in keys)
			choices[people_pending_label(k)] = k
		var/picked = player_input(src, "More than one new people has grown in your nation. Which one do you want to name?", "Name Our People", null, "anything", choices, TRUE)
		if (!picked)
			return
		key = choices[picked]
	var/blend = people_blend_pair(people_community_parts(key)[2])
	var/datum/origin/parent = blend ? null : origin_by_id(people_community_parts(key)[2])
	var/question = blend ? "A people of both the [people_pending_label(key)] has grown in your nation. What are they called?" : "Your nation's [parent ? parent.name : "people"] have become a people of their own. What are they called?"
	var/list/chosen = choose_people_name(key, question)
	if (!chosen)
		return
	var/problem = people_name_problem(chosen[1])
	if (problem)
		to_chat(src, SPAN_WARNING(problem))
		return
	if (!(key in language_lineage_part("people_pending")) || !map.is_faction_leader(src, civilization))
		to_chat(src, SPAN_WARNING("Your nation has no new people to name."))
		return
	var/datum/origin/N = blend ? blend_people(key, chosen[1], chosen[2]) : split_people(key, chosen[1], chosen[2])
	if (!N)
		to_chat(src, SPAN_WARNING("The people could not be named. Please adminhelp this."))
		return
	log_game("[key_name(src)] named [civilization]'s new people, grown from the [people_pending_label(key)]: [N.name].")
	message_admins("[key_name_admin(src)] named [civilization]'s new people: [N.name].")
	if (!people_pending_for(civilization).len)
		verbs -= /mob/living/human/proc/name_our_people

// The split itself: the living members of the nation who belong to the
// parent people join the new one. Returns it, or null.
/// Turns the pending community key into a new named people, moving its members over. Returns null if it cannot.
/proc/split_people(key, name, meaning = null)
	var/list/pending = language_lineage_part("people_pending")
	var/list/parts = people_community_parts(key)
	if (!(key in pending) || !parts || people_name_problem(name))
		return null
	var/nation = parts[1]
	var/datum/origin/parent = origin_by_id(parts[2])
	if (!parent)
		return null
	// Their mother tongue is what most of them speak natively now, which may be
	// a daughter language their nation named (language/daughter.dm).
	var/list/members = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && H.civilization == nation && H.origin_id == parent.id)
			members += H
	var/datum/origin/N = found_people(name, list(parent.id), people_split_tongue(nation, parent), land_display_name(map), nation, meaning = meaning)
	if (!N)
		return null
	pending -= key
	var/list/isolation = language_lineage_part("people_isolation")
	isolation -= key
	for (var/mob/living/human/H in members)
		var/old_summary = H.origin_summary()
		if (old_summary)
			H.remove_note("Origin", old_summary)
		H.origin_id = N.id
		H.add_note("Origin", H.origin_summary())
		if (H.client)
			to_chat(H, SPAN_NOTICE("<b>Your people are the [N.name] now[N.meaning ? ", [N.meaning]" : ""].</b> You grew from the [parent.name], and those born among you from now on are [N.name] too."))
	return N

// For admins (Check Peoples): every community's isolation and any waiting split.
/// Returns a list of text lines describing how long each community has been isolated or blended.
/proc/people_isolation_report()
	var/list/lines = list()
	var/list/isolation = language_lineage_part("people_isolation")
	var/list/pending = language_lineage_part("people_pending")
	var/list/blend = language_lineage_part("people_blend")
	for (var/key in blend)
		var/list/parts = people_community_parts(key)
		if (parts)
			lines += "[parts[1]], [people_pending_label(key)] together: [blend[key]] of [PEOPLE_BLEND_YEARS] years[(key in pending) ? ", waiting for its leader to name the blend" : ""]."
	for (var/key in isolation | pending)
		var/list/parts = people_community_parts(key)
		if (!parts || people_blend_pair(parts[2]))
			continue
		var/datum/origin/O = origin_by_id(parts[2])
		var/list/counts = people_nation_counts(parts[1], parts[2])
		lines += "[parts[1]], [O ? O.name : parts[2]]: [isnum(isolation[key]) ? isolation[key] : 0] of [PEOPLE_SPLIT_YEARS] years apart, [counts[1]] of [counts[2]] living members[(key in pending) ? ", waiting for its leader to name it" : ""]."
	if (!lines.len)
		lines += "No nation is growing apart."
	return lines
