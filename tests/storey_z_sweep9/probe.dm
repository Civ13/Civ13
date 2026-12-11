// Sweep 9 probe: a depot only takes in a lost cargo crate on its own storey
// (naval/depot_jobs.dm), not one on loft boards above.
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
	var/obj/structure/berth/quay/depot/D = new(locate(5, 7, 1))
	var/obj/structure/closet/crate/K = new(locate(5, 5, 1))
	sr9_probe_check(D.job_crate_at_depot(K), "crate_same_storey_counts")
	K.storey_fitting = L1.storey
	sr9_probe_check(!D.job_crate_at_depot(K), "crate_on_loft_boards_refused")
	var/obj/structure/loft_stairs/S = new(locate(5, 7, 1))
	sr9_probe_check(!D.job_crate_at_depot(K) && !storey_out_of_reach(K, S), "stairs_belong_to_both")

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
