// ============================================================
// Research Tree - studying a whole book
// ------------------------------------------------------------
// One press queues every chapter of a book the reader can follow, groundwork
// first, and reads them one after another. Each chapter is an ordinary study
// (study_research_source in book_research.dm): the same time, light, tutor and
// checks, and a stopped one keeps the part already read.
// ============================================================

/mob/living/human
	var/tmp/list/study_queue = null // chapters left in this run, the one being read first
	var/tmp/obj/item/weapon/book/study_queue_book = null // the book they are read from

// The queue belongs to a run in this process. A save must not carry it.
/mob/living/human/persistence_runtime_var(key)
	return key == "study_queue" || key == "study_queue_book" || ..(key)

/// Returns node_id's place in the run H is reading from B: 1 is being read now, 0 is not queued.
/mob/living/human/proc/study_queue_place(obj/item/weapon/book/B, node_id)
	return study_queue_book == B && study_queue ? study_queue.Find(node_id) : 0

// A chapter whose groundwork is an earlier chapter of the same book counts,
// since the run teaches that one first. Left out: chapters in a language the
// reader can't follow, those that build on them, and rough drafts, which
// studying never finishes.
/// Returns the chapters H could learn by reading this book through, each after its groundwork.
/obj/item/weapon/book/proc/chapters_to_study(mob/living/human/H)
	var/list/found = list()
	if (!istype(H) || cipher_blocks(H))
		return found
	// Read the saved language table once, not once per chapter.
	var/list/languages = chapter_language_map()
	var/list/by_name = list()
	for (var/node_id in research_chapter_list())
		if (H.knows_recipe_node(node_id))
			continue
		var/language_name = languages[node_id]
		if (language_reading_problem(H, language_name ? all_languages[language_name] : null, LANGUAGE_BROKEN))
			continue
		// Two subjects can share one name, so each name keeps a list.
		var/datum/research_node/N = get_research_node(node_id)
		if (!by_name[N.name])
			by_name[N.name] = list()
		by_name[N.name] += node_id
	by_name = sortAssoc(by_name)
	var/list/waiting = list()
	for (var/name in by_name)
		waiting += by_name[name]
	var/added = TRUE
	while (added)
		added = FALSE
		for (var/node_id in waiting - found)
			var/datum/research_node/N = get_research_node(node_id)
			var/ready = TRUE
			for (var/req in N.prereqs)
				if (!(req in found) && !H.knows_recipe_node(req))
					ready = FALSE
					break
			if (ready)
				found += node_id
				added = TRUE
	return found

/// Returns how many chapters of this book H could study in one run and about how many minutes that takes.
/obj/item/weapon/book/proc/study_all_ui(mob/living/human/H)
	var/list/todo = chapters_to_study(H)
	var/total = 0
	var/list/languages = chapter_language_map()
	for (var/node_id in todo)
		var/language_name = languages[node_id]
		var/time = research_chapter_study_time(H, get_research_node(node_id), language_name ? all_languages[language_name] : null, H.find_tutor(node_id))
		total += H.study_time_left(node_id, time)
	return list("count" = todo.len, "minutes" = H.study_minutes_estimate(total))

// Ends when every queued chapter is learned, or at the first one that is
// stopped: by moving, by the light going out or by losing the book.
/// Has H study in turn every chapter of this book they can follow. Returns how many were learned.
/obj/item/weapon/book/proc/study_all_chapters(mob/living/human/H)
	if (!istype(H) || !map || !map.book_research_enabled() || cipher_refuses(H))
		return 0
	if (length(H.study_queue))
		to_chat(H, SPAN_WARNING("You are already studying a book."))
		return 0
	var/list/todo = chapters_to_study(H)
	if (!todo.len)
		to_chat(H, SPAN_WARNING("[src] holds no chapter you can study now."))
		return 0
	var/atom/book_rest = loc
	var/atom/anchor = isturf(loc) || loc == H ? src : loc
	var/total = todo.len
	var/learned = 0
	H.study_queue = todo
	SET_WEAK_ON(H, study_queue_book, src)
	if (total > 1)
		to_chat(H, SPAN_NOTICE("You set out to study [total] chapters of [src]. Moving away stops you."))
	while (length(H.study_queue))
		// The first chapter was in reach when it was clicked; check the rest.
		if (learned && (QDELETED(H) || QDELETED(src) || loc != book_rest || !H.Adjacent(anchor) || H.incapacitated()))
			break
		study_queue_refresh(H)
		var/node_id = H.study_queue[1]
		// A chapter learned some other way meanwhile needs no reading.
		if (!H.knows_recipe_node(node_id))
			if (!study_research_source(H, src, node_id, CALLBACK(src, PROC_REF(study_book_stays), book_rest)))
				break
			learned++
		H.study_queue.Cut(1, 2)
	var/left = length(H.study_queue)
	H.study_queue = null
	SET_WEAK_ON(H, study_queue_book, null)
	study_queue_refresh(H)
	if (total > 1)
		to_chat(H, SPAN_NOTICE("You studied [learned] chapter\s of [src][left ? ", with [left] still to study" : ""]."))
	return learned

// Asked while a chapter is read, so taking the book off the bench stops the
// run at once. finished is TRUE when the wait is over: that answer decides only
// whether the part already read counts, and it always does.
/// Returns TRUE while this book still lies where the run began.
/obj/item/weapon/book/proc/study_book_stays(atom/book_rest, finished)
	return finished || (!QDELETED(src) && loc == book_rest)

// The run belongs to the reader, so every research window they have open holds
// its Study buttons, not only the window of the book being read.
/// Shows the queue as it stands in all of H's book and bench windows.
/obj/item/weapon/book/proc/study_queue_refresh(mob/living/human/H)
	if (!GLOB.nanomanager || QDELETED(H))
		return
	for (var/datum/nanoui/ui in H.open_uis)
		if (istype(ui.src_object, /obj/item/weapon/book) || istype(ui.src_object, /obj/structure/research_bench))
			GLOB.nanomanager.update_user_uis(H, ui.src_object, ui.ui_key)
