// Sheet music (home decoration plan, phase 4, C9; Val 2026-11-16). A song
// made in an instrument's song editor (instrument_song.dm) can be written down
// on a blank sheet of paper, read back into any instrument by anyone holding
// the sheet, and copied by hand onto more blank paper. A songbook keeps up to
// twelve sheets. A song played through to its end lifts the mood of the people
// listening, though not the player's own. Art by Fable
// (icons/obj/sheet_music.dmi: sheet_music, songbook;
// tests/sprites/create_sheet_music.py).

#define SHEET_MUSIC_TITLE_MAX 40
#define SHEET_MUSIC_COPY_TIME 50
#define PERFORMANCE_MOOD 3
#define PERFORMANCE_GAP 12000 // at most once in twenty minutes for each listener
#define PERFORMANCE_MIN_CHORDS 16 // a tune, not a few notes
#define PERFORMANCE_REACH 7

/obj/item/sheet_music
	name = "sheet music"
	desc = "A sheet of paper with a song written on it in notes. Use it on an instrument's song panel to play from it."
	icon = 'icons/obj/sheet_music.dmi'
	icon_state = "sheet_music"
	w_class = ITEM_SIZE_TINY
	flammable = TRUE
	value = 1
	var/music_title = "Untitled"
	var/music_composer = null
	var/music_tempo = 5
	var/list/music_lines = list()

// A blank, plain sheet of paper that music can be written on.
/// Returns TRUE when I is a plain blank sheet of paper with no text or stamps.
/proc/sheet_music_blank_paper(obj/item/I)
	var/obj/item/weapon/paper/P = I
	return istype(P) && P.type == /obj/item/weapon/paper && !length(P.info) && !length(P.stamps)

// The blank paper in either of the user's hands, or null.
/// Returns the blank paper held in either hand of user, or null if none.
/proc/sheet_music_held_paper(mob/user)
	for (var/obj/item/I in list(user.l_hand, user.r_hand))
		if (sheet_music_blank_paper(I))
			return I
	return null

/// Returns the sheet music with written lines held in either hand of user, or null if none.
/proc/sheet_music_held_sheet(mob/user)
	for (var/obj/item/sheet_music/S in list(user.l_hand, user.r_hand))
		if (S.music_lines.len)
			return S
	return null

/// Cleans a typed sheet music title into a single trimmed line. Returns null if text is not valid text.
/proc/sheet_music_clean_title(text)
	if (!istext(text))
		return null
	text = trim(replacetext(text, "\n", " "))
	if (!length(text))
		return null
	return sanitize(copytext(text, 1, SHEET_MUSIC_TITLE_MAX + 1), SHEET_MUSIC_TITLE_MAX)

/// Sets the sheet's title, composer, tempo and lines of music, and renames it.
/obj/item/sheet_music/proc/set_music(title, composer, tempo, list/lines)
	music_title = sheet_music_clean_title(title) || "Untitled"
	music_composer = composer
	music_tempo = isnum(tempo) ? max(1, round(tempo)) : 5
	music_lines = islist(lines) ? lines.Copy() : list()
	name = "sheet music ([music_title])"

/obj/item/sheet_music/attack_self(mob/user)
	var/list/dat = list("<h3>[music_title]</h3>")
	if (music_composer)
		dat += "<p><i>Written by [music_composer]</i></p>"
	dat += "<p>[round((10 / music_tempo) * 60)] beats a minute</p><p style='font-family:monospace'>"
	for (var/line in music_lines)
		dat += "[line]<br>"
	dat += "</p>"
	show_browse(user, jointext(dat, ""), "window=sheet_music;size=520x360")
	onclose(user, "sheet_music")

/obj/item/sheet_music/examine(mob/user)
	..()
	to_chat(user, "It holds [music_lines.len] line\s of \"[music_title]\"[music_composer ? ", written by [music_composer]" : ""].")

// Copying by hand: a blank sheet of paper used on the music.
/obj/item/sheet_music/attackby(obj/item/W, mob/user)
	if (!sheet_music_blank_paper(W))
		return ..()
	if (!music_lines.len)
		to_chat(user, SPAN_WARNING("There is nothing on \the [src] to copy."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You start copying \"[music_title]\" out by hand."))
	if (!do_after(user, SHEET_MUSIC_COPY_TIME, src) || QDELETED(W) || W.loc != user || !sheet_music_blank_paper(W))
		return TRUE
	var/obj/item/sheet_music/copy = new(get_turf(user))
	copy.set_music(music_title, music_composer, music_tempo, music_lines)
	qdel(W)
	user.put_in_hands(copy)
	to_chat(user, SPAN_NOTICE("You copy out \"[music_title]\"."))
	return TRUE

