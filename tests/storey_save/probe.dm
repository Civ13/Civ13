// Full-source probe: a person's storey over a save and load (loft_storeys.dm
// before_save, after_load, loft_wake_on). A person saved up on a loft wakes
// back up there; one whose floor is gone wakes downstairs at once, seen and
// drawn as on the ground; loft_wake_on puts a person moved onto a loft tile up there.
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

/obj/map_metadata/storey_save_probe/New()
	map = src

/mob/living/human/storey_save_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_save_probe_log = list()
var/storey_save_probe_failures = 0

/proc/storey_save_probe_check(ok, label)
	storey_save_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_save_probe_failures++

// What the saver keeps and drops: tmp loft state is lost, the rest is kept.
/proc/storey_save_probe_roundtrip(mob/living/human/H)
	H.before_save()
	H.loft_floor = null
	H.loft_kept_together = FALSE
	H.loft_old_layer = null
	if (H.loft_tread)
		qdel(H.loft_tread)
	H.loft_tread = null
	H.loft_label = null
	H.after_load()

/proc/storey_save_probe_run()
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
	map = new /obj/map_metadata/storey_save_probe
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))

	var/mob/living/human/storey_save_probe/H = new(locate(10, 11, 1))
	var/obj/structure/loft/L = loft_at(locate(10, 11, 1), 1)
	H.loft_board(L)
	H.loft_hide_from_below()
	storey_save_probe_check(storey_of(H) == 1, "up_before_save")
	storey_save_probe_check("loft_saved_storey" in H.vars, "storey_is_a_saved_field")
	storey_save_probe_roundtrip(H)
	storey_save_probe_check(storey_of(H) == 1 && H.loft_floor == L && H.invisibility == L.hide_level && H.layer == LOFT_WALKER_LAYER, "wakes_on_the_loft")
	storey_save_probe_check(H.loft_label && H.loft_kept_together, "loft_cues_back")
	H.loft_leave(null, "moved")
	storey_save_probe_check(!H.invisibility && !(H.appearance_flags & KEEP_TOGETHER) && H.layer != LOFT_WALKER_LAYER, "leaves_cleanly_after_load")

	// Floor gone while saved: downstairs at once, not hidden until a Life tick.
	H.loft_board(L)
	H.loft_hide_from_below()
	H.before_save()
	qdel(L)
	H.loft_floor = null
	H.loft_kept_together = FALSE
	H.loft_old_layer = null
	H.after_load()
	storey_save_probe_check(!H.loft_floor && !H.invisibility && H.layer != LOFT_WALKER_LAYER && !(H.appearance_flags & KEEP_TOGETHER), "wakes_downstairs_visible_when_floor_gone")

	// Moved onto a loft tile (a return to a bed built up there): loft_wake_on puts them up.
	var/mob/living/human/storey_save_probe/S = new(locate(3, 3, 1))
	S.forceMove(locate(12, 12, 1))
	if (hascall(S, "loft_wake_on"))
		call(S, "loft_wake_on")(1)
	storey_save_probe_check(storey_of(S) == 1 && S.invisibility == 30, "wake_on_moves_onto_the_storey")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_save_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		world.log << jointext(storey_save_probe_log, "\n")
		text2file(json_encode(list("failures" = storey_save_probe_failures + (error ? 1 : 0), "runtime_error" = error, "log" = storey_save_probe_log)), "result.json")
		del(world)
