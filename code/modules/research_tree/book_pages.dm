// ============================================================
// Research Tree - books from memory (Persistence redesign, Val 2026-11-10)
// ------------------------------------------------------------
// A book is an ordinary book first: players write pages in it like a
// journal. With book research on, the same pencil or pen menu can also
// transcribe a research chapter from the writer's memory, one node per
// sitting, using a blank sheet (paper or parchment) and stamina.
//
// Any page can be ripped out: written pages become a written sheet, and a
// research chapter becomes a loose chapter page that can be studied on its
// own. Putting a page back takes time.
// ============================================================

// Book writing: code/__defines/research.dm
#define BOOK_RIP_TIME 20
#define BOOK_REINSERT_TIME 300
#define BOOK_WRITE_SKILL_GAIN 0.5

/obj/item/weapon/book
	var/list/written_pages = null // page texts, oldest first; dat mirrors them
	var/tmp/page_busy = FALSE
	var/tmp/writing_all = FALSE // a run of chapters from memory is under way

// page_busy guards one timed action in this process. A save taken during it
// must not carry the lock, and an older save that did is cleared on load.
/obj/item/weapon/book/persistence_runtime_var(key)
	return key == "page_busy" || key == "writing_all" || ..(key)

/obj/item/weapon/book/after_load()
	. = ..()
	page_busy = FALSE
	writing_all = FALSE
	if (!isnum(last_accessed_realtime) || last_accessed_realtime <= 0)
		last_accessed_realtime = world.realtime

// Older books keep one block of text; it becomes the first page.
/obj/item/weapon/book/proc/page_list()
	if (!islist(written_pages))
		written_pages = list()
		if (istext(dat) && length(dat))
			written_pages += dat
	return written_pages

/obj/item/weapon/book/proc/rebuild_dat()
	dat = written_pages && written_pages.len ? jointext(written_pages, "<hr>") : null

/obj/item/weapon/book/proc/add_written_page(text)
	if (!istext(text) || !length(text))
		return FALSE
	var/list/pages = page_list()
	pages += text
	rebuild_dat()
	return TRUE

// ------------------------------------------------------------
// Writing materials
// ------------------------------------------------------------

// Parchment: a dried hide cut into sheets. It works like paper everywhere.
/obj/item/weapon/paper/parchment
	name = "parchment"
	desc = "A sheet of scraped and dried hide. It can be written on like paper."
	color = "#E8D8B0"

/obj/item/stack/material/dryhide/proc/cut_parchment(mob/living/user, obj/item/tool)
	if (!user || !tool || !tool.sharp || amount < 1 || !user.Adjacent(src))
		return FALSE
	to_chat(user, SPAN_NOTICE("You begin cutting the dried hide into parchment."))
	if (!do_after(user, 50, src) || QDELETED(src) || !use(1))
		return FALSE
	var/turf/site = get_turf(user)
	for (var/i = 1, i <= 4, i++)
		new /obj/item/weapon/paper/parchment(site)
	to_chat(user, SPAN_NOTICE("You cut four sheets of parchment."))
	return TRUE

/obj/item/stack/material/dryhide/attackby(obj/W, mob/user)
	var/obj/item/I = W
	if (istype(I) && I.sharp && !W.reagents)
		cut_parchment(user, I)
		return TRUE
	return ..()

/proc/blank_writing_sheet(obj/item/weapon/paper/P)
	return istype(P) && (P.type == /obj/item/weapon/paper || P.type == /obj/item/weapon/paper/parchment) && isnull(P.document_record) && !P.gcDestroyed && P.loc && !length(P.info) && !length(P.stamps) && !length(P.stamped) && !length(P.contents)

// Blank sheets usually come clipped together in a paper bundle (Val,
// 2026-11-11), so benches, the press and writers take them from one too.
/proc/bundle_blank_sheets(obj/item/weapon/paper_bundle/B)
	var/list/sheets = list()
	if (!istype(B) || QDELETED(B))
		return sheets
	for (var/obj/item/weapon/paper/P in B.pages)
		if (P.loc == B && blank_writing_sheet(P))
			sheets += P
	return sheets

