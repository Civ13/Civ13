// Heavy vehicles at a region edge (ground_crossing.dm): a tank or armoured
// car packs with its turret, guns, seats and racks, a traction engine packs
// with its steam engine and lit furnace, loose deck items ride as cargo and
// crates are refused, kept.
/world
	hub = ""
	hub_password = ""
	maxx = 50
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ground_crossing_probe
	edge_crossings = list("west" = "beyond", "east" = "beyond")
/obj/map_metadata/ground_crossing_probe/New()
	return
/mob/living/human/ground_crossing_probe/New()
	return
/mob/living/human/ground_crossing_probe/travel_held()
	return TRUE
var/ground_failures = 0
var/ground_runtime_error = FALSE
/proc/ground_check(condition, label)
	if (!condition)
		ground_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition
/world/Error(exception/e)
	ground_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/heavy_spawn(ptype, x)
	var/obj/effects/premadevehicles/P = new ptype(locate(x, 10, 1))
	sleep(40)
	var/obj/structure/vehicleparts/axis/found
	for (var/obj/structure/vehicleparts/axis/A in world)
		if (!A.heavy_seen)
			found = A
	if (found)
		found.heavy_seen = TRUE
	if (P && !QDELETED(P))
		qdel(P)
	return found
/obj/structure/vehicleparts/axis/var/heavy_seen = FALSE

/proc/heavy_remove(obj/structure/vehicleparts/axis/A, datum/extraction_vehicle_transfer/t)
	for (var/obj/item/I in t.cargo)
		qdel(I)
	for (var/obj/O in t.parts - t.cargo)
		for (var/obj/child in O.contents.Copy())
			if (!istype(child, /atom/movable/lighting_overlay))
				qdel(child)
		if (O != A)
			qdel(O)
	qdel(A)

// Packs A for a border crossing with driver D at the wheel.
/proc/heavy_cross_capture(obj/structure/vehicleparts/axis/A, mob/living/human/D)
	A.driver = D
	A.ground_edge_asking = TRUE
	var/datum/extraction_vehicle_transfer/t = new
	t.ignore_ground = TRUE
	t.ground_crew = list(D)
	t.capture(A, TRUE, TRUE)
	return t

/proc/heavy_shells(obj/structure/vehicleparts/axis/A)
	. = 0
	for (var/obj/structure/shellrack/R in range(3, get_turf(A)))
		for (var/obj/item/cannon_ball/C in R.storage)
			.++

