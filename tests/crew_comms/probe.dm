// Crew radio channels (code/modules/crew_round/crew_comms.dm) in a running world:
// headsets follow the duty roster, hear their channels and send on them.
/obj/map_metadata/crew_comms_fixture/New()
	return

/proc/comms_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "commsprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/comms_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "crew_comms_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 4
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Crew comms fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "crew_comms_result.txt")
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
	map = new /obj/map_metadata/crew_comms_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/mind/captain = comms_person("Captain", 1)
	var/datum/mind/chief = comms_person("Chief", 2)
	var/datum/mind/tech = comms_person("Tech", 3)
	R.join(captain, "command", TRUE)
	R.join(chief, "engineering", TRUE)
	var/datum/crew_member/T = R.join(tech, "engineering", FALSE)
	var/obj/item/weapon/radio/walkietalkie/headset/crew/H = locate() in tech.current
	comms_check(H && H.owner == tech && H.freq == "Crew", "joining issues a crew headset on the common channel")
	comms_check(("Engineering" in H.channels) && !("Medical" in H.channels) && !("Command" in H.channels), "a member hears their own department only")
	var/obj/item/weapon/radio/walkietalkie/headset/crew/CH = locate() in chief.current
	comms_check(CH && ("Engineering" in CH.channels) && ("Command" in CH.channels), "a head also hears the command channel")
	var/obj/item/weapon/radio/walkietalkie/headset/crew/CAP = locate() in captain.current
	comms_check(CAP && ("Medical" in CAP.channels) && ("Engineering" in CAP.channels) && ("Command" in CAP.channels), "the Captain hears every channel")

	comms_check(radio_crew_channel_matches(H, "Engineering") && !radio_crew_channel_matches(H, "Medical"), "a headset hears only the channels it carries")
	var/datum/department/E = crew_channel_asked(":e the core is hot")
	comms_check(E && E.id == "engineering" && !crew_channel_asked(":q hello") && !crew_channel_asked("hello"), "a key picks a department's channel")

	// What is really heard, sent the way a player sends it.
	var/mob/living/human/comms_listener/sender = new(locate(1, 4, 1))
	var/mob/living/human/comms_listener/listener = new(locate(4, 4, 1))
	var/obj/item/weapon/radio/walkietalkie/headset/crew/out = new(sender)
	out.channels = list("Engineering", "Medical")
	sender.l_ear = out
	var/obj/item/weapon/radio/walkietalkie/headset/crew/ear = new(listener)
	ear.channels = list("Engineering")
	civ_radio_register(ear)
	var/datum/department/medical = crew_department_named("Medical")
	comms_check(crew_channel_send(sender, E, "the core is hot") && listener.heard == 1, "a department channel reaches a headset that carries it")
	comms_check(crew_channel_send(sender, medical, "the patient is contagious") && listener.heard == 1, "a department channel stays off the other headsets")
	radio_broadcast(out, "lunch is ready", sender)
	comms_check(listener.heard == 2, "the common channel reaches every headset")
	// Two people who tune away from the crew's channel hear each other there, and can tune back.
	out.freq = 150
	civ_radio_register(out)
	radio_broadcast(out, "anybody on this one?", sender)
	comms_check(listener.heard == 2, "a frequency nobody else is tuned to stays silent")
	ear.freq = 150
	civ_radio_register(ear)
	radio_broadcast(out, "over here", sender)
	comms_check(listener.heard == 3, "two headsets on one frequency hear each other")
	comms_check(("Crew" in ear.multifreqlist_selectable) && ("Crew" in ear.multifreqlist), "a tuned headset still hears the crew and can be set back")

	H.forceMove(locate(4, 4, 1)) // left on a table
	R.transfer(T, "medical", captain)
	comms_check(("Medical" in H.channels) && !("Engineering" in H.channels), "moving departments rewrites the headset wherever it lies")
	var/obj/comms_probe_set/SET = new(locate(1, 1, 1))
	SET.freq = "Medical"
	comms_check(radio_heard_freq(H, SET) == "Medical" && radio_heard_freq(H, H) == H.freq, "a headset names the department channel a standing set sends on")

	var/list/manifest = crew_manifest_data()
	var/list/eng = null
	for (var/list/D in manifest)
		if (D["id"] == "engineering")
			eng = D
	comms_check(manifest.len == 7 && eng && eng["head"] == "Chief", "the manifest lists every department and its head")
	comms_check(crew_message_send(tech, "Chief", "Reactor is warm") == "Message sent to Chief." && crew_message_send(tech, "Nobody", "hi") != "Message sent to Nobody.", "the messenger sends to crew by name only")
	var/list/inbox = crew_messenger_data(chief.current)
	var/list/msgs = inbox["messages"]
	var/list/first = msgs.len ? msgs[1] : list()
	comms_check(first["from"] == "Tech" && first["text"] == "Reactor is warm" && !first["mine"], "the recipient reads the message in their inbox")
	comms_check(("manifest" in crew_computer_programs()) && ("messenger" in crew_computer_programs()), "a running crew adds both programs to computers")

	text2file("PASS: crew headsets follow the roster and carry their channels", "crew_comms_result.txt")
	del(world)


// Somebody online who counts what their radio says.
/mob/living/human/comms_listener
	var/heard = 0

/mob/living/human/comms_listener/New()
	return

/mob/living/human/comms_listener/broadcast_online()
	return TRUE

/mob/living/human/comms_listener/hear_radio(message, verb = "says", datum/language/language = null, mob/speaker = null, obj/destination = null, obj/origin = null)
	heard++

// Stands in for a standing radio set: any transmitter with a freq.
/obj/comms_probe_set
	var/freq
