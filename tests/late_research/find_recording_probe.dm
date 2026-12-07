// Native Record a Find regression: real reading waits with a reliably lit fixture.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0

/world/OpenPort(port)
	return port == "none" ? ..() : FALSE

/obj/map_metadata/find_recording_probe
	recipe_books = TRUE
	book_research = TRUE

/obj/map_metadata/find_recording_probe/New()
	return

/mob/living/human/find_recording_probe/reading_light_problem()
	return null

var/find_probe_checks = 0
var/find_probe_failures = 0
var/find_probe_runtime_error = FALSE

/proc/find_probe_check(condition, label)
	find_probe_checks++
	if (!condition)
		find_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	find_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/find_recording_probe
		map.persistence = TRUE
		find_probe_cases()
	catch(var/exception/e)
		find_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = find_probe_checks, "failures" = find_probe_failures, "runtime_error" = find_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/find_probe_cases()
	var/mob/living/human/find_recording_probe/H = new(locate(4, 4, 1))
	var/obj/item/stack/ore/copper/ore = new(locate(4, 5, 1))
	var/obj/item/weapon/paper/P = new(H.loc)
	var/obj/item/weapon/pen/pencil/pen = new(H.loc)
	sleep(2)
	find_probe_check(map.book_research_enabled() && find_targets(H).len == 1, "one valid observation without a picker")
	find_probe_check(H.put_in_active_hand(P) && H.put_in_inactive_hand(pen), "page active and pencil in the other hand")
	var/list/drop_state = list(FALSE, FALSE)
	spawn(2)
		drop_state[1] = !H.may_do_after
		drop_state[2] = H.drop_from_inventory(pen)
	var/interrupted = H.record_a_find(P)
	find_probe_check(drop_state[1] && drop_state[2] && H.get_active_hand() == P && !H.held_writing_pen(), "only the pencil was dropped after the reading wait began")
	find_probe_check(!interrupted && !P.find_kind && !P.find_discipline, "losing the pencil leaves the page blank")

	if (P.find_kind)
		H.drop_from_inventory(P)
		P = new(H.loc)
		H.put_in_active_hand(P)
	find_probe_check(H.put_in_inactive_hand(pen), "pencil back in the other hand for retry")
	find_probe_check(H.record_a_find(P) && P.find_kind == "[ore.type]" && P.find_discipline == "natural_science", "an ordinary retry records the copper ore")
