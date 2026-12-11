// Sweep 6 probe: telegraph operator and lever frame wiring stop at a solid storey floor.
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

/obj/map_metadata/sr9_probe/New()
	map = src

var/list/sr9_probe_log = list()

/proc/sr9_probe_check(ok, label)
	sr9_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr9_probe_run()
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
	map = new /obj/map_metadata/sr9_probe
	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(5, 6, 1))
	new /obj/structure/loft(locate(5, 7, 1))
	var/obj/structure/train_lever_frame/F = new(locate(5, 6, 1))
	var/obj/structure/train_token_instrument/A = new(locate(5, 7, 1))
	var/obj/structure/train_token_instrument/B = new(locate(5, 5, 1))
	sr9_probe_check(!storey_blocks(A, F), "same_storey_connected")
	B.storey_fitting = L1.storey
	sr9_probe_check(storey_blocks(B, F), "loft_blocks_frame")
	sr9_probe_check(findtext(A.pair_with(B), "too far"), "token_pair_refused_across_floor")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr9_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr9_probe_log.len, "log" = sr9_probe_log, "error" = error)), "receipt.json")
	del(world)
