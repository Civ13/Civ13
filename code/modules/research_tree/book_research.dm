// ============================================================
// Research Tree - book research (Persistence redesign, Val 2026-11-10)
// ------------------------------------------------------------
// When a map turns on book_research (on top of recipe_books), research
// benches belong to nobody and store nothing. A book placed on the bench
// holds the work: progress and finished chapters are written into the
// book, so research travels with it. Finishing new research teaches the
// inventor directly; everyone else learns by studying the chapter.
//
// The book keeps its data in two strings so the map object saver keeps
// them like any other text var:
//   research_chapters = "node_a;node_b"            finished chapters
//   research_progress = "node_c=40=0;node_d=12=1"  node=ticks=prototype
// ============================================================

// On for Persistence since the research relaunch (Val, 2026-11-10); the launch
// needs a fresh world, since restored characters would know nothing.
/obj/map_metadata/var/book_research = TRUE

/// Returns TRUE when this map has recipe knowledge enabled and research is written into books.
/obj/map_metadata/proc/book_research_enabled()
	return recipe_knowledge_enabled() && book_research

// Book research: code/__defines/research.dm
// Taking a sample apart at a bench: the first kinds of thing per subject are
// worth this share of it; later kinds the usual sample share.
#define BOOK_SAMPLE_FIRST_KINDS 2
#define BOOK_SAMPLE_FIRST_FRACTION 0.2

/obj/item/weapon/book
	var/research_chapters = ""
	var/research_progress = ""
	var/research_recollected = "" // memory-rewritten lost capstones pending Re-Proof (not Verified Canon)

// Ordinary writable books carry research; sealed books (holy books, legacy
// skill scrolls, trade goods) do not.
/// Returns TRUE when research chapters can be written into this book (not for unique books).
/obj/item/weapon/book/proc/can_hold_research()
	return !unique

/// Returns the list of valid research node ids that have a finished chapter in this book.
/obj/item/weapon/book/proc/research_chapter_list()
	var/list/result = list()
	if (istext(research_chapters) && length(research_chapters))
		for (var/node_id in splittext(research_chapters, ";"))
			if (valid_recipe_node_id(node_id))
				result |= node_id
	return result

/// Returns TRUE when this book holds a finished chapter for node_id.
/obj/item/weapon/book/proc/has_research_chapter(node_id)
	return node_id in research_chapter_list()

/// Returns the list of valid research node ids stored as memory-recollected drafts.
/obj/item/weapon/book/proc/research_recollected_list()
	var/list/result = list()
	if (istext(research_recollected) && length(research_recollected))
		for (var/node_id in splittext(research_recollected, ";"))
			if (valid_recipe_node_id(node_id))
				result |= node_id
	return result

/// Returns TRUE when this book holds a memory-recollected draft for node_id.
/obj/item/weapon/book/proc/has_research_recollected(node_id)
	return node_id in research_recollected_list()

/// Records a memory-recollected lost capstone draft (cannot advance era or mass-print until re-proved).
/obj/item/weapon/book/proc/add_research_recollected(node_id, mob/living/human/writer = null, language = null)
	if (!valid_recipe_node_id(node_id))
		return FALSE
	var/list/recollected = research_recollected_list()
	if ((node_id in recollected) || has_research_chapter(node_id))
		return FALSE
	recollected += node_id
	research_recollected = jointext(recollected, ";")
	record_chapter_language(node_id, writer, language)
	note_research_access()
	return TRUE

/// Clears a memory-recollected draft for node_id (e.g. when promoted to verified canon).
/obj/item/weapon/book/proc/clear_research_recollected(node_id)
	var/list/recollected = research_recollected_list()
	if (!(node_id in recollected))
		return FALSE
	recollected -= node_id
	research_recollected = jointext(recollected, ";")
	return TRUE

// Genuine local discovery (discovered = TRUE) teaches the inventor and can
// advance a persistent land by at most one era immediately. Copied, printed,
// rebound or memory-written chapters wait on the periodic era clock
// (era_loss.dm) so imported books cannot jump eras immediately.
/// Writes a finished chapter for node_id into this book, recording its writer and language. Returns FALSE when it is invalid or already present.
/obj/item/weapon/book/proc/add_research_chapter(node_id, discovered = FALSE, mob/living/human/writer = null, language = null)
	if (!valid_recipe_node_id(node_id))
		return FALSE
	var/list/chapters = research_chapter_list()
	if (node_id in chapters)
		return FALSE
	chapters += node_id
	research_chapters = jointext(chapters, ";")
	// The chapter is in its writer's language (book_language.dm).
	record_chapter_language(node_id, writer, language)
	record_chapter_author(node_id, writer) // accolades.dm: Teacher
	clear_research_progress(node_id)
	clear_research_bill(node_id)
	clear_research_recollected(node_id)
	note_research_access()
	var/datum/research_node/N = get_research_node(node_id)
	if (discovered && ishuman(writer) && map?.book_research_enabled())
		map.milestone_record(node_id)
		if (!writer.knows_recipe_node(node_id) && writer.learn_recipe_node(node_id))
			to_chat(writer, SPAN_NOTICE("You have learned <b>[N.name]</b> from completing the chapter."))
	if (!map?.persistence || get_turf(src))
		map?.book_research_node_finished(N, !discovered)
	if (discovered && map?.persistence && map.book_research_enabled() && N?.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier > map.ordinal_age && writer && !(N.id in era_local_capstone_subjects()))
		to_chat(writer, SPAN_NOTICE("The chapter is complete. For the land to enter the new era, someone here must study it and a written copy must stay here."))
	return TRUE

// node_id => list(ticks, prototype_installed)
/// Parses the book's stored progress text into a map of node id to a list of research ticks and prototype flag.
/obj/item/weapon/book/proc/research_progress_map()
	var/list/result = list()
	if (!istext(research_progress) || !length(research_progress))
		return result
	for (var/entry in splittext(research_progress, ";"))
		var/list/parts = splittext(entry, "=")
		if (parts.len < 2 || !valid_recipe_node_id(parts[1]))
			continue
		var/ticks = text2num(parts[2])
		var/proto = parts.len >= 3 ? text2num(parts[3]) : 0
		result[parts[1]] = list(max(0, isnum(ticks) ? ticks : 0), proto ? 1 : 0)
	return result

