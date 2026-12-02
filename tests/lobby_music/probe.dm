// Run from the repository root with tests/ecology_spawning/run_linux.py . tests/lobby_music/probe.dm
/world
	hub = ""
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/lobby_music_probe_error

/world/Error(exception/e)
	lobby_music_probe_error = "[e] ([e.file]:[e.line])"

/world/New()
	OpenPort("none")
	var/list/failures = list()
	try
		var/datum/lobby_music_player/player = new
		player.songs = list()
		player.song_title = null
		if (!isnull(player.get_song()))
			failures += "an empty playlist returned a sound"
		player.song_title = "Fixture song:1"
		if (!isnull(player.get_song()))
			failures += "an absent title returned a sound"
		var/path = "fixture-song.ogg"
		fcopy('sound/music/dutch_anthem.ogg', path)
		player.songs[player.song_title] = path
		var/sound/music = player.get_song()
		if (!istype(music) || md5(music.file) != md5('sound/music/dutch_anthem.ogg'))
			failures += "the configured song was not returned"
	catch (var/exception/e)
		failures += "[e] ([e.file]:[e.line])"
	world.log << json_encode(failures)
	text2file(json_encode(list("failures" = failures.len, "runtime_error" = lobby_music_probe_error)), "result.json")
	del(world)
