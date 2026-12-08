// Native: a cooled smoke bundle should not keep its burning name and sprite after loading.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/smoke_bundle_reload_probe/New()
	map = src

var/smoke_bundle_reload_checks = 0
var/smoke_bundle_reload_failures = 0
var/smoke_bundle_reload_runtime = FALSE

/proc/smoke_bundle_reload_check(ok, label)
	smoke_bundle_reload_checks++
	if (!ok)
		smoke_bundle_reload_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	smoke_bundle_reload_runtime = TRUE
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
		new /obj/map_metadata/smoke_bundle_reload_probe
		smoke_bundle_reload_trial(TRUE, 3)
		smoke_bundle_reload_trial(FALSE, 5)
	catch (var/exception/e)
		smoke_bundle_reload_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = smoke_bundle_reload_checks, "failures" = smoke_bundle_reload_failures, "runtime_error" = smoke_bundle_reload_runtime, "commit" = world.params["tested_commit"], "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/smoke_bundle_reload_trial(lit, x)
	var/turf/site = locate(x, 3, 1)
	var/obj/item/weapon/smoke_bundle/B = new(site)
	if (lit)
		B.light(null, null)
	smoke_bundle_reload_check(is_bee_smoke(B) == lit, "bundle is in the intended state before saving (lit=[lit])")
	var/savefile/S = new("smoke-bundle-[x].sav")
	S["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/key = map_storage.BuildVarDirectory(S, B, 1)
	S.Flush()
	S = null
	qdel(B)
	S = new("smoke-bundle-[x].sav")
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/smoke_bundle/restored = map_storage.Load_Entry(S, key, starting_loc = site)
	smoke_bundle_reload_check(restored && !is_bee_smoke(restored), "smouldering is not restored without its timer (lit=[lit])")
	if (!restored)
		return
	restored.after_load()
	smoke_bundle_reload_check(restored.name == initial(restored.name), "the cooled bundle no longer claims to smoulder (lit=[lit])")
	smoke_bundle_reload_check(restored.icon_state == initial(restored.icon_state), "the cooled bundle uses its unlit sprite (lit=[lit])")
	restored.light(null, null)
	smoke_bundle_reload_check(is_bee_smoke(restored) && restored.icon_state == "smoke_bundle_lit", "the same bundle can be lit again (lit=[lit])")
