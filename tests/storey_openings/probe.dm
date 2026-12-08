// Native probe: z-level openings (holes, open sky, ladder tops, dug pits) take
// only what is on their own storey (storey_spared_opening, open_space.dm).
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 2
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_openings_probe/New()
	map = src

var/list/storey_openings_probe_log = list()
var/storey_openings_probe_failures = 0

/proc/storey_openings_probe_check(ok, label)
	storey_openings_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_openings_probe_failures++

/proc/storey_openings_probe_run()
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
	map = new /obj/map_metadata/storey_openings_probe

	// No lofts: nothing is spared.
	var/obj/item/stack/rods/R0 = new(locate(1, 1, 2))
	storey_openings_probe_check(!storey_spared_opening(R0), "no_lofts_no_change")

	// A hole in the floor at (5,5,2) with a loft over it.
	new /turf/floor/broken_floor(locate(5, 5, 2))
	var/obj/structure/loft/L = new(locate(4, 5, 2))
	new /obj/structure/loft(locate(5, 5, 2))
	var/mob/living/human/H = new(locate(4, 5, 2))
	H.loft_floor = L
	H.forceMove(locate(5, 5, 2))
	storey_openings_probe_check(H.z == 2, "loft_walker_does_not_fall_through_hole")

	// Something on the loft pushed over a ladder top stays up there.
	var/obj/structure/multiz/ladder/ww2/top = new(locate(8, 5, 2))
	top.istop = TRUE
	top.ladder_id = "storey_openings_probe"
	var/obj/structure/multiz/ladder/ww2/bottom = new(locate(8, 5, 1))
	bottom.istop = FALSE
	bottom.ladder_id = "storey_openings_probe"
	new /obj/structure/loft(locate(7, 5, 2))
	new /obj/structure/loft(locate(8, 5, 2))
	var/obj/item/weapon/key/K = new(locate(7, 5, 2))
	K.w_class = ITEM_SIZE_TINY
	K.loft_item_put_up(1)
	K.forceMove(locate(8, 5, 2))
	storey_openings_probe_check(K.z == 2, "loft_item_does_not_fall_down_ladder")
	var/obj/item/weapon/key/K2 = new(locate(9, 5, 2))
	K2.w_class = ITEM_SIZE_TINY
	K2.forceMove(locate(8, 5, 2))
	storey_openings_probe_check(K2.z == 1, "room_item_still_falls_down_ladder")

	// A dug pit: the loft over it, and a cellar pit under the room floor.
	storey_openings_probe_check(storey_spared_opening(H, 0) && !storey_spared_opening(H, 1), "pit_storey_rule")
	var/mob/living/human/G = new(locate(12, 12, 2))
	storey_openings_probe_check(!storey_spared_opening(G, 0) && storey_spared_opening(G, -1), "room_spared_by_cellar_pit")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_openings_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		storey_openings_probe_failures++
	world.log << jointext(storey_openings_probe_log, "\n")
	text2file(json_encode(list("failures" = storey_openings_probe_failures, "log" = storey_openings_probe_log, "runtime_error" = error)), "result.json")
	del(world)
