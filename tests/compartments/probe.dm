// Room compartments (code/modules/compartments/compartments.dm) in a running
// world: two rooms behind a door, mixing and splitting, a hull breach that
// vents one room and a patched room that stays airless; then a deck laid over
// it: rooms per storey, a hole joining a deck room to the room below and an
// open rooftop venting a deck room.
/obj/map_metadata/compartment_fixture
	var/passive_cool = FALSE

/obj/map_metadata/compartment_fixture/New()
	return

/obj/map_metadata/compartment_fixture/room_compartments()
	return TRUE

/obj/map_metadata/compartment_fixture/rooms_passive_cooling()
	return passive_cool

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
	var/oxygen_both = A.air().oxygen + B.air().oxygen
	for (var/i in 1 to 100)
		D.density = !D.density
		power_point_barrier_changed(doorway, D.storey_fitting)
		compartment_flush()
	A = compartment_at(locate(4, 4, 1))
	B = compartment_at(locate(8, 4, 1))
	room_check(abs(A.air().oxygen + B.air().oxygen - oxygen_both) < 0.5, "a door opened and shut 50 times loses no air")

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
	room_check(A.held_air && B.held_air, "a room that lost its air is still known as one that held some")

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

	// Clear the east room's probe machines so passive cooling and plant CO2 conversion run in isolation.
	qdel(E)
	var/obj/structure/life_support/heater/probe/H = locate() in locate(9, 3, 1)
	if (H)
		qdel(H)

	// Sealed-room passive thermal loss (barren / unheated worlds, faster during cold snaps).
	var/obj/map_metadata/compartment_fixture/F = map
	var/datum/compartment/cool_room = compartment_at(locate(8, 4, 1))
	room_check(!cool_room.room_machines().len, "the east room has no active machines before passive cooling")
	cool_room.air().temperature = 20
	F.passive_cool = TRUE
	barren_cold_seconds = 0
	cool_room.settled_at -= 6000 // ten minutes unheated
	var/temp_normal = cool_room.air().temperature
	room_check(temp_normal < 19, "a sealed room passively cools on unheated worlds ([temp_normal])")
	cool_room.air().temperature = 20
	barren_cold_seconds = 600
	cool_room.settled_at -= 6000
	var/temp_cold_snap = cool_room.air().temperature
	room_check(temp_cold_snap < temp_normal, "a cold snap cools a sealed room faster ([temp_cold_snap] < [temp_normal])")
	barren_cold_seconds = 0
	F.passive_cool = FALSE

	// Living hydroponics trays convert room CO2 back into oxygen; dead trays do not.
	var/datum/compartment/green = compartment_at(locate(8, 4, 1))
	green.air().oxygen = 18 * green.volume()
	green.air().co2 = 2 * green.volume()
	var/obj/structure/hydroponics_tray/tray = new(locate(8, 5, 1))
	tray.crop = "potato"
	tray.stage = 2
	var/o2_before_plant = green.air().oxygen
	var/co2_before_plant = green.air().co2
	green.settled_at -= 6000
	room_check(green.air().co2 < co2_before_plant && green.air().oxygen > o2_before_plant, "a living hydroponics tray converts room CO2 into oxygen")
	tray.stage = 8 // dead crop
	var/co2_dead_start = green.air().co2
	green.settled_at -= 6000
	room_check(green.air().co2 == co2_dead_start, "a dead hydroponics tray does not convert CO2")
	qdel(tray)

	// Overflow negative-cache short-circuits repeated compartment_at() calls until a barrier changes.
	var/turf/ov_t = locate(8, 4, 1)
	var/datum/compartment/ov_old = compartment_get(ov_t, 0)
	if (ov_old)
		ov_old.dissolve()
	var/gen_before = compartment_topology_gen()
	ov_t.compartment_overflow_gen = gen_before
	room_check(!compartment_at(ov_t, 0), "an overflow-cached turf returns null without re-flooding")
	compartment_barrier_changed(ov_t, 0)
	room_check(compartment_topology_gen() > gen_before && compartment_at(ov_t, 0), "a barrier change invalidates the overflow cache")

	// Dissolve cancels pending shutter timers and releases air/machine refs cleanly.
	var/datum/compartment/d_room = compartment_at(locate(8, 4, 1))
	d_room.breaches = 1
	d_room.air().oxygen = 21 * d_room.volume()
	d_room.air().inert = 80 * d_room.volume()
	compartment_shutter_wake(d_room)
	room_check(!!d_room.shutter_timer, "a breached room records its pending shutter timer")
	d_room.dissolve()
	room_check(!d_room.shutter_timer && !d_room.air && !d_room.machines && !d_room.vents.len, "dissolve cancels the shutter timer and releases air, vents and machines")

	// 1-tile squeeze guard: closing a 1-tile room does not throw or corrupt air.
	var/turf/tiny_t = locate(1, 7, 1)
	tiny_t.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	for (var/d in cardinal)
		var/turf/tn = get_step(tiny_t, d)
		if (tn)
			tn.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
	compartment_flush()
	var/datum/compartment/tiny_r = compartment_at(tiny_t, 0)
	room_check(tiny_r && tiny_r.turfs.len == 1, "a 1-tile room is found cleanly")
	tiny_t.ChangeTurf(/turf/wall/sub_bulkhead, FALSE, FALSE)
	compartment_flush()
	room_check(!compartment_at(tiny_t, 0) && tiny_r.gone, "closing a 1-tile room dissolves it cleanly without runtime errors")
	tiny_t.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	for (var/d in cardinal)
		var/turf/tn = get_step(tiny_t, d)
		if (tn && (tn.x < 2 || tn.y > 7))
			tn.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
	compartment_flush()

	random_changes()

	text2file("PASS: rooms hold, mix, split and vent", "room_result.txt")
	del(world)

