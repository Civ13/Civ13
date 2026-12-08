// Full-source probe: storey filters in slice 26 (painting loom, party freight crates).
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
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

/obj/map_metadata/reach26_probe/New()
	map = src

var/list/reach26_log = list()

/proc/reach26_check(ok, label)
	reach26_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/reach26_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	movementMachine = new
	map = new /obj/map_metadata/reach26_probe
	for (var/x = 5, x <= 8, x++)
		for (var/y = 5, y <= 8, y++)
			new /obj/structure/loft(locate(x, y, 1))
	var/mob/living/human/H = new(locate(6, 6, 1))
	H.stat = CONSCIOUS
	// A loom up on the loft, a woven canvas in the hands of someone below.
	var/obj/structure/loom/L = new(locate(7, 6, 1))
	L.storey_fitting = 1
	var/obj/item/canvas/woven/C = new(H)
	reach26_check(storey_out_of_reach(H, L), "loom_is_upstairs")
	reach26_check(!painting_can_reach(H, C), "no_weaving_at_loft_loom_from_below")
	L.storey_fitting = 0
	reach26_check(painting_can_reach(H, C), "weaving_at_same_storey_loom")
	// A freight post below, a crate on the loft beside it.
	var/obj/structure/S = new /obj/structure(locate(6, 7, 1))
	var/obj/structure/closet/crate/K = new(locate(7, 7, 1))
	K.storey_fitting = 1
	reach26_check(!(K in party_freight_crates(S)), "loft_crate_not_shipped")
	K.storey_fitting = 0
	reach26_check(K in party_freight_crates(S), "same_storey_crate_shipped")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			reach26_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = reach26_log.len, "log" = reach26_log, "error" = error)), "receipt.json")
		del(world)
