// Stubs for the membership helpers' world dependencies; the logic under test
// is the production code copied next to this file by run.py.
#define DEAD 2
#define QDELETED(X) (!X || X:gc_destroyed)
/datum/var/gc_destroyed = null
var/global/obj/map_metadata/map
var/global/list/probe_failures = list()

/proc/to_chat(target, message)
	return

// Activity records and accolades are outside this fixture.
/datum/probe_activity/proc/node_done(faction, node_id, era)
	return
/datum/probe_activity/proc/faction_event(mob/M, kind, faction)
	return
var/global/datum/probe_activity/player_activity = new

/mob/living/human
	var/colony_origin = null
	var/colony_origin_leader = FALSE
	var/civilization = "none"
	var/leader = FALSE
	var/list/faction_perms = list(0,0,0,0)
	var/list/left_factions = list()
	var/title = ""
	var/real_name = ""
	var/research_role = null
	var/persistence_owner_ckey = null
	var/stat = 0
	var/title_verbs = TRUE

/mob/living/human/proc/make_commander()
	return
/mob/living/human/proc/make_title_changer()
	return
/mob/living/human/proc/grant_faction_symbol_editor()
	return
/mob/living/human/proc/remove_commander()
	return
/mob/living/human/proc/remove_title_changer()
	title_verbs = FALSE
/mob/living/human/proc/remove_faction_symbol_editor()
	return

/obj/map_metadata
	var/list/custom_civs = list()
	var/list/faction_research_director = list()

// Rosters and member limits are probed in tests/faction_recruitment; here no
// faction is ever full and the roster calls do nothing.
/obj/map_metadata/proc/faction_full_for(faction, account)
	return FALSE
/obj/map_metadata/proc/faction_member_limit(faction)
	return 20
/obj/map_metadata/proc/faction_roster_add(faction, account)
	return TRUE
/obj/map_metadata/proc/faction_roster_remove(faction, account)
	return

// Houses (faction_houses.dm) are probed in tests/faction_houses; here no
// character has an account, so each one is a house of its own.
#define SPAN_NOTICE(X) X
var/global/list/human_mob_list = list()
/proc/owner_key_account(key)
	return key
/proc/faction_roster_account(mob/living/human/H)
	return H.persistence_owner_ckey
/proc/faction_rename_assoc_key(list/L, old_key, new_key)
	return
/obj/map_metadata/var/list/player_houses_state = list()
/obj/map_metadata/proc/player_house_bound_id(account)
	return null
/obj/map_metadata/proc/faction_rosters()
	return list()
/obj/map_metadata/proc/faction_roster(faction)
	return list()
/obj/map_metadata/var/list/probe_recruitment = list()
/obj/map_metadata/proc/recruitment_state()
	return probe_recruitment
/mob/living/human/proc/restrained()
	return FALSE


#define SPAN_WARNING(X) X
var/global/probe_now = 1000
/proc/recruitment_now()
	return probe_now
/proc/office_leader_away_limit()
	return 100
/proc/log_game(text)
	return
/obj/map_metadata/var/list/probe_offices = list()
/obj/map_metadata/proc/office_state()
	return probe_offices
/obj/map_metadata/proc/office_record(faction)
	if (!islist(probe_offices[faction]))
		probe_offices[faction] = list()
	return probe_offices[faction]

/proc/check(condition, label)
	if (!condition)
		probe_failures += label

/proc/make_human(name, faction, owner)
	var/mob/living/human/H = new
	H.real_name = name
	H.name = name
	H.civilization = faction
	H.persistence_owner_ckey = owner
	human_mob_list += H
	return H

/proc/gone(mob/living/human/H)
	H.faction_seat_departs()
	H.gc_destroyed = 1
	human_mob_list -= H

/world/New()
	..()
	try
		run_probe()
	catch(var/exception/E)
		probe_failures += "runtime: [E.name] line [E.line]"
	text2file(probe_failures.len ? "FAIL: [jointext(probe_failures, "; ")]\n" : "PASS\n", "result.txt")
	del(world)

/proc/run_probe()
	map = new
	var/mob/living/human/L = make_human("Lea", "Alpha", "lea")
	var/mob/living/human/R = make_human("Rex", "Alpha", "rex")
	map.custom_civs["Alpha"] = list(0, 0, 0, L, 0)

	// The leader leaves this land: the seat is held for their house.
	gone(L)
	check(isnull(map.custom_civs["Alpha"][4]), "a departed leader never stays in the seat")
	var/list/row = map.faction_seat_hold_row("Alpha")
	check(islist(row) && row[1] == "lea" && row[2] == 1000, "the seat is held for the leader's house")
	check(map.faction_seat_blocks_claim("Alpha", R), "another member cannot claim a held seat")
	check(map.faction_seat_blocks_claim("Alpha", null), "no election while the seat is held")
	check(!R.faction_seat_returns(), "another house cannot take the held seat back")

	// The leader comes back: a new body of the same house takes the seat.
	var/mob/living/human/L2 = make_human("Lea", "Alpha", "lea")
	check(L2.faction_seat_returns(), "the returning leader takes the seat back")
	check(map.custom_civs["Alpha"][4] == L2 && L2.leader, "the returning leader holds the seat")
	check(!map.faction_seat_hold_row("Alpha"), "the hold ends on return")

	// A house character still here keeps the seat instead of a hold.
	var/mob/living/human/kin = make_human("Kit", "Alpha", "lea")
	gone(L2)
	check(map.custom_civs["Alpha"][4] == kin, "another character of the house here keeps the seat")
	check(!map.faction_seat_hold_row("Alpha"), "no hold while the house is still here")

	// The hold lapses: members may claim it, and that ends the hold.
	gone(kin)
	check(map.faction_seat_hold_row("Alpha"), "the last house character leaving holds the seat")
	probe_now += 101
	check(!map.faction_seat_blocks_claim("Alpha", R), "a lapsed hold blocks no claim")
	check(map.change_faction_leader("Alpha", null, R), "a member claims the lapsed seat")
	check(!map.faction_seat_hold_row("Alpha"), "a claimed seat ends the hold")
	var/mob/living/human/L3 = make_human("Lea", "Alpha", "lea")
	check(!L3.faction_seat_returns() && map.custom_civs["Alpha"][4] == R, "a returning leader does not unseat the new leader")

	// A lapsed hold still returns a vacant seat to the leader.
	map.custom_civs["Beta"] = list(0, 0, 0, null, 0)
	var/mob/living/human/B = make_human("Bo", "Beta", "bo")
	map.custom_civs["Beta"][4] = B
	gone(B)
	probe_now += 500
	var/mob/living/human/B2 = make_human("Bo", "Beta", "bo")
	check(B2.faction_seat_returns() && map.custom_civs["Beta"][4] == B2, "a lapsed hold on a vacant seat still returns it")

	// Characters without a house never leave a hold, and non-leaders change nothing.
	var/mob/living/human/N = make_human("Ned", "Gamma", null)
	map.custom_civs["Gamma"] = list(0, 0, 0, N, 0)
	var/mob/living/human/M = make_human("Mo", "Gamma", "mo")
	gone(M)
	check(map.custom_civs["Gamma"][4] == N, "a member leaving does not touch the seat")
	gone(N)
	check(isnull(map.custom_civs["Gamma"][4]) && !map.faction_seat_hold_row("Gamma"), "a houseless leader leaves a plain vacancy")
