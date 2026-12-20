// Station security (code/modules/station_security/station_security.dm) in a running world:
// records, brig cell timers, cameras and stun batons.
/obj/map_metadata/security_fixture/New()
	return

/proc/sec_person(name, x)
	var/datum/mind/M = new(name)
	M.name = name
	var/mob/living/L = new /mob/living(locate(x, 1, 1))
	L.name = name
	L.real_name = name
	L.ckey = "secprobe[ckey(name)]"
	M.current = L
	L.mind = M
	return M

/proc/sec_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "station_security_result.txt")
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
	return "Security fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "station_security_result.txt")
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
	map = new /obj/map_metadata/security_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)

	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/datum/mind/hos = sec_person("Warden", 1)
	var/datum/mind/crook = sec_person("Crook", 2)
	R.join(hos, "security", TRUE)
	R.join(crook, "service", FALSE)
	var/datum/station_security/office = station_security()

	office.set_status("Crook", "Wanted", "Warden")
	office.add_crime("Crook", "Theft of the captain's spare", "Warden")
	var/datum/security_record/rec = office.records["Crook"]
	sec_check(rec && rec.status == "Wanted" && rec.crimes.len == 1 && rec.notes.len == 2, "records keep status, crimes and notes")
	sec_check(!office.set_status("Crook", "Executed"), "only known statuses can be set")

	var/obj/structure/simple_door/key_door/anyone/singledoor/D = new(locate(5, 5, 1))
	D.brig_cell = "cell1"
	var/obj/structure/brig_timer/T = new(locate(5, 6, 1))
	T.cell_id = "cell1"
	sec_check(T.start(0, "Crook") && T.start(5, "Crook") == null, "a timer refuses no time and starts with time set")
	sec_check(D.brig_held && rec.status == "Arrested" && T.timer_id, "a running timer holds the door and marks the prisoner")
	var/mob/living/warden = hos.current
	var/mob/living/human/security_tester/H = new(locate(5, 4, 1))
	var/obj/item/weapon/id_badge/badge = locate() in warden
	H.wear_id = badge
	badge.forceMove(H)
	sec_check(D.brig_refuses(H) && D.door_held_shut(H), "a held cell door refuses even security")
	T.release("Time is up.")
	sec_check(!D.brig_held && rec.status == "Released" && !T.timer_id && !T.release_at, "release frees the door and marks them released")
	sec_check(!D.brig_refuses(H) && !D.door_held_shut(H), "a freed cell door opens for security")

	var/obj/structure/security_camera/C = new(locate(2, 6, 1))
	sec_check(C in world_security_cameras(), "cameras join the network")
	C.break_camera()
	sec_check(C.broken && C.icon_state == "camerax", "a camera can be broken")

	var/obj/item/weapon/melee/stunbaton/B = new(locate(3, 3, 1))
	var/mob/living/victim = crook.current
	var/before = B.cell.charge
	sec_check(!B.baton_stun(victim, warden), "a baton that is off does nothing")
	B.on = TRUE
	sec_check(B.baton_stun(victim, warden) && B.cell.charge < before && victim.weakened > 0, "a baton that is on knocks down and spends charge")
	B.cell.charge = 0
	sec_check(!B.baton_stun(victim, warden) && !B.on, "an empty baton switches off")

	text2file("PASS: records, cell timers, cameras and batons work", "station_security_result.txt")
	del(world)

/mob/living/human/security_tester/New()
	return

/mob/living/human/security_tester/update_icons()
	return
