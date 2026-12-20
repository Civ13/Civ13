// Radar scope scene (code/modules/1713/radar_scope.dm): stages a small land
// with lakes, a river, roads, two runways, a powered localizer and three
// aircraft that have flown for a minute, then writes the scope page the game
// builds for it to radar_scope_page.html beside result.json. Opened in a
// browser, that file is the scope as a player's window draws it. It then adds
// a second station, a control tower console and a fourth aircraft, and writes
// the tower's page to control_tower_page.html and Kestrel's TRAFFIC page
// reading to traffic_reading.json. See README.md.
/world
	hub = ""
	hub_password = ""
	maxx = 150
	maxy = 150
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/radar_scene/New()
	return
var/radar_scene_failures = 0
var/radar_scene_runtime_error = FALSE
/proc/radar_scene_check(condition, label)
	if (!condition)
		radar_scene_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	radar_scene_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// The fixture has no cable grid, and the reader has no body to belong to a party.
/obj/structure/radar_station/radar_powered()
	return TRUE
/obj/structure/ils/ils_powered()
	return TRUE
/obj/structure/radar_station/radar_party(mob/living/human/H)
	return "scene"
/obj/structure/control_tower/tower_powered()
	return TRUE
/obj/structure/control_tower/tower_party(mob/living/human/H)
	return "scene"

/proc/radar_scene_water(cx, cy, rx, ry)
	for (var/x = cx - rx to cx + rx)
		for (var/y = cy - ry to cy + ry)
			var/dx = (x - cx) / rx
			var/dy = (y - cy) / ry
			if (dx * dx + dy * dy <= 1)
				new /turf/floor/beach/water(locate(x, y, 1))

/proc/radar_scene_road(x1, y1, x2, y2)
	var/steps = max(abs(x2 - x1), abs(y2 - y1), 1)
	for (var/i in 0 to steps)
		var/turf/T = locate(round(x1 + (x2 - x1) * i / steps), round(y1 + (y2 - y1) * i / steps), 1)
		if (T && !istype(T, /turf/floor/beach/water))
			new /turf/floor/plating/road(T)

/proc/radar_scene_aircraft(name, party, x, y, heading, state, path = /obj/structure/vehicleparts/axis/aircraft/light_plane)
	var/obj/structure/vehicleparts/axis/aircraft/A = new path(locate(x, y, 1))
	A.name = name
	A.dir = heading
	A.flight_state = state
	if (party)
		var/datum/craft/vehicle/C = new
		C.name = name
		C.register = new /datum/craft_register
		C.register.party = party
		A.craft = C
	airborne_aircraft |= A
	return A

// Fits a transponder in a one-frame airframe on A's tile, flying at height.
// radar_scene_move() keeps the frame under A: the scope places a contact by its frames.
/proc/radar_scene_transponder(obj/structure/vehicleparts/axis/aircraft/A, height)
	var/obj/structure/vehicleparts/frame/car/aircraft/F = new(get_turf(A))
	F.axis = A
	A.components += F
	new /obj/item/aircraft_transponder(F)
	A.altitude = height
	// Flying at full throttle: the ground speed the tag reads.
	A.moving = TRUE
	A.currentspeed = 5
	A.vehicle_m_delay = 2.5

/proc/radar_scene_move(obj/structure/vehicleparts/axis/aircraft/A, x, y)
	A.forceMove(locate(x, y, 1))
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		F.forceMove(locate(x, y, 1))

