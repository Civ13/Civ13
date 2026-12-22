// Faction offices and elections (docs/faction-offices.md). A faction's leader
// defines offices (Treasurer, Registrar, Judge, ...), gives each a set of
// powers, and appoints members to them, for a term or until dismissed. A
// member acts for an office while appointed, or while holding an in-force seal
// cut for it (faction_seals.dm), so an office can be lent by handing over its
// seal. The leader holds every power.
//
// Powers: "treasury" (open the strongbox and collect taxes), "registry"
// (register land and manage plots), "seals" (cut and revoke seals), "mint"
// (cut coin dies), "justice" (courts), "papers" (citizenship papers, travel
// passes and border doors), "diplomacy" (treaties) and "works" (unfasten and
// move the hall, stations, charter and strongbox, faction_fixtures.dm),
// "stores" (mark out stockpiles, faction_stockpiles.dm), "plans" (approve and
// order what the faction builds, faction_plans.dm), and
// the court offices' "warrants", "records" and "advocacy"
// (faction_court_offices.dm). A
// faction that has defined no offices has a Treasurer (treasury) and a
// Registrar (registry).
//
// Elections: the leader can call an election for the leadership or for an
// office. A leader may also set a term; when it has run out, the leadership
// is vacant, or the leader has been away for OFFICE_LEADER_AWAY_DAYS (Val,
// 2026-11-17: an absent leader must not lock the faction out of its mint,
// offices and elections), any member may call a leader election. For ELECTION_TIME members
// may stand as candidates and vote, one vote per house (faction_houses.dm):
// however many characters a player has in the faction, they stand once and
// vote once. Offices are held by a house, so any of its characters in the
// faction acts for the office; the holder's name shown is the character
// appointed or elected. The most votes wins
// (a tie goes to whoever stood first); an elected leader takes the leadership
// through change_faction_leader(), an elected officer is appointed for the
// faction's term. Elections close on a timer and, after a restart, the next
// time anyone opens the offices.
//
// State in map.faction_recruitment["offices"] (durable, renamed with the
// faction):
//   faction -> list("offices" = list(name = list(power, ...)),
//                   "holders" = list(name = list(house, character name, until or 0)),
//                   "term" = days (0 = none), "leader" = list(house, since),
//                   "election" = null or list(office, closes, list(house = name), list(voter house = house)))
// Older saves keyed these by character slot; office_normalize moves them to
// houses.
// Nothing sleeps except the prompts, which recheck after.

#define OFFICE_NAME_MAX 32
#define OFFICES_PER_FACTION 12
#define OFFICE_TERM_MAX 60 // days
#define OFFICE_DAY 864000
#define ELECTION_TIME 18000 // 30 minutes
#define ELECTION_LEADER "Leader"
#define OFFICE_LEADER_AWAY_DAYS 3

var/global/list/faction_power_labels = list(
	"treasury" = "keep the treasury",
	"registry" = "keep the land register",
	"seals" = "cut and revoke seals",
	"mint" = "cut coin dies",
	"justice" = "hold court",
	"papers" = "issue papers and keep the border",
	"diplomacy" = "make and sign treaties",
	"works" = "move the faction's hall and fixtures")

// Every power an office can hold: the ones above and the court offices'
// (faction_court_offices.dm), which live in a proc so no global grows.
/proc/faction_power_label_list()
	return faction_power_labels + justice_office_power_labels() + list("stores" = "keep the stockpiles", "plans" = "keep the building and vehicle plans")

// --- State -------------------------------------------------------------------

/// Returns the saved offices state, creating it when missing.
/obj/map_metadata/proc/office_state()
	var/list/S = recruitment_state()
	if (!islist(S["offices"]))
		S["offices"] = list()
	return S["offices"]

