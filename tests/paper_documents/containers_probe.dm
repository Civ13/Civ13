// Native container probe: python3 tests/ecology_spawning/run_linux.py . tests/paper_documents/containers_probe.dm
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
var/containers_probe_failures = 0
var/containers_probe_runtime = FALSE
/proc/folder_bundle_turns()
	var/mob/living/human/reader = new(locate(5, 5, 1))
	var/datum/agent_character/record = new
	record.body = reader
	agent_characters[reader] = record
	usr = reader
	var/obj/item/weapon/paper/first = new(reader)
	var/obj/item/weapon/paper/second = new(reader)
	reader.l_hand = first
	reader.r_hand = second
	first.attackby(second, reader)
	var/obj/item/weapon/paper_bundle/bundle = reader.l_hand
	var/obj/item/weapon/folder/folder = new(reader)
	reader.r_hand = folder
	reader.hand = 1
	folder.attackby(bundle, reader)
	containers_probe_check(bundle.loc == folder && folder.loc == reader, "putting the two-sheet bundle in the held folder succeeds")
	folder.Topic(null, list("browse" = ref(bundle)))
	containers_probe_check(bundle.held_bundle_page() == first, "Browse in the folder starts on the first sheet")
	bundle.Topic(null, list("next_page" = 1))
	containers_probe_check(bundle.held_bundle_page() == second, "Next Page selects the second sheet while the bundle is in the folder")
	bundle.page = 2 // Independently test the reverse turn.
	bundle.Topic(null, list("prev_page" = 1))
	containers_probe_check(bundle.held_bundle_page() == first && bundle.loc == folder, "Previous Page returns to the first without taking the bundle out")
	containers_probe_check(first.loc == bundle && second.loc == bundle && bundle.pages.len == 2 && !bundle.can_change_held_bundle(reader), "both sheets stay clipped and the folder reader remains read-only")
	var/before_drop = bundle.page
	reader.drop_from_inventory(folder)
	bundle.Topic(null, list("next_page" = 1))
	containers_probe_check(bundle.page == before_drop && folder.loc == get_turf(reader) && bundle.loc == folder, "a page turn stops after the reader puts the folder down")
	usr = null

