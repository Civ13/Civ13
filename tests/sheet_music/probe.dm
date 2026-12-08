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
/datum/agent_character/sheet_title_probe
	var/title_response

/datum/agent_character/sheet_title_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "Sheet music" && kind == "text" && can_cancel)
		return title_response
	return ..()

/proc/sheet_probe_write(turf/site, answer, expected)
	var/mob/writer = new(site)
	var/obj/structure/piano/piano = new(get_step(site, NORTH))
	var/datum/song/score = new
	score.name = "Original"
	score.lines = list("C,D,E,F")
	piano.song = score
	var/obj/item/weapon/paper/P = new(writer)
	writer.l_hand = P
	var/datum/agent_character/sheet_title_probe/A = new
	A.title_response = answer
	agent_characters[writer] = A
	var/wrote = sheet_music_write(piano, writer)
	agent_characters -= writer
	var/obj/item/sheet_music/copy = locate(/obj/item/sheet_music) in (site.contents + writer.contents)
	if (isnull(answer))
		sheet_check(!wrote && !QDELETED(P) && writer.l_hand == P && P.loc == writer && score.name == "Original" && !copy, "canceling the title preserves the blank paper and song")
	else
		sheet_check(wrote && QDELETED(P) && copy?.music_title == expected && score.name == expected && copy.music_lines[1] == "C,D,E,F", "confirming the title writes [expected]")

/obj/structure/piano/sheet_playback_probe
	var/list/played = list()

/obj/structure/piano/sheet_playback_probe/playnote(note)
	played += note

/proc/sheet_probe_playback()
	var/mob/player = new(locate(15, 14, 1))
	var/obj/structure/piano/sheet_playback_probe/piano = new(locate(15, 15, 1))
	player.canmove = TRUE
	piano.song = new
	piano.song.lines = list("C,D")
	piano.song.tempo = 10
	instrument_topic(piano, player, list("play" = 1), "Piano", "piano", 10)
	for (var/i in 1 to 5)
		if (piano.played.len)
			break
		sleep(1)
	sheet_check(piano.played.len == 1 && piano.played[1] == "Cn3", "the first song starts through the normal Play action")
	instrument_topic(piano, player, list("stop" = 1), "Piano", "piano", 10)
	piano.song = new
	piano.song.lines = list("E,F")
	piano.song.tempo = 15
	instrument_topic(piano, player, list("play" = 1), "Piano", "piano", 10)
	for (var/i in 1 to 60)
		if (!piano.playing)
			break
		sleep(1)
	sheet_check(jointext(piano.played, ",") == "Cn3,En3,Fn3", "stopping and starting a second tune never resumes the old notes or cuts off the new tune ([jointext(piano.played, ",")])")
	sheet_check(!piano.playing, "the second tune finishes and restores Play")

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
		// Reading a sheet onto an instrument keeps only what that instrument holds.
		var/mob/reader = new(locate(5, 4, 1))
		var/obj/item/sheet_music/long_sheet = new(locate(5, 4, 1))
		var/list/long_lines = list("C,D", "E,F", "G,A", "[jointext(new /list(MAX_CHARS_PER_LINE + 2), "C")]", "B,C5")
		long_sheet.set_music("Long Song", "Ada", 4, long_lines)
		reader.l_hand = long_sheet
		var/obj/structure/piano/fixed = new(locate(5, 5, 1))
		sheet_check(sheet_music_read(fixed, reader, 2) && fixed.song.lines.len == 2 && fixed.song.lines[2] == "E,F", "a sheet is trimmed to the instrument's line limit")
		sheet_check(sheet_music_read(fixed, reader, 1000) && fixed.song.lines.len == 4 && !("[long_lines[4]]" in fixed.song.lines), "an over-long line is left off the instrument")
		sheet_check(long_sheet.music_lines.len == 5, "reading leaves the sheet itself whole")
		var/obj/item/sheet_music/bad_sheet = new(locate(5, 4, 1))
		bad_sheet.set_music("Too Long", "Ada", 4, list(long_lines[4]))
		reader.l_hand = bad_sheet
		var/datum/song/before = fixed.song
		sheet_check(!sheet_music_read(fixed, reader, 1000) && fixed.song == before, "a sheet with nothing playable leaves the song as it was")
		var/obj/item/weapon/storage/songbook/book = new(locate(2, 2, 1))
		sheet_check(book.storage_slots == 12 && (/obj/item/sheet_music in book.can_hold), "a songbook keeps twelve sheets")
		sheet_probe_write(locate(8, 8, 1), null, null)
		sheet_probe_write(locate(10, 8, 1), "", "Untitled")
		sheet_probe_write(locate(12, 8, 1), "Evening Tune", "Evening Tune")
		sheet_probe_playback()
	catch(var/exception/e)
		sheet_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sheet_failures, "runtime_error" = sheet_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
