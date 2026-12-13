// Full-source probe: trapdoors hidden under rugs and furniture
// (trapdoor_covers.dm). A rug or heavy furniture over a shut trapdoor hides
// it; Search the Floor finds it; from above the cover must come off first;
// from below a rug slides off and drops through while heavy furniture holds
// it shut; a castle drop trapdoor drops its rug with it.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 2
	fps = 20
	turf = /turf/floor/plating/hidden_trapdoors_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/hidden_trapdoors_probe/New()
	map = src

/turf/floor/plating/hidden_trapdoors_probe

var/hidden_trapdoors_probe_checks = 0
var/hidden_trapdoors_runtime = null

/world/Error(exception/e)
	if (!hidden_trapdoors_runtime)
		hidden_trapdoors_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/hidden_trapdoors_assert(ok, label)
	hidden_trapdoors_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/hidden_trapdoors_actor(tx, ty, tz, name)
	var/mob/living/human/H = new(locate(tx, ty, tz))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.hand = 0
	H.a_intent = I_HELP
	return H

/proc/hidden_trapdoors_probe_run()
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
	map = new /obj/map_metadata/hidden_trapdoors_probe

	// Two openings in the upper level, one over a ladder, one over a pit drop.
	var/turf/well = locate(5, 5, 2)
	var/turf/drop = locate(9, 5, 2)
	new /turf/sky/building(well)
	new /turf/sky/building(drop)
	well = locate(5, 5, 2)
	drop = locate(9, 5, 2)
	var/obj/structure/multiz/ladder/up/placed/bottom = new(locate(5, 5, 1))
	var/obj/structure/multiz/ladder/placed/top = new(well)
	bottom.target = top
	top.target = bottom
	var/mob/living/human/above = hidden_trapdoors_actor(4, 5, 2, "Above")
	var/mob/living/human/below = hidden_trapdoors_actor(4, 5, 1, "Below")
	// Out of sight below while the rug goes down.
	var/mob/living/human/stranger = hidden_trapdoors_actor(10, 10, 1, "Stranger")

	var/obj/structure/simple_door/key_door/anyone/trapdoor/TD = new(well)
	TD.inner_dir = 0
	sleep(2)
	hidden_trapdoors_assert(!TD.cover_hidden && TD.alpha == 255, "bare_trapdoor_shows")

	// A pelt rug over it hides it.
	var/obj/structure/pelt_rug/rug = new(well)
	hidden_trapdoors_assert(TD.cover_hidden && TD.alpha == 0 && TD.mouse_opacity == 0, "rug_hides")
	hidden_trapdoors_assert(trapdoor_cover_of(TD) == rug, "rug_is_the_cover")
	hidden_trapdoors_assert(!edge_open_air(well), "hidden_is_still_floor")
	hidden_trapdoors_assert(trapdoor_cover_knows(TD, above) && !trapdoor_cover_hidden_from(TD, above), "witness_knows")
	stranger.forceMove(locate(6, 6, 2))
	hidden_trapdoors_assert(trapdoor_cover_hidden_from(TD, stranger), "stranger_does_not_know")

	// Walking across it never gives it away.
	stranger.forceMove(well)
	hidden_trapdoors_assert(TD.cover_hidden && stranger.z == 2, "walked_over_still_hidden")
	stranger.forceMove(locate(6, 6, 2))
	hidden_trapdoors_assert(TD.cover_hidden, "stepped_off_still_hidden")

	// Look Around lists no way out through it.
	var/list/exits = room_description_exits(list(locate(4, 5, 2)))
	var/listed = FALSE
	for (var/key in exits)
		var/list/entry = exits[key]
		if (entry[2] == well)
			listed = TRUE
	hidden_trapdoors_assert(!listed, "no_exit_while_hidden")

	// Searching the floor beside it: hollow at once, found after a while.
	var/list/around = trapdoor_cover_hidden_around(stranger)
	hidden_trapdoors_assert(around.len == 1 && around[1] == TD, "search_hears_hollow")
	stranger.search_the_floor()
	hidden_trapdoors_assert(trapdoor_cover_knows(TD, stranger) && !trapdoor_cover_hidden_from(TD, stranger), "search_finds")
	hidden_trapdoors_assert(TD.cover_hidden, "found_stays_hidden_for_others")
	var/list/far = trapdoor_cover_hidden_around(above)
	hidden_trapdoors_assert(far.len == 1, "beside_hears_it")
	var/mob/living/human/distant = hidden_trapdoors_actor(1, 1, 2, "Distant")
	far = trapdoor_cover_hidden_around(distant)
	hidden_trapdoors_assert(!far.len, "far_hears_nothing")

	// From above the rug must come off first; from below it can be pushed.
	hidden_trapdoors_assert(!TD.canOpen(above), "rug_blocks_from_above")
	hidden_trapdoors_assert(TD.canOpen(below), "rug_pushes_from_below")
	TD.Open()
	sleep(12)
	hidden_trapdoors_assert(TD.state && QDELETED(rug), "rug_slides_off")
	// Loose now: it drops through, or lies on the ladder top in the opening.
	hidden_trapdoors_assert((locate(/obj/item/stack/material/pelt) in locate(5, 5, 1)) || (locate(/obj/item/stack/material/pelt) in well), "rug_comes_off_loose")
	hidden_trapdoors_assert(!TD.cover_hidden && TD.alpha == 255 && TD.mouse_opacity == initial(TD.mouse_opacity), "open_shows")
	TD.Close()
	sleep(12)
	hidden_trapdoors_assert(!TD.state && !TD.cover_hidden, "shut_bare_shows")

	// Heavy furniture moved onto it hides it and holds it shut from both sides.
	var/obj/structure/closet/crate/crate = new(locate(6, 5, 2))
	crate.forceMove(well)
	hidden_trapdoors_assert(TD.cover_hidden && trapdoor_heavy_cover(TD) == crate, "crate_hides")
	hidden_trapdoors_assert(!TD.canOpen(below) && !TD.canOpen(above), "crate_holds_shut")
	crate.forceMove(locate(6, 5, 2))
	hidden_trapdoors_assert(!TD.cover_hidden && TD.alpha == 255 && TD.canOpen(above), "crate_moved_off_shows")

	// A chair is not heavy enough to hide it.
	var/obj/structure/bed/chair/chair = new(locate(6, 5, 2))
	chair.forceMove(well)
	hidden_trapdoors_assert(!TD.cover_hidden, "chair_does_not_hide")
	chair.forceMove(locate(6, 5, 2))

	// Taking the rug up shows it again.
	var/obj/structure/pelt_rug/rug2 = new(well)
	hidden_trapdoors_assert(TD.cover_hidden, "second_rug_hides")
	qdel(rug2)
	hidden_trapdoors_assert(!TD.cover_hidden && TD.alpha == 255, "rug_taken_up_shows")

	// A castle drop trapdoor over open air: hidden under a rug, the rug drops with it.
	var/obj/structure/castle_trapdoor/C = new(drop)
	var/obj/structure/pelt_rug/wolf/trap_rug = new(drop)
	hidden_trapdoors_assert(C.cover_hidden && C.alpha == 0, "castle_rug_hides")
	C.drop()
	hidden_trapdoors_assert(QDELETED(trap_rug) && C.open && !C.cover_hidden && C.alpha == 255, "castle_drop_shows")
	hidden_trapdoors_assert(locate(/obj/item/stack/material/pelt) in locate(9, 5, 1), "castle_rug_drops")
	C.shut()
	hidden_trapdoors_assert(!C.cover_hidden, "castle_shut_bare")

/world/New()
	OpenPort("none")
	var/error = null
	try
		hidden_trapdoors_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && hidden_trapdoors_runtime)
		error = hidden_trapdoors_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = hidden_trapdoors_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
