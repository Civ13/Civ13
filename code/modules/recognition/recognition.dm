// Character recognition. On persistent worlds, and on round maps with
// masked_names (recognition_badges.dm), nobody sees a stranger's name:
// a human's `name` is what can be seen ("old bearded man"), and each character
// keeps their own memory of the people they met, keyed by a hidden identity
// token that travels with the body. A name is learned in character: an
// introduction, the [fn]/[ln]/[name] speech shorthand or the Introduce
// Yourself verb (recognition_speech.dm). Ghosts see strangers like everyone
// else, so nobody can ghost, learn names and carry them back into play; admin
// ghosts see real names, and admins get the real name and account on examine.
//
// A memory entry is a list:
//   "f"/"ft"  first name and when it was learned (recognition_now)
//   "l"/"lt"  last name and when
//   "n"/"nt"  full name and when
//   "a"       how they looked when last seen
//   "s"       when they were last seen close enough to be recognised
//   "m"       the masking they were seen putting on (their mask_event), so
//             a mask put on in front of someone who knows them hides nothing
// Times are whole minutes since 2000 (recognition_now): whole numbers survive
// saves and the JSON travel record exactly, where world.realtime would not.
// Every fact keeps the time it was observed, so an older record can never
// overwrite a newer memory (recognition_merge).

/// Returns the current time in whole minutes since 2000, the unit of every recognition timestamp.
/proc/recognition_now()
	return round(world.realtime / 600)

/// Returns TRUE when this world hides names until they are learned in character.
/proc/names_masked()
	return map && (map.persistence || map.masked_names)

/// Returns TRUE when this mob sees everyone's real name on a masked world: admin ghosts only.
/mob/proc/sees_real_names()
	return isobserver(src) && client && client.holder

/mob/living/human/var/identity_token = null
/mob/living/human/var/list/acquaintances = null
// When this character last hid their face, and whether it is hidden now (recognition_face_changed).
/mob/living/human/var/mask_event = null
/mob/living/human/var/face_was_hidden = FALSE

/// Returns this character's hidden identity token, making one the first time.
/mob/living/human/proc/get_identity_token()
	if (!recognition_token_valid(identity_token))
		identity_token = copytext(md5("\ref[src]:[world.realtime]:[rand(1, 1000000000)]:[rand(1, 1000000000)]"), 1, 21)
	return identity_token

/proc/recognition_token_valid(token)
	if (!istext(token) || length(token) < 8 || length(token) > RECOGNITION_TOKEN_MAX)
		return FALSE
	for (var/i in 1 to length(token))
		var/c = text2ascii(token, i)
		if (!((c >= 48 && c <= 57) || (c >= 97 && c <= 122)))
			return FALSE
	return TRUE

// -- what can be seen ---------------------------------------------------------

/// Returns TRUE when nobody can see enough of this character's face to know them.
/mob/living/human/proc/face_hidden()
	if (wear_mask && (wear_mask.flags_inv & HIDEFACE))
		return TRUE
	if (head && (head.flags_inv & HIDEFACE))
		return TRUE
	return werewolf && body_build && body_build.name != "Default"

/// Returns the plain noun for this character: man, woman, boy, girl, person or child.
/mob/living/human/proc/appearance_noun()
	switch (gender)
		if (MALE)
			return age < 13 ? "boy" : "man"
		if (FEMALE)
			return age < 13 ? "girl" : "woman"
	return age < 13 ? "child" : "person"

/// Returns what others call this character before they know their name, such as "old bearded man in a leather coat".
/mob/living/human/proc/appearance_name()
	var/noun = appearance_noun()
	if (species && species.name != "Human")
		noun = "[lowertext(species.name)] [noun]"
	if (face_hidden())
		return "masked [noun]"
	var/list/words = list()
	if (age >= 60)
		words += "old"
	else if (age >= 13 && age < 25)
		words += "young"
	if (has_visible_beard())
		words += "bearded"
	else if ((body_build && body_build.nohair) || h_growth <= 0 || !h_style || (h_style in list("Bald", "Shaved", "Skinhead")))
		words += "bald"
	else
		words += "[flavor_color_name(r_hair, g_hair, b_hair, hair_colors)]-haired"
	. = "[jointext(words, " ")] [noun]"
	var/obj/item/garment = wear_suit || w_uniform
	if (garment && length(garment.name) && length(garment.name) <= 24)
		. += " in \a [garment]"

/// Returns name with this character's titles in front of it.
/mob/living/human/proc/titled_name(name)
	if (religious_title && religious_title != "")
		name = "[religious_title] [name]"
	if (title && title != "")
		name = "[title] [name]"
	return name

// -- names as one viewer knows them -------------------------------------------

