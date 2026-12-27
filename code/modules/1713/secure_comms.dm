// ============================================================
// Secure communications and listening (1900s gaps, Val 2026-12-01)
// ------------------------------------------------------------
// Radios used to carry every word in the clear. Four pieces change that:
// - Cipher machine (Electricity, 1903): a desk rotor machine. Put a written
//   paper in it with a key word to encipher it; the same key word deciphers
//   it again. Without the key the paper reads as letter groups.
// - Radio jammer (Mechanized Warfare, 1943): a powered cabinet. While it runs,
//   no radio within JAMMER_RANGE tiles sends or receives: only static.
// - Voice scrambler (Electronic Computing, 1969): clips into a radio with a
//   key number. What a scrambled set sends is warble to every set that has no
//   scrambler on the same key. Another land's relay hears warble too.
// - Listening bug and receiver (Electronic Computing, 1969): hide the bug
//   anywhere (on the floor, in a desk or crate, in a pocket); a receiver set
//   to the bug's channel hears whatever is said near it.
//
// Hooks: radio_broadcast() (radio.dm) asks radio_jammed() and
// radio_scrambled_text(); both radio attackby procs ask
// radio_scrambler_attackby(); say.dm calls listening_bugs_hear(). The
// running jammers and planted bugs live in unsaved lazy lists. Nothing sleeps.
// ============================================================

#define JAMMER_RANGE 15
#define JAMMER_POWER 30
#define BUG_HEAR_RANGE 3
#define CIPHER_MARK "<!--cipher-->"

var/global/list/running_radio_jammers
var/global/list/listening_bugs
var/global/list/bug_receivers

// ---- Jamming ----

// TRUE when a running jammer covers where A is.
/// Returns TRUE when A is within range of a running radio jammer on the same level.
/proc/radio_jammed(atom/A)
	if (!LAZYLEN(running_radio_jammers) || !A)
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	for (var/obj/structure/radio_jammer/J in running_radio_jammers)
		if (QDELETED(J) || !J.on)
			continue
		var/turf/JT = get_turf(J)
		if (JT && JT.z == T.z && get_dist(JT, T) <= JAMMER_RANGE)
			return TRUE
	return FALSE

/obj/structure/radio_jammer
	name = "radio jammer"
	desc = "An electronics cabinet that floods the radio bands with noise. Wire it to a powered cable and switch it on: no radio within fifteen tiles can send or receive while it runs."
	icon = 'icons/obj/secure_comms.dmi'
	icon_state = "radio_jammer"
	anchored = TRUE
	density = TRUE
	flags = CONDUCT
	powerneeded = 0
	var/on = FALSE

/obj/structure/radio_jammer/Destroy()
	switch_off()
	return ..()

/obj/structure/radio_jammer/after_load()
	..()
	if (on)
		on = FALSE
		switch_on(null)

/obj/structure/radio_jammer/update_icon()
	icon_state = on ? "radio_jammer_on" : "radio_jammer"

// The grid behind it: a test can stand in for it.
/// Returns TRUE when the jammer can draw its required cable power.
/obj/structure/radio_jammer/proc/jammer_powered()
	powerneeded = JAMMER_POWER
	return powersource && draw_cable_power()

/// Switches the jammer on for user if it has power. Returns TRUE when it is on.
/obj/structure/radio_jammer/proc/switch_on(mob/user)
	if (!jammer_powered())
		powerneeded = 0
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable."))
		return FALSE
	on = TRUE
	LAZYDISTINCTADD(running_radio_jammers, src)
	processing_objects |= src
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] on. The radios nearby fill with static."))
	return TRUE

/// Switches the jammer off and releases its power.
/obj/structure/radio_jammer/proc/switch_off(mob/user)
	on = FALSE
	LAZYREMOVE(running_radio_jammers, src)
	processing_objects -= src
	if (powersource && powerneeded)
		powerneeded = 0
		draw_cable_power()
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] switches \the [src] off."))

/obj/structure/radio_jammer/process()
	if (on && !jammer_powered())
		switch_off()
		visible_message(SPAN_WARNING("\The [src] winds down as its power fails."))

/obj/structure/radio_jammer/attack_hand(mob/user)
	if (on)
		switch_off(user)
	else
		switch_on(user)

/obj/structure/radio_jammer/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	return ..()

/obj/structure/radio_jammer/examine(mob/user)
	..()
	to_chat(user, on ? "It is running." : "It is switched off.")

// ---- Scrambling ----

/obj/item/voice_scrambler
	name = "voice scrambler"
	desc = "A small box that inverts a radio's voice band by a key. Set its key number in hand, then fit it to a radio. Only sets with a scrambler on the same key hear it clearly. A screwdriver takes it out again."
	icon = 'icons/obj/secure_comms.dmi'
	icon_state = "voice_scrambler"
	w_class = ITEM_SIZE_SMALL
	var/key = 1