/// Returns a faction's office record with its offices and holders, creating defaults when needed.
/obj/map_metadata/proc/office_record(faction)
	var/list/S = office_state()
	var/list/R = S[faction]
	if (!islist(R))
		R = list()
		S[faction] = R
	if (!islist(R["offices"]))
		R["offices"] = list("Treasurer" = list("treasury"), "Registrar" = list("registry"))
	if (!islist(R["holders"]))
		R["holders"] = list()
	if (!isnum(R["term"]) || R["term"] < 0)
		R["term"] = 0
	return R

/// Repairs the saved office records and removes malformed entries.
/obj/map_metadata/proc/office_normalize()
	var/list/S = office_state()
	for (var/faction in S.Copy())
		if (!istext(faction) || !islist(S[faction]))
			S -= faction
			continue
		var/list/R = office_record(faction)
		R["term"] = min(round(R["term"]), OFFICE_TERM_MAX)
		var/list/offices = R["offices"]
		for (var/name in offices.Copy())
			var/list/powers = offices[name]
			if (!istext(name) || !islist(powers))
				offices -= name
				continue
			for (var/p in powers.Copy())
				if (!(p in faction_power_label_list()))
					powers -= p
		var/list/holders = R["holders"]
		for (var/name in holders.Copy())
			var/list/row = holders[name]
			if (!(name in offices) || !islist(row) || row.len != 3 || !istext(row[1]) || !istext(row[2]) || !isnum(row[3]))
				holders -= name
			else
				row[1] = faction_house_of_key(row[1]) || row[1]
		var/list/leader = R["leader"]
		if (!isnull(leader) && (!islist(leader) || leader.len != 2 || !istext(leader[1]) || !isnum(leader[2])))
			R -= "leader"
		else if (islist(leader))
			leader[1] = faction_house_of_key(leader[1]) || leader[1]
		var/list/E = R["election"]
		if (!isnull(E) && !office_election_valid(E, offices))
			R -= "election"
		else if (islist(E))
			office_election_houses(E)

// Older elections were keyed by character slot: one house now stands once
// and votes once, keeping whichever of its entries came first.
/// Returns the houses of the candidates in election E.
/proc/office_election_houses(list/E)
	var/list/candidates = list()
	for (var/key in E[3])
		var/house = faction_house_of_key(key)
		if (istext(house) && !(house in candidates))
			candidates[house] = E[3][key]
	var/list/votes = list()
	for (var/key in E[4])
		var/house = faction_house_of_key(key)
		var/choice = faction_house_of_key(E[4][key])
		if (istext(house) && !(house in votes) && (choice in candidates))
			votes[house] = choice
	E[3] = candidates
	E[4] = votes

/// Returns TRUE when E is a well formed election for the leader or one of offices.
/proc/office_election_valid(list/E, list/offices)
	if (!islist(E) || E.len != 4 || !istext(E[1]) || !isnum(E[2]) || !islist(E[3]) || !islist(E[4]))
		return FALSE
	return E[1] == ELECTION_LEADER || (E[1] in offices)

/// Renames a faction's office records from old_name to new_name.
/obj/map_metadata/proc/office_rename(old_name, new_name)
	faction_rename_assoc_key(office_state(), old_name, new_name)

/// Returns value cleaned up as an office name, or an empty string if it is not allowed.
/proc/office_name_clean(value)
	if (!istext(value))
		return ""
	var/clean = faction_seal_office_clean(value)
	if (!length(clean) || length(clean) > OFFICE_NAME_MAX || lowertext(clean) == lowertext(ELECTION_LEADER))
		return ""
	return clean

// The office's real name in the record, matched without regard to case.
/// Returns the office of a faction matching name ignoring case, or null.
/obj/map_metadata/proc/office_find(faction, name)
	if (!istext(name))
		return null
	var/list/R = office_record(faction)
	var/list/offices = R["offices"]
	for (var/office in offices)
		if (lowertext(office) == lowertext(name))
			return office
	return null

/// Returns TRUE when the named office of a faction carries the given power.
/obj/map_metadata/proc/office_has_power(faction, office, power)
	office = office_find(faction, office)
	if (!office)
		return FALSE
	var/list/R = office_record(faction)
	var/list/powers = R["offices"][office]
	return islist(powers) && (power in powers)

