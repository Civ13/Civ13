// Shared song player and editor for the piano, violin, shamisen and trumpet.
// Each instrument keeps song, playing, help, edit and repeat vars and its own
// samples table (note name to .ogg); playnote(note) hands both to
// instrument_play_note. A structure plays while anchored; a held instrument
// plays while a living mob carries it.

// Notes run from C0 to B#9 (one past B9).
#define INSTRUMENT_SEMITONES 121
// The furthest a sample is retuned to stand in for a missing note.
#define INSTRUMENT_MAX_RETUNE 40
// Tiles a note carries.
#define INSTRUMENT_REACH 15
// Notes one instrument sounds together in one beat; the rest are dropped.
#define INSTRUMENT_CHORD_MAX 10
// Live notes (instrument_live_note) one player may play in a second.
#define INSTRUMENT_LIVE_RATE 20
// Entries kept in each of the caches below before they are cleared.
#define INSTRUMENT_BEAT_CACHE 64

var/global/list/instrument_sample_tables = list()
var/global/list/instrument_note_bases = list("C" = 0, "D" = 2, "E" = 4, "F" = 5, "G" = 7, "A" = 9, "B" = 11)
var/global/list/instrument_note_accidentals = list("b" = -1, "n" = 0, "#" = 1)
var/global/list/instrument_beats = null // "\ref[instrument]" = list(time, turf, listeners, notes)
var/global/list/instrument_live_windows = null // ckey = list(window start, notes)

// "C#3" -> semitones above C0, or null for anything that is not a note.
/// Converts a note name such as Cn3 to a semitone index. Returns null if the note is invalid.
/proc/instrument_note_semitone(note)
	if (!istext(note) || length(note) != 3)
		return null
	var/base = instrument_note_bases[copytext(note, 1, 2)]
	var/accidental = instrument_note_accidentals[copytext(note, 2, 3)]
	var/octave = text2num(copytext(note, 3, 4))
	if (isnull(base) || isnull(accidental) || isnull(octave))
		return null
	var/semitone = octave * 12 + base + accidental
	if (semitone < 0 || semitone >= INSTRUMENT_SEMITONES)
		return null
	return semitone

// The instrument's samples indexed by semitone + 1, built once per type.
/// Returns the semitone-indexed sound table for instrument I, building and caching it from samples on first use.
/proc/instrument_sample_table(obj/I, list/samples)
	var/list/table = instrument_sample_tables["[I.type]"]
	if (table)
		return table
	table = new /list(INSTRUMENT_SEMITONES)
	for (var/name in samples)
		var/semitone = instrument_note_semitone(name)
		if (!isnull(semitone))
			table[semitone + 1] = samples[name]
	instrument_sample_tables["[I.type]"] = table
	return table

// Plays one note to every player in earshot. A note without its own sample uses
// the nearest sample, retuned by changing its playback rate.
/// Plays note on instrument I using the nearest available sample, retuned if needed. Returns FALSE if it cannot play.
/proc/instrument_play_note(obj/I, note, list/samples)
	var/target = instrument_note_semitone(note)
	if (isnull(target))
		return FALSE
	var/list/table = instrument_sample_table(I, samples)
	var/soundfile
	var/shift = 0
	for (var/distance = 0 to INSTRUMENT_MAX_RETUNE)
		if (target - distance >= 0 && table[target - distance + 1])
			soundfile = table[target - distance + 1]
			shift = distance
			break
		if (target + distance < INSTRUMENT_SEMITONES && table[target + distance + 1])
			soundfile = table[target + distance + 1]
			shift = -distance
			break
	if (!soundfile)
		return FALSE
	var/turf/source = get_turf(I)
	if (!source)
		return FALSE
	sea_shanty_note(source) // a shanty aboard a ship (naval/crew_life.dm)
	var/list/listeners = instrument_listeners(I, source)
	if (!listeners)
		return FALSE // this beat already holds INSTRUMENT_CHORD_MAX notes
	listeners = instrument_amplified_listeners(I, source, listeners) // electric guitars (postwar_home.dm)
	var/frequency = shift ? 2 ** (shift / 12) : 0
	for (var/mob/M in listeners)
		M.playsound_local(source, soundfile, 100, shift != 0, frequency, 5)
	return TRUE