/// Stores the progress map back into the book's progress text.
/obj/item/weapon/book/proc/set_research_progress_map(list/progress)
	var/list/parts = list()
	for (var/node_id in progress)
		var/list/entry = progress[node_id]
		parts += "[node_id]=[entry[1]]=[entry[2]]"
	research_progress = jointext(parts, ";")

/// Returns the research ticks recorded in this book for node_id, or 0.
/obj/item/weapon/book/proc/research_ticks(node_id)
	var/list/entry = research_progress_map()[node_id]
	return entry ? entry[1] : 0

/// Returns 1 when a prototype has been installed in this book for node_id, otherwise 0.
/obj/item/weapon/book/proc/research_prototype_installed(node_id)
	var/list/entry = research_progress_map()[node_id]
	return entry ? entry[2] : 0

/// Removes the recorded progress for node_id from this book.
/obj/item/weapon/book/proc/clear_research_progress(node_id)
	var/list/progress = research_progress_map()
	if (!(node_id in progress))
		return
	progress -= node_id
	set_research_progress_map(progress)

/// Returns the discovery-point target for node_id in book mode, or its legacy cost_ticks otherwise.
/proc/book_research_target(node_id, mob/living/human/H = null)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return 0
	if (map?.book_research_enabled())
		return milestone_dp_target(node_id, H)
	return N.cost_ticks

/// Returns clamped 0..100 progress percent for ticks against target_cost.
/proc/research_progress_percent(ticks, target_cost)
	if (!isnum(target_cost) || target_cost <= 0)
		return ticks > 0 ? 100 : 0
	return clamp(round((ticks / target_cost) * 100), 0, 100)

// Adds ticks (and optionally marks the prototype installed). Finishes the
// chapter when both the study and, for prototype nodes, the prototype are in.
// Returns TRUE when the chapter was finished by this call. Field reports can
// credit a contributor without changing who is recorded as chapter author.
/// Adds amount ticks of work on node_id to this book, optionally with a prototype. Returns FALSE when the node is unknown or already written.
/obj/item/weapon/book/proc/add_research_work(node_id, amount, prototype = FALSE, mob/living/human/writer = null, mob/living/human/contributor = writer)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || has_research_chapter(node_id))
		return FALSE
	var/list/progress = research_progress_map()
	var/list/entry = progress[node_id]
	if (!entry)
		entry = list(0, 0)
	var/target_cost = book_research_target(node_id, contributor)
	var/total = min(target_cost, entry[1] + max(0, amount))
	if (amount > 0 && total < target_cost && contributor)
		total += contributor.use_rested_research_bonus(target_cost - total)
	entry[1] = total
	if (prototype)
		entry[2] = 1
	progress[node_id] = entry
	set_research_progress_map(progress)
	if (entry[1] < target_cost)
		return FALSE
	if (N.mode == RESEARCH_MODE_PROTOTYPE && !entry[2])
		return FALSE
	// Late capstones also need their bill of materials (era_bills.dm).
	if (!bill_complete(node_id))
		return FALSE
	if (!writer && ishuman(contributor) && map?.book_research_enabled() && !contributor.knows_recipe_node(node_id))
		if (contributor.learn_recipe_node(node_id))
			to_chat(contributor, SPAN_NOTICE("You have learned <b>[N.name]</b> from completing the chapter."))
	add_research_chapter(node_id, TRUE, writer)
	return TRUE

// Genuine local discovery advances a persistent region by at most one era
// immediately once both a local scholar and a written copy exist here. Copied,
// printed or rewritten chapters wait on the periodic clock (era_loss.dm).
/// Raises the map's era when a prototype research node N finishes in book mode, and announces it to the world.
/obj/map_metadata/proc/book_research_node_finished(datum/research_node/N, rewritten = FALSE)
	if (!N || !book_research_enabled() || N.mode != RESEARCH_MODE_PROTOTYPE || N.era_tier <= ordinal_age)
		return
	if (persistence)
		if (rewritten)
			return
		if (!(N.id in era_local_capstone_subjects()) || era_record_tier_for(era_record_items, list(N.id)) <= ordinal_age)
			return
	var/next_era = persistence ? min(N.era_tier, ordinal_age + 1) : N.era_tier
	ordinal_age = next_era
	var/new_year = ordinal_age_year(next_era)
	if (new_year)
		age = new_year
	if (next_era >= N.era_tier)
		era_records_settled()
	else
		set_era_record_clock("missing_since", null)
	set_era_record_clock("last_step", world.realtime)
	if (rewritten)
		log_game("Book research: [N.id] was written down again; the world returns to era [next_era].")
		to_chat(world, "<big><font color='#c98a1d'><b>[N.name]</b> is written down again, and these lands return to the <b>[ordinal_age_name(next_era)]</b>!</font></big>")
	else
		to_chat(world, "<big><font color='#c98a1d'>The discovery of <b>[N.name]</b> sends these lands into the <b>[ordinal_age_name(next_era)]</b>!</font></big>")
	knowledge_era_advanced()

// One era up, toward a later capstone that was carried into this land and
// stayed there (check_era_records in era_loss.dm).
/// Advances the map one era from written knowledge that has taken root. Returns FALSE at the latest era.
/obj/map_metadata/proc/gain_era()
	if (ordinal_age >= LATEST_ORDINAL_AGE)
		return FALSE
	var/gained = ordinal_age + 1
	var/datum/research_node/cap = era_capstone_node(gained)
	ordinal_age = gained
	var/year = ordinal_age_year(gained)
	if (year)
		age = year
	log_game("Book research: a later capstone has stayed in this land; it rises to era [gained].")
	to_chat(world, "<big><font color='#c98a1d'>Written knowledge of <b>[cap ? cap.name : ordinal_age_name(gained)]</b> has taken root in these lands. They enter the <b>[ordinal_age_name(gained)]</b>!</font></big>")
	knowledge_era_advanced()
	return TRUE

// ------------------------------------------------------------
// Personal knowledge rules in book mode
// ------------------------------------------------------------

