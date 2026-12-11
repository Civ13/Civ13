// Probe: the compost bin's nitrary actor must stand on the bin's storey.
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

/obj/map_metadata/storey_z_sweep7_probe/New()
	map = src

var/list/sz7_log = list()

/proc/sz7_check(ok, label)
	sz7_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sz7_run()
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
	map = new /obj/map_metadata/storey_z_sweep7_probe
	var/obj/structure/compost/C = new(locate(5, 5, 1))
	var/obj/structure/loft/L = new(locate(5, 5, 1))
	var/mob/living/human/ground = new(locate(6, 6, 1))
	sz7_check(C.nitrary_actor(ground), "same_storey_actor_ok")
	var/mob/living/human/up = new(locate(5, 5, 1))
	up.loft_floor = L
	sz7_check(storey_blocks(up, C), "boards_block")
	sz7_check(!C.nitrary_actor(up), "loft_actor_refused")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sz7_run()
	catch (var/exception/e)
		error = "[e.name] [e.file]:[e.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("failures" = error ? 1 : 0, "error" = error, "log" = sz7_log)), "result.json")
	del(world)
