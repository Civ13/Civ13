// Native probe for the People you remember window's server side
// (code/modules/karma/karma_give.dm): the name and portrait saved with a
// memory, and what each of the window's buttons does to the giver's record.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/karma/window_probe.dm 300
// It has no client, so who may open the window and the verification gate are
// covered by tests/transfer_storage/test_karma.py, not here. The window's
// snapshot is written to karma_window.json for previews.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/karma_probe/New()
	return
var/karma_probe_failures = 0
var/karma_probe_runtime_error = FALSE
/proc/karma_probe_check(condition, label)
	if (!condition)
		karma_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	karma_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/karma_probe
		start_timers()
		karma_probe_checks()
	catch(var/exception/e)
		karma_probe_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = karma_probe_failures, "runtime_error" = karma_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/karma_probe_body(x, name, gender, list/hair, style, beard, list/clothes)
	var/mob/living/human/H = new /mob/living/human(locate(x, 5, 1))
	sleep(2)
	H.gender = gender
	H.real_name = name
	H.name = name
	H.r_hair = hair[1]
	H.g_hair = hair[2]
	H.b_hair = hair[3]
	H.r_facial = hair[1]
	H.g_facial = hair[2]
	H.b_facial = hair[3]
	H.h_style = style
	H.h_growth = 3
	H.f_style = beard
	H.f_growth = beard == "Shaved" ? 0 : 3
	for (var/slot in clothes)
		var/path = clothes[slot]
		H.equip_to_slot_or_del(new path(H), text2num(slot))
	H.update_hair()
	H.regenerate_icons()
	return H

/proc/karma_probe_row(list/people, id)
	for (var/list/person in people)
		if (person["id"] == id)
			return person

