// Visual signalling: messages sent by sight between the signal fire and the
// telegraph or radio.
//
// - Signal flags (Wagons & Ships, 1713): a set of naval flags. Hoist one of
//   the standard signals, or spell out a short message a flag at a time.
// - Semaphore tower (Optics & Instruments, 1713): an optical telegraph. Its
//   operator spells a message on the arms and every other tower within sight
//   reads it; the crew there can pass it on down the line. Daylight only.
// - Heliograph (Field Artillery, 1873): a mirror on a tripod that flashes
//   morse with the sun. Reaches a long way, but only while the sun is up.
// - Signal lamp (Electricity, 1903): a shuttered lamp that flashes morse by
//   day or night.
//
// Everyone awake under the open sky on the same level within range reads the
// signal and learns which way it came from (signal_fires.dm helpers). Holding
// binoculars doubles how far flags, lamps and heliographs can be read.
// Sprites by Fable (icons/obj/visual_signals.dmi,
// icons/obj/structures/semaphore_tower.dmi; tests/sprites/create_visual_signals.py).

#define VSIGNAL_MAX_LENGTH 60
#define VSIGNAL_FLAG_RANGE 40
#define VSIGNAL_LAMP_RANGE 60
#define VSIGNAL_HELIO_RANGE 200
#define VSIGNAL_TOWER_RANGE 120
#define VSIGNAL_TOWER_WATCH 7 // tiles from a receiving tower where its crew reads the arms
#define VSIGNAL_FLAG_CHAR_TIME 5 // deciseconds to hoist one flag of a spelled message
#define VSIGNAL_FLASH_CHAR_TIME 3 // deciseconds to flash one letter in morse
#define VSIGNAL_TOWER_CHAR_TIME 4 // deciseconds to set the arms for one letter
#define VSIGNAL_TOWER_LOG 10

// The standard flag signals: name -> what the hoist means.
/// Returns the list of signal flag names mapped to the message each one shows.
/proc/visual_signal_flag_codes()
	return list(
		"Heave to" = "heave to",
		"Need assistance" = "I need assistance",
		"Keep clear" = "danger, keep clear",
		"Follow me" = "follow me",
		"Enemy in sight" = "enemy in sight",
		"Request a pilot" = "I require a pilot",
		"Man overboard" = "man overboard",
		"Fire aboard" = "I am on fire",
		"Disease aboard" = "I have disease aboard, keep away",
		"All well" = "all is well",
		"Request parley" = "I wish to parley",
		"Surrender" = "I surrender")

// Whether the sun is up enough to signal by daylight.
/// Returns TRUE when it is currently daylight, so visual signals can be seen.
/proc/visual_signal_daylight()
	return !(time_of_day in list("Evening", "Night", "Dark Night"))

/// Returns TRUE when the human H holds binoculars in either hand.
/proc/visual_signal_holds_glass(mob/living/human/H)
	return istype(H.l_hand, /obj/item/weapon/attachment/scope/adjustable/binoculars) || istype(H.r_hand, /obj/item/weapon/attachment/scope/adjustable/binoculars)

/// Sanitizes signal text to the maximum length. Returns null when nothing is left.
/proc/visual_signal_clean(text)
	text = sanitize(text, VSIGNAL_MAX_LENGTH)
	return length(text) ? text : null

// Shows a signal from source to every watcher in range. Returns how many
// read it (the sender is told separately). glass_doubles: binoculars help.
/// Sends the message what to nearby humans who can see source under open sky. Returns how many received it.
/proc/visual_signal_send(atom/source, mob/sender, what, range, glass_doubles = TRUE)
	. = 0
	var/turf/T = get_turf(source)
	if (!T || !what)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (!H.client && !agent_characters[H])
			continue
		if (H == sender || H.z != T.z || !signal_fire_can_see(H) || !signal_fire_open_sky(H))
			continue
		var/reach = range
		if (glass_doubles && visual_signal_holds_glass(H))
			reach *= 2
		var/dist = signal_fire_flat_dist(H, T)
		if (dist > reach)
			continue
		to_chat(H, "<b>[signal_fire_bearing(get_turf(H), T)], [what]</b>")
		.++

/// Tells user whether anyone was in sight to read their signal.
/proc/visual_signal_report(mob/user, readers)
	to_chat(user, SPAN_NOTICE(readers ? "Someone out there can read it." : "Nobody seems to be in sight to read it right now."))

// Ask for a short message. Returns the cleaned text or null.
/// Asks user for the text of a signal and returns it cleaned, or null.
/proc/visual_signal_ask(mob/user, title)
	return visual_signal_clean(player_input(user, "What do you send? (up to [VSIGNAL_MAX_LENGTH] letters)", title, null, "text", null, TRUE))

/////////////////////////////////////////////////////////////////////////////
// Signal flags

/obj/item/signal_flags
	name = "set of signal flags"
	desc = "A roll of coloured naval signal flags on a short staff. Hoist a standard signal or spell out a short message flag by flag; anyone in sight under the open sky reads it."
	icon = 'icons/obj/visual_signals.dmi'
	icon_state = "signal_flags"
	w_class = ITEM_SIZE_SMALL
	force = 2
	throwforce = 2
	var/tmp/busy = FALSE