// Whether H may use something gated on node_id. With book research on it is
// the character's own knowledge; otherwise the faction or era research as
// before (faction is used when there is no character).
/// Returns TRUE when H knows research node node_id, personally under book research or through the faction otherwise.
/proc/research_node_known(mob/H, node_id, faction = null)
	if (!map)
		return FALSE
	var/mob/living/human/HU = ishuman(H) ? H : null
	if (HU?.outbreak_knows(node_id))
		return TRUE
	if (map.book_research_enabled())
		return HU && HU.knows_recipe_node(node_id)
	return map.is_node_done(HU ? HU.civilization : faction, node_id)

/// Returns TRUE when this mob knows all the groundwork nodes of node_id.
/mob/living/human/proc/knows_research_prereqs(node_id)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return FALSE
	for (var/req in N.prereqs)
		if (!knows_recipe_node(req))
			return FALSE
	return TRUE

// Someone at the bench who can push this node forward right now.
// A connected player, or an agent-controlled character (hired help later).
/// Returns the client or agent controlling this mob, or null if no one is present.
/mob/living/human/proc/research_presence()
	return client || agent_character_for(src)

// as_lead: the one setting the pace, who may stand off and use a resting tool.
/// Returns TRUE when this mob may research node_id at bench B, optionally as the lead.
/mob/living/human/proc/can_research_node_at(obj/structure/research_bench/B, node_id, as_lead = FALSE)
	if (stat != CONSCIOUS || incapacitated() || !research_presence())
		return FALSE
	if (!isturf(loc) || loc.z != B.z || storey_out_of_reach(src, B))
		return FALSE
	var/distance = get_dist(src, B)
	if (distance > (as_lead ? BOOK_RESEARCH_NEAR : BOOK_RESEARCH_REACH))
		return FALSE
	if (distance > BOOK_RESEARCH_REACH && !(src in dview(BOOK_RESEARCH_NEAR, get_turf(B))))
		return FALSE
	var/tool = as_lead ? B.lead_tool_rate(src) : research_tool_rate()
	return tool > 0 && knows_research_prereqs(node_id) && meets_scholar_requirement(node_id)

// A writing tool left on the bench for whoever leads the work.
/// Returns the writing tool resting on the bench, or null when there is none.
/obj/structure/research_bench/proc/resting_tool()
	for (var/obj/item/I in contents)
		if (scholar_tool_rate(I) > 0)
			return I
	return null

/// Returns the best writing tool rate between H's held tool and the tool resting on the bench.
/obj/structure/research_bench/proc/lead_tool_rate(mob/living/human/H)
	return max(H ? H.research_tool_rate() : 0, scholar_tool_rate(resting_tool()))

// How fast H would lead node_id here: skill, tool and how close they stand.
/// Returns H's research pace for node_id, scaled by tool rate and reduced when H is far from the bench.
/obj/structure/research_bench/proc/lead_pace(mob/living/human/H, node_id)
	return H.scholar_research_rate(node_id) * lead_tool_rate(H) * (get_dist(H, src) > BOOK_RESEARCH_REACH ? BOOK_RESEARCH_AWAY_RATE : 1)

/// Rests the writing tool W from user on the bench. Returns TRUE when it was placed.
/obj/structure/research_bench/proc/rest_writing_tool(obj/item/W, mob/living/human/user)
	if (resting_tool())
		to_chat(user, SPAN_WARNING("A writing tool already rests on \the [src]. Right-click the bench and choose Take Writing Tool to pick it up."))
		return FALSE
	user.remove_from_mob(W)
	W.forceMove(src)
	to_chat(user, SPAN_NOTICE("You rest \the [W] on \the [src]. Whoever leads the research can now work with both hands free, within [BOOK_RESEARCH_NEAR] tiles and in sight of the bench."))
	book_refresh_ui()
	return TRUE

/obj/structure/research_bench/verb/take_writing_tool()
	set name = "Take Writing Tool"
	set category = null
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated() || !Adjacent(H))
		return
	var/obj/item/I = resting_tool()
	if (!I)
		to_chat(H, SPAN_WARNING("No writing tool rests on \the [src]."))
		return
	I.forceMove(get_turf(H))
	H.put_in_hands(I)
	to_chat(H, SPAN_NOTICE("You take \the [I] from \the [src]."))
	book_refresh_ui()

// ------------------------------------------------------------
// Bench behaviour in book mode
// ------------------------------------------------------------

/// Returns TRUE when the bench's map uses book research.
/obj/structure/research_bench/proc/book_mode()
	return map && map.book_research_enabled()

// Up to two books sit on a bench (Val, 2026-11-10). The first one is where
// research is written; Swap books changes which.
#define BENCH_MAX_BOOKS 2

/// Returns a list of the books currently placed on the bench.
/obj/structure/research_bench/proc/placed_books()
	var/list/books = list()
	for (var/obj/item/weapon/book/B in contents)
		books += B
	return books

/// Returns the first book placed on the bench (the research book), or null.
/obj/structure/research_bench/proc/placed_book()
	return locate(/obj/item/weapon/book) in contents

/// Periodic bench tick that advances the book queue and the assigned research into the placed book.
/obj/structure/research_bench/proc/book_analysis_tick()
	if (book_advance_queue())
		book_refresh_ui()
	// Passive 10-second bench ticker is retired on book-research worlds;
	// advancement is driven by active deeds, experiments, reverse-engineering,
	// and physical demonstrations (research_tasks.dm / research_trials.dm).
	if (book_mode())
		return
	var/obj/item/weapon/book/B = placed_book()
	if (!B || !assigned_node)
		return
	var/datum/research_node/N = get_research_node(assigned_node)
	if (!N || N.mode == RESEARCH_MODE_BOOK || bench_tier() < N.min_bench_tier || B.has_research_chapter(assigned_node))
		return
	if (!research_lit())
		return
	// Field work from anyone at the bench goes into the book first (field_work.dm).
	if (credit_field_work())
		book_refresh_ui()
		if (B.has_research_chapter(assigned_node))
			return
	// The most skilled scholar at the bench, with the best tool, sets the pace.
	var/mob/living/human/researcher = null
	var/best_rate = 0
	for (var/mob/living/human/H in range(BOOK_RESEARCH_NEAR, src))
		if (!H.can_research_node_at(src, assigned_node, TRUE))
			continue
		var/rate = lead_pace(H, assigned_node)
		if (rate > best_rate)
			researcher = H
			best_rate = rate
	if (!researcher || !has_research_instrument(assigned_node, researcher))
		return
	researcher.note_bench_work() // ADHD session pace (study_fields.dm)
	researcher.gain_scholarship(assigned_node, SCHOLAR_RESEARCH_GAIN * analysis_scale * apprentice_research_gain(researcher, assigned_node))
	// Helpers learn from the work too, at half the lead's gain (team_research.dm).
	if (!is_big_science(assigned_node))
		for (var/mob/living/human/helper in research_helpers(assigned_node, researcher))
			helper.gain_scholarship(assigned_node, SCHOLAR_RESEARCH_GAIN * analysis_scale * 0.5)
	var/amnesia_mult = researcher.has_amnesia_fog() ? 0.5 : 1
	if (B.add_research_work(assigned_node, round(base_tick_rate * analysis_scale * best_rate * late_bench_rate(N) * knowledge_rediscovery_rate(assigned_node) * team_rate(assigned_node, researcher) * rush_rate(N) * library_rate(assigned_node) * amnesia_mult * use_research_supply(assigned_node, analysis_scale), 0.1), FALSE, researcher))
		for (var/mob/living/human/H in viewers(world.view, src))
			to_chat(H, SPAN_NOTICE("The chapter on <b>[N.name]</b> in [B] is finished. It can now be studied."))
	else
		// Rushed work can go wrong (team_research.dm).
		roll_rush_accident(researcher, N, B, analysis_scale)
	book_refresh_ui()