// The office's holder row if the appointment is still in force, else null.
/// Returns the holder row of an office, or null when vacant or the term has ended.
/obj/map_metadata/proc/office_holder_row(faction, office)
	var/list/R = office_record(faction)
	var/list/row = R["holders"][office]
	if (!islist(row) || row.len != 3)
		return null
	if (row[3] && recruitment_now() > row[3])
		return null
	return row

// --- Powers ------------------------------------------------------------------------

// Whether H may act for faction with power: the leader; a member appointed to
// an office with the power; or anyone holding an in-force seal of the faction
// cut for such an office.
/// Returns TRUE when H, as leader or officeholder, may use the given power for faction.
/obj/map_metadata/proc/faction_power(mob/living/human/H, faction, power)
	if (!istype(H) || H.stat != CONSCIOUS || !istext(faction) || !length(faction) || faction == "none")
		return FALSE
	if (faction_power_standing(H, faction, power))
		return TRUE
	for (var/obj/item/weapon/stamp/faction_seal/S in list(H.get_active_hand(), H.get_inactive_hand()))
		if (S.seal_faction != faction || !office_has_power(faction, S.seal_office, power))
			continue
		var/list/row = faction_seal_row(faction, S.seal_serial)
		if (row && !row[3])
			return TRUE
	return FALSE

// The standing part of faction_power: the leader, or a member whose house holds
// an office with the power. It ignores consciousness and seals in hand, so a
// letter from an absent officer (agent_discord_bridge.dm) can use it.
/// Returns TRUE when H leads faction or holds an office of it with the given power.
/obj/map_metadata/proc/faction_power_standing(mob/living/human/H, faction, power)
	if (!istype(H) || !istext(faction) || !length(faction) || faction == "none" || H.civilization != faction)
		return FALSE
	if (is_faction_leader(H, faction))
		return TRUE
	var/house = faction_house_key(H)
	if (!house)
		return FALSE
	var/list/R = office_record(faction)
	var/list/offices = R["offices"]
	for (var/office in offices)
		if (!(power in offices[office]))
			continue
		var/list/row = office_holder_row(faction, office)
		if (row && faction_house_same(row[1], house))
			return TRUE
	return FALSE

// The offices H holds by appointment, for display.
/// Returns the list of offices currently held by H's house.
/obj/map_metadata/proc/offices_held(mob/living/human/H)
	var/list/held = list()
	if (!istype(H) || !H.civilization || H.civilization == "none")
		return held
	var/house = faction_house_key(H)
	var/list/R = office_record(H.civilization)
	for (var/office in R["offices"])
		var/list/row = office_holder_row(H.civilization, office)
		if (row && faction_house_same(row[1], house))
			held += office
	return held

// account may be a house or a character-slot key; the office goes to the house.
/// Appoints the account to an office for a number of days, or without limit when days is 0. Returns TRUE on success.
/obj/map_metadata/proc/office_appoint(faction, office, account, name, days)
	account = faction_house_of_key(account)
	office = office_find(faction, office)
	if (!office || !istext(account) || !length(account))
		return FALSE
	var/list/R = office_record(faction)
	days = clamp(round(days), 0, OFFICE_TERM_MAX)
	R["holders"][office] = list(account, istext(name) ? name : "", days ? recruitment_now() + days * OFFICE_DAY : 0)
	return TRUE

// --- Leader terms ---------------------------------------------------------------------

/// Returns the human who currently leads faction, or null.
/proc/office_leader_mob(faction)
	if (!map)
		return null
	var/list/civ = map.faction_leader_record(faction)
	var/mob/living/human/L = civ ? civ[4] : null
	if (!istype(L) || QDELETED(L) || L.stat == DEAD || L.civilization != faction)
		return null
	return L

