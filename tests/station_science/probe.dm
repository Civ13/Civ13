// Station science (code/modules/station_science/station_science.dm) in a
// running world: points from the analyser and the microgravity lab, research
// tiers, and tier-locked crates at the order console.
/obj/map_metadata/science_fixture/New()
	return

/proc/science_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "science_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 6
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Science fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "science_result.txt")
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
	map = new /obj/map_metadata/science_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		if (T.x == 1 || T.y == 1 || T.x == 5 || T.y == 5)
			T.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)



	var/datum/station_science/office = station_science()
	science_check(office.tier() == 0, "the station starts at tier 0")
	science_check(station_cargo().request("radiators", "Tester") == "Radiator panels needs research tier 1.", "a tier 1 crate is locked at tier 0")

	var/obj/structure/research_analyser/A = new(locate(2, 2, 1))
	var/mob/living/human/science_tester/H = new(locate(3, 2, 1))
	var/obj/item/stack/material/electronics/E = new(H)
	E.amount = 20
	H.put_in_active_hand(E)
	A.attackby(E, H)
	science_check(office.points == 60 && QDELETED(E), "the analyser takes electronics apart for points")
	var/obj/item/flashlight/F = new(H)
	H.put_in_active_hand(F)
	A.attackby(F, H)
	science_check(office.points == 60 && !QDELETED(F), "it learns nothing from ordinary things")

	var/obj/structure/zero_g_lab/L = new(locate(3, 3, 1))
	science_check(L.work_refusal() == "Run a cable to it to power it.", "the microgravity lab works in a sealed station room ([L.work_refusal()])")
	for (var/i in 1 to 4)
		station_science_batch(L, "semiconductor crystals")
	science_check(office.points == 100 && office.tier() == 1, "lab batches raise the research tier")
	science_check(isnull(station_cargo().request("radiators", "Tester")), "a tier 1 crate opens at tier 1")
	science_check(station_cargo().request("thorium_bulk", "Tester") == "Thorium salt, bulk needs research tier 2.", "tier 2 stays locked")

	text2file("PASS: research points raise tiers that open crates", "science_result.txt")
	del(world)

/obj/map_metadata/science_fixture/room_compartments()
	return TRUE

/obj/map_metadata/science_fixture/open_space_eva()
	return TRUE

/mob/living/human/science_tester/New()
	return

/mob/living/human/science_tester/update_icons()
	return

/mob/living/human/science_tester/update_body(update_icons = 1, forced = FALSE)
	return

/mob/living/human/science_tester/update_hair(update_icons = 1)
	return

/mob/living/human/science_tester/regenerate_icons()
	return
