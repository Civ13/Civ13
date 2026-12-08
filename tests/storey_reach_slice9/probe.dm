// Slice 9 probe: barter mat presence and well odour (within_reach) and the
// patio heap draught animal (storey filter) keep to one storey.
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

/mob/living/human/sr9_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/sr9_probe_log = list()

/proc/sr9_probe_check(ok, label)
	sr9_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr9_probe_human(x, y)
	var/mob/living/human/sr9_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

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
	var/mob/living/human/sr9_probe/up = sr9_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/sr9_probe/below = sr9_probe_human(5, 6)
	var/obj/structure/barter_mat/BM = new(locate(5, 6, 1))
	sr9_probe_check(BM.present(below), "barter_present_same_storey")
	sr9_probe_check(!BM.present(up), "barter_not_present_from_loft")
	var/obj/structure/sink/well/W = new(locate(5, 6, 1))
	W.dirty = TRUE
	sr9_probe_check(W.has_observable_fecal_odor(below), "well_odor_same_storey")
	sr9_probe_check(!W.has_observable_fecal_odor(up), "well_odor_not_from_loft")
	var/obj/structure/patio_heap/P = new(locate(6, 6, 1))
	var/mob/living/simple_animal/horse/C = new(locate(5, 5, 1))
	C.loft_floor = L1
	sr9_probe_check(P.turn_time() == 100, "patio_ox_on_loft_ignored")
	C.loft_floor = null
	sr9_probe_check(P.turn_time() == 50, "patio_ox_same_storey_helps")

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