// Notes when the leadership changes hands and returns when it began.
/// Returns when the current faction leader took the seat, recording it if it changed.
/obj/map_metadata/proc/office_leader_since(faction)
	var/list/R = office_record(faction)
	var/mob/living/human/L = office_leader_mob(faction)
	var/account = (L ? faction_house_key(L) : "") || ""
	var/list/row = R["leader"]
	if (!islist(row) || (faction_house_of_key(row[1]) || "") != account)
		row = list(account || "", recruitment_now())
		R["leader"] = row
	return row[2]

// TRUE when any member may call a leader election: the seat is empty, the
// leader's term has run out, or the leader has been away too long.
/// Returns TRUE when the leader seat can be contested, because it is empty, abandoned or past its term.
/obj/map_metadata/proc/office_leader_open(faction)
	// A leader away in another land keeps the seat for a while (faction_seat_hold.dm).
	if (faction_seat_blocks_claim(faction, null))
		return FALSE
	if (!office_leader_mob(faction))
		return TRUE
	if (office_leader_away(faction))
		return TRUE
	var/list/R = office_record(faction)
	return R["term"] > 0 && recruitment_now() - office_leader_since(faction) > R["term"] * OFFICE_DAY

// TRUE when the leader is not playing and has not played for
// OFFICE_LEADER_AWAY_DAYS. Last played is the leader's house's roster row
// (faction_roster.dm, touched on every login); without one, it is when the
// leadership began. A leader who is connected is never away.
/// Returns TRUE when the faction leader has been absent from the world for too long.
/obj/map_metadata/proc/office_leader_away(faction)
	var/mob/living/human/L = office_leader_mob(faction)
	if (!L || L.client)
		return FALSE
	var/seen = 0
	var/account = faction_house_key(L)
	var/list/rosters = faction_rosters()
	var/list/roster = rosters[faction]
	if (account && islist(roster))
		var/list/row = roster[account]
		if (islist(row) && row.len == 2 && isnum(row[2]))
			seen = row[2]
	if (!seen)
		seen = office_leader_since(faction)
	return recruitment_now() - seen > OFFICE_LEADER_AWAY_DAYS * OFFICE_DAY

/// Returns how many days a leader may be away before the seat opens to the faction.
/proc/office_leader_away_days()
	return OFFICE_LEADER_AWAY_DAYS

/// Returns how long, in deciseconds, a leader may be away before the seat opens to the faction.
/proc/office_leader_away_limit()
	return OFFICE_LEADER_AWAY_DAYS * OFFICE_DAY

// --- Elections -------------------------------------------------------------------------

/// Returns the faction's running election, closing it first when its time is up. Returns null when none.
/obj/map_metadata/proc/office_election(faction)
	var/list/R = office_record(faction)
	var/list/E = R["election"]
	if (!office_election_valid(E, R["offices"]))
		return null
	if (recruitment_now() >= E[2])
		office_election_close(faction)
		return null
	return E

/// Opens an election for an office, or the leadership, of faction. Returns TRUE when opened.
/obj/map_metadata/proc/office_election_open(faction, office)
	var/list/R = office_record(faction)
	if (office_election(faction))
		return FALSE
	if (office != ELECTION_LEADER)
		office = office_find(faction, office)
		if (!office)
			return FALSE
	var/list/E = list(office, recruitment_now() + ELECTION_TIME, list(), list())
	R["election"] = E
	addtimer(CALLBACK(src, PROC_REF(office_election_due), faction, E[2]), ELECTION_TIME + 10)
	office_announce(faction, "An election for [office == ELECTION_LEADER ? "the leadership" : "the office of [office]"] of [faction] is open for 30 minutes. Use Faction Offices to stand or vote.")
	return TRUE

/// Closes the faction's election when its closing time closes has been reached.
/obj/map_metadata/proc/office_election_due(faction, closes)
	var/list/R = office_record(faction)
	var/list/E = R["election"]
	if (office_election_valid(E, R["offices"]) && E[2] == closes)
		office_election_close(faction)