// Unclips P from B onto B's turf. A bundle left with one page becomes that
// page, held where the bundle was.
/proc/bundle_unclip_sheet(obj/item/weapon/paper_bundle/B, obj/item/weapon/paper/P)
	if (!istype(B) || !istype(P) || !(P in B.pages))
		return FALSE
	var/turf/T = get_turf(B)
	B.pages -= P
	P.loc = T
	P.layer = initial(P.layer)
	if (B.pages.len > 1)
		B.page = clamp(B.page, 1, B.pages.len)
		B.update_icon()
		return TRUE
	var/obj/item/last = B.pages.len ? B.pages[1] : null
	B.pages.Cut()
	var/atom/holder = B.loc
	var/mob/M = ismob(holder) ? holder : null
	if (M)
		M.drop_from_inventory(B)
	if (last)
		last.loc = M ? T : holder
		last.layer = initial(last.layer)
		if (M)
			M.put_in_hands(last)
	qdel(B)
	return TRUE

// Frees P from B so it can be used up. Once B has fallen apart around its
// last page, that page is already loose and is let go of as well.
/proc/bundle_release_sheet(obj/item/weapon/paper_bundle/B, obj/item/weapon/paper/P)
	if (istype(B) && !QDELETED(B) && (P in B.pages))
		return bundle_unclip_sheet(B, P)
	if (!QDELETED(B) || !blank_writing_sheet(P))
		return FALSE
	var/mob/M = P.loc
	if (istype(M))
		M.drop_from_inventory(P)
	return TRUE

// Writing supplies that let research start at all: anyone may make them in
// book research, from 5000 B.C. (the pen stays a Papermaking upgrade).
var/global/list/book_research_writing_supplies = list(
	"/obj/item/weapon/pen/pencil",
	"/obj/item/weapon/writing_slate",
	"/obj/item/weapon/paper",
	"/obj/item/weapon/book")

/proc/is_book_research_writing_supply(result_path_string)
	return map && map.book_research_enabled() && istext(result_path_string) && (result_path_string in book_research_writing_supplies)

// ------------------------------------------------------------
// Transcribing a chapter from memory
// ------------------------------------------------------------

// With no node_id the writer picks from what they know. A book lying on a
// research bench passes the bench as anchor, and must stay on it throughout.
/obj/item/weapon/book/proc/write_research_chapter(mob/living/human/H, obj/item/weapon/pen/P, node_id = null, atom/anchor = null)
	if (!istype(H) || !map || !map.book_research_enabled() || !can_hold_research())
		return FALSE
	if (page_busy)
		to_chat(H, SPAN_WARNING("Someone is already working on [src]."))
		return FALSE
	if (H.has_amnesia_fog())
		to_chat(H, SPAN_WARNING("Your head is too fogged to write notes clearly right now."))
		return FALSE
	if (isnull(node_id))
		var/list/choices = list()
		for (var/known_id in clean_recipe_node_ids(H.known_recipe_nodes))
			if (!has_research_chapter(known_id))
				choices[get_research_node(known_id).name] = known_id
		if (!choices.len)
			to_chat(H, SPAN_WARNING("There's nothing you know that isn't already in [src]."))
			return FALSE
		choices = sortAssoc(choices)
		var/pick = player_input(H, "Which piece of your knowledge will you write down?", "Write a chapter", null, "anything", choices, TRUE)
		if (!pick || !(pick in choices))
			return FALSE
		node_id = choices[pick]
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || !H.knows_recipe_node(node_id) || has_research_chapter(node_id) || page_busy)
		return FALSE
	var/atom/start_loc = loc
	var/obj/item/weapon/paper/sheet = H.ready_blank_sheet()
	if (!blank_writing_sheet(sheet))
		to_chat(H, SPAN_WARNING("Hold a blank sheet of paper or parchment, loose or in a bundle, to write on."))
		return FALSE
	var/cost = BOOK_WRITE_STAMINA(N.era_tier)
	if (H.stats["stamina"][1] < cost)
		to_chat(H, SPAN_WARNING("You are too tired to write a chapter now."))
		return FALSE
	if (H.too_dark_to_read())
		return FALSE
	var/time = scholar_write_time(N.era_tier, P, H)
	to_chat(H, SPAN_NOTICE("You begin writing the chapter on [N.name] into [src]. This takes about [round(time / 600, 0.5)] minute\s."))
	page_busy = TRUE
	var/done = do_reading(H, time, anchor ? anchor : src)
	page_busy = FALSE
	if (!done || QDELETED(src) || has_research_chapter(node_id) || !H.knows_recipe_node(node_id) || !recipe_held(H, P) || !writing_sheet_held(H, sheet) || !blank_writing_sheet(sheet))
		return FALSE
	if (anchor && (QDELETED(anchor) || loc != start_loc || !H.Adjacent(anchor)))
		return FALSE
	if (!commit_written_chapter(H, node_id, sheet))
		to_chat(H, SPAN_WARNING("You are too tired to finish the chapter."))
		return FALSE
	playsound(src, 'sound/effects/pen.ogg', 40, 1)
	to_chat(H, SPAN_NOTICE("You finish the chapter on <b>[N.name]</b>."))
	return TRUE

