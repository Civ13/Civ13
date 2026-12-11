// Probe: a predator does not start or keep eating a carcass on another storey across solid boards.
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

/obj/map_metadata/storey_z_sweep1_probe/New()
	map = src

var/list/szs1_log = list()

/proc/szs1_check(ok, label)
	szs1_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/szs1_run()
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
	map = new /obj/map_metadata/storey_z_sweep1_probe
	var/obj/structure/loft/L = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(5, 6, 1))
	var/mob/living/simple_animal/hostile/wolf/W = new(locate(5, 6, 1))
	W.predatory_carnivore = TRUE
	W.stat = CONSCIOUS
	W.starves = TRUE
	W.simplehunger = 0
	var/mob/living/simple_animal/hostile/wolf/C = new(locate(5, 5, 1))
	C.stat = DEAD
	C.loft_floor = L
	szs1_check(!W.start_feeding(C), "no_feeding_through_boards")
	C.loft_floor = null
	szs1_check(W.start_feeding(C), "feeds_same_storey")
	C.loft_floor = L
	szs1_check(!W.predator_feeding_tick() && !W.feeding_on, "feeding_stops_across_boards")

/world/New()
	OpenPort("none")
	var/error = null
	try
		szs1_run()
	catch (var/exception/e)
		error = "[e.name] [e.file]:[e.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = szs1_log.len, "log" = szs1_log, "error" = error)), "receipt.json")
	text2file(json_encode(list("failures" = error ? 1 : 0, "error" = error, "log" = szs1_log)), "result.json")
	del(world)
