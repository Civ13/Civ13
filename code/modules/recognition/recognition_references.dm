// Referring to one particular thing. Pointing at something gives everyone who
// saw the point a short tag for it, such as [R3], each player with their own
// numbers. Typing a tag in speech names that exact thing: each hearer gets
// their own link when they can see it, already hold a tag for it or remember
// it; anyone else reads its plain name. A link puts a marker over the thing
// and examines it while it is in view.
//
// Tags are temporary and hold only weak references, so they never keep a
// deleted object alive: at most REFERENCE_TAG_MAX per client, each dropped
// REFERENCE_TAG_LIFE after its last use, all gone on logout, never saved.
// Only Remember This makes something last: the object gets a small saved id
// and the character's memory keeps a label for it, with no global list. The
// memory is only checked when that character examines the thing.

#define REFERENCE_TAG_MAX 30
#define REFERENCE_TAG_LIFE (10 MINUTES)
#define REMEMBERED_THINGS_MAX 100
#define REMEMBERED_LABEL_MAX 40

/client/var/tmp/datum/reference_tags/reference_tags = null

/// Returns this client's tag table, making it the first time.
/client/proc/get_reference_tags()
	if (!reference_tags)
		reference_tags = new /datum/reference_tags(src)
	return reference_tags

/datum/reference_tags
	var/client/owner = null
	var/serial = 0
	// id -> list(weakref, last use world.time)
	var/list/tags = null

/datum/reference_tags/New(client/C)
	owner = C
	..()

/datum/reference_tags/Destroy()
	owner = null
	tags = null
	return ..()

/// Drops expired tags, tags whose thing is gone, and the oldest beyond the cap.
/datum/reference_tags/proc/prune()
	for (var/id in tags?.Copy())
		var/list/T = tags[id]
		var/datum/weakref/W = T[1]
		if (world.time - T[2] > REFERENCE_TAG_LIFE || !W?.resolve())
			tags -= id
	while (length(tags) > REFERENCE_TAG_MAX)
		var/oldest
		var/oldest_time = INFINITY
		for (var/id in tags)
			var/list/T = tags[id]
			if (T[2] < oldest_time)
				oldest = id
				oldest_time = T[2]
		tags -= oldest

/// Returns the id this client uses for A, reusing a live tag or making a new one.
/datum/reference_tags/proc/tag_for(atom/A)
	if (!A || QDELETED(A))
		return null
	var/datum/weakref/ref = WEAKREF(A)
	for (var/id in tags)
		var/list/T = tags[id]
		if (T[1] == ref)
			T[2] = world.time
			return id
	serial++
	var/id = "R[serial]"
	LAZYINITLIST(tags)
	tags[id] = list(ref, world.time)
	prune()
	return id

/// Returns the thing a tag names, or null when it expired or is gone. Using it keeps it alive.
/datum/reference_tags/proc/resolve(id)
	if (!tags || !istext(id))
		return null
	var/list/T = tags[id]
	if (!T)
		return null
	var/datum/weakref/W = T[1]
	var/atom/A = W?.resolve()
	if (!A || world.time - T[2] > REFERENCE_TAG_LIFE)
		tags -= id
		return null
	T[2] = world.time
	return A

/// Returns TRUE when this client holds a live tag for A.
/datum/reference_tags/proc/holds(atom/A)
	if (!tags || !A || !A.weak_reference)
		return FALSE
	for (var/id in tags)
		var/list/T = tags[id]
		if (T[1] == A.weak_reference && world.time - T[2] <= REFERENCE_TAG_LIFE)
			return TRUE
	return FALSE