/proc/containers_probe_check(condition, label)
	if (!condition)
		containers_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	containers_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/containers_merge_order_check()
	var/mob/living/human/reader = new(locate(5, 5, 1))
	var/datum/agent_character/record = new
	record.body = reader
	agent_characters[reader] = record
	var/obj/item/weapon/paper/first = new(reader)
	var/obj/item/weapon/paper/last = new(reader)
	reader.l_hand = first
	reader.r_hand = last
	usr = reader
	first.attackby(last, reader)
	var/obj/item/weapon/paper_bundle/inserted = reader.l_hand
	var/obj/item/weapon/paper/preface = new(reader)
	reader.r_hand = preface
	reader.hand = 0
	inserted.Topic(null, list("insert_before" = ref(first)))
	containers_probe_check(inserted.pages.len == 3 && inserted.pages[1] == preface && inserted.pages[2] == first && inserted.pages[3] == last, "Insert before puts a newly clipped sheet first")
	containers_probe_check(inserted.contents.Find(preface) > inserted.contents.Find(last), "the inserted sheet was physically added last")
	var/obj/item/weapon/paper_bundle/receiving = new(reader)
	var/obj/item/weapon/paper/cover = new(receiving)
	receiving.pages = list(cover)
	reader.r_hand = receiving
	receiving.attackby(inserted, reader)
	containers_probe_check(receiving.pages.len == 4 && receiving.pages[1] == cover && receiving.pages[2] == preface && receiving.pages[3] == first && receiving.pages[4] == last, "bundle merge appends all source pages in their reading order")
	containers_probe_check(cover.loc == receiving && preface.loc == receiving && first.loc == receiving && last.loc == receiving, "all four original sheets remain clipped in the receiving bundle")

	var/obj/item/weapon/paper_bundle/older = new(reader)
	reader.l_hand = older
	var/obj/item/weapon/paper/indexed = new(older)
	var/obj/item/weapon/paper/unindexed = new(older)
	var/obj/item/weapon/paper/detached = new(get_turf(reader))
	older.pages = list(detached, indexed, indexed)
	receiving.attackby(older, reader)
	containers_probe_check(receiving.pages.len == 6 && receiving.pages[5] == indexed && receiving.pages[6] == unindexed, "older bundle indices preserve unlisted sheets and append each sheet once")
	containers_probe_check(detached.loc == get_turf(reader) && !(detached in receiving.pages), "a detached sheet stays outside the merged bundle")
	usr = null

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		movementMachine = new
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		folder_bundle_turns()
		containers_probe_checks()
		containers_bundle_label_checks()
		empty_bundle_checks()
	catch(var/exception/e)
		containers_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = containers_probe_failures, "runtime_error" = containers_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/containers_probe_checks()
	containers_merge_order_check()
	var/turf/T = locate(2, 2, 1)
	var/obj/item/weapon/paper/A = new(T)
	var/obj/item/weapon/paper/B = new(T)
	var/obj/item/weapon/storage/envelope/E = new(T)
	containers_probe_check(paper_document_envelope_open(E), "a new envelope starts open")
	containers_probe_check(storage_window_access(null, E), "an open envelope permits storage access")
	E.opened = FALSE
	containers_probe_check(!paper_document_envelope_open(E), "a closed envelope refuses")
	containers_probe_check(!storage_window_access(null, E), "closed envelope does not permit storage access")
	containers_probe_check(!E.can_be_inserted(A, TRUE), "closed envelope refuses ordinary insertion")
	E.knifed = TRUE
	E.opened = TRUE
	containers_probe_check(storage_window_access(null, E), "a cut-open envelope restores access")
	E.opened = FALSE
	E.knifed = FALSE
	containers_probe_check(!paper_document_envelope_open(A), "a paper is not an envelope")
	var/obj/item/weapon/paper_bundle/bundle = new(T)
	A.loc = bundle
	B.loc = bundle
	bundle.pages = list(A, B)
	bundle.page = 1
	containers_probe_check(paper_document_bundle_page(bundle, A), "open page of a bundle")
	containers_probe_check(!paper_document_bundle_page(bundle, B), "other bundle page refuses")
	bundle.page = 2
	containers_probe_check(paper_document_bundle_page(bundle, B), "turning the page moves access")
	bundle.page = 5
	containers_probe_check(!paper_document_bundle_page(bundle, B), "out of range page refuses")
	var/obj/item/weapon/folder/F = new(T)
	containers_probe_check(paper_document_held_folder(F) && !paper_document_held_folder(bundle), "folder check")
	E.sealed = TRUE
	E.wax_colour = "red"
	E.overlays.Cut()
	E.after_load()
	containers_probe_check(E.overlays.len == 1, "wax seal redrawn after load ([E.overlays.len])")
	var/obj/item/weapon/storage/envelope/E2 = new(T)
	E2.sealed = TRUE
	E2.wax_colour = "<script>"
	E2.after_load()
	containers_probe_check(E2.overlays.len == 0, "unknown wax colour ignored")
	var/obj/structure/filingcabinet/C = new(T)
	var/obj/item/weapon/paper/Z = new(C)
	Z.name = "Zeta"
	var/obj/item/weapon/paper/Y = new(C)
	Y.name = "Alpha"
	var/list/sorted = sortAtom(C.contents.Copy())
	containers_probe_check(sorted.len == 2 && sorted[1] == Y, "cabinet index sorted by name")


	// Exercise the cabinet's own wrench click, not the shared wrench helper.
	var/turf/wall_tile = locate(2, 3, 1)
	var/obj/covers/wood_wall/nonadjustable/wall = new(wall_tile)
	var/mob/living/human/H = new(locate(2, 1, 1))
	var/obj/item/weapon/wrench/W = new(H)
	C.wall_mount_apply(NORTH)
	containers_probe_check(wall_mount_is_wall(get_turf(wall)), "the cabinet has a finished wall behind it")
	C.attackby(W, H)
	containers_probe_check(C.anchored && C.wall_mount_dir == NORTH && !C.density && C.pixel_y == 10, "wrench leaves a wall-mounted cabinet fixed in place")
	C.wall_mount_release()
	C.attackby(W, H)
	containers_probe_check(!C.anchored && !C.wall_mount_dir && C.density && !C.pixel_y, "wrench unfastens the cabinet after it is taken down")
	C.attackby(W, H)
	containers_probe_check(C.anchored && Z.loc == C && Y.loc == C, "wrench can refasten the cabinet without disturbing filed papers")