// Everyone in earshot of I for this beat. Every note of a chord is played in
// the same tick, so the hearers() scan runs once per beat, not once per note.
// Returns null once the beat already holds INSTRUMENT_CHORD_MAX notes.
/// Returns the list of mobs that hear a note from instrument I at source, or null when the chord limit is reached.
/proc/instrument_listeners(obj/I, turf/source)
	var/key = "\ref[I]"
	var/list/beat = LAZYACCESS(instrument_beats, key)
	if (beat && beat[1] == world.time && beat[2] == source)
		if (beat[4] >= INSTRUMENT_CHORD_MAX)
			return null
		beat[4]++
		return beat[3]
	// Beats from silent or deleted instruments are dropped wholesale.
	if (LAZYLEN(instrument_beats) > INSTRUMENT_BEAT_CACHE)
		instrument_beats = null
	var/list/heard = list()
	for (var/mob/M in hearers(INSTRUMENT_REACH, source))
		if (M.hears_instruments())
			heard += M
	LAZYSET(instrument_beats, key, list(world.time, source, heard, 1))
	return heard

// Only players are sent notes: a mob without a client has nothing to play them on.
/// Returns TRUE when this mob can hear instrument notes, which is true for mobs with a client.
/mob/proc/hears_instruments()
	return client != null

// MIDI note number (60 is middle C, C4) to a note name such as "C#4", or null
// outside the instrument range.
/// Converts a MIDI note number to an instrument note name. Returns null if out of range.
/proc/instrument_midi_note_name(number)
	if (!isnum(number) || number != round(number))
		return null
	var/semitone = number - 12
	if (semitone < 0 || semitone >= INSTRUMENT_SEMITONES)
		return null
	var/static/list/names = list("Cn", "C#", "Dn", "D#", "En", "Fn", "F#", "Gn", "G#", "An", "A#", "Bn")
	return names[semitone % 12 + 1] + "[round(semitone / 12)]"

// One note played live, for example from a MIDI keyboard. The single entry
// point for live input (its callers answer a client's request): only the one holding the instrument (or standing at
// a fixed one) may play it, at most INSTRUMENT_LIVE_RATE notes a second, and a
// chord is capped like a written song's.
/// Plays a single live MIDI note on instrument I for user. Returns TRUE when the note was played.
/proc/instrument_live_note(obj/I, mob/user, number)
	if (!I || !user || user.stat || user.restrained())
		return FALSE
	if (istype(I, /obj/structure))
		if (!in_range(I, user) || !instrument_ready(I, user))
			return FALSE
	else if (I.loc != user || !instrument_ready(I, user))
		return FALSE
	var/note = instrument_midi_note_name(number)
	if (!note)
		return FALSE
	var/key = user.ckey || "\ref[user]"
	var/list/window = LAZYACCESS(instrument_live_windows, key)
	if (!window || world.time >= window[1] + 10)
		if (LAZYLEN(instrument_live_windows) > INSTRUMENT_BEAT_CACHE)
			instrument_live_windows = null
		window = list(world.time, 0)
		LAZYSET(instrument_live_windows, key, window)
	if (window[2] >= INSTRUMENT_LIVE_RATE)
		return FALSE
	window[2]++
	I:playnote(note)
	return TRUE

/datum/song
	var/name = "Untitled"
	var/list/lines = new()
	var/tempo = 5

/// Returns TRUE when line_number is a valid line of this song.
/datum/song/proc/has_line(line_number)
	return line_number >= 1 && line_number <= lines.len

/// Returns TRUE when instrument I can be played by holder (anchored if a structure, otherwise held by a living mob).
/proc/instrument_ready(obj/I, atom/holder)
	if (istype(I, /obj/structure))
		return I.anchored
	return isliving(holder)

// Redraws the song panel for everyone using the instrument.
/// Refreshes the open instrument panel for everyone using instrument I.
/proc/instrument_refresh(obj/I)
	if (istype(I, /obj/structure))
		I.updateUsrDialog()
		return
	var/obj/item/held = I
	for (var/mob/M in viewers(1, I.loc))
		if (M.client && M.using_object == I)
			held.attack_self(M)

/// Plays instrument I's song line by line, honouring repeats, until it ends or is stopped.
/proc/instrument_playsong(obj/I)
	var/datum/song/song = I:song
	do
		var/cur_oct[7]
		var/cur_acc[7]
		for (var/i = TRUE to 7)
			cur_oct[i] = "3"
			cur_acc[i] = "n"

		for (var/line in song.lines)
			for (var/beat in splittext(lowertext(line), ","))
				var/list/notes = splittext(beat, "/")
				if (!notes || !notes.len)
					return
				for (var/note in splittext(notes[1], "-"))
					if (!I:playing || !instrument_ready(I, I.loc))
						I:playing = FALSE
						return
					if (length(note) == FALSE)
						continue
					var/cur_note = text2ascii(note) - 96
					if (cur_note < 1 || cur_note > 7)
						continue
					for (var/i=2 to length(note))
						var/ni = copytext(note,i,i+1)
						if (!text2num(ni))
							if (ni == "#" || ni == "b" || ni == "n")
								cur_acc[cur_note] = ni
							else if (ni == "s")
								cur_acc[cur_note] = "#" // so shift is never required
						else
							cur_oct[cur_note] = ni
					I:playnote(uppertext(copytext(note,1,2)) + cur_acc[cur_note] + cur_oct[cur_note])
				if (notes.len >= 2 && text2num(notes[2]))
					sleep(song.tempo / text2num(notes[2]))
				else
					sleep(song.tempo)
		// Played through: the listeners enjoyed it (sheet_music.dm).
		instrument_performance_heard(I)
		if (I:repeat > 0)
			I:repeat-- //Infinite loops are baaaad.
	while (I:repeat > 0)
	I:playing = FALSE
	if (istype(I, /obj/structure))
		I.updateUsrDialog()

