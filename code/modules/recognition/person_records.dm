// Person records: what a character knows about someone, written on paper so it
// can be shared. Every fact keeps the minute it was learned (recognition_now()),
// so reading an old record never overwrites something the reader learned later,
// and a copy keeps the original times. A fingerprint card taken from a person can
// be clipped to a record; the microscope then names records whose prints match.

#define PERSON_RECORD_PRINTS_MAX 3
#define PERSON_RECORD_NOTES_MAX 300
#define PERSON_RECORD_WRITE_TIME 6 SECONDS
#define PERSON_RECORD_READ_TIME 3 SECONDS
#define PERSON_RECORD_MATCH_MIN 8 // known characters a smudged print needs before it can match

/obj/item/weapon/person_record
	name = "person record"
	desc = "A sheet of notes about one person: their names, what they look like and when each thing was learned. Use it in hand to read it. Clip a fingerprint card to it to add their prints."
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "paper_words"
	item_state = "paper"
	w_class = ITEM_SIZE_TINY
	throwforce = 0
	flammable = TRUE
	var/subject_token = null // the person's hidden identity token
	var/list/facts = null // f/ft, l/lt, n/nt names with minutes; a/s appearance and when it was seen
	var/list/prints = null // full print -> minute the card was clipped
	var/language_id = null // written language it is in
	var/as_of = null // minute it was last written or updated
	var/notes = null // short free text

/// Returns the words a record goes by: the newest name in it, else the description.
/obj/item/weapon/person_record/proc/subject_label()
	if (!islist(facts))
		return "someone"
	var/named = recognition_entry_name(facts)
	if (named)
		return named
	return istext(facts["a"]) ? facts["a"] : "someone"

/obj/item/weapon/person_record/proc/update_label()
	name = "person record ([subject_label()])"

/obj/item/weapon/person_record/examine(mob/user)
	..()
	if (isnum(as_of))
		to_chat(user, SPAN_NOTICE("It was last brought up to date [person_record_age(as_of)]."))
	if (prints && prints.len)
		to_chat(user, SPAN_NOTICE("A fingerprint card is clipped to it."))

/obj/item/weapon/person_record/attack_self(mob/user)
	read_record(user)

/obj/item/weapon/person_record/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/forensics/sample/print))
		clip_card(W, user)
		return
	if (istype(W, /obj/item/weapon/pen) && ishuman(user))
		var/mob/living/human/H = user
		H.update_person_record(src)
		return
	return ..()

/// Shows the record to user and merges anything newer into their memory.
/obj/item/weapon/person_record/proc/read_record(mob/user)
	if (!ishuman(user))
		to_chat(user, person_record_text(src))
		return
	var/mob/living/human/H = user
	if (!paper_knows_written_language(H, language_id))
		to_chat(H, SPAN_WARNING("You can't read the writing on \the [src]."))
		return
	if (!do_reading(H, PERSON_RECORD_READ_TIME, src) || loc != H)
		return
	to_chat(H, person_record_text(src))
	if (subject_token == H.get_identity_token())
		to_chat(H, SPAN_NOTICE("It is about you."))
	else if (H.recognition_merge(subject_token, facts))
		to_chat(H, SPAN_NOTICE("You commit what it says to memory."))
	else
		to_chat(H, SPAN_NOTICE("Nothing in it is newer than what you already know."))

/// Clips a fingerprint card taken from a person to the record.
/obj/item/weapon/person_record/proc/clip_card(obj/item/weapon/forensics/sample/print/card, mob/user)
	if (!card.evidence || !card.evidence.len)
		to_chat(user, SPAN_WARNING("\The [card] is blank."))
		return
	if (!card.subject_token)
		to_chat(user, SPAN_WARNING("Those prints were lifted from a surface. Only prints taken from a person belong on a record."))
		return
	LAZYINITLIST(prints)
	for (var/print in card.evidence)
		if (istext(print) && is_complete_print(card.evidence[print]))
			prints -= print
			prints[print] = recognition_now()
	while (prints.len > PERSON_RECORD_PRINTS_MAX)
		prints.Cut(1, 2)
	user.unEquip(card)
	qdel(card)
	as_of = recognition_now()
	to_chat(user, SPAN_NOTICE("You clip the fingerprint card to \the [src]."))

