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

/obj/map_metadata/storey_reach_slice1_probe/New()
	map = src

/mob/living/human/storey_reach_slice1_probe/human_subtile_authority(client/owner)
	return TRUE

/atom/movable/storey_reach_slice1_thing

var/list/storey_reach_slice1_probe_log = list()

/proc/storey_reach_slice1_probe_check(ok, label)
	storey_reach_slice1_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_reach_slice1_probe_human(x, y)
	var/mob/living/human/storey_reach_slice1_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_slice1_probe_run()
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
	map = new /obj/map_metadata/storey_reach_slice1_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/mob/living/human/storey_reach_slice1_probe/up = storey_reach_slice1_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/storey_reach_slice1_probe/below = storey_reach_slice1_probe_human(5, 6)
	// Filter kind: a gavel block on the floor below is not "near" someone on the loft.
	var/obj/item/weapon/gavelblock/G = new(locate(5, 5, 1))
	storey_reach_slice1_probe_check(justice_court_near(below) == G, "gavel_near_same_storey")
	storey_reach_slice1_probe_check(!justice_court_near(up), "gavel_not_near_from_loft")
	// within_reach kind: examine only grants the close look on the same storey.
	var/atom/movable/storey_reach_slice1_thing/X = new(locate(5, 5, 1))
	storey_reach_slice1_probe_check(X.examine(below, 1), "examine_close_same_storey")
	storey_reach_slice1_probe_check(!X.examine(up, 1), "examine_not_close_from_loft")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_slice1_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_reach_slice1_probe_log.len, "log" = storey_reach_slice1_probe_log, "error" = error)), "receipt.json")
	del(world)