/obj/item/signal_flags/attack_self(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || busy)
		return
	if (!signal_fire_open_sky(user))
		to_chat(user, SPAN_WARNING("Nobody could see flags in here. Go out under the open sky."))
		return
	var/list/choices = visual_signal_flag_codes().Copy()
	choices += "Spell a message"
	var/choice = player_input(user, "Which signal do you hoist?", name, null, "anything", choices, TRUE)
	if (!choice || QDELETED(src) || user.incapacitated() || !(src in user))
		return
	var/meaning
	if (choice == "Spell a message")
		meaning = visual_signal_ask(user, name)
		if (!meaning)
			return
		busy = TRUE
		user.visible_message("[user] starts running up signal flags one after another.", SPAN_NOTICE("You start spelling out the message in flags."))
		var/done = do_after(user, length(meaning) * VSIGNAL_FLAG_CHAR_TIME, src)
		busy = FALSE
		if (!done || QDELETED(src) || !(src in user))
			return
		meaning = "\"[meaning]\""
	else
		meaning = visual_signal_flag_codes()[choice]
		if (!do_after(user, 20, src) || QDELETED(src) || !(src in user))
			return
	user.visible_message("<b>[user]</b> hoists signal flags: [meaning].", SPAN_NOTICE("You hoist the flags: [meaning]."))
	visual_signal_report(user, visual_signal_send(user, user, "signal flags read: [meaning]", VSIGNAL_FLAG_RANGE))
	player_activity.feature_used(user, "signal_flags")

/obj/item/signal_flags/examine(mob/user)
	..()
	to_chat(user, "Flags are read about [VSIGNAL_FLAG_RANGE] tiles away under the open sky, twice as far through binoculars.")

/////////////////////////////////////////////////////////////////////////////
// Heliograph and signal lamp: morse flashed by sun or lamp

/obj/item/flash_signaller
	name = "flash signaller"
	w_class = ITEM_SIZE_NORMAL
	force = 4
	throwforce = 4
	var/signal_range = VSIGNAL_LAMP_RANGE
	var/needs_sun = FALSE
	var/flash_state = null
	var/flash_noun = "lamp"
	var/tmp/busy = FALSE

/obj/item/flash_signaller/after_load()
	..()
	// A saved sprite can show a flash even though the sending action is gone.
	if (flash_state && icon_state == flash_state)
		icon_state = initial(icon_state)

/obj/item/flash_signaller/attack_self(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || busy)
		return
	if (!signal_fire_open_sky(user))
		to_chat(user, SPAN_WARNING("You need the open sky around you to be seen."))
		return
	if (needs_sun && !visual_signal_daylight())
		to_chat(user, SPAN_WARNING("\The [src] needs the sun to flash with."))
		return
	var/msg = visual_signal_ask(user, name)
	if (!msg || QDELETED(src) || user.incapacitated() || !(src in user))
		return
	if (needs_sun && !visual_signal_daylight())
		to_chat(user, SPAN_WARNING("The sun has gone."))
		return
	busy = TRUE
	icon_state = flash_state
	user.visible_message("[user] starts flashing \the [src].", SPAN_NOTICE("You start flashing the message in morse."))
	var/done = do_after(user, length(msg) * VSIGNAL_FLASH_CHAR_TIME, src)
	busy = FALSE
	icon_state = initial(icon_state)
	if (!done || QDELETED(src) || !(src in user))
		return
	if (needs_sun && !visual_signal_daylight())
		to_chat(user, SPAN_WARNING("It got too dark to finish flashing the message."))
		return
	visual_signal_report(user, visual_signal_send(user, user, "a flashing [flash_noun] spells: \"[msg]\"", signal_range))
	player_activity.feature_used(user, "[initial(name)]")

/obj/item/flash_signaller/examine(mob/user)
	..()
	to_chat(user, "Its flashes are read about [signal_range] tiles away under the open sky[needs_sun ? " while the sun is up" : ""], twice as far through binoculars.")

/obj/item/flash_signaller/heliograph
	name = "heliograph"
	desc = "A mirror on a folding tripod that flashes morse with the sun. Read a very long way off, but useless once the sun is down."
	icon = 'icons/obj/visual_signals.dmi'
	icon_state = "heliograph"
	flash_state = "heliograph_flash"
	flash_noun = "mirror"
	signal_range = VSIGNAL_HELIO_RANGE
	needs_sun = TRUE

/obj/item/flash_signaller/signal_lamp
	name = "signal lamp"
	desc = "A shuttered electric lamp with a sight on top, for flashing morse by day or night."
	icon = 'icons/obj/visual_signals.dmi'
	icon_state = "signal_lamp"
	flash_state = "signal_lamp_on"
	flash_noun = "lamp"
	signal_range = VSIGNAL_LAMP_RANGE

/////////////////////////////////////////////////////////////////////////////
// Semaphore tower (optical telegraph)

