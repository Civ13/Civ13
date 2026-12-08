// Native probe for the shared note player (instrument_song.dm): a written song
// and a real MIDI file (ode_to_joy.mid, read into song_events.dm) are played on
// a piano, and every note is checked where it arrives - at each listener's
// playsound_local - for pitch, timing and count, with the chord and live-rate
// limits. Run: python3 tests/ecology_spawning/run_linux.py . tests/instrument_player/probe.dm 300
#include "song_events.dm"
#define INSTRUMENT_PROBE_CHORD 10
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 5
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/instrument_probe/New()
	return
/obj/structure/piano/instrument_probe/New()
	return // not processed: the probe stands in for a pianist

// A listener: records every note it is sent instead of playing it.
/mob/instrument_probe_ear
	var/list/heard = list()
	var/tmp/started = 0
/mob/instrument_probe_ear/hears_instruments()
	return TRUE
/mob/instrument_probe_ear/playsound_local(turf/turf_source, soundin, vol, vary, frequency, falloff, is_global)
	heard += list(list(world.time - started, ip_pitch(soundin, vary ? frequency : 0)))
/mob/instrument_probe_player/restrained()
	return FALSE

var/ip_failures = 0
var/ip_runtime_error = FALSE
var/list/ip_sample_notes = null
var/obj/structure/piano/ip_piano = null
/proc/ip_check(condition, label)
	if (!condition)
		ip_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ip_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// The MIDI number a listener hears: the sample's own note, retuned.
/proc/ip_pitch(soundfile, frequency)
	if (!ip_sample_notes)
		ip_sample_notes = list()
		var/list/samples = ip_piano.samples
		for (var/name in samples)
			ip_sample_notes["[samples[name]]"] = instrument_note_semitone(name) + 12
	var/base = ip_sample_notes["[soundfile]"]
	if (isnull(base))
		return "unknown [soundfile]"
	return base + (frequency ? round(12 * log(2, frequency), 1) : 0)

/proc/ip_text(list/events)
	var/list/parts = list()
	for (var/list/E in events)
		parts += "[E[1]]:[E[2]]"
	return jointext(parts, " ")

// Sorted copy, so notes of one chord compare in any order.
/proc/ip_sorted(list/events)
	var/list/keys = list()
	for (var/list/E in events)
		keys += "[num2text(E[1], 8)]:[num2text(E[2], 8)]"
	return sortList(keys)

