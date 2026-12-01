// Instruments for the eras between the bone flute and the violin, and after.
// They play through the shared song player (instrument_song.dm) with their own
// samples, one every three semitones, rendered from the FluidR3 General MIDI
// SoundFont (MIT licence; sound/instruments-credits.txt) by
// tools/instrument_samples/render_soundfont_samples.py. The lyre shares the
// harp's samples. Playing a song to its end lifts the listeners' mood like any
// other live music (sheet_music.dm).
// Sprites by Fable (icons/obj/era_instruments.dmi, tests/sprites/create_era_instruments.py).

// Sample set name to its note name to .ogg table, filled on first use so the
// tables add nothing to the world's global initialiser.
var/global/list/era_instrument_sample_sets

/// Returns the cached note-to-sound table for the instrument sample set set_name, building it on first use.
/proc/era_instrument_samples(set_name)
	if (!era_instrument_sample_sets)
		era_instrument_sample_sets = list()
	var/list/samples = era_instrument_sample_sets[set_name]
	if (!samples)
		samples = era_instrument_sample_list(set_name)
		era_instrument_sample_sets[set_name] = samples
	return samples

/// Builds the note-to-sound table for the instrument sample set set_name.
/proc/era_instrument_sample_list(set_name)
	switch (set_name)
		if ("harp")
			return list(
				"Cn1" = 'sound/harp/Cn1.ogg',
				"Eb1" = 'sound/harp/Eb1.ogg',
				"Gb1" = 'sound/harp/Gb1.ogg',
				"An1" = 'sound/harp/An1.ogg',
				"Cn2" = 'sound/harp/Cn2.ogg',
				"Eb2" = 'sound/harp/Eb2.ogg',
				"Gb2" = 'sound/harp/Gb2.ogg',
				"An2" = 'sound/harp/An2.ogg',
				"Cn3" = 'sound/harp/Cn3.ogg',
				"Eb3" = 'sound/harp/Eb3.ogg',
				"Gb3" = 'sound/harp/Gb3.ogg',
				"An3" = 'sound/harp/An3.ogg',
				"Cn4" = 'sound/harp/Cn4.ogg',
				"Eb4" = 'sound/harp/Eb4.ogg',
				"Gb4" = 'sound/harp/Gb4.ogg',
				"An4" = 'sound/harp/An4.ogg',
				"Cn5" = 'sound/harp/Cn5.ogg',
				"Eb5" = 'sound/harp/Eb5.ogg',
				"Gb5" = 'sound/harp/Gb5.ogg',
				"An5" = 'sound/harp/An5.ogg',
				"Cn6" = 'sound/harp/Cn6.ogg',
				"Eb6" = 'sound/harp/Eb6.ogg',
				"Gb6" = 'sound/harp/Gb6.ogg',
				"An6" = 'sound/harp/An6.ogg',
				"Cn7" = 'sound/harp/Cn7.ogg')
		if ("lute")
			return list(
				"Cn2" = 'sound/lute/Cn2.ogg',
				"Eb2" = 'sound/lute/Eb2.ogg',
				"Gb2" = 'sound/lute/Gb2.ogg',
				"An2" = 'sound/lute/An2.ogg',
				"Cn3" = 'sound/lute/Cn3.ogg',
				"Eb3" = 'sound/lute/Eb3.ogg',
				"Gb3" = 'sound/lute/Gb3.ogg',
				"An3" = 'sound/lute/An3.ogg',
				"Cn4" = 'sound/lute/Cn4.ogg',
				"Eb4" = 'sound/lute/Eb4.ogg',
				"Gb4" = 'sound/lute/Gb4.ogg',
				"An4" = 'sound/lute/An4.ogg',
				"Cn5" = 'sound/lute/Cn5.ogg',
				"Eb5" = 'sound/lute/Eb5.ogg',
				"Gb5" = 'sound/lute/Gb5.ogg',
				"An5" = 'sound/lute/An5.ogg',
				"Cn6" = 'sound/lute/Cn6.ogg',
				"Eb6" = 'sound/lute/Eb6.ogg',
				"Gb6" = 'sound/lute/Gb6.ogg',
				"An6" = 'sound/lute/An6.ogg')
		if ("guitar")
			return list(
				"Cn2" = 'sound/guitar/Cn2.ogg',
				"Eb2" = 'sound/guitar/Eb2.ogg',
				"Gb2" = 'sound/guitar/Gb2.ogg',
				"An2" = 'sound/guitar/An2.ogg',
				"Cn3" = 'sound/guitar/Cn3.ogg',
				"Eb3" = 'sound/guitar/Eb3.ogg',
				"Gb3" = 'sound/guitar/Gb3.ogg',
				"An3" = 'sound/guitar/An3.ogg',
				"Cn4" = 'sound/guitar/Cn4.ogg',
				"Eb4" = 'sound/guitar/Eb4.ogg',
				"Gb4" = 'sound/guitar/Gb4.ogg',
				"An4" = 'sound/guitar/An4.ogg',
				"Cn5" = 'sound/guitar/Cn5.ogg',
				"Eb5" = 'sound/guitar/Eb5.ogg',
				"Gb5" = 'sound/guitar/Gb5.ogg',
				"An5" = 'sound/guitar/An5.ogg',
				"Cn6" = 'sound/guitar/Cn6.ogg',
				"Eb6" = 'sound/guitar/Eb6.ogg',
				"Gb6" = 'sound/guitar/Gb6.ogg',
				"An6" = 'sound/guitar/An6.ogg')
		if ("banjo")
			return list(
				"Cn3" = 'sound/banjo/Cn3.ogg',
				"Eb3" = 'sound/banjo/Eb3.ogg',
				"Gb3" = 'sound/banjo/Gb3.ogg',
				"An3" = 'sound/banjo/An3.ogg',
				"Cn4" = 'sound/banjo/Cn4.ogg',
				"Eb4" = 'sound/banjo/Eb4.ogg',
				"Gb4" = 'sound/banjo/Gb4.ogg',
				"An4" = 'sound/banjo/An4.ogg',
				"Cn5" = 'sound/banjo/Cn5.ogg',
				"Eb5" = 'sound/banjo/Eb5.ogg',
				"Gb5" = 'sound/banjo/Gb5.ogg',
				"An5" = 'sound/banjo/An5.ogg',
				"Cn6" = 'sound/banjo/Cn6.ogg',
				"Eb6" = 'sound/banjo/Eb6.ogg',
				"Gb6" = 'sound/banjo/Gb6.ogg',
				"An6" = 'sound/banjo/An6.ogg',
				"Cn7" = 'sound/banjo/Cn7.ogg')
		if ("cornet")
			return list(
				"Cn3" = 'sound/cornet/Cn3.ogg',
				"Eb3" = 'sound/cornet/Eb3.ogg',
				"Gb3" = 'sound/cornet/Gb3.ogg',
				"An3" = 'sound/cornet/An3.ogg',
				"Cn4" = 'sound/cornet/Cn4.ogg',
				"Eb4" = 'sound/cornet/Eb4.ogg',
				"Gb4" = 'sound/cornet/Gb4.ogg',
				"An4" = 'sound/cornet/An4.ogg',
				"Cn5" = 'sound/cornet/Cn5.ogg',
				"Eb5" = 'sound/cornet/Eb5.ogg',
				"Gb5" = 'sound/cornet/Gb5.ogg',
				"An5" = 'sound/cornet/An5.ogg',
				"Cn6" = 'sound/cornet/Cn6.ogg',
				"Eb6" = 'sound/cornet/Eb6.ogg',
				"Gb6" = 'sound/cornet/Gb6.ogg',
				"An6" = 'sound/cornet/An6.ogg')
	return list()