/proc/heavy_tank_checks()
	var/obj/structure/vehicleparts/axis/tank = heavy_spawn(/obj/effects/premadevehicles/tank/panzeriv, 5)
	if (!ground_check(istype(tank), "a Panzer IV is built"))
		return
	var/obj/structure/turret/U = locate() in range(3, get_turf(tank))
	if (!ground_check(istype(U) && U.weapons.len == 2 && U.gunner_seat && U.loader_seat && U.commander_seat, "the Panzer IV has its turret, two guns and three seats"))
		return
	var/obj/structure/cannon/gun = locate() in U.weapons
	var/obj/structure/shellrack/rack = locate() in range(3, get_turf(tank))
	var/obj/item/cannon_ball/shell = locate() in rack.storage
	var/shells_before = heavy_shells(tank)
	rack.storage.remove_from_storage(shell, gun)
	gun.loaded += shell
	U.azimuth = 135
	var/turf/pivot = get_turf(tank)
	var/turret_dx = U.x - pivot.x
	var/turret_dy = U.y - pivot.y
	var/obj/structure/vehicleparts/movement/track = tank.wheels[1]
	track.condition = 40
	track.upgrade = "grousers"
	tank.battery_charge = 55
	var/obj/structure/vehicleparts/frame/F = tank.components[1]
	F.breached_walls = list("front" = list("c_wall", TRUE, TRUE, 60, 0, FALSE, FALSE))
	// Storage never takes a tank.
	var/datum/extraction_vehicle_transfer/stored = new
	stored.ignore_ground = TRUE
	ground_check(!stored.capture(tank, TRUE) && findtext(stored.last_error, "stored"), "a tank cannot be put in storage ([stored.last_error])")
	var/mob/living/human/ground_crossing_probe/D = new(get_turf(tank))
	var/mob/living/human/ground_crossing_probe/stranger = new(get_turf(U))
	tank.driver = D
	var/reason = tank.ground_crossing_refusal(D)
	ground_check(!findtext(reason, "cannot cross"), "the tank driver is no longer told tanks cannot cross ([reason])")
	// Somebody sitting in a turret seat who is not going is a reason to stay.
	U.loader_seat.buckled_mob = stranger
	var/datum/extraction_vehicle_transfer/refused = heavy_cross_capture(tank, D)
	ground_check(refused.last_error && findtext(refused.last_error, "sitting"), "a stranger in the loader's seat keeps the tank here ([refused.last_error])")
	U.loader_seat.buckled_mob = null
	qdel(stranger)
	var/datum/extraction_vehicle_transfer/t = heavy_cross_capture(tank, D)
	var/racks = 0
	var/belts = 0
	for (var/atom/movable/M in t.structures)
		if (istype(M, /obj/structure/shellrack))
			racks++
		else if (istype(M, /obj/item))
			belts++
	if (!ground_check(!t.last_error && (U in t.turrets) && t.turret_seats.len == 3 && racks == 2 && belts > 0, "the Panzer IV packs for the crossing with its turret, seats, racks and the belts the boot cannot hold ([racks] racks, [belts] whole; [t.last_error || "ok"])"))
		return
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(tank, t)
	if (!ground_check(islist(record) && length(record["turrets"]) == 1 && length(record["turrets"][1]["weapons"]) == 2, "the Panzer IV record carries its turret and both guns ([codec.last_error || "ok"])"))
		return
	var/list/wire = json_decode(json_encode(record))
	ground_check(codec.validate(wire), "the tank record survives the wire")
	var/list/bad = json_decode(json_encode(record))
	bad["turrets"][1]["seats"] += list(list("/obj/structure/bed/chair/gunner", 0))
	ground_check(!codec.validate(bad), "a turret record with two gunner's seats is refused")
	var/list/off = json_decode(json_encode(record))
	off["turrets"][1]["dx"] = 3
	off["turrets"][1]["dy"] = 3
	ground_check(!codec.validate(off), "a turret off the vehicle is refused")
	var/list/legacy = json_decode(json_encode(record))
	for (var/list/N in legacy["nodes"])
		N["scalars"] -= list("battery_charge", "headlight", "condition", "upgrade")
	ground_check(codec.validate(legacy), "a record from before the wear fields still loads")
	heavy_remove(tank, t)
	qdel(D)
	sleep(2)
	var/obj/structure/vehicleparts/axis/back = codec.decode(wire, locate(5, 22, 1))
	if (!ground_check(istype(back, /obj/structure/vehicleparts/axis/heavy), "the Panzer IV is rebuilt"))
		return
	var/obj/structure/turret/U2 = locate() in range(3, get_turf(back))
	var/turf/arrived = get_turf(back)
	ground_check(istype(U2, /obj/structure/turret/pziv) && U2.x - arrived.x == turret_dx && U2.y - arrived.y == turret_dy && U2.azimuth == 135 && U2.dir == SOUTH, "the turret comes back in place, aimed where it was")
	if (U2)
		var/obj/structure/cannon/gun2 = locate() in U2.weapons
		ground_check(U2.weapons.len == 2 && gun2 && gun2.loc == U2 && length(gun2.loaded) == 1, "the turret's guns are mounted again with the shell still loaded")
		ground_check(U2.gunner_seat?.turret == U2 && U2.loader_seat?.turret == U2 && U2.commander_seat?.turret == U2 && U2.gunner_seat.controls, "the gunner's, loader's and commander's seats are fitted to it again")
		var/seats = 0
		for (var/obj/structure/bed/chair/S in get_turf(U2))
			if (extraction_turret_of_seat(S))
				seats++
		ground_check(seats == 3, "no extra seats were left by the new turret ([seats])")
		ground_check((U2 in codec.built) && (U2.gunner_seat in codec.built), "the turret and its seats are among the parts built")
	ground_check(heavy_shells(back) == shells_before - 1, "the shell racks arrive with their shells ([heavy_shells(back)] of [shells_before - 1])")
	var/obj/structure/vehicleparts/movement/track2 = back.wheels[1]
	ground_check(track2.condition == 40 && track2.upgrade == "grousers" && back.battery_charge == 55, "track wear, track upgrade and battery charge are carried")
	var/obj/structure/vehicleparts/frame/F2 = back.components[1]
	ground_check(length(F2.breached_walls) == 1 && F2.breached_walls["front"][1] == "c_wall", "a breached wall remembers what it was")

