// Native probe for reader screens and writing for agents (code/modules/agent_control/agent_screens.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/agent_control/readers_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/mob/living/human/readers_probe/New()
	return
/mob/living/human/readers_probe/update_icons()
	return
/mob/living/human/readers_probe/movement_delay()
	return 1
var/readers_failures = 0
var/readers_runtime_error = FALSE
/proc/readers_check(condition, label)
	if (!condition)
		readers_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	readers_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		GLOB.paper_authoring_event = new
		movementMachine = new
		if (!GLOB.nanomanager)
			GLOB.nanomanager = new
		readers_checks()
	catch(var/exception/e)
		readers_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = readers_failures, "runtime_error" = readers_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/readers_probe/too_dark_to_read()
	return FALSE

/proc/readers_try(datum/agent_character/C, list/req)
	try
		return agent_control.agent_screen(C, agent_control.check_step(req), TRUE)
	catch(var/exception/e)
		return e.desc

/// The row of the open screen drawn with template, or null.
/proc/readers_row(mob/M, template)
	for (var/list/row in agent_screen_rows(M))
		if (row["template"] == template)
			return row
	return null

/proc/readers_reader()
	var/mob/living/human/readers_probe/H = new(locate(5, 5, 1))
	H.species = new /datum/species/human
	H.stat = CONSCIOUS
	H.canmove = TRUE
	return H

/proc/readers_checks()
	var/mob/living/human/readers_probe/H = readers_reader()
	H.name = "Probe Writer"
	H.real_name = "Probe Writer"
	var/datum/agent_character/C = new
	C.body = H
	agent_characters[H] = C
	usr = H
	var/mob/living/human/readers_probe/idle = readers_reader()
	readers_check(control_session(H) == C && !control_session(idle) && !control_session(null), "the agent record is the control session; an idle body has none")

	// A book reads as plain text and a long one turns pages.
	var/obj/item/weapon/book/book = new(H.loc)
	book.title = "Tides"
	var/filler = "The sea rose. "
	while (length(filler) < 9000)
		filler += filler
	book.dat = "<b>Chapter one</b><br>[filler]The last word is anchor."
	book.show_content(H)
	var/list/row = readers_row(H, "book_reader.tmpl")
	readers_check(row && row["status"] == "view_only" && findtext(row["data"], "Chapter one") && !findtext(row["data"], "<b>"), "a book opens and gives its page as plain text")
	readers_check(row && row["pages"] > 2 && row["page"] == 1 && !findtext(row["data"], "anchor"), "a long book has parts")
	readers_try(C, list("do" = "screen", "screen" = 1, "page" = row["pages"]))
	row = readers_row(H, "book_reader.tmpl")
	readers_check(row && row["page"] == row["pages"] && findtext(row["data"], "anchor"), "turning to the last part shows the end of the book")
	readers_check(findtext(readers_try(C, list("do" = "screen", "screen" = 1, "page" = "x")), "bad_args") == 1, "a page that is no number is refused")
	readers_try(C, list("do" = "screen", "screen" = 1, "close" = TRUE))
	readers_check(!agent_open_screens(H).len, "the book closes")
	book.show_content(idle)
	readers_check(!agent_open_screens(idle).len, "no book opens for a body nobody controls")

	// Personal lists.
	H.show_known_languages()
	readers_check(readers_row(H, "known_languages.tmpl") != null, "the language list opens")
	H.show_body_status()
	row = readers_row(H, "body_status.tmpl")
	readers_check(row && ("pee" in row["actions"]), "Body Status opens with its buttons")
	GLOB.nanomanager.close_user_uis(H, H)
	var/obj/item/weapon/photo/photo = new(H.loc)
	photo.name = "harbour"
	photo.img = icon('icons/obj/library.dmi', "book")
	photo.scribble = "Summer"
	photo.show(H)
	row = readers_row(H, "photo_viewer.tmpl")
	readers_check(row && findtext(row["data"], "Summer"), "a photo shows its name and what is written on it")
	GLOB.nanomanager.close_user_uis(H, photo)

	// Writing on paper with a pen in hand.
	if (!islist(all_languages))
		all_languages = list()
	var/datum/language/english/english = new
	all_languages[english.name] = english
	H.add_language(english.name)
	var/obj/item/weapon/paper/P = new(H)
	P.document_capacity_ready = TRUE // set two ticks after New(); this probe runs at time 0
	var/obj/item/weapon/pen/pen = new(H.loc)
	H.put_in_active_hand(pen)
	P.attackby(pen, H)
	row = readers_row(H, "paper_editor.tmpl")
	readers_check(row && row["status"] == "interactive" && ("write" in row["actions"]), "paper opens for writing")
	var/detail = readers_try(C, list("do" = "screen", "screen" = 1, "act" = "write", "value" = "Meet at the old mill.", "kind" = "body"))
	readers_check(findtext(readers_row(H, "paper_editor.tmpl")["data"], "old mill"), "the words are written on the paper ([detail])")
	detail = readers_try(C, list("do" = "screen", "screen" = 1, "act" = "write", "value" = "Invitation", "kind" = "title"))
	row = readers_row(H, "paper_editor.tmpl")
	readers_check(row && findtext(row["data"], "Invitation"), "a second entry follows the new revision ([detail])")
	detail = readers_try(C, list("do" = "screen", "screen" = 1, "act" = "write", "value" = "x", "language" = "no_such_language"))
	readers_check(findtext(detail, "cannot_act") == 1, "a language the writer does not know is refused")
	H.drop_from_inventory(pen)
	detail = readers_try(C, list("do" = "screen", "screen" = 1, "act" = "write", "value" = "without a pen"))
	readers_check(P.document_record["revision"] == 2, "nothing is written once the pen is dropped ([detail])")
	GLOB.nanomanager.close_user_uis(H, P)
	P.show_document(H)
	var/list/pages = C.window_rows()
	readers_check(findtext(json_encode(pages), "old mill"), "the paper can be read back")

	// The same hands must hold the body through a slow job.
	var/datum/paper_document_authoring/session = new(P, H, pen)
	var/ours = session.has_access(H)
	agent_characters -= H
	readers_check(!control_session(H) && !session.has_access(H), "losing the agent ends its hold on the paper ([ours])")
	agent_characters[H] = C

	// The atlas: search words open the matching page.
	crafting_atlas_reference.show(H)
	row = readers_row(H, "crafting_atlas.tmpl")
	readers_check(row && row["status"] == "interactive", "the crafting atlas opens")
	readers_try(C, list("do" = "screen", "screen" = "Crafting Atlas", "act" = "atlas_navigate", "value" = "rope"))
	var/datum/nanoui/tgui/snapshot/crafting_atlas/atlas = agent_find_screen(H, "Crafting Atlas")
	readers_check(atlas && atlas.render_arguments[1] == "rope", "search words turn the atlas to them")
	GLOB.nanomanager.close_user_uis(H, crafting_atlas_reference)
