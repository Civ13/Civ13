// Real animal capture, removal, release, and disk round trips.
/world
	hub = ""
	hub_password = ""
	maxx = 9
	maxy = 7
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/jar_state_probe/New()
	map = src
	berryeffects = list()

/mob/living/human/jar_state_probe/New()
	icon_update = FALSE

var/jar_state_failures = 0
var/jar_state_runtime = FALSE

/proc/jar_state_check(ok, label)
	if (!ok)
		jar_state_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	jar_state_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	makeDatumRefLists()
	Master.start_timer_loop()
	try
		GLOB.all_observable_events = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/jar_state_probe
		initialize_chemical_reactions()
		jar_state_checks()
	catch(var/exception/e)
		jar_state_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = jar_state_failures, "runtime_error" = jar_state_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/jar_disk_reload(obj/item/glass_jar/B, label)
	var/turf/site = get_turf(B)
	var/savefile/state = new("[label].sav")
	state["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/entry = map_storage.BuildVarDirectory(state, B, 1)
	state.Flush()
	state = null
	state = new("[label].sav")
	qdel(B)
	map_storage.clear_bookkeeping()
	return map_storage.Load_Entry(state, entry, starting_loc = site)

/proc/jar_state_checks()
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/jar_state_probe/H = new(site)
	var/obj/item/glass_jar/J = new(site)
	var/mob/living/simple_animal/lizard/L = new(site)
	J.afterattack(L, H, TRUE)
	jar_state_check(L.loc == J && J.contains == 2 && J.underlays.len == 1, "capture puts the animal and its sprite in the jar")
	L.forceMove(site)
	jar_state_check(J.contains == 0 && J.name == "glass jar" && !J.underlays.len, "a jar is visibly empty when the animal leaves")
	J.afterattack(L, H, TRUE)
	jar_state_check(L.loc == J, "the vacated jar is immediately reusable")
	var/obj/item/glass_jar/F = new(site)
	var/mob/living/simple_animal/lizard/K = new(site)
	F.afterattack(K, H, TRUE)
	var/obj/item/glass_jar/R = jar_disk_reload(F, "filled")
	R?.after_load()
	var/mob/living/simple_animal/lizard/restored = R ? locate(/mob/living/simple_animal/lizard) in R : null
	jar_state_check(restored && R.contains == 2 && R.underlays.len == 1, "a disk-loaded jar recognizes its saved animal and restores its sprite")
	R?.attack_self(H)
	jar_state_check(restored?.loc == site && R.contains == 0 && !R.underlays.len, "the saved animal can be released normally")
	var/obj/item/glass_jar/stale = new(site)
	stale.name = "glass jar with missing animal"
	var/obj/item/glass_jar/empty = jar_disk_reload(stale, "stale")
	empty?.after_load()
	jar_state_check(empty && empty.name == "glass jar" && !empty.contains && !empty.underlays.len, "an empty old save does not claim to hold a missing animal")

	var/obj/item/glass_jar/labelled = new(site)
	labelled.name = "empty specimen jar"
	labelled = jar_disk_reload(labelled, "labelled")
	labelled?.after_load()
	jar_state_check(labelled && labelled.name == "empty specimen jar" && !labelled.contains, "loading does not erase an unrelated empty-jar label")

	var/obj/item/glass_jar/T = new(site)
	T.contains = 1
	T.update_icon()
	T = jar_disk_reload(T, "tips")
	T?.after_load()
	jar_state_check(T && T.contains == 1 && T.name == "tip jar", "animal refresh does not rewrite a tip jar")

	qdel(L)
	jar_state_check(J.contains == 0 && J.name == "glass jar" && !J.underlays.len, "deleted captive leaves an empty jar")
