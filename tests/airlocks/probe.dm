#define AIRLOCK_PROBE_WAIT 15
// Airlocks, pressure shutters and air alarms (code/modules/compartments/
// airlocks.dm and air_alarms.dm) in a running world: an airlock that cycles out
// and back in without ever opening both doors, a fire door that shuts when a
// breach drops its pressure, and the alarms on the walls around them.
/obj/map_metadata/airlock_fixture/New()
	return

/obj/map_metadata/airlock_fixture/room_compartments()
	return TRUE

// Stands in for an engineer's ears: the air alarm notices their headset gives them.
/datum/agent_character/alarm_ear
	var/list/heard = list()

/datum/agent_character/alarm_ear/capture(message)
	if (findtext(message, "Air alarm in"))
		heard += message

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

	// An alarm on the wall of each half of the room, one in the chamber, one a
	// storey up and one over a gap in the hull that never held air.
	var/obj/structure/air_alarm/west_alarm = new(locate(3, 6, 1))
	var/obj/structure/air_alarm/east_alarm = new(locate(5, 6, 1))
	var/obj/structure/air_alarm/chamber_alarm = new(locate(7, 5, 1))
	var/obj/structure/air_alarm/upstairs_alarm = new(locate(5, 6, 1))
	upstairs_alarm.storey_fitting = 1
	locate(11, 4, 1).ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/air_alarm/gap_alarm = new(locate(11, 4, 1))
	var/mob/living/engineer = new(locate(5, 3, 1))
	var/obj/item/weapon/radio/walkietalkie/headset/crew/headset = new(engineer)
	headset.channels = list("Engineering")
	var/datum/agent_character/alarm_ear/ear = new
	agent_characters[engineer] = ear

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
	var/turf/lock_floor = locate(7, 4, 1)
	lock_floor.compartment_breath()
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

	var/datum/compartment/gap = compartment_at(locate(11, 4, 1))
	compartment_pressure_check(gap)
	lock_check(gap.breaches && !gap_alarm.alert, "a gap that never held air sets off no alarm")
	lock_check(!chamber_alarm.alert && !east_alarm.alert && !ear.heard.len, "cycling the airlock sets off no alarm")
	var/list/shown = east_alarm.reading()
	lock_check(shown.len == 1 && findtext(shown[1], "Pressure: [round(room.air().pressure_kpa())] kPa. Temperature: 20 C."), "an alarm shows the air of the room it faces ([jointext(shown, " ")])")

	inner.Close()
	sleep(AIRLOCK_PROBE_WAIT)
	locate(2, 4, 1).ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	lock_check(room.breaches == 1 && room.turfs.len == 7, "the breach opens the split room")
	var/wake = compartment_shutter_wake(room)
	lock_check(wake > 0 && wake < 300, "the breach sets one wake for when the pressure falls")
	lock_check(!west_alarm.alert && !ear.heard.len, "a room that still holds its air sets off no alarm")
	lock_check(findtext(jointext(west_alarm.reading(), " "), "losing air"), "an alarm shows that its room is leaking")
	room.settled_at -= 120 // twelve seconds pass
	lock_check(compartment_pressure_check(room) == 1, "the pressure drop shuts the fire door")
	lock_check(west_alarm.alert && east_alarm.alert && west_alarm.light_range, "the pressure drop sets off the alarms in the room")
	lock_check(!upstairs_alarm.alert && !chamber_alarm.alert, "alarms in other rooms and on other storeys stay quiet")
	lock_check(ear.heard.len == 1 && findtext(ear.heard[1], "losing air"), "Engineering is told of the leak")
	sleep(AIRLOCK_PROBE_WAIT)
	compartment_flush()
	var/datum/compartment/kept = compartment_at(locate(5, 4, 1))
	lock_check(!F.state && kept != compartment_at(locate(3, 4, 1)) && !kept.breaches, "the shut fire door seals off the breach")
	kept.air()
	lock_check(!east_alarm.alert && west_alarm.alert && !east_alarm.light_range, "the sealed side goes quiet and the leaking side keeps flashing")

	// The fire door is pulled open again: the leak reaches the far side a second time.
	F.Open()
	sleep(AIRLOCK_PROBE_WAIT)
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	room.settled_at -= 60
	compartment_pressure_check(room)
	lock_check(east_alarm.alert && west_alarm.alert && ear.heard.len == 1, "Engineering is told once")

	// The hull is patched and the air made up.
	locate(2, 4, 1).ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	compartment_flush()
	room = compartment_at(locate(5, 4, 1))
	lock_check(!room.breaches && east_alarm.alert, "thin air in a patched room keeps the alarm on")
	room.air.oxygen = 21 * room.air.volume
	room.air.inert = 80 * room.air.volume
	room.air()
	lock_check(!east_alarm.alert && !west_alarm.alert, "a patched room with good air goes quiet")

	// Sealed, and breathed until nobody can breathe it.
	east_alarm.quiet_until = 0
	room.air.oxygen = 16 * room.air.volume + 0.005
	var/turf/standing = locate(5, 4, 1)
	standing.compartment_breath()
	lock_check(east_alarm.alert && ear.heard.len == 2 && findtext(ear.heard[2], "not safe to breathe"), "air breathed too thin sets off the alarm")

	text2file("PASS: airlocks cycle, shutters hold and air alarms sound", "airlock_result.txt")
	del(world)
