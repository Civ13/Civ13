// Run: python3 tests/ecology_spawning/run_linux.py . tests/book_cover_label/probe.dm 240
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 3
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/book_cover_label_fixture/New()
	icon_update = FALSE
	return

var/book_label_checks = 0
var/book_label_runtime_error = FALSE

/datum/agent_character/book_cover_label_fixture
	var/response
	var/obj/item/weapon/book/move_after_prompt

/datum/agent_character/book_cover_label_fixture/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (move_after_prompt)
		move_after_prompt.forceMove(get_turf(body))
		move_after_prompt = null
	return response

/proc/book_cover_label_check(condition, label)
	book_label_checks++
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

/world/Error(exception/e)
	book_label_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	var/failures = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/mob/living/human/book_cover_label_fixture/H = new(locate(1, 1, 1))
		var/datum/agent_character/book_cover_label_fixture/C = new
		C.body = H
		agent_characters[H] = C
		var/obj/item/weapon/book/node_compendium/B = new(H)
		var/original_desc = B.desc
		B.title = "Workshop recipes"
		B.author = "J. Smith"
		B.dat = "These are the guild notes."
		B.node_ids = list("example_chapter")
		usr = H
		C.response = "Our workshop book"
		B.rename()
		book_cover_label_check(B.name == "Our workshop book", "the label changes on the actual Rename book verb")
		book_cover_label_check(B.desc == original_desc, "relabeling preserves the compendium description")
		book_cover_label_check(B.title == "Workshop recipes" && B.author == "J. Smith" && B.dat == "These are the guild notes." && B.node_ids[1] == "example_chapter", "relabeling does not change the title, author, contents or chapters")
		C.response = null
		B.rename()
		book_cover_label_check(B.name == "Our workshop book" && B.desc == original_desc, "an empty input leaves the label and description unchanged")
		C.response = "Lost label"
		C.move_after_prompt = B
		B.rename()
		book_cover_label_check(B.loc == get_turf(H) && B.name == "Our workshop book", "losing the book while entering a label leaves its name unchanged")
		usr = null
	catch(var/exception/e)
		failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("checks" = book_label_checks, "failures" = failures, "runtime_error" = book_label_runtime_error)), "result.json")
	del(world)