// account and voter are houses (character-slot keys are taken to their house).
/// Registers the account as a candidate in the faction's election. Returns TRUE on success.
/obj/map_metadata/proc/office_stand(faction, account, name)
	account = faction_house_of_key(account)
	var/list/E = office_election(faction)
	if (!E || !istext(account) || (account in E[3]))
		return FALSE
	E[3][account] = name
	return TRUE

/// Records the voter's vote for a candidate in the faction's election. Returns TRUE on success.
/obj/map_metadata/proc/office_vote(faction, voter, candidate)
	voter = faction_house_of_key(voter)
	var/list/E = office_election(faction)
	if (!E || !istext(voter) || (voter in E[4]) || !(candidate in E[3]))
		return FALSE
	E[4][voter] = candidate
	return TRUE

// Candidate account -> votes, in the order they stood.
/// Returns the vote count for each candidate in election E.
/proc/office_election_count(list/E)
	var/list/count = list()
	for (var/account in E[3])
		count[account] = 0
	for (var/voter in E[4])
		var/choice = E[4][voter]
		if (choice in count)
			count[choice]++
	return count

// A living member of faction from account's house: the character named name
// when it is in play, else any of the house's characters in the faction.
/// Returns the present member of faction matching account and name, or null.
/proc/office_find_member(faction, account, name)
	var/mob/living/human/found = null
	for (var/mob/living/human/M in human_mob_list)
		if (QDELETED(M) || M.stat == DEAD || M.civilization != faction || !faction_house_same(faction_roster_account(M), account))
			continue
		if (istext(name) && M.real_name == name)
			return M
		if (!found)
			found = M
	return found

/// Closes the faction's election, counts the votes and installs the winner.
/obj/map_metadata/proc/office_election_close(faction)
	var/list/R = office_record(faction)
	var/list/E = R["election"]
	R -= "election"
	if (!office_election_valid(E, R["offices"]))
		return null
	var/list/count = office_election_count(E)
	var/winner = null
	var/best = 0
	for (var/account in count)
		if (count[account] > best)
			best = count[account]
			winner = account
	var/what = E[1] == ELECTION_LEADER ? "the leadership" : "the office of [E[1]]"
	if (!winner)
		office_announce(faction, "The election for [what] of [faction] closed without a vote cast for anyone.")
		return null
	var/winner_name = E[3][winner]
	if (E[1] == ELECTION_LEADER)
		var/mob/living/human/W = office_find_member(faction, winner, winner_name)
		if (!W)
			office_announce(faction, "[winner_name] won the election for [what] of [faction], but is no longer a living member. Nothing changes.")
			return null
		var/mob/living/human/previous = office_leader_mob(faction)
		if (!previous && faction_seat_blocks_claim(faction, W))
			office_announce(faction, "[winner_name] won the election for [what] of [faction], but the seat is held for a leader away in another land. Nothing changes.")
			return null
		if (!previous)
			var/list/civ = faction_leader_record(faction)
			if (civ && civ[4])
				clear_faction_leader(civ[4], faction)
		if (W != previous && !change_faction_leader(faction, previous, W))
			office_announce(faction, "[winner_name] won the election for [what] of [faction], but the leadership could not change hands.")
			return null
		R["leader"] = list(winner, recruitment_now())
		winner_name = W.real_name
	else
		office_appoint(faction, E[1], winner, winner_name, R["term"])
	office_announce(faction, "[winner_name] won the election for [what] of [faction] with [best] vote[best == 1 ? "" : "s"].")
	log_game("[faction] elected [winner_name] ([winner]) to [what] with [best] votes.")
	return winner

/// Sends text to every online member of faction.
/obj/map_metadata/proc/office_announce(faction, text)
	for (var/mob/living/human/M in human_mob_list)
		if (M.client && M.civilization == faction)
			to_chat(M, SPAN_NOTICE("<b>[text]</b>"))

// --- Faction Offices verb ------------------------------------------------------------------

