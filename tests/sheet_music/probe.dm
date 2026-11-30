// Native probe of code/modules/1713/sheet_music.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/sheet_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/area/sheet_probe
	climate = "temperate"
var/sheet_failures = 0
var/sheet_runtime_error = FALSE
/proc/sheet_check(condition, label)
	if (!condition)
		sheet_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sheet_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	try
		var/obj/item/weapon/paper/P = new(locate(2, 2, 1))
		sheet_check(sheet_music_blank_paper(P), "plain blank paper takes music")
		P.info = "a letter"
		sheet_check(!sheet_music_blank_paper(P), "written paper does not")
		var/obj/item/sheet_music/S = new(locate(2, 2, 1))
		var/list/lines = list("C,D,E,F", "G,A,B,C5")
		S.set_music("  Morning\nSong ", "Ada", 4, lines)
		sheet_check(S.music_title == "Morning Song" && S.name == "sheet music (Morning Song)" && S.music_tempo == 4, "a sheet keeps a clean title and tempo ([S.music_title])")
		lines += "A,B"
		sheet_check(S.music_lines.len == 2, "a sheet keeps its own copy of the lines")
		S.set_music("", null, "fast", list())
		sheet_check(S.music_title == "Untitled" && S.music_tempo == 5, "a bad title and tempo fall back")
		var/datum/song/song = new
		song.lines = list("C,D,E,F,G,A,B,C5", "C,D,E,F,G,A,B")
		sheet_check(sheet_music_chords(song) == 15, "chords are counted ([sheet_music_chords(song)])")
		var/obj/structure/piano/I = new(locate(5, 5, 1))
		I.song = song
		sheet_check(instrument_performance_heard(I) == 0, "a few notes are not a performance")
		song.lines += "D"
		sheet_check(sheet_music_chords(song) == 16 && instrument_performance_heard(I) == 0, "a tune with nobody listening lifts nobody")
		sheet_check(sheet_music_chords(null) == 0, "no song, no chords")
		var/obj/item/weapon/storage/songbook/book = new(locate(2, 2, 1))
		sheet_check(book.storage_slots == 12 && (/obj/item/sheet_music in book.can_hold), "a songbook keeps twelve sheets")
	catch(var/exception/e)
		sheet_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sheet_failures, "runtime_error" = sheet_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
