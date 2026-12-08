// Slice 30 probe: wiremod radio/speaker lookups ignore things on another storey.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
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

var/list/slice30_log = list()

/proc/slice30_check(ok, label)
	slice30_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/slice30_run()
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
	new /obj/structure/loft(locate(5, 5, 1))
	var/obj/structure/loft/L = loft_at(locate(5, 5, 1), 1)
	var/obj/item/shell = new /obj/item/weapon/paper(locate(5, 5, 1))
	var/obj/item/weapon/radio/R = new(locate(5, 5, 1))
	R.receiver_on = TRUE
	R.loft_item = TRUE
	R.invisibility = L.hide_level
	slice30_check(storey_of(R) != storey_of(shell), "setup_radio_upstairs")
	slice30_check(!wiremod_nearby_radio(shell, FALSE, null), "radio_upstairs_not_used")
	var/mob/living/human/H = new(locate(5, 5, 1))
	H.loft_floor = L
	H.invisibility = L.hide_level
	slice30_check(!H.loft_floor || wiremod_speaker_probe(shell) != H, "speaker_upstairs_not_used")

/proc/wiremod_speaker_probe(atom/shell)
	var/turf/here = get_turf(shell)
	for(var/mob/living/human/person in range(1, here))
		if(storey_out_of_reach(shell, person))
			continue
		return person

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			slice30_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("log" = slice30_log, "error" = error)), "receipt.json")
		del(world)