// The action menu and any election picker it opens belong to this player and faction.
/datum/faction_offices_menu
	var/obj/map_metadata/region
	var/mob/living/human/player
	var/client/connection
	var/connected
	var/faction
	var/account
	var/list/record
	var/list/election
	var/election_seat
	var/election_closes
	var/list/election_office

/datum/faction_offices_menu/New(mob/living/human/H, faction_name, house)
	if (!istype(H) || !map)
		return
	region = map
	player = H
	connection = H.client
	connected = !!connection
	faction = faction_name
	account = house
	record = region.office_record(faction)
	election = region.office_election(faction)
	if (election)
		election_seat = election[1]
		election_closes = election[2]
		election_office = record["offices"][election_seat]

/// Returns whether the same player still represents the same house and faction here.
/datum/faction_offices_menu/proc/current()
	if (!region || map != region || QDELETED(player) || player.stat == DEAD || player.civilization != faction)
		return FALSE
	if (player.client != connection || (connected && (!connection || connection.mob != player)))
		return FALSE
	return faction_house_key(player) == account && region.office_state()[faction] == record

/// Returns whether the election and the seat shown to this player are still current.
/datum/faction_offices_menu/proc/election_current()
	if (!election || !current() || region.office_election(faction) != election || election[1] != election_seat || election[2] != election_closes)
		return FALSE
	return election_seat == ELECTION_LEADER || record["offices"][election_seat] == election_office

/// Returns the lines of text listing the offices of faction and their holders.
/proc/office_list_text(faction)
	var/list/R = map.office_record(faction)
	var/list/lines = list("<b>Offices of [faction]</b>")
	var/mob/living/human/L = office_leader_mob(faction)
	lines += "Leader: [L ? L.real_name : "vacant"][R["term"] ? ", elected for [R["term"]] days at a time" : ""][map.office_leader_away(faction) ? ", away for over [OFFICE_LEADER_AWAY_DAYS] days, so any member may call a leader election" : ""]."
	for (var/office in R["offices"])
		var/list/powers = list()
		var/list/labels = faction_power_label_list()
		for (var/p in R["offices"][office])
			powers += labels[p]
		var/list/row = map.office_holder_row(faction, office)
		var/holder = row ? "[row[2]][row[3] ? " (until [faction_seal_date(row[3])])" : ""]" : "vacant"
		lines += "[office]: [holder]. May [powers.len ? jointext(powers, ", ") : "do nothing yet"]."
	var/list/E = map.office_election(faction)
	if (E)
		var/list/count = office_election_count(E)
		var/list/standing = list()
		for (var/account in count)
			standing += "[E[3][account]] ([count[account]])"
		lines += "Election for [E[1] == ELECTION_LEADER ? "the leadership" : E[1]], closing [faction_seal_date(E[2])]: [standing.len ? jointext(standing, ", ") : "no candidates yet"]."
	return SPAN_NOTICE(jointext(lines, "<br>"))

