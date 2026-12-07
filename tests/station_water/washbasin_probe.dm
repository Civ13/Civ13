// Exercise hand washing when the feed dries up or a save interrupts the wash.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/basin_feed_probe/New()
	map = src

var/basin_feed_probe_checks = 0
var/basin_feed_probe_failures = 0
var/basin_feed_probe_runtime_error = FALSE

/proc/basin_feed_probe_check(condition, label)
	basin_feed_probe_checks++
	if (!condition)
		basin_feed_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	basin_feed_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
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
		new /obj/map_metadata/basin_feed_probe
		basin_feed_probe_cases()
		basin_feed_probe_restore()
	catch(var/exception/e)
		basin_feed_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = basin_feed_probe_checks, "failures" = basin_feed_probe_failures, "runtime_error" = basin_feed_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/basin_feed_probe_start(obj/structure/washbasin/B, mob/living/human/H)
	set waitfor = FALSE
	B.attack_hand(H)

/proc/basin_feed_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.a_intent = I_HELP
	H.targeted_organ = "l_hand"
	var/obj/structure/washbasin/B = new(locate(3, 4, 1))
	var/obj/structure/sink/S = new(locate(4, 4, 1))
	S.volume = 5
	H.dirty_hands = 2
	B.update_icon()
	basin_feed_probe_check(B.station_has_water() && B.icon_state == "basin_full" && !B.water_store, "running feed fills the basin")
	basin_feed_probe_start(B, H)
	sleep(5)
	basin_feed_probe_check(B.busy && H.dirty_hands == 2, "hand washing is in progress before the feed stops")
	S.volume = 0
	sleep(25)
	basin_feed_probe_check(H.dirty_hands == 2, "hands stay dirty when the feed stops before the wash finishes")
	basin_feed_probe_check(!B.busy && B.icon_state == "basin", "the unfinished wash releases a now-empty basin")

	B.water_store = 5
	H.dirty_hands = 2
	B.attack_hand(H)
	basin_feed_probe_check(!H.dirty_hands && B.water_store == 0 && !B.busy && B.icon_state == "basin", "a successful wash cleans hands and spends exactly its stored dose")

	S.volume = 5
	H.dirty_hands = 2
	B.attack_hand(H)
	basin_feed_probe_check(!H.dirty_hands && B.water_store == 0 && !B.busy && B.icon_state == "basin_full", "an uninterrupted running feed still lets the basin wash hands")

/proc/basin_feed_probe_restore()
	var/turf/site = locate(6, 5, 1)
	var/mob/living/human/H = new(get_step(site, SOUTH))
	var/obj/structure/washbasin/washstand/B = new(site)
	H.a_intent = I_HELP
	H.targeted_organ = "l_hand"
	H.dirty_hands = 2
	B.water_store = 10
	basin_feed_probe_start(B, H)
	sleep(4)
	basin_feed_probe_check(B.busy && B.water_store == 10, "washstand is saved while the hand wash is in progress")
	var/savefile/F = new("washstand.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, B, 1)
	F.cd = map_storage.entry_path(F, ref)
	basin_feed_probe_check(!("busy" in F.dir), "a washstand does not save its active washer flag")
	F["busy"] << TRUE // Older saves could record the transient state.
	F.Flush()
	del(F)
	sleep(25)
	basin_feed_probe_check(!B.busy && B.water_store == 5, "normal washing still releases the station and pays for one wash")
	F = new("washstand.sav")
	map_storage.clear_bookkeeping()
	var/turf/reloaded_site = locate(6, 2, 1)
	var/obj/structure/washbasin/washstand/R = map_storage.Load_Entry(F, ref, starting_loc = reloaded_site)
	R?.after_load()
	basin_feed_probe_check(R && !R.busy && R.water_store == 10, "a restored washstand retains its water but ignores an obsolete washer flag")
	if (!R)
		return
	var/mob/living/human/reloaded_user = new(get_step(reloaded_site, SOUTH))
	reloaded_user.a_intent = I_HELP
	reloaded_user.targeted_organ = "l_hand"
	reloaded_user.dirty_hands = 2
	R.attack_hand(reloaded_user)
	basin_feed_probe_check(!reloaded_user.dirty_hands && !R.busy && R.water_store == 5, "the first wash after reload cleans hands and spends exactly one dose")
