// A small world that is only Hotel Delphine: the game's own code and icons, without its map, round or players. It answers
// the page's service on loopback until it is stopped (tests/hotel/world.py).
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

/// Writes where the game puts every piece of a body for poses of each movement of the hotel, for tests/hotel/limbs.test.mjs.
/proc/hotel_probe_poses()
	var/list/names = list("walk", "sit", "keys")
	for (var/dance in hotel_dances())
		names += "dance:[dance]"
	names += hotel_gestures()
	var/list/ways = list(SOUTH, EAST, NORTH, WEST)
	var/list/hems = list(0, 20, 29)
	var/obj/effect/dance_rig/R = new(null, hotel.model)
	var/list/found = list()
	var/n = 0
	for (var/name in names)
		var/list/move = hotel.move(name)
		for (var/i = 1 to 3)
			var/way = ways[n % 4 + 1]
			var/list/steps = move["steps"]["[way]"]
			var/list/step = steps[(i * 3 - 2) % steps.len + 1]
			if (!step[4])
				continue
			R.facing = way
			R.hem = hems[n % 3 + 1]
			R.wide = n % 2
			n++
			var/list/placed = list()
			var/list/out = R.work_out_pose(step[4])
			for (var/piece in out)
				var/matrix/M = out[piece]
				if (!findtext(piece, "held"))
					placed[piece] = list(round(M.a, 0.001), round(M.b, 0.001), round(M.c, 0.001), round(M.d, 0.001), round(M.e, 0.001), round(M.f, 0.001))
			found += list(list("name" = name, "facing" = way, "hem" = R.hem, "wide" = R.wide, "pose" = step[4], "placed" = placed))
	text2file(json_encode(found), "poses.json")
	qdel(R)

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
	if (fexists("poses.txt"))
		hotel_open()
		hotel_probe_poses()
	text2file("ready", "ready.txt")
	while (TRUE)
		timer_subsystem().fire() // no scheduler runs here
		if (world.time % 10 < world.tick_lag)
			text2file("[world.time] [world.cpu] [world.tick_usage] [hotel ? hotel.guests.len : 0]", "load.txt")
		sleep(world.tick_lag)

/world/New()
	try
		hotel_probe_run()
	catch (var/exception/E)
		text2file("[E] [E.file]:[E.line]", "errors.txt")
