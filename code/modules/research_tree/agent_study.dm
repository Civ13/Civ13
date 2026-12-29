// What an agent character (docs/agent-control.md) reads of its own research: the subjects open to it and the state of
// the chapter on the bench it works at. Both say what a player reads on the Technology Tree and the bench page;
// tools/agent-control/progress.py picks its next step from them.

#define AGENT_STUDY_CHAPTERS 12 // chapters of a book named in one look

// The subjects the Technology Tree shows H as next: groundwork known, chapter not, and within what a bench of
// this era can take. Earliest era first, so a scholar who takes them in order climbs the tree.
/// Returns the ids of the subjects H could research now, earliest era first.
/proc/agent_open_subjects(mob/living/human/H)
	var/list/open = list()
	var/tier = map ? map.ordinal_age : 0 // every bench works at its land's era (bench_tier())
	for (var/era in 0 to tier + 1)
		for (var/node_id in research_nodes)
			var/datum/research_node/N = research_nodes[node_id]
			if (N.era_tier != era || N.min_bench_tier > tier || N.mode == RESEARCH_MODE_BOOK || research_node_dormant(N))
				continue
			if (!H.knows_recipe_node(node_id) && H.knows_research_prereqs(node_id))
				open += node_id
	return open

// Finishing one of these does more than teach its writer: the whole land enters a new era (book_research_node_finished()).
/// Returns the ids of the given subjects that open a later era than this land's.
/proc/agent_advancing_subjects(list/subjects)
	var/list/advancing = list()
	for (var/node_id in subjects)
		var/datum/research_node/N = research_nodes[node_id]
		if (N && N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier > (map ? map.ordinal_age : 0))
			advancing += node_id
	return advancing

// What the bench's own page tells its reader about the chapter being written, in a few fields: the page itself
// is longer than one part of a screen.
/// Returns the state of the chapter bench B is set to, as H can work on it.
/proc/agent_study_row(obj/structure/research_bench/B, mob/living/human/H)
	if (!istype(B) || !istype(H))
		return null
	var/obj/item/weapon/book/book = B.placed_book()
	var/node_id = B.assigned_node
	var/datum/research_node/N = get_research_node(node_id)
	var/obj/item/tool = B.resting_tool() // with one the chapter goes on while its writer works within sight of the bench
	var/list/books = B.placed_books()
	var/list/out = list("book" = book ? "[book.name]" : null, "books" = books.len, "subject" = node_id, "writing_tool" = tool ? "[tool.name]" : "",
		"lit" = B.research_lit() ? 1 : 0)
	// The finished chapters H can learn from the books on the bench by reading, each after its groundwork, and those the research book holds in
	// a language or cipher H can't follow: neither can be researched into that book again (book_can_assign_node()).
	var/list/readable = list()
	for (var/obj/item/weapon/book/shelved in books)
		readable |= shelved.chapters_to_study(H)
	out["readable"] = readable.Copy(1, min(readable.len, AGENT_STUDY_CHAPTERS) + 1)
	var/list/barred = list()
	for (var/chapter in book?.research_chapter_list())
		if (!(chapter in readable) && barred.len < AGENT_STUDY_CHAPTERS && chapter_reader_state(H, chapter) == "study")
			barred += chapter
	out["barred"] = barred
	if (!book || !N || book.has_research_chapter(node_id))
		return out
	var/list/task = research_task_for_node(node_id)
	out["points"] = book.research_ticks(node_id)
	out["target"] = milestone_dp_target(node_id, H)
	var/list/tried = islist(H.exp_pillar_b_dp) ? H.exp_pillar_b_dp : list()
	out["trials_left"] = max(0, (task ? task["pillar_b_cap"] : 0) - (tried[node_id] || 0))
	out["trial_odds"] = research_trial_odds(H, B, node_id)
	var/list/made = book.prototype_progress(node_id)
	out["prototypes_left"] = max(0, made[2] - made[1])
	out["prototype_points"] = subject_prototype_points(N)
	// What an era's own subject wants besides study: a working machine watched, or a finished prototype, and its bill.
	if (N.mode == RESEARCH_MODE_PROTOTYPE && !book.research_prototype_installed(node_id))
		if (node_needs_demonstration(node_id))
			out["demonstration"] = demonstration_text(node_id)
		else if (N.prototype_type && !capstone_bill_replaces_prototype(node_id))
			out["needs_prototype"] = "[N.prototype_type]"
	var/list/owed = book.bill_left(node_id, H)
	if (owed.len)
		var/list/bill = list()
		for (var/key in owed)
			bill["[bill_materials()[key][2]]"] = owed[key]
		out["bill"] = bill
	// From the Imperial Age on the bench writes nothing by itself without the subject's instrument on or beside it, or in H's hand
	// (book_analysis_tick()): the kinds of thing that would do.
	if (!B.has_research_instrument(node_id, H))
		var/list/wanted = list()
		for (var/kind in scholar_instrument_types(node_discipline(node_id)))
			wanted += "[kind]"
		out["instrument"] = wanted
	// Work done elsewhere that the Log Findings button would write in now.
	if (task && out["points"] < min(task["pillar_a_cap"], out["target"]))
		for (var/event in H.field_findings)
			if (event in task["events"])
				out["findings"] = 1
				break
	var/list/seen = list()
	var/list/inspected = islist(H.contact_nodes) ? H.contact_nodes[node_id] : null
	for (var/kind in inspected)
		if (findtext(kind, "inspect:") == 1)
			seen += copytext(kind, 9)
	out["inspected"] = seen
	for (var/obj/O in range(4, B))
		if (O != B && !QDELETED(O) && !storey_out_of_reach(B, O) && research_inspectable(H, O, node_id))
			out["inspect"] = "[O.name]"
			break
	return out

#undef AGENT_STUDY_CHAPTERS
