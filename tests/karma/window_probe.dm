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
		Master.start_timer_loop()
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
	var/list/row = karma_probe_row(people, "probemira")
	var/list/art = row ? row["portrait"] : null
	karma_probe_check(people.len == 4 && row && row["name"] == "Mira Ashdown" && row["kind"] == "kindly" && findtext(row["note"], "Shared her bread") == 1, "the list shows the saved name, kind and note")
	karma_probe_check(islist(art) && art["size"] == 32 && length(art["pixels"]) == 1024 && length(art["palette"]) > 3 && art["palette"][1] == "#30271e", "the portrait reaches the window as plain pixels and a palette")
	var/list/old = karma_probe_row(people, "probetraveller")
	karma_probe_check(old && isnull(old["name"]) && isnull(old["portrait"]) && old["account"] == "probetraveller", "a memory without a portrait is listed by account")
	var/list/tampered = seen.Copy()
	tampered["portrait"] = list(32, 32, "#000000');alert(1)//", "0~1024.")
	tampered["name"] = "<b>[jointext(new /list(500), "x")]</b>"
	karma_rate("probegiver", "probebad", "kindly", "", "", FALSE, tampered)
	var/list/bad = karma_probe_row(W.people("probegiver"), "probebad")
	karma_probe_check(bad && isnull(bad["portrait"]) && isnull(bad["name"]), "a malformed portrait or oversized name is not saved")
	W.change("probegiver", "forget", list("value" = "probebad"))
	text2file(json_encode(list("people" = W.people("probegiver"), "refusal" = null, "note_limit" = karma_note_limit())), "karma_window.json")
	text2file(json_encode(list("people" = list(), "refusal" = null, "note_limit" = karma_note_limit())), "karma_window_empty.json")

	// The buttons.
	var/portrait_before = json_encode(row["portrait"])
	mira.name = "Unknown"
	W.change("probegiver", "kind", list("value" = "probemira", "kind" = "poorly"))
	row = karma_probe_row(W.people("probegiver"), "probemira")
	karma_probe_check(row["kind"] == "poorly" && findtext(row["note"], "Shared her bread") == 1 && row["name"] == "Mira Ashdown" && json_encode(row["portrait"]) == portrait_before, "changing how keeps the note, the name and the portrait")
	W.change("probegiver", "kind", list("value" = "probemira", "kind" = "fondly"))
	karma_probe_check(karma_probe_row(W.people("probegiver"), "probemira")["kind"] == "poorly", "an unknown kind changes nothing")
	W.change("probegiver", "note", list("value" = "probemira", "note" = "She <b>lied</b> about the ford."))
	row = karma_probe_row(W.people("probegiver"), "probemira")
	karma_probe_check(row["kind"] == "poorly" && !findtext(row["note"], "<") && findtext(html_decode(row["note"]), "<b>lied</b>") && json_encode(row["portrait"]) == portrait_before, "editing the note keeps the rest and stores markup as text")
	var/refused = W.change("probegiver", "note", list("value" = "probemira", "note" = "blocked"), "Sign in to BYOND first.")
	karma_probe_check(findtext(refused, "Sign in to BYOND first.") && !findtext(karma_probe_row(W.people("probegiver"), "probemira")["note"], "blocked"), "a giver who may not give cannot edit")
	karma_probe_check(findtext(W.change("probegiver", "note", list("value" = "nobodyhere", "note" = "x")), "You do not remember them."), "only an existing memory can be changed")
	karma_probe_check(isnull(W.change("probegiver", "kind", list("value" = "probegiver", "kind" = "kindly"))) && !karma_probe_row(W.people("probegiver"), "probegiver"), "a giver cannot remember themselves through the window")
	var/list/theirs = karma_received("probemira")
	karma_probe_check(theirs["othergiver"]["body"]["rating"] == "poorly" && theirs["othergiver"]["body"]["note"] == "Not mine.", "another giver's memory of the same person is untouched")
	var/told = W.change("probegiver", "forget", list("value" = "probemira"), "Sign in to BYOND first.")
	karma_probe_check(findtext(told, "You no longer remember Mira Ashdown") && !karma_probe_row(W.people("probegiver"), "probemira") && W.people("probegiver").len == 3, "forgetting removes the person and needs no giving rights")
	theirs = karma_received("probemira")
	karma_probe_check(length(theirs) == 1 && theirs["othergiver"], "forgetting leaves the other giver's memory alone")
	// Remembering someone again after forgetting them starts a fresh memory.
	karma_rate("probegiver", "probemira", "kindly", "", "", FALSE, seen)
	row = karma_probe_row(W.people("probegiver"), "probemira")
	karma_probe_check(row && row["kind"] == "kindly" && row["note"] == "", "a forgotten person can be remembered afresh")
