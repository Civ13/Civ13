// What a character does while their player is away: work for their faction, or
// rest. The player sets it per character, and a faction's leader sets whether
// members may work at all, both at the gateway's Characters desk
// (region_gateway.dm) or with While Away in a land. The choices travel between
// the worlds as shared player records, newest first:
//   "away_work"    slot, works  - this character works or rests (rests by default)
//   "away_faction" slot, works  - members of the faction this character leads
//                                 may work (they may by default)
//   "away_travel"  slot, works  - this character may carry freight to another land
//                                 (stays by default; faction_away_travel.dm)
// The land decides who leads a faction (faction_away_works() below), so a
// record from someone who leads nobody changes nothing. The work itself is in
// faction_away_work.dm.

/// The newest works setting of kind for this account's slot, or default when none was made.
/proc/character_away_setting(account, slot, kind, default)
	account = ckey(account)
	if(!length(account) || !isnum(slot))
		return default
	var/list/latest = null
	for(var/list/record in shared_records.records_for(account))
		if(record["kind"] != kind || record["revoked"])
			continue
		var/list/body = record["body"]
		if(!islist(body) || body["slot"] != slot)
			continue
		// Two choices in one second: the later one in the file counts.
		if(!latest || !shared_records.unix_after(shared_records.unix_value(latest["at"]), shared_records.unix_value(record["at"])))
			latest = record
	var/list/chosen = latest?["body"]
	return islist(chosen) ? chosen["works"] == 1 : default

/// TRUE when this character works while their player is away.
/proc/character_away_works(account, slot)
	return character_away_setting(account, slot, "away_work", FALSE)

/// TRUE when the faction this character leads lets its members work while away.
/proc/character_away_faction_works(account, slot)
	return character_away_setting(account, slot, "away_faction", TRUE)

/// Records a choice. Returns TRUE when it was a change.
/proc/character_away_choose(account, slot, works, faction = FALSE)
	account = ckey(account)
	if(!length(account) || !isnum(slot) || slot != round(slot) || slot < 1 || slot > character_slots_max)
		return FALSE
	works = works ? 1 : 0
	if((faction ? character_away_faction_works(account, slot) : character_away_works(account, slot)) == works)
		return FALSE
	return !!shared_records.add(account, faction ? "away_faction" : "away_work", list("slot" = slot, "works" = works), account)

/// The account whose records hold the settings of the character saved under owner, or null.
/proc/character_away_account(owner)
	var/account = owner_key_account(owner)
	if(!account || is_agent_account(account) || is_managed_player_account(account))
		return null
	return findtext(account, "d:") == 1 ? shared_records.account_ckey(account) : account

/// TRUE when H is the very character in faction's leader seat, not only of the leader's house.
/obj/map_metadata/proc/holds_faction_seat(mob/living/human/H, faction)
	var/list/seat = faction_leader_record(faction)
	return !!H && H.civilization == faction && seat?[4] == H

/// TRUE when faction's leader lets members work while away. A faction with no leader does.
/obj/map_metadata/proc/faction_away_works(faction)
	var/list/seat = faction_leader_record(faction)
	var/mob/living/human/leader = seat?[4]
	if(!istype(leader) || !leader.persistence_owner_ckey)
		return TRUE
	var/account = character_away_account(leader.persistence_owner_ckey)
	return !account || character_away_faction_works(account, owner_key_slot(leader.persistence_owner_ckey))

// --- The gateway's links ------------------------------------------------------

/// A Works or Rests link on the Characters screen. whose is "faction" for the faction this character leads.
/proc/region_gateway_choose_away(mob/new_player/lobby, slot, works, whose)
	var/client/C = lobby?.client
	if(!C || C.mob != lobby || !region_gateway_roster_enabled(C))
		return FALSE
	var/account = accolade_client_ckey(C)
	if(!region_gateway_roster_choice_allowed(C, character_slot_state(account), slot))
		return FALSE
	var/faction = whose == "faction"
	if(faction)
		var/list/summary = character_summary_for(account, slot)
		if(!summary?["leads"])
			return FALSE
	character_away_choose(account, slot, works, faction)
	region_gateway_show_roster(lobby)
	return TRUE

// --- In a land ----------------------------------------------------------------

/// Verb: choose what this character does while you are away.
/mob/living/human/proc/while_away_menu()
	set name = "While Away"
	set category = "Faction"
	set desc = "Choose whether your character works for your faction while you are logged off."
	if(!client || client.mob != src)
		return
	var/account = accolade_client_ckey(client)
	var/slot = client.character_slot
	if(!account || !persistence_bed_return_enabled())
		to_chat(src, SPAN_NOTICE("Characters do not work while away here."))
		return
	var/works = character_away_works(account, slot)
	var/list/choices = list(
		picker_option("Work", "By day your character gets up, eats, drinks and works for your faction: carrying goods to its stockpiles, farming its fields and felling its woodlots. They go back to bed at night. While up they can be hurt or robbed.", /obj/structure/closet/crate, works ? list("Chosen now") : null, null, "work"),
		picker_option("Rest", "Your character stays where you leave them.", /obj/structure/bed, works ? null : list("Chosen now"), null, "rest"))
	var/travels = character_away_travels(account, slot)
	choices += away_travel_options(travels) // faction_away_travel.dm
	var/faction = civilization
	var/leads = map.holds_faction_seat(src, faction)
	if(leads)
		var/open = character_away_faction_works(account, slot)
		choices += list(
			picker_option("Members may work", "Members of [faction] who chose to work do so while they are away.", /obj/item/stack/material/wood, open ? list("Chosen now") : null, null, "members_work"),
			picker_option("Members rest", "Nobody in [faction] works while away.", /obj/item/weapon/paper, open ? null : list("Chosen now"), null, "members_rest"))
	var/choice = pick_option(src, "What happens while you are logged off?", "While away", choices, works ? "work" : "rest")
	if(!choice || !client || client.mob != src || client.character_slot != slot)
		return
	switch(choice)
		if("work", "rest")
			character_away_choose(account, slot, choice == "work")
			to_chat(src, choice == "work" ? SPAN_NOTICE("[real_name] will work for their faction while you are away.") : SPAN_NOTICE("[real_name] will rest while you are away."))
		if("travel", "stay")
			character_away_choose_travel(account, slot, choice == "travel")
			to_chat(src, choice == "travel" ? SPAN_NOTICE("[real_name] may carry goods to neighbouring lands while you are away[works ? "" : ", once you also choose Work"].") : SPAN_NOTICE("[real_name] will not leave this land without you."))
		if("members_work", "members_rest")
			if(civilization != faction || !map.holds_faction_seat(src, faction))
				return
			character_away_choose(account, slot, choice == "members_work", TRUE)
			to_chat(src, choice == "members_work" ? SPAN_NOTICE("Members of [faction] may work while they are away.") : SPAN_NOTICE("Members of [faction] will rest while they are away."))