// Push this book's own window again, for work that goes on while it is open.
/// Redraws the book window for whoever has it open.
/obj/item/weapon/book/proc/refresh_research_window()
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)

// Every chapter H knows that this book lacks, by name, as the book window
// lists them, so the window and Write all work from the same set.
/// Returns known research node ids this book lacks, sorted by name.
/obj/item/weapon/book/proc/chapters_to_write(mob/living/human/H)
	var/list/found = list()
	if (!istype(H))
		return found
	// Grouped by name and sorted, rather than keyed by name: two subjects can
	// share one ("Archery" is both archery and school_archery), and neither may
	// stand in for the other or one would be left out of the run.
	var/list/by_name = list()
	for (var/node_id in H.known_research_ids())
		var/datum/research_node/N = get_research_node(node_id)
		if (!N || has_research_chapter(node_id))
			continue
		if (!by_name[N.name])
			by_name[N.name] = list()
		by_name[N.name] += node_id
	by_name = sortAssoc(by_name)
	for (var/name in by_name)
		found += by_name[name]
	return found

// Write all works like washing the whole body: each chapter costs its own
// time, sheet and stamina, and writing moves on by itself to the next
// chapter the book lacks, until none is left, the sheets or stamina run out,
// a chapter is stopped part-way, the light goes out, or the reader leaves the
// book. Every chapter is announced as it starts, so the run reads as a list.
/// Writes in turn every chapter H knows that this book lacks. Returns how many were written.
/obj/item/weapon/book/proc/write_all_research_chapters(mob/living/human/H, obj/item/weapon/pen/P, atom/anchor = null)
	if (!istype(H) || !map || !map.book_research_enabled() || !can_hold_research())
		return 0
	if (writing_all)
		to_chat(H, SPAN_WARNING("You are already writing into [src]."))
		return 0
	var/list/todo = chapters_to_write(H)
	if (!todo.len)
		to_chat(H, SPAN_WARNING("Everything you know is already in [src]."))
		return 0
	var/atom/rest = anchor ? anchor : src
	var/atom/book_rest = loc
	var/written = 0
	var/stopped = null
	// Held for the whole run, so the window cannot start a second one in the
	// pause between two chapters.
	writing_all = TRUE
	for (var/index in 1 to todo.len)
		var/node_id = todo[index]
		// A book on a bench has to stay there, and the writer within reach, for
		// every chapter after the first; the first is checked as the clicked one.
		if (written && (QDELETED(H) || QDELETED(src) || loc != book_rest || !H.Adjacent(rest)))
			stopped = "you left the book"
			break
		if (!P || QDELETED(P) || !recipe_held(H, P))
			stopped = "you are no longer holding your pen"
			break
		if (!blank_writing_sheet(H.ready_blank_sheet()))
			stopped = "you ran out of blank sheets"
			break
		// The chapter itself says why it could not finish (no light, or not
		// enough stamina), so the run ends on its warning rather than repeating it.
		if (!write_research_chapter(H, P, node_id, anchor))
			break
		written++
		// Show the finished chapter, the sheets left and the next cost while
		// the run goes on, and keep both write buttons disabled until it ends.
		refresh_research_window()
	writing_all = FALSE
	if (written)
		to_chat(H, SPAN_NOTICE("You finish writing [written] chapter[written == 1 ? "" : "s"] into [src][stopped ? ", then stop because [stopped]" : ""]."))
	else if (stopped)
		to_chat(H, SPAN_WARNING("You stop writing into [src], because [stopped]."))
	return written

