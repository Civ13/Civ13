// Isolated end-to-end Examine delivery through the real human renderer.
// python3 tests/ecology_spawning/run_linux.py . tests/tgui/flavor_preview_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/flavor_preview_fixture/New()
	// Only initialize dependencies examined by the real proc, not live mob startup.
	gender = MALE
	species = new /datum/species/human
	species.has_limbs = list()
	icon = 'icons/mob/animal.dmi'
	icon_state = "cow"

/obj/map_metadata/flavor_preview_fixture/New()
	map = src

/mob/agent_proxy/flavor_preview_fixture/New()
	return

/mob/agent_proxy/flavor_preview_fixture/capture(message)
	agent_output += message

/obj/item/clothing/head/flavor_preview_fixture
	body_parts_covered = FACE
	icon = 'icons/mob/animal.dmi'
	icon_state = "cow"

/proc/flavor_preview_check(condition, label)
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

/proc/flavor_preview_examine(mob/living/human/subject, mob/agent_proxy/viewer, text = null)
	viewer.agent_output.Cut()
	if (!isnull(text))
		subject.flavor_text = html_encode(text)
	usr = viewer
	subject.examine(viewer)
	usr = null
	return jointext(viewer.agent_output, "\n")

/datum/agent_character/flavor_editor_fixture
	var/response

/datum/agent_character/flavor_editor_fixture/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "Flavour Text" && kind == "message" && can_cancel)
		return response
	return ..()

/proc/flavor_editor_checks(mob/living/human/subject, mob/agent_proxy/viewer)
	var/datum/agent_character/flavor_editor_fixture/A = new
	agent_characters[subject] = A
	var/custom = "Ink & chalk."
	usr = subject
	A.response = custom
	subject.set_flavour_text()
	flavor_preview_check(subject.flavor_text == html_encode(custom), "confirming a custom description stores the encoded text")
	A.response = null
	subject.set_flavour_text()
	flavor_preview_check(subject.flavor_text == html_encode(custom), "Cancel preserves the custom description")
	A.response = ""
	subject.set_flavour_text()
	agent_characters -= subject
	var/msg = flavor_preview_examine(subject, viewer)
	flavor_preview_check(!subject.flavor_text && findtext(msg, "He has a bald head") && !findtext(msg, html_encode(custom)), "confirming an empty description restores the default in Examine")

var/flavor_preview_runtime_error = FALSE
/world/Error(exception/e)
	flavor_preview_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	var/failures = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/obj/map_metadata/flavor_preview_fixture/setup = new(null)
		gender_datums[MALE] = new /datum/gender/male
		var/mob/living/human/flavor_preview_fixture/H = new(locate(3, 3, 1))
		var/mob/agent_proxy/P = new /mob/agent_proxy/flavor_preview_fixture
		var/short = "Soot & ash. Has a scar & a stiff limp."
		var/msg = flavor_preview_examine(H, P, short)
		flavor_preview_check(findtext(msg, html_encode(short)) && !findtext(msg, "flavor_more=1"), "short ampersand description is complete in Examine")
		var/unicode = ""
		for (var/i in 1 to 200)
			unicode += "é"
		msg = flavor_preview_examine(H, P, unicode)
		flavor_preview_check(findtext(msg, unicode) && !findtext(msg, "flavor_more=1"), "200 multibyte characters fit without a reader link")
		msg = flavor_preview_examine(H, P, "[unicode]&")
		flavor_preview_check(findtext(msg, "[copytext_char(unicode, 1, 197)]...") && findtext(msg, "flavor_more=1"), "201 characters use a complete 196-character excerpt and More link")
		var/literal = "<b>Not markup</b> & &lt;"
		msg = flavor_preview_examine(H, P, literal)
		flavor_preview_check(findtext(msg, html_encode(literal)) && !findtext(msg, "<b>Not markup</b>"), "markup and entity-looking input remain escaped")
		msg = flavor_preview_examine(H, P, "")
		flavor_preview_check(findtext(msg, "He has a bald head") && findtext(msg, "eyes and"), "no flavour text shows the default appearance description")
		H.r_hair = 79; H.g_hair = 59; H.b_hair = 46; H.r_eyes = 94; H.g_eyes = 164; H.b_eyes = 231
		msg = flavor_preview_examine(H, P, "\[His] hair is \[hair colour]; \[his] eyes are \[Eye Color]. \[unknown] stays.")
		flavor_preview_check(findtext(msg, "His hair is brown; his eyes are Blue. \[unknown] stays."), "placeholders fill from the current look")
		flavor_editor_checks(H, P)
		H.head = new /obj/item/clothing/head/flavor_preview_fixture(H)
		msg = flavor_preview_examine(H, P, short)
		flavor_preview_check(!findtext(msg, html_encode(short)) && !findtext(msg, "flavor_more=1"), "Examine still hides flavor when the face is covered")
		qdel(setup)
	catch(var/exception/e)
		failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = failures, "runtime_error" = flavor_preview_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