/proc/radar_scene_run()
	try
		// Water: a reservoir in the south-west, a lake by the airfield, a pond and a river.
		radar_scene_water(38, 44, 9, 15)
		radar_scene_water(44, 58, 6, 9)
		radar_scene_water(31, 33, 5, 7)
		radar_scene_water(112, 58, 8, 13)
		radar_scene_water(118, 70, 6, 6)
		radar_scene_water(108, 76, 5, 3)
		radar_scene_water(72, 108, 6, 3)
		for (var/y = 60 to 150)
			var/x = round(52 + 7 * sin(y * 9) + (y - 60) / 9)
			new /turf/floor/beach/water(locate(x, y, 1))
			new /turf/floor/beach/water(locate(x + 1, y, 1))
		// Roads.
		radar_scene_road(1, 92, 150, 92)
		radar_scene_road(1, 30, 150, 34)
		radar_scene_road(84, 1, 84, 150)
		radar_scene_road(22, 1, 30, 150)
		radar_scene_road(126, 1, 132, 150)
		radar_scene_road(1, 124, 150, 118)
		radar_scene_road(84, 92, 132, 132)
		radar_scene_road(1, 66, 84, 60)
		radar_scene_road(60, 1, 66, 60)
		radar_scene_road(84, 46, 150, 20)
		// The airfield: a main runway with a localizer for landings heading north, and a strip in the north-west.
		for (var/x = 100 to 102)
			for (var/y = 52 to 78)
				new /turf(locate(x, y, 1))
				new /obj/covers/roads/modern/runway(locate(x, y, 1))
		for (var/x = 30 to 48)
			for (var/y = 108 to 109)
				new /obj/covers/roads/modern/runway(locate(x, y, 1))
		var/obj/structure/ils/localizer/L = new(locate(101, 80, 1))
		L.dir = SOUTH

		var/obj/structure/radar_station/R = new(locate(75, 75, 1))
		radar_scene_check(R.switch_on(null), "the station switches on")
		var/obj/structure/vehicleparts/axis/aircraft/ours = radar_scene_aircraft("Kestrel", "scene", 96, 134, SOUTH, AIRCRAFT_LOW)
		var/obj/structure/vehicleparts/axis/aircraft/other = radar_scene_aircraft("Grey Heron", "elsewhere", 18, 70, EAST, AIRCRAFT_CRUISE, /obj/structure/vehicleparts/axis/aircraft/jet_fighter)
		var/obj/structure/vehicleparts/axis/aircraft/stray = radar_scene_aircraft("light plane", null, 104, 17, NORTH, AIRCRAFT_LOW)
		// The stray has no transponder: a bare blip.
		radar_scene_transponder(ours, 7)
		radar_scene_transponder(other, 22)
		for (var/i in 1 to 12)
			radar_scene_move(ours, 96 - round(i * 0.9), 134 - i * 2)
			radar_scene_move(other, 18 + i * 3, 70 + round(i / 4))
			stray.forceMove(locate(i < 4 ? 104 - i : 101, 17 + i * 2, 1))
			R.scope_record(R.radar_contacts())
		var/list/picture = R.scope_data(null)
		radar_scene_check(length(picture["c"]) == 3, "three aircraft are on the scope")
		var/tags = 0
		for (var/list/blip in picture["c"])
			if (blip[9])
				tags++
		radar_scene_check(tags == 2, "the two with transponders carry data tags and the stray is a bare blip")
		radar_scene_check(length(picture["r"]) == 4, "both runways show for each landing heading")
		radar_scene_check(length(picture["i"]) == 1, "the localizer's beam shows")
		var/page = R.scope_page(null, R.scope_terrain_text())
		radar_scene_check(findtext(page, "Kestrel") && findtext(page, "ILS 36"), "the page carries the contacts and the beam")
		text2file(page, "radar_scope_page.html")

		// The tower: a second station to the north-east, the console by the airfield and a
		// fourth aircraft closing on Kestrel, all flown on for eight more sweeps.
		var/obj/structure/radar_station/R2 = new(locate(128, 126, 1))
		radar_scene_check(R2.switch_on(null), "the second station switches on")
		var/obj/structure/control_tower/T = new(locate(97, 66, 1))
		radar_scene_check(T.switch_on(null), "the tower console switches on")
		var/obj/structure/vehicleparts/axis/aircraft/third = radar_scene_aircraft("Osprey", "elsewhere", 110, 103, WEST, AIRCRAFT_LOW)
		radar_scene_transponder(third, 9)
		for (var/i in 13 to 20)
			radar_scene_move(ours, 96 - round(i * 0.9), 134 - i * 2)
			radar_scene_move(other, 18 + i * 3, 70 + round(i / 4))
			radar_scene_move(third, 110 - (i - 12) * 3, 103 - round((i - 12) / 2))
			stray.forceMove(locate(101, 17 + i * 2, 1))
			R.scope_record(R.radar_contacts())
			R2.scope_record(R2.radar_contacts())
		ours.flight_plan = list("to" = flight_plan_here(), "place" = "this land", "runway" = "ILS 36", "land" = NORTH, "tx" = 101, "ty" = 54, "legs" = list())
		radar_scene_check(isnull(T.tower_send("land", "\ref[ours]", "ILS 36", "The controller")), "the tower clears Kestrel to land")
		radar_scene_check(isnull(ours.traffic_answer("wilco", null)), "Kestrel answers")
		var/list/wide = T.tower_data(null)
		radar_scene_check(length(wide["c"]) == 4 && length(wide["m"]) == 2, "the tower's picture has all four aircraft and both masts")
		var/tower_page = T.tower_page(null, T.tower_terrain_text())
		radar_scene_check(findtext(tower_page, "Osprey") && findtext(tower_page, "Bound for ILS 36") && findtext(tower_page, "wilco"), "the tower page carries the contacts, the plan and the answer")
		text2file(tower_page, "control_tower_page.html")
		var/list/reading = ours.mfd_traffic()
		radar_scene_check(length(reading["contacts"]) == 3 && reading["alert"] == 1 && reading["radar"] && reading["call"] == "Kestrel, cleared to land, ILS 36.", "Kestrel's TRAFFIC page has the three others, the warning and the call")
		reading["pilot"] = 1
		text2file(json_encode(reading), "traffic_reading.json")
	catch(var/exception/e)
		radar_scene_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = radar_scene_failures, "runtime_error" = radar_scene_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/radar_scene
	catch(var/exception/e)
		radar_scene_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		radar_scene_run()
