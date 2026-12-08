// Full-source probe: hostile human NPCs on storeys (storey_npcs.dm).
// A hostile human climbs stairs onto a loft, walks its boards but not off its
// edge, comes down by stepping onto the stairs, chases someone up the stairs
// and back down, keeps off folded stairs, drops to the room when its floor
// goes, and an animal never takes the stairs at all.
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

/obj/map_metadata/sr19/New()
	map = src

/mob/living/human/sr19/human_subtile_authority(client/owner)
	return TRUE

/mob/living/simple_animal/hostile/human/sr19
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1

/mob/living/simple_animal/sr19_animal

var/list/sr19_log = list()

/proc/sr19_check(ok, label)
	sr19_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr19_human(x, y)
	var/mob/living/human/sr19/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	return H

/proc/sr19_npc(x, y)
	var/mob/living/simple_animal/hostile/human/sr19/N = new(locate(x, y, 1))
	N.canmove = TRUE
	N.stat = CONSCIOUS
	N.faction = "sr19"
	return N

// Puts H up on the loft piece at (x, y) as loft_board would, without the glide.
/proc/sr19_put_up(mob/living/human/H, x, y)
	var/obj/structure/loft/L = loft_at(locate(x, y, 1), 1)
	H.forceMove(locate(x, y, 1))
	H.loft_floor = L
	H.invisibility = L.hide_level

// Waits until the chase walk has stopped, up to limit deciseconds.
/proc/sr19_wait(mob/living/simple_animal/hostile/human/N, limit = 120)
	var/until = world.time + limit
	sleep(1)
	while (N.npc_storey_chasing && world.time < until)
		sleep(1)

/proc/sr19_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	movementMachine = new
	map = new /obj/map_metadata/sr19
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/mob/living/human/sr19/H = sr19_human(10, 11)
	var/obj/structure/trains/locomotive/E = new(locate(11, 11, 1))
	E.body_kind = null
	sr19_check(E.cab_stand_ok(H), "ground_can_stand_at_cab")
	sr19_check(E.inspect_distance(H) <= 1, "ground_can_inspect")
	sr19_put_up(H, 10, 11)
	sr19_check(!E.cab_stand_ok(H), "loft_cannot_stand_at_cab_below")
	sr19_check(E.inspect_distance(H) > 1, "loft_cannot_inspect_train_below")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			sr19_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = sr19_log.len, "log" = sr19_log, "error" = error)), "receipt.json")
		text2file(json_encode(list("ok" = !error, "checks" = sr19_log.len, "log" = sr19_log, "error" = error)), "result.json")
		del(world)
