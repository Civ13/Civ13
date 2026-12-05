// Small boats over the Bering Strait (code/modules/naval/strait_boats.dm): a
// boat at the edge of a narrows is recorded with her helm, turned back where
// she lay, and built again on the far side's water with them at her helm.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/edge_crossings/strait_boats_probe.dm 300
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

/obj/map_metadata/strait_boats_probe
/obj/map_metadata/strait_boats_probe/New()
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
	// Asia's east edge: the Bering stretch is its northern part (0.85 to 1).
	strait_check(strait_boat_side(locate(40, 37, 1), EAST) == "east", "the north end of Asia's east edge is a narrows")
	strait_check(isnull(strait_boat_side(locate(40, 10, 1), EAST)), "the rest of that edge is open ocean, for ships only")
	strait_check(isnull(strait_boat_side(locate(39, 37, 1), EAST)) && isnull(strait_boat_side(locate(40, 37, 1), NORTH)), "only heading off the edge itself")
	shard_group.region = "europe"
	// Since small craft also use ordinary walk links, only a side with no link at all has none.
	strait_check(isnull(strait_boat_side(locate(40, 37, 1), EAST)) == !length(region_edge_destinations("east")), "a side without any link has no boat crossing")
	shard_group.region = "asia"

	var/turf/T = locate(40, 37, 1)
	var/obj/structure/vehicle/raft/dugout/outrigger/V = new(T)
	var/mob/living/human/H = new(T)
	sleep(2)
	H.name = "Probe Paddler"
	strait_check(strait_boat_board(V, H) && V.driver == H && H.driver_vehicle == V, "the paddler takes the helm")
	strait_check(isnull(strait_boat_refusal(V, H)), "an outrigger with only her helm aboard may cross ([strait_boat_refusal(V, H)])")
	var/mob/living/human/P2 = new(T)
	P2.name = "Probe Passenger"
	V.ontop += P2
	strait_check(findtext(strait_boat_refusal(V, H), "must get off first"), "a passenger keeps her on this side")
	V.ontop -= P2
	qdel(P2)
	strait_check(findtext(strait_boat_refusal(V, P2), "helm"), "only the one at the helm takes her")

	var/obj/structure/region_gate/land_edge/gate = new(T)
	gate.destination = "northamerica"
	gate.crossing = list("east", strait_boat_fraction("east", "northamerica", T), "northamerica")
	gate.strait_boat = V
	gate.strait_boat_helm = H
	strait_check(gate.strait_boat_aboard(H), "the gate knows its traveller sits at the helm")
	var/list/E = gate.pack_strait_boat(H)
	strait_check(strait_boat_record_valid(E) && V.loc == gate && !H.driver_vehicle && !V.driver, "she is recorded and taken off the water as her helm leaves")
	var/list/P = list("from" = "asia", "edge" = gate.crossing, "boat" = E)
	strait_check(region_edge_payload_ok(P), "the payload with her is well formed")
	strait_check(!region_edge_payload_ok(list("from" = "asia", "edge" = gate.crossing, "boat" = list("g", "junk"))), "a bad boat record is refused")
	strait_check(!region_edge_payload_ok(list("from" = "asia", "boat" = E)), "a boat without a crossing is refused")
	var/obj/structure/closet/crate/C = new(locate(10, 10, 1))
	var/list/crate = sea_crossing_cargo_entry(C)
	strait_check(islist(crate) && !region_edge_payload_ok(list("from" = "asia", "edge" = gate.crossing, "boat" = crate)), "only a small boat goes as the boat")
	// Turned back: she lies where she was, with them at the helm.
	gate.release_strait_boat()
	strait_check(V.loc == T && V.driver == H && H.driver_vehicle == V, "a turned back crossing puts her back with them at the helm")
	strait_check(strait_boat_arrival_turf(P, FALSE) && strait_boat_arrival_turf(P, FALSE).x == 37, "turned back, she comes out a few tiles in from where she left")
	qdel(gate)

	// The far side: North America's west edge.
	shard_group.region = "northamerica"
	var/turf/at = region_edge_arrival_turf(P, TRUE)
	strait_check(at && at.x == 4 && at.y >= 35, "she comes out on the water of North America's narrows ([at ? "[at.x],[at.y]" : "none"])")
	var/mob/living/human/H2 = new(at)
	sleep(2)
	strait_boat_arrived(H2, P, "west")
	var/obj/structure/vehicle/raft/dugout/outrigger/V2 = locate() in at
	strait_check(V2 && V2.driver == H2 && H2.driver_vehicle == V2, "she is built under them with them at her helm")
	strait_check(V2 && V2.dir == EAST, "facing away from the edge ([V2 ? V2.dir : 0] [H2.dir])")
	// No open water in the stretch: nowhere to put her.
	for (var/turf/W in block(locate(1, 30, 1), locate(25, 40, 1)))
		W.ChangeTurf(/turf/floor/dirt)
	strait_check(isnull(strait_boat_arrival_turf(P, TRUE)), "a narrows with no open water has no place for her")
	// A departure replayed after a reload takes the boat that left again.
	var/mob/living/human/H3 = new(locate(30, 10, 1))
	var/obj/structure/vehicle/raft/dugout/outrigger/V3 = new(locate(30, 10, 1))
	V3.strait_crossing_id = "0123456789abcdef0123456789abcdef"
	P["boat_id"] = V3.strait_crossing_id
	strait_boat_replayed(H3, P)
	strait_check(QDELETED(V3), "a replayed departure takes the boat that left again")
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
		map = new /obj/map_metadata/strait_boats_probe
		ticker = new /datum/controller/gameticker
		ticker.current_state = GAME_STATE_PLAYING
		Master.start_timer_loop()
	catch(var/exception/e)
		strait_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		strait_run()

#include "../new_z_budget/fixture_admission.dm"