/// Verb that opens the offices menu of the faction this human belongs to.
/mob/living/human/proc/faction_offices()
	set name = "Faction Offices"
	set category = "Faction"
	var/faction = civilization
	if (!map || !faction || faction == "none")
		to_chat(src, SPAN_NOTICE("You belong to no faction."))
		return
	var/leader = map.is_faction_leader(src, faction)
	var/account = faction_house_key(src) // one candidacy and one vote per house
	var/datum/faction_offices_menu/menu = new(src, faction, account)
	var/list/E = menu.election
	var/list/choices = list("List the offices")
	if (E && account)
		if (!(account in E[3]))
			choices += "Stand as a candidate"
		if (!(account in E[4]) && length(E[3]))
			choices += "Vote"
	if (!E && (leader || map.office_leader_open(faction)))
		choices += "Call an election"
	if (leader)
		choices += list("Create an office", "Change an office's powers", "Abolish an office", "Appoint to an office", "Dismiss from an office", "Set the term")
	var/list/rows = list()
	for (var/label in choices)
		var/list/details
		if (E && (label == "Stand as a candidate" || label == "Vote"))
			details = list("Election for [E[1]]", "Closes [faction_seal_date(E[2])]")
		rows += list(picker_option(label, "", /obj/item/weapon/paper, details))
	var/choice = pick_option(src, "Offices of [faction]", "Faction offices", rows, "List the offices")
	if (!(choice in choices) || !menu.current())
		return
	if (choice in list("Create an office", "Change an office's powers", "Abolish an office", "Appoint to an office", "Dismiss from an office", "Set the term"))
		if (!map.is_faction_leader(src, faction))
			return
	switch (choice)
		if ("List the offices")
			to_chat(src, office_list_text(faction))
		if ("Stand as a candidate")
			if (menu.election_current() && map.office_stand(faction, account, real_name))
				map.office_announce(faction, "[real_name] stands in the election.")
		if ("Vote")
			if (!menu.election_current() || (account in E[4]))
				return
			var/list/candidates = E[3]
			var/list/nominees = candidates.Copy()
			var/list/options = list()
			for (var/candidate in nominees)
				options += list(picker_option("[options.len + 1]. [nominees[candidate]]", "", /obj/item/weapon/paper, value = candidate))
			var/pick = pick_option(src, "Vote for whom? Your house has one vote.", "Vote", options)
			if (!(pick in nominees) || !menu.election_current() || E[3] != candidates || candidates[pick] != nominees[pick])
				return
			if (map.office_vote(faction, account, pick))
				to_chat(src, SPAN_NOTICE("You vote for [nominees[pick]]."))
		if ("Call an election")
			if (map.office_election(faction))
				return
			var/list/options = list()
			var/list/offices = menu.record["offices"]
			var/list/offered_offices = offices.Copy()
			if (map.is_faction_leader(src, faction) || map.office_leader_open(faction))
				options += list(picker_option(ELECTION_LEADER, "Elect the faction leader.", /obj/item/weapon/paper))
			if (map.is_faction_leader(src, faction))
				for (var/office in offered_offices)
					if (office == ELECTION_LEADER)
						continue
					// Keep the classic Cancel label separate from player-named offices.
					options += list(picker_option("[office] (office)", "Elect a holder for this office.", /obj/item/weapon/paper, value = office))
			var/pick = pick_option(src, "Which seat should have an election?", "Election", options)
			if (!pick || !menu.current() || map.office_election(faction))
				return
			if (!(map.is_faction_leader(src, faction) || (pick == ELECTION_LEADER && map.office_leader_open(faction))))
				return
			if (pick != ELECTION_LEADER && (!(pick in offered_offices) || menu.record["offices"] != offices || offices[pick] != offered_offices[pick]))
				return
			if (map.office_election_open(faction, pick))
				log_game("[key_name(src)] called an election for [pick] in [faction].")
		if ("Create an office")
			var/list/R = map.office_record(faction)
			if (length(R["offices"]) >= OFFICES_PER_FACTION)
				to_chat(src, SPAN_WARNING("[faction] already has [OFFICES_PER_FACTION] offices."))
				return
			var/name = office_name_clean(player_input(src, "Name the office (for example Treasurer, Registrar, Judge, Herald):", "New office", "", "text", null, TRUE))
			if (!length(name) || !map.is_faction_leader(src, faction))
				return
			if (map.office_find(faction, name))
				to_chat(src, SPAN_WARNING("There is already an office of [name]."))
				return
			R["offices"][name] = list()
			office_pick_powers(faction, name)
		if ("Change an office's powers")
			var/office = office_pick(faction, "Which office?")
			if (office)
				office_pick_powers(faction, office)
		if ("Abolish an office")
			var/office = office_pick(faction, "Abolish which office? Its holder loses it, and its seals lose their powers.")
			if (!office || !map.is_faction_leader(src, faction))
				return
			var/list/R = map.office_record(faction)
			R["offices"] -= office
			R["holders"] -= office
			to_chat(src, SPAN_NOTICE("The office of [office] is abolished."))
		if ("Appoint to an office")
			var/office = office_pick(faction, "Appoint to which office?")
			if (!office)
				return
			var/list/members = list()
			for (var/mob/living/human/M in human_mob_list)
				if (M.civilization == faction && M.stat != DEAD && M.client && faction_roster_account(M))
					members[M.real_name] = M
			var/pick = WWinput(src, "Appoint whom as [office]?", "Appoint", "Cancel", members + "Cancel")
			if (!pick || pick == "Cancel" || !(pick in members))
				return
			var/days = player_input(src, "For how many days (0 for no term, up to [OFFICE_TERM_MAX])?", "Appoint", 0, "num", null, TRUE)
			var/mob/living/human/M = members[pick]
			if (!isnum(days) || QDELETED(M) || M.civilization != faction || !map.is_faction_leader(src, faction))
				return
			if (map.office_appoint(faction, office, faction_house_key(M), M.real_name, days))
				map.office_announce(faction, "[M.real_name] is appointed [office].")
		if ("Dismiss from an office")
			var/office = office_pick(faction, "Dismiss the holder of which office?")
			if (!office || !map.is_faction_leader(src, faction))
				return
			var/list/R = map.office_record(faction)
			var/list/row = R["holders"][office]
			R["holders"] -= office
			if (islist(row))
				map.office_announce(faction, "[row[2]] is dismissed as [office].")
		if ("Set the term")
			var/list/R = map.office_record(faction)
			var/days = player_input(src, "How many days should the leader and elected officers serve before members may call a new election? (0 for no term, up to [OFFICE_TERM_MAX])", "Term", R["term"], "num", null, TRUE)
			if (!isnum(days) || !map.is_faction_leader(src, faction))
				return
			R["term"] = clamp(round(days), 0, OFFICE_TERM_MAX)
			map.office_leader_since(faction)
			to_chat(src, SPAN_NOTICE(R["term"] ? "Terms now last [R["term"]] days." : "Terms no longer run out."))