// Pays for and records a chapter written from H's memory onto sheet.
/obj/item/weapon/book/proc/commit_written_chapter(mob/living/human/H, node_id, obj/item/weapon/paper/sheet)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || !H.knows_recipe_node(node_id) || has_research_chapter(node_id) || !blank_writing_sheet(sheet))
		return FALSE
	var/cost = BOOK_WRITE_STAMINA(N.era_tier)
	if (H.stats["stamina"][1] < cost)
		return FALSE
	H.stats["stamina"][1] -= cost
	spend_writing_sheet(H, sheet)
	// Memory-rewritten lost capstones go into research_recollected (must be re-proved at a bench).
	if (N.mode == RESEARCH_MODE_PROTOTYPE && map?.persistence && N.era_tier > map.ordinal_age)
		add_research_recollected(node_id, H)
		to_chat(H, SPAN_NOTICE("You sketch what you remember of <b>[N.name]</b> as a rough draft. Place the book on a research bench to re-prove it before it can advance the era or be mass-printed."))
	else
		add_research_chapter(node_id, FALSE, H)
	H.gain_scholarship(node_id, BOOK_WRITE_SKILL_GAIN)
	H.philosophy_from_writing(node_id)
	return TRUE

// ------------------------------------------------------------
// Loose chapter pages
// ------------------------------------------------------------

/obj/item/weapon/paper/research_page
	name = "torn chapter"
	var/node_id = null

/obj/item/weapon/paper/research_page/proc/refresh_page()
	var/datum/research_node/N = valid_recipe_node_id(node_id) ? get_research_node(node_id) : null
	name = N ? "torn chapter: [N.name]" : "torn chapter"
	desc = N ? "A chapter on [N.name], torn out of a book. It can be studied, or put back into a book." : "An unreadable torn chapter."
	info = N ? "<b>[N.name]</b><br>A chapter of research notes." : ""

/obj/item/weapon/paper/research_page/after_load()
	. = ..()
	if (!valid_recipe_node_id(node_id))
		node_id = null
	if (!isnum(last_accessed_realtime) || last_accessed_realtime <= 0)
		last_accessed_realtime = world.realtime
	refresh_page()

/obj/item/weapon/paper/research_page/attack_self(mob/living/user)
	var/mob/living/human/H = user
	if (istype(H) && user.a_intent != I_HARM && map && map.book_research_enabled() && valid_recipe_node_id(node_id))
		study_research_source(H, src, node_id)
		return
	return ..()

/obj/item/proc/holds_research_chapter(node_id)
	return FALSE

/obj/item/weapon/book/holds_research_chapter(node_id)
	return has_research_chapter(node_id)

/obj/item/weapon/paper/research_page/holds_research_chapter(id)
	return node_id && node_id == id

// ------------------------------------------------------------
// Ripping pages out and putting them back
// ------------------------------------------------------------

/obj/item/weapon/book/verb/rip_out_page()
	set name = "Rip out a page"
	set category = null
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !can_hold_notes() || page_busy)
		return
	var/list/choices = list()
	var/list/pages = page_list()
	for (var/i = 1, i <= pages.len, i++)
		choices["Page [i]: [copytext(strip_html_properly(pages[i]), 1, 30)]"] = i
	for (var/node_id in research_chapter_list())
		choices["Chapter: [get_research_node(node_id).name]"] = node_id
	if (!choices.len)
		to_chat(H, SPAN_WARNING("[src] has nothing written in it."))
		return
	var/pick = player_input(H, "Which page will you rip out?", "Rip out a page", null, "anything", choices, TRUE)
	if (!pick || !(pick in choices))
		return
	rip_page(H, choices[pick])