/proc/heavy_apc_checks()
	var/obj/structure/vehicleparts/axis/apc = heavy_spawn(/obj/effects/premadevehicles/apc/btr80, 40)
	if (!ground_check(istype(apc), "a BTR-80 is built"))
		return
	var/mob/living/human/ground_crossing_probe/D = new(get_turf(apc))
	var/datum/extraction_vehicle_transfer/t = heavy_cross_capture(apc, D)
	if (!ground_check(!t.last_error && t.turrets.len == 1, "the BTR-80 packs for the crossing with its turret ([t.last_error || "ok"])"))
		return
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/record = codec.encode(apc, t)
	if (!ground_check(islist(record), "the BTR-80 record is made ([codec.last_error || "ok"])"))
		return
	var/list/wire = json_decode(json_encode(record))
	heavy_remove(apc, t)
	qdel(D)
	sleep(2)
	var/obj/structure/vehicleparts/axis/back = codec.decode(wire, locate(40, 22, 1))
	if (!ground_check(istype(back), "the BTR-80 is rebuilt"))
		return
	var/obj/structure/turret/U = locate() in range(3, get_turf(back))
	ground_check(U && U.weapons.len == 2 && U.gunner_seat, "its turret comes back with both guns and the gunner's seat")
	ground_check(locate(/obj/structure/radio) in range(3, get_turf(back)), "its radio comes along")
	ground_check(locate(/obj/structure/lamp) in range(3, get_turf(back)), "its lamp comes along")