/obj/structure/life_support/electrolyser/probe/has_power()
	return TRUE

/obj/structure/life_support/heater/probe/has_power()
	return TRUE

/obj/structure/life_support/scrubber/probe/has_power()
	return TRUE

// ---------------------------------------------------------------- rooms found again against a plain search

/// The slow, plain rule for one cell: returns 0 closed, 1 open, 2 vacuum.
/proc/plain_cell(turf/T, storey)
	var/obj/structure/loft/piece = null
	if (storey)
		for (var/obj/structure/loft/L in T)
			if (!QDELETED(L) && L.storey == storey)
				piece = L
				if (L.blocks)
					return 0
		if (!piece)
			return 0
		if (piece.compartment_vacuum())
			return 2
	else if (T.compartment_vacuum())
		return 2
	else if (T.density)
		return 0
	for (var/obj/O in T)
		if (O.storey_fitting == storey && compartment_seals(O))
			return 0
	return 1

/proc/plain_floor(turf/T, storey)
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == storey)
			return TRUE
	return FALSE

/proc/plain_window(turf/A, turf/B, storey)
	for (var/obj/structure/window/W in A)
		if (W.density && !W.is_fulltile() && W.storey_fitting == storey && W.dir == get_dir(A, B))
			return TRUE
	return FALSE

/// Every cell of the room at T, storey, by the plain rule: "x,y,storey" = TRUE, with "breaches".
/proc/plain_room(turf/T, storey)
	var/list/cells = list("[T.x],[T.y],[storey]" = TRUE)
	var/list/queue = list(list(T, storey))
	var/list/edges = list()
	for (var/i = 1, i <= queue.len, i++)
		var/list/cell = queue[i]
		var/turf/at = cell[1]
		var/level = cell[2]
		while (TRUE)
			for (var/d in cardinal)
				var/turf/N = get_step(at, d)
				if (!N || plain_window(at, N, level) || plain_window(N, at, level))
					continue
				var/landing = level
				while (landing > 0 && !plain_floor(N, landing))
					landing--
				var/key = "[N.x],[N.y],[landing]"
				switch (plain_cell(N, landing))
					if (1)
						if (!cells[key])
							cells[key] = TRUE
							queue[++queue.len] = list(N, landing)
					if (2)
						edges["[at.x],[at.y],[cell[2]]>[key]"] = TRUE
			if (level >= 4 || plain_floor(at, level + 1))
				break
			level++
	return list(cells, edges.len)