/obj/item/voice_scrambler/attack_self(mob/user)
	var/input = player_input(user, "Set the key number (1-999). Sets on the same key understand each other.", "[src]", key, "num", null, TRUE)
	if (isnull(input) || QDELETED(src) || loc != user)
		return
	key = sanitize_integer(input, 1, 999, 1)
	to_chat(user, SPAN_NOTICE("Key set to [key]."))

/obj/item/voice_scrambler/examine(mob/user)
	..()
	to_chat(user, "Its key is set to [key].")

/// Returns the voice scrambler fitted inside radio R, or null.
/proc/radio_scrambler(obj/R)
	if (!R)
		return null
	return locate(/obj/item/voice_scrambler) in R

// Fitting and removing a scrambler on either kind of radio. TRUE when handled.
/// Handles user using item W on radio R to fit or remove a voice scrambler. Returns TRUE if handled.
/proc/radio_scrambler_attackby(obj/R, obj/item/W, mob/user)
	if (!R || !W || !user)
		return FALSE
	var/obj/item/voice_scrambler/S = radio_scrambler(R)
	if (istype(W, /obj/item/voice_scrambler))
		if (S)
			to_chat(user, SPAN_WARNING("\The [R] already has a scrambler."))
			return TRUE
		if (!user.drop_from_inventory(W, R))
			return TRUE
		W.forceMove(R)
		to_chat(user, SPAN_NOTICE("You fit \the [W] to \the [R], on key [W:key]."))
		return TRUE
	if (S && is_tool(W, TOOL_SCREWDRIVER))
		S.forceMove(get_turf(user))
		user.put_in_hands(S)
		to_chat(user, SPAN_NOTICE("You take \the [S] out of \the [R]."))
		return TRUE
	return FALSE

/// Returns a text of garbled noises standing in for msg.
/proc/scramble_warble(msg)
	var/n = clamp(round(length(msg) / 4), 2, 8)
	var/list/bits = list()
	for (var/i in 1 to n)
		bits += pick("wrrbl", "zzhh", "bwee", "krrsh", "fwoo", "thrr", "wub")
	return "*[jointext(bits, "-")]*"

// What a radio hears of msg from sender: clear when sender has no scrambler,
// or the listening set has one on the same key; warble otherwise.
/// Returns msg as heard by listener from sender, garbled unless both scramblers use the same key.
/proc/radio_scrambled_text(obj/sender, obj/listener, msg)
	var/obj/item/voice_scrambler/S = radio_scrambler(sender)
	if (!S)
		return msg
	var/obj/item/voice_scrambler/L = listener ? radio_scrambler(listener) : null
	if (L && L.key == S.key)
		return msg
	return scramble_warble(msg)

// ---- The cipher machine ----

// Shifts letters of text by the key word: forward to encipher, back to decipher.
/// Shifts text with a keyword cipher, deciphering it when decipher is set.
/proc/cipher_shift(text, keyword, decipher = FALSE)
	keyword = lowertext(keyword)
	var/list/shifts = list()
	for (var/i in 1 to length(keyword))
		var/c = text2ascii(keyword, i)
		if (c >= 97 && c <= 122)
			shifts += c - 97
	if (!shifts.len)
		return text
	var/out = ""
	var/k = 0
	for (var/i in 1 to length(text))
		var/c = text2ascii(text, i)
		var/base = 0
		if (c >= 65 && c <= 90)
			base = 65
		else if (c >= 97 && c <= 122)
			base = 97
		if (!base)
			out += ascii2text(c)
			continue
		var/s = shifts[(k % shifts.len) + 1]
		k++
		if (decipher)
			s = 26 - s
		out += ascii2text(base + ((c - base + s) % 26))
	return out

/obj/structure/cipher_machine
	name = "cipher machine"
	desc = "A desk machine of rotors, keys and lamps. Put a written paper in it and give a key word to encipher it; give the same key word to decipher it again."
	icon = 'icons/obj/secure_comms.dmi'
	icon_state = "cipher_machine"
	anchored = TRUE
	density = TRUE

// Enciphers or deciphers P with keyword. Returns "enciphered" or "deciphered", or null.
/// Runs the cipher over paper P with keyword, encoding or decoding it. Returns the result, or null.
/obj/structure/cipher_machine/proc/run_paper(obj/item/weapon/paper/P, keyword)
	if (!P || !P.info || !keyword)
		return null
	var/marked = findtext(P.info, CIPHER_MARK) == 1
	if (marked)
		P.info = cipher_shift(copytext(P.info, length(CIPHER_MARK) + 1), keyword, TRUE)
		P.update_icon()
		return "deciphered"
	P.info = CIPHER_MARK + cipher_shift(P.info, keyword)
	P.update_icon()
	return "enciphered"

