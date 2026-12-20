// Traitors (code/modules/station_traitor) in a running world: picking,
// objectives, code phrases, the uplink and the agent badge.
/obj/map_metadata/traitor_fixture/New()
	return

/proc/tr_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "trprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/tr_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "station_traitor_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Traitor fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "station_traitor_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/traitor_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/mind/captain = tr_person("Captain Vale", 1)
	var/datum/mind/officer = tr_person("Officer Reyes", 2)
	var/datum/mind/cook = tr_person("Cook Abel", 3)
	var/datum/mind/tech = tr_person("Tech Brin", 4)
	var/datum/mind/medic = tr_person("Medic Cole", 5)
	R.join(captain, "command", TRUE)
	R.join(officer, "security", FALSE)
	R.join(cook, "service", FALSE)
	R.join(tech, "engineering", FALSE)
	R.join(medic, "medical", FALSE)

	tr_check(traitor_count_for(3) == 0 && traitor_count_for(5) == 1 && traitor_count_for(12) == 2, "one traitor per six crew, none below four")
	tr_check(!traitor_candidate(captain) && !traitor_candidate(officer) && traitor_candidate(cook), "the Captain and security are never picked")
	var/list/picked = traitor_pick(5)
	tr_check(picked.len == 3, "only the three eligible crew can be picked")
	for (var/datum/antagonist/traitor/P in picked)
		tr_check(!(P.owner in list(captain, officer)), "picked traitors are not security or the Captain")
	tr_check(!cook.add_antag_datum(/datum/antagonist/traitor), "nobody is a traitor twice")

	var/datum/antagonist/traitor/T = cook.has_antag_datum(/datum/antagonist/traitor)
	tr_check(T.objectives.len == 3 && istype(T.objectives[3], /datum/objective/survive), "a traitor gets two kill or steal objectives and one to stay alive")
	var/datum/traitor_codewords/C = traitor_codewords()
	tr_check(C.phrases.len == 3 && C.responses.len == 3 && !length(C.phrases & C.responses), "three code phrases and three different answers")
	var/notes = jointext(cook.notes[T.notes_title()], " ")
	tr_check(findtext(notes, T.uplink.code) && findtext(notes, C.phrases[1]), "the notes keep the uplink code and code phrases")

	var/obj/structure/modular_computer/desktop/PC = new(locate(6, 6, 1))
	tr_check(crew_message_send(cook, "Tech Brin", "wrong code", PC) && !PC.uplink, "an ordinary message opens nothing")
	var/before_messages = R.messages.len
	tr_check(crew_message_send(cook, "Tech Brin", T.uplink.code, PC) == "Message sent." && PC.uplink == T.uplink, "the uplink code opens the uplink on that computer")
	tr_check(R.messages.len == before_messages, "the code is never delivered as a message")
	tr_check("uplink" in PC.installed_programs(), "an open uplink shows as a program")
	var/list/data = uplink_computer_data(PC)
	tr_check(data["crystals"] == 20 && length(data["items"]) == length(uplink_catalogue()), "the window lists every item and the crystals")

	var/mob/living/human/traitor_tester/H = new(locate(6, 5, 1))
	uplink_computer_action(PC, "uplink_buy", list("value" = "garrote"), H)
	var/turf/HT = get_turf(H)
	var/obj/item/garrote/G = (locate(/obj/item/garrote) in H.contents) || (locate(/obj/item/garrote) in HT.contents)
	tr_check(G && T.uplink.crystals == 16 && ("Garrote" in T.uplink.bought), "buying spends crystals and puts the item in hand")
	T.uplink.crystals = 3
	tr_check(findtext(uplink_computer_action(PC, "uplink_buy", list("value" = "silenced_pistol"), H), "Not enough") && T.uplink.crystals == 3, "an item costing more than is left cannot be bought")
	tr_check(findtext(T.roundend_report(), "Garrote"), "the round-end report lists what was bought")
	uplink_computer_action(PC, "uplink_lock", null, H)
	tr_check(!PC.uplink && !("uplink" in PC.installed_programs()), "locking hides the uplink again")

	var/obj/item/weapon/id_badge/captains = new(locate(7, 7, 1))
	captains.access = list("command", "command_head", "bridge")
	var/obj/item/weapon/id_badge/agent/A = new(locate(7, 7, 1))
	tr_check(A.agent_copy_access(captains) == 3 && ("command_head" in A.access), "an agent badge copies another badge's access")
	var/datum/objective/steal/station/S = new
	S.owner = cook
	S.access_word = "command_head"
	S.set_item(/obj/item/weapon/id_badge, "the Captain's ID badge")
	var/mob/living/body = cook.current
	var/obj/item/weapon/id_badge/plain = new(body)
	plain.access = list("service")
	tr_check(!S.check_completion(), "any other badge does not count as the Captain's")
	A.forceMove(body)
	tr_check(!S.check_completion(), "an agent copy of the Captain's badge does not count")
	captains.forceMove(body)
	tr_check(S.check_completion(), "holding the Captain's badge completes the theft")
	var/obj/item/weapon/id_badge/spare = new(locate(7, 7, 1))
	spare.access = list("command_head")
	S.target_badge = WEAKREF(spare)
	tr_check(!S.check_completion(), "a named badge must be that very badge")
	spare.forceMove(body)
	tr_check(S.check_completion(), "holding the named badge completes the theft")

	text2file("PASS: traitors are picked, briefed and equipped", "station_traitor_result.txt")
	del(world)

/mob/living/human/traitor_tester/New()
	return

/mob/living/human/traitor_tester/update_icons()
	return