/obj/item/weapon/book/proc/rip_page(mob/living/human/H, which)
	// A stranger cannot tell where a chapter in cipher starts or ends.
	if (istext(which) && cipher_refuses(H))
		return FALSE
	page_busy = TRUE
	var/done = do_after(H, BOOK_RIP_TIME, src)
	page_busy = FALSE
	if (!done || QDELETED(src) || H.incapacitated())
		return FALSE
	var/obj/item/weapon/paper/P = tear_out_page(which, get_turf(H))
	if (!P)
		return FALSE
	H.put_in_hands(P)
	playsound(src, 'sound/items/poster_ripped.ogg', 40, 1)
	H.visible_message(SPAN_NOTICE("[H] rips a page out of [src]."))
	return TRUE

// Removes a page (index) or chapter (node id) and returns the loose sheet.
/obj/item/weapon/book/proc/tear_out_page(which, turf/site)
	if (istext(which))
		if (!has_research_chapter(which))
			return null
		var/list/chapters = research_chapter_list()
		chapters -= which
		research_chapters = jointext(chapters, ";")
		var/obj/item/weapon/paper/research_page/R = new(site)
		R.node_id = which
		// The torn chapter keeps the language it was written in.
		var/datum/language/written_in = chapter_language(which)
		R.chapter_language = written_in ? written_in.name : ""
		set_chapter_language(which, null)
		R.refresh_page()
		return R
	var/list/pages = page_list()
	if (!isnum(which) || which < 1 || which > pages.len)
		return null
	var/obj/item/weapon/paper/P = new(site)
	P.name = "torn page"
	P.info = pages[which]
	pages.Cut(which, which + 1)
	rebuild_dat()
	P.update_icon()
	return P

// Only a plain written sheet (or a torn chapter) can be bound: its text is all
// it has. Documents, stamped or formatted sheets keep their own record and stay
// loose, since binding would delete the original.
/proc/bindable_loose_page(obj/item/weapon/paper/P)
	if (istype(P, /obj/item/weapon/paper/research_page))
		return TRUE
	return istype(P) && (P.type == /obj/item/weapon/paper || P.type == /obj/item/weapon/paper/parchment) && isnull(P.document_record) && !P.rigged && !P.fields && !length(P.stamps) && !length(P.stamped) && !length(P.ico) && !length(P.contents)

// Adds a loose sheet back as a page or chapter. The caller deletes the sheet.
/obj/item/weapon/book/proc/bind_loose_page(obj/item/weapon/paper/P)
	var/obj/item/weapon/paper/research_page/R = istype(P, /obj/item/weapon/paper/research_page) ? P : null
	if (R)
		return valid_recipe_node_id(R.node_id) && add_research_chapter(R.node_id, FALSE, null, istext(R.chapter_language) ? R.chapter_language : "")
	return add_written_page(P.info)

/obj/item/weapon/book/proc/reinsert_page(mob/living/human/H, obj/item/weapon/paper/P)
	if (!can_hold_notes() || page_busy)
		return FALSE
	var/obj/item/weapon/paper/research_page/R = istype(P, /obj/item/weapon/paper/research_page) ? P : null
	if (R && (!can_hold_research() || !valid_recipe_node_id(R.node_id) || has_research_chapter(R.node_id)))
		to_chat(H, SPAN_WARNING("That chapter can't go back into [src]."))
		return FALSE
	if (!R && !length(P.info))
		to_chat(H, SPAN_WARNING("There is nothing written on [P]."))
		return FALSE
	if (!bindable_loose_page(P))
		to_chat(H, SPAN_WARNING("[P] is a document with marks of its own; binding it would lose them."))
		return FALSE
	if (!page_drawings_fit(P))
		to_chat(H, SPAN_WARNING("[src] has no room left for the pictures on [P]."))
		return FALSE
	to_chat(H, SPAN_NOTICE("You begin binding [P] into [src]."))
	page_busy = TRUE
	var/done = do_after(H, BOOK_REINSERT_TIME, src)
	page_busy = FALSE
	if (!done || QDELETED(src) || QDELETED(P) || !recipe_held(H, P) || !bindable_loose_page(P) || !page_drawings_fit(P))
		return FALSE
	if (!bind_loose_page(P))
		return FALSE
	take_page_drawings(P)
	H.remove_from_mob(P)
	qdel(P)
	to_chat(H, SPAN_NOTICE("You bind the page into [src]."))
	return TRUE