/obj/structure/cipher_machine/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/paper))
		var/obj/item/weapon/paper/P = W
		if (!P.info)
			to_chat(user, SPAN_WARNING("The paper is blank."))
			return
		var/keyword = player_input(user, "Key word (letters only). The same key word reverses it.", "[src]", null, "text", null, TRUE)
		if (!keyword || QDELETED(P) || P.loc != user || !user.Adjacent(src))
			return
		keyword = sanitize(keyword, 32)
		var/done = run_paper(P, keyword)
		if (!done)
			to_chat(user, SPAN_WARNING("The key word needs letters."))
			return
		playsound(get_turf(src), 'sound/machines/click.ogg', 40, TRUE)
		to_chat(user, SPAN_NOTICE("The rotors clatter as you type it through: the paper is [done]."))
		return
	return ..()

// ---- Listening bugs ----

/obj/item/listening_bug
	name = "listening bug"
	desc = "A tiny microphone and transmitter. Set its channel in hand, then hide it: in a desk, a crate, a pocket or on the floor. A bug receiver on the same channel hears what is said near it."
	icon = 'icons/obj/secure_comms.dmi'
	icon_state = "listening_bug"
	w_class = ITEM_SIZE_TINY
	var/channel = 1

/obj/item/listening_bug/New()
	..()
	LAZYDISTINCTADD(listening_bugs, src)

/obj/item/listening_bug/Destroy()
	LAZYREMOVE(listening_bugs, src)
	return ..()

/obj/item/listening_bug/after_load()
	..()
	LAZYDISTINCTADD(listening_bugs, src)

/obj/item/listening_bug/attack_self(mob/user)
	var/input = player_input(user, "Set the channel (1-99).", "[src]", channel, "num", null, TRUE)
	if (isnull(input) || QDELETED(src) || loc != user)
		return
	channel = sanitize_integer(input, 1, 99, 1)
	to_chat(user, SPAN_NOTICE("Channel set to [channel]."))

/obj/item/listening_bug/examine(mob/user)
	..()
	if (within_reach(user, src))
		to_chat(user, "It sends on channel [channel].")

/obj/item/bug_receiver
	name = "bug receiver"
	desc = "A pocket receiver for listening bugs. Set its channel in hand; while you carry it you hear what its bugs pick up."
	icon = 'icons/obj/secure_comms.dmi'
	icon_state = "bug_receiver"
	w_class = ITEM_SIZE_SMALL
	var/channel = 1

/obj/item/bug_receiver/New()
	..()
	LAZYDISTINCTADD(bug_receivers, src)

/obj/item/bug_receiver/Destroy()
	LAZYREMOVE(bug_receivers, src)
	return ..()

/obj/item/bug_receiver/after_load()
	..()
	LAZYDISTINCTADD(bug_receivers, src)

/obj/item/bug_receiver/attack_self(mob/user)
	var/input = player_input(user, "Set the channel (1-99).", "[src]", channel, "num", null, TRUE)
	if (isnull(input) || QDELETED(src) || loc != user)
		return
	channel = sanitize_integer(input, 1, 99, 1)
	to_chat(user, SPAN_NOTICE("Channel set to [channel]."))

/obj/item/bug_receiver/examine(mob/user)
	..()
	to_chat(user, "It is tuned to channel [channel].")

// The receivers that hear channel: carried by a conscious person.
/// Returns the conscious mobs carrying a bug receiver tuned to channel.
/proc/bug_receivers_on(channel)
	. = list()
	if (!LAZYLEN(bug_receivers))
		return
	for (var/obj/item/bug_receiver/R in bug_receivers)
		if (QDELETED(R) || R.channel != channel)
			continue
		var/atom/holder = R.loc
		while (holder && !ismob(holder) && !isturf(holder))
			holder = holder.loc
		if (ishuman(holder))
			var/mob/living/human/H = holder
			if (H.stat == CONSCIOUS)
				. |= H

// Called by spoken speech with the atoms that could hear it (say.dm).
/// Passes speech by speaker to receivers of listening bugs in earshot. Returns the number sent.
/proc/listening_bugs_hear(mob/living/speaker, text, verb, datum/language/speaking, list/heard)
	if (!LAZYLEN(listening_bugs) || !speaker || !text || !heard)
		return 0
	var/turf/ST = get_turf(speaker)
	var/sent = 0
	for (var/obj/item/listening_bug/B in listening_bugs)
		if (QDELETED(B))
			continue
		var/turf/T = get_turf(B)
		if (!T || !(T in heard) || get_dist(T, ST) > BUG_HEAR_RANGE || radio_jammed(B))
			continue
		var/list/ears = bug_receivers_on(B.channel)
		for (var/mob/living/human/H in ears)
			if (H == speaker || radio_jammed(H))
				continue
			var/said = (speaking && !H.say_understands(speaker, speaking)) ? speaking.scramble(text, H) : text
			to_chat(H, "<span class='notice'><b>Bug [B.channel]:</b> [speaker.GetVoice()] [verb], \"[said]\"</span>")
			sent++
	return sent

#undef JAMMER_RANGE
#undef JAMMER_POWER
#undef BUG_HEAR_RANGE
#undef CIPHER_MARK