/proc/karma_probe_checks()
	map.persistence = FALSE
	var/mob/living/human/mira = karma_probe_body(3, "Mira Ashdown", FEMALE, list(96, 56, 24), "Shoulder-length Hair", "Shaved",
		list("[slot_w_uniform]" = /obj/item/clothing/under/medieval/green, "[slot_shoes]" = /obj/item/clothing/shoes/leather))
	var/mob/living/human/oswin = karma_probe_body(5, "Oswin Thatcher", MALE, list(40, 34, 30), "Mohawk", "Full Beard",
		list("[slot_w_uniform]" = /obj/item/clothing/under/medieval/red, "[slot_shoes]" = /obj/item/clothing/shoes/leather))
	var/mob/living/human/halla = karma_probe_body(7, "Halla Brook", FEMALE, list(190, 150, 70), "Shoulder-length Hair", "Shaved",
		list("[slot_w_uniform]" = /obj/item/clothing/under/medieval/blue, "[slot_shoes]" = /obj/item/clothing/shoes/leather, "[slot_head]" = /obj/item/clothing/head/strawhat))
	var/datum/karma_notes_window/W = karma_notes_window
	karma_probe_check(!length(W.people("probegiver")), "a giver who remembers nobody has an empty list")

	// Remembering saves the person as the giver saw them.
	var/list/seen = mira.karma_seen()
	karma_probe_check(seen["name"] == "Mira Ashdown" && islist(character_summary_portrait_ok(seen["portrait"])), "the name shown and a valid portrait are captured")
	karma_probe_check(islist(karma_rate("probegiver", "probemira", "kindly", "Shared her bread when the stores ran out, and showed me the way back to the ford.", "", FALSE, seen)), "a rating with a portrait is saved")
	karma_probe_check(islist(karma_rate("probegiver", "probeoswin", "poorly", "Took the faction tools and would not say where they went.", "", FALSE, oswin.karma_seen())), "a second person is remembered")
	karma_probe_check(islist(karma_rate("probegiver", "probehalla", "kindly", "", "", FALSE, halla.karma_seen())), "a person is remembered with no note")
	karma_probe_check(islist(karma_rate("probegiver", "probetraveller", "kindly", "Guarded the gate all night.")), "a rating from before portraits is still saved")
	karma_probe_check(islist(karma_rate("othergiver", "probemira", "poorly", "Not mine.", "", FALSE, seen)), "another giver remembers the same person")
	var/list/people = W.people("probegiver")
	var/list/row = karma_probe_row(people, karma_key("probemira"))
	var/list/art = row ? row["portrait"] : null
	karma_probe_check(people.len == 4 && row && row["name"] == "Mira Ashdown" && row["kind"] == "kindly" && findtext(row["note"], "Shared her bread") == 1, "the list shows the saved name, kind and note")
	karma_probe_check(islist(art) && art["size"] == 32 && length(art["pixels"]) == 1024 && length(art["palette"]) > 3 && art["palette"][1] == "#30271e", "the portrait reaches the window as plain pixels and a palette")
	var/list/old = karma_probe_row(people, karma_key("probetraveller"))
	karma_probe_check(!("account" in row), "a memory with a name is listed without the account")
	karma_probe_check(old && isnull(old["name"]) && isnull(old["portrait"]) && old["account"] == "probetraveller", "a memory without a portrait is listed by account")
	var/list/tampered = seen.Copy()
	tampered["portrait"] = list(32, 32, "#000000');alert(1)//", "0~1024.")
	tampered["name"] = "<b>[jointext(new /list(500), "x")]</b>"
	karma_rate("probegiver", "probebad", "kindly", "", "", FALSE, tampered)
	var/list/bad = karma_probe_row(W.people("probegiver"), karma_key("probebad"))
	karma_probe_check(bad && isnull(bad["portrait"]) && isnull(bad["name"]), "a malformed portrait or oversized name is not saved")
	W.change("probegiver", "forget", list("value" = "probebad"))
	text2file(json_encode(list("people" = W.people("probegiver"), "refusal" = null, "note_limit" = karma_note_limit())), "karma_window.json")
	text2file(json_encode(list("people" = list(), "refusal" = null, "note_limit" = karma_note_limit())), "karma_window_empty.json")

	// The window never gets an account as a row's id, and finds the row again from it.
	var/list/shown = W.window_rows("probegiver")
	var/plain_ids = 0
	for (var/list/person in shown)
		if (findtext(person["id"], "probe") || W.row_key("probegiver", person["id"]) == null)
			plain_ids++
	karma_probe_check(shown.len == 4 && !plain_ids, "each row reaches the window under an id of its own that leads back to it")
	karma_probe_check(W.row_key("probegiver", W.row_id(karma_key("probemira"))) == karma_key("probemira") && isnull(W.row_key("probegiver", "probemira")) && isnull(W.row_key("nobodyelse", W.row_id(karma_key("probemira")))), "a row id works only in its giver's own list")

	// A covered face.
	var/obj/item/clothing/mask/cover = new /obj/item/clothing/mask/balaclava(mira)
	karma_probe_check((cover.flags_inv & HIDEFACE) && !karma_face_unknown(oswin, mira), "a bare face can be remembered")
	mira.equip_to_slot_or_del(cover, slot_wear_mask)
	karma_probe_check(mira.face_hidden() && karma_face_unknown(oswin, mira) && karma_face_unknown(null, mira), "a covered face cannot be remembered")
	map.persistence = TRUE
	karma_probe_check(karma_face_unknown(oswin, mira), "nor by a stranger on a world that hides names")
	oswin.recognition_merge(mira.get_identity_token(), list("n" = "Mira Ashdown", "nt" = recognition_now(), "s" = recognition_now()))
	karma_probe_check(karma_face_unknown(oswin, mira), "nor by someone who knows them but did not see them cover it")
	mira.recognition_face_changed(TRUE)
	oswin.acquaintance_entry(mira)["m"] = mira.mask_event // as when oswin watched
	karma_probe_check(!karma_face_unknown(oswin, mira) && karma_face_unknown(halla, mira), "only someone who knows them and watched them cover it can still remember them")
	map.persistence = FALSE
	mira.u_equip(cover)
	qdel(cover)

	// The buttons.
	var/portrait_before = json_encode(row["portrait"])
	mira.name = "Unknown"
	W.change("probegiver", "kind", list("value" = "probemira", "kind" = "poorly"))
	row = karma_probe_row(W.people("probegiver"), karma_key("probemira"))
	karma_probe_check(row["kind"] == "poorly" && findtext(row["note"], "Shared her bread") == 1 && row["name"] == "Mira Ashdown" && json_encode(row["portrait"]) == portrait_before, "changing how keeps the note, the name and the portrait")
	W.change("probegiver", "kind", list("value" = "probemira", "kind" = "fondly"))
	karma_probe_check(karma_probe_row(W.people("probegiver"), karma_key("probemira"))["kind"] == "poorly", "an unknown kind changes nothing")
	W.change("probegiver", "note", list("value" = "probemira", "note" = "She <b>lied</b> about the ford."))
	row = karma_probe_row(W.people("probegiver"), karma_key("probemira"))
	karma_probe_check(row["kind"] == "poorly" && !findtext(row["note"], "<") && findtext(html_decode(row["note"]), "<b>lied</b>") && json_encode(row["portrait"]) == portrait_before, "editing the note keeps the rest and stores markup as text")
	var/refused = W.change("probegiver", "note", list("value" = "probemira", "note" = "blocked"), "Sign in to BYOND first.")
	karma_probe_check(findtext(refused, "Sign in to BYOND first.") && !findtext(karma_probe_row(W.people("probegiver"), karma_key("probemira"))["note"], "blocked"), "a giver who may not give cannot edit")
	karma_probe_check(findtext(W.change("probegiver", "note", list("value" = "nobodyhere", "note" = "x")), "You do not remember them."), "only an existing memory can be changed")
	karma_probe_check(isnull(W.change("probegiver", "kind", list("value" = "probegiver", "kind" = "kindly"))) && !karma_probe_row(W.people("probegiver"), karma_key("probegiver")), "a giver cannot remember themselves through the window")
	var/list/theirs = karma_received("probemira")
	karma_probe_check(theirs["othergiver"]["body"]["rating"] == "poorly" && theirs["othergiver"]["body"]["note"] == "Not mine.", "another giver's memory of the same person is untouched")
	var/told = W.change("probegiver", "forget", list("value" = "probemira"), "Sign in to BYOND first.")
	karma_probe_check(findtext(told, "You no longer remember Mira Ashdown") && !karma_probe_row(W.people("probegiver"), karma_key("probemira")) && W.people("probegiver").len == 3, "forgetting removes the person and needs no giving rights")
	theirs = karma_received("probemira")
	karma_probe_check(length(theirs) == 1 && theirs["othergiver"], "forgetting leaves the other giver's memory alone")
	// Remembering someone again after forgetting them starts a fresh memory.
	karma_rate("probegiver", "probemira", "kindly", "", "", FALSE, seen)
	row = karma_probe_row(W.people("probegiver"), karma_key("probemira"))
	karma_probe_check(row && row["kind"] == "kindly" && row["note"] == "", "a forgotten person can be remembered afresh")
	karma_probe_characters(W, mira, oswin, halla)

