// Open space on a round map (code/modules/space/orbit_eva.dm): a map that is
// not the orbit world turns drift, handholds and tethers on through its map
// settings, and its vacuum is unbreathable and cold without any switch.
/obj/map_metadata/space_fixture
	var/vacuum = TRUE

/obj/map_metadata/space_fixture/New()
	return

/obj/map_metadata/space_fixture/open_space_eva()
	return vacuum

/mob/living/human/space_tester/New()
	return

/mob/living/human/space_tester/update_icons()
	return

/mob/living/human/space_tester/update_body(update_icons = 1, forced = FALSE)
	return

/mob/living/human/space_tester/update_hair(update_icons = 1)
	return

/mob/living/human/space_tester/update_inv_shoes(update_icons = 1)
	return

/mob/living/human/space_tester/regenerate_icons()
	return

/mob/living/human/space_tester/movement_delay()
	return 1

/proc/space_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "space_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Open space fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "space_result.txt")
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
	var/obj/map_metadata/space_fixture/M = new
	map = M
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"

	space_check(!orbit_world(), "the fixture is not the orbit world")
	space_check(open_space_eva(), "a station map turns spacewalks on")
	var/turf/vacuum = locate(4, 2, 1)
	space_check(!vacuum.outside_air_breathable() && vacuum.outside_ambient_c() <= -50, "round map vacuum is unbreathable and cold")

	new /obj/structure/orbit_truss(locate(2, 2, 1))
	space_check(locate(3, 2, 1).orbit_handhold(), "a truss beside you is a handhold")
	space_check(!locate(5, 2, 1).orbit_handhold(), "open space offers no handhold")

	var/mob/living/human/space_tester/H = new(locate(3, 2, 1))
	H.m_intent = "stealth"
	H.Move(locate(4, 2, 1), EAST)
	space_check(orbit_drifters[H] == EAST, "pushing off from a handhold drifts")
	var/turf/here = H.loc
	space_check(!here.Exit(H, locate(4, 3, 1)), "no steering while drifting")
	orbit_drift_step(H)
	space_check(H.x == 5 && H.y == 2, "drift carries you one tile")
	new /obj/structure/orbit_truss(locate(8, 2, 1))
	for (var/i in 1 to 3)
		orbit_drift_step(H)
	space_check(isnull(orbit_drifters[H]) && H.x == 7, "a drifter catches the next handhold")

	orbit_stop_drift(H)
	H.forceMove(locate(3, 2, 1))
	M.vacuum = FALSE
	space_check(!open_space_eva(), "a map without vacuum keeps spacewalks off")
	H.Move(locate(4, 2, 1), EAST)
	space_check(!orbit_drifters[H] && H.x == 4, "with spacewalks off a step is an ordinary step")

	text2file("PASS: open space works on a round map", "space_result.txt")
	del(world)