/obj/item/shamisen/era
	icon = 'icons/obj/era_instruments.dmi'
	item_state = "shamisen"
	var/sample_set = "harp"

/obj/item/shamisen/era/playnote(note)
	instrument_play_note(src, note, era_instrument_samples(sample_set))

/obj/item/shamisen/era/attack_self(mob/user as mob)
	instrument_open_held_panel(src, user, capitalize(name), "era_instrument", MAX_CHARS_PER_LINE)

/obj/item/shamisen/era/Topic(href, href_list)
	instrument_topic(src, usr, href_list, capitalize(name), "era_instrument", MAX_CHARS_PER_LINE)

/obj/item/shamisen/era/lyre
	name = "lyre"
	desc = "A tortoiseshell sound box with two curved arms and a crossbar, strung with gut. The instrument of the classical poets."
	icon_state = "lyre"
	sample_set = "harp"

/obj/item/shamisen/era/lute
	name = "lute"
	desc = "A round-backed lute with its pegbox bent sharply back, for songs in hall and tavern."
	icon_state = "lute"
	sample_set = "lute"

/obj/item/shamisen/era/harp
	name = "harp"
	desc = "A small frame harp with a carved pillar, played on the knee."
	icon_state = "harp"
	sample_set = "harp"

/obj/item/shamisen/era/guitar
	name = "guitar"
	desc = "A waisted wooden guitar with a long fretted neck."
	icon_state = "guitar"
	sample_set = "guitar"

/obj/item/shamisen/era/banjo
	name = "banjo"
	desc = "A five-string banjo with a skin head stretched over a round drum."
	icon_state = "banjo"
	sample_set = "banjo"

/obj/item/trombone/cornet
	name = "cornet"
	desc = "A compact brass cornet with three piston valves, the voice of the town band."
	icon = 'icons/obj/era_instruments.dmi'
	icon_state = "cornet"
	item_state = "trombone"

/obj/item/trombone/cornet/playnote(note)
	instrument_play_note(src, note, era_instrument_samples("cornet"))

/obj/item/trombone/cornet/attack_self(mob/user as mob)
	instrument_open_held_panel(src, user, "Cornet", "cornet", MAX_CHARS_PER_LINE)

/obj/item/trombone/cornet/Topic(href, href_list)
	instrument_topic(src, usr, href_list, "Cornet", "cornet", MAX_CHARS_PER_LINE)
