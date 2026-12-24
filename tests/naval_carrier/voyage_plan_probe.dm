// Voyage plans over the sea edges (code/modules/naval/voyage_plan.dm): the way
// from land to land, a hull taken to the stretch of edge that leads on and
// over it, the plan in her crossing record, and the next land. Also the helm
// that must be held along a passage before there are steering engines.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
var/hull_probe_watched = FALSE
// Nobody has a client here; the probe says when a player is near.
/datum/vehicle_offset/hull/watched()
	return hull_probe_watched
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
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

// Rock over everything else: only the channel of water the probe leaves.
/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

/proc/hull_lay(x, y)
	var/obj/covers/repairedfloor/ship/C = new(locate(x, y, 2))
	C.updateturf()

/datum/craft/max_speed()
	return VESSEL_SPEED_FULL
/datum/sea_passage/sails_only()
	return FALSE
/obj/structure/hull_tiller/crossing_player_present(mob/living/human/H)
	return TRUE
/datum/transfer_bridge/probe/New()
	return
/datum/transfer_bridge/probe/ready()
	return TRUE

// The crossing itself: what she would have carried, and whether she left.
var/list/probe_crossed = null
var/probe_refuse = null
/obj/structure/hull_tiller/cross(id, mob/living/human/notify = null, voyage = null, list/sea_edge = null, datum/sleep_sailing/berth_order = null, datum/agent_sea_crossing/agent_order = null)
	probe_crossed = list(id, notify, sea_edge, sea_crossing_pack(src))
	return probe_refuse

/proc/voyage_sail(datum/craft/P, ticks)
	var/datum/sea_passage/route = P.passage
	for (var/i = 1 to ticks)
		if (QDELETED(route) || P.passage != route)
			return
		P.course_last = world.time - P.offset_period()
		P.course_update()
		P.offset_tick()
		if (P.turning_to)
			P.finish_turn()

