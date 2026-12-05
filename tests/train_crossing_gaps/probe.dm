/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/ta_fail = 0
/world/Error(exception/E)
	world.log << "runtime error [E] [E.file]:[E.line]"
/proc/ta(ok, label, extra = "")
	if (!ok) ta_fail++
	world.log << "[ok ? "PASS" : "FAIL"]: [label] [extra]"
/proc/ta_clear()
	for (var/obj/O in world)
		if (istype(O, /obj/structure/trains) || istype(O, /obj/structure/closet) || istype(O, /obj/structure/train_part) || istype(O, /obj/item))
			if (isturf(O.loc) || istype(O.loc, /obj/structure/closet)) qdel(O)
/proc/ta_err(obj/structure/trains/head)
	var/list/c = train_transfer_capture(head, "ckey:trainaudit", "alpha", "beta", "edge", null, list())
	return c["error"]
/proc/ta_pair(path = /obj/structure/trains/transport)
	var/obj/structure/trains/locomotive/E = new(locate(20, 7, 1))
	E.dir = EAST
	var/obj/structure/trains/W = new path(locate(19, 7, 1))
	W.dir = EAST
	E.connected = W
	return E
/proc/ta_build(obj/structure/trains/head)
	var/list/cap = train_transfer_capture(head, "ckey:trainaudit", "alpha", "beta", "edge", null, list())
	if (cap["error"])
		world.log << "capture error: [cap["error"]]"
		return null
	var/list/M = json_decode(json_encode(cap["manifest"]))
	train_edge_strip(cap)
	var/list/centres = list()
	for (var/i in 1 to length(M["segments"]))
		centres += locate(21 - i, 12, 1)
	return train_transfer_build(M, centres, EAST, TRUE)
