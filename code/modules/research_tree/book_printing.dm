// ============================================================
// Research Tree - printing whole books (Persistence redesign, Val 2026-11-10)
// ------------------------------------------------------------
// A printing press copies an ordinary book whole: its pages and drawings,
// title and author, and every finished research chapter. The copy is
// printed into a blank book loaded as the press's copy, and each chapter
// uses one sheet of printing paper (paper or parchment) loaded into the
// press. Unfinished research stays with the original; it is still being
// written, not printed.
// ============================================================

#define PRESS_PRINT_TIME 250
#define PRESS_SHEET_MAX 100
#define PRESS_INK_MAX 50
#define PRESS_CHAPTERS_PER_INK 5

/obj/structure/printingpress
	var/printing_sheets = 0 // blank sheets loaded for printing chapters
	var/printing_ink = 0 // ink charges loaded for printing chapters

/obj/structure/printingpress/examine(mob/user, distance = -1)
	. = ..()
	if (printing_sheets > 0)
		to_chat(user, SPAN_NOTICE("It is loaded with [printing_sheets] sheet\s of printing paper."))
	if (printing_ink > 0)
		to_chat(user, SPAN_NOTICE("Its ink reservoir holds [printing_ink] charge\s."))

/// Returns the ink charges required to print chapter_count chapters.
/proc/press_ink_needed(chapter_count)
	if (chapter_count <= 0)
		return 0
	return max(1, -round(-chapter_count / PRESS_CHAPTERS_PER_INK))

/// Loads ink/dye/carbon stock from W held by user into the press reservoir. Returns TRUE when handled.
/obj/structure/printingpress/proc/load_printing_ink(obj/item/W, mob/living/user)
	if (!istype(W) || !user || copying || printing_ink >= PRESS_INK_MAX)
		return FALSE
	var/added = 0
	if (istype(W, /obj/item/stack/ore/coal))
		var/obj/item/stack/ore/coal/C = W
		var/take = min(C.amount, max(1, round((PRESS_INK_MAX - printing_ink) / 2)))
		if (take > 0 && C.use(take))
			added = min(PRESS_INK_MAX - printing_ink, take * 2)
	else if (W.reagents && W.reagents.total_volume > 0)
		for (var/rid in list("paint", "oil_paint", "emulsion_paint", "charcoal", "carbon"))
			var/amt = W.reagents.get_reagent_amount(rid)
			if (amt >= 5)
				var/charges = min(PRESS_INK_MAX - printing_ink - added, round(amt / 5))
				if (charges > 0)
					W.reagents.remove_reagent(rid, charges * 5)
					added += charges
					if (printing_ink + added >= PRESS_INK_MAX)
						break
	if (added <= 0)
		return FALSE
	printing_ink = min(PRESS_INK_MAX, printing_ink + added)
	to_chat(user, SPAN_NOTICE("You load ink into [src] ([printing_ink]/[PRESS_INK_MAX] charges)."))
	return TRUE

/// Spawns one blank paper sheet at place for each loaded printing sheet and empties the press stock.
/obj/structure/printingpress/proc/refund_printing_sheets(turf/place)
	if (place)
		for (var/i = 1, i <= printing_sheets, i++)
			new /obj/item/weapon/paper(place)
	printing_sheets = 0

// Ordinary writable books print whole. Holy books, legacy skill scrolls,
// language books and recipe manuals keep their own press handling.
/// Returns TRUE when a press may print book B as a whole book.
/proc/press_prints_whole_book(obj/item/weapon/book/B)
	return istype(B) && !B.unique && !istype(B, /obj/item/weapon/book/holybook) && !istype(B, /obj/item/weapon/book/research) && !istype(B, /obj/item/weapon/book/language_book) && !istype(B, /obj/item/weapon/book/node_book) && !istype(B, /obj/item/weapon/book/node_compendium)