// Whether this bench can work on node_id for its book. Prerequisites are
// checked against whoever is at the bench each tick, not here, so anyone can
// line up a subject for a scholar who knows the groundwork.
/// Returns TRUE when node_id can be assigned to the placed book at this bench.
/obj/structure/research_bench/proc/book_can_assign_node(node_id)
	var/obj/item/weapon/book/B = placed_book()
	var/datum/research_node/N = get_research_node(node_id)
	return B && N && N.min_bench_tier <= bench_tier() && N.mode != RESEARCH_MODE_BOOK && !B.has_research_chapter(node_id)

/// Sets the bench to research node_id for H, if a book is placed and the subject is allowed.
/obj/structure/research_bench/proc/book_try_assign_node(mob/living/human/H, node_id)
	if (!placed_book())
		to_chat(H, SPAN_WARNING("Place a book on the bench first. Research is written into it."))
		return
	if (!book_can_assign_node(node_id))
		to_chat(H, SPAN_WARNING("This bench can't research that into this book."))
		return
	assigned_node = node_id
	studied_samples = null
	var/datum/research_node/N = get_research_node(node_id)
	to_chat(H, SPAN_NOTICE("The bench is now set to research <b>[N.name]</b>."))

/// Places book B from user on the bench, if it can hold research and there is room.
/obj/structure/research_bench/proc/book_place(obj/item/weapon/book/B, mob/living/human/user)
	if (!B.can_hold_research())
		to_chat(user, SPAN_WARNING("Research can't be written into [B]."))
		return
	var/list/books = placed_books()
	if (books.len >= BENCH_MAX_BOOKS)
		to_chat(user, SPAN_WARNING("There's no room for another book on the bench."))
		return
	user.remove_from_mob(B)
	B.forceMove(src)
	B.note_research_access()
	if (!books.len)
		studied_samples = null // samples counted toward the previous research book
		if (assigned_node && B.has_research_chapter(assigned_node))
			assigned_node = null
	if (books.len)
		to_chat(user, SPAN_NOTICE("You place [B] beside [books[1]]. Chapters can be copied between the two."))
	else
		to_chat(user, SPAN_NOTICE("You place [B] on the bench. Research done here will be written into it."))
	tutorial_event_for(user, "research")
	book_refresh_ui()

// The research book becomes the other one.
/// Swaps which placed book is the research book, for user.
/obj/structure/research_bench/proc/book_swap(mob/living/human/user)
	var/list/books = placed_books()
	if (books.len < 2 || !in_range(src, user) || user.incapacitated())
		return
	var/obj/item/weapon/book/first = books[1]
	first.loc = null
	first.forceMove(src)
	studied_samples = null // samples counted toward the other book
	if (assigned_node && placed_book()?.has_research_chapter(assigned_node))
		assigned_node = null
	to_chat(user, SPAN_NOTICE("Research here will now be written into [placed_book()]."))
	book_refresh_ui()

/// Takes the book at index from the bench into user's hands.
/obj/structure/research_bench/proc/book_take(mob/living/human/user, index = 0)
	var/list/books = placed_books()
	if (!books.len || !in_range(src, user) || user.incapacitated())
		return
	if (!isnum(index) || index < 1 || index > books.len)
		index = books.len
	var/obj/item/weapon/book/B = books[index]
	if (index == 1)
		studied_samples = null // the research book leaves with its samples' credit
	B.forceMove(get_turf(src))
	user.put_in_hands(B)
	to_chat(user, SPAN_NOTICE("You take [B] from the bench. Its research goes with it."))
	book_refresh_ui()