/// Returns what this mob calls H. Unknown people are their appearance ("the old bearded man" with article, else without "the").
/mob/proc/known_name_of(mob/living/human/H, article = TRUE)
	if (!istype(H))
		return "[H]"
	if (!names_masked())
		return H.get_visible_name()
	if (H == src || sees_real_names())
		return H.titled_name(H.real_name)
	var/on_badge = H.badge_name() // recognition_badges.dm
	if (on_badge)
		return on_badge
	if (!H.face_hidden() || saw_masking(H))
		var/known = recalled_name_of(H)
		if (known)
			return H.titled_name(known)
		var/false_name = H.divine_false_name() // divine_domains.dm
		if (false_name)
			return false_name
	return article ? "the [H.name]" : H.name

/// Returns TRUE when this mob watched H put on the face covering H wears now, knowing who H was.
/mob/proc/saw_masking(mob/living/human/H)
	return sees_real_names()

/mob/living/human/saw_masking(mob/living/human/H)
	var/list/entry = acquaintance_entry(H)
	return entry && H.mask_event && entry["m"] == H.mask_event

/// Called from Life when this character's face becomes hidden or shown. Everyone watching who knows them keeps knowing them behind the mask.
/mob/living/human/proc/recognition_face_changed(hidden)
	face_was_hidden = hidden
	if (!hidden)
		return
	mask_event = copytext(md5("\ref[src]:[rand(1, 1000000000)]:[rand(1, 1000000000)]"), 1, 13)
	for (var/mob/living/human/W in viewers(world.view, src))
		if (W == src || W.stat != CONSCIOUS || is_blind(W))
			continue
		var/list/entry = W.acquaintance_entry(src)
		if (entry && recognition_fresh(entry) && recognition_entry_name(entry))
			entry["m"] = mask_event

/// Returns the name this mob remembers for H, or null when it knows none or it has faded.
/mob/proc/recalled_name_of(mob/living/human/H)
	return null

/mob/living/human/recalled_name_of(mob/living/human/H)
	var/list/entry = acquaintance_entry(H)
	if (!entry || !recognition_fresh(entry))
		return null
	return recognition_entry_name(entry)

/// Returns the name a voice is heard under: the remembered name, else "an unknown man's voice".
/mob/proc/voice_name_of(mob/speaker)
	if (!names_masked() || !ishuman(speaker))
		return speaker.real_name
	var/mob/living/human/H = speaker
	if (H == src || sees_real_names())
		return H.real_name
	var/known = H.badge_name() || recalled_name_of(H)
	if (known)
		return known
	var/false_name = H.divine_false_name() // divine_domains.dm
	if (false_name)
		return false_name
	switch (H.gender)
		if (MALE)
			return "an unknown man's voice"
		if (FEMALE)
			return "an unknown woman's voice"
	return "an unknown voice"

/// Returns message with the appearance names of the people in subjects swapped for the names this mob knows them by.
/mob/proc/recognize_in(message, list/subjects)
	if (!istext(message) || !subjects || !subjects.len)
		return message
	for (var/mob/living/human/H in subjects)
		var/known
		if (H == src)
			known = H.real_name
		else
			if ((H.face_hidden() && !saw_masking(H)) || (H.badge_name() && !sees_real_names()))
				continue
			known = sees_real_names() ? H.real_name : recalled_name_of(H)
		if (!known)
			continue
		known = H.titled_name(known)
		message = replacetextEx(message, "The [H.name]", known)
		message = replacetextEx(message, "the [H.name]", known)
		message = replacetextEx(message, H.name, known)
	return message

/// Returns the humans among viewers whose appearance name is written in message, for recognize_in.
/proc/recognition_subjects(message, list/viewers)
	if (!names_masked() || !istext(message))
		return null
	for (var/mob/living/human/H in viewers)
		if (length(H.name) && findtextEx(message, H.name))
			if (!.)
				. = list()
			. += H

// -- memory -------------------------------------------------------------------

/// Returns the memory entry for H, or null.
/mob/living/human/proc/acquaintance_entry(mob/living/human/H)
	if (!acquaintances || !istype(H) || !recognition_token_valid(H.identity_token))
		return null
	var/list/entry = acquaintances[H.identity_token]
	return islist(entry) ? entry : null

/// Returns the name an entry holds: whichever is newer of the full name and the first and last names put together.
/proc/recognition_entry_name(list/entry)
	var/list/parts = list()
	var/parts_time = -INFINITY
	for (var/part in list("f", "l"))
		if (istext(entry[part]))
			parts += entry[part]
			if (isnum(entry["[part]t"]))
				parts_time = max(parts_time, entry["[part]t"])
	if (istext(entry["n"]) && (!parts.len || (isnum(entry["nt"]) && entry["nt"] >= parts_time)))
		return entry["n"]
	return parts.len ? jointext(parts, " ") : null

