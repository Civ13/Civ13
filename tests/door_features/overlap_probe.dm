// Native door fitting check for two ordinary installs from opposite sides.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/door_overlap_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/door_overlap_probe/New()
	map = src

/turf/floor/plating/door_overlap_probe

var/door_overlap_probe_checks = 0
var/door_overlap_failures = 0
var/door_overlap_runtime = null

/world/Error(exception/e)
	if (!door_overlap_runtime)
		door_overlap_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/door_overlap_assert(ok, label)
	door_overlap_probe_checks++
	if (!ok)
		door_overlap_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/proc/door_features_actor(tx, ty, name)
	var/mob/living/human/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.real_name = name
	H.name = name
	H.hand = 0
	H.a_intent = I_HELP
	return H

/proc/door_features_hands(mob/living/human/H, obj/item/active, obj/item/other)
	H.drop_l_hand()
	H.drop_r_hand()
	if (active)
		H.put_in_r_hand(active)
	if (other)
		H.put_in_l_hand(other)


// A door with walls north and south: people pass east-west.
/proc/door_features_door(tx, ty, path, wall = /turf/wall)
	new wall(locate(tx, ty + 1, 1))
	new wall(locate(tx, ty - 1, 1))
	var/obj/structure/simple_door/D = new path(locate(tx, ty, 1))
	sleep(10)
	return D

/proc/door_overlap_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/door_overlap_probe


	var/obj/structure/simple_door/D = door_features_door(5, 5, /obj/structure/simple_door/key_door/anyone/wood)
	var/mob/living/human/inside = door_features_actor(6, 5, "Inside")
	var/mob/living/human/outside = door_features_actor(4, 5, "Outside")
	var/obj/item/door_feature/door_chime/chime = new
	var/obj/item/door_feature/mail_slot/slot = new
	var/obj/item/weapon/screwdriver/A = new
	var/obj/item/weapon/screwdriver/B = new
	door_features_hands(inside, chime, A)
	door_features_hands(outside, slot, B)
	door_overlap_assert(inside.get_active_hand() == chime && outside.get_active_hand() == slot, "both fitters hold their fittings and screwdrivers")
	var/list/finished = list(FALSE)
	spawn(4)
		door_overlap_assert(!inside.may_do_after && !D.door_features, "second player starts from the other side while the first is still fitting")
		D.attackby(slot, outside)
		finished[1] = TRUE
	D.attackby(chime, inside)
	sleep(12)
	door_overlap_assert(finished[1], "both attempts resolved")
	door_overlap_assert(QDELETED(chime) && D.door_feature_side == EAST, "the first fitting establishes the inside and keeps it")
	door_overlap_assert(!QDELETED(slot) && slot.loc == outside, "the incompatible mail slot stays in the second player's hand")
	if (!QDELETED(slot))
		outside.forceMove(locate(6, 5, 1))
		D.attackby(slot, outside)
		door_overlap_assert(QDELETED(slot) && D.door_feature_side == EAST, "another fitting can still be installed from the established side")

/world/New()
	OpenPort("none")
	try
		door_overlap_probe_run()
	catch (var/exception/e)
		door_overlap_assert(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = door_overlap_probe_checks, "failures" = door_overlap_failures, "runtime_error" = door_overlap_runtime)), "result.json")
	del(world)