/// Handles user using item W on the bench in book mode: maintenance, placing books, notes and other deliveries.
/obj/structure/research_bench/proc/book_attackby(obj/item/W, mob/living/human/user)
	if (user.a_intent == I_HARM && (is_tool(W, TOOL_WRENCH) || is_tool(W, TOOL_HAMMER)))
		maintain_bench(W, user)
		return
	if (istype(W, /obj/item/weapon/book) && !istype(W, /obj/item/weapon/book/research/tree_book))
		book_place(W, user)
		return
	// Demonstration notes for a capstone (demonstrations.dm).
	if (istype(W, /obj/item/weapon/paper) && take_demonstration_notes(W, user))
		return
	// Field notes (subject_prototypes.dm).
	if (istype(W, /obj/item/weapon/paper) && take_field_notes(W, user))
		return
	// Naturalist's notes (naturalist_finds.dm).
	if (istype(W, /obj/item/weapon/paper) && take_find_notes(W, user))
		return
	// Charred fragment from a burned research book (book_pages.dm).
	if (istype(W, /obj/item/weapon/paper/charred_fragment) && take_charred_fragment(W, user))
		return
	// A writing tool that is not a sample for this subject rests on the bench.
	if (scholar_tool_rate(W) > 0)
		var/sample = FALSE
		if (assigned_node)
			for (var/stype in get_node_recipe_paths(assigned_node))
				if (istype(W, stype) && research_sample_node(W) == assigned_node)
					sample = TRUE
					break
		if (!sample)
			rest_writing_tool(W, user)
			return
	var/obj/item/weapon/book/B = placed_book()
	var/datum/research_node/N = assigned_node ? get_research_node(assigned_node) : null
	if (!B || !N || B.has_research_chapter(assigned_node))
		if (feed_research_supply(W, user))
			return
		if (!B || !N)
			to_chat(user, SPAN_WARNING("Place a book on the bench and choose a subject to study this. You can stock research supplies before choosing a subject."))
		return
	// Anyone may deliver toward a capstone's bill (era_bills.dm).
	if (take_bill_delivery(W, user, B, N))
		return
	if (!user.knows_research_prereqs(assigned_node))
		to_chat(user, SPAN_WARNING("You don't know enough to work on <b>[N.name]</b> yet."))
		return
	if (!user.meets_scholar_requirement(assigned_node))
		to_chat(user, SPAN_WARNING("You aren't skilled enough to work on <b>[N.name]</b>. [user.scholar_requirement_text(assigned_node)]."))
		return
	if (N.mode == RESEARCH_MODE_PROTOTYPE && N.prototype_type && istype(W, N.prototype_type))
		if (node_needs_demonstration(assigned_node))
			to_chat(user, SPAN_WARNING("<b>[N.name]</b> needs a working demonstration: [demonstration_text(assigned_node)]. Record it with Record a Demonstration on paper or in a book."))
			return
		if (capstone_bill_replaces_prototype(assigned_node))
			to_chat(user, SPAN_WARNING("<b>[N.name]</b> needs its bill of materials delivered to the bench instead: [bill_left_text(B.bill_left(assigned_node))]."))
			return
		if (bench_tier() < N.min_bench_tier)
			to_chat(user, SPAN_WARNING("This prototype belongs to a later era than your civilization has reached."))
			return
		if (B.research_prototype_installed(assigned_node))
			to_chat(user, SPAN_WARNING("A working prototype has already been recorded for <b>[N.name]</b>."))
			return
		qdel(W)
		if (B.add_research_work(assigned_node, 0, TRUE, user))
			to_chat(user, SPAN_NOTICE("Your prototype works. The chapter on <b>[N.name]</b> is finished."))
		else
			to_chat(user, SPAN_NOTICE("You record the working prototype for <b>[N.name]</b>. The chapter is finished once the study is done."))
		book_refresh_ui()
		return
	for (var/stype in get_node_recipe_paths(assigned_node))
		if (!istype(W, stype) || research_sample_node(W) != assigned_node)
			continue
		if (!studied_samples)
			studied_samples = list()
		if (W.type in studied_samples)
			to_chat(user, SPAN_WARNING("You have already learned all you can from studying \a [W]."))
			return
		studied_samples += W.type
		// The first kinds of thing taken apart teach the most.
		var/boost = max(1, round(N.cost_ticks * (studied_samples.len <= BOOK_SAMPLE_FIRST_KINDS ? BOOK_SAMPLE_FIRST_FRACTION : RESEARCH_SAMPLE_BOOST_FRACTION)))
		var/done = B.add_research_work(assigned_node, boost, FALSE, user)
		user.gain_active_scholarship(assigned_node, boost, "sample:[assigned_node]:[W.type]")
		to_chat(user, SPAN_NOTICE("You dismantle and study \the [W], advancing <b>[N.name]</b> by [boost] points[done ? " and finishing the chapter" : ""]."))
		qdel(W)
		book_refresh_ui()
		return
	if (feed_research_supply(W, user))
		return
	to_chat(user, SPAN_WARNING("That doesn't help with <b>[N.name]</b>. [scholar_disciplines[node_discipline(assigned_node)]] research uses [scholar_supply_text(node_discipline(assigned_node))]."))

// Viewer-relative node status for the bench UI: what the viewer knows, plus
// what the book on the bench holds.
/// Returns the research node status (done, in progress, locked or available) of node_id for H at this bench.
/obj/structure/research_bench/proc/book_node_status(mob/living/human/H, node_id)
	if (H.knows_recipe_node(node_id))
		return RNODE_DONE
	var/obj/item/weapon/book/B = placed_book()
	if (B && B.research_ticks(node_id) > 0 && !B.has_research_chapter(node_id))
		return RNODE_IN_PROGRESS
	if (!H.knows_research_prereqs(node_id))
		return RNODE_LOCKED
	return RNODE_AVAILABLE

// ------------------------------------------------------------
// Studying a chapter from any book
// ------------------------------------------------------------

// Reading a book sorts its chapters for the reader (Val, 2026-11-11):
// returns list(new, locked, known). New chapters can be studied now, locked
// ones need groundwork (or research) first, known ones the reader has already
// learned. Each group is name => node id in alphabetical order.
/// Returns chapters of node_ids sorted into new, locked and known groups for reader H.
/proc/sort_chapters_for_reader(mob/living/human/H, list/node_ids)
	var/list/fresh = list()
	var/list/locked = list()
	var/list/known = list()
	for (var/node_id in node_ids)
		var/datum/research_node/N = valid_recipe_node_id(node_id) ? get_research_node(node_id) : null
		if (!N)
			continue
		if (H && H.knows_recipe_node(node_id))
			known[N.name] = node_id
		else if (H && H.can_learn_recipe_node(node_id))
			fresh[N.name] = node_id
		else
			locked[N.name] = node_id
	return list(sortAssoc(fresh), sortAssoc(locked), sortAssoc(known))

// Menu entries for sort_chapters_for_reader: what the reader can study first,
// then what needs more groundwork, then what they already know.
/// Returns the grouped menu choices for chapters of node_ids that H can read.
/proc/chapter_reading_choices(mob/living/human/H, list/node_ids, locked_label = "Needs groundwork")
	var/list/groups = sort_chapters_for_reader(H, node_ids)
	var/list/labels = list("Study", locked_label, "Known")
	var/list/choices = list()
	for (var/i = 1, i <= groups.len, i++)
		var/list/group = groups[i]
		for (var/name in group)
			var/node_id = group[name]
			// A chapter the reader stopped part-way through says how far they got.
			if (i == 1 && H && H.study_fraction(node_id) > 0)
				choices["Continue: [name] ([H.study_percent(node_id)]% read)"] = node_id
			else
				choices["[labels[i]]: [name]"] = node_id
	return choices