/// Returns the minute-age of a record in words, such as "today" or "3 days ago".
/proc/person_record_age(when)
	var/minutes = max(0, recognition_now() - when)
	if (minutes < 60)
		return "within the hour"
	if (minutes < 24 * 60)
		return "[round(minutes / 60)] hour\s ago"
	return "[round(minutes / (24 * 60))] day\s ago"

/// Returns the text a reader sees: each fact with when it was learned.
/proc/person_record_text(obj/item/weapon/person_record/R)
	var/list/lines = list("<b>Record: [R.subject_label()]</b>")
	var/list/F = islist(R.facts) ? R.facts : list()
	var/list/labels = list("n" = "Full name", "f" = "First name", "l" = "Last name")
	for (var/part in labels)
		if (istext(F[part]) && isnum(F["[part]t"]))
			lines += "[labels[part]]: [F[part]] (learned [person_record_age(F["[part]t"])])"
	if (istext(F["a"]))
		lines += "Looks like: [F["a"]][isnum(F["s"]) ? " (seen [person_record_age(F["s"])][istext(F["w"]) ? " at [F["w"]]" : ""])" : ""]"
	if (R.prints && R.prints.len)
		lines += "Fingerprints on file: [R.prints.len]"
	if (R.notes)
		lines += "Notes: [R.notes]"
	if (isnum(R.as_of))
		lines += "<i>Written [person_record_age(R.as_of)].</i>"
	return jointext(lines, "<br>")

/// Copies the facts of memory entry into a record's fact list, keeping their original times.
/proc/person_record_facts(list/entry)
	var/list/F = list()
	if (!islist(entry))
		return F
	for (var/part in list("f", "l", "n"))
		if (istext(entry[part]) && isnum(entry["[part]t"]))
			F[part] = entry[part]
			F["[part]t"] = entry["[part]t"]
	if (istext(entry["a"]) && isnum(entry["s"]))
		F["a"] = entry["a"]
		F["s"] = entry["s"]
		if (istext(entry["w"]))
			F["w"] = entry["w"]
	return F

/// Merges newer facts from source into target, newest time wins per fact. Returns TRUE when target changed.
/proc/person_record_merge_facts(list/target, list/source)
	. = FALSE
	for (var/part in list("f", "l", "n"))
		if (!istext(source[part]) || !isnum(source["[part]t"]))
			continue
		if (!isnum(target["[part]t"]) || source["[part]t"] > target["[part]t"])
			target[part] = source[part]
			target["[part]t"] = source["[part]t"]
			. = TRUE
	if (istext(source["a"]) && isnum(source["s"]) && (!isnum(target["s"]) || source["s"] > target["s"]))
		target["a"] = source["a"]
		target["s"] = source["s"]
		if (istext(source["w"]))
			target["w"] = source["w"]
		else
			target -= "w"
		. = TRUE

/// Returns what this character knows of themselves as a memory entry: their own name and looks, known for certain right now.
/mob/living/human/proc/self_entry()
	var/now = recognition_now()
	var/list/entry = list("n" = real_name, "nt" = now, "a" = copytext(appearance_name(), 1, RECOGNITION_NAME_MAX + 1), "s" = now)
	recognition_note_place(entry, src)
	return entry

/// Returns the memory entry for token: this character's own record when it is their token, else who they remember, or null.
/mob/living/human/proc/person_entry(token)
	if (!istext(token))
		return null
	if (token == get_identity_token())
		return self_entry()
	var/list/entry = acquaintances ? acquaintances[token] : null
	return islist(entry) ? entry : null

/// Returns a pen this human holds or carries, or null.
/mob/living/human/proc/person_record_pen()
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (istype(I, /obj/item/weapon/pen))
			return I
	for (var/obj/item/weapon/pen/P in get_contents())
		return P
	return null

/// Returns the written language this human writes records in, or null when they can't write.
/mob/living/human/proc/person_record_language()
	. = paper_written_default_language(src)
	if (!.)
		var/list/choices = paper_written_language_choices(src)
		if (choices.len)
			var/list/first = choices[1]
			. = first["id"]

