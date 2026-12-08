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

// Why this character may not be remembered by this client, or null.
/proc/karma_target_refusal(client/C, mob/living/human/H)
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
	var/list/given = karma_given(C.ckey)
	var/list/before = given[target]
	var/choice = player_input(usr, "How will you remember [name]? Nobody but staff will ever know.[before ? " (Now: [before["kind"]].)" : ""]", "Remember", null, "anything", list("Kindly", "Poorly"), TRUE)
	if (!choice)
		return
	var/note = player_input(usr, "Add a private note for staff if you like (optional, up to 1000 characters).", "Remember", before && istext(before["note"]) ? html_decode(before["note"]) : "", "message", null, TRUE)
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
	var/result = karma_rate(C.ckey, target, choice == "Kindly" ? "kindly" : "poorly", note, faction, shared_cid, karma_seen(usr))
	if (istext(result))
		to_chat(usr, SPAN_WARNING(result))
		return
	to_chat(usr, SPAN_NOTICE("You will remember [name] [choice == "Kindly" ? "kindly" : "poorly"]."))

// -- the giver's own list -----------------------------------------------------
// One tgui window (tgui/src/interfaces/PeopleRemembered.tsx): each person as
// the giver saw them, with buttons to change how they are remembered, edit
// the note or forget them. Every button is one action checked here again.

var/global/datum/karma_notes_window/karma_notes_window = new

// The giver's list as window rows. Text is html-encoded; the window decodes it once.
/datum/karma_notes_window/proc/people(giver)
	. = list()
	var/list/given = karma_given(giver)
	for (var/target in sortList(given.Copy()))
		var/list/row = given[target]
		var/list/person = list("id" = target, "account" = target, "kind" = row["kind"] == "poorly" ? "poorly" : "kindly",
			"note" = istext(row["note"]) ? row["note"] : "", "at" = istext(row["at"]) ? row["at"] : "")
		var/seen_name = row["name"]
		if (istext(seen_name) && length(seen_name) && length(seen_name) <= 400)
			person["name"] = seen_name
		var/list/portrait = character_summary_portrait_ok(row["portrait"])
		if (portrait)
			person["portrait"] = list("size" = portrait[1], "palette" = splittext(portrait[3], ","),
				"pixels" = painting_unpack(portrait[4], portrait[1] * portrait[2]))
		. += list(person)

/datum/karma_notes_window/proc/show(client/C)
	if (C && C.mob)
		ui_interact(C.mob)

/datum/karma_notes_window/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/client/C = user ? user.client : null
	if (!C)
		return
	var/list/data = list("people" = people(C.ckey), "refusal" = karma_giver_refusal(C), "note_limit" = karma_note_limit())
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
	// Forgetting stays open to a giver who may no longer give.
	var/message = change(C.ckey, action, params, action == "forget" ? null : karma_giver_refusal(C))
	if (message)
		to_chat(C, message)
	return TRUE

// One button press by giver. params["value"] is the remembered account: only
// the giver's own live rating of it can be changed or forgotten. Returns the
// line to tell the giver, or null.
/datum/karma_notes_window/proc/change(giver, action, list/params, refusal)
	giver = ckey(giver)
	var/target = ckey("[params["value"]]")
	if (!length(giver) || !length(target) || target == giver)
		return null
	var/list/received = karma_received(target)
	var/list/record = received[giver]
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
	// The person stays as they were first seen: the name and portrait carry over.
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
