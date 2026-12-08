// Full-source probe: slice 27 reach checks respect storeys.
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

/obj/map_metadata/sr27/New()
	map = src

/mob/living/human/sr27/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/sr27/var/sr27_scalded = 0
/mob/living/human/sr27/take_overall_damage(var/brute, var/burn, var/sharp = FALSE, var/edge = FALSE, var/used_weapon = null)
	sr27_scalded += burn

var/list/sr27_log = list()

/proc/sr27_check(ok, label)
	sr27_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/sr27_human(x, y)
	var/mob/living/human/sr27/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/sr27_run()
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
	map = new /obj/map_metadata/sr27
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/mob/living/human/sr27/A = sr27_human(10, 11)
	var/mob/living/human/sr27/B = sr27_human(11, 11)
	var/obj/structure/loft/L = loft_at(locate(11, 11, 1), 1)
	B.loft_floor = L
	B.invisibility = L.hide_level
	// in_range: no apprenticeship across the floor.
	sr27_check(A.scholar_apprentice_problem(B) == "Stand next to them first.", "apprentice_refused_across_storeys")
	// storey filter: a steam mishap below does not scald the loft.
	var/before = B.sr27_scalded
	var/done = FALSE
	for (var/n = 1 to 2000)
		var/obj/structure/S = new /obj/structure(locate(10, 11, 1))
		S.experimental_node = "steam_power"
		if (demonstration_mishap(S, "steam_power"))
			done = TRUE
			break
		qdel(S)
	sr27_check(done && B.sr27_scalded == before && A.sr27_scalded > 0, "steam_spares_the_loft")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			sr27_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = sr27_log.len, "log" = sr27_log, "error" = error)), "receipt.json")
		del(world)
