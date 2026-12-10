// Native faction offices probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/mob/groups/faction_offices.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/office_probe/New()
	map = src
/mob/living/human/office_probe
	var/obj/item/probe_hand = null
/mob/living/human/office_probe/New()
	icon_update = FALSE
	return
/mob/living/human/office_probe/get_active_hand()
	return probe_hand
/mob/living/human/office_probe/get_inactive_hand()
	return null
/mob/living/human/office_probe/restrained()
	return FALSE
/mob/living/human/office_probe/put_in_hands(obj/item/W)
	return FALSE
var/office_p_failures = 0
var/office_p_runtime_error = FALSE
/proc/office_p_check(condition, label)
	if (!condition)
		office_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	office_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/office_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		office_p_checks()
		office_p_title_checks()
	catch(var/exception/e)
		office_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = office_p_failures, "runtime_error" = office_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/office_p_member(name, ckey, x)
	var/mob/living/human/office_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "Eagles"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/office_p_checks()
	var/mob/living/human/office_probe/L = office_p_member("Ada Reeve", "adareeve", 10)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/office_probe/M = office_p_member("Bo Tanner", "botanner", 11)
	var/mob/living/human/office_probe/N = office_p_member("Cy Miller", "cymiller", 12)
	office_p_member("Di Weaver", "diweaver", 13)

	var/list/R = map.office_record("Eagles")
	office_p_check(("Treasurer" in R["offices"]) && ("Registrar" in R["offices"]), "a faction starts with a Treasurer and a Registrar")
	office_p_check(map.faction_power(L, "Eagles", "justice") && map.faction_power(L, "Eagles", "mint"), "the leader holds every power")
	office_p_check(!map.faction_power(M, "Eagles", "treasury"), "an ordinary member holds none")

	R["offices"]["Judge"] = list("justice")
	office_p_check(map.office_find("Eagles", "judge") == "Judge", "offices are found without regard to case")
	office_p_check(map.office_appoint("Eagles", "Judge", "botanner", "Bo Tanner", 3), "the leader appoints a judge")
	office_p_check(map.faction_power(M, "Eagles", "justice") && !map.faction_power(M, "Eagles", "treasury"), "an officer holds only the office's powers")
	office_p_check(("Judge" in map.offices_held(M)), "the office shows as held")
	R["holders"]["Judge"][3] = recruitment_now() - 6000 // realtime is good to about a minute
	office_p_check(!map.faction_power(M, "Eagles", "justice"), "an appointment ends with its term")

	var/obj/item/weapon/stamp/faction_seal/S = new(locate(12, 10, 1))
	S.seal_faction = "Eagles"
	S.seal_office = "judge"
	S.seal_serial = map.faction_seal_register("Eagles", "judge")
	N.probe_hand = S
	office_p_check(map.faction_power(N, "Eagles", "justice"), "a seal of an office lends its powers")
	S.seal_office = "Herald"
	office_p_check(!map.faction_power(N, "Eagles", "justice"), "a seal of an office without the power lends nothing")
	N.probe_hand = null

	office_p_check(!map.office_leader_open("Eagles"), "members cannot call a leader election while the leader serves with no term")
	map.faction_roster_add("Eagles", "adareeve")
	var/list/lrow = map.faction_rosters()["Eagles"]["adareeve"]
	lrow[2] = recruitment_now() - 864000 * 2
	office_p_check(!map.office_leader_open("Eagles"), "a leader away for two days still serves")
	lrow[2] = recruitment_now() - 864000 * 4
	office_p_check(map.office_leader_away("Eagles") && map.office_leader_open("Eagles"), "members can call a leader election once the leader has been away over three days")
	map.faction_rosters()["Eagles"] -= "adareeve"
	map.office_leader_since("Eagles")
	R["leader"][2] = recruitment_now() - 864000 * 4
	office_p_check(map.office_leader_open("Eagles"), "without a roster row, away counts from when the leadership began")
	R["leader"][2] = recruitment_now()
	office_p_check(!map.office_leader_open("Eagles"), "a new leader is not away")
	R["term"] = 1
	map.office_leader_since("Eagles")
	R["leader"][2] = recruitment_now() - 864000 * 2
	office_p_check(map.office_leader_open("Eagles"), "they can once the leader's term has run out")

	office_p_check(map.office_election_open("Eagles", "Leader"), "a leader election opens")
	office_p_check(!map.office_election_open("Eagles", "Judge"), "only one election at a time")
	office_p_check(map.office_stand("Eagles", "adareeve", "Ada Reeve") && map.office_stand("Eagles", "botanner", "Bo Tanner"), "members stand")
	office_p_check(!map.office_stand("Eagles", "botanner", "Bo Tanner"), "nobody stands twice")
	office_p_check(map.office_vote("Eagles", "botanner", "botanner") && map.office_vote("Eagles", "cymiller", "botanner") && map.office_vote("Eagles", "diweaver", "adareeve"), "members vote")
	office_p_check(!map.office_vote("Eagles", "cymiller", "adareeve"), "nobody votes twice")
	office_p_check(!map.office_vote("Eagles", "adareeve", "cymiller"), "votes go only to candidates")
	office_p_check(map.office_election_close("Eagles") == "botanner", "the most votes wins")
	office_p_check(map.is_faction_leader(M, "Eagles") && !map.is_faction_leader(L, "Eagles"), "the elected leader takes the leadership")
	office_p_check(!map.office_leader_open("Eagles"), "a new term begins")

	R["offices"]["Judge"] = list("justice")
	map.office_election_open("Eagles", "judge")
	map.office_stand("Eagles", "cymiller", "Cy Miller")
	map.office_stand("Eagles", "diweaver", "Di Weaver")
	map.office_vote("Eagles", "adareeve", "diweaver")
	map.office_vote("Eagles", "botanner", "cymiller")
	office_p_check(map.office_election_close("Eagles") == "cymiller", "a tie goes to whoever stood first")
	office_p_check(map.faction_power(N, "Eagles", "justice") && R["holders"]["Judge"][3] > recruitment_now(), "the elected officer serves the faction's term")

	map.office_election_open("Eagles", "Judge")
	R["election"][2] = recruitment_now() - 6000
	office_p_check(!map.office_election("Eagles") && !R["election"], "an overdue election closes when looked at")

	// Houses (faction_houses.dm): a player's characters share one candidacy,
	// one vote and the offices their house holds.
	var/mob/living/human/office_probe/W = office_p_member("Bea Tanner", "@2botanner", 14)
	var/mob/living/human/office_probe/Y = office_p_member("Cyra Miller", "@2cymiller", 15)
	office_p_check(map.faction_power(Y, "Eagles", "justice") && ("Judge" in map.offices_held(Y)), "another character of the officer's house acts for the office")
	office_p_check(map.office_appoint("Eagles", "Judge", "@2diweaver", "Di Weaver", 0) && R["holders"]["Judge"][1] == "diweaver", "an office is appointed to the house, not the character slot")
	office_p_check(!map.faction_power(Y, "Eagles", "justice") && !map.faction_power(N, "Eagles", "justice"), "the old officer's house loses the office")
	map.office_election_open("Eagles", "Judge")
	office_p_check(map.office_stand("Eagles", "@2cymiller", "Cyra Miller") && !map.office_stand("Eagles", "cymiller", "Cy Miller"), "a house stands once, whichever character stands")
	office_p_check(map.office_vote("Eagles", "@2botanner", "cymiller") && !map.office_vote("Eagles", "botanner", "cymiller"), "a house votes once, whichever character votes")
	office_p_check(map.office_election_close("Eagles") == "cymiller" && R["holders"]["Judge"][1] == "cymiller" && R["holders"]["Judge"][2] == "Cyra Miller", "the elected house holds the office under the character who stood")
	map.custom_civs["Eagles"][4] = W
	map.faction_roster_add("Eagles", "botanner")
	map.faction_rosters()["Eagles"]["botanner"][2] = recruitment_now() - 864000 * 4
	office_p_check(map.office_leader_away("Eagles"), "a leader from a second character slot is away by the house's roster row")
	map.faction_rosters()["Eagles"]["botanner"][2] = recruitment_now()
	office_p_check(!map.office_leader_away("Eagles"), "and not away while the house plays")
	map.custom_civs["Eagles"][4] = M
	R["holders"]["Judge"] = list("@2adareeve", "Ada Reeve", 0)
	R["leader"] = list("@2botanner", recruitment_now())
	map.office_election_open("Eagles", "Judge")
	R["election"][3] = list("@2cymiller" = "Cyra Miller", "cymiller" = "Cy Miller", "diweaver" = "Di Weaver")
	R["election"][4] = list("@2botanner" = "@2cymiller", "botanner" = "diweaver", "adareeve" = "diweaver")
	map.office_normalize()
	var/list/E = R["election"]
	office_p_check(R["holders"]["Judge"][1] == "adareeve" && R["leader"][1] == "botanner", "older office rows move to their house")
	office_p_check(islist(E) && E[3].len == 2 && E[3]["cymiller"] == "Cyra Miller" && E[4].len == 2 && E[4]["botanner"] == "cymiller" && E[4]["adareeve"] == "diweaver", "older elections keep one candidacy and one vote per house")
	R -= "election"

	R["offices"]["Odd"] = list("justice", "flying")
	R["holders"]["Gone"] = list("x", "y", 0)
	map.office_normalize()
	office_p_check(!("flying" in R["offices"]["Odd"]) && !("Gone" in R["holders"]), "unknown powers and holders of missing offices are dropped")
	map.office_rename("Eagles", "Hawks")
	office_p_check(islist(map.office_state()["Hawks"]) && !map.office_state()["Eagles"], "offices follow a faction rename")
	office_p_check(office_name_clean("leader") == "" && office_name_clean("Tax | Collector") == "Tax / Collector", "no office may be called Leader, and names are cleaned")

