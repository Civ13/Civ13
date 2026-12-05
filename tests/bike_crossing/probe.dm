// Run with tests/ecology_spawning/run_linux.py . tests/bike_crossing/probe.dm
// Motorcycles, forklifts, flying mops and bicycles over a land edge
// (code/modules/persistence/region_edge_motorbike.dm, region_edge.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/bike_crossing_probe/New()
	return
/mob/living/human/bike_crossing_unused/New()
	return
var/bc_fail = 0
var/bc_rt = FALSE
/proc/bc(c, label)
	if (!c)
		bc_fail++
	world.log << "[c ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	bc_rt = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/bc_edge(list/extra)
	var/list/P = list("edge" = list("west", 0.5, "elsewhere"))
	for (var/k in extra)
		P[k] = extra[k]
	return P
/proc/bc_checks()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/dirt)
	// ---- whitelist
	bc(region_edge_ridden_ok(/obj/structure/vehicle/motorcycle/m125) && region_edge_ridden_ok(/obj/structure/vehicle/motorcycle/m125/full) && region_edge_ridden_ok(/obj/structure/vehicle/motorcycle/forklift) && region_edge_ridden_ok(/obj/structure/vehicle/magic/mop), "m125, forklift and mop ride across")
	bc(!region_edge_ridden_ok(/obj/structure/vehicle/motorcycle) && !region_edge_ridden_ok(/obj/structure/vehicle/bicycle) && !region_edge_ridden_ok(/obj/structure/vehicle/raft), "engineless motorcycle, bicycle and raft are not on the ridden path")

	// ---- B3: bicycle arrives ridden and heading on
	var/mob/living/human/H = new(locate(5, 5, 1))
	var/obj/structure/vehicle/bicycle/B = new(locate(5, 5, 1), "wood")
	var/bid = B.ensure_region_crossing_id()
	var/list/BR = region_edge_bike_record(B, H)
	qdel(B)
	region_edge_arrived(H, bc_edge(list("bike" = BR, "bike_id" = bid)), FALSE)
	var/obj/structure/vehicle/bicycle/B2 = locate() in get_turf(H)
	bc(istype(B2) && B2.region_crossing_id == bid, "bicycle rebuilt with its id")
	bc(B2 && B2.driver == H && H.buckled == B2 && H.driver_vehicle == B2 && (H.l_hand == B2.dwheel || H.r_hand == B2.dwheel), "bicycle rider is back in the saddle with the handlebars")
	bc(B2 && B2.dir == EAST && H.dir == EAST, "bicycle heading on (dir=[B2 && B2.dir])")
	region_edge_ridden_dismount(B2, H)
	bc(!B2.driver && !H.buckled && B2.dwheel.loc == B2, "bicycle dismount leaves the handlebars on it")
	bc(region_edge_ridden_mount(B2, H) && B2.driver == H, "bicycle remount after a refusal")
	region_edge_ridden_dismount(B2, H)
	qdel(B2)

	// ---- B1: m125 round trip with state
	var/obj/structure/vehicle/motorcycle/m125/full/M = new(locate(8, 5, 1))
	sleep(5)
	bc(M.engine && M.fueltank && M.dwheel.loc == M, "m125 set up (engine, tank, handles)")
	M.health = 90
	M.name = "Red Devil"
	M.customcolor = "#FF0000"
	M.engine.broken = FALSE
	M.engine.on = TRUE
	M.dir = WEST
	M.fueltank.reagents.clear_reagents()
	M.fueltank.reagents.add_reagent("gasoline", 17)
	var/size = M.engine.enginesize
	var/power = M.engine.maxpower
	var/eff = M.engine.fuelefficiency
	H.forceMove(locate(8, 5, 1))
	bc(region_edge_ridden_mount(M, H) && M.driver == H && H.driver_vehicle == M, "rider mounts the m125")
	bc(isnull(region_edge_ridden_refusal(M, H)), "an empty m125 may cross")
	var/list/MR = region_edge_motorbike_record(M)
	var/mid = M.ensure_region_motorbike_id()
	bc(region_edge_motorbike_valid(MR), "m125 record [json_encode(MR)]")
	bc(region_edge_payload_ok(bc_edge(list("motorbike" = MR, "motorbike_id" = mid))), "payload with a motorbike is accepted")
	bc(!region_edge_payload_ok(list("motorbike" = MR)), "a motorbike without an edge is rejected")
	bc(!region_edge_payload_ok(bc_edge(list("motorbike" = MR, "motorbike_id" = "nothex"))), "a bad motorbike id is rejected")
	var/list/bad = MR.Copy()
	bad["type"] = "/obj/structure/vehicle/raft"
	bc(!region_edge_motorbike_valid(bad), "a raft record is rejected")
	var/list/decoded = json_decode(json_encode(MR))
	bc(region_edge_motorbike_valid(decoded), "the record survives JSON")
	// Old records stay loadable: a bike payload without the new keys.
	bc(region_edge_payload_ok(bc_edge(list())), "a payload without motorbike keys is still accepted")
	// Gate holds it while the rider leaves and gives it back on a refusal.
	region_edge_ridden_dismount(M, H)
	bc(!M.driver && !H.buckled && !H.driver_vehicle && M.dwheel.loc == M, "m125 dismount leaves the handles on it")
	var/obj/structure/region_gate/land_edge/G = new(locate(8, 5, 1))
	G.motorbike = M
	var/list/packed = G.pack_motorbike()
	bc(islist(packed) && M.loc == G && G.motorbike_held && packed["motorbike_id"] == mid, "gate holds the m125 while its rider leaves")
	G.release_cart()
	bc(M.loc == locate(8, 5, 1) && !G.motorbike_held, "a refused crossing puts the m125 back")
	bc(region_edge_ridden_mount(M, H) && M.driver == H, "the refused rider gets back on")
	region_edge_ridden_dismount(M, H)
	qdel(G)
	qdel(M)
	// Arrival: rebuilt, ridden, engine running, tank and tune kept.
	H.forceMove(locate(5, 5, 1))
	region_edge_arrived(H, bc_edge(list("motorbike" = decoded, "motorbike_id" = mid)), FALSE)
	sleep(8)
	var/obj/structure/vehicle/motorcycle/m125/M2 = locate() in get_turf(H)
	bc(istype(M2, /obj/structure/vehicle/motorcycle/m125/full) && M2.region_motorbike_id == mid, "m125 rebuilt with its id")
	if (M2)
		bc(M2.health == 90 && M2.name == "Red Devil" && M2.customcolor == "#FF0000", "health, name and paint kept")
		bc(M2.fueltank.reagents.get_reagent_amount("gasoline") == 17 && M2.fueltank.reagents.total_volume == 17, "fuel kept ([M2.fueltank.reagents.total_volume])")
		bc(M2.engine.enginesize == size && M2.engine.maxpower == power && M2.engine.fuelefficiency == eff, "engine tune kept, not scaled twice")
		bc(M2.driver == H && H.buckled == M2 && (H.l_hand == M2.dwheel || H.r_hand == M2.dwheel), "rider arrives at the handles")
		bc(M2.dir == EAST, "heading on")
		world.log << "INFO engine.on=[M2.engine.on] (turn_on may refuse in a probe world without air)"
		// Return trip: the rebuilt one records the same id, one copy only.
		var/list/MR2 = region_edge_motorbike_record(M2)
		bc(region_edge_motorbike_valid(MR2) && M2.ensure_region_motorbike_id() == mid, "return trip records the same id")
		// Replay cleanup removes only the recorded vehicle.
		var/obj/structure/vehicle/motorcycle/m125/other = new(locate(12, 5, 1))
		region_edge_motorbike_replayed(H, MR2, mid)
		bc(QDELETED(M2) && !H.buckled && !QDELETED(other), "replayed departure removes only the recorded m125")
		qdel(other)

	// ---- B4: refusals instead of losses
	var/obj/structure/vehicle/motorcycle/m125/R1 = new(locate(14, 5, 1))
	sleep(5)
	H.forceMove(locate(14, 5, 1))
	region_edge_ridden_mount(R1, H)
	var/mob/living/human/rider2 = new(locate(14, 5, 1))
	R1.ontop += rider2
	bc(findtext(region_edge_ridden_refusal(R1, H) || "", "get off"), "a passenger refuses the crossing")
	R1.ontop -= rider2
	var/obj/structure/closet/crate/C = new(locate(14, 5, 1))
	new /obj/item/weapon/hammer(C)
	R1.ontop_o += C
	bc(findtext(region_edge_ridden_refusal(R1, H) || "", "Unload"), "a crate on the rack refuses the crossing")
	R1.ontop_o -= C
	var/obj/item/weapon/hammer/stowed = new(R1)
	bc(findtext(region_edge_ridden_refusal(R1, H) || "", "Take"), "an item stowed inside refuses the crossing")
	qdel(stowed)
	bc(isnull(region_edge_ridden_refusal(R1, H)), "cleared, it may cross")
	region_edge_ridden_dismount(R1, H)
	qdel(R1)
	var/obj/structure/vehicle/motorcycle/forklift/F = new(locate(16, 5, 1))
	H.forceMove(locate(16, 5, 1))
	region_edge_ridden_mount(F, H)
	C.forceMove(F)
	F.load = C
	bc(findtext(region_edge_ridden_refusal(F, H) || "", "Set down"), "a forklift load refuses the crossing")
	bc(C.loc == F && locate(/obj/item/weapon/hammer) in C, "the crate and its contents stay on the forks")
	F.load = null
	C.forceMove(locate(17, 5, 1))
	var/list/FR = region_edge_motorbike_record(F)
	bc(region_edge_motorbike_valid(FR) && FR["engine"]["size"] == 1500, "an empty forklift records its 1500cc diesel")
	region_edge_ridden_dismount(F, H)
	qdel(F)

	// ---- B2: mop
	var/obj/structure/vehicle/magic/mop/P = new(locate(10, 8, 1))
	P.health = 33
	H.forceMove(locate(10, 8, 1))
	bc(region_edge_ridden_mount(P, H) && P.driver == H, "witch mounts the mop")
	H.juice = 50
	P.on = TRUE
	var/list/PR = region_edge_motorbike_record(P)
	bc(region_edge_motorbike_valid(PR) && PR["on"] == 1 && isnull(PR["engine"]), "mop record [json_encode(PR)]")
	region_edge_ridden_dismount(P, H)
	bc(!P.driver && !P.on && P.dwheel.loc == P, "mop dismount")
	qdel(P)
	H.forceMove(locate(5, 8, 1))
	region_edge_arrived(H, bc_edge(list("motorbike" = PR, "motorbike_id" = md5("mop"))), FALSE)
	sleep(8)
	var/obj/structure/vehicle/magic/mop/P2 = locate() in get_turf(H)
	bc(P2 && P2.health == 33 && P2.driver == H && P2.on, "mop arrives ridden and flying")
	if (P2)
		P2.dismount_driver(H)

	// ---- B5: a motorcycle-axis frame at the edge does not cross and does not runtime
	var/obj/structure/vehicleparts/axis/bike/AX = new(locate(1, 5, 1))
	bc(!AX.ground_crossing_kind() && !AX.ground_edge_drive_on(null, WEST), "axis/bike stays on the refusal path")
	bc(!bc_rt, "no runtime")
/proc/bc_run()
	try
		bc_checks()
	catch(var/exception/e)
		bc(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = bc_fail, "runtime_error" = bc_rt)), "result.json")
	del(world)
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/bike_crossing_probe
	catch(var/exception/e)
		bc(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		bc_run()
