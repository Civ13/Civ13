// ID badges and door access (code/modules/access/access.dm) in a running world:
// badges follow the duty roster, readers check them, the ID console writes them.
/obj/map_metadata/access_fixture/New()
	return

/proc/access_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "accessprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/access_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "access_result.txt")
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
	return "Access fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "access_result.txt")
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
	map = new /obj/map_metadata/access_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/mind/captain = access_person("Captain", 1)
	var/datum/mind/hop = access_person("Personnel", 2)
	var/datum/mind/chief = access_person("Chief", 3)
	var/datum/mind/tech = access_person("Tech", 4)
	R.join(captain, "command", TRUE)
	R.join(hop, "service", TRUE)
	R.join(chief, "engineering", TRUE)
	var/datum/crew_member/T = R.join(tech, "engineering", FALSE)
	var/obj/item/weapon/id_badge/B = locate() in tech.current
	access_check(B && B.owner == tech && ("engineering" in B.access) && !("engineering_head" in B.access) && B.assignment == "Engineering", "joining issues a department badge")
	var/obj/item/weapon/id_badge/CB = locate() in chief.current
	access_check(CB && ("engineering_head" in CB.access), "a head's badge carries head access")
	var/obj/item/weapon/id_badge/CAP = locate() in captain.current
	access_check(CAP && ("engineering_head" in CAP.access) && ("personnel" in CAP.access) && ("medical" in CAP.access), "the Captain's badge opens everything")

	R.assign(T, "Station Engineer", chief)
	access_check(B.assignment == "Station Engineer" && findtext(B.name, "Station Engineer"), "a post is written on the badge")
	var/turf/floor_spot = locate(3, 3, 1)
	B.forceMove(floor_spot) // dropped on the floor
	access_check(B.loc == floor_spot, "the badge lies on the floor")
	R.transfer(T, "medical", hop)
	access_check(("medical" in B.access) && !("engineering" in B.access), "moving departments rewrites the badge")
	access_check(B in world_id_badges(), "badges are listed wherever they lie")

	var/obj/structure/simple_door/key_door/anyone/singledoor/D = new(locate(2, 2, 1))
	D.req_access = list("engineering")
	var/mob/living/human/access_tester/H = new(locate(1, 2, 1))
	H.wear_id = B
	B.forceMove(H)
	access_check(D.access_refuses(H), "a reader refuses the wrong badge")
	H.wear_id = CB
	CB.forceMove(H)
	access_check(!D.access_refuses(H), "a reader opens for the right badge")
	var/obj/item/weapon/id_badge/spare = new(H)
	H.l_hand = spare
	H.r_hand = spare
	access_check(!D.access_refuses(H), "a blank badge in hand does not hide the worn one")
	H.l_hand = null
	H.r_hand = null

	var/obj/structure/id_console/C = new(locate(3, 3, 1))
	var/obj/item/weapon/id_badge/blank = new(C)
	C.inserted = blank
	access_check(C.register_inserted(chief, T), "a head cannot write another department's badge")
	access_check(!C.register_inserted(hop, T) && blank.owner == tech && ("medical" in blank.access), "the Head of Personnel writes anyone's badge")

	text2file("PASS: badges follow the roster and readers check them", "access_result.txt")
	del(world)

/mob/living/human/access_tester/New()
	return

/mob/living/human/access_tester/update_icons()
	return

/mob/living/human/access_tester/update_body(update_icons = 1, forced = FALSE)
	return

/mob/living/human/access_tester/update_hair(update_icons = 1)
	return

/mob/living/human/access_tester/regenerate_icons()
	return