/// Returns TRUE when paper is an unused plain sheet.
/proc/person_record_blank_paper(obj/item/weapon/paper/P)
	return istype(P) && P.type == /obj/item/weapon/paper && !length(P.info) && !P.document_record && !length(P.stamped)

/// Returns the people this human could write a record about: label -> token.
/mob/living/human/proc/person_record_choices()
	var/list/choices = list("Yourself ([real_name])" = get_identity_token())
	for (var/token in acquaintances)
		var/list/entry = acquaintances[token]
		if (!islist(entry))
			continue
		var/label = recognition_entry_name(entry)
		if (!label)
			label = istext(entry["a"]) ? entry["a"] : null
		if (!label)
			continue
		if (choices[label])
			label = "[label] ([choices.len + 1])"
		choices[label] = token
	return choices

/// Writes what this human remembers about token onto a blank sheet. Returns the new record, or null.
/mob/living/human/proc/write_person_record(token, obj/item/weapon/paper/P)
	var/list/entry = person_entry(token)
	if (!islist(entry) || !person_record_blank_paper(P))
		return null
	if (!person_record_pen())
		to_chat(src, SPAN_WARNING("You need a pen to write with."))
		return null
	var/language = person_record_language()
	if (!language)
		to_chat(src, SPAN_WARNING("You don't know how to write in any language."))
		return null
	if (!do_reading(src, PERSON_RECORD_WRITE_TIME, P) || QDELETED(P) || P.loc != src || !person_record_blank_paper(P))
		return null
	var/obj/item/weapon/person_record/R = new(get_turf(src))
	R.subject_token = token
	R.facts = person_record_facts(entry)
	R.language_id = language
	R.as_of = recognition_now()
	R.update_label()
	unEquip(P)
	qdel(P)
	put_in_hands(R)
	to_chat(src, SPAN_NOTICE("You write down what you know about [R.subject_label()]."))
	return R

/// Adds anything newer this human knows to an existing record of the same person.
/mob/living/human/proc/update_person_record(obj/item/weapon/person_record/R)
	if (!paper_knows_written_language(src, R.language_id))
		to_chat(src, SPAN_WARNING("You can't write in the language \the [R] is written in."))
		return FALSE
	var/list/entry = person_entry(R.subject_token)
	if (!islist(entry))
		to_chat(src, SPAN_NOTICE("You don't know anything about [R.subject_label()] to add."))
		return FALSE
	var/list/mine = person_record_facts(entry)
	var/list/merged = islist(R.facts) ? R.facts.Copy() : list()
	if (!person_record_merge_facts(merged, mine))
		var/typed = player_input(src, "Nothing you know is newer. Add a note instead? (Leave empty to stop.)", "Person Record", R.notes, "text", null, TRUE)
		typed = copytext(sanitize(typed), 1, PERSON_RECORD_NOTES_MAX + 1)
		if (!typed || QDELETED(R) || !Adjacent(R))
			return FALSE
		R.notes = typed
		R.as_of = recognition_now()
		to_chat(src, SPAN_NOTICE("You write a note on \the [R]."))
		return TRUE
	if (!do_reading(src, PERSON_RECORD_WRITE_TIME, R) || QDELETED(R) || !Adjacent(R))
		return FALSE
	R.facts = merged
	R.as_of = recognition_now()
	R.update_label()
	to_chat(src, SPAN_NOTICE("You bring \the [R] up to date."))
	return TRUE

/// Copies record R onto a blank sheet by hand, keeping every fact's original time.
/mob/living/human/proc/copy_person_record(obj/item/weapon/person_record/R, obj/item/weapon/paper/P)
	if (!person_record_blank_paper(P) || !person_record_pen())
		to_chat(src, SPAN_WARNING("You need a blank sheet of paper and a pen to copy it."))
		return null
	if (!paper_knows_written_language(src, R.language_id))
		to_chat(src, SPAN_WARNING("You can't read the writing on \the [R]."))
		return null
	if (!do_reading(src, PERSON_RECORD_WRITE_TIME, R) || QDELETED(P) || QDELETED(R) || P.loc != src || !person_record_blank_paper(P))
		return null
	var/obj/item/weapon/person_record/C = new(get_turf(src))
	C.subject_token = R.subject_token
	C.facts = islist(R.facts) ? R.facts.Copy() : list()
	C.prints = R.prints ? R.prints.Copy() : null
	C.language_id = R.language_id
	C.as_of = R.as_of
	C.notes = R.notes
	C.update_label()
	unEquip(P)
	qdel(P)
	put_in_hands(C)
	to_chat(src, SPAN_NOTICE("You copy \the [R] out by hand."))
	return C