// --- The instrument's song panel (instrument_song.dm) ---------------------------

// Writes the instrument's song onto blank paper held by the user.
/// Writes the song currently on instrument I onto blank paper held by user, turning it into sheet music.
/proc/sheet_music_write(obj/I, mob/user)
	var/datum/song/song = I:song
	if (!song || !song.lines.len)
		to_chat(user, SPAN_WARNING("There is no song to write down yet."))
		return FALSE
	var/obj/item/weapon/paper/P = sheet_music_held_paper(user)
	if (!P)
		to_chat(user, SPAN_WARNING("Hold a blank sheet of paper to write the music on."))
		return FALSE
	var/title = player_input(user, "What is the song called?", "Sheet music", song.name == "Untitled" ? "" : song.name, "text", null, TRUE)
	if (isnull(title))
		return FALSE
	if (QDELETED(P) || P.loc != user || !sheet_music_blank_paper(P) || !in_range(I, user))
		return FALSE
	var/obj/item/sheet_music/S = new(get_turf(user))
	S.set_music(title, user.real_name, song.tempo, song.lines)
	song.name = S.music_title
	qdel(P)
	user.put_in_hands(S)
	to_chat(user, SPAN_NOTICE("You write \"[S.music_title]\" down on the paper."))
	return TRUE

// Sets the music on a held sheet up on the instrument. A sheet written on
// another instrument keeps only what this one can hold: at most max_lines lines
// of at most MAX_CHARS_PER_LINE characters, the same limits as an imported song.
/// Loads the held sheet music into instrument I so user can play from it, up to max_lines lines.
/proc/sheet_music_read(obj/I, mob/user, max_lines)
	var/obj/item/sheet_music/S = sheet_music_held_sheet(user)
	if (!S)
		to_chat(user, SPAN_WARNING("Hold sheet music to play from it."))
		return FALSE
	if (I:playing)
		return FALSE
	var/list/lines = list()
	for (var/line in S.music_lines)
		if (length(line) <= MAX_CHARS_PER_LINE)
			lines += line
	if (isnum(max_lines) && lines.len > max_lines)
		lines.Cut(max_lines + 1)
	if (!lines.len)
		to_chat(user, SPAN_WARNING("This instrument cannot play anything on that sheet."))
		return FALSE
	var/datum/song/song = new /datum/song
	song.name = S.music_title
	song.tempo = S.music_tempo
	song.lines = lines
	I:song = song
	if (lines.len < S.music_lines.len)
		to_chat(user, SPAN_NOTICE("You set up the music for \"[S.music_title]\", but only [lines.len] of its [S.music_lines.len] line\s fit this instrument."))
	else
		to_chat(user, SPAN_NOTICE("You set up the music for \"[S.music_title]\"."))
	return TRUE

// The chords in a song: a tune worth listening to has PERFORMANCE_MIN_CHORDS.
/// Returns the number of chords in the given song, or 0 if there is no song.
/proc/sheet_music_chords(datum/song/song)
	. = 0
	if (!song)
		return
	for (var/line in song.lines)
		. += length(splittext(line, ","))

// A song played to its end lifts the listeners' mood (instrument_playsong).
/// Returns a measure of how well instrument I's song can be heard as a performance, or 0 if it has too few chords.
/proc/instrument_performance_heard(obj/I)
	var/datum/song/song = I:song
	if (sheet_music_chords(song) < PERFORMANCE_MIN_CHORDS)
		return 0
	var/turf/source = get_turf(I)
	if (!source)
		return 0
	var/mob/player = istype(I, /obj/structure) ? null : I.loc
	. = 0
	for (var/mob/living/human/H in hearers(PERFORMANCE_REACH, source))
		if (H == player || !H.client || H.ear_deaf)
			continue
		if (H.mood_leisure("live music", PERFORMANCE_MOOD, PERFORMANCE_GAP))
			.++

// --- Songbooks -------------------------------------------------------------------

/obj/item/weapon/storage/songbook
	name = "songbook"
	desc = "A bound book for keeping sheet music."
	icon = 'icons/obj/sheet_music.dmi'
	icon_state = "songbook"
	w_class = ITEM_SIZE_SMALL
	can_hold = list(/obj/item/sheet_music)
	storage_slots = 12
	max_storage_space = 12
	flammable = TRUE
	use_sound = null

#undef SHEET_MUSIC_TITLE_MAX
#undef SHEET_MUSIC_COPY_TIME
#undef PERFORMANCE_MOOD
#undef PERFORMANCE_GAP
#undef PERFORMANCE_MIN_CHORDS
#undef PERFORMANCE_REACH