// One line per non-empty group, for examining a book.
/// Returns a text summary of the chapters in node_ids grouped by new, locked and known for H.
/proc/chapter_reading_summary(mob/living/human/H, list/node_ids, locked_label = "needing groundwork")
	var/list/groups = sort_chapters_for_reader(H, node_ids)
	var/list/heads = list("Chapters new to you", "Chapters [locked_label]", "Chapters you already know")
	var/list/lines = list()
	for (var/i = 1, i <= groups.len, i++)
		var/list/group = groups[i]
		if (group.len)
			var/list/names = list()
			for (var/name in group)
				names += name
			lines += "[heads[i]]: [jointext(names, ", ")]."
	return lines

/obj/item/weapon/book/attack_self(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || !map || !map.book_research_enabled() || !can_hold_research())
		return ..()
	var/list/chapters = research_chapter_list()
	var/list/recollected = research_recollected_list()
	// Players get the book window; characters without a client keep the menu.
	if (H.client && (chapters.len || recollected.len || length(research_progress_map())))
		ui_interact(H)
		return
	if (!chapters.len && !recollected.len)
		return ..()
	var/list/choices = list()
	if (dat)
		choices["Read the book"] = "read"
	choices += chapter_reading_choices(H, chapters + recollected)
	var/pick = player_input(H, "What will you do with [src]?", "Book", null, "anything", choices, TRUE)
	if (!pick || !(pick in choices))
		return
	if (choices[pick] == "read")
		return ..()
	study_research_source(H, src, choices[pick])

// Shared by the chapter wait and its UI preview, including the tutor's rate
// (not a flat tutoring bonus).
/// Returns the time H needs to study chapter N, adjusted for language and any tutor.
/proc/research_chapter_study_time(mob/living/human/H, datum/research_node/N, datum/language/written_in, mob/living/human/tutor)
	var/time = round(H.scholar_study_time(N.era_tier, N.id) * language_study_factor(H, written_in) * H.divine_study_time_m()) // divine_domains.dm
	return tutor ? round(time / tutor.tutor_rate()) : time

// Study a chapter from a book or a loose torn-out chapter page.
/// Has H study the chapter node_id from source. Returns FALSE when it cannot be studied.
/proc/study_research_source(mob/living/human/H, obj/item/source, node_id, datum/callback/permission)
	var/datum/research_node/N = get_research_node(node_id)
	var/obj/item/weapon/book/rec_book = istype(source, /obj/item/weapon/book) ? source : null
	var/is_recollected = rec_book && !rec_book.has_research_chapter(node_id) && rec_book.has_research_recollected(node_id)
	if (!N || !source || (!source.holds_research_chapter(node_id) && !is_recollected))
		return FALSE
	// A book in cipher keeps strangers out (book_cipher.dm).
	var/obj/item/weapon/book/cipher_book = source
	if (istype(cipher_book) && cipher_book.cipher_refuses(H))
		return FALSE
	// A chapter in a language the reader cannot follow (book_language.dm).
	var/datum/language/written_in = null
	if (istype(cipher_book))
		written_in = cipher_book.chapter_language(node_id)
	else if (istype(source, /obj/item/weapon/paper/research_page))
		var/obj/item/weapon/paper/research_page/loose = source
		written_in = all_languages[loose.chapter_language]
	var/language_problem = language_reading_problem(H, written_in, LANGUAGE_BROKEN)
	if (language_problem)
		to_chat(H, SPAN_WARNING(language_problem))
		return FALSE
	if (H.knows_recipe_node(node_id))
		to_chat(H, SPAN_NOTICE("You already know <b>[N.name]</b>."))
		return FALSE
	if (!H.knows_research_prereqs(node_id))
		to_chat(H, SPAN_WARNING("You need to understand this chapter's groundwork first."))
		return FALSE
	if (H.too_dark_to_read())
		return FALSE
	// A tutor who knows the chapter, standing beside the student, speeds it up.
	var/mob/living/human/tutor = H.find_tutor(node_id)
	var/time = research_chapter_study_time(H, N, written_in, tutor)
	if (tutor)
		to_chat(tutor, SPAN_NOTICE("You help [H] through the chapter on [N.name]."))
	H.begin_study_message(node_id, time, "the chapter on [N.name]", tutor ? " with [tutor]'s help" : "")
	var/atom/anchor = isturf(source.loc) || source.loc == H ? source : source.loc
	var/atom/start_loc = source.loc
	// A book on a bench must still be there: taking it away ends the study.
	// Stopping early keeps the part already read (study_progress.dm).
	if (!H.timed_study(node_id, time, anchor, permission) || QDELETED(source) || (source.loc != start_loc && source.loc != H) || (!source.holds_research_chapter(node_id) && !is_recollected) || !H.Adjacent(anchor) || H.incapacitated())
		return FALSE
	source.note_research_access()
	// Recollected drafts cap at 75% study progress and never grant verified mastery.
	if (is_recollected)
		H.note_study_progress(node_id, min(0.75, H.study_fraction(node_id)))
		to_chat(H, SPAN_NOTICE("These recollected notes on <b>[N.name]</b> only go so far. Place the book on a research bench to verify and prove the chapter."))
		return FALSE
	if (H.learn_recipe_node(node_id))
		var/study_gain = SCHOLAR_STUDY_GAIN * H.divine_study_gain_m() // divine_domains.dm
		if (tutor && tutor.still_tutoring(H, node_id))
			H.gain_scholarship(node_id, study_gain * SCHOLAR_TUTOR_GAIN_MULT)
			tutor.gain_scholarship(node_id, SCHOLAR_STUDY_GAIN)
			tutor.philosophy_from_tutoring(node_id, H)
			to_chat(tutor, SPAN_NOTICE("[H] has learned [N.name] from you."))
		else
			H.gain_scholarship(node_id, study_gain)
		H.philosophy_from_study(node_id)
		accolade_learned_from(H, source, node_id)
		to_chat(H, SPAN_NOTICE("You have learned <b>[N.name]</b>. [source] can be used again."))
		tutorial_event_for(H, "research")
		return TRUE
	return FALSE

