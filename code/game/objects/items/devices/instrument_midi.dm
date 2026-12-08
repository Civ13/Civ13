// MIDI keyboards: live notes from a keyboard on the player's own computer.
//
// BYOND 516's built-in browser refuses Web MIDI (NotAllowedError, no prompt;
// tests/instrument_player/midi_probe), so the launcher reads the keyboard
// instead (tools/opendream-client/native/MidiKeyboard.cs). It joins with
// byond://host:port?civ13_midi=<key>, a random per-connection secret, and then
// sends each note or chord as a world topic:
//   ?civ13_midi=<sha1 of "civ13-midi:" + key>&n=60,64,67
// The key itself never crosses the network after the join. Notes play on the
// instrument the player holds (either hand) or a fixed instrument such as a
// piano within one tile, through instrument_live_note, which keeps the
// 20-notes-a-second and 10-note-chord limits.
//
// The answer is the number of notes played, "-1" for a key this world does
// not know (the launcher stops after a while), or "" when it came too fast.

#define MIDI_KEY_MIN_LENGTH 32
#define MIDI_KEY_MAX_LENGTH 64
#define MIDI_TOPICS_PER_SECOND 30 // per key; instrument_live_note limits notes further
#define MIDI_HINT_GAP (60 SECONDS) // between "hold an instrument" reminders
#define MIDI_NOTES_MAX 10 // notes in one topic, the same as a chord

/client/var/tmp/midi_key = null // the launcher's MIDI secret, never logged

// The MIDI key from a join link's topic, or null. Anything malformed is ignored.
/// Extracts and validates the MIDI keyboard key from a topic string. Returns null if it is missing or malformed.
/proc/midi_key_from_topic(topic)
	if (!istext(topic) || !length(topic) || length(topic) > 2048)
		return null
	var/list/params = params2list(topic)
	var/key = params["civ13_midi"]
	if (!istext(key) || length(key) < MIDI_KEY_MIN_LENGTH || length(key) > MIDI_KEY_MAX_LENGTH)
		return null
	var/static/regex/urlsafe = regex(@"^[A-Za-z0-9_-]+$")
	if (!urlsafe.Find(key))
		return null
	return key

// What the launcher sends with each note: never the key itself.
/// Returns the hashed poll id derived from a MIDI keyboard key.
/proc/midi_poll_id(key)
	return sha1("civ13-midi:[key]")

// Made on first use (the global initialiser is at its size limit).
var/global/datum/midi_keyboards/midi_keyboards = null

/// Returns the global MIDI keyboard registry, creating it on first use.
/proc/midi_keyboards()
	if (!midi_keyboards)
		midi_keyboards = new
	return midi_keyboards

/datum/midi_keyboards
	var/list/clients_by_id = list() // midi_poll_id(key) -> client
	var/list/windows = list() // poll id -> list(window start, topics)
	var/list/hinted = list() // poll id -> world.time of the last reminder

/// Registers client C as the owner of the MIDI keyboard key. A duplicate key keeps its first owner.
/datum/midi_keyboards/proc/attach(client/C, key)
	if (!C || !key)
		return
	var/id = midi_poll_id(key)
	var/client/owner = clients_by_id[id]
	if (owner && owner != C && owner.midi_key == key)
		return // a duplicate key keeps its first owner
	prune()
	C.midi_key = key
	clients_by_id[id] = C

/// Unregisters the MIDI keyboard of client C and clears its rate-limit state.
/datum/midi_keyboards/proc/detach(client/C)
	if (!C || !C.midi_key)
		return
	var/id = midi_poll_id(C.midi_key)
	if (clients_by_id[id] == C)
		clients_by_id -= id
		windows -= id
		hinted -= id
	C.midi_key = null

// Drops entries whose client is gone.
/// Drops registry entries whose client or key is gone or no longer matches.
/datum/midi_keyboards/proc/prune()
	for (var/id in clients_by_id.Copy())
		var/client/C = clients_by_id[id]
		if (!C || !C.midi_key || midi_poll_id(C.midi_key) != id)
			clients_by_id -= id
			windows -= id
			hinted -= id

// TRUE when this key may send another topic this second.
/// Returns TRUE when the keyboard id is still under its per-second topic limit, and counts the call.
/datum/midi_keyboards/proc/allow(id)
	var/list/window = windows[id]
	if (!window || world.time >= window[1] + 10 || world.time < window[1])
		window = list(world.time, 0)
		windows[id] = window
	if (window[2] >= MIDI_TOPICS_PER_SECOND)
		return FALSE
	window[2]++
	return TRUE

// The instrument M would play: one in either hand, else an anchored
// instrument within one tile.
/// Returns the instrument M is holding or standing next to that can play notes, or null.
/proc/midi_instrument_for(mob/M)
	if (!isliving(M))
		return null
	for (var/obj/item/I in list(M.get_active_hand(), M.get_inactive_hand()))
		if (hascall(I, "playnote"))
			return I
	for (var/obj/structure/S in range(1, M))
		if (S.anchored && hascall(S, "playnote") && !storey_out_of_reach(M, S))
			return S
	return null

// MIDI note numbers from "60,64,67": at most MIDI_NOTES_MAX whole numbers.
/// Parses a comma separated string of MIDI note numbers into a list, ignoring invalid entries.
/proc/midi_notes_from_text(text)
	. = list()
	if (!istext(text) || !length(text) || length(text) > 64)
		return
	for (var/part in splittext(text, ","))
		var/number = text2num(part)
		if (!isnum(number) || number != round(number) || number < 0 || number > 127 || "[number]" != part)
			continue
		. += number
		if (length(.) >= MIDI_NOTES_MAX)
			return

/// Handles an incoming MIDI keyboard topic call and returns the reply text for the client.
/datum/midi_keyboards/proc/handle_topic(list/input)
	var/id = input["civ13_midi"]
	var/static/regex/hex40 = regex(@"^[0-9a-f]{40}$")
	if (!istext(id) || !hex40.Find(id))
		return ""
	var/client/C = clients_by_id[id]
	if (!C || !C.midi_key || midi_poll_id(C.midi_key) != id)
		return "-1"
	if (!allow(id))
		return ""
	var/list/notes = midi_notes_from_text(input["n"])
	if (!length(notes))
		return "0"
	var/mob/M = C.mob
	var/obj/I = midi_instrument_for(M)
	if (!I)
		if (!isnum(hinted[id]) || world.time >= hinted[id] + MIDI_HINT_GAP || world.time < hinted[id])
			hinted[id] = world.time
			to_chat(C, SPAN_NOTICE("Your MIDI keyboard is connected. Hold an instrument, or stand at a piano, to play it."))
		return "0"
	var/played = 0
	for (var/number in notes)
		if (instrument_live_note(I, M, number))
			played++
	if (played)
		player_activity.feature_used(C, "midi keyboard")
	return "[played]"

#undef MIDI_KEY_MIN_LENGTH
#undef MIDI_KEY_MAX_LENGTH
#undef MIDI_TOPICS_PER_SECOND
#undef MIDI_HINT_GAP
#undef MIDI_NOTES_MAX
