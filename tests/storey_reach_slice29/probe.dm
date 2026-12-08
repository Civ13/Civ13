// Probe: closet verbs (closet_storage.dm) refuse a person on another storey.
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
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

/obj/map_metadata/storey_reach_slice29_probe/New()
	map = src

var/list/slice29_log = list()

/proc/slice29_check(ok, label)
	slice29_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/slice29_run()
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
	map = new /obj/map_metadata/storey_reach_slice29_probe
	for (var/x = 5 to 8)
		new /obj/structure/loft(locate(x, 5, 1))
	var/mob/living/human/H = new(locate(6, 5, 1))
	H.stat = CONSCIOUS
	var/obj/structure/loft/L = loft_at(locate(6, 5, 1), 1)
	H.loft_floor = L
	H.invisibility = L.hide_level
	var/obj/structure/closet/C = new(locate(7, 5, 1))
	C.opened = TRUE
	C.item_window = TRUE
	var/obj/item/weapon/W = new /obj/item/weapon(locate(7, 5, 1))
	usr = H
	C.closet_gather()
	slice29_check(W.loc != C, "loft_person_cannot_gather_into_closet_below")
	H.loft_floor = null
	H.invisibility = 0
	C.closet_gather()
	slice29_check(W.loc == C, "same_storey_person_gathers")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			slice29_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = slice29_log.len, "log" = slice29_log, "error" = error)), "receipt.json")
		del(world)