/obj/item/weapon/book/examine(mob/user)
	..()
	if (!map || !map.book_research_enabled())
		return
	var/list/chapters = research_chapter_list()
	if (chapters.len)
		if (ishuman(user))
			for (var/line in chapter_reading_summary(user, chapters))
				to_chat(user, line)
		else
			var/list/names = list()
			for (var/node_id in chapters)
				names += get_research_node(node_id).name
			to_chat(user, "It holds research chapters on: [jointext(names, ", ")].")
	var/list/progress = research_progress_map()
	var/mob/living/human/viewer = ishuman(user) ? user : null
	for (var/node_id in progress)
		var/datum/research_node/N = get_research_node(node_id)
		var/list/entry = progress[node_id]
		var/target_cost = book_research_target(node_id, viewer)
		to_chat(user, "An unfinished chapter on [N.name] ([research_progress_percent(entry[1], target_cost)]%).[bill_status_text(src, node_id)]")

/// Fills data with the book-mode bench state for H's research interface.
/obj/structure/research_bench/proc/book_ui_data(mob/living/human/H, list/data)
	var/obj/item/weapon/book/B = placed_book()
	var/list/books = placed_books()
	var/list/book_rows = list()
	var/any_chapter = FALSE
	var/any_copy = FALSE
	for (var/i = 1, i <= books.len, i++)
		var/list/row = book_row_ui(H, books, i)
		var/list/row_chapters = row["chapters"]
		if (row_chapters.len)
			any_chapter = TRUE
		if (row["copy_missing"])
			any_copy = TRUE
		book_rows += list(row)
	data["books"] = book_rows
	data["book_room"] = books.len < BENCH_MAX_BOOKS
	data["can_swap"] = books.len >= 2
	data["can_copy"] = any_copy
	data["can_study"] = any_chapter
	data["viewer"] = book_viewer_ui(H)
	data["lit"] = research_lit() ? 1 : 0
	data["assigned"] = book_assigned_ui(H)
	var/list/queue_rows = list()
	for (var/qid in queue_list())
		var/datum/research_node/QN = get_research_node(qid)
		if (QN)
			queue_rows += list(list("id" = qid, "name" = QN.name))
	data["queue"] = queue_rows
	var/datum/research_node/AN = assigned_node ? get_research_node(assigned_node) : null
	if (!AN)
		return
	data["assigned_name"] = AN.name
	if (B && B.has_research_chapter(assigned_node))
		data["assigned_done"] = TRUE
		return
	var/ticks = B ? B.research_ticks(assigned_node) : 0
	var/target_cost = book_research_target(assigned_node, H)
	var/text = "Written into the book: [research_progress_percent(ticks, target_cost)]% ([ticks]/[target_cost]). Work only goes on while someone who knows the groundwork stays within [BOOK_RESEARCH_NEAR] tiles and in sight of the bench, with a pencil, pen or writing slate in hand or resting on the bench."
	if (AN.mode == RESEARCH_MODE_PROTOTYPE)
		text += " It also needs [lowertext(copytext(prototype_need_label(AN), 1, 2))][copytext(prototype_need_label(AN), 2)][B && B.research_prototype_installed(assigned_node) ? " (recorded)" : ""]."
	text += bill_status_text(B, assigned_node)
	if (!H.knows_research_prereqs(assigned_node))
		text += " You don't know its groundwork yet."
	if (!H.meets_scholar_requirement(assigned_node))
		text += " [H.scholar_requirement_text(assigned_node)]; you aren't skilled enough yet."
	if (lead_tool_rate(H) <= 0)
		text += " You need a pencil, pen or writing slate in hand, or resting on the bench, to work on it."
	var/discipline = node_discipline(assigned_node)
	var/supply = supply_points(discipline)
	text += " Supplies for [scholar_disciplines[discipline]] ([scholar_supply_text(discipline)]): [supply]/[SCHOLAR_SUPPLY_CAP][supply < 1 ? ", so research runs at half speed" : ""]."
	if (!research_lit())
		text += " It is too dark to research here; bring a candle or lamp."
	if (node_needs_instrument(assigned_node))
		text += " It needs [scholar_instrument_text(discipline)] at the bench[has_research_instrument(assigned_node, H) ? " (present)" : ", which is missing"]."
	var/list/shelved = library_chapters(assigned_node)
	if (shelved.len)
		text += " Library: [shelved.len] related chapter\s shelved nearby, research [round((library_rate(assigned_node) - 1) * 100)]% faster."
	data["assigned_status_text"] = text

/// Prints the book-mode description of the bench to user when it is examined.
/obj/structure/research_bench/proc/book_examine(mob/user)
	to_chat(user, "Anyone can use this bench. Place a book on it and choose a subject; research done here is written into that book. Researchers need a pencil, pen or writing slate in hand, and better tools work faster. Bookcases within 3 tiles holding related chapters speed research up. Research needs light, and supplies for its discipline used on the bench keep it at full speed. From the Imperial Age, a subject needs its discipline's instrument on or next to the bench. Use Harm intent with a wrench to fasten or unfasten it, or with a hammer to dismantle it.")
	var/tier_now = bench_tier()
	var/local_cap = min(MAX_BENCH_TIER, map ? map.ordinal_age : 0)
	to_chat(user, "It is tier [tier_now].")
	var/list/supplies = supply_map()
	var/list/stock = list()
	for (var/discipline in supplies)
		stock += "[scholar_disciplines[discipline]] [supplies[discipline]]/[SCHOLAR_SUPPLY_CAP]"
	to_chat(user, stock.len ? "Bench supplies: [jointext(stock, ", ")]. Unused supplies stay here when you change subjects or books." : "The bench has no supplies. You can stock it before placing a book or choosing a subject.")
	if (tier_now < MAX_BENCH_TIER)
		if (tier_now > local_cap)
			to_chat(user, "That tier is kept from a more advanced age; it stays at this tier until your civilization reaches a later age.")
		else
			to_chat(user, "That is the highest tier the current era allows. Finishing the next era's discovery (such as Bronze Working) raises every bench to the next tier on its own.")
	var/obj/item/weapon/book/B = placed_book()
	if (!B)
		to_chat(user, "There is no book on it.")
		return
	to_chat(user, "[B] lies open on it.")
	var/datum/research_node/N = assigned_node ? get_research_node(assigned_node) : null
	if (N && !B.has_research_chapter(assigned_node))
		var/target_cost = book_research_target(assigned_node, ishuman(user) ? user : null)
		to_chat(user, "It is set to research <b>[N.name]</b> ([research_progress_percent(B.research_ticks(assigned_node), target_cost)]%).")

