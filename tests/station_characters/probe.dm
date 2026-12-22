// Characters of the persistent station (code/modules/station_persistence/station_characters.dm)
// in a running world. No client connects: the parts that hand a body to a
// player are the main world's own (region_travel_claim).
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/dirt
	area = /area/caribbean

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "The station characters fixture has no remote operations."

/obj/map_metadata/station_crew/extended/characters_fixture/New()
	return

/obj/map_metadata/nomads/characters_fixture/New()
	return

/proc/sc_result(text)
	fdel("station_characters_result.txt")
	text2file(text, "station_characters_result.txt")

/proc/sc_check(condition, text)
	if (condition)
		return
	world.log << "FAIL: [text]"
	sc_result("FAIL: [text]")
	del(world)
	sleep(1)

/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	sc_result("FAIL: runtime [e] on [e.file]:[e.line]")
	del(world)
	sleep(1)

/proc/sc_badge(mob/living/human/H)
	for (var/obj/item/weapon/id_badge/B in H.get_contents())
		return B
	return null

/proc/sc_headset(mob/living/human/H)
	for (var/obj/item/weapon/radio/walkietalkie/headset/crew/C in H.get_contents())
		return C
	return null

/world/New()
	OpenPort("none")
	generate_gameid()
	if (!config)
		config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.nanomanager = new /datum/nanomanager
	Master.start_timer_loop()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	season = "SUMMER"
	time_of_day = "Midday"

	// The main world's region the record is read in, and the station it is written on.
	var/obj/map_metadata/nomads/characters_fixture/region = new
	region.persistence = TRUE
	var/obj/map_metadata/station_crew/extended/characters_fixture/station = new
	station.persistence = TRUE
	map = station
	var/turf/cabin = locate(6, 6, 1)
	cabin.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	latejoin_turfs["JoinLateStation"] = list(cabin)
	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/station_shift/S = station_shift_start(TRUE)
	deltimer(S.ferry_timer)

	var/mob/living/human/H = new(cabin)
	H.persistence_owner_ckey = "probecook"
	H.mind = new /datum/mind("probecook")
	H.mind.current = H
	var/datum/job/civilian/crew_round/station/service/J = new
	J.equip(H)
	var/datum/crew_member/M = R.member(H.mind)
	var/post = M.department.posts[2]
	sc_check(R.assign(M, post, "Ada Probe"), "a post is given")
	var/obj/item/weapon/storage/backpack/satchel/bag = H.back
	var/obj/item/weapon/wrench/W = new(bag)
	W.name = "the cook's wrench"
	var/obj/item/stack/material/steel/steel = new(bag)
	steel.amount = 6
	H.take_overall_damage(12, 5)
	H.nutrition = 321
	H.water = 88
	var/obj/item/weapon/id_badge/badge = sc_badge(H)
	sc_check(badge && badge.owner == H.mind && badge.access.len, "a badge is given")
	sc_check(sc_headset(H), "a headset is given")
	var/access = jointext(badge.access, ",")
	var/channel = json_encode(sc_headset(H).vars["channels"])
	var/who = H.real_name
	var/list/before = region_admin_send_fingerprint(H)

	// Nobody is put away where nothing is saved, nor someone without an account.
	station.persistence = FALSE
	sc_check(station.station_departs(H) && !station.away_crew.len, "nobody is put away on a round server")
	station.persistence = TRUE
	H.persistence_owner_ckey = null
	sc_check(station.station_departs(H) && !station.away_crew.len, "nobody is put away without an account")
	H.persistence_owner_ckey = "probecook"

	// Leaving, as ferry_out_of_sight() does.
	sc_check(station.station_departs(H), "the character may leave")
	sc_check(islist(station.away_crew["probecook"]), "the character is put away")
	R.leave(H.mind)
	qdel(H)
	// Through the save's round state and back.
	station.away_crew = json_decode(json_encode(station.away_crew))
	var/list/row = station.away_crew["probecook"]
	sc_check(row["post"] == post && row["department"] == "service", "the record has the post")

	// The same record in a region of the main world.
	map = region
	var/list/P = region_travel_decode(row["character"])
	sc_check(P, "a region reads the record")
	var/mob/living/human/there = region_travel_build(P, locate(3, 3, 1))
	var/list/changed = region_admin_send_fingerprint_diff(before, region_admin_send_fingerprint(there))
	sc_check(!changed.len, "the character arrives in a region as they left: [jointext(changed, "; ")]")
	sc_check(there.real_name == who && there.persistence_owner_ckey == "probecook", "it is the same person")
	there.persistence_owner_ckey = null
	qdel(there)

	// And back aboard the station.
	map = station
	var/mob/living/human/back = station_unpack(row)
	sc_check(back && back.loc == cabin && back.real_name == who, "the character is built aboard the shuttle")
	var/datum/crew_member/again = station_rejoin(back, row, "probecook")
	sc_check(again && again.department.id == "service" && again == R.member(back.mind), "they are back on the roster")
	sc_check(again.post == post && back.mind.assigned_role == post, "the post is theirs again")
	badge = sc_badge(back)
	sc_check(badge && badge.owner == back.mind && jointext(badge.access, ",") == access, "the badge is theirs again")
	sc_check(sc_headset(back) && sc_headset(back).owner == back.mind && json_encode(sc_headset(back).vars["channels"]) == channel, "the headset is theirs again")
	changed = region_admin_send_fingerprint_diff(before, region_admin_send_fingerprint(back))
	sc_check(!changed.len, "the character comes back as they left: [jointext(changed, "; ")]")
	sc_result("PASS: characters")
	del(world)