/mob/living/human/verb/write_person_record_verb()
	set name = "Write Person Record"
	set category = "IC"
	set desc = "Write down what you know about someone, holding a blank sheet of paper and with a pen on you. Hold a record instead to copy it."
	if (usr != src || stat != CONSCIOUS || restrained())
		return
	var/obj/item/weapon/paper/P
	var/obj/item/weapon/person_record/R
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (person_record_blank_paper(I))
			P = I
		else if (istype(I, /obj/item/weapon/person_record))
			R = I
	if (!P)
		to_chat(src, SPAN_WARNING("Hold a blank sheet of paper first."))
		return
	if (R)
		copy_person_record(R, P)
		return
	var/list/choices = person_record_choices()
	if (!choices.len)
		to_chat(src, SPAN_NOTICE("You don't know anyone well enough to write about them."))
		return
	var/pick = player_input(src, "Who do you write about?", "Write Person Record", null, "anything", choices, TRUE)
	if (!pick || !choices[pick] || usr != src || stat != CONSCIOUS)
		return
	write_person_record(choices[pick], P)

/// Returns person records this human carries (bags included) or that lie within one tile of center.
/proc/person_records_near(mob/user, atom/center)
	var/list/found = list()
	if (user)
		for (var/obj/item/weapon/person_record/R in user.get_contents())
			found |= R
	if (center)
		for (var/turf/T in range(1, get_turf(center)))
			for (var/obj/O in storey_contents(T, center))
				if (istype(O, /obj/item/weapon/person_record))
					found |= O
				else if (O.contents.len && !ismob(O))
					for (var/obj/item/weapon/person_record/R in O)
						found |= R
	return found

/// Returns 2 when lifted matches print exactly, 1 when every visible part of a smudged print agrees, else 0.
/proc/person_record_print_match(lifted, print)
	if (!istext(lifted) || !istext(print) || length(lifted) != length(print))
		return 0
	if (lifted == print)
		return 2
	var/known = 0
	for (var/i = 1 to length(lifted))
		var/c = copytext(lifted, i, i + 1)
		if (c == "*")
			continue
		if (c != copytext(print, i, i + 1))
			return 0
		known++
	return known >= PERSON_RECORD_MATCH_MIN ? 1 : 0

/// Returns report lines naming the nearby records whose prints match the card's.
/proc/person_record_match_report(obj/item/weapon/forensics/sample/print/card, mob/user, atom/center)
	if (!card || !card.evidence || !card.evidence.len)
		return ""
	var/list/records = person_records_near(user, center)
	if (!records.len)
		return ""
	var/list/lines = list()
	for (var/key in card.evidence)
		var/lifted = card.evidence[key]
		for (var/obj/item/weapon/person_record/R in records)
			if (!R.prints)
				continue
			for (var/print in R.prints)
				var/score = person_record_print_match(lifted, print)
				if (score == 2)
					lines += "[lifted] matches the prints on the record of [R.subject_label()]."
				else if (score == 1)
					lines += "[lifted] could belong to [R.subject_label()]: every visible ridge agrees."
	if (!lines.len)
		return "<br>No print on the records at hand matches.<br>"
	return "<br><b>Compared with the records at hand:</b><br>[jointext(lines, "<br>")]<br>"

#undef PERSON_RECORD_PRINTS_MAX
#undef PERSON_RECORD_NOTES_MAX
#undef PERSON_RECORD_WRITE_TIME
#undef PERSON_RECORD_READ_TIME
#undef PERSON_RECORD_MATCH_MIN
