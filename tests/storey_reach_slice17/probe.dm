// Slice 17 probe: radio tuning reach (in_range) and the Geiger counter
// verb (loft_reach_refused) keep to one storey.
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

/obj/map_metadata/sr17_probe/New()
	map = src

/mob/living/human/sr17_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/sr17_probe_log = list()

/proc/sr17_probe_check(ok, label)
	sr17_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr17_probe_human(x, y)
	var/mob/living/human/sr17_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/sr17_probe_run()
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
	map = new /obj/map_metadata/sr17_probe
	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/mob/living/human/sr17_probe/up = sr17_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/sr17_probe/below = sr17_probe_human(5, 6)
	var/obj/structure/radio/R = new(locate(5, 6, 1))
	sr17_probe_check(radio_tuning_available(R, below), "radio_tunable_same_storey")
	sr17_probe_check(!radio_tuning_available(R, up), "radio_not_tunable_from_loft")
	var/obj/item/weapon/geiger_counter/G = new(locate(5, 6, 1))
	usr = up
	G.turn_on()
	sr17_probe_check(!G.scanning, "geiger_not_switched_from_loft")
	usr = below
	G.turn_on()
	sr17_probe_check(G.scanning, "geiger_switched_same_storey")

/world/New()
	OpenPort("none")
	var/error = null
	try
		sr17_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = sr17_probe_log.len, "log" = sr17_probe_log, "error" = error)), "receipt.json")
	del(world)