/// Opens the instrument panel for user for a held instrument if they are able to use it.
/proc/instrument_open_held_panel(obj/item/instrument, mob/user, title, window, max_lines)
	if (!isliving(user) || user.stat || user.restrained() || user.lying)
		return
	user.set_using_object(instrument)
	instrument_panel(instrument, user, title, window, max_lines)

/// Builds and shows the instrument control panel to user.
/proc/instrument_panel(obj/I, mob/user, title, window, max_lines)
	var/datum/song/song = I:song
	var/dat = "<HEAD><TITLE>[title]</TITLE></HEAD><BODY>"

	if (song)
		if (song.lines.len > 0 && !(I:playing))
			dat += "<A href='?src=\ref[I];play=1'>Play Song</A><BR><BR>"
			dat += "<A href='?src=\ref[I];repeat=1'>Repeat Song: [I:repeat] times.</A><BR><BR>"
		if (I:playing)
			dat += "<A href='?src=\ref[I];stop=1'>Stop Playing</A><BR>"
			dat += "Repeats left: [I:repeat].<BR><BR>"
	if (!I:edit)
		dat += "<A href='?src=\ref[I];edit=2'>Show Editor</A><BR><BR>"
	else
		dat += "<A href='?src=\ref[I];edit=1'>Hide Editor</A><BR>"
		dat += "<A href='?src=\ref[I];newsong=1'>Start a New Song</A><BR>"
		dat += "<A href='?src=\ref[I];import=1'>Import a Song</A><BR>"
		// Sheet music (sheet_music.dm): write the song down, or play from a held sheet.
		dat += "<A href='?src=\ref[I];readsheet=1'>Play From Held Sheet Music</A><BR>"
		if (song && song.lines.len)
			dat += "<A href='?src=\ref[I];writesheet=1'>Write It Down on Held Paper</A><BR>"
		dat += "<BR>"
		if (song)
			var/calctempo = (10/song.tempo)*60
			dat += "Tempo : <A href='?src=\ref[I];tempo=10'>-</A><A href='?src=\ref[I];tempo=1'>-</A> [calctempo] BPM <A href='?src=\ref[I];tempo=-1'>+</A><A href='?src=\ref[I];tempo=-10'>+</A><BR><BR>"
			var/linecount = FALSE
			for (var/line in song.lines)
				linecount += 1
				dat += "Line [linecount]: [line] <A href='?src=\ref[I];deleteline=[linecount]'>Delete Line</A> <A href='?src=\ref[I];modifyline=[linecount]'>Modify Line</A><BR>"
			dat += "<A href='?src=\ref[I];newline=1'>Add Line</A><BR><BR>"
		if (I:help)
			dat += "<A href='?src=\ref[I];help=1'>Hide Help</A><BR>"
			dat += {"
					Lines are a series of chords, separated by commas (,), each with notes separated by hyphens (-).<br>
					Every note in a chord will play together, with chord timed by the tempo.<br>
					<br>
					Notes are played by the names of the note, and optionally, the accidental, and/or the octave number.<br>
					By default, every note is natural and in octave 3. Defining otherwise is remembered for each note.<br>
					Example: <i>C,D,E,F,G,A,B</i> will play a C major scale.<br>
					After a note has an accidental placed, it will be remembered: <i>C,C4,C,C3</i> is <i>C3,C4,C4,C3</i><br>
					Chords can be played simply by separating each note with a hyphon: <i>A-C#,Cn-E,E-G#,Gn-B</i><br>
					A pause may be denoted by an empty chord: <i>C,E,,C,G</i><br>
					To make a chord be a different time, end it with /x, where the chord length will be length<br>
					defined by tempo / x: <i>C,G/2,E/4</i><br>
					Combined, an example is: <i>E-E4/4,/2,G#/8,B/8,E3-E4/4</i>
					<br>
					Lines may be up to [MAX_CHARS_PER_LINE] characters.<br>
					A song may only contain up to [max_lines] lines.<br>
					"}
		else
			dat += "<A href='?src=\ref[I];help=2'>Show Help</A><BR>"
	dat += "</BODY></HTML>"
	show_browse(user, dat, "window=[window];size=700x300")
	onclose(user, window)

/// Prompts user for one song line and returns it HTML-encoded and truncated to the line limit.
/proc/instrument_prompt_for_line(mob/user, title, default_line)
	var/line = html_encode(player_input(user, "Enter your line: ", title, default_line, "text", null, TRUE))
	if (line && length(line) > MAX_CHARS_PER_LINE)
		line = copytext(line, TRUE, MAX_CHARS_PER_LINE)
	return line

/// Handles clicks in the instrument panel for user, such as play, stop, edit and sheet music actions.
/proc/instrument_topic(obj/I, mob/user, list/href_list, title, window, max_lines)
	if (!in_range(I, user) || !instrument_ready(I, user) || !user.canmove || user.restrained())
		show_browse(user, null, "window=[window];size=700x300")
		onclose(user, window)
		return

	var/datum/song/song = I:song
	if (href_list["newsong"])
		I:song = new /datum/song
	else if (href_list["readsheet"])
		sheet_music_read(I, user, max_lines)
	else if (href_list["writesheet"])
		sheet_music_write(I, user)
	else if (song)
		if (href_list["repeat"]) //Changing this from a toggle to a number of repeats to avoid infinite loops.
			if (I:playing) return //So that people can't keep adding to repeat. If the do it intentionally, it could result in the server crashing.
			I:repeat = round(Clamp(WWinput(user, "How many times do you want to repeat this piece? (maximum of 5 times)", "Repeats", 1, "num"), 0, 5))

		else if (href_list["tempo"])
			song.tempo += round(text2num(href_list["tempo"]))
			if (song.tempo < 1)
				song.tempo = TRUE

		else if (href_list["play"])
			I:playing = TRUE
			spawn() instrument_playsong(I)

		else if (href_list["newline"])
			var/newline = instrument_prompt_for_line(user, title, null)
			if (!newline)
				return
			if (song.lines.len > max_lines)
				return
			song.lines.Add(newline)

		else if (href_list["deleteline"])
			var/num = round(text2num(href_list["deleteline"]))
			if (!song.has_line(num))
				return
			song.lines.Cut(num, num+1)

		else if (href_list["modifyline"])
			var/num = round(text2num(href_list["modifyline"]),1)
			if (!song.has_line(num))
				return
			var/content = instrument_prompt_for_line(user, title, song.lines[num])
			if (!content)
				return
			if (!song.has_line(num))
				return
			song.lines[num] = content

		else if (href_list["stop"])
			I:playing = FALSE

		else if (href_list["help"])
			I:help = text2num(href_list["help"]) - 1

		else if (href_list["edit"])
			I:edit = text2num(href_list["edit"]) - 1

		else if (href_list["import"])
			var/t = ""
			do
				t = html_encode(player_input(user, "Please paste the entire song, formatted:", text("[]", I.name), t, "message", null, FALSE))
				if (!in_range(I, user))
					return

				if (length(t) >= MAX_CHARS_TOTAL)
					var/cont = WWinput(user, "Your song is too long! Would you like to continue editing it?", "Error", "Yes", list("Yes", "No"))
					if (cont == "No")
						break
			while (length(t) > MAX_CHARS_TOTAL)

			//split into lines
			spawn()
				var/list/lines = splittext(t, "\n")
				var/tempo = 5
				if (!lines || !lines.len)
					return
				if (copytext(lines[1],1,6) == "BPM: " && text2num(copytext(lines[1],6)))
					tempo = 600 / text2num(copytext(lines[1],6))
					lines.Cut(1,2)
				if (lines.len > max_lines)
					to_chat(user, "Too many lines!")
					lines.Cut(max_lines+1)
				var/linenum = TRUE
				for (var/l in lines)
					if (length(l) > MAX_CHARS_PER_LINE)
						to_chat(user, "Line [linenum] too long!")
						lines.Remove(l)
					else
						linenum++
				var/datum/song/imported = new /datum/song
				imported.lines = lines
				imported.tempo = tempo
				I:song = imported
				instrument_refresh(I)

	I.add_fingerprint(user)
	instrument_refresh(I)

#undef INSTRUMENT_SEMITONES
#undef INSTRUMENT_MAX_RETUNE
#undef INSTRUMENT_REACH
#undef INSTRUMENT_CHORD_MAX
#undef INSTRUMENT_LIVE_RATE
#undef INSTRUMENT_BEAT_CACHE