/proc/ground_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/dirt)
	// H6: a tank crosses whole: its turret with the loaded gun and seats,
	// shell racks and wear (heavy_tank_checks below).
	heavy_tank_checks()
	heavy_apc_checks()
	// H4: a traction engine with its lit furnace packs and comes back lit.
	var/obj/structure/vehicleparts/axis/traction = heavy_spawn(/obj/effects/premadevehicles/traction_engine, 15)
	if (ground_check(istype(traction), "a traction engine is built"))
		var/obj/structure/heatsource/furnace = locate() in range(3, get_turf(traction))
		furnace.fuel = 500
		furnace.on = TRUE
		var/old_engine_type = traction.engine.type
		var/datum/extraction_vehicle_codec/codec = new
		codec.ignore_ground = TRUE
		var/list/record = codec.encode(traction)
		if (ground_check(islist(record), "the traction engine packs ([codec.last_error || "ok"])"))
			var/list/wire = json_decode(json_encode(record))
			ground_check(codec.validate(wire), "the traction record survives the wire")
			var/datum/extraction_vehicle_transfer/t = new
			t.ignore_ground = TRUE
			furnace.on = FALSE
			ground_check(t.capture(traction, TRUE), "the traction engine captures")
			heavy_remove(traction, t)
			var/obj/structure/vehicleparts/axis/back = codec.decode(wire, locate(15, 22, 1))
			var/obj/structure/heatsource/lit = back ? locate() in range(3, get_turf(back)) : null
			ground_check(istype(back) && back.engine && back.engine.type == old_engine_type && back.engine.icon == initial(back.engine.icon), "the traction engine is rebuilt with its steam engine")
			ground_check(lit && lit.on && lit.fuel > 400, "the furnace comes back lit with its fuel")
			if (back && lit)
				back.engine.turn_on(null)
				ground_check(back.engine.on, "the steam engine starts again from the lit furnace")
	// H3: loose items on a halftrack deck ride along with their contents.
	var/obj/structure/vehicleparts/axis/ht = heavy_spawn(/obj/effects/premadevehicles/apc/halftrack, 28)
	if (ground_check(istype(ht), "a halftrack is built"))
		var/obj/structure/vehicleparts/frame/deck
		for (var/obj/structure/vehicleparts/frame/F in ht.components)
			if (get_turf(F) != get_turf(ht))
				deck = F
		var/obj/item/weapon/storage/toolbox/emergency/box = new(get_turf(deck))
		// Items the equipment codec cannot carry refuse the crossing, kept.
		var/datum/extraction_vehicle_transfer/tr = new
		tr.ignore_ground = TRUE
		ground_check(!tr.capture(ht, TRUE) && tr.last_error && box.contents.len == 6, "a toolbox holding uncarriable tools is refused and kept ([tr.last_error])")
		// Fixture only: leave the box holding what the codec carries.
		for (var/obj/item/I in box.contents)
			if (!istype(I, /obj/item/weapon/material/shovel/trench))
				qdel(I)
		sleep(5)
		var/inside = box.contents.len
		var/datum/extraction_vehicle_codec/hc = new
		hc.ignore_ground = TRUE
		var/datum/extraction_vehicle_transfer/ht_t = new
		ht_t.ignore_ground = TRUE
		ground_check(ht_t.capture(ht, TRUE, TRUE) && (box in ht_t.cargo), "a loose toolbox on the deck is carried as cargo ([ht_t.last_error || "ok"])")
		var/list/hr = hc.encode(ht)
		if (ground_check(islist(hr) && length(hr["cargo"]) == 1, "the halftrack packs with its toolbox ([hc.last_error || "ok"])"))
			var/list/hw = json_decode(json_encode(hr))
			var/datum/extraction_vehicle_transfer/t2 = new
			t2.ignore_ground = TRUE
			t2.capture(ht, TRUE)
			heavy_remove(ht, t2)
			var/obj/structure/vehicleparts/axis/hb = hc.decode(hw, locate(28, 22, 1))
			var/obj/item/weapon/storage/toolbox/emergency/box2 = null
			if (hb)
				for (var/obj/item/weapon/storage/toolbox/emergency/B in range(3, get_turf(hb)))
					box2 = B
			ground_check(box2 && box2.contents.len == inside && inside > 0, "the toolbox arrives on the deck with its contents ([inside])")
			// Still refused: a crate on the deck, with a reason the player can act on.
			if (hb)
				var/obj/structure/closet/crate/crate = new(get_turf(hb))
				var/datum/extraction_vehicle_transfer/t3 = new
				t3.ignore_ground = TRUE
				ground_check(!t3.capture(hb, TRUE) && findtext(t3.last_error, "unload"), "a crate on the deck is refused with a reason ([t3.last_error])")
				ground_check(!QDELETED(crate), "the refused crate is kept")
				qdel(crate)
				// Over budget: nine loose items are refused, none deleted.
				var/list/heap = list()
				for (var/i in 1 to 9)
					heap += new /obj/item/weapon/storage/toolbox/emergency(get_turf(hb))
				var/datum/extraction_vehicle_transfer/t4 = new
				t4.ignore_ground = TRUE
				ground_check(!t4.capture(hb, TRUE) && t4.last_error, "too much loose cargo is refused ([t4.last_error])")
				var/kept = 0
				for (var/obj/O in heap)
					if (!QDELETED(O)) kept++
				ground_check(kept == 9, "refused cargo is all kept")
	// H5: engine_on is an optional record field.
	var/list/V = list("v" = 1, "record" = null, "name" = "x", "dir" = NORTH, "gear" = 0, "from" = list(1, 1, 1), "edge" = list("east", 0.5, "beyond"), "engine_on" = 2)
	ground_check(!ground_crossing_vehicle_ok(V), "a bad engine_on is refused")
	ground_check(!ground_runtime_error, "the fixture completed cleanly")

/proc/ground_run()
	try
		ground_checks()
	catch(var/exception/e)
		ground_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ground_failures, "runtime_error" = ground_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/ground_crossing_probe
	catch(var/exception/e)
		ground_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		ground_run()
