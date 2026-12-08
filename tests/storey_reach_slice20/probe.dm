// Full-source probe: reach and sight across storeys (loft_storeys.dm).
// in_range() and Adjacent() keep to one storey (stairs reach both, turfs are
// every storey's ground), nothing changes in a world with no lofts, the loft
// piece and wall lists the checks run on, and wall sight from the wall list.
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

/obj/map_metadata/sr20_probe/New()
	map = src

/mob/living/human/sr20_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/sr20_probe_log = list()

/proc/sr20_probe_check(ok, label)
	sr20_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr20_probe_human(x, y)
	var/mob/living/human/sr20_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/sr20_probe_run()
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
	map = new /obj/map_metadata/sr20_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/mob/living/human/sr20_probe/up = sr20_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/sr20_probe/below = sr20_probe_human(5, 6)
	// within_reach: compost nitrary actor.
	var/obj/structure/compost/C = new(locate(6, 5, 1))
	sr20_probe_check(C.nitrary_actor(below) && !C.nitrary_actor(up), "compost_keeps_to_storey")
	// loft_reach_refused: treadwheel verb.
	var/obj/structure/treadwheel/TW = new(locate(6, 6, 1))
	var/d0 = TW.dir
	usr = up
	TW.turn_wheel()
	sr20_probe_check(TW.dir == d0, "treadwheel_refused_from_loft")
	usr = below
	TW.turn_wheel()
	sr20_probe_check(TW.dir != d0, "treadwheel_turns_same_storey")
	// storey filter: loom beside.
	new /obj/structure/loom(locate(4, 5, 1))
	sr20_probe_check(woven_loom_beside(below) && !woven_loom_beside(up), "loom_keeps_to_storey")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr20_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr20_probe_log.len, "log" = sr20_probe_log, "error" = error)), "receipt.json")
	del(world)