/datum/reference_tags/Topic(href, list/href_list)
	var/mob/user = usr
	if (!owner || !user || user.client != owner)
		return
	var/id = href_list["reftag"]
	var/atom/A = resolve(id)
	if (!A)
		to_chat(user, SPAN_WARNING("You have lost track of that."))
		return
	if (href_list["act"] == "remember")
		user.remember_thing(A)
		return
	var/in_sight = (A in view(user))
	if (in_sight)
		reference_marker(owner, A)
		user.examinate(A)
	else
		var/known = user.remembered_thing_text(A)
		to_chat(user, known ? SPAN_NOTICE(known) : SPAN_NOTICE("You can't see [reference_label(user, A)] from here."))
	if (isobj(A) && !user.remembers_thing(A))
		to_chat(user, "<a href='?src=\ref[src];reftag=[id];act=remember'>Remember this</a>")

/// Shows a short arrow over A to one client only.
/proc/reference_marker(client/C, atom/A)
	var/turf/T = get_turf(A)
	if (!C || !T)
		return
	var/image/I = image('icons/mob/screen/effects.dmi', T, "arrow", 16)
	I.plane = CHAT_PLANE
	I.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	C.images += I
	if (C.free_view)
		C.free_view.stand_text(I)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(reference_marker_clear), C, I), 20)

/proc/reference_marker_clear(client/C, image/I)
	if (C)
		C.images -= I

/// Returns the plain words viewer uses for A: a known name for a person, else "the rifle".
/proc/reference_label(mob/viewer, atom/A)
	if (ishuman(A) && viewer)
		return viewer.known_name_of(A)
	return "\the [A]"

/// Returns how A is written for this mob: a link with this mob's own tag when they can see it, already track it or remember it, else plain words.
/mob/proc/reference_link_for(atom/A)
	var/label = reference_label(src, A)
	if (!client || !A || QDELETED(A))
		return label
	var/datum/reference_tags/tags = client.get_reference_tags()
	if (!((A in view(src)) || tags.holds(A) || remembers_thing(A)))
		return label
	var/id = tags.tag_for(A)
	return "<a href='?src=\ref[tags];reftag=[id]'>[label] \[[id]]</a>"

/mob/var/tmp/list/pending_references = null

/// Returns the tags this mob's line mentions, as id -> weakref, or null.
/mob/proc/spoken_references(text)
	if (!client || !client.reference_tags || !istext(text) || !findtext(text, "\[R"))
		return null
	var/datum/reference_tags/tags = client.reference_tags
	for (var/id in tags.tags?.Copy())
		if (findtext(text, "\[[id]]"))
			var/atom/A = tags.resolve(id)
			if (A)
				LAZYINITLIST(.)
				.[id] = WEAKREF(A)

/// Returns message with the speaker's tags swapped for this hearer's own links or words.
/mob/proc/hear_references(message, list/references, plain = FALSE)
	if (!istext(message) || !references)
		return message
	for (var/id in references)
		var/datum/weakref/W = references[id]
		var/atom/A = W?.resolve()
		var/words = "that"
		if (A)
			words = plain ? reference_label(src, A) : reference_link_for(A)
		message = replacetextEx(message, "\[[id]]", words)
	return message

/// Pointing gives everyone who saw it a tag for the thing pointed at.
/mob/living/proc/announce_point(atom/A)
	for (var/mob/M in viewers(world.view, src))
		if (!M.client || isobserver(M))
			continue
		var/who = M == src ? "You point" : "[capitalize(M.known_name_of(src))] points"
		to_chat(M, "<font size=1>[who] at [M.reference_link_for(A)].</font>")

// -- remembered things --------------------------------------------------------

/obj/var/memory_id = null
/mob/living/human/var/list/remembered_things = null

/// Returns this object's saved memory id, making one the first time anyone remembers it.
/obj/proc/get_memory_id()
	if (!recognition_token_valid(memory_id))
		memory_id = copytext(md5("\ref[src]:[rand(1, 1000000000)]:[rand(1, 1000000000)]"), 1, 17)
	return memory_id

/// Returns TRUE when this mob remembers A.
/mob/proc/remembers_thing(atom/A)
	return FALSE

/mob/living/human/remembers_thing(atom/A)
	if (!isobj(A) || !remembered_things)
		return FALSE
	var/obj/O = A
	return O.memory_id && islist(remembered_things[O.memory_id])

