// Full-source probe: player verbs on mobs keep to one storey (loft_storeys.dm).
// within_reach kind: the Interact verb only clicks things on the same storey.
// loft_reach_refused kind: Remove leash refuses an animal on another storey.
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

/obj/map_metadata/storey_reach_slice4_probe/New()
	map = src

/mob/living/human/storey_reach_slice4_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/storey_reach_slice4_probe/var/clicked = null

/mob/living/human/storey_reach_slice4_probe/ClickOn(atom/A, params)
	clicked = A

var/list/storey_reach_slice4_probe_log = list()
var/storey_reach_slice4_probe_failures = 0

/proc/storey_reach_slice4_probe_check(ok, label)
	storey_reach_slice4_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_reach_slice4_probe_failures++

/proc/storey_reach_slice4_probe_human(x, y)
	var/mob/living/human/storey_reach_slice4_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_slice4_probe_run()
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
	map = new /obj/map_metadata/storey_reach_slice4_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/mob/living/human/storey_reach_slice4_probe/up = storey_reach_slice4_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/storey_reach_slice4_probe/below = storey_reach_slice4_probe_human(5, 6)
	var/obj/item/weapon/leash/thing = new(locate(5, 5, 1))

	// within_reach kind: Interact
	below.clicked = null
	below.interact(thing)
	storey_reach_slice4_probe_check(below.clicked == thing, "interact_same_storey_clicks")
	up.clicked = null
	up.interact(thing)
	storey_reach_slice4_probe_check(up.clicked != thing, "interact_from_loft_does_not_click")

	// loft_reach_refused kind: Remove leash
	var/obj/structure/grille/fence/F = new(locate(7, 7, 1))
	var/mob/living/simple_animal/A = new(locate(5, 5, 1))
	A.following_mob = F
	usr = up
	A.remove_leash()
	storey_reach_slice4_probe_check(A.following_mob == F, "leash_not_removed_from_loft")
	usr = below
	A.remove_leash()
	storey_reach_slice4_probe_check(A.following_mob != F, "leash_removed_same_storey")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_slice4_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("failures" = storey_reach_slice4_probe_failures + (error ? 1 : 0), "log" = storey_reach_slice4_probe_log, "runtime_error" = error)), "result.json")
	del(world)