// ------------------------------------------------------------
// Charred fragments from uncontrolled book fires
// ------------------------------------------------------------
// Fragile one-time clue left behind when a research book burns in an
// uncontrolled fire. Never counts as a surviving era record (era_loss.dm).

#define CHARRED_FRAGMENT_BOOST 0.15

/obj/item/weapon/paper/charred_fragment
	name = "charred fragment"
	desc = "A scorched scrap of a burned research book."
	color = "#554433"
	var/node_id = null

/// Updates this fragment's name and notes from its recorded subject.
/obj/item/weapon/paper/charred_fragment/proc/refresh_fragment()
	var/datum/research_node/N = valid_recipe_node_id(node_id) ? get_research_node(node_id) : null
	if (!N)
		name = initial(name)
		desc = initial(desc)
		info = initial(info)
		return
	name = "charred fragment: [N.name]"
	desc = "A scorched scrap from a chapter on [N.name]. Use it in hand or on a research bench for a one-time study boost."
	info = "<b>[N.name]</b><br>Scorched fragments of research notes."

/obj/item/weapon/paper/charred_fragment/after_load()
	. = ..()
	if (!valid_recipe_node_id(node_id))
		node_id = null
	refresh_fragment()

/obj/item/weapon/paper/charred_fragment/attack_self(mob/living/user)
	var/mob/living/human/H = user
	if (!istype(H) || user.a_intent == I_HARM || !map || !map.book_research_enabled() || !valid_recipe_node_id(node_id))
		return ..()
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return ..()
	if (H.knows_recipe_node(node_id))
		to_chat(H, SPAN_NOTICE("You already know <b>[N.name]</b>."))
		return
	if (!H.knows_research_prereqs(node_id))
		to_chat(H, SPAN_WARNING("You need to understand this subject's groundwork before the scorched notes make sense."))
		return
	if (H.too_dark_to_read())
		return
	H.note_study_progress(node_id, H.study_fraction(node_id) + CHARRED_FRAGMENT_BOOST)
	to_chat(H, SPAN_NOTICE("You study the scorched notes on <b>[N.name]</b> ([H.study_percent(node_id)]% read) before the fragment crumbles to ash."))
	H.remove_from_mob(src)
	new /obj/effect/decal/cleanable/ash(get_turf(H))
	qdel(src)

/// Consumes a charred research fragment at the bench to advance its assigned subject. Returns TRUE when handled.
/obj/structure/research_bench/proc/take_charred_fragment(obj/item/weapon/paper/charred_fragment/F, mob/living/human/user)
	if (!istype(F) || !istype(user))
		return FALSE
	var/datum/research_node/FN = valid_recipe_node_id(F.node_id) ? get_research_node(F.node_id) : null
	if (!FN)
		to_chat(user, SPAN_WARNING("Nothing legible remains on \the [F]."))
		return TRUE
	var/obj/item/weapon/book/B = placed_book()
	if (!B || assigned_node != F.node_id || B.has_research_chapter(F.node_id))
		to_chat(user, SPAN_WARNING("Place a book on the bench and set it to research <b>[FN.name]</b> to use \the [F], or use it in hand to study it."))
		return TRUE
	if (!user.knows_research_prereqs(assigned_node))
		to_chat(user, SPAN_WARNING("You don't know enough to work on <b>[FN.name]</b> yet."))
		return TRUE
	var/boost = max(1, round(FN.cost_ticks * CHARRED_FRAGMENT_BOOST))
	var/done = B.add_research_work(assigned_node, boost, FALSE, user)
	user.remove_from_mob(F)
	qdel(F)
	to_chat(user, SPAN_NOTICE("You piece together the notes from \the [F], advancing <b>[FN.name]</b> by [boost] points[done ? " and finishing the chapter" : ""]."))
	book_refresh_ui()
	return TRUE

#undef CHARRED_FRAGMENT_BOOST