/obj/structure/semaphore_tower
	name = "semaphore tower"
	desc = "An optical telegraph: a mast with a pivoting beam and arms. Its crew spells messages letter by letter, and every other tower within sight reads them. Daylight only."
	icon = 'icons/obj/structures/semaphore_tower.dmi'
	icon_state = "semaphore_tower"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = TRUE
	var/tmp/busy = FALSE
	var/tmp/list/received = null // recent messages read from other towers, newest last

/// Returns the list of other semaphore towers in sight within tower range.
/obj/structure/semaphore_tower/proc/towers_in_sight()
	. = list()
	var/turf/T = get_turf(src)
	if (!T || !signal_fire_open_sky(T))
		return
	for (var/obj/structure/semaphore_tower/O in semaphore_towers)
		if (O == src || QDELETED(O) || O.z != T.z || !signal_fire_open_sky(O))
			continue
		if (signal_fire_flat_dist(O, T) <= VSIGNAL_TOWER_RANGE)
			. += O

/obj/structure/semaphore_tower/New()
	..()
	LAZYADD(semaphore_towers, src)

/obj/structure/semaphore_tower/after_load()
	..()
	if (icon_state == "semaphore_tower_signalling")
		icon_state = initial(icon_state)

/obj/structure/semaphore_tower/Destroy()
	LAZYREMOVE(semaphore_towers, src)
	return ..()

/obj/structure/semaphore_tower/attack_hand(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || busy)
		return
	var/list/choices = list("Send a message")
	if (LAZYLEN(received))
		choices += "Pass on the last message"
		choices += "Read the log"
	var/choice = choices.len == 1 ? choices[1] : player_input(user, "What do you do at the tower?", name, null, "anything", choices, TRUE)
	if (!choice || user.incapacitated() || !Adjacent(user))
		return
	switch (choice)
		if ("Read the log")
			for (var/list/entry in received)
				to_chat(user, entry["line"])
			return
		if ("Pass on the last message")
			send(user, received[received.len]["text"])
		if ("Send a message")
			var/msg = visual_signal_ask(user, name)
			if (msg)
				send(user, msg)

/// Has user send the message msg with the tower arms, letter by letter. Needs open sky and daylight.
/obj/structure/semaphore_tower/proc/send(mob/living/human/user, msg)
	if (!signal_fire_open_sky(src))
		to_chat(user, SPAN_WARNING("The arms are under a roof. Nobody could see them."))
		return
	if (!visual_signal_daylight())
		to_chat(user, SPAN_WARNING("It is too dark for the next tower to read the arms."))
		return
	busy = TRUE
	icon_state = "semaphore_tower_signalling"
	user.visible_message("[user] works the levers of \the [src], swinging its arms.", SPAN_NOTICE("You start setting the arms, letter by letter."))
	var/done = do_after(user, length(msg) * VSIGNAL_TOWER_CHAR_TIME, src)
	busy = FALSE
	icon_state = initial(icon_state)
	if (!done || QDELETED(src))
		return
	if (!visual_signal_daylight())
		to_chat(user, SPAN_WARNING("It got too dark for the next tower to read the message."))
		return
	var/list/towers = towers_in_sight()
	for (var/obj/structure/semaphore_tower/O in towers)
		O.receive(src, msg)
	to_chat(user, SPAN_NOTICE(towers.len ? "[towers.len] tower\s in sight can read the arms." : "No other tower is within sight to read it."))
	player_activity.feature_used(user, "semaphore_tower")

/// Receives the message msg from the tower from, logging it and telling humans who can see.
/obj/structure/semaphore_tower/proc/receive(obj/structure/semaphore_tower/from, msg)
	var/bearing = signal_fire_bearing(get_turf(src), get_turf(from))
	var/line = "<b>The tower [bearing] signals: \"[msg]\"</b>"
	LAZYINITLIST(received)
	received += list(list("text" = msg, "line" = line))
	if (received.len > VSIGNAL_TOWER_LOG)
		received.Cut(1, 2)
	for (var/mob/living/human/H in range(VSIGNAL_TOWER_WATCH, src))
		if (signal_fire_can_see(H) && signal_fire_open_sky(H))
			to_chat(H, line)

/obj/structure/semaphore_tower/examine(mob/user)
	..()
	to_chat(user, "Towers within [VSIGNAL_TOWER_RANGE] tiles under the open sky read each other by day. Use it to send a message, pass on the last one received, or read the log.")

var/global/list/semaphore_towers = null

#undef VSIGNAL_MAX_LENGTH
#undef VSIGNAL_FLAG_RANGE
#undef VSIGNAL_LAMP_RANGE
#undef VSIGNAL_HELIO_RANGE
#undef VSIGNAL_TOWER_RANGE
#undef VSIGNAL_TOWER_WATCH
#undef VSIGNAL_FLAG_CHAR_TIME
#undef VSIGNAL_FLASH_CHAR_TIME
#undef VSIGNAL_TOWER_CHAR_TIME
#undef VSIGNAL_TOWER_LOG
