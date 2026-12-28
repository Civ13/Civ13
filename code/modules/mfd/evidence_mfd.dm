// ============================================================
// The evidence display (docs/vehicle-mfd.md "Evidence display")
// ------------------------------------------------------------
// What a character knows as an investigator, on the shared multi-function
// display frame (mfd.dm), kind "evidence":
//
// - PEOPLE: everyone they remember (recognition.dm): the name they know or
//   how the person looked, each name with when it was learned, when and where
//   they were last seen. Keys: forget, pin to the case, write a record.
// - THINGS: the objects they chose to remember (recognition_references.dm).
//   Keys: forget, pin.
// - RECORDS: person records on paper (person_records.dm) they carry or that
//   lie within reach. Keys: read, copy.
// - CASE: their case board: up to EVIDENCE_PINS people and things pinned,
//   each with a short note, and labelled links between pins. Saved with the
//   character and carried by region travel.
//
// It shows only what the character remembers or holds: never a real name they
// have not learned. The source is one /datum/evidence_board per character, kept
// out of the world.
// ============================================================

#define EVIDENCE_PINS 20
#define EVIDENCE_LINKS 40
#define EVIDENCE_NOTE_MAX 80

/mob/living/human/var/tmp/datum/evidence_board/evidence_board = null // owned
// The case board: list("pins" = list(list("k" = "p"|"t", "id" = token or memory id, "n" = note)), "links" = list(list("a" = pin id, "b" = pin id, "n" = label)))
/mob/living/human/var/list/case_board = null

/datum/evidence_board
	var/datum/weakref/owner_ref = null // weak, so the board never keeps a character alive
	var/tmp/prompting = FALSE

/datum/evidence_board/New(mob/living/human/H)
	..()
	owner_ref = WEAKREF(H)

/datum/evidence_board/Destroy()
	owner_ref = null
	prompting = FALSE
	return ..()

/// Returns the character this board belongs to, or null once they are gone.
/datum/evidence_board/proc/owner()
	var/mob/living/human/H = owner_ref ? owner_ref.resolve() : null
	return istype(H) && !QDELETED(H) ? H : null

/// Player verb: opens the evidence display.
/mob/living/human/verb/evidence_display()
	set name = "Evidence Display"
	set category = "IC"
	set desc = "Open a display of the people and things you remember, the person records at hand and your case board."
	if (usr != src)
		return
	if (!evidence_board || QDELETED(evidence_board))
		evidence_board = new /datum/evidence_board(src)
	var/why = vehicle_mfd_open(src, evidence_board)
	if (why)
		to_chat(src, SPAN_WARNING(why))

/datum/evidence_board/mfd_kind()
	return "evidence"

/datum/evidence_board/mfd_pages(mob/user)
	return user && user == owner() ? list("PEOPLE", "THINGS", "RECORDS", "CASE") : null

/datum/evidence_board/mfd_usable(mob/user)
	var/mob/living/human/H = owner()
	return H && user == H && H.stat != DEAD

/datum/evidence_board/mfd_title(mob/user)
	return "EVIDENCE"

/datum/evidence_board/mfd_reading(page, mob/user, datum/mfd/view)
	var/mob/living/human/owner = owner()
	if (!owner)
		return list()
	switch (page)
		if ("PEOPLE")
			return owner.evidence_people()
		if ("THINGS")
			return owner.evidence_things()
		if ("RECORDS")
			return owner.evidence_records()
		if ("CASE")
			return owner.evidence_case()
	return list()

