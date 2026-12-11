// Sweep 4 probe: a power point does not serve a machine through a solid storey floor.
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

/obj/map_metadata/sz4_probe/New()
	map = src

/mob/living/human/sz4_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/sz4_probe/cuffed/restrained()
	return TRUE

/obj/structure/power_point/sz4_probe/in_service()
	return TRUE

var/list/sz4_log = list()
var/sz4_failed = 0

/proc/sz4_check(ok, label)
	sz4_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		sz4_failed++

/proc/sz4_run()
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
	map = new /obj/map_metadata/sz4_probe
	new /obj/structure/loft(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/obj/structure/power_point/sz4_probe/P = new(locate(5, 5, 1))
	P.powersource = new /obj/structure/cable(locate(5, 5, 1))
	var/obj/structure/S = new /obj/structure(locate(6, 5, 1))
	S.power_point = P
	S.storey_fitting = 0
	P.storey_fitting = 0
	sz4_check(P.power_point_serves(S), "same_storey_served")
	P.storey_fitting = 1
	sz4_check(!P.power_point_serves(S), "loft_point_does_not_serve_machine_below_boards")
	sz4_check(storey_blocks(P, S), "boards_block")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			sz4_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		if (!error && sz4_failed)
			error = "[sz4_failed] checks failed"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = sz4_log.len, "log" = sz4_log, "error" = error)), "receipt.json")
		del(world)
