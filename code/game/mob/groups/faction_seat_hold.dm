// A faction leader who leaves this land (a region gate, a sea or land edge, a
// flight) keeps the seat (Val, 2026-12-02). The departing body is deleted, so
// the seat is held for the leader's house (faction_houses.dm) instead: no one
// else may claim the vacancy or call a leader election, and the house's next
// character to arrive here in the faction takes the seat back. After
// office_leader_away_days() the hold lapses like any absent leader's seat
// (faction_offices.dm): members may then claim it or elect someone, but a
// returning leader still takes it back while it stands vacant.
//
// State in the faction's office record (map.faction_recruitment, durable and
// renamed with the faction): "away_leader" = list(house, left_at realtime).

/// Returns the faction's held seat row list(house, left_at), or null. Drops a stale or malformed hold.
/obj/map_metadata/proc/faction_seat_hold_row(faction)
	if (!faction || faction == "none")
		return null
	var/list/S = office_state()
	var/list/R = S[faction]
	if (!islist(R) || !("away_leader" in R))
		return null
	var/list/row = R["away_leader"]
	var/list/civ_data = faction_leader_record(faction)
	var/mob/living/human/seat = civ_data ? civ_data[4] : null
	// Someone took the seat after the hold lapsed: the hold is over.
	if (!islist(row) || row.len != 2 || !istext(row[1]) || !isnum(row[2]) || !civ_data || (istype(seat) && !QDELETED(seat)))
		R -= "away_leader"
		return null
	return row

/// Returns TRUE while the faction's seat is held for an absent leader's house other than H's.
/obj/map_metadata/proc/faction_seat_blocks_claim(faction, mob/living/human/H)
	var/list/row = faction_seat_hold_row(faction)
	if (!row || recruitment_now() - row[2] > office_leader_away_limit())
		return FALSE
	return !H || faction_house_key(H) != row[1]

/// Called as a human is deleted: hands a held leader seat to another character of the house here, or holds it for the house.
/mob/living/human/proc/faction_seat_departs()
	if (!map || !civilization || civilization == "none")
		return
	var/faction = civilization
	var/list/civ_data = map.faction_leader_record(faction)
	if (!civ_data || civ_data[4] != src)
		return
	var/house = faction_house_key(src)
	if (house)
		for (var/mob/living/human/H in faction_house_characters(house))
			if (H != src && H.civilization == faction)
				civ_data[4] = H
				return
	// Never leave a deleted character in the seat: every world save would refuse it.
	civ_data[4] = null
	if (!house)
		return
	var/list/R = map.office_record(faction)
	R["away_leader"] = list(house, recruitment_now())
	log_game("[faction]'s leader [real_name] left this land; the seat is held for their house.")

/// Called when a character arrives in this land: takes back the leader seat held for its house. Returns TRUE when it did.
/mob/living/human/proc/faction_seat_returns()
	if (!map || !civilization || civilization == "none" || stat == DEAD)
		return FALSE
	var/faction = civilization
	var/list/row = map.faction_seat_hold_row(faction)
	if (!row || faction_house_key(src) != row[1])
		return FALSE
	var/list/R = map.office_record(faction)
	R -= "away_leader"
	var/list/civ_data = map.faction_leader_record(faction)
	civ_data[4] = null
	if (!map.change_faction_leader(faction, null, src))
		return FALSE
	to_chat(src, SPAN_NOTICE("You take up the leadership of [faction] again."))
	log_game("[real_name] returned and took back the leadership of [faction].")
	return TRUE
