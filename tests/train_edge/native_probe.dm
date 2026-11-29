// Headless train edge crossing probe (train_edge_crossing.dm). Test-only:
// native_probe.py appends it to a temporary copy of civ13.dme. In one world it
// lays a line to the east edge, drives nothing but stands a locomotive with a
// rider and a crate there, captures the train the way a departure does, makes
// the driver's real travel payload, takes the train off the rails, then
// arrives that payload as if from the land beyond the west edge and as a
// crossing turned back. No transfer agent or second world is involved.
var/global/datum/train_edge_probe/train_edge_probe = new

/datum/train_edge_probe
	var/list/checks = list()
	var/phase = "startup"
	var/started_tod = 0

/datum/train_edge_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/train_edge_probe/proc/mark(name)
	phase = name

/datum/train_edge_probe/proc/pass(name, list/details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/train_edge_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/train_edge_probe/proc/wait_for(datum/target, proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(target, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/train_edge_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/train_edge_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

// Bare dirt over a box, emptied of everything but lighting.
/datum/train_edge_probe/proc/clear_box(x1, y1, x2, y2, z)
	for (var/x = x1 to x2)
		for (var/y = y1 to y2)
			var/turf/T = locate(x, y, z)
			if (!T)
				continue
			for (var/atom/movable/A in T)
				if (!istype(A, /atom/movable/lighting_overlay) && !isobserver(A))
					qdel(A)
			T.ChangeTurf(/turf/floor/dirt)

/datum/train_edge_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for(src, "scheduler_ready", 9000, "Scheduler/ticker never became ready")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for(src, "game_playing", 3000, "Round did not reach PLAYING")
		var/z = map.edge_crossing_z
		var/X = world.maxx
		var/y0 = 20
		clear_box(X - 13, y0 - 3, X, y0 + 3, z)
		clear_box(1, y0 - 3, 14, y0 + 3, z)
		// Both side edges lead on to a land "beta"; the probe plays both ends.
		map.edge_crossings = list("east" = "beta", "west" = "beta")
		region_edge_spans = list()
		for (var/x = X - 11 to X)
			track_make_rail(locate(x, y0, z), EAST, FALSE)
		for (var/x = 1 to 12)
			track_make_rail(locate(x, y0, z), EAST, FALSE)

		mark("route")
		var/turf/edge = locate(X, y0, z)
		var/obj/structure/trains/locomotive/L = new(edge)
		L.dir = EAST
		var/obj/structure/closet/crate/C = new(edge)
		var/obj/item/weapon/crowbar/bar = new(C)
		C.update_capacity(length(C.contents))
		var/mob/living/human/H = new(edge)
		H.real_name = "Probe Driver"
		H.name = H.real_name
		H.persistence_owner_ckey = "trainedgeprobe"
		var/list/route = train_edge_route(edge, EAST)
		require(islist(route) && route[1] == "east" && route[2] == "beta", "no route at the east edge: [json_encode(route)]")
		require(!train_edge_route(locate(X - 1, y0, z), EAST), "a route short of the edge")
		require(!train_edge_route(edge, WEST), "a route heading inland")
		pass("route", list("fraction" = route[3]))

		mark("approach")
		var/list/line = rail_approach_line(locate(X - 8, y0, z), EAST, 30)
		require(islist(line) && line[1] == edge && line[2] == 8, "look down the line: [json_encode(line)]")
		require(!rail_approach_line(locate(X - 8, y0, z), EAST, 5), "a border beyond range was seen")
		require(!rail_approach_line(locate(X - 8, y0 + 2, z), EAST, 30), "a border seen with no track")
		require(islist(train_edge_route(line[1], EAST)), "no route at the end of the line")
		L.rail_approach_watch(L, 4)
		require(!L.rail_approach || (L.rail_approach["id"] == "beta" && L.rail_approach["tiles"] == 0), "reckoning [json_encode(L.rail_approach)]")
		L.rail_approach = null
		L.rail_approach_told = null
		L.rail_approach_riders = null
		edge_approach_lands = null
		pass("approach")

		mark("railheads")
		var/list/heads = train_edge_railheads()
		var/east = 0
		var/west = 0
		for (var/list/E in heads)
			if (E[1] == "east" && E[2] == "beta" && E[4] >= 12)
				east++
			if (E[1] == "west" && E[2] == "beta" && E[4] >= 12)
				west++
		require(east == 1 && west == 1, "railheads [json_encode(heads)]")
		var/list/clean = train_edge_clean_railheads(json_decode(json_encode(heads)))
		require(clean.len == heads.len, "railheads did not survive the wire")
		pass("railheads", list("count" = heads.len))

		mark("record")
		var/list/capture = train_transfer_capture(L, "ckey:trainedgeprobe", "alpha", "beta", "edge", null, list())
		require(!capture["error"], "capture: [capture["error"]]")
		var/list/M = capture["manifest"]
		var/list/seats = capture["riders"]
		require(seats.len == 1 && seats[1][1] == H, "riders [seats.len]")
		var/list/record = list("manifest" = M, "from" = list(list(L.x, L.y, L.z)), "heading" = L.dir, "edge" = list("east", route[3], "beta"))
		require(train_edge_record_ok(record), "record refused")
		pass("record", list("segments" = length(M["segments"]), "entities" = length(M["entities"])))

		mark("payload")
		var/items = H.region_travel_items()
		require(islist(items), "items: [items]")
		var/payload = H.region_travel_payload(items, null, null, list("rail_trip" = M["journey"], "rail_seat" = list(seats[1][2], seats[1][3]), "train" = record))
		var/list/P = region_travel_decode(payload)
		require(islist(P) && islist(P["train"]) && P["rail_trip"] == M["journey"], "payload did not decode")
		// As the land "beta" would send it.
		P["from"] = "beta"
		payload = json_encode(P)
		pass("payload", list("bytes" = length(payload)))

		mark("arrival")
		train_edge_strip(capture)
		require(QDELETED(L) && QDELETED(C) && QDELETED(bar), "the train stayed on the rails")
		qdel(H)
		region_travel_arrive(list(payload), TRUE, locate(10, 10, z))
		var/obj/structure/trains/head = train_edge_train(M["journey"])
		require(istype(head, /obj/structure/trains/locomotive) && head.dir == EAST && head.y == y0 && head.x == 2, "arrived train [head ? "[head.x],[head.y] dir [head.dir]" : "missing"]")
		var/obj/structure/closet/crate/crate = locate() in head.loc
		require(crate && (locate(/obj/item/weapon/crowbar) in crate), "the crate or its crowbar did not arrive")
		var/mob/living/human/rider = null
		for (var/mob/living/human/R in head.loc)
			if (R.real_name == "Probe Driver")
				rider = R
		require(rider && rider.persistence_owner_ckey == "trainedgeprobe", "the driver did not arrive aboard")
		pass("arrival", list("at" = "[head.x],[head.y]"))

		mark("turned_back")
		// The same trip refused at the far side: the train stands where it left.
		var/list/back = json_decode(payload)
		back["rail_trip"] = md5("turned back")
		back["train"]["manifest"]["journey"] = back["rail_trip"]
		back["owner"] = "trainedgeprobe2"
		back["name"] = "Probe Guard"
		region_travel_arrive(list(json_encode(back)), FALSE, locate(10, 10, z))
		var/obj/structure/trains/again = train_edge_train(back["rail_trip"])
		require(istype(again) && again.loc == edge && again.dir == EAST, "turned back train [again ? "[again.x],[again.y]" : "missing"]")
		pass("turned_back")
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: train edge probe: [failure]" : "PASS: train edge probe")
	sleep(5)
	del(world)