/// Returns TRUE when the entry was seen recently enough that the name is still remembered.
/proc/recognition_fresh(list/entry)
	return isnum(entry["s"]) && recognition_now() - entry["s"] <= RECOGNITION_FADE_TIME

/// Notes that this character saw H: refreshes a known face, and with create starts remembering a stranger.
/mob/living/human/proc/note_seen(mob/living/human/H, create = FALSE)
	if (!names_masked() || !istype(H) || H == src || H.face_hidden())
		return null
	var/list/entry = acquaintance_entry(H)
	if (!entry)
		if (!create)
			return null
		entry = list()
		LAZYINITLIST(acquaintances)
		acquaintances[H.get_identity_token()] = entry
		prune_acquaintances()
	entry["s"] = recognition_now()
	entry["a"] = copytext(H.badge_name() ? H.appearance_name() : H.name, 1, RECOGNITION_NAME_MAX + 1)
	recognition_note_place(entry, H)
	return entry

/// Keeps where H was seen on a memory entry, as the area's name.
/proc/recognition_note_place(list/entry, atom/H)
	var/area/where = get_area(H)
	if (where)
		entry["w"] = copytext(html_encode(where.name), 1, RECOGNITION_NAME_MAX + 1)

/// Refreshes the sighting of someone whose name is still remembered; a faded name needs a closer look.
/mob/proc/refresh_sighting(mob/living/human/H)
	return

/mob/living/human/refresh_sighting(mob/living/human/H)
	read_badge(H) // recognition_badges.dm
	var/list/entry = acquaintance_entry(H)
	if (entry && recognition_fresh(entry) && !H.face_hidden())
		entry["s"] = recognition_now()
		recognition_note_place(entry, H)

/// Learns that H goes by value, saying so unless quiet. part is "f" (first), "l" (last) or "n" (full). Returns TRUE when it changed anything.
/mob/living/human/proc/learn_name(mob/living/human/H, part, value, quiet = FALSE)
	if (!names_masked() || !istype(H) || H == src || !(part in list("f", "l", "n")))
		return FALSE
	value = recognition_clean_name(value)
	if (!value)
		return FALSE
	var/list/entry = note_seen(H, TRUE)
	if (!entry)
		return FALSE
	var/before = recognition_entry_name(entry)
	entry[part] = value
	entry["[part]t"] = recognition_now()
	if (part == "n")
		// A full name replaces older parts that disagree with it.
		var/list/words = splittext(value, " ")
		if (istext(entry["f"]) && entry["f"] != words[1])
			entry -= list("f", "ft")
		if (istext(entry["l"]) && entry["l"] != words[words.len])
			entry -= list("l", "lt")
	var/after = recognition_entry_name(entry)
	if (after != before)
		if (!quiet)
			to_chat(src, SPAN_NOTICE("You will remember [H.titled_name(after)]."))
		return TRUE
	return FALSE

/// Merges remembered fields into the entry for token, field by field, keeping whichever is newer. For records read from paper.
/mob/living/human/proc/recognition_merge(token, list/fields)
	if (!recognition_token_valid(token) || !islist(fields))
		return FALSE
	LAZYINITLIST(acquaintances)
	var/list/entry = acquaintances[token]
	if (!islist(entry))
		entry = list()
		acquaintances[token] = entry
	. = FALSE
	for (var/part in list("f", "l", "n"))
		var/value = recognition_clean_name(fields[part])
		var/when = fields["[part]t"]
		if (!value || !isnum(when))
			continue
		if (!isnum(entry["[part]t"]) || when > entry["[part]t"])
			entry[part] = value
			entry["[part]t"] = when
			. = TRUE
	if (isnum(fields["s"]) && (!isnum(entry["s"]) || fields["s"] > entry["s"]))
		entry["s"] = fields["s"]
		if (istext(fields["a"]))
			entry["a"] = copytext(fields["a"], 1, RECOGNITION_NAME_MAX + 1)
		if (istext(fields["w"]))
			entry["w"] = copytext(fields["w"], 1, RECOGNITION_NAME_MAX * 6 + 1)
		else
			entry -= "w"
		. = TRUE
	prune_acquaintances()

/// Forgets H entirely.
/mob/living/human/proc/forget_acquaintance(mob/living/human/H)
	if (acquaintances && istype(H) && H.identity_token)
		acquaintances -= H.identity_token

