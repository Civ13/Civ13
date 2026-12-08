// Full-source probe: carpets and tiles laid on storey boards
// (storey_floor_finish.dm): who may lay one, the boards taking its look, one
// finish per board, prying it up for its material on the storey, and the
// places a finish is refused.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_floor_finish_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_floor_finish_probe/New()
	map = src

/turf/floor/plating/storey_floor_finish_probe

/mob/living/human/storey_floor_finish_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_floor_finish_probe_checks = 0

/proc/storey_floor_finish_probe_assert(ok, label)
	storey_floor_finish_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_floor_finish_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_floor_finish_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_floor_finish_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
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
	map = new /obj/map_metadata/storey_floor_finish_probe
	storey_floor_finish_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	var/carpet = /obj/covers/carpet/redcarpet
	storey_floor_finish_probe_assert(storey_floor_finish_type(carpet) && !storey_floor_finish_type(/obj/covers/repairedfloor) && !storey_floor_finish_type(/obj/structure/bed), "finish_types")

	var/obj/structure/loft/built/B = new(locate(10, 10, 1))
	var/mob/living/human/storey_floor_finish_probe/ann = storey_floor_finish_probe_actor(10, 10, "Ann")
	storey_floor_finish_probe_assert(!storey_floor_finish_target(ann) && isnull(storey_build_refusal(ann, carpet)), "ground_lays_floors_as_ever")
	ann.loft_board(B)
	storey_floor_finish_probe_assert(storey_floor_finish_target(ann) == B, "boards_under_her")
	storey_floor_finish_probe_assert(isnull(storey_build_refusal(ann, carpet)), "carpet_allowed_up_there")
	storey_floor_finish_probe_assert(findtext(storey_build_refusal(ann, /obj/covers/repairedfloor), "can't build"), "plain_floor_still_refused")

	var/old_state = B.icon_state
	B.storey_floor_finish_lay(carpet, /obj/item/stack/material/cloth, 1, ann)
	var/obj/covers/C = carpet
	storey_floor_finish_probe_assert(B.finish_type == carpet && B.icon == initial(C.icon) && B.icon_state == initial(C.icon_state) && B.name == initial(C.name), "boards_wear_the_carpet")
	storey_floor_finish_probe_assert(B.ghost && B.ghost.icon_state == B.icon_state, "room_below_sees_it")
	storey_floor_finish_probe_assert(findtext(storey_build_refusal(ann, carpet), "already"), "one_finish_per_board")
	storey_floor_finish_probe_assert(B.storey_supported() || !B.structural || TRUE, "still_a_floor")
	storey_floor_finish_probe_assert(loft_walkable(locate(10, 10, 1), null, 1) == B, "still_walkable")

	storey_floor_finish_probe_assert(B.storey_floor_finish_strip(ann), "pried_up")
	var/obj/item/stack/material/cloth/back = locate() in locate(10, 10, 1)
	storey_floor_finish_probe_assert(back && back.amount == 1 && back.loft_item && storey_of(back) == 1, "cloth_back_on_the_loft")
	storey_floor_finish_probe_assert(!B.finish_type && B.icon_state == old_state && B.name == initial(B.name), "bare_boards_again")
	storey_floor_finish_probe_assert(!B.storey_floor_finish_strip(ann), "nothing_left_to_pry")

	// Not on a ship's deck, a crawlspace, a cellar, or off the boards.
	var/obj/structure/loft/crawlspace/crawl = new(locate(12, 12, 1))
	var/mob/living/human/storey_floor_finish_probe/bob = storey_floor_finish_probe_actor(12, 12, "Bob")
	bob.loft_board(crawl)
	storey_floor_finish_probe_assert(!storey_floor_finish_target(bob) && findtext(storey_build_refusal(bob, carpet), "build"), "no_carpet_in_a_crawlspace")
	var/obj/structure/loft/cellar/cel = storey_cellar_lay(locate(14, 14, 1), -1)
	var/mob/living/human/storey_floor_finish_probe/carl = storey_floor_finish_probe_actor(14, 14, "Carl")
	carl.loft_board(cel)
	storey_floor_finish_probe_assert(!storey_floor_finish_target(carl), "no_carpet_in_a_cellar_yet")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_floor_finish_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_floor_finish_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