/obj/structure/research_bench/AltClick(mob/user)
	if (book_mode() && ishuman(user) && placed_book() && in_range(src, user))
		book_take(user)
		return
	return ..()

/// Refreshes any open research interfaces for this bench.
/obj/structure/research_bench/proc/book_refresh_ui()
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)

// ------------------------------------------------------------
// Two books on a bench: copying and studying shelved chapters
// ------------------------------------------------------------

// Copy a chapter from one book on the bench into the other. The scribe
// needs no knowledge of it, only a blank sheet and stamina.
/// Lets H copy a chapter between the two books on the bench. Returns TRUE when a copy was started.
/obj/structure/research_bench/proc/book_copy_chapter(mob/living/human/H)
	var/list/books = placed_books()
	if (books.len < 2)
		to_chat(H, SPAN_WARNING("Place two books on the bench to copy between them."))
		return FALSE
	var/obj/item/weapon/book/A = books[1]
	var/obj/item/weapon/book/B = books[2]
	var/list/choices = list()
	for (var/node_id in A.research_chapter_list())
		if (!B.has_research_chapter(node_id))
			choices["[get_research_node(node_id).name]: [A] to [B]"] = list(A, B, node_id)
	for (var/node_id in B.research_chapter_list())
		if (!A.has_research_chapter(node_id))
			choices["[get_research_node(node_id).name]: [B] to [A]"] = list(B, A, node_id)
	if (!choices.len)
		to_chat(H, SPAN_WARNING("Neither book has a chapter the other lacks."))
		return FALSE
	var/pick = player_input(H, "Which chapter will you copy?", "Copy a chapter", null, "anything", choices, TRUE)
	if (!pick || !(pick in choices))
		return FALSE
	var/list/job = choices[pick]
	return book_copy_job(H, job[1], job[2], job[3])

// One timed copy of node_id from source into dest, both lying on this bench.
/// Runs the timed job for H to copy the chapter node_id from source to dest. Returns TRUE on success.
/obj/structure/research_bench/proc/book_copy_job(mob/living/human/H, obj/item/weapon/book/source, obj/item/weapon/book/dest, node_id)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || !istype(source) || !istype(dest) || source.loc != src || dest.loc != src || !source.has_research_chapter(node_id) || dest.has_research_chapter(node_id))
		return FALSE
	if (source.cipher_refuses(H) || dest.cipher_refuses(H))
		return FALSE
	// Copying out needs a real command of the chapter's language; the copy
	// comes out in the copier's own writing language (book_language.dm).
	if (source.chapter_refuses(H, node_id, LANGUAGE_CONVERSATIONAL))
		return FALSE
	var/obj/item/weapon/pen/pen = H.held_writing_pen()
	if (!pen)
		to_chat(H, SPAN_WARNING("Hold a pencil or pen to copy with."))
		return FALSE
	var/obj/item/weapon/paper/sheet = H.ready_blank_sheet()
	if (!blank_writing_sheet(sheet))
		to_chat(H, SPAN_WARNING("Hold a blank sheet of paper or parchment, loose or in a bundle, to copy onto."))
		return FALSE
	if (H.stats["stamina"][1] < BOOK_WRITE_STAMINA(N.era_tier))
		to_chat(H, SPAN_WARNING("You are too tired to copy a chapter now."))
		return FALSE
	if (dest.page_busy)
		to_chat(H, SPAN_WARNING("Someone is already working on [dest]."))
		return FALSE
	if (H.too_dark_to_read())
		return FALSE
	var/time = scholar_write_time(N.era_tier, pen, H)
	to_chat(H, SPAN_NOTICE("You begin copying the chapter on [N.name] into [dest]. This takes about [round(time / 600, 0.5)] minute\s."))
	dest.page_busy = TRUE
	var/done = do_reading(H, time, src)
	dest.page_busy = FALSE
	if (!done || QDELETED(src) || source.loc != src || dest.loc != src || !writing_sheet_held(H, sheet) || !recipe_held(H, pen))
		return FALSE
	if (!copy_chapter_commit(H, source, dest, node_id, sheet))
		to_chat(H, SPAN_WARNING("You couldn't finish the copy."))
		return FALSE
	to_chat(H, SPAN_NOTICE("You finish copying the chapter on <b>[N.name]</b> into [dest]."))
	accolade_meet_mob(H, "copyist")
	book_refresh_ui()
	return TRUE

/// Commits a chapter copy by spending H's stamina and a blank sheet, then writing node_id into dest. Returns TRUE on success.
/obj/structure/research_bench/proc/copy_chapter_commit(mob/living/human/H, obj/item/weapon/book/source, obj/item/weapon/book/dest, node_id, obj/item/weapon/paper/sheet)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || !source.has_research_chapter(node_id) || dest.has_research_chapter(node_id) || !blank_writing_sheet(sheet))
		return FALSE
	var/cost = BOOK_WRITE_STAMINA(N.era_tier)
	if (H.stats["stamina"][1] < cost)
		return FALSE
	H.stats["stamina"][1] -= cost
	spend_writing_sheet(H, sheet)
	source.note_research_access()
	return dest.add_research_chapter(node_id, FALSE, H)

// Study any chapter from the books on the bench without picking them up.
/// Lets H pick a chapter from the books on the bench to study. Returns TRUE when one was chosen.
/obj/structure/research_bench/proc/book_study_shelf(mob/living/human/H)
	var/list/choices = list()
	for (var/obj/item/weapon/book/B in placed_books())
		for (var/node_id in B.research_chapter_list())
			var/label = get_research_node(node_id).name
			if (!(label in choices))
				choices[label] = list(B, node_id)
	if (!choices.len)
		to_chat(H, SPAN_WARNING("The books on the bench hold no chapters."))
		return FALSE
	var/pick = player_input(H, "Which chapter will you study?", "Study", null, "anything", choices, TRUE)
	if (!pick || !(pick in choices))
		return FALSE
	var/list/job = choices[pick]
	return study_research_source(H, job[1], job[2])
