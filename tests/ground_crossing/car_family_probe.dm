// Car family crossings (ground_crossing.dm, extraction/vehicle_transfer.dm,
// vehicle_cargo.dm): loose cargo on any deck tile, clear refusals, base
// driver seats on premades, heavy vehicles refused, engine kept running.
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
/obj/map_metadata/car_family_probe
	edge_crossings = list("west" = "beyond", "east" = "beyond")
/obj/map_metadata/car_family_probe/New()
	return
/mob/living/human/car_family_probe/New()
	return
var/cf_failures = 0
var/cf_rt = FALSE
/proc/cf_check(condition, label)
	if (!condition)
		cf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
	return condition
/world/Error(exception/e)
	cf_rt = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/proc/cf_build()
	var/obj/structure/car_workshop/w = new(locate(20, 20, 1))
	w.stock = list("steel" = 200, "glass" = 50, "cloth" = 50, "cable" = 50, "wheels" = 8)
	var/obj/structure/vehicleparts/axis/car = w.complete_assembly("SMC Falcon")
	for (var/obj/item/vehicle_key/K in get_turf(w)) qdel(K)
	qdel(w)
	return car
/proc/cf_wipe(obj/structure/vehicleparts/axis/A)
	var/datum/extraction_vehicle_transfer/t = new
	t.ignore_ground = TRUE
	t.capture(A, TRUE)
	for (var/obj/O in t.parts)
		for (var/obj/c in O.contents.Copy())
			qdel(c)
		if (O != A) qdel(O)
	qdel(A)
/proc/cf_encode(obj/structure/vehicleparts/axis/A)
	var/datum/extraction_vehicle_codec/codec = new
	codec.ignore_ground = TRUE
	var/list/rec = codec.encode(A)
	world.log << "  encode: [rec ? "ok" : codec.last_error]"
	return rec ? rec : codec.last_error
