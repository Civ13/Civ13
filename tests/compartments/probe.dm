// Room compartments (code/modules/compartments/compartments.dm) in a running
// world: two rooms behind a door, mixing and splitting, a hull breach that
// vents one room and a patched room that stays airless; then a deck laid over
// it: rooms per storey, a hole joining a deck room to the room below and an
// open rooftop venting a deck room.
/obj/map_metadata/compartment_fixture/New()
	return

/obj/map_metadata/compartment_fixture/room_compartments()
	return TRUE

/obj/map_metadata/compartment_fixture/open_space_eva()
	return TRUE

/proc/room_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "room_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 8
	maxz = 1
	fps = 20
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Compartment fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "room_result.txt")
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
	map = new /obj/map_metadata/compartment_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	// A hull from 2,2 to 11,7 with a wall down x = 6 and a door at 6,4.
	for (var/turf/T in block(locate(2, 2, 1), locate(11, 7, 1)))
		if (T.x == 2 || T.x == 11 || T.y == 2 || T.y == 7 || T.x == 6)
			T.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/turf/doorway = locate(6, 4, 1)
	doorway.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/singledoor/D = new(doorway)
	compartment_flush()

	var/datum/compartment/A = compartment_at(locate(4, 4, 1))
	var/datum/compartment/B = compartment_at(locate(8, 4, 1))
	room_check(A && A.turfs.len == 12 && !A.breaches && A.air().breathable(), "a sealed room is found with fresh air")
	room_check(B && B != A && B.turfs.len == 16, "a closed door splits the rooms")
	room_check(!compartment_at(locate(1, 1, 1)) && !compartment_at(locate(2, 4, 1)), "vacuum and walls are in no room")
	room_check(locate(4, 4, 1).outside_air_breathable() && locate(4, 4, 1).outside_ambient_c() == 20, "a room tile answers from its air")

	D.density = FALSE
	D.state = TRUE
	power_point_barrier_changed(doorway)
	compartment_flush()
	var/datum/compartment/both = compartment_at(locate(4, 4, 1))
	room_check(A.gone && B.gone && both == compartment_at(locate(8, 4, 1)) && both.turfs.len == 29, "an open door joins the rooms")
	D.density = TRUE
	D.state = FALSE
	power_point_barrier_changed(doorway)
	compartment_flush()
	A = compartment_at(locate(4, 4, 1))
	B = compartment_at(locate(8, 4, 1))
	room_check(A != B && A.turfs.len == 12 && B.turfs.len == 16 && A.air().breathable() && B.air().breathable(), "closing the door splits them with the same air")

	var/oxygen_before = A.air().oxygen
	A.settled_at -= 36000 // an hour passes with nobody reading
	room_check(A.air().oxygen == oxygen_before, "a sealed room keeps its air with no tick")
	room_check(locate(4, 4, 1).compartment_breath() && A.air().oxygen < oxygen_before && A.air().co2 > 0, "a breath uses the room's oxygen")
	var/turf/hull = locate(11, 4, 1)
	hull.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	compartment_flush()
	B = compartment_at(locate(8, 4, 1))
	room_check(B.breaches == 1, "a hole in the hull is a breach")
	B.settled_at -= 1200 // two minutes pass
	room_check(!locate(8, 4, 1).outside_air_breathable() && locate(8, 4, 1).outside_ambient_c() < 0, "a breached room vents and freezes")
	room_check(locate(4, 4, 1).outside_air_breathable(), "the closed door keeps the next room's air")

	hull.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
	compartment_flush()
	B = compartment_at(locate(8, 4, 1))
	room_check(B && !B.breaches && !B.air().breathable(), "a patched room stays airless until refilled")

	var/obj/structure/life_support/electrolyser/probe/E = new(locate(8, 3, 1))
	E.water = E.water_max
	new /obj/structure/life_support/heater/probe(locate(9, 3, 1))
	var/cold = B.air().temperature
	var/oxygen_start = B.air().oxygen
	B.settled_at -= 6000 // ten minutes with nobody reading
	room_check(B.air().oxygen > oxygen_start, "an electrolyser adds oxygen to a room")
	room_check(B.air().temperature > cold, "a heater warms a room")
	room_check(E in B.room_machines(), "a unit built in a room joins it")
	A.air().co2 = 5 * A.volume()
	var/obj/structure/life_support/scrubber/probe/S = new(locate(4, 3, 1))
	A.settled_at -= 6000
	room_check(A.air().co2 < 5 * A.volume() && (S in A.room_machines()), "a scrubber strips a room's carbon dioxide")
	A.air().co2 = 5 * A.volume()
	A.settled_at -= 600 // a minute unread, then the scrubber is taken away
	qdel(S)
	room_check(A.air().co2 < 5 * A.volume(), "a unit taken away still works the time before it left")
	room_check(!(S in A.room_machines()), "a unit taken away leaves its room")

	// A deck over the hull (storey 1, loft_storeys.dm): walls round it and down x = 6, no door up there.
	var/oxygen_a = A.air().oxygen
	for (var/turf/T in block(locate(2, 2, 1), locate(11, 7, 1)))
		if (T.x == 2 || T.x == 11 || T.y == 2 || T.y == 7 || T.x == 6)
			new /obj/structure/loft/wall(T)
		else
			new /obj/structure/loft(T)
	compartment_flush()
	A = compartment_at(locate(4, 4, 1))
	var/datum/compartment/up_west = compartment_at(locate(4, 4, 1), 1)
	var/datum/compartment/up_east = compartment_at(locate(8, 4, 1), 1)
	room_check(A && A.turfs.len == 12 && abs(A.air().oxygen - oxygen_a) < 0.5, "a deck laid overhead leaves the room under it as it was")
	room_check(up_west && up_west != A && up_west.turfs.len == 12 && up_west.air().breathable(), "the deck has its own room over it")
	room_check(up_east && up_east != up_west && up_east.turfs.len == 16 && !up_east.breaches, "a deck wall splits the deck's rooms")
	room_check(!compartment_at(locate(6, 4, 1), 1), "a deck wall over the doorway is in no room")
	room_check(locate(4, 4, 1).compartment_breathable(1) && locate(4, 4, 1).compartment_breath(1) && up_west.air().co2 > 0, "a breath up on the deck uses the deck's air")
	var/obj/structure/loft/board = locate(/obj/structure/loft) in locate(4, 5, 1)
	qdel(board)
	compartment_flush()
	var/datum/compartment/joined = compartment_at(locate(4, 4, 1))
	room_check(joined && joined == compartment_at(locate(3, 3, 1), 1) && joined.turfs.len == 23, "a hole in the deck joins the room above to the room below")
	var/oxygen_joined = joined.air().oxygen
	room_check(!isnull(locate(4, 5, 1).compartment_breathable(1)) && locate(4, 5, 1).compartment_breathable(1) == joined.air().breathable() && locate(4, 5, 1).compartment_breath(1) && joined.air().oxygen < oxygen_joined, "air over a hole is the air it drops into")
	var/obj/structure/loft/wall/side = locate(/obj/structure/loft/wall) in locate(11, 5, 1)
	qdel(side)
	new /obj/structure/loft/built/roof_top(locate(11, 5, 1))
	compartment_flush()
	up_east = compartment_at(locate(8, 4, 1), 1)
	room_check(up_east && up_east.breaches == 1 && compartment_at(locate(8, 4, 1)) != up_east, "an open rooftop beside a deck room vents it, not the room below")

	text2file("PASS: rooms hold, mix, split and vent", "room_result.txt")
	del(world)

/obj/structure/life_support/electrolyser/probe/has_power()
	return TRUE

/obj/structure/life_support/heater/probe/has_power()
	return TRUE

/obj/structure/life_support/scrubber/probe/has_power()
	return TRUE