/datum/evidence_board/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = owner()
	if (!H || user != H)
		return "That is not your display."
	if (H.incapacitated() || H.restrained())
		return "You cannot work the board like this."
	switch (order)
		if ("forget")
			if (page == "PEOPLE" && value == H.get_identity_token())
				return "You can't forget yourself."
			if (page == "PEOPLE" && H.acquaintances && islist(H.acquaintances[value]))
				H.acquaintances -= value
				H.case_unpin(value)
				return mfd_done(view, "Forgotten.")
			if (page == "THINGS" && H.remembered_things && islist(H.remembered_things[value]))
				H.remembered_things -= value
				H.case_unpin(value)
				return mfd_done(view, "Forgotten.")
			return "You don't remember that."
		if ("pin")
			if (page == "PEOPLE" && H.person_entry(value))
				return H.case_pin("p", value, view)
			if (page == "THINGS" && H.remembered_things && islist(H.remembered_things[value]))
				return H.case_pin("t", value, view)
			return "You don't remember that."
		if ("record")
			if (page != "PEOPLE" || !H.person_entry(value))
				return "You don't remember them."
			var/obj/item/weapon/paper/P = H.evidence_blank_paper()
			if (!P)
				return "Hold a blank sheet of paper to write on."
			return H.write_person_record(value, P) ? null : "You did not finish writing."
		if ("read", "copy")
			if (page != "RECORDS")
				return null
			var/obj/item/weapon/person_record/R = H.evidence_record_by_ref(value)
			if (!R)
				return "That record is no longer at hand."
			if (order == "read")
				if (R.loc != H && !H.put_in_hands(R))
					return "Pick it up to read it."
				R.read_record(H)
				return null
			var/obj/item/weapon/paper/P = H.evidence_blank_paper()
			if (!P)
				return "Hold a blank sheet of paper to copy onto."
			return H.copy_person_record(R, P) ? null : "You did not finish the copy."
		if ("unpin")
			if (page != "CASE")
				return null
			return H.case_unpin(value) ? mfd_done(view, "Unpinned.") : "That is not on the board."
		if ("note")
			if (page != "CASE")
				return null
			if (prompting)
				return "Finish what you are writing first."
			var/list/pin = H.case_find_pin(value)
			if (!pin)
				return "That is not on the board."
			prompting = TRUE
			var/typed = player_input(H, "A short note for this pin (leave empty to clear it).", "Case Board", pin["n"], "text", null, TRUE)
			prompting = FALSE
			if (isnull(typed) || QDELETED(src) || QDELETED(H) || H.stat != CONSCIOUS || H.incapacitated() || H.restrained())
				return null
			pin = H.case_find_pin(value)
			if (!pin)
				return null
			typed = copytext(trim(sanitize(typed)), 1, EVIDENCE_NOTE_MAX + 1)
			pin["n"] = typed
			return mfd_done(view, typed ? "Noted." : "Note cleared.")
		if ("link")
			if (page != "CASE")
				return null
			if (prompting)
				return "Finish what you are writing first."
			var/list/ends = splittext("[value]", "|")
			if (ends.len != 2)
				return "Pick two pins to link."
			prompting = TRUE
			. = H.case_link(ends[1], ends[2], view)
			prompting = FALSE
			return .
		if ("unlink")
			if (page != "CASE")
				return null
			var/index = text2num(value)
			var/list/links = H.case_board ? H.case_board["links"] : null
			if (!islist(links) || !isnum(index) || index < 1 || index > links.len)
				return "There is no such link."
			links.Cut(index, index + 1)
			return mfd_done(view, "Link removed.")
		if ("clear")
			if (page != "CASE")
				return null
			H.case_board = null
			return mfd_done(view, "The board is clear.")
	return "Nothing answers."

// ---------------------------------------------------------------- readings

/// Returns the PEOPLE page: everyone remembered, most recently seen first.
/mob/living/human/proc/evidence_people()
	var/list/rows = list()
	var/now = recognition_now()
	var/me = get_identity_token()
	var/list/tokens = list(me)
	if (acquaintances)
		tokens += acquaintances
	for (var/token in tokens)
		var/list/entry = person_entry(token)
		if (!islist(entry))
			continue
		var/list/names = list()
		var/list/labels = list("n" = "Full name", "f" = "First name", "l" = "Last name")
		for (var/part in labels)
			if (istext(entry[part]) && isnum(entry["[part]t"]))
				names += list(list("k" = labels[part], "v" = entry[part], "t" = person_record_age(entry["[part]t"])))
		rows += list(list(
			"id" = token,
			"name" = recognition_entry_name(entry),
			"look" = istext(entry["a"]) ? entry["a"] : null,
			"seen" = token == me ? null : (isnum(entry["s"]) ? person_record_age(entry["s"]) : null),
			"ago" = token == me ? -1 : (isnum(entry["s"]) ? now - entry["s"] : null),
			"where" = token == me ? null : (istext(entry["w"]) ? entry["w"] : null),
			"faded" = token == me ? FALSE : !recognition_fresh(entry),
			"self" = token == me,
			"masked" = istext(entry["m"]),
			"pinned" = !!case_find_pin(token),
			"names" = names))
	rows = sortTim(rows, /proc/evidence_sort_recent)
	// You always come first.
	for (var/i in 1 to rows.len)
		var/list/row = rows[i]
		if (row["self"] && i != 1)
			rows.Cut(i, i + 1)
			rows.Insert(1, list(row))
			break
	return list("people" = rows, "count" = max(0, rows.len - 1), "max" = RECOGNITION_MEMORY_MAX, "paper" = !!evidence_blank_paper(), "masked_world" = names_masked())

/// Sorts evidence rows by how long ago they were seen, most recent first.
/proc/evidence_sort_recent(list/a, list/b)
	var/x = isnum(a["ago"]) ? a["ago"] : INFINITY
	var/y = isnum(b["ago"]) ? b["ago"] : INFINITY
	return x - y

