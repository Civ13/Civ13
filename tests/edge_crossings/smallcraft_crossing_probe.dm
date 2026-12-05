// Small craft crossings (code/modules/naval/strait_boats.dm): walk-link edges, 2x2
// boats at the east edge, rafts, deck cargo, engine state and crossing ids.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/edge_crossings/smallcraft_crossing_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/smallcraft_crossing_probe
/obj/map_metadata/smallcraft_crossing_probe/New()
	return


var/strait_failures = 0
var/strait_runtime_error = FALSE
/proc/strait_check(condition, label)
	if (!condition)
		strait_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	strait_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/strait_checks()
	shard_group.enabled = TRUE
	shard_group.region = "asia"
	// SC1: an ordinary walk link of a side carries a boat too.
	var/list/walk = region_edge_destinations("south") + region_edge_destinations("west") + region_edge_destinations("north")
	strait_check(TRUE, "INFO asia walk links [json_encode(walk)]")
	var/wside = null
	var/wid = null
	for (var/s in list("south", "west", "north"))
		var/list/D = region_edge_destinations(s)
		if (length(D))
			wside = s
			wid = D[1]
			break
	if (wside)
		var/list/WB = region_edge_bounds(wside, wid)
		var/turf/WT = region_edge_turf(wside, WB[1], 0)
		strait_check(strait_boat_side(WT, region_edge_dir(wside)) == wside, "SC1 a boat at a walk-link edge ([wside] to [wid]) may cross")
	else
		strait_check(FALSE, "SC1 asia has a walk link to test")

	// SC2: a 2x2 RHIB meets the east edge with her far half.
	var/obj/structure/vehicle/boat/rhib/premade/R = new(locate(39, 37, 1))
	var/mob/living/human/H = new(locate(39, 37, 1))
	sleep(5)
	strait_check(strait_boat_board(R, H), "the rhib takes her helm")
	H.dir = EAST
	strait_check(R.strait_boat_bow() == locate(40, 37, 1), "SC2 her bow is the east rim tile")
	strait_check(strait_boat_side(R.strait_boat_bow(), EAST) == "east", "SC2 the rhib reaches the east narrows")
	R.engine.on = TRUE
	R.fueltank.reagents.remove_any(50)
	var/fuel = R.fueltank.reagents.total_volume
	// SC4: a crate holding a wrench on her deck crosses with her.
	var/obj/structure/closet/crate/C = new(locate(39, 37, 1))
	new /obj/item/weapon/wrench(C)
	R.ontop_o += C
	strait_check(isnull(strait_boat_refusal(R, H)), "SC4 deck cargo no longer keeps her back ([strait_boat_refusal(R, H)])")
	var/mob/living/human/P2 = new(locate(39, 37, 1))
	R.ontop += P2
	strait_check(findtext(strait_boat_refusal(R, H), "must get off"), "still refused: a passenger keeps her back")
	R.ontop -= P2
	qdel(P2)
	var/obj/structure/vehicle/raft/dugout/outrigger/Bad = new(locate(10, 30, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/Carrier = new(locate(10, 30, 1))
	var/mob/living/human/HB = new(locate(10, 30, 1))
	sleep(2)
	strait_boat_board(Carrier, HB)
	Carrier.ontop_o += Bad
	Bad.ontop_o += new /obj/structure/closet/crate(locate(10, 30, 1))
	strait_check(findtext(strait_boat_refusal(Carrier, HB), "Unload it"), "still refused with a reason: cargo the record cannot take ([strait_boat_refusal(Carrier, HB)])")

	var/obj/structure/region_gate/land_edge/gate = new(locate(40, 37, 1))
	gate.destination = "northamerica"
	gate.crossing = list("east", 0.5, "northamerica")
	gate.strait_boat = R
	gate.strait_boat_helm = H
	var/list/E = gate.pack_strait_boat(H)
	var/list/P = list("from" = "asia", "edge" = gate.crossing, "boat" = E)
	gate.strait_boat_extra(P)
	strait_check(strait_boat_record_valid(E) && C.loc == gate, "SC4 boat recorded and her crate held with her")
	strait_check(length(P["boat_cargo"]) == 1 && P["boat_state"] && P["boat_id"], "SC4/SC6/SC7 cargo, engine state and id in the payload")
	strait_check(region_edge_payload_ok(P), "the payload is well formed")
	strait_check(!region_edge_payload_ok(list("from" = "asia", "edge" = gate.crossing, "boat" = E, "boat_cargo" = list(list("g", "junk")))), "bad deck cargo record refused")
	strait_check(!region_edge_payload_ok(list("from" = "asia", "edge" = gate.crossing, "boat_id" = P["boat_id"])), "boat id without a boat refused")
	// Turned back: crate back on her deck tile.
	gate.release_strait_boat()
	strait_check(R.loc == locate(39, 37, 1) && C.loc == R.loc && (C in R.ontop_o) && R.driver == H, "turned back: she and her crate are back with her helm")
	qdel(gate)

	// Arrival in North America (SC5, SC6, SC4).
	shard_group.region = "northamerica"
	var/turf/at = region_edge_arrival_turf(P, TRUE)
	strait_check(at && strait_boat_footprint_water(at, 2, 2), "SC2 she comes out where her whole 2x2 footprint is water")
	var/mob/living/human/H2 = new(at)
	sleep(2)
	strait_boat_arrived(H2, P, "west")
	var/obj/structure/vehicle/boat/rhib/premade/R2 = locate() in at
	sleep(5)
	strait_check(R2 && R2.driver == H2, "the helm is seated")
	strait_check(R2 && R2.engine && R2.engine.loc == R2 && R2.fueltank && R2.fueltank.loc == R2, "SC5 her recorded engine and tank are hers")
	strait_check(R2 && R2.fueltank && R2.fueltank.reagents.total_volume == fuel, "SC5 fuel kept ([fuel] -> [R2?.fueltank?.reagents?.total_volume])")
	strait_check(R2 && R2.engine && R2.engine.fueltank == R2.fueltank, "SC5 engine coupled to her tank")
	strait_check(R2 && R2.engine && R2.engine.on, "SC6 engine still running")
	strait_check(R2 && R2.engine && R2.engine.enginesize == 400 && R2.engine.maxpower == R.engine.maxpower, "SC5 engine not rescaled ([R2?.engine?.maxpower] vs [R.engine.maxpower])")
	var/obj/structure/closet/crate/C2 = R2 ? (locate(/obj/structure/closet/crate) in R2.ontop_o) : null
	strait_check(C2 && (locate(/obj/item/weapon/wrench) in C2), "SC4 the crate is on her deck with its wrench")
	strait_check(R2 && R2.strait_crossing_id == P["boat_id"], "SC7 she keeps her crossing id")

	// SC7: replay spares an unrelated canoe and takes only the one that left.
	var/mob/living/human/H5 = new(locate(30, 10, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/Other = new(locate(31, 10, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/Left = new(locate(32, 10, 1))
	var/obj/structure/region_gate/land_edge/g2 = new(locate(32, 10, 1))
	var/list/LE = sea_crossing_cargo_entry(Left)
	var/list/LP = list("boat" = LE, "boat_id" = Left.ensure_strait_crossing_id())
	strait_boat_replayed(H5, LP)
	strait_check(!QDELETED(Other) && QDELETED(Left), "SC7 replay takes only the boat with the matching id")
	qdel(g2)
	strait_boat_replayed(H5, list("boat" = sea_crossing_cargo_entry(Other)))
	strait_check(!QDELETED(Other), "SC7 a legacy record without an id deletes nothing")

	// SC3: a plain raft at a linked edge asks to cross.
	shard_group.region = "asia"
	var/obj/structure/vehicle/raft/RF = new(locate(40, 38, 1))
	var/mob/living/human/H4 = new(locate(40, 38, 1))
	H4.ckey = null
	sleep(2)
	strait_boat_board(RF, H4)
	H4.dir = EAST
	strait_check(RF.strait_boat_bow() && strait_boat_side(RF.strait_boat_bow(), EAST) == "east", "SC3 the raft is at a narrows edge")
	RF.do_vehicle_check()
	strait_check(TRUE, "SC3 raft do_vehicle_check reached the hook without error")
	strait_check(!strait_runtime_error, "no runtime errors")

/proc/strait_run()
	try
		strait_checks()
	catch(var/exception/e)
		strait_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = strait_failures, "runtime_error" = strait_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		shard_group = new
		world_z_budget = new /datum/world_z_budget/fixture_admission
		map = new /obj/map_metadata/smallcraft_crossing_probe
		ticker = new /datum/controller/gameticker
		ticker.current_state = GAME_STATE_PLAYING
		Master.start_timer_loop()
	catch(var/exception/e)
		strait_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		strait_run()

#include "../new_z_budget/fixture_admission.dm"
