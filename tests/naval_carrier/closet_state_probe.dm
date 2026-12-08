// Ships as cargo carriers (code/modules/craft/craft_cargo.dm, docs/craft-core.md#cargo):
// one rule says what a moving hull carries; a built hull steps with crates,
// carts, boats, machines, animals and loose things on deck and in her hold,
// and leaves ghosts, flick overlays and mines where they were. A ship with a
// hold crosses the sea: the hold, its ladder and its cargo are packed, the
// rock closes behind her, and she is built again with the hold hollowed out
// under her, or with its cargo stowed on deck where no ground takes a hold.
// An engine crosses whole and is coupled to its fuel tank again. A ship with
// an upper deck crosses: her roofs, their upper faces and what stands up there
// are packed and built again, or stowed on deck where no open air takes them.
// A canoe or motorboat crosses with the outboard clamped inside her, and a
// car parked on deck crosses whole as a garage keeps it.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 4
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/naval_probe
	edge_crossing_z = 2
/obj/map_metadata/naval_probe/New()
	return
/mob/living/human/naval_probe/New()
	return
/mob/observer/probe_ghost/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			for (var/z = 3, z <= 4, z++)
				var/turf/S = locate(x, y, z)
				S.ChangeTurf(/turf/sky/building)

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/count_in(turf/T, path)
	. = 0
	for (var/atom/movable/M in T)
		if (istype(M, path))
			.++


/proc/naval_checks()
	naval_fixture()
	for (var/x = 40, x <= 43, x++)
		for (var/y = 30, y <= 32, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(41, 31, 2))
	naval_check(isnull(tiller.commission("Audit", EAST)) && tiller.craft, "commissioned")
	// crate with a box inside holding a crowbar and coins
	var/obj/structure/closet/crate/chest = new(locate(40, 30, 2))
	for (var/atom/movable/A in chest)
		qdel(A)
	var/obj/item/weapon/storage/box/bx = new(chest)
	for (var/atom/movable/A in bx)
		qdel(A)
	new /obj/item/weapon/crowbar(bx)
	new /obj/item/stack/material/wood(bx, 5)
	new /obj/item/weapon/crowbar(chest)
	chest.name = "Named Crate"
	// locked closet
	var/obj/structure/closet/locker = new(locate(42, 30, 2))
	for (var/atom/movable/A in locker)
		qdel(A)
	new /obj/item/weapon/crowbar(locker)
	locker.locked = 1
	locker.custom_code = 1234
	locker.welded = TRUE
	// loose box on deck with an item
	var/obj/item/weapon/storage/box/deckbox = new(locate(40, 32, 2))
	for (var/atom/movable/A in deckbox)
		qdel(A)
	new /obj/item/weapon/crowbar(deckbox)
	var/list/packed = sea_crossing_pack(tiller)
	naval_check(islist(packed), "packs ([istext(packed) ? packed : "ok"])")
	if (!islist(packed))
		return
	var/list/R = packed["record"]
	naval_check(sea_crossing_record_ok(R), "record ok")
	// An older record with four-field closet entries still loads.
	var/list/oldR = json_decode(json_encode(R))
	for (var/list/otile in oldR["tiles"])
		for (var/list/OE in otile[3])
			if (OE[1] == "k" && OE.len == 5)
				OE.Cut(5, 6)
	naval_check(sea_crossing_record_ok(oldR), "old four-field closet record still ok")
	var/list/badR = json_decode(json_encode(R))
	for (var/list/btile in badR["tiles"])
		for (var/list/BE in btile[3])
			if (BE[1] == "k" && BE.len == 5)
				BE[5] = "junk"
	naval_check(!sea_crossing_record_ok(badR), "malformed closet state refused")
	world.log << "RECORD: [json_encode(R)]"
	sea_crossing_strip(tiller)
	qdel(tiller)
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/turf/anchorage = sea_crossing_anchorage(offsets, list(EAST))
	var/obj/structure/hull_tiller/built = anchorage ? sea_crossing_build(R, anchorage, "v-a") : null
	naval_check(built, "built at [anchorage ? "[anchorage.x],[anchorage.y]" : "none"]")
	if (!built)
		return
	naval_check(built.craft.anchored, "INFO arrives anchored (TRUE means player must weigh anchor)")
	var/obj/structure/closet/crate/nc = locate() in locate(anchorage.x - 1, anchorage.y - 1, 2)
	naval_check(nc, "crate rebuilt")
	if (nc)
		var/obj/item/weapon/storage/box/nbx = locate() in nc
		naval_check(nbx, "box inside crate rebuilt")
		naval_check(nbx && (locate(/obj/item/weapon/crowbar) in nbx), "crowbar inside nested box survives")
		naval_check(nbx && (locate(/obj/item/stack/material/wood) in nbx), "wood inside nested box survives")
		naval_check(locate(/obj/item/weapon/crowbar) in nc, "crowbar directly in crate survives")
		naval_check(nc.locked == 0 && !nc.welded, "unlocked crate stays unlocked")
		naval_check(nc.name == "Named Crate", "crate name kept ([nc.name])")
	var/obj/structure/closet/nl = null
	for (var/obj/structure/closet/K in locate(anchorage.x + 1, anchorage.y - 1, 2))
		nl = K
	naval_check(nl, "locker rebuilt")
	if (nl)
		naval_check(nl.locked == 1, "locker lock kept ([nl.locked])")
		naval_check(nl.custom_code == 1234, "locker code kept ([nl.custom_code])")
		naval_check(nl.welded, "locker weld kept")
		naval_check(locate(/obj/item/weapon/crowbar) in nl, "locker item kept")
	var/obj/item/weapon/storage/box/ndb = locate() in locate(anchorage.x - 1, anchorage.y + 1, 2)
	naval_check(ndb && (locate(/obj/item/weapon/crowbar) in ndb), "loose deck box keeps its crowbar")
	// frame ships / boats
	naval_check(!(new /obj/structure/vehicleparts/axis/boat(locate(10,10,2))).ground_crossing_kind(), "INFO axis/boat is excluded from ground crossing")
	naval_check(!(new /obj/structure/vehicleparts/axis/ship(locate(12,12,2))).ground_crossing_kind(), "INFO axis/ship is excluded from ground crossing")
	var/datum/extraction_vehicle_codec/codec = new
	// Ship crossings (ship_crossing_cargo.dm) carry frame ships through the vehicle codec.
	naval_check(codec.supported(/obj/structure/vehicleparts/axis/ship) && codec.supported(/obj/structure/vehicleparts/frame/ship), "INFO codec carries ship axis and ship frames for ship crossings")
	// over-full crate refusal
	var/obj/structure/hull_tiller/t2 = built
	var/obj/structure/closet/crate/big = new(locate(anchorage.x, anchorage.y + 1, 2))
	for (var/atom/movable/A in big)
		qdel(A)
	for (var/i = 1, i <= 31, i++)
		new /obj/item/weapon/crowbar(big)
	var/ref = sea_crossing_pack(t2)
	naval_check(istext(ref) && findtext(ref, "holds more than 30 things; move some out"), "31 items in a crate refuses clearly: [ref]")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