/// Returns the THINGS page: every remembered object.
/mob/living/human/proc/evidence_things()
	var/list/rows = list()
	var/now = recognition_now()
	for (var/id in remembered_things)
		var/list/entry = remembered_things[id]
		if (!islist(entry))
			continue
		rows += list(list(
			"id" = id,
			"label" = istext(entry["l"]) ? entry["l"] : "something",
			"seen" = isnum(entry["s"]) ? person_record_age(entry["s"]) : null,
			"ago" = isnum(entry["s"]) ? now - entry["s"] : null,
			"where" = istext(entry["w"]) ? entry["w"] : null,
			"pinned" = !!case_find_pin(id)))
	rows = sortTim(rows, /proc/evidence_sort_recent)
	return list("things" = rows, "count" = rows.len)

/// Returns the RECORDS page: person records carried or within reach.
/mob/living/human/proc/evidence_records()
	var/list/rows = list()
	var/list/near = person_records_near(src, src)
	var/list/carried = near.len ? get_contents() : null
	for (var/obj/item/weapon/person_record/R in near)
		rows += list(list(
			"ref" = "\ref[R]",
			"name" = R.subject_label(),
			"written" = isnum(R.as_of) ? person_record_age(R.as_of) : null,
			"prints" = R.prints ? R.prints.len : 0,
			"notes" = !!R.notes,
			"readable" = paper_knows_written_language(src, R.language_id),
			"carried" = (carried && (R in carried)),
			"known" = !!(acquaintances && islist(acquaintances[R.subject_token]))))
	return list("records" = rows, "count" = rows.len, "paper" = !!evidence_blank_paper())

/// Returns the CASE page: the pins with their labels as known now, and the links.
/mob/living/human/proc/evidence_case()
	var/list/pins = list()
	var/list/links = list()
	if (islist(case_board))
		for (var/list/pin in case_board["pins"])
			pins += list(list("id" = pin["id"], "kind" = pin["k"] == "p" ? "person" : "thing", "label" = case_pin_label(pin), "note" = pin["n"]))
		var/index = 0
		for (var/list/L in case_board["links"])
			index++
			links += list(list("i" = index, "a" = L["a"], "b" = L["b"], "label" = L["n"]))
	return list("pins" = pins, "links" = links, "max_pins" = EVIDENCE_PINS, "max_links" = EVIDENCE_LINKS)

// ---------------------------------------------------------------- the case board

/// Returns the pin for id on the case board, or null.
/mob/living/human/proc/case_find_pin(id)
	if (!islist(case_board) || !istext(id))
		return null
	for (var/list/pin in case_board["pins"])
		if (pin["id"] == id)
			return pin
	return null

/// Returns how a pin reads now: the known name or look for a person, the label for a thing.
/mob/living/human/proc/case_pin_label(list/pin)
	if (pin["k"] == "p")
		var/list/entry = person_entry(pin["id"])
		if (!islist(entry))
			return "someone forgotten"
		var/named = recognition_entry_name(entry)
		return named ? named : (istext(entry["a"]) ? entry["a"] : "someone")
	var/list/thing = remembered_things ? remembered_things[pin["id"]] : null
	return islist(thing) && istext(thing["l"]) ? thing["l"] : "something forgotten"

/// Pins a person ("p") or thing ("t") to the case board. Returns a line for the display.
/mob/living/human/proc/case_pin(kind, id, datum/mfd/view = null)
	if (case_find_pin(id))
		return "It is already on the board."
	if (!islist(case_board))
		case_board = list("pins" = list(), "links" = list())
	var/list/pins = case_board["pins"]
	if (pins.len >= EVIDENCE_PINS)
		return "The board is full."
	pins += list(list("k" = kind, "id" = id, "n" = ""))
	return mfd_done(view, "Pinned to the case.")

/// Takes id off the case board with its links. Returns TRUE when it was there.
/mob/living/human/proc/case_unpin(id)
	var/list/pin = case_find_pin(id)
	if (!pin)
		return FALSE
	var/list/pins = case_board["pins"]
	pins -= list(pin)
	var/list/links = case_board["links"]
	for (var/list/L in links.Copy())
		if (L["a"] == id || L["b"] == id)
			links -= list(L)
	return TRUE

/// Links two pins with a label asked of the player. Returns a line for the display.
/mob/living/human/proc/case_link(a, b, datum/mfd/view = null)
	if (a == b || !case_find_pin(a) || !case_find_pin(b))
		return "Pick two different pins."
	var/list/links = case_board["links"]
	if (links.len >= EVIDENCE_LINKS)
		return "The board has no room for more string."
	for (var/list/L in links)
		if ((L["a"] == a && L["b"] == b) || (L["a"] == b && L["b"] == a))
			return "They are already linked."
	var/typed = player_input(src, "What links them? (A few words, or leave empty.)", "Case Board", null, "text", null, TRUE)
	if (isnull(typed) || QDELETED(src) || stat != CONSCIOUS || incapacitated() || restrained() || !islist(case_board) || !case_find_pin(a) || !case_find_pin(b))
		return null
	links = case_board["links"]
	if (!islist(links) || links.len >= EVIDENCE_LINKS)
		return null
	for (var/list/L in links)
		if ((L["a"] == a && L["b"] == b) || (L["a"] == b && L["b"] == a))
			return null
	typed = copytext(trim(sanitize(typed)), 1, EVIDENCE_NOTE_MAX + 1)
	links += list(list("a" = a, "b" = b, "n" = typed))
	return mfd_done(view, "Linked.")

