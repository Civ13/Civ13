// Probe: the police terminal hands in only suspects on the user's storey.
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

/obj/map_metadata/storey_reach_slice11_probe/New()
	map = src

var/list/sr11_log = list()

/proc/sr11_check(ok, label)
	sr11_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr11_run()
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
	map = new /obj/map_metadata/storey_reach_slice11_probe
	var/obj/structure/loft/L = new(locate(5, 5, 1))
	var/mob/living/human/cop = new(locate(5, 6, 1))
	var/mob/living/human/up = new(locate(5, 5, 1))
	up.loft_floor = L
	var/mob/living/human/near = new(locate(6, 6, 1))
	var/list/got = warrant_suspects_near(cop)
	sr11_check((near in got) && (cop in got), "same_storey_suspect_counted")
	sr11_check(!(up in got), "loft_suspect_not_handed_in")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr11_run()
	catch (var/exception/e)
		error = "[e.name] [e.file]:[e.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr11_log.len, "log" = sr11_log, "error" = error)), "receipt.json")
	text2file(json_encode(list("failures" = error ? 1 : 0, "error" = error, "log" = sr11_log)), "result.json")
	del(world)