// One account playing several characters: the giver's list keeps them apart, and staff count the giver once.
/proc/karma_probe_remember(giver, target, mob/living/human/viewer, mob/living/human/H, rating, note)
	var/list/seen = H.karma_seen(viewer)
	seen["who"] = karma_who(viewer, H, giver, target, seen)
	return karma_rate(giver, target, rating, note, "", FALSE, seen)

/proc/karma_probe_notes(datum/karma_notes_window/W, giver)
	var/list/notes = list()
	for (var/list/person in W.people(giver))
		notes += person["note"]
	return jointext(sortList(notes), ",")

/proc/karma_probe_characters(datum/karma_notes_window/W, mob/living/human/mira, mob/living/human/oswin, mob/living/human/halla)
	mira.name = mira.real_name
	for (var/masked in list(FALSE, TRUE))
		map.persistence = masked
		var/giver = masked ? "maskedgiver" : "opengiver"
		var/world_name = masked ? "names hidden" : "names shown"
		if (masked)
			oswin.recognition_merge(mira.get_identity_token(), list("n" = "Mira Ashdown", "nt" = recognition_now(), "s" = recognition_now()))
		// An entry from before characters were kept apart.
		karma_rate(giver, "probetwo", "kindly", "a0", "", FALSE, list("name" = "Mira Ashdown"))
		karma_probe_remember(giver, "probetwo", oswin, halla, "poorly", "b1")
		karma_probe_check(karma_probe_notes(W, giver) == "a0,b1", "[world_name]: a second character gets an entry of their own beside an old one")
		karma_probe_remember(giver, "probetwo", oswin, mira, "kindly", "a1")
		karma_probe_check(karma_probe_notes(W, giver) == "a1,b1", "[world_name]: a known character goes on in their old entry")
		karma_probe_remember(giver, "probetwo", oswin, halla, "poorly", "b2")
		karma_probe_check(karma_probe_notes(W, giver) == "a1,b2", "[world_name]: remembering the same character again replaces only that entry")
		var/list/received = karma_received("probetwo")
		karma_probe_check(received[giver] && received[giver]["body"]["note"] == "b2", "[world_name]: staff see one rating, the newest")
		var/key = null
		for (var/list/person in W.people(giver))
			if (person["note"] == "b2")
				key = person["id"]
			karma_probe_check(!("account" in person), "[world_name]: neither entry shows the account")
		W.change(giver, "kind", list("value" = key, "kind" = "kindly"))
		karma_probe_check(karma_probe_notes(W, giver) == "a1,b2" && karma_probe_row(W.people(giver), key)["kind"] == "kindly", "[world_name]: changing one entry keeps it apart from the other")
		W.change(giver, "forget", list("value" = key))
		received = karma_received("probetwo")
		karma_probe_check(karma_probe_notes(W, giver) == "a1" && received[giver] && received[giver]["body"]["note"] == "a1", "[world_name]: forgetting one leaves the other, which then counts for staff")
		karma_probe_remember(giver, "probetwo", oswin, halla, "poorly", "b3")
		received = karma_received("probetwo")
		shared_records.revoke(received[giver], "probeadmin", "Host", "voided")
		received = karma_received("probetwo")
		karma_probe_check(karma_probe_notes(W, giver) == "a1" && !received[giver], "[world_name]: staff voiding the one that counts leaves the pair with none")
	// A stranger's entry never joins an old one that happens to carry the same description.
	var/list/stranger = halla.karma_seen(oswin)
	karma_rate("strangergiver", "probetwo", "kindly", "s0", "", FALSE, stranger)
	karma_probe_remember("strangergiver", "probetwo", oswin, halla, "kindly", "s1")
	karma_probe_check(karma_probe_notes(W, "strangergiver") == "s0,s1", "someone whose name is not known gets a new entry")
	map.persistence = FALSE