/// Asks this human to pick one of faction's offices. Returns it, or null.
/mob/living/human/proc/office_pick(faction, question)
	var/list/R = map.office_record(faction)
	var/list/offices = list()
	for (var/office in R["offices"])
		offices += office
	if (!offices.len)
		to_chat(src, SPAN_NOTICE("[faction] has no offices."))
		return null
	var/pick = WWinput(src, question, "Offices", "Cancel", offices + "Cancel")
	if (!pick || pick == "Cancel" || !(pick in offices) || !map.is_faction_leader(src, faction) || !map.office_find(faction, pick))
		return null
	return pick

// Toggles powers on an office until the leader picks Done.
/// Lets the leader of faction choose which powers office holds.
/mob/living/human/proc/office_pick_powers(faction, office)
	var/list/labels = faction_power_label_list()
	for (var/i in 1 to labels.len + 1)
		var/list/R = map.office_record(faction)
		var/list/powers = R["offices"][office]
		if (!islist(powers) || !map.is_faction_leader(src, faction))
			return
		var/list/options = list()
		for (var/p in labels)
			options["[(p in powers) ? "Remove" : "Add"]: [labels[p]]"] = p
		var/pick = WWinput(src, "Powers of [office]: [powers.len ? jointext(powers, ", ") : "none"].", "Office powers", "Done", options + "Done")
		if (!pick || pick == "Done" || !(pick in options))
			return
		powers = R["offices"][office]
		if (!islist(powers) || !map.is_faction_leader(src, faction))
			return
		var/p = options[pick]
		if (p in powers)
			powers -= p
		else
			powers += p

#undef OFFICE_NAME_MAX
#undef OFFICES_PER_FACTION
#undef OFFICE_TERM_MAX
#undef OFFICE_DAY
#undef ELECTION_TIME
#undef ELECTION_LEADER
#undef OFFICE_LEADER_AWAY_DAYS
