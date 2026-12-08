// Native probe: two lofts stacked over the same tile. The figure of someone
// on the second storey is hidden from the room under that storey's boards,
// even where no first loft lies between (loft_tread seen_by and
// loft_near_open_edge, code/modules/multiz/loft_storeys.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_stacked/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sst_probe/New()
	return
/mob/living/human/sst_fixture/New()
	return
/mob/living/human/sst_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/sst_fixture/update_icons()
	return
/mob/living/human/sst_fixture/regenerate_icons()
	return
var/sst_failures = 0
var/sst_runtime_error = FALSE
/proc/sst_check(condition, label)
	if (!condition)
		sst_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sst_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/sst_probe
		sst_checks()
	catch(var/exception/e)
		sst_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sst_failures, "runtime_error" = sst_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sst_human(x, y)
	var/mob/living/human/sst_fixture/H = new
	H.loc = locate(x, y, 1)
	return H

/proc/sst_tread(mob/living/human/walker)
	var/obj/effect/loft_tread/T = new
	T.loc = walker.loc
	T.walker = walker
	T.at_edge = loft_near_open_edge(T.loc, storey_of(walker))
	return T

/proc/sst_checks()
	// A first loft at (3..5,3), its walker at its open edge, seen from the open room.
	for (var/x = 3 to 5)
		new /obj/structure/loft(locate(x, 3, 1))
	var/mob/living/human/w1 = sst_human(4, 3)
	w1.loft_floor = loft_at(locate(4, 3, 1), 1)
	var/obj/effect/loft_tread/t1 = sst_tread(w1)
	sst_check(t1.seen_by(sst_human(4, 5)), "first_loft_edge_seen")
	sst_check(!t1.seen_by(sst_human(4, 3)), "first_loft_hidden_from_under")

	// A second-storey gallery over an open hall: (10..14,10) on storey 2, no first loft under it.
	for (var/x = 10 to 14)
		var/obj/structure/loft/L = new(locate(x, 10, 1))
		L.storey = 2
		L.hide_level = storey_hide_level(2)
		L.invisibility = L.hide_level
	var/mob/living/human/w2 = sst_human(12, 10)
	w2.loft_floor = loft_at(locate(12, 10, 1), 2)
	var/obj/effect/loft_tread/t2 = sst_tread(w2)
	sst_check(!t2.seen_by(sst_human(12, 10)), "second_storey_hidden_from_under_its_boards")
	sst_check(t2.seen_by(sst_human(12, 12)), "second_storey_edge_seen_from_open_hall")

	// A first loft laid under and around the whole gallery: its edge is closed to the room.
	for (var/x = 8 to 16)
		for (var/y = 8 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	sst_check(!loft_near_open_edge(locate(12, 10, 1), 2), "first_loft_closes_second_storey_edge")
	sst_check(loft_near_open_edge(locate(8, 8, 1)), "first_loft_edge_unchanged")
