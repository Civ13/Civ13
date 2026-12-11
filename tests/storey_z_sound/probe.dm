// Native probe: sound and speech between storeys follow storey_connected (storey_hearing.dm).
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

/obj/map_metadata/storey_z_sound_probe/New()
	map = src

/mob/living/human/storey_z_sound_probe
	var/list/got = list()

/mob/living/human/storey_z_sound_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/storey_z_sound_probe/show_message(msg, type, alt, alt_type)
	got += "[msg]"

var/list/storey_z_sound_probe_log = list()
var/storey_z_sound_probe_failures = 0

/proc/storey_z_sound_probe_check(ok, label)
	storey_z_sound_probe_log += "[ok ? "ok" : "FAIL"] [label]"
	if (!ok)
		storey_z_sound_probe_failures++

/proc/storey_z_sound_probe_human(x, y)
	var/mob/living/human/storey_z_sound_probe/H = new(locate(x, y, 1))
	H.stat = CONSCIOUS
	return H

/proc/storey_z_sound_probe_run()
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
	map = new /obj/map_metadata/storey_z_sound_probe

	for (var/x = 5 to 8)
		new /obj/structure/loft(locate(x, 5, 1))
	var/mob/living/human/storey_z_sound_probe/up = storey_z_sound_probe_human(8, 5)
	up.loft_floor = loft_at(locate(8, 5, 1), 1)
	var/mob/living/human/storey_z_sound_probe/under = storey_z_sound_probe_human(6, 5)
	var/mob/living/human/storey_z_sound_probe/edge = storey_z_sound_probe_human(9, 5)
	var/line = "hello there, how are you today friend"
	// Blocked: solid boards between, like a z-level floor (sensory leak kept muffled).
	storey_z_sound_probe_check(storey_sound_volume(under, up, 40) == 20, "blocked_sound_muffled")
	var/muffled = FALSE
	for (var/i = 1 to 10)
		if (storey_heard_words(under, up, line) != line)
			muffled = TRUE
	storey_z_sound_probe_check(muffled, "blocked_speech_muffled")
	storey_z_sound_probe_check(!(under in storey_same_floor_only(list(under), up)), "blocked_whisper_dropped")
	// Connector: edge stands under open loft floor, like open_space.
	storey_z_sound_probe_check(storey_sound_volume(edge, up, 40) == 40, "open_floor_sound_full")
	var/clear = TRUE
	for (var/i = 1 to 10)
		if (storey_heard_words(edge, up, line) != line)
			clear = FALSE
	storey_z_sound_probe_check(clear, "open_floor_speech_clear")
	storey_z_sound_probe_check((edge in storey_same_floor_only(list(edge), up)), "open_floor_whisper_heard")
	// Connector: loft stairs belong to both storeys.
	var/obj/structure/loft_stairs/S = new(locate(10, 5, 1))
	storey_z_sound_probe_check(storey_sound_volume(under, S, 40) == 40, "stairs_sound_full")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_z_sound_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	world.log << jointext(storey_z_sound_probe_log, "\n")
	text2file(json_encode(list("failures" = storey_z_sound_probe_failures + (error ? 1 : 0), "runtime_error" = error, "log" = storey_z_sound_probe_log)), "result.json")
	del(world)