/world/New()
	OpenPort("none")
	sleep(1)
	try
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
		map = new /obj/map_metadata/instrument_probe
		fps = 20
		sleep(10) // let the new tick length settle before timing anything
		ip_run()
	catch(var/exception/e)
		ip_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ip_failures, "runtime_error" = ip_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ip_run()
	var/obj/structure/piano/instrument_probe/piano = new(locate(3, 3, 1))
	ip_piano = piano
	var/mob/instrument_probe_player/player = new(locate(4, 3, 1))
	var/mob/instrument_probe_ear/near = new(locate(5, 3, 1))
	var/mob/instrument_probe_ear/far = new(locate(17, 3, 1)) // 14 tiles: in earshot
	var/mob/instrument_probe_ear/out = new(locate(20, 3, 1)) // 17 tiles: out of earshot
	var/list/ears = list(near, far, out)

	// 1. A written song: Ode to Joy with a chord on each bar, a beat of 6 deciseconds.
	var/datum/song/song = new
	song.tempo = 6
	song.lines = list("E4-C3-E3-G3,E4,F4,G4,G4-G2-B2-D3,F4,E4,D4,C4-C3-E3-G3,C4,D4,E4,E4-G2-B2-D3,D4,D4")
	var/list/written = list(
		list(0, 64), list(0, 48), list(0, 52), list(0, 55), list(6, 64), list(12, 65), list(18, 67),
		list(24, 67), list(24, 43), list(24, 47), list(24, 50), list(30, 65), list(36, 64), list(42, 62),
		list(48, 60), list(48, 48), list(48, 52), list(48, 55), list(54, 60), list(60, 62), list(66, 64),
		list(72, 64), list(72, 43), list(72, 47), list(72, 50), list(78, 62), list(84, 62))
	piano.song = song
	piano.playing = TRUE
	piano.repeat = 0
	for (var/mob/instrument_probe_ear/E in ears)
		E.heard = list()
		E.started = world.time
	instrument_playsong(piano, piano.playback_generation)
	ip_check(near.heard.len == written.len, "written song: all [written.len] notes reach the near listener (got [near.heard.len])")
	ip_check(ip_sorted(near.heard) ~= ip_sorted(written), "written song: right pitches at the right times: [ip_text(near.heard)]")
	ip_check(ip_sorted(far.heard) ~= ip_sorted(written), "written song: the listener 14 tiles away hears the same notes")
	ip_check(!out.heard.len, "written song: nobody hears it 17 tiles away")

	// 2. The MIDI file, note by note through the live entry point, on its own clock.
	var/list/midi = instrument_probe_midi_events()
	for (var/mob/instrument_probe_ear/E in ears)
		E.heard = list()
		E.started = world.time
	var/start = world.time
	var/refused = 0
	for (var/list/event in midi)
		var/wait = start + event[1] - world.time
		if (wait > 0)
			sleep(wait)
		if (!instrument_live_note(piano, player, event[2]))
			refused++
	ip_check(!refused, "MIDI song: no note refused ([refused] of [midi.len])")
	ip_check(near.heard.len == midi.len, "MIDI song: all [midi.len] notes arrive (got [near.heard.len])")
	ip_check(ip_sorted(near.heard) ~= ip_sorted(midi), "MIDI song: right pitches at the right times: [ip_text(near.heard)]")
	ip_check(ip_sorted(far.heard) ~= ip_sorted(midi), "MIDI song: the far listener hears it too")
	ip_check(!out.heard.len, "MIDI song: nobody hears it out of earshot")

	// 3. Limits: 15 keys pressed together sound 10.
	sleep(20)
	for (var/mob/instrument_probe_ear/E in ears)
		E.heard = list()
		E.started = world.time
	var/accepted = 0
	for (var/n in 48 to 62)
		if (instrument_live_note(piano, player, n))
			accepted++
	ip_check(near.heard.len == INSTRUMENT_PROBE_CHORD, "a 15-note chord sounds [INSTRUMENT_PROBE_CHORD] notes (got [near.heard.len], [accepted] accepted)")

	// 4. 30 notes inside one second, 3 a tick: 20 are played.
	sleep(20)
	near.heard = list()
	accepted = 0
	for (var/i in 1 to 10)
		for (var/n in list(60, 64, 67))
			if (instrument_live_note(piano, player, n))
				accepted++
		sleep(world.tick_lag)
	ip_check(accepted == 20 && near.heard.len == 20, "30 notes in a second: 20 played (accepted [accepted], heard [near.heard.len])")

	// 5. After the second, playing resumes; out-of-range keys and a stranger are refused.
	sleep(10)
	ip_check(instrument_live_note(piano, player, 60), "a new second accepts notes again")
	ip_check(!instrument_live_note(piano, player, 11) && !instrument_live_note(piano, player, 133), "keys outside C0-B#9 are refused")
	var/mob/instrument_probe_player/stranger = new(locate(10, 3, 1))
	ip_check(!instrument_live_note(piano, stranger, 60), "someone away from the piano cannot play it")

	// 6. MIDI keyboards (instrument_midi.dm): the launcher's join key, its hash
	// and the note topic. A probe cannot connect a client, so the topic route is
	// checked for an unknown key. World topics arrive without the leading "?".
	var/midi_key = "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_abcde"
	ip_check(midi_key_from_topic("civ13_voice=x&civ13_midi=[midi_key]") == midi_key, "a join link's MIDI key is read")
	ip_check(isnull(midi_key_from_topic("civ13_midi=short")) && isnull(midi_key_from_topic("civ13_midi=[midi_key]%26admin")), "malformed MIDI keys are ignored")
	ip_check(midi_poll_id(midi_key) == "2f40c731c97ed46a52538a773fa4349ecdd8291b", "the MIDI poll id matches the launcher's sha1")
	ip_check(midi_notes_from_text("60,64,67") ~= list(60, 64, 67), "a chord topic gives its notes")
	ip_check(midi_notes_from_text("60,abc,128,064,-1,61") ~= list(60, 61), "bad note numbers are dropped")
	ip_check(length(midi_notes_from_text("40,41,42,43,44,45,46,47,48,49,50,51")) == 10, "one topic carries at most 10 notes")
	var/midi_answer = world.Topic("civ13_midi=[midi_poll_id(midi_key)]&n=60", "127.0.0.1:1")
	ip_check(midi_answer == "-1", "a key this world does not know answers -1 (got [json_encode(midi_answer)])")
	ip_check(world.Topic("civ13_midi=nothex&n=60", "127.0.0.1:1") == "", "a malformed MIDI topic gets nothing")
	ip_check(isnull(midi_instrument_for(player)), "a mob that is not alive has no instrument to play")
