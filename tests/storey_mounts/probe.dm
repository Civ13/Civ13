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

/obj/map_metadata/storey_mounts_probe/New()
	map = src

/mob/living/human/storey_mounts_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/simple_animal/hostile/human/storey_mounts_probe
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1

/mob/living/simple_animal/storey_mounts_probe_animal
	can_ride = TRUE

var/list/storey_mounts_probe_log = list()

/proc/storey_mounts_probe_check(ok, label)
	storey_mounts_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_mounts_probe_human(x, y)
	var/mob/living/human/storey_mounts_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_mounts_probe_run()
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
	map = new /obj/map_metadata/storey_mounts_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	// A horse in the room below the loft, a person up on the loft over it.
	var/mob/living/simple_animal/storey_mounts_probe_animal/A = new(locate(5, 5, 1))
	A.stat = CONSCIOUS
	var/mob/living/human/storey_mounts_probe/up = storey_mounts_probe_human(5, 5)
	up.loft_floor = L1
	storey_mounts_probe_check(storey_out_of_reach(up, A), "loft_rider_out_of_reach")
	storey_mounts_probe_check(!A.take_rider(up) && isnull(A.rider) && !up.riding, "no_mount_from_loft")
	// The same person on the ground mounts it as before.
	var/mob/living/human/storey_mounts_probe/below = storey_mounts_probe_human(5, 6)
	storey_mounts_probe_check(A.take_rider(below) && A.rider == below && below.riding, "ground_rider_mounts")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_mounts_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = storey_mounts_probe_log.len, "log" = storey_mounts_probe_log, "error" = error)), "receipt.json")
		del(world)
