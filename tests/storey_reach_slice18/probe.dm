// Slice 18 storey reach probe.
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

/obj/map_metadata/slice18_probe/New()
	map = src

/mob/living/human/slice18_probe/human_subtile_authority(client/owner)

var/list/slice18_probe_log = list()

/proc/slice18_probe_check(ok, label)
	slice18_probe_log += "[ok ? "ok" : "FAILED"] [label]"

/proc/slice18_probe_human(x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.stat = CONSCIOUS
	return H

/proc/slice18_probe_run()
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
	map = new /obj/map_metadata/slice18_probe
	for (var/x = 8 to 12)
		new /obj/structure/loft(locate(x, 10, 1))
	var/mob/living/human/up = slice18_probe_human(9, 10)
	var/obj/structure/loft/L = loft_at(locate(9, 10, 1), 1)
	up.loft_floor = L
	up.invisibility = L.hide_level
	var/mob/living/human/down = slice18_probe_human(10, 10)
	// Area filter: feast guests.
	var/obj/structure/feast_mat/M = new(locate(10, 10, 1))
	var/list/G = M.guests()
	slice18_probe_check((down in G), "feast_ground_guest")
	slice18_probe_check(!(up in G), "feast_skips_loft")
	// within_reach: camera configure.
	var/obj/item/tv_camera/C = new(locate(10, 10, 1))
	slice18_probe_check(C.can_configure(down), "camera_ground_reach")
	slice18_probe_check(!C.can_configure(up), "camera_loft_refused")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			slice18_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = slice18_probe_log.len, "log" = slice18_probe_log, "error" = error)), "receipt.json")
		del(world)
