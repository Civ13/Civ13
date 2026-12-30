// Players remember each other kindly or poorly (hidden karma, karma_ledger.dm).
// Only staff ever see what was given: the rated player is never told, and the
// giver sees only their own list. Giving is for Discord-verified accounts
// (the verified soft whitelist), with no cap on how many players and no
// minimum time; a new giver's ratings simply weigh little.

// The ckey behind a character: the owner of a persistent body, else whoever plays it.
/proc/karma_character_ckey(mob/living/human/H)
	if (!istype(H))
		return null
	var/owner = owner_key_account(H.persistence_owner_ckey)
	if (istext(owner) && length(owner))
		return ckey(owner)
	if (H.ckey)
		return H.ckey
	return null

// Why this client may not give karma now, or null.
/proc/karma_giver_refusal(client/C)
	if (!C)
		return "You cannot do that."
	if (IsGuestKey(C.key))
		return "Sign in to BYOND first."
	if (!verified_discord_id(C.ckey))
		return "Only Discord-verified accounts can do this. Use OOC > Verify Discord first."
	if (karma_barred(C.ckey))
		return "You cannot do that."
	return null

// Whether the viewer cannot tell who this is: a covered face hides who someone
// is here as it does everywhere else (recognition.dm), unless the viewer knows
// them and watched them cover it. On maps that show everyone's name nobody
// keeps track of that, so a covered face is always unknown there.
/proc/karma_face_unknown(mob/viewer, mob/living/human/H)
	if (!istype(H) || !H.face_hidden())
		return FALSE
	if (!viewer)
		return TRUE
	return !viewer.sees_real_names() && !(viewer.saw_masking(H) && viewer.recalled_name_of(H))

// Why this character may not be remembered by this client, or null. The face
// comes first, so that no other answer says anything about who is behind it.
/proc/karma_target_refusal(client/C, mob/living/human/H)
	if (karma_face_unknown(C.mob, H))
		return "You cannot tell who that is."
	var/target = karma_character_ckey(H)
	if (!target || is_agent_account(target))
		return "You can only remember other players."
	if (target == C.ckey)
		return "You cannot remember yourself."
	if (H.stat == DEAD)
		return "You can only remember the living."
	return null

// How this person looks to whoever remembers them now: the name they go by
// and a small front portrait (character_summary.dm). The giver's own list
// shows it; a later change of name or clothes never changes the memory.
/mob/living/human/proc/karma_seen(mob/viewer)
	// The name as this viewer knows them (recognition.dm), never one they never learned.
	. = list("name" = html_encode(copytext(viewer ? viewer.known_name_of(src, FALSE) : "[name]", 1, 65)))
	var/list/portrait = character_summary_portrait()
	if (portrait)
		.["portrait"] = portrait

// Which character this is in the giver's own list (the ledger's who). The list
// is about the people the giver met, so each character has a place of their own
// and says nothing about the others. Where names are hidden it is the body's
// identity token; elsewhere the name, since bodies there last one round.
// Someone the giver knows by the name on an entry from before characters were
// kept apart goes on in that entry.
/proc/karma_who(mob/viewer, mob/living/human/H, giver, target, list/seen)
	if (!names_masked() || (viewer && viewer.recalled_name_of(H)))
		var/list/given = karma_given(giver)
		var/list/old = given[karma_key(target)]
		if (old && length(old["name"]) && old["name"] == seen["name"])
			return ""
	return karma_who_mark(names_masked() ? H.get_identity_token() : lowertext(H.real_name))

/mob/living/human/verb/karma_remember()
	set name = "Remember"
	set category = null
	set desc = "Privately remember this person kindly or poorly. Only staff ever see it."
	set src in view()
	var/client/C = usr.client
	if (!C || !ismob(usr) || usr == src)
		return
	var/refusal = karma_giver_refusal(C) || karma_target_refusal(C, src)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))
		return
	var/target = karma_character_ckey(src)
	// The prompts are the same for everyone: what was saved before stays in the giver's own list.
	var/choice = player_input(usr, "How will you remember [name]? Nobody but staff will ever know. This replaces anything you saved about them before.", "Remember", null, "anything", list("Kindly", "Poorly"), TRUE)
	if (!choice)
		return
	var/note = player_input(usr, "Add a private note for staff if you like (optional, up to 1000 characters).", "Remember", "", "message", null, TRUE)
	if (isnull(note))
		return
	// Checked again: the prompts can stay open a long time.
	refusal = karma_giver_refusal(C) || (QDELETED(src) ? "They are gone." : karma_target_refusal(C, src))
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))
		return
	var/shared_cid = client && C.computer_id && client.computer_id == C.computer_id
	var/faction = ""
	var/mob/living/human/giver = usr
	if (istype(giver))
		faction = istext(giver.civilization) && giver.civilization != "none" ? giver.civilization : ""
	var/list/seen = karma_seen(usr)
	seen["who"] = karma_who(usr, src, C.ckey, target, seen)
	var/result = karma_rate(C.ckey, target, choice == "Kindly" ? "kindly" : "poorly", note, faction, shared_cid, seen)
	if (istext(result))
		to_chat(usr, SPAN_WARNING(result))
		return
	to_chat(usr, SPAN_NOTICE("You will remember [name] [choice == "Kindly" ? "kindly" : "poorly"]."))

// -- the giver's own list -----------------------------------------------------
// One tgui window (tgui/src/interfaces/PeopleRemembered.tsx): each person as
// the giver saw them, with buttons to change how they are remembered, edit
// the note or forget them. Every button is one action checked here again.