/// Returns what this mob remembers about A as a sentence, or null.
/mob/proc/remembered_thing_text(atom/A)
	return null

/mob/living/human/remembered_thing_text(atom/A)
	if (!remembers_thing(A))
		return null
	var/obj/O = A
	var/list/entry = remembered_things[O.memory_id]
	. = "You remember this: [entry["l"]]."
	if (istext(entry["w"]))
		. += " Last seen at [entry["w"]]."

/// Remembers A, asking for a label; remembering it again offers relabelling or forgetting.
/mob/proc/remember_thing(atom/A)
	to_chat(src, SPAN_WARNING("You can't keep that in mind."))

/mob/living/human/remember_thing(atom/A)
	if (!isobj(A) || stat != CONSCIOUS)
		return
	var/obj/O = A
	if (remembers_thing(O))
		var/choice = player_input(src, "You already remember this as [remembered_things[O.memory_id]["l"]].", "Remember", null, "anything", list("Give it another name", "Forget it"), TRUE)
		if (choice == "Forget it")
			remembered_things -= O.memory_id
			to_chat(src, SPAN_NOTICE("You put [O] out of your mind."))
			return
		if (choice != "Give it another name")
			return
	var/label = player_input(src, "What will you remember it as? (Leave empty for its name.)", "Remember", null, "text", null, TRUE)
	if (isnull(label) || stat != CONSCIOUS || QDELETED(O))
		return
	label = copytext(trim(html_encode(label)), 1, REMEMBERED_LABEL_MAX + 1)
	if (!length(label))
		label = copytext(html_encode("[O]"), 1, REMEMBERED_LABEL_MAX + 1)
	note_thing(O, label)
	to_chat(src, SPAN_NOTICE("You will remember this as [label]."))

/// Stores or refreshes a remembered object, with where and when it was seen.
/mob/living/human/proc/note_thing(obj/O, label = null)
	LAZYINITLIST(remembered_things)
	var/id = O.get_memory_id()
	var/list/entry = remembered_things[id]
	if (!islist(entry))
		entry = list()
		remembered_things[id] = entry
	if (label)
		entry["l"] = label
	entry["s"] = recognition_now()
	var/area/where = get_area(O)
	if (where)
		entry["w"] = copytext(html_encode(where.name), 1, REMEMBERED_LABEL_MAX + 1)
	while (remembered_things.len > REMEMBERED_THINGS_MAX)
		remembered_things.Cut(1, 2)

/// Called when this mob examines A: a remembered thing is recognised and its last sighting updated.
/mob/proc/recall_examined_thing(atom/A)
	return

/mob/living/human/recall_examined_thing(atom/A)
	var/text = remembered_thing_text(A)
	if (text)
		to_chat(src, SPAN_NOTICE(text))
		note_thing(A)

/obj/item/verb/remember_this()
	set name = "Remember This"
	set category = null
	set src in view()
	usr.remember_thing(src)

/obj/structure/verb/remember_this()
	set name = "Remember This"
	set category = null
	set src in view()
	usr.remember_thing(src)

/// Returns a cleaned copy of remembered things for saves and travel.
/proc/remembered_things_clean(list/L)
	if (!islist(L))
		return null
	var/list/clean = list()
	for (var/id in L)
		var/list/entry = L[id]
		if (!recognition_token_valid(id) || !islist(entry) || !istext(entry["l"]) || length(entry["l"]) > REMEMBERED_LABEL_MAX * 6)
			continue
		var/list/kept = list("l" = entry["l"])
		if (isnum(entry["s"]))
			kept["s"] = entry["s"]
		if (istext(entry["w"]) && length(entry["w"]) <= REMEMBERED_LABEL_MAX * 6)
			kept["w"] = entry["w"]
		clean[id] = kept
		if (clean.len >= REMEMBERED_THINGS_MAX)
			break
	return clean.len ? clean : null

#undef REFERENCE_TAG_MAX
#undef REFERENCE_TAG_LIFE
#undef REMEMBERED_THINGS_MAX
#undef REMEMBERED_LABEL_MAX
