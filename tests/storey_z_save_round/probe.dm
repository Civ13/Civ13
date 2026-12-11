// Full-source probe: admin teleports and bed returns keep the storey as they keep z
// (storey_relocation.dm, adminjump.dm, bed_return.dm).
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

/obj/map_metadata/storey_zsr_probe/New()
	map = src

/mob/living/human/storey_zsr_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_zsr_probe_log = list()
var/storey_zsr_probe_failures = 0

/proc/storey_zsr_probe_check(ok, label)
	storey_zsr_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_zsr_probe_failures++

// What the saver keeps and drops: tmp loft state is lost, the rest is kept.
/proc/storey_zsr_probe_roundtrip(mob/living/human/H)
	H.before_save()
	H.loft_floor = null
	H.loft_kept_together = FALSE
	H.loft_old_layer = null
	if (H.loft_tread)
		qdel(H.loft_tread)
	H.loft_tread = null
	H.loft_label = null
	H.after_load()

/proc/storey_zsr_probe_run()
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
	map = new /obj/map_metadata/storey_zsr_probe
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/turf/T = locate(10, 11, 1)
	var/mob/living/human/storey_zsr_probe/up = new(T)
	up.loft_board(loft_at(T, 1))
	var/mob/living/human/storey_zsr_probe/down = new(locate(12, 11, 1))
	var/mob/living/human/storey_zsr_probe/admin = new(locate(3, 3, 1))
	// Jump to someone up on the loft: their storey, beside them since their tile is taken.
	storey_relocate(admin, get_turf(up), storey_of(up))
	storey_zsr_probe_check(storey_of(admin) == 1 && get_dist(admin, up) <= 1, "jump_to_loft_mob_lands_on_loft")
	// Jump to someone under solid boards: the ground, not the loft (a floor between).
	storey_relocate(admin, get_turf(down), storey_of(down))
	storey_zsr_probe_check(storey_of(admin) == 0 && !admin.loft_floor && admin.loc == get_turf(down), "jump_to_ground_mob_under_boards_stays_down")
	// Jump from the loft to a plain tile: no stale loft state.
	storey_relocate(admin, get_turf(up), 1)
	storey_relocate(admin, locate(3, 3, 1))
	storey_zsr_probe_check(!admin.loft_floor && !admin.invisibility, "jump_off_loft_clears_state")
	// Get a mob to an admin on the loft.
	var/mob/living/human/storey_zsr_probe/got = new(locate(4, 4, 1))
	storey_relocate(got, locate(9, 10, 1), 1)
	storey_zsr_probe_check(storey_of(got) == 1, "get_mob_to_loft")
	// Bed return to a loft bed.
	var/obj/structure/bed/B = new(locate(13, 12, 1))
	B.storey_fitting = 1
	var/mob/living/human/storey_zsr_probe/sleeper = new(locate(5, 5, 1))
	sleeper.persistence_owner_ckey = "zsr"
	B.persistence_bed_owner_ckey = "zsr"
	storey_zsr_probe_check(storey_bed_return_storey(sleeper, locate(13, 12, 1)) == 1, "bed_storey_found")
	B.persistence_bed_owner_ckey = "other"
	storey_zsr_probe_check(storey_bed_return_storey(sleeper, locate(13, 12, 1)) == 0, "other_bed_ignored")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_zsr_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		world.log << jointext(storey_zsr_probe_log, "\n")
		text2file(json_encode(list("failures" = storey_zsr_probe_failures + (error ? 1 : 0), "runtime_error" = error, "log" = storey_zsr_probe_log)), "result.json")
		del(world)