/datum/agent_character/office_title_probe
	var/title_response

/datum/agent_character/office_title_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (message == "Choose a title to give:" && kind == "text" && can_cancel)
		return title_response
	return ..()

/proc/office_p_title_checks()
	map.civilizations = TRUE
	var/mob/living/human/officer = office_p_member("Pat", "titleofficer", 20)
	var/mob/living/human/member = office_p_member("Steward Morgan", "titlemember", 21)
	member.religious_title = "Initiate"
	member.name = member.get_visible_name()
	officer.faction_perms = list(0, 0, 1)
	var/datum/agent_character/office_title_probe/A = new
	agent_characters[officer] = A
	usr = officer
	for (var/answer in list("Speaker", null, "Steward"))
		A.pending_choice = member
		A.pending_choice_until = world.time + 30
		A.title_response = answer
		officer.Add_Title()
		var/expected = isnull(answer) ? "Speaker" : answer
		office_p_check(member.title == expected && member.name == "[expected] Initiate Steward Morgan", "title assignment, cancellation and replacement use the current title: [expected]")
	A.pending_choice = member
	A.pending_choice_until = world.time + 30
	officer.Remove_Title()
	office_p_check(!member.title && member.real_name == "Steward Morgan" && member.name == "Initiate Steward Morgan", "removing a title preserves both the birth name and religious title")
	var/obj/item/clothing/mask/mask = new
	mask.flags_inv |= HIDEFACE
	member.wear_mask = mask
	member.name = member.get_visible_name()
	A.pending_choice = member
	A.pending_choice_until = world.time + 30
	A.title_response = "Scribe"
	officer.Add_Title()
	office_p_check(member.title == "Scribe" && member.name == "Unknown", "assigning a title keeps an obscured face unknown")
	agent_characters -= officer