/// Returns a cleaned copy of a case board, dropping anything malformed. Used for travel.
/proc/case_board_clean(list/B)
	if (!islist(B) || !islist(B["pins"]))
		return null
	var/list/pins = list()
	var/list/ids = list()
	for (var/list/pin in B["pins"])
		if (!islist(pin) || !(pin["k"] in list("p", "t")) || !recognition_token_valid(pin["id"]) || ids[pin["id"]])
			continue
		var/note = istext(pin["n"]) && !findtext(pin["n"], "<") ? copytext(pin["n"], 1, EVIDENCE_NOTE_MAX * 6 + 1) : ""
		pins += list(list("k" = pin["k"], "id" = pin["id"], "n" = note))
		ids[pin["id"]] = TRUE
		if (pins.len >= EVIDENCE_PINS)
			break
	if (!pins.len)
		return null
	var/list/links = list()
	if (islist(B["links"]))
		for (var/list/L in B["links"])
			if (!islist(L) || !ids[L["a"]] || !ids[L["b"]] || L["a"] == L["b"])
				continue
			var/label = istext(L["n"]) && !findtext(L["n"], "<") ? copytext(L["n"], 1, EVIDENCE_NOTE_MAX * 6 + 1) : ""
			links += list(list("a" = L["a"], "b" = L["b"], "n" = label))
			if (links.len >= EVIDENCE_LINKS)
				break
	return list("pins" = pins, "links" = links)

// ---------------------------------------------------------------- helpers

/// Returns a blank sheet this human holds, or null.
/mob/living/human/proc/evidence_blank_paper()
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (person_record_blank_paper(I))
			return I
	return null

/// Returns the person record at hand whose reference is ref, or null.
/mob/living/human/proc/evidence_record_by_ref(ref)
	if (!istext(ref) || length(ref) > 24)
		return null
	var/obj/item/weapon/person_record/R = locate(ref)
	if (!istype(R) || !(R in person_records_near(src, src)))
		return null
	return R

// ---------------------------------------------------------------- pointing someone out

/// Player verb: points at someone you know and says who they are, so those who see them learn the name.
/mob/living/human/verb/point_out_person()
	set name = "Point Out"
	set category = "IC"
	set desc = "Point at someone you know and say their name, so others who can see them learn it."
	if (usr != src || stat != CONSCIOUS || restrained())
		return
	if (!names_masked())
		to_chat(src, SPAN_NOTICE("Everyone already knows names here."))
		return
	var/list/choices = list()
	for (var/mob/living/human/H in view(world.view, src))
		if (H == src || (H.face_hidden() && !saw_masking(H)))
			continue
		var/list/entry = acquaintance_entry(H)
		if (entry && recognition_entry_name(entry))
			choices[known_name_of(H, FALSE)] = H
	if (!choices.len)
		to_chat(src, SPAN_NOTICE("You don't see anyone here you could name."))
		return
	var/pick = player_input(src, "Who do you point out?", "Point Out", null, "anything", choices, TRUE)
	var/mob/living/human/target = choices[pick]
	if (!target || usr != src || stat != CONSCIOUS || !(target in view(world.view, src)))
		return
	point_out(target)

/// Points at target and names them aloud; hearers who can see target's face learn the name as told.
/mob/living/human/proc/point_out(mob/living/human/target)
	var/list/entry = acquaintance_entry(target)
	var/named = entry ? recognition_entry_name(entry) : null
	if (!named)
		return FALSE
	visible_message("<b>[src]</b> points at [target].")
	say("That's [named].")
	var/list/parts = list()
	if (istext(entry["n"]) && entry["n"] == named)
		parts["n"] = named
	else
		for (var/part in list("f", "l"))
			if (istext(entry[part]))
				parts[part] = entry[part]
	for (var/mob/living/human/M in hearers(world.view, src))
		if (M == src || M == target || M.stat != CONSCIOUS || is_blind(M) || !(target in view(M)))
			continue
		if (target.face_hidden() && !M.saw_masking(target))
			continue
		for (var/part in parts)
			M.learn_name(target, part, parts[part])
	return TRUE

#undef EVIDENCE_PINS
#undef EVIDENCE_LINKS
#undef EVIDENCE_NOTE_MAX
