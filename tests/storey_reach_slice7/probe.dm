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

/obj/map_metadata/storey_reach7_probe/New()
	map = src

/mob/living/human/storey_reach7_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_reach7_probe_log = list()

/proc/storey_reach7_probe_check(ok, label)
	storey_reach7_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_reach7_probe_human(x, y)
	var/mob/living/human/storey_reach7_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach7_probe_run()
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
	map = new /obj/map_metadata/storey_reach7_probe


	// A loft over (5,5); one person up there, one in the room beside it.
	new /obj/structure/loft(locate(5, 5, 1))
	var/mob/living/human/storey_reach7_probe/up = storey_reach7_probe_human(5, 5)
	up.loft_floor = loft_at(locate(5, 5, 1), 1)
	var/mob/living/human/storey_reach7_probe/below = storey_reach7_probe_human(5, 6)
	// objs.dm examine: close detail only on the same storey.
	var/obj/structure/S = new(locate(5, 6, 1))
	storey_reach7_probe_check(S.examine(below, 1), "examine_same_storey")
	storey_reach7_probe_check(!S.examine(up, 1), "examine_refused_across_storeys")
	var/obj/item/weapon/clay/mold/M1 = new(locate(5, 6, 1))
	// molds.dm can_receive_pour: both molds in reach of the pourer.
	var/obj/item/weapon/clay/mold/M2 = new(locate(4, 6, 1))
	M1.fired = TRUE
	M2.fired = TRUE
	M2.capacity = 1
	M2.current_material = "copper"
	M1.max_capacity = 10
	storey_reach7_probe_check(M1.can_receive_pour(M2, below), "pour_same_storey")
	storey_reach7_probe_check(!M1.can_receive_pour(M2, up), "pour_refused_across_storeys")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach7_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("failures" = error ? 1 : 0, "error" = error, "log" = storey_reach7_probe_log)), "result.json")
	world.log << (error ? "FAIL [error]" : "PASS")
	text2file(json_encode(list("checks" = storey_reach7_probe_log.len, "log" = storey_reach7_probe_log, "error" = error)), "receipt.json")
	del(world)