/// Loads the blank paper P held by user into the press as printing paper. Returns TRUE when it was loaded.
/obj/structure/printingpress/proc/load_printing_sheet(obj/item/weapon/paper/P, mob/living/user)
	if (!blank_writing_sheet(P) || P.loc != user || copying)
		return FALSE
	if (printing_sheets >= PRESS_SHEET_MAX)
		to_chat(user, SPAN_WARNING("[src] can't hold any more printing paper."))
		return FALSE
	var/sheet_name = P.name
	user.remove_from_mob(P)
	qdel(P)
	printing_sheets++
	to_chat(user, SPAN_NOTICE("You load the [sheet_name] into [src] as printing paper ([printing_sheets] loaded)."))
	return TRUE

// Empties a paper bin's blank sheets into the press.
/// Loads blank sheets from the paper bin into the press as printing paper, up to the press limit. Returns TRUE when any were loaded.
/obj/structure/printingpress/proc/load_paper_bin(obj/item/weapon/paper_bin/bin, mob/living/user)
	if (!istype(bin) || copying)
		return FALSE
	var/loaded = 0
	for (var/obj/item/weapon/paper/P in bin.papers.Copy())
		if (printing_sheets >= PRESS_SHEET_MAX)
			break
		if (!blank_writing_sheet(P))
			continue
		bin.papers -= P
		bin.amount--
		qdel(P)
		printing_sheets++
		loaded++
	var/fresh = max(0, bin.amount - bin.papers.len)
	var/take = min(fresh, PRESS_SHEET_MAX - printing_sheets)
	if (take > 0)
		bin.amount -= take
		printing_sheets += take
		loaded += take
	bin.update_icon()
	if (!loaded)
		to_chat(user, SPAN_WARNING("[bin] has no blank sheets [src] can use."))
		return FALSE
	to_chat(user, SPAN_NOTICE("You load [loaded] sheet\s from [bin] into [src] ([printing_sheets] loaded)."))
	return TRUE

// Loads a bundle's blank sheets into the press; written pages stay clipped.
/// Loads blank sheets from the paper bundle B into the press as printing paper, up to the press limit.
/obj/structure/printingpress/proc/load_paper_bundle(obj/item/weapon/paper_bundle/B, mob/living/user)
	if (!istype(B) || copying)
		return FALSE
	var/loaded = 0
	var/bundle_name = B.name
	for (var/obj/item/weapon/paper/P in bundle_blank_sheets(B))
		if (printing_sheets >= PRESS_SHEET_MAX)
			break
		if (!bundle_release_sheet(B, P))
			continue
		qdel(P)
		printing_sheets++
		loaded++
	if (!loaded)
		to_chat(user, SPAN_WARNING(printing_sheets >= PRESS_SHEET_MAX ? "[src] can't hold any more printing paper." : "The [bundle_name] has no blank sheets [src] can use."))
		return FALSE
	to_chat(user, SPAN_NOTICE("You load [loaded] sheet\s from the [bundle_name] into [src] ([printing_sheets] loaded)."))
	return TRUE

// Returns a reason the original can't be printed into stock, or null.
/// Returns a problem message when original cannot be printed onto stock as a whole book, or null when printing can go ahead.
/obj/structure/printingpress/proc/whole_book_print_problem(obj/item/weapon/book/original, obj/item/weapon/book/stock)
	if (!press_prints_whole_book(original) || !istype(stock) || original == stock)
		return "Both documents must be ordinary books."
	if (!stock.monk_copy_blank())
		return "The copy must be a blank book. Use Unload Printing Press to recover the books."
	if (!original.dat && !length(original.page_list()) && !length(original.drawings) && !length(original.research_chapter_list()))
		return "There is nothing written in [original] to print. Use Unload Printing Press to recover the books."
	if (length(original.research_recollected_list()))
		return "[original] contains unverified recollected notes that cannot be mass-printed. Prove them at a research bench first."
	var/needed = length(original.research_chapter_list())
	if (printing_sheets < needed)
		return "Printing [original] needs [needed] sheet\s of printing paper, one per chapter; [src] has [printing_sheets]. Load blank paper or parchment first."
	var/ink_need = press_ink_needed(needed)
	if (map && map.book_research_enabled() && printing_ink < ink_need)
		return "Printing [original] needs [ink_need] ink charge\s; [src] has [printing_ink]. Load coal, charcoal, carbon, or paint."
	return null

