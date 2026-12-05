// Heavy vehicles at a region edge (ground_crossing.dm): tanks are refused
// with a reason, a traction engine packs with its steam engine and lit
// furnace, loose deck items ride as cargo and crates are refused, kept.
/world
	hub = ""
	hub_password = ""
	maxx = 40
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

/proc/ground_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/dirt)
	// H6: a tank is refused with a clear reason, never silently.
	var/obj/structure/vehicleparts/axis/tank = heavy_spawn(/obj/effects/premadevehicles/tank/panzeriv, 5)
	if (ground_check(istype(tank), "a Panzer IV is built"))
		var/datum/extraction_vehicle_transfer/tt = new
		tt.ignore_ground = TRUE
		ground_check(!tt.capture(tank, TRUE) && findtext(tt.last_error, "cannot cross yet"), "a tank capture is refused with a reason ([tt.last_error])")
		var/mob/living/human/ground_crossing_probe/D = new(get_turf(tank))
		tank.driver = D
		var/reason = tank.ground_crossing_refusal(D)
		ground_check(findtext(reason, "cannot cross yet"), "the tank driver is told tanks cannot cross yet ([reason])")
		tank.driver = null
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