/proc/naval_checks()
	naval_fixture()
	shard_group = new
	shard_group.enabled = TRUE
	shard_group.edge_travel_oceans = TRUE
	shard_group.region = "northamerica"
	shard_group.peers = list()
	for (var/id in list("atlantic", "arctic", "pacific", "europe", "mediterranean", "gaia", "southern"))
		shard_group.peers[id] = list("name" = uppertext(copytext(id, 1, 2)) + copytext(id, 2), "state" = "UP")
	transfer_bridge = new /datum/transfer_bridge/probe
	map.edge_crossing_z = 2
	map.ordinal_age = 3

	// ---- The way there ----
	var/list/near = voyage_neighbours("northamerica")
	naval_check(("atlantic" in near) && ("pacific" in near) && ("arctic" in near) && ("asia" in near), "ships sail from a land to every sea its edges lead to ([json_encode(near)])")
	naval_check(voyage_neighbours("gaia").len == 1 && voyage_neighbours("gaia")[1] == "atlantic" && ("gaia" in voyage_neighbours("atlantic")), "an island set in an ocean leads only into it, and back")
	naval_check(!("southern" in voyage_neighbours("southern")), "sailing round the world is no way to another land")
	naval_check(length(voyage_route("northamerica", "mediterranean")) == 2 && length(voyage_route("northamerica", "gaia")) == 2, "the Mediterranean and Gaia lie one ocean away")
	naval_check(isnull(voyage_route("northamerica", "asia")) && isnull(voyage_route("northamerica", "northamerica")), "a land that is not open to ships has no way there, nor has this one")
	var/list/on = voyage_next("northamerica", "europe")
	naval_check(on.len == 2 && ("atlantic" in on) && ("arctic" in on), "to Europe either ocean will do ([json_encode(on)])")
	naval_check(voyage_goals()["Gaia, 2 crossings"] == "gaia", "the menu counts the crossings ([json_encode(voyage_goals())])")
	naval_check(voyage_shores("northamerica", "atlantic").len == 1 && voyage_shores("gaia", "atlantic").len == 4 && voyage_shores("atlantic", "gaia").len == 4, "an island is left and reached on all four sides")

	// ---- A hull ----
	for (var/x = 40, x <= 42, x++)
		hull_lay(x, 20)
		hull_lay(x, 21)
	var/obj/structure/hull_tiller/tiller = new(locate(40, 20, 2))
	naval_check(isnull(tiller.commission("Course", WEST)), "a three by two hull is commissioned")
	var/datum/craft/P = tiller.craft
	var/mob/living/human/naval_probe/ann = new(locate(41, 20, 2))
	hull_probe_watched = TRUE
	var/list/R = tiller.mfd_reading("CHART", ann, null)
	naval_check(("Sail to another land" in R["controls"]) && isnull(R["voyage"]), "CHART has the key")
	P.set_anchor(FALSE)
	P.set_speed(VESSEL_SPEED_HALF)
	naval_check(findtext(voyage_plan_start(P, null, ann, "asia"), "No way") && !P.voyage_plan, "a land she cannot reach is refused")
	var/why = voyage_plan_start(P, null, ann, "gaia", "<b>Sable</b> Sound")
	var/datum/voyage_plan/V = P.voyage_plan
	naval_check(isnull(why) && V && V.next == "atlantic" && V.leg == P.passage && V.channel == "Sable Sound", "she sets out for the Atlantic first ([why])")
	R = tiller.mfd_reading("CHART", ann, null)
	naval_check(R["voyage"] == "Bound for Gaia by way of Atlantic, then in by Sable Sound" && ("Drop the voyage" in R["controls"]) && length(R["line"]["legs"]), "CHART says where she is bound ([R["voyage"]])")
	voyage_sail(P, 6000)
	var/list/link = P.body:sea_edge_link()
	naval_check(!P.passage && P.voyage_plan == V && V.waiting == "edge" && P.speed == VESSEL_SPEED_STOP && !P.anchored && link && link[1] == "atlantic", "she stops against the east edge with the plan kept (at [tiller.x],[tiller.y], [V.waiting], [json_encode(link)])")
	tiller.landfall_at = world.time - 10
	V.look()
	naval_check(!probe_crossed && V.told && findtext(V.told, "landfall"), "her crew rest first ([V.told])")
	tiller.landfall_at = null
	probe_refuse = "The far shore is shut."
	V.look()
	naval_check(probe_crossed && !QDELETED(V) && V.waiting == "edge" && !V.setting_out, "refused, she waits and keeps the plan")
	probe_refuse = null
	probe_crossed = null
	naval_check(!V.taken(), "lying at the edge, nobody has taken the helm")
	P.set_anchor(TRUE)
	naval_check(V.taken(), "dropping the anchor there takes it")
	P.set_anchor(FALSE)
	P.rudder = 1
	naval_check(V.taken(), "and so does the rudder")
	P.rudder = 0
	P.steer_course(0)
	naval_check(V.taken(), "and a heading")
	P.steer_to = null
	V.look()
	var/list/carried = probe_crossed ? probe_crossed[4] : null
	var/list/record = islist(carried) ? carried["record"] : null
	naval_check(probe_crossed && probe_crossed[1] == "atlantic" && probe_crossed[2] == ann && record && record["plan"] && record["plan"]["to"] == "gaia" && record["plan"]["speed"] == VESSEL_SPEED_HALF, "she sails on with the plan in her record ([istext(carried) ? carried : json_encode(record ? record["plan"] : null)])")
	naval_check(record && sea_crossing_record_ok(record), "the record is accepted")
	record = json_decode(json_encode(record))
	naval_check(sea_crossing_record_ok(record), "and still is after the trip as text")
	for (var/list/bad in list(list("to" = "atlantis", "speed" = 1), list("to" = "gaia"), list("to" = "gaia", "speed" = 99), list("to" = "gaia", "speed" = 1, "channel" = "<b>x</b>"), list("to" = "gaia", "speed" = 1, "channel" = 5)))
		if (voyage_plan_ok(bad))
			naval_check(FALSE, "a bad plan is taken: [json_encode(bad)]")
	V.setting_out = FALSE
	naval_check(isnull(sea_crossing_pack(tiller)["record"]["plan"]), "no other crossing takes the plan along")
	qdel(V)
	naval_check(!P.voyage_plan, "gone, the plan leaves her")

	// ---- The next land ----
	qdel(tiller)
	for (var/turf/T in block(locate(21, 1, 2), locate(70, 60, 2)))
		for (var/obj/O in T)
			qdel(O)
	shard_group.region = "gaia"
	shard_group.peers["northamerica"] = list("name" = "North America", "state" = "UP")
	tiller = sea_crossing_build(record, locate(45, 30, 2), "v-1", TRUE)
	P = tiller ? tiller.craft : null
	V = P ? P.voyage_plan : null
	naval_check(V && V.goal == "gaia" && V.channel == "Sable Sound" && P.anchored, "built on the far side she has the plan and lies at anchor")
	ann.forceMove(P.body.cells()[P.body.cells().len])
	V.landed(ann, TRUE)
	tiller.pending_arrival_save = TRUE
	V.look()
	naval_check(V.waiting == "landfall" && P.anchored, "she waits for the harbour to record her")
	tiller.pending_arrival_save = FALSE
	var/obj/structure/leading_mark/front = new(locate(18, 30, 2))
	var/obj/structure/leading_mark/rear = new(locate(10, 30, 2))
	front.lead_name("Sable Sound")
	rear.lead_name("Sable Sound")
	V.look()
	naval_check(QDELETED(V) && P.passage && P.passage.channel == "Sable Sound" && !P.anchored && P.speed > 0, "in the last land she makes for the channel, and the plan is done")
	P.passage?.finish(null)

	// ---- On through an ocean ----
	new /datum/voyage_plan(P, null, "northamerica")
	V = P.voyage_plan
	P.set_speed(VESSEL_SPEED_STOP)
	P.set_anchor(TRUE)
	V.landed(ann, TRUE)
	V.look()
	naval_check(V.next == "atlantic" && V.leg && !P.anchored && P.speed > 0, "with farther to go she carries on for the next edge")
	P.set_speed(VESSEL_SPEED_STOP)
	V.look()
	naval_check(P.speed == VESSEL_SPEED_STOP && V.leg, "rung all stop right after, she stays stopped")
	P.set_speed(VESSEL_SPEED_SLOW)
	P.set_rudder(1)
	naval_check(QDELETED(V) && !P.voyage_plan && !P.passage, "a rudder order takes the helm back and drops the plan")
	new /datum/voyage_plan(P, null, "northamerica")
	V = P.voyage_plan
	V.landed(ann, FALSE)
	naval_check(QDELETED(V), "turned back from a crossing she drops it too")
	// Orders given at a landfall stand.
	for (var/order in list("rudder", "heading", "anchor"))
		P.set_speed(VESSEL_SPEED_STOP)
		P.set_rudder(0)
		P.set_anchor(TRUE)
		new /datum/voyage_plan(P, null, "northamerica")
		V = P.voyage_plan
		V.landed(ann, TRUE)
		switch (order)
			if ("rudder")
				P.set_rudder(-1)
			if ("heading")
				P.steer_course(orbit_heading_normal(P.course_angle() + 90))
			if ("anchor")
				P.set_anchor(FALSE)
		V.look()
		naval_check(QDELETED(V) && !P.passage && P.speed == VESSEL_SPEED_STOP && (order != "rudder" || P.rudder == -1) && (order != "heading" || isnum(P.steer_to)) && P.anchored == (order != "anchor"), "an order at a landfall ([order]) drops the plan and stands")
	// The minute's grace after one.
	P.set_rudder(0)
	P.set_anchor(TRUE)
	new /datum/voyage_plan(P, null, "northamerica")
	V = P.voyage_plan
	V.landed(ann, TRUE)
	V.look()
	var/datum/sea_passage/away = P.passage
	var/turf/stood = get_turf(ann)
	ann.forceMove(locate(5, 5, 2))
	naval_check(away && away.helm_grace_until == world.time + 600 && away.helm_watch() && !isnull(away.helm_left_at), "after a landfall the empty helm is noticed at once")
	away.helm_look_at = 0
	away.helm_left_at = world.time - 590
	away.helm_grace_until = world.time + 10
	naval_check(away.helm_watch(), "and may stay so for a minute")
	away.helm_look_at = 0
	away.helm_grace_until = world.time
	naval_check(!away.helm_watch() && !P.passage && QDELETED(V), "no longer")
	ann.forceMove(stood)
	// A voyage begun lying stopped.
	P.set_speed(VESSEL_SPEED_STOP)
	naval_check(isnull(voyage_plan_start(P, null, ann, "europe")) && P.speed == VESSEL_SPEED_SLOW && P.voyage_plan.under_way, "from all stop she is rung slow ahead ([P.speed])")
	P.set_speed(VESSEL_SPEED_STOP)
	V = P.voyage_plan
	V.look()
	naval_check(P.speed == VESSEL_SPEED_STOP && !QDELETED(V), "stopped again by her crew she is left so")
	V.still_since = world.time - 1201
	V.look()
	naval_check(QDELETED(V) && !P.passage, "for two minutes, then the plan ends")
	P.set_speed(VESSEL_SPEED_SLOW)
	P.astern = TRUE
	naval_check(isnull(voyage_plan_start(P, null, ann, "europe")) && !P.astern, "a new plan is taken under way, and she goes ahead for it")
	tiller.voyage_plan_order(ann, "Drop the voyage")
	naval_check(!P.voyage_plan && !P.passage, "and dropped from the chart")

	// ---- An island seen from its ocean ----
	world_insets["atlantic"]["gaia"] = list(30, 40, 40, 50)
	shard_group.region = "atlantic"
	new /datum/voyage_plan(P, null, "gaia")
	V = P.voyage_plan
	var/list/gates = V.gates("gaia")
	var/sound = !!gates.len
	for (var/list/G in gates)
		var/turf/edge = G[2]
		var/turf/inner = G[1]
		if (edge.x < 29 || edge.x > 41 || edge.y < 39 || edge.y > 51 || (inner.x >= 30 && inner.x <= 40 && inner.y >= 40 && inner.y <= 50))
			sound = FALSE
	naval_check(sound, "every way in lies just outside its breakers ([gates.len])")
	P.set_speed(VESSEL_SPEED_FULL)
	naval_check(isnull(V.next_leg()), "she makes for the island")
	voyage_sail(P, 6000)
	link = P.body:sea_edge_link()
	naval_check(V.waiting == "edge" && link && link[1] == "gaia", "and stops against its breakers ([tiller.x],[tiller.y], [V.waiting], [json_encode(link)])")
	V.end(null)

	// ---- Shut in ----
	shard_group.region = "northamerica"
	for (var/y = 1 to 60)
		new /obj/structure/probe_rock(locate(64, y, 2))
	naval_check(findtext(voyage_plan_start(P, null, ann, "gaia"), "No clear way") && !P.voyage_plan, "with rocks before the whole edge she is told there is no way")
	for (var/obj/structure/probe_rock/K in world)
		qdel(K)

	// ---- Who holds the helm ----
	P.set_speed(VESSEL_SPEED_SLOW)
	var/datum/sea_passage/route = sea_passage_start(P, null, ann, locate(60, 10, 2))
	ann.forceMove(locate(5, 5, 2))
	route.helm_look_at = 0
	naval_check(route.helm_watch() && !isnull(route.helm_left_at), "with the helm left she holds the line a moment")
	route.helm_look_at = 0
	route.helm_left_at = world.time - 201
	naval_check(!route.helm_watch() && !P.passage, "then leaves it")
	route = sea_passage_start(P, null, ann, locate(60, 10, 2))
	ann.forceMove(get_turf(tiller))
	route.helm_look_at = 0
	route.helm_left_at = world.time - 201
	naval_check(route.helm_watch() && isnull(route.helm_left_at), "somebody back at the helm keeps her on it")
	ann.forceMove(locate(5, 5, 2))
	var/datum/craft_drive/fitted/engine/probe/E = new
	P.drives += E
	naval_check(!route.steers_herself(), "an engine steers nothing in the age of sail")
	map.ordinal_age = 4
	route.helm_look_at = 0
	route.helm_left_at = world.time - 201
	naval_check(route.helm_watch() && P.passage == route, "with a steering engine the helm may be left")

/datum/craft_drive/fitted/engine/probe/New()
	return
/datum/craft_drive/fitted/engine/probe/ready()
	return TRUE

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
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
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
