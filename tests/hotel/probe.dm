// A small world that is only Hotel Delphine: the game's own code and icons, without its map, round or players. It answers
// the page's service on loopback until stop.txt appears (tests/hotel/run.py).
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/hotel_probe
	area = /area

/client/New()
	del(src)

/obj/map_metadata/hotel_probe/New()
	map = src

/turf/floor/plating/hotel_probe

/world/Error(exception/E)
	text2file("[E] [E.file]:[E.line]\n[E.desc]", "errors.txt")

/// Answers a request the way the real world does.
/world/Topic(T, addr, master, key)
	var/list/input = params2list(T)
	return input["agent_control"] ? agent_control.handle(input, addr) : null

/proc/hotel_probe_run()
	set waitfor = FALSE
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
	map = new /obj/map_metadata/hotel_probe
	map.ordinal_age = 0
	hotel_open()
	text2file("ready", "ready.txt")
	while (!fexists("stop.txt"))
		text2file("[world.time] [world.cpu] [world.tick_usage] [hotel.guests.len]", "load.txt")
		sleep(10)
	hotel_close()
	del(world)

/world/New()
	try
		hotel_probe_run()
	catch (var/exception/E)
		text2file("[E] [E.file]:[E.line]", "errors.txt")