// Keep the press busy during the wait and require the same documents when it resumes.
/// Runs the timed printing animation and delay for H. Returns TRUE when the press still holds the same original and stock afterwards.
/obj/structure/printingpress/proc/run_print_cycle(mob/living/human/H, obj/item/original, obj/item/stock, duration)
	copying = TRUE
	icon_state = "printingpress1"
	visible_message("Printing \the [original]...")
	var/done = do_after(H, machine_work_time(src, duration), src)
	if (!src || gcDestroyed)
		return FALSE
	copying = FALSE
	icon_state = "printingpress0"
	if (!done || !Adjacent(H) || base.len != 1 || copy.len != 1 || base[1] != original || copy[1] != stock)
		return FALSE
	return TRUE

/// Starts printing the whole original book onto the blank stock book for H. Returns TRUE when a print cycle completed.
/obj/structure/printingpress/proc/print_whole_book(mob/living/human/H)
	if (copying || !istype(H) || !Adjacent(H) || H.incapacitated() || !islist(base) || !islist(copy) || base.len != 1 || copy.len != 1)
		return FALSE
	var/obj/item/weapon/book/original = base[1]
	var/obj/item/weapon/book/stock = copy[1]
	if (!press_retains_document(original) || !press_retains_document(stock))
		return FALSE
	var/problem = whole_book_print_problem(original, stock)
	if (problem)
		to_chat(H, SPAN_WARNING(problem))
		return FALSE
	if (!run_print_cycle(H, original, stock, PRESS_PRINT_TIME))
		return FALSE
	return finish_whole_book_print(H)

// Prints base into copy once the press has run. Rechecks everything, since
// chapters or paper may have changed while it ran.
/// Finishes a whole-book print after the print cycle, checking the books are still valid. Returns TRUE on success.
/obj/structure/printingpress/proc/finish_whole_book_print(mob/user)
	if (!islist(base) || !islist(copy) || base.len != 1 || copy.len != 1)
		return FALSE
	var/obj/item/weapon/book/original = base[1]
	var/obj/item/weapon/book/stock = copy[1]
	if (!press_retains_document(original) || !press_retains_document(stock))
		return FALSE
	var/problem = whole_book_print_problem(original, stock)
	if (problem)
		if (user)
			to_chat(user, SPAN_WARNING(problem))
		return FALSE
	var/list/chapters = original.research_chapter_list()
	var/turf/place = get_turf(src)
	var/obj/item/weapon/book/printed = new /obj/item/weapon/book(place)
	printed.title = original.title
	printed.author = original.author
	printed.due_date = original.due_date
	if (original.title)
		printed.name = original.name
	var/list/pages = original.page_list()
	printed.written_pages = pages.Copy()
	printed.rebuild_dat()
	drawing_set_list(printed, drawings_copy(original.drawings))
	// Printed chapters pass discovered = FALSE and never bypass era_loss.dm.
	for (var/node_id in chapters)
		printed.add_research_chapter(node_id)
	printed.copy_cipher_from(original)
	printed.copy_chapter_languages_from(original)
	printing_sheets -= chapters.len
	if (map && map.book_research_enabled())
		printing_ink = max(0, printing_ink - press_ink_needed(chapters.len))
	original.note_research_access()
	printed.note_research_access()
	base -= original
	copy -= stock
	original.loc = place
	qdel(stock)
	visible_message("The printing press finishes printing \the [original][chapters.len ? ", using [chapters.len] sheet\s of paper" : ""].")
	return printed

#undef PRESS_PRINT_TIME
#undef PRESS_SHEET_MAX
#undef PRESS_INK_MAX
#undef PRESS_CHAPTERS_PER_INK