/datum/agent_character/bundle_label_probe
	var/label_answer
	var/prompted = 0

/datum/agent_character/bundle_label_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "Bundle Labelling")
		prompted++
		return label_answer
	return ..()

/proc/containers_bundle_label_checks()
	var/turf/spot = locate(3, 3, 1)
	var/mob/living/human/reader = new(spot)
	var/datum/agent_character/bundle_label_probe/answers = new
	answers.body = reader
	agent_characters[reader] = answers
	for (var/list/test in list(
		list("sheet of paper", "sheet of paper", "paper bundle"),
		list("sheet of paper", "Minutes", "Minutes"),
		list("Docket", "Minutes", "Docket"),
		list("paper", "Minutes", "Minutes"),
		list("paper", "paper", "paper bundle")))
		var/obj/item/weapon/paper/first = new(reader)
		var/obj/item/weapon/paper/second = new(reader)
		first.name = test[1]
		second.name = test[2]
		reader.l_hand = first
		reader.r_hand = second
		usr = reader
		first.attackby(second, reader)
		var/obj/item/weapon/paper_bundle/bundle = reader.l_hand
		containers_probe_check(istype(bundle) && bundle.pages.len == 2 && bundle.name == test[3], "clipping [test[1]] to [test[2]] gives [test[3]] (actual [bundle?.name])")
		if (!istype(bundle))
			return
		if (test[1] == "sheet of paper" && test[2] == "sheet of paper")
			answers.label_answer = "Field notes"
			bundle.rename()
			containers_probe_check(answers.prompted == 1 && bundle.name == "Field notes", "Rename bundle applies its label")
			answers.label_answer = ""
			bundle.rename()
			containers_probe_check(answers.prompted == 2 && bundle.name == "paper bundle", "clearing the label restores its bundle name (actual [bundle.name])")
		containers_probe_check(reader.l_hand == bundle && bundle.pages[1] == first && bundle.pages[2] == second && first.loc == bundle && second.loc == bundle, "the held bundle preserves both sheets in original order")
		reader.drop_from_inventory(bundle)
		qdel(bundle)
	usr = null

/proc/empty_bundle_checks()
	var/mob/living/human/reader = new(locate(5, 5, 1))
	var/datum/agent_character/record = new
	record.body = reader
	agent_characters[reader] = record
	var/obj/item/weapon/paper_bundle/bundle = new(reader)
	reader.l_hand = bundle
	usr = reader
	bundle.attack_self(reader)
	var/empty_notice = FALSE
	for (var/list/message in record.messages)
		if (findtext(message["text"], "The bundle is empty."))
			empty_notice = TRUE
	containers_probe_check(empty_notice && !bundle.pages.len, "using an empty bundle tells the reader it is empty")
	var/obj/item/weapon/paper/first = new(reader)
	reader.r_hand = first
	bundle.attackby(first, reader)
	containers_probe_check(bundle.pages.len == 1 && first.loc == bundle, "the first clipped sheet is inside the bundle")
	containers_probe_check(bundle.held_bundle_page() == first, "the first clipped sheet is the current page")
	var/obj/item/weapon/paper/second = new(reader)
	reader.r_hand = second
	bundle.attackby(second, reader)
	containers_probe_check(bundle.pages.len == 2 && bundle.pages[1] == first && bundle.pages[2] == second, "appending a second sheet preserves the two sheets in order")
	containers_probe_check(bundle.held_bundle_page() == first, "appending a second sheet keeps the first page selected")
	if (bundle.held_bundle_page() == first)
		bundle.Topic(null, list("next_page" = 1))
	containers_probe_check(bundle.held_bundle_page() == second, "Next Page selects the second sheet")
	// Bundles left by the old insertion bug can start one page past the end.
	bundle.page = bundle.pages.len + 1
	bundle.attack_self(reader)
	containers_probe_check(bundle.held_bundle_page() == first, "reopening a previously unreadable bundle selects its first sheet")
	usr = null