var/global/datum/karma_notes_window/karma_notes_window = new

/datum/karma_notes_window
	var/tmp/row_salt = null // makes row_id() mean nothing outside this world's run

// The giver's list as window rows. Text is html-encoded; the window decodes it once.
// A row goes by the name saved with it. Only one from before names were saved
// has nothing but the account to go by.
/datum/karma_notes_window/proc/people(giver)
	. = list()
	var/list/given = karma_given(giver)
	for (var/key in sortList(given.Copy()))
		var/list/row = given[key]
		var/list/person = list("id" = key, "kind" = row["kind"] == "poorly" ? "poorly" : "kindly",
			"note" = istext(row["note"]) ? row["note"] : "", "at" = istext(row["at"]) ? row["at"] : "")
		var/seen_name = row["name"]
		if (istext(seen_name) && length(seen_name) && length(seen_name) <= 400)
			person["name"] = seen_name
		else
			person["account"] = row["target"]
		var/list/portrait = character_summary_portrait_ok(row["portrait"])
		if (portrait)
			person["portrait"] = list("size" = portrait[1], "palette" = splittext(portrait[3], ","),
				"pixels" = painting_unpack(portrait[4], portrait[1] * portrait[2]))
		. += list(person)

// What the window calls a remembered character (karma_key).
/datum/karma_notes_window/proc/row_id(key)
	if (!row_salt)
		row_salt = md5("[rand(1, 1000000000)]:[rand(1, 1000000000)]:[world.realtime]:\ref[src]")
	return copytext(md5("[row_salt]:[key]"), 1, 17)

// The rows as the window gets them: people() with each key swapped for its row id,
// in the order of those ids, so that nothing shows which rows share an account.
/datum/karma_notes_window/proc/window_rows(giver)
	var/list/by_id = list()
	for (var/list/person in people(giver))
		person["id"] = row_id(person["id"])
		by_id[person["id"]] = person
	. = list()
	for (var/id in sortList(by_id))
		. += list(by_id[id])

// The key behind a row of this giver's own list, or null.
/datum/karma_notes_window/proc/row_key(giver, id)
	for (var/key in karma_given(giver))
		if (row_id(key) == id)
			return key
	return null

/datum/karma_notes_window/proc/show(client/C)
	if (C && C.mob)
		ui_interact(C.mob)

/datum/karma_notes_window/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/client/C = user ? user.client : null
	if (!C)
		return
	var/list/data = list("people" = window_rows(C.ckey), "refusal" = karma_giver_refusal(C), "note_limit" = karma_note_limit())
	open_tgui(user, ui_key, "people_remembered.tmpl", "People you remember", 620, 640, data, ui, force_open, interactive_state)

/datum/karma_notes_window/ui_actions(ui_key)
	return list("kind", "note", "forget")

/datum/karma_notes_window/ui_action_fields(ui_key, action)
	if (action == "kind")
		return list("kind")
	if (action == "note")
		return list("note")
	return null

/datum/karma_notes_window/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/client/C = user ? user.client : null
	if (!C)
		return TRUE
	params = params.Copy()
	params["value"] = row_key(C.ckey, "[params["value"]]")
	// Forgetting stays open to a giver who may no longer give.
	var/message = change(C.ckey, action, params, action == "forget" ? null : karma_giver_refusal(C))
	if (message)
		to_chat(C, message)
	return TRUE

// One button press by giver. params["value"] is the remembered character's key:
// only the giver's own live rating of them can be changed or forgotten. Returns the
// line to tell the giver, or null.
/datum/karma_notes_window/proc/change(giver, action, list/params, refusal)
	giver = ckey(giver)
	var/list/parts = splittext("[params["value"]]", "|")
	var/target = ckey(parts[1])
	if (!length(giver) || !length(target) || target == giver)
		return null
	var/list/record = karma_rating_by(giver, target, parts.len > 1 ? parts[2] : "")
	if (!islist(record) || !islist(record["body"]))
		return SPAN_WARNING("You do not remember them.")
	var/list/body = record["body"]
	var/who = istext(body["name"]) && length(body["name"]) ? body["name"] : target
	if (action == "forget")
		if (shared_records.revoke(record, giver, "Player", "forgotten by the giver"))
			return SPAN_NOTICE("You no longer remember [who] either way.")
		return null
	if (refusal)
		return SPAN_WARNING(refusal)
	var/rating = body["rating"]
	var/note = istext(body["note"]) ? html_decode(body["note"]) : ""
	switch (action)
		if ("kind")
			rating = "[params["kind"]]"
			if (!(rating in list("kindly", "poorly")) || rating == body["rating"])
				return null
		if ("note")
			note = "[params["note"]]"
		else
			return null
	// The person stays as they were first seen: the name, the portrait and who they are carry over.
	var/result = karma_rate(giver, target, rating, note, body["faction"], body["shared_cid"], body)
	if (istext(result))
		return SPAN_WARNING(result)
	if (action == "kind")
		return SPAN_NOTICE("You will remember [who] [rating].")
	return null

/client/verb/karma_notes()
	set name = "People I Remember"
	set category = "OOC"
	set desc = "See and change how you remember other players. Only staff ever see it."
	var/refusal = karma_giver_refusal(src)
	if (refusal && !length(karma_given(ckey)))
		to_chat(src, SPAN_WARNING(refusal))
		return
	karma_notes_window.show(src)
