// Native regression: loosening the casters stops the song, even between slow beats.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/piano_casters_probe/New()
	map = src

/mob/living/human/piano_casters_probe/New()
	icon_update = FALSE

/obj/structure/piano/piano_casters_probe
	var/list/notes_heard = list()

/obj/structure/piano/piano_casters_probe/New()
	return

/obj/structure/piano/piano_casters_probe/playnote(note)
	notes_heard += note

var/piano_caster_failures = 0
var/piano_caster_runtime = FALSE

/proc/piano_caster_check(ok, label)
	if (!ok)
		piano_caster_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	piano_caster_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/piano_casters_probe
		piano_caster_checks()
	catch(var/exception/e)
		piano_caster_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = piano_caster_failures, "runtime_error" = piano_caster_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/piano_caster_checks()
	var/obj/structure/piano/piano_casters_probe/P = new(locate(4, 4, 1))
	var/mob/living/human/piano_casters_probe/H = new(locate(4, 3, 1))
	H.hand = TRUE
	var/obj/item/weapon/wrench/W = new(H)
	H.l_hand = W
	P.song = new
	P.song.lines = list("C4,E4")
	P.song.tempo = 100
	P.playing = TRUE
	P.playback_generation = 1
	spawn(0)
		instrument_playsong(P, 1)
	sleep(3)
	piano_caster_check(P.playing && P.notes_heard.len == 1, "the anchored piano plays the first note")
	P.attackby(W, H)
	piano_caster_check(!P.anchored && !P.not_movable, "loosening the casters makes the piano movable")
	piano_caster_check(!P.playing, "loosening stops playback immediately rather than at the next note")
	P.attackby(W, H)
	piano_caster_check(P.anchored && P.notes_heard.len == 1, "retightening finishes during the same pause")
	sleep(60)
	piano_caster_check(!P.playing && P.notes_heard.len == 1, "retightening does not resume the previous song")
	P.song.tempo = 5
	P.playback_generation++
	P.playing = TRUE
	instrument_playsong(P, P.playback_generation)
	piano_caster_check(!P.playing && P.notes_heard.len == 3, "a new performance can be started after tightening")