/// 400 random changes (walls, holes to space, doors, thin windows, decks and rooftops), each compared cell by cell with the plain search.
/proc/random_changes()
	rand_seed(1984)
	var/list/tiles = block(locate(2, 2, 1), locate(11, 7, 1))
	var/obj/structure/simple_door/D = locate() in locate(6, 4, 1)
	var/list/windows = list()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		compartment_at(T)
		compartment_at(T, 1)
	for (var/n in 1 to 400)
		for (var/again in 1 to pick(1, 1, 1, 3))
			var/turf/T = pick(tiles)
			switch (rand(1, 8))
				if (1 to 2)
					if (D)
						D.density = !D.density
						power_point_barrier_changed(get_turf(D), D.storey_fitting)
				if (3)
					if (T != get_turf(D))
						T.ChangeTurf(T.density ? /turf/floor/plating : /turf/wall/sub_bulkhead, FALSE, FALSE)
				if (4)
					if (T != get_turf(D))
						T.ChangeTurf(T.compartment_vacuum() ? /turf/floor/plating : /turf/floor/space/orbit, FALSE, FALSE)
				if (5 to 6)
					var/storey = rand(1, 2)
					var/found = FALSE
					for (var/obj/structure/loft/L in T)
						if (L.storey == storey)
							found = TRUE
							qdel(L)
					if (!found)
						var/kind = pick(/obj/structure/loft, /obj/structure/loft/wall, /obj/structure/loft/built/roof_top)
						var/obj/structure/loft/made = new kind(T)
						made.storey = storey
						compartment_barrier_changed(T)
				if (7 to 8)
					if (windows.len > 6)
						var/obj/structure/window/old = pick(windows)
						windows -= old
						var/turf/was = get_turf(old)
						qdel(old)
						power_point_barrier_changed(was)
					else
						var/obj/structure/window/W = new(T)
						W.density = TRUE
						W.set_dir(pick(cardinal))
						W.storey_fitting = rand(0, 1)
						windows += W
						power_point_barrier_changed(T)
		compartment_flush()
		var/list/checked = list()
		for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
			for (var/storey in 0 to 2)
				var/datum/compartment/R = compartment_get(T, storey)
				if (plain_cell(T, storey) != 1)
					room_check(!R, "change [n]: the closed cell [T.x],[T.y] on storey [storey] is in no room")
					continue
				if (!R)
					// Only a cell no room was ever found for, or one far from any room, waits to be asked.
					R = compartment_at(T, storey)
				room_check(R && !R.gone, "change [n]: the open cell [T.x],[T.y] on storey [storey] is in a room")
				if (checked[R])
					continue
				checked[R] = TRUE
				var/list/plain = plain_room(T, storey)
				var/list/cells = plain[1]
				room_check(cells.len == R.turfs.len && R.air.volume == R.turfs.len, "change [n]: the room at [T.x],[T.y] on storey [storey] has [R.turfs.len] cells, a plain search finds [cells.len]")
				for (var/i in 1 to R.turfs.len)
					var/turf/C = R.turfs[i]
					room_check(cells["[C.x],[C.y],[R.storeys[i]]"] && compartment_get(C, R.storeys[i]) == R, "change [n]: the cell [C.x],[C.y] on storey [R.storeys[i]] is in the wrong room")
				room_check(R.breaches == plain[2], "change [n]: the room at [T.x],[T.y] on storey [storey] has [R.breaches] breaches, a plain search finds [plain[2]]")
