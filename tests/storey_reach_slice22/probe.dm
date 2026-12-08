// Native probe: storey-aware reach in the divine/magic slice (slice 22).
/world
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

var/list/s22_fail = list()
var/list/s22_pass = list()

/proc/s22_check(ok, label)
	if (ok)
		s22_pass += label
	else
		s22_fail += label

/proc/s22_human(x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.stat = CONSCIOUS
	return H

/proc/s22_run()
	config = new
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
	for (var/x = 4 to 8)
		new /obj/structure/loft(locate(x, 4, 1))
	var/mob/living/human/up = s22_human(5, 4)
	var/obj/structure/loft/L = loft_at(locate(5, 4, 1), 1)
	up.loft_floor = L
	up.invisibility = L.hide_level
	var/mob/living/human/down = s22_human(6, 4)

	// Storey filter: a null zone in the room below does not numb the loft.
	var/obj/effect/null_zone/Z = new(locate(5, 4, 1), null)
	Z.created_time = world.time
	Z.process()
	s22_check(down.no_magic, "null_zone_numbs_same_storey")
	s22_check(!up.no_magic, "null_zone_skips_loft")
	// within_reach: someone numbed who climbs up leaves the zone.
	Z.affected_mobs |= up
	up.no_magic = TRUE
	Z.process()
	s22_check(!up.no_magic && !(up in Z.affected_mobs), "null_zone_releases_on_loft")


/world/New()
	OpenPort("none")
	spawn(0)
		var/err = null
		try
			s22_run()
		catch (var/exception/e)
			err = "[e.name] [e.file]:[e.line]"
		text2file(json_encode(list("failures" = s22_fail.len + (err ? 1 : 0), "failed" = s22_fail, "passed" = s22_pass, "runtime_error" = err)), "result.json")
		del(world)