/proc/ta_run()
	for (var/x in 2 to 28)
		track_make_rail(locate(x, 7, 1), EAST, FALSE)
		track_make_rail(locate(x, 12, 1), EAST, FALSE)
	// T3 T5 T6 T10: loaded box on deck, backpack in crate, secured crate, engine on, reverser
	var/obj/structure/trains/locomotive/E = ta_pair()
	var/obj/structure/trains/transport/W = E.connected
	E.fuel = 85
	E.on = TRUE
	E.reverser = -1
	var/obj/structure/closet/crate/C = new(W.loc)
	var/obj/item/weapon/storage/backpack/BP = new(C)
	new /obj/item/weapon/crowbar(BP)
	C.anchored = TRUE
	W.transporting += C
	var/obj/item/weapon/storage/box/BX = new(W.loc)
	for (var/obj/O in BX) qdel(O)
	new /obj/item/weapon/crowbar(BX)
	var/obj/structure/trains/locomotive/NE = ta_build(E)
	ta(istype(NE), "T3 capture+build with box(crowbar) on deck and backpack(crowbar) in crate")
	if (NE)
		var/obj/structure/trains/transport/NW = NE.connected
		ta(NE.on, "T6 engine still on")
		ta(NE.reverser == -1, "T10 reverser kept")
		var/obj/structure/closet/crate/NC = locate() in NW.loc
		ta(NC && (NC in NW.transporting), "T5 secured crate on transporting")
		var/obj/item/weapon/storage/backpack/NB = NC ? locate() in NC : null
		ta(NB && (locate(/obj/item/weapon/crowbar) in NB), "T3 backpack in crate keeps crowbar")
		var/obj/item/weapon/storage/box/NX = locate() in NW.loc
		ta(NX && length(NX.contents) == 1 && (locate(/obj/item/weapon/crowbar) in NX), "T3 deck box keeps exactly its crowbar")
		var/list/cap2 = train_transfer_capture(NE, "ckey:trainaudit", "beta", "alpha", "edge", null, list())
		ta(!cap2["error"], "R2 return capture", "[cap2["error"]]")
	ta_clear()
	// T6 refused restart: coal loco with no boiler water arrives off
	var/obj/structure/trains/locomotive/coal/CL = new(locate(20, 7, 1))
	CL.dir = EAST
	CL.on = TRUE
	CL.boiler_water = 0
	var/obj/structure/trains/locomotive/coal/NCL = ta_build(CL)
	ta(NCL && !NCL.on, "T6 coal loco with dry boiler arrives off")
	ta_clear()
	// T2: storage wagon with cargo
	E = ta_pair(/obj/structure/trains/storage)
	var/obj/structure/trains/storage/S = E.connected
	new /obj/item/weapon/crowbar(S.storage)
	new /obj/item/weapon/crowbar(S.storage)
	NE = ta_build(E)
	var/obj/structure/trains/storage/NS = NE ? NE.connected : null
	ta(NS && length(NS.storage.contents) == 2, "T2 storage bin carries its 2 crowbars", "[NS ? length(NS.storage.contents) : -1]")
	ta_clear()
	// T2 old record (no extra) still decodes: strip extra from a captured manifest
	E = ta_pair(/obj/structure/trains/storage)
	var/list/cap = train_transfer_capture(E, "ckey:trainaudit", "alpha", "beta", "edge", null, list())
	var/list/M = json_decode(json_encode(cap["manifest"]))
	ta(!(("extra") in M["segments"][2]) && train_transfer_decode(json_encode(M)), "old-shape segments (no extra) decode")
	M["segments"][2]["extra"] = list("bogus" = 1)
	ta(!train_transfer_decode(json_encode(M)), "unknown extra key refused")
	ta_clear()
	// T1: rolling stock alone
	for (var/kind in list("loco_electric", "loco_tram"))
		var/obj/structure/train_car_kit/K = new(locate(20, 7, 1))
		K.set_kind(kind)
		K.furnished = TRUE
		var/obj/structure/trains/locomotive/electric/EL = K.assemble(NORTH)
		var/obj/structure/trains/NT = istype(EL) ? ta_build(EL) : null
		ta(istype(NT, /obj/structure/trains/locomotive/electric), "T1 [kind] crosses", "[EL]")
		ta_clear()
	for (var/p in list(/obj/structure/trains/storage/chaldron, /obj/structure/trains/transport/handcar, /obj/structure/trains/locomotive/coal/armored))
		var/obj/structure/trains/T = new p(locate(20, 7, 1))
		T.dir = EAST
		var/obj/structure/trains/NT = ta_build(T)
		ta(NT && NT.type == p, "T1 [p] crosses")
		ta_clear()
	// T4
	for (var/p in list(/obj/structure/closet/crate/large, /obj/structure/closet))
		E = ta_pair()
		W = E.connected
		var/obj/structure/closet/X = new p(W.loc)
		for (var/obj/O in X) qdel(O)
		new /obj/item/weapon/crowbar(X)
		NE = ta_build(E)
		var/obj/structure/closet/NX = NE ? locate(p) in NE.connected.loc : null
		ta(NX && NX.type == p && length(NX.contents) == 1, "T4 [p] crosses with its crowbar")
		ta_clear()
	E = ta_pair()
	W = E.connected
	C = new(W.loc)
	C.open()
	var/err = ta_err(E)
	ta(findtext("[err]", "Close"), "T4 open crate still refused with clear reason", "[err]")
	ta_clear()
	// T9: reversed car crosses and stays reversed; reversed head refused
	E = ta_pair()
	W = E.connected
	W.reversed = TRUE
	W.dir = WEST
	NE = ta_build(E)
	ta(NE && NE.connected.reversed && NE.connected.dir == WEST, "T9 reversed car crosses reversed")
	ta_clear()
	E = ta_pair()
	E.reversed = TRUE
	ta(ta_err(E), "T9 reversed front car still refused", "[ta_err(E)]")
	ta_clear()
	// still refused: an unsupported thing in a bin, a closet with someone inside n/a; a wall closet
	E = ta_pair(/obj/structure/trains/storage)
	S = E.connected
	new /obj/structure/bed(S.storage)
	err = ta_err(E)
	ta(err && findtext(err, "Take it out"), "T2 unencodable bin item refused with reason", "[err]")
	ta_clear()
	// T8 wreck: fittings and closets put down
	var/list/WM = list("segments" = list(), "entities" = list(list("kind" = "fitting", "payload" = list("type" = "/obj/structure/bed", "state" = null)), list("kind" = "crate", "payload" = list("type" = "/obj/structure/closet/crate/large", "items" = list(party_freight_encode_item(new /obj/item/weapon/crowbar(null))), "state" = null))))
	var/turf/WT = locate(5, 3, 1)
	train_edge_wreck(WM, WT)
	ta(locate(/obj/structure/bed) in WT, "T8 wreck puts down the fitting")
	var/obj/structure/closet/crate/large/WL = locate() in WT
	ta(WL && (locate(/obj/item/weapon/crowbar) in WL), "T8 wreck keeps the large crate type and contents")
	// T7 reseat
	var/obj/structure/bed/chair/CH = new(locate(8, 3, 1))
	var/mob/living/human/H = new(locate(8, 3, 1))
	ta(train_edge_reseat(H) && H.buckled == CH, "T7 rider re-seated")
	ta(train_edge_payload_ok(list("rail_trip" = "abc123", "rail_seat" = list(1, 2, 1))) && train_edge_payload_ok(list("rail_trip" = "abc123", "rail_seat" = list(1, 2))) && !train_edge_payload_ok(list("rail_trip" = "abc123", "rail_seat" = list(1, 2, 5))), "T7 rail_seat with and without seated flag")
/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	diary = world.log
	makeDatumRefLists()
	Master.start_timer_loop()
	try
		ta_run()
	catch (var/exception/X)
		ta(FALSE, "exception [X] [X.file]:[X.line]")
	text2file(json_encode(list("failures" = ta_fail)), "result.json")
	del(world)
