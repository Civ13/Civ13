#define AIRLOCK_PROBE_WAIT 15
// Airlocks and pressure shutters (code/modules/compartments/airlocks.dm) in a
// running world: an airlock that cycles out and back in without ever opening
// both doors, and a fire door that shuts when a breach drops its pressure.
/obj/map_metadata/airlock_fixture/New()
	return

/obj/map_metadata/airlock_fixture/room_compartments()
	return TRUE

/proc/lock_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "airlock_result.txt")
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
	return "Airlock fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "airlock_result.txt")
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
	map = new /obj/map_metadata/airlock_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	// A room from 3,3 to 5,5 split by a wall at x = 4 with a fire door at 4,4;
	// an inner door at 6,4, the chamber at 7,4 and the outer door at 8,4.
	for (var/turf/T in block(locate(2, 2, 1), locate(8, 6, 1)))
		if (T.x == 2 || T.x >= 6 || T.y == 2 || T.y == 6 || (T.x == 4 && T.y != 4))
			T.ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	for (var/x in 6 to 8)
		locate(x, 4, 1).ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/fire_door/F = new(locate(4, 4, 1))
	F.density = FALSE
	F.state = TRUE
	var/obj/structure/simple_door/key_door/anyone/singledoor/inner = new(locate(6, 4, 1))
	inner.airlock_id = "probe"
	inner.airlock_side = "inner"
	var/obj/structure/simple_door/key_door/anyone/singledoor/outer = new(locate(8, 4, 1))
	outer.airlock_id = "probe"
	outer.airlock_side = "outer"
	var/obj/structure/airlock_panel/P = new(locate(7, 4, 1))
	P.airlock_id = "probe"
	// The same airlock's door a storey up belongs to the panel up there, not this one.
	var/obj/structure/simple_door/key_door/anyone/singledoor/upstairs = new(locate(6, 5, 1))
	upstairs.airlock_id = "probe"
	upstairs.airlock_side = "inner"
	upstairs.storey_fitting = 1
	lock_check(P.door("inner") == inner, "a panel works the doors on its own storey")
	qdel(upstairs)
	compartment_flush()

	var/datum/compartment/room = compartment_at(locate(5, 4, 1))
	var/datum/compartment/chamber = P.chamber()
	lock_check(room && room.turfs.len == 7 && chamber && chamber.turfs.len == 1 && chamber.air().breathable(), "the airlock chamber is its own room")

	var/mob/living/tester = new(locate(5, 4, 1))
	lock_check(!outer.canOpen(tester) && P.cycling, "pulling the outer door cycles the airlock instead")
	lock_check(P.cycle_to("inner") == "The airlock is already cycling.", "one cycle at a time")
	sleep(AIRLOCK_PROBE_WAIT)
	P.cycle_pump("outer")
	chamber = P.chamber()
	lock_check(chamber.air().pressure_kpa() < 1 && P.tank_oxygen > 0, "cycling out pumps the chamber into the tank")
	P.cycle_open("outer")
	sleep(AIRLOCK_PROBE_WAIT)
	lock_check(outer.state && !inner.state && !P.cycling, "the outer door opens with the inner door shut")
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	lock_check(room.breaches == 0 && room.air().breathable(), "the station keeps its air while the outer door is open")

	lock_check(P.cycle_to("inner") == null, "cycling back in starts")
	sleep(AIRLOCK_PROBE_WAIT)
	P.cycle_pump("inner")
	P.cycle_open("inner")
	sleep(AIRLOCK_PROBE_WAIT)
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	lock_check(inner.state && !outer.state && room.air().breathable() && room.turfs.len == 9, "cycling in closes space out and opens the inner door")

	inner.Close()
	sleep(AIRLOCK_PROBE_WAIT)
	locate(2, 4, 1).ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	lock_check(room.breaches == 1 && room.turfs.len == 7, "the breach opens the split room")
	var/wake = compartment_shutter_wake(room)
	lock_check(wake > 0 && wake < 300, "the breach sets one wake for when the pressure falls")
	room.settled_at -= 200 // twenty seconds pass
	lock_check(compartment_pressure_check(room) == 1, "the pressure drop shuts the fire door")
	sleep(AIRLOCK_PROBE_WAIT)
	compartment_flush()
	var/datum/compartment/kept = compartment_at(locate(5, 4, 1))
	lock_check(!F.state && kept != compartment_at(locate(3, 4, 1)) && !kept.breaches, "the shut fire door seals off the breach")

	text2file("PASS: airlocks cycle and shutters hold", "airlock_result.txt")
	del(world)
