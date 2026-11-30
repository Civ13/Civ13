// Instruments for the eras between the bone flute and the violin, and after.
// They play through the shared song player (instrument_song.dm) and reuse the
// samples of the nearest existing instrument: strings pluck the shamisen's
// samples, the cornet blows the trumpet's. Playing a song to its end lifts the
// listeners' mood like any other live music (sheet_music.dm).
// Sprites by Fable (icons/obj/era_instruments.dmi, tests/sprites/create_era_instruments.py).

/obj/item/shamisen/era
	icon = 'icons/obj/era_instruments.dmi'
	item_state = "shamisen"

/obj/item/shamisen/era/attack_self(mob/user as mob)
	instrument_open_held_panel(src, user, capitalize(name), "era_instrument", MAX_CHARS_PER_LINE)

/obj/item/shamisen/era/Topic(href, href_list)
	instrument_topic(src, usr, href_list, capitalize(name), "era_instrument", MAX_CHARS_PER_LINE)

/obj/item/shamisen/era/lyre
	name = "lyre"
	desc = "A tortoiseshell sound box with two curved arms and a crossbar, strung with gut. The instrument of the classical poets."
	icon_state = "lyre"

/obj/item/shamisen/era/lute
	name = "lute"
	desc = "A round-backed lute with its pegbox bent sharply back, for songs in hall and tavern."
	icon_state = "lute"

/obj/item/shamisen/era/harp
	name = "harp"
	desc = "A small frame harp with a carved pillar, played on the knee."
	icon_state = "harp"

/obj/item/shamisen/era/guitar
	name = "guitar"
	desc = "A waisted wooden guitar with a long fretted neck."
	icon_state = "guitar"

/obj/item/shamisen/era/banjo
	name = "banjo"
	desc = "A five-string banjo with a skin head stretched over a round drum."
	icon_state = "banjo"

/obj/item/trombone/cornet
	name = "cornet"
	desc = "A compact brass cornet with three piston valves, the voice of the town band."
	icon = 'icons/obj/era_instruments.dmi'
	icon_state = "cornet"
	item_state = "trombone"

/obj/item/trombone/cornet/attack_self(mob/user as mob)
	instrument_open_held_panel(src, user, "Cornet", "cornet", MAX_CHARS_PER_LINE)

/obj/item/trombone/cornet/Topic(href, href_list)
	instrument_topic(src, usr, href_list, "Cornet", "cornet", MAX_CHARS_PER_LINE)
