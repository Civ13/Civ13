// Whole-book printing preserves illustrations without treating illustrated stock as blank.
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/book_picture_print_probe/New()
	map = src

var/book_picture_print_probe_checks = 0
var/book_picture_print_probe_failures = 0
var/book_picture_print_probe_runtime_error = FALSE

/proc/book_picture_print_probe_check(condition, label)
	book_picture_print_probe_checks++
	if (!condition)
		book_picture_print_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	book_picture_print_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/book_picture_print_probe
		book_picture_print_probe_cases()
	catch(var/exception/e)
		book_picture_print_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = book_picture_print_probe_checks, "failures" = book_picture_print_probe_failures, "runtime_error" = book_picture_print_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/book_picture_print_probe_cases()
	var/turf/site = locate(3, 3, 1)
	var/obj/structure/printingpress/P = new(site)
	var/obj/item/weapon/book/original = new(P)
	var/obj/item/weapon/book/illustrated_stock = new(P)
	var/obj/item/weapon/book/blank_stock = new(P)
	var/list/sketch = list("w" = 32, "h" = 32, "palette" = "#ffffff,#000000", "data" = painting_pack(painting_repeat("0", 1024)), "title" = "Estuary", "by" = "Artist")
	book_picture_print_probe_check(drawing_add(original, sketch) && drawing_add(illustrated_stock, sketch.Copy()), "both books contain valid artwork")
	P.base = list(original)
	P.copy = list(illustrated_stock)
	book_picture_print_probe_check(!illustrated_stock.monk_copy_blank(), "artwork-only stock is not blank for monks or printing presses")
	original.add_written_page("Low tide opens a sandbar.")
	book_picture_print_probe_check(!P.finish_whole_book_print() && !QDELETED(illustrated_stock) && length(illustrated_stock.drawings) == 1, "the press does not consume an illustrated stock book")
	// A direct copy attempt on baseline may have consumed stock; re-seat the
	// original to finish the independent illustration-copy cases either way.
	original.forceMove(P)
	P.base = list(original)
	P.copy = list(blank_stock)
	var/obj/item/weapon/book/printed = P.finish_whole_book_print()
	book_picture_print_probe_check(printed && printed.page_list()[1] == "Low tide opens a sandbar." && QDELETED(blank_stock), "ordinary writing still prints and consumes the blank stock")
	var/list/ink = printed?.drawings?[1]
	book_picture_print_probe_check(length(printed?.drawings) == 1 && ink != sketch && ink?["data"] == sketch["data"] && ink?["by"] == "Artist" && (printed in drawing_holders), "the print keeps an independent copy of the drawing and its attribution")
	book_picture_print_probe_check(original.loc == site && length(original.drawings) == 1 && original.drawings[1] == sketch, "printing leaves the original picture intact")
	if (ink)
		ink["title"] = "Edited copy"
	book_picture_print_probe_check(sketch["title"] == "Estuary", "editing the copy does not change the original record")

	var/obj/item/weapon/book/picture_only = new(P)
	var/obj/item/weapon/book/second_blank = new(P)
	drawing_add(picture_only, sketch.Copy())
	P.base = list(picture_only)
	P.copy = list(second_blank)
	var/obj/item/weapon/book/picture_copy = P.finish_whole_book_print()
	book_picture_print_probe_check(picture_copy && !picture_copy.dat && length(picture_copy.drawings) == 1 && QDELETED(second_blank) && !P.printing_sheets, "a picture-only original can be printed without chapter paper")