/proc/cf_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/dirt)
	var/obj/structure/vehicleparts/axis/car = cf_build()
	if (!cf_check(istype(car), "falcon built")) return
	var/obj/structure/vehicleparts/frame/Fnb
	for (var/obj/structure/vehicleparts/frame/F in car.components)
		if (!(locate(/obj/structure/table/carboot) in get_turf(F)) && !(locate(/obj/structure/bed/chair) in get_turf(F))) Fnb = F
	var/turf/deck = get_turf(Fnb)
	var/turf/at = get_turf(car)
	// refusals carry a reason
	car.engine.on = TRUE
	var/datum/extraction_vehicle_transfer/t = new
	t.ignore_ground = TRUE
	cf_check(!t.capture(car, TRUE) && length(t.last_error), "a running parked car is refused with a reason ([t.last_error])")
	car.engine.on = FALSE
	var/obj/structure/closet/crate/cr = new(deck)
	var/r = cf_encode(car)
	cf_check(istext(r) && findtext(r, "unload it first"), "a crate on the deck is refused with a reason")
	qdel(cr)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/can = new(deck)
	r = cf_encode(car)
	cf_check(istext(r) && findtext(r, "spare"), "a spare fuel tank is refused with a reason")
	qdel(can)
	var/list/many = list()
	for (var/i in 1 to 9)
		many += new /obj/item/weapon/crowbar(deck)
	r = cf_encode(car)
	cf_check(istext(r) && findtext(r, "9 loose items"), "too many loose items are refused with a count, none deleted")
	var/left = 0
	for (var/obj/item/weapon/crowbar/x in many)
		if (!QDELETED(x)) left++
		qdel(x)
	cf_check(left == 9, "refused cargo stays put ([left])")
	var/obj/item/weapon/crowbar/odd = new(deck)
	r = cf_encode(car)
	cf_check(istext(r) && findtext(r, "unload it first"), "an item the codec cannot carry is refused by name")
	qdel(odd)
	// loose items on a non-boot deck tile ride along, nested contents too
	new /obj/item/weapon/reagent_containers/glass/barrel/jerrycan(deck)
	var/obj/item/weapon/storage/backpack/bp = new(deck)
	new /obj/item/stack/material/steel(bp)
	var/list/rec = cf_encode(car)
	if (!cf_check(islist(rec) && length(rec["cargo"]) == 2, "loose items on a frame tile with no boot are packed as cargo")) return
	var/list/wire = json_decode(json_encode(rec))
	var/datum/extraction_vehicle_codec/codec = new
	cf_check(codec.validate(wire), "the cargo record validates")
	var/list/bad = json_decode(json_encode(rec))
	bad["cargo"][1]["dx"] = 3
	bad["cargo"][1]["dy"] = 3
	cf_check(!codec.validate(bad), "cargo off the vehicle's tiles is refused")
	var/dx = deck.x - at.x
	var/dy = deck.y - at.y
	cf_wipe(car)
	for (var/obj/item/I in deck) qdel(I)
	codec.ignore_ground = TRUE
	var/obj/structure/vehicleparts/axis/A = codec.decode(wire, at)
	if (!cf_check(istype(A), "the car decodes")) return
	var/turf/deck2 = locate(at.x + dx, at.y + dy, at.z)
	var/obj/item/weapon/storage/backpack/bp2 = locate() in deck2
	cf_check((locate(/obj/item/weapon/reagent_containers/glass/barrel/jerrycan) in deck2) && bp2 && (locate(/obj/item/stack/material/steel) in bp2), "cargo comes back on its own deck tile with nested contents")
	// engine kept running on arrival
	var/list/V = list("v" = 1, "record" = wire, "name" = "car", "dir" = NORTH, "gear" = 0, "engine_on" = 1, "from" = list(at.x, at.y, at.z), "edge" = list("east", 0.5, "beyond"))
	cf_check(ground_crossing_vehicle_ok(json_decode(json_encode(V))), "a record with engine_on is good")
	var/list/Vb = V.Copy()
	Vb["engine_on"] = 2
	cf_check(!ground_crossing_vehicle_ok(Vb), "a bad engine_on is refused")
	var/list/Vold = V.Copy()
	Vold -= "engine_on"
	cf_check(ground_crossing_vehicle_ok(Vold), "an old record without engine_on still loads")
	cf_wipe(A)
	for (var/obj/item/I in deck2) qdel(I)
	var/obj/structure/vehicleparts/axis/B = ground_crossing_build(V, at, "t-cf")
	if (!cf_check(istype(B), "the car is built for the trip")) return
	var/mob/living/human/car_family_probe/H = new(locate(at.x, at.y + 5, 1))
	cf_check(!ground_crossing_engine_resume(B, Vold, H) && !B.engine.on, "an engine that was off stays off")
	B.engine.fueltank.reagents.add_reagent(B.engine.fueltank.reagents.reagent_list.len ? B.engine.fueltank.reagents.get_master_reagent_id() : "gasoline", 50)
	cf_check(ground_crossing_engine_resume(B, V, H) && B.engine.on, "the engine is running again on arrival (fuel [B.engine.fueltank?.reagents.total_volume])")
	B.engine.on = FALSE
	qdel(H)
	cf_wipe(B)
	// heavy vehicles cross borders (heavy_crossing) but are never stored
	var/obj/structure/vehicleparts/axis/heavy/btr80/X = new(locate(30, 5, 1))
	t = new
	cf_check(!t.capture(X, TRUE) && findtext(t.last_error, "cannot be stored"), "an APC is refused storage with a reason ([t.last_error])")
	qdel(X)
	// premades
	var/list/expect = list(/obj/effects/premadevehicles/car/toyota = FALSE, /obj/effects/premadevehicles/car/mercedes = TRUE, /obj/effects/premadevehicles/car/mercedes/mg = FALSE, /obj/effects/premadevehicles/truck/daf = FALSE)
	for (var/p in expect)
		for (var/obj/O in world)
			if (O.z == 1) qdel(O)
		new p(locate(4, 4, 1))
		sleep(40)
		var/obj/structure/vehicleparts/axis/PA
		for (var/obj/structure/vehicleparts/axis/cand in world)
			if (get_turf(cand) && !QDELETED(cand)) PA = cand
		if (!cf_check(PA, "[p] spawns")) continue
		r = cf_encode(PA)
		if (expect[p])
			cf_check(islist(r), "[p] packs")
		else
			cf_check(istext(r) && length(r) && findtext(r, "unload it first"), "[p] is refused with a reason ([r])")
	cf_check(!cf_rt, "the fixture completed cleanly")

/proc/cf_run()
	try
		cf_checks()
	catch(var/exception/e)
		cf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cf_failures, "runtime_error" = cf_rt, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/car_family_probe
	catch(var/exception/e)
		cf_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		cf_run()