/// Drops the least useful entries until the memory fits: nameless strangers first, then whoever was seen longest ago.
/mob/living/human/proc/prune_acquaintances()
	while (acquaintances && acquaintances.len > RECOGNITION_MEMORY_MAX)
		var/worst
		var/worst_score = INFINITY
		for (var/token in acquaintances)
			var/list/entry = acquaintances[token]
			var/score = islist(entry) && isnum(entry["s"]) ? entry["s"] : -INFINITY
			if (islist(entry) && recognition_entry_name(entry))
				score += RECOGNITION_FADE_TIME
			if (score < worst_score)
				worst = token
				worst_score = score
		acquaintances -= worst

/// Returns value as a name part: trimmed, single line, letters and a few marks, or null.
/proc/recognition_clean_name(value)
	if (!istext(value))
		return null
	value = trim(value)
	if (!length(value) || length(value) > RECOGNITION_NAME_MAX || findtext(value, "<") || findtext(value, ">") || findtext(value, "\n"))
		return null
	return value

/// Returns a cleaned copy of a memory list, dropping anything malformed. Used for saves and travel.
/proc/acquaintances_clean(list/L)
	if (!islist(L))
		return null
	var/list/clean = list()
	for (var/token in L)
		var/list/entry = L[token]
		if (!recognition_token_valid(token) || !islist(entry))
			continue
		var/list/kept = list()
		for (var/part in list("f", "l", "n"))
			var/value = recognition_clean_name(entry[part])
			if (value && isnum(entry["[part]t"]))
				kept[part] = value
				kept["[part]t"] = entry["[part]t"]
		if (isnum(entry["s"]))
			kept["s"] = entry["s"]
		if (istext(entry["m"]) && length(entry["m"]) <= 16)
			kept["m"] = entry["m"]
		var/look = recognition_clean_name(entry["a"])
		if (look)
			kept["a"] = look
		if (istext(entry["w"]) && length(entry["w"]) <= RECOGNITION_NAME_MAX * 6 && !findtext(entry["w"], "<"))
			kept["w"] = entry["w"]
		if (kept.len)
			clean[token] = kept
		if (clean.len >= RECOGNITION_MEMORY_MAX)
			break
	return clean.len ? clean : null

// -- travel -------------------------------------------------------------------

/// Adds the identity token and memory of people to a travel payload, so both cross with the character.
/mob/living/human/proc/region_travel_pack_recognition(list/P)
	if (recognition_token_valid(identity_token))
		P["identity"] = identity_token
	if (mask_event)
		P["mask_event"] = mask_event
		P["face_was_hidden"] = !!face_was_hidden
	var/list/memory = acquaintances_clean(acquaintances)
	if (memory)
		P["acquaintances"] = memory
	var/list/things = remembered_things_clean(remembered_things)
	if (things)
		P["remembered_things"] = things
	var/list/board = case_board_clean(case_board)
	if (board)
		P["case_board"] = board
	relationships_travel_pack(P) // relationships.dm: bonds, grudges and a spouse travel too

/// Restores the identity token and memory of people from a travel payload. Cleaned, never refused.
/mob/living/human/proc/region_travel_restore_recognition(list/P)
	if (recognition_token_valid(P["identity"]))
		identity_token = P["identity"]
	if (istext(P["mask_event"]) && length(P["mask_event"]) <= 16)
		mask_event = P["mask_event"]
		face_was_hidden = P["face_was_hidden"] ? TRUE : FALSE
	acquaintances = acquaintances_clean(P["acquaintances"])
	remembered_things = remembered_things_clean(P["remembered_things"])
	case_board = case_board_clean(P["case_board"]) // evidence_mfd.dm
	relationships_travel_restore(P) // relationships.dm

/// Returns how a speaker is named on a spoken line this mob hears: by face when seen, else by voice; a masked voice they know is named.
/mob/proc/recognition_speaker_name(mob/living/human/H)
	if (H == src || sees_real_names())
		return H.real_name
	if (!(H in view(src)))
		return capitalize(voice_name_of(H))
	. = capitalize(known_name_of(H))
	if (H.face_hidden() && !H.badge_name() && !saw_masking(H))
		var/voice = recalled_name_of(H)
		if (voice)
			. += " (sounds like [voice])"

/// Returns how a voice from another land is named: the name if this mob already knows someone by exactly that name, else "an unknown voice".
/mob/proc/remote_voice_name(real)
	if (!names_masked() || sees_real_names())
		return real
	return "an unknown voice"

/mob/living/human/remote_voice_name(real)
	if (!names_masked())
		return real
	for (var/token in acquaintances)
		var/list/entry = acquaintances[token]
		if (islist(entry) && recognition_fresh(entry) && (recognition_entry_name(entry) == real || entry["n"] == real))
			return real
	return "an unknown voice"
