// Research bench and book window data and one-click actions, on production
// source. Client presence, light, physiology and action waits are isolated.
var/interface_failures = 0
var/interface_wait_result = TRUE
var/interface_wait_count = 0
var/interface_dark_after = 0 // the reader's light goes out once this many waits have passed
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf
	visibility = 0
/world/OpenPort(port)
	return port == "none" ? ..() : FALSE
/obj/map_metadata/interface_fixture
	recipe_books = TRUE
	book_research = TRUE
/obj/map_metadata/interface_fixture/New()
	return
/mob/living/human/interface_fixture/New()
	initialize_recipe_knowledge()
/mob/living/human/interface_fixture/incapacitated()
	return stat != CONSCIOUS
/mob/living/human/interface_fixture/restrained()
	return FALSE
/mob/living/human/interface_fixture/research_presence()
	return TRUE
/mob/living/human/interface_fixture
	var/fixture_dark = FALSE
/mob/living/human/interface_fixture/reading_light_problem()
	return fixture_dark ? "It's too dark to read or write here." : null
/mob/living/human/interface_fixture/remove_from_mob(obj/O)
	if(l_hand == O) l_hand = null
	if(r_hand == O) r_hand = null
	O.loc = get_turf(src)
	return TRUE
/mob/living/human/interface_fixture/put_in_hands(obj/item/I)
	I.loc = src
	if(!l_hand) l_hand = I
	else if(!r_hand) r_hand = I
	return TRUE
/mob/living/human/interface_fixture/update_icons()
	return
/mob/living/human/interface_fixture/proc/hold(obj/item/I)
	if(l_hand == I || r_hand == I) return
	put_in_hands(I)
/mob/living/human/interface_fixture/proc/empty_hands()
	for(var/obj/item/I in list(l_hand, r_hand))
		remove_from_mob(I)
/obj/structure/research_bench/interface_fixture
	var/fixture_lit = TRUE
/obj/structure/research_bench/interface_fixture/research_lit()
	return fixture_lit
/proc/interface_wait(mob/living/human/H, delay, atom/target)
	interface_wait_count++
	if(interface_dark_after && interface_wait_count >= interface_dark_after && istype(H, /mob/living/human/interface_fixture))
		var/mob/living/human/interface_fixture/F = H
		F.fixture_dark = TRUE
	return interface_wait_result
/proc/interface_check(condition, label)
	if(!condition) interface_failures++
	world.log << "[condition ? "PASS" : "FAIL:"] [label]"
/proc/interface_node(list/data, node_id)
	for(var/list/tree in data["trees"])
		for(var/list/layer in tree["layers"])
			for(var/list/node in layer["nodes"])
				if(node["id"] == node_id) return node
	return null
/proc/interface_row(list/rows, node_id)
	for(var/list/row in rows)
		if(row["id"] == node_id) return row
	return null
/proc/interface_check_named(list/rows, fragment)
	for(var/list/row in rows)
		if(findtext(row["label"], fragment)) return row
	return null
/world/Error(exception/e)
	interface_failures++
	world.log << "runtime error: [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	generate_gameid()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/interface_fixture(locate(1,1,1))
	map.persistence = TRUE
	map.ordinal_age = 0
	build_research_tree()
	try
		// A root anyone can research on a new bench, something built on it, and
		// something that needs a better bench.
		var/root = null
		var/child = null
		var/far = null
		for(var/node_id in research_nodes)
			var/datum/research_node/N = research_nodes[node_id]
			if(!root && !N.prereqs.len && N.min_bench_tier == 0 && N.mode == RESEARCH_MODE_ANALYSIS && !node_scholar_requirement(node_id))
				root = node_id
		for(var/node_id in research_nodes)
			var/datum/research_node/N = research_nodes[node_id]
			if(!child && N.prereqs.len == 1 && N.prereqs[1] == root && N.min_bench_tier == 0 && N.mode == RESEARCH_MODE_ANALYSIS)
				child = node_id
			if(!far && N.min_bench_tier >= 2 && N.mode == RESEARCH_MODE_ANALYSIS)
				far = node_id
		interface_check(root && child && far && root != child, "the tree has a root, a follow-up and a high-tier subject ([root], [child], [far])")
		var/datum/research_node/CN = get_research_node(child)

		var/mob/living/human/interface_fixture/H = new(locate(3,2,1))
		H.real_name = "Mira"
		H.name = "Mira"
		var/obj/structure/research_bench/interface_fixture/bench = new(locate(3,3,1))
		var/obj/item/weapon/pen/pencil/pencil = new(H)
		var/obj/item/weapon/book/journal = new(H)
		journal.name = "journal"
		var/obj/item/weapon/book/copybook = new(H)
		copybook.name = "copybook"

		// --- An empty bench ---
		var/list/data = bench.bench_ui_data(H)
		interface_check(data && data["book_mode"] && length(json_encode(data)) > 1000, "bench data is produced and encodes")
		var/list/node = interface_node(data, root)
		interface_check(node && node["state"] == "ready" && node["state_label"] == "Can be researched" && !node["assignable"], "a root reads as researchable, but nothing can be assigned without a book")
		node = interface_node(data, child)
		var/list/ground = node["groundwork"]
		interface_check(node["state"] == "locked" && ground.len == 1 && ground[1]["id"] == root && !ground[1]["known"], "a follow-up is locked and names the groundwork the viewer lacks")
		node = interface_node(data, far)
		interface_check(interface_check_named(node["research_needs"], "Bench tier") && !interface_check_named(node["research_needs"], "Bench tier")["ok"], "a high-tier subject lists the bench tier as not met")
		var/list/viewer = data["viewer"]
		interface_check(isnull(viewer["tool"]) && viewer["sheets"] == 0, "the viewer holds no tool or sheets yet")

		// --- Research with progress, pace and checklist ---
		H.hold(journal)
		bench.book_place(journal, H)
		interface_check(journal.loc == bench, "the journal is on the bench")
		bench.book_try_assign_node(H, root)
		interface_check(bench.assigned_node == root, "the root subject is assigned")
		var/list/assigned = bench.book_assigned_ui(H)
		interface_check(assigned["id"] == root && !assigned["working"] && isnull(assigned["eta_minutes"]) && interface_check_named(assigned["checks"], "writing slate") && !interface_check_named(assigned["checks"], "writing slate")["ok"], "with no tool in hand nobody is working, and the checklist says why")
		H.hold(pencil)
		bench.book_analysis_tick()
		assigned = bench.book_assigned_ui(H)
		interface_check(assigned["working"] && assigned["ticks"] > 0 && assigned["eta_minutes"] > 0 && assigned["pace"] == 0.5 && interface_check_named(assigned["checks"], "You are working on it"), "with a pencil the work goes on at half pace without supplies, with time left shown")
		// --- A slow scheduler pass still credits the time that passed ---
		bench.last_analysis_time = 1000
		interface_check(bench.analysis_elapsed_scale(1300) == 3 && bench.last_analysis_time == 1300, "a bench visited 30 seconds after the last visit is credited three intervals")
		interface_check(bench.analysis_elapsed_scale(1350) == 1, "a visit is never credited less than one interval")
		interface_check(bench.analysis_elapsed_scale(100000) == RESEARCH_TICK_MAX_CATCHUP, "a stalled scheduler pays out at most a minute")
		var/ticks_before = assigned["ticks"]
		bench.analysis_scale = 3
		bench.book_analysis_tick()
		bench.analysis_scale = 1
		assigned = bench.book_assigned_ui(H)
		interface_check(abs(assigned["ticks"] - ticks_before - 3) < 0.01, "three intervals of book-mode work write three ticks' worth ([assigned["ticks"] - ticks_before])")
		var/discipline = node_discipline(root)
		var/list/supplies = list()
		supplies[discipline] = 2
		bench.set_supply_map(supplies)
		interface_check(bench.use_research_supply(root, 3) == 1 && bench.supply_points(discipline) == 2, "book-mode research skips the supply penalty and keeps stored supplies")
		map.book_research = FALSE
		interface_check(abs(bench.use_research_supply(root, 3) - (2.5 / 3)) < 0.01 && !bench.supply_points(discipline), "catch-up work uses one supply point per interval and runs unsupplied once they run out")
		map.book_research = TRUE
		bench.fixture_lit = FALSE
		assigned = bench.book_assigned_ui(H)
		interface_check(!assigned["working"] && !interface_check_named(assigned["checks"], "Light")["ok"], "a dark bench is reported as not working")
		bench.fixture_lit = TRUE
		data = bench.bench_ui_data(H)
		node = interface_node(data, root)
		interface_check(node["state"] == "progress" && findtext(node["state_label"], " points written") && node["points_needed"] == chapter_points_needed(root) && data["books"][1]["unfinished"][1]["id"] == root, "the subject shows as in progress on the tree and in the book")
		interface_check(data["viewer"]["tool"] == pencil.name && data["assigned"]["id"] == root, "the viewer's tool and the current subject are in the data")

		// --- Finished chapter: study with one click ---
		journal.add_research_work(root, chapter_points_needed(root))
		interface_check(journal.has_research_chapter(root), "the chapter is finished")
		data = bench.bench_ui_data(H)
		node = interface_node(data, root)
		interface_check(node["state"] == "study" && node["can_study"] && node["holder"] == 1 && node["study_minutes"] > 0 && !node["can_copy"], "the finished chapter is ready to study from the bench")
		interface_check(data["assigned"]["done"] && data["assigned"]["can_study"], "the finished subject offers studying")
		node = interface_node(data, child)
		var/list/expects = expected_competence_for(child, H) ? node["research_needs"][1] : null
		interface_check(!expects || (expects["note"] && findtext(expects["label"], "(you have 0)") && findtext(expects["label"], "lower experiment odds")), "a subject past the scholar's level notes the level expected, the level held and the odds")
		var/list/far_expects = interface_check_named(interface_node(data, far)["research_needs"], "Expects")
		interface_check(far_expects && far_expects["note"] && findtext(far_expects["label"], "15% lower"), "a later subject expects scholarship without requiring it")
		H.scholarship = list("engineering" = 30, "mathematics" = 30, "natural_science" = 30, "agriculture" = 30, "medicine" = 30, "military" = 30)
		interface_wait_result = FALSE
		interface_check(!bench.book_study_node(H, root) && !H.knows_recipe_node(root), "an interrupted study teaches nothing")
		interface_wait_result = TRUE
		H.fixture_dark = TRUE
		var/waits_before = interface_wait_count
		interface_check(!bench.book_study_node(H, root) && !H.knows_recipe_node(root) && interface_wait_count == waits_before, "studying can't start in the dark")
		H.fixture_dark = FALSE
		interface_dark_after = interface_wait_count + 3
		interface_check(!bench.book_study_node(H, root) && !H.knows_recipe_node(root) && interface_wait_count == interface_dark_after, "studying stops when the reader's light goes out")
		interface_dark_after = 0
		H.fixture_dark = FALSE
		interface_check(bench.book_study_node(H, root) && H.knows_recipe_node(root), "studying from the bench teaches the chapter")
		interface_check(!bench.book_study_node(H, child), "a chapter no book holds can't be studied")
		data = bench.bench_ui_data(H)
		interface_check(interface_node(data, root)["state"] == "known" && interface_node(data, child)["state"] == "ready" && interface_node(data, child)["groundwork"][1]["known"], "the chapter is known and its follow-up opens")
		var/list/tree = tech_tree_view.tree_data(H)
		interface_check(tree && tree["tech_tree"] && interface_node(tree, root)["state"] == "known" && interface_node(tree, child)["state"] == "ready" && interface_node(tree, child)["groundwork"][1]["known"] && interface_node(tree, far)["state"] != "known", "the tech tree marks only the character's own knowledge")

		// --- Experiments and findings need light and groundwork ---
		bench.book_try_assign_node(H, child)
		H.known_recipe_nodes -= root
		waits_before = interface_wait_count
		interface_check(!bench.run_experimental_trial(H) && interface_wait_count == waits_before, "an experiment can't start without the groundwork")
		H.known_recipe_nodes += root
		H.scholarship = list()
		H.field_findings = list()
		for(var/event in research_task_for_node(child)["events"])
			H.field_findings[event] = 1
		var/findings = H.field_findings.len
		bench.fixture_lit = FALSE
		interface_check(!bench.run_experimental_trial(H) && interface_wait_count == waits_before, "an experiment can't start at a dark bench")
		interface_check(!bench.inspect_nearby_structure(H) && interface_wait_count == waits_before, "nor can an inspection")
		interface_check(!bench.log_findings_to_bench(H) && H.field_findings.len == findings && !journal.research_ticks(child), "findings stay unlogged in the dark")
		bench.fixture_lit = TRUE
		interface_check(bench.run_experimental_trial(H) && journal.research_ticks(child) > 0, "in the light an untrained scholar earns points")
		interface_check(!findings || bench.log_findings_to_bench(H), "and logs findings")
		H.scholarship = list()
		var/untrained = research_trial_odds(H, bench, child)
		var/child_discipline = node_discipline(child)
		var/child_skill = null
		for(var/statname in skill_mastery_disciplines)
			if(skill_mastery_disciplines[statname] == child_discipline)
				child_skill = statname
				break
		var/old_skill = H.stats[child_skill][1]
		H.stats[child_skill][1] = 150
		interface_check(H.effective_competence_for(child) == 10 && research_trial_odds(H, bench, child) == untrained + 10, "a body skill of 150 counts as 10 levels toward an experiment")
		H.stats[child_skill][1] = 250
		interface_check(H.effective_competence_for(child) == 30, "and a mastered one as 30")
		H.stats[child_skill][1] = old_skill
		var/trial_key = trial_record_key(H, child)
		note_experimental_craft(H, journal, child, trial_key, FALSE)
		interface_check(trial_record_key(H, child) == trial_key && H.scholar_lessons["fail:[trial_key]"] >= 1 && research_trial_odds(H, bench, child, trial_key) - research_trial_odds(H, bench, child) == 10 * H.scholar_lessons["fail:[trial_key]"], "a failed experiment raises the odds of the next try by 10")
		var/list/kept_lessons = clean_scholar_lessons(json_decode(json_encode(H.scholar_lessons)))
		interface_check(kept_lessons["fail:[trial_key]"] == H.scholar_lessons["fail:[trial_key]"], "and the lesson survives a save")
		H.field_findings = null
		var/list/child_progress = journal.research_progress_map()
		child_progress -= child
		journal.set_research_progress_map(child_progress)
		H.scholarship = list("engineering" = 30, "mathematics" = 30, "natural_science" = 30, "agriculture" = 30, "medicine" = 30, "military" = 30)
		bench.book_stop_research(H)

		// --- Queue ---
		bench.book_queue_node(H, far)
		bench.book_queue_node(H, child)
		interface_check(bench.assigned_node == child && bench.queue_list().len == 1 && bench.queue_list()[1] == far, "the queue starts the first subject this bench can work on and keeps the rest waiting")
		bench.book_queue_node(H, far)
		bench.book_queue_node(H, child)
		interface_check(bench.queue_list().len == 1, "a subject can't be queued twice or while it is being researched")
		data = bench.bench_ui_data(H)
		interface_check(interface_node(data, far)["queue_pos"] == 1 && !interface_node(data, far)["queueable"] && data["queue"][1]["id"] == far, "the queue position is shown on the subject")
		bench.book_unqueue_node(H, far)
		interface_check(!bench.queue_list().len, "a subject can be taken off the queue")
		bench.book_stop_research(H)
		interface_check(isnull(bench.assigned_node), "research can be stopped")
		for(var/node_id in research_nodes)
			bench.book_queue_node(H, node_id)
		interface_check(bench.queue_list().len <= 12, "the queue is capped")
		bench.set_queue(null)
		bench.book_stop_research(H)
		bench.book_queue_node(H, root)
		interface_check(!bench.queue_list().len && isnull(bench.assigned_node), "a chapter the research book already holds is not queued")

		// --- Two books: copy one chapter, then all ---
		H.empty_hands()
		H.hold(copybook)
		bench.book_place(copybook, H)
		H.hold(pencil)
		data = bench.bench_ui_data(H)
		node = interface_node(data, root)
		interface_check(node["can_copy"] && node["can_write"] && data["books"][1]["copy_missing"] == 1 && data["books"][1]["chapters"][1]["can_copy"] && data["books"][1]["other_name"] == "copybook" && data["can_copy"], "with two books the chapter can be copied or written")
		interface_check(!bench.book_copy_node(H, root) && !copybook.has_research_chapter(root), "copying needs a blank sheet")
		var/obj/item/weapon/paper/sheet = new(H)
		interface_check(H.blank_sheet_count() == 1 && H.ready_blank_sheet() == sheet && H.r_hand == sheet, "a blank sheet carried on the scholar comes to their free hand")
		var/stamina = H.stats["stamina"][1]
		interface_wait_result = FALSE
		interface_check(!bench.book_copy_node(H, root) && sheet.loc == H && !copybook.page_busy, "an interrupted copy costs nothing and frees the book")
		interface_wait_result = TRUE
		H.fixture_dark = TRUE
		interface_check(!bench.book_copy_node(H, root) && sheet.loc == H && !copybook.page_busy && !copybook.has_research_chapter(root), "copying can't be done in the dark")
		H.fixture_dark = FALSE
		interface_check(bench.book_copy_node(H, root) && copybook.has_research_chapter(root) && H.stats["stamina"][1] < stamina && (!sheet || sheet.gcDestroyed || !sheet.loc), "one click copies the chapter for a sheet and stamina")
		interface_check(!bench.book_copy_node(H, root), "a chapter both books hold can't be copied again")
		var/list/extra = list()
		for(var/node_id in research_nodes)
			if(extra.len < 3 && node_id != root && get_research_node(node_id).era_tier == 0)
				extra += node_id
				journal.add_research_chapter(node_id)
		H.stats["stamina"][1] = 100
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		interface_check(bench.book_copy_all(H, 1) == 2 && H.blank_sheet_count() == 0, "copy all goes on until the sheets run out")
		new /obj/item/weapon/paper(H)
		H.stats["stamina"][1] = 100
		interface_check(bench.book_copy_all(H, 1) == 1 && length(copybook.research_chapter_list()) == 4, "copy all finishes once more sheets are brought")
		interface_check(bench.book_copy_all(H, 1) == 0 && bench.book_copy_all(H, 3) == 0, "copy all does nothing when nothing is missing or the book is wrong")

		// --- Writing from memory at the bench ---
		interface_check(!bench.book_write_node(H, child), "an unknown chapter can't be written")
		interface_check(!bench.book_write_node(H, root), "a chapter both books hold is not written again")
		bench.book_take(H, 2)
		H.empty_hands()
		var/obj/item/weapon/book/blank = new(H)
		blank.name = "blank book"
		H.hold(blank)
		bench.book_place(blank, H)
		H.hold(pencil)
		new /obj/item/weapon/paper(H)
		H.stats["stamina"][1] = 100
		interface_check(bench.book_write_node(H, root) && blank.has_research_chapter(root) && H.blank_sheet_count() == 0, "one click writes a known chapter into the book that lacks it")

		// --- The book window ---
		bench.book_take(H, 2)
		H.empty_hands()
		blank.loc = get_turf(H)
		blank.add_research_work(child, 10)
		H.learn_recipe_node(extra[1])
		var/list/window = blank.research_book_ui_data(H)
		interface_check(length(json_encode(window)) > 100 && window["name"] == "blank book" && !window["held"], "book window data is produced and encodes")
		var/list/chapter = interface_row(window["chapters"], root)
		// Only a studyable chapter carries a study estimate, so a known one is
		// checked for what it teaches, not for a time it no longer needs.
		// A known chapter carries no study estimate, and a subject may unlock no
		// craftable recipes of its own, so the row is checked for being known.
		interface_check(chapter && chapter["state"] == "known" && islist(chapter["recipe_names"]) && !!chapter["discipline"], "the window lists a chapter the scholar knows")
		var/list/unfinished = interface_row(window["unfinished"], child)
		interface_check(unfinished && unfinished["ticks"] == 10 && unfinished["cost"] == chapter_points_needed(child) && unfinished["percent"] == chapter_percent(10, chapter_points_needed(child)), "the window lists unfinished research with its progress")
		interface_check(chapter_percent(97, 100) == 97 && chapter_percent(97, 65) == 100 && chapter_percent(0, 0) == 0 && chapter_points_text(97, 100) == "97 of 100", "a draft is measured against its points and never reads past the whole chapter")
		var/list/writable = interface_row(window["writable"], extra[1])
		interface_check(writable && writable["write_minutes"] > 0 && writable["stamina"] > 0 && !interface_row(window["writable"], root), "the window offers known chapters the book lacks for writing")
		H.hold(pencil)
		new /obj/item/weapon/paper(H)
		interface_check(blank.write_research_chapter(H, pencil, extra[1]) && blank.has_research_chapter(extra[1]), "a chosen chapter is written without the menu")
		interface_check(!blank.write_research_chapter(H, pencil, child), "a chosen chapter the writer doesn't know is refused")
		var/mob/living/human/interface_fixture/novice = new(locate(4,2,1))
		window = journal.research_book_ui_data(novice)
		interface_check(interface_row(window["chapters"], root)["state"] == "study" && !length(window["writable"]), "a newcomer sees a root chapter as ready to study and has nothing to write")
		copybook.add_research_chapter(child)
		window = copybook.research_book_ui_data(novice)
		chapter = interface_row(window["chapters"], child)
		interface_check(chapter["state"] == "locked" && !chapter["groundwork"][1]["known"], "a newcomer sees a follow-up chapter as needing groundwork")

		// Stone Age sheets: papyrus and parchment are both blank writing sheets.
		var/fixture_age = map.ordinal_age
		map.ordinal_age = 0
		var/obj/item/weapon/paper/papyrus = new(locate(4,4,1))
		var/obj/item/weapon/paper/parchment/hide = new(locate(4,4,1))
		interface_check(papyrus.name == "papyrus" && hide.name == "parchment", "a Stone Age sheet is papyrus and parchment keeps its name ([papyrus.name], [hide.name])")
		interface_check(blank_writing_sheet(papyrus) && blank_writing_sheet(hide), "papyrus and parchment are blank writing sheets")
		interface_check(recipe_blank_paper(papyrus) && recipe_blank_paper(hide), "papyrus and parchment can be copied into recipe manuals")
		interface_check(scholar_supply_value(papyrus, "mathematics") > 0 && scholar_supply_value(hide, "mathematics") > 0, "papyrus and parchment feed mathematics research")
		qdel(papyrus)
		qdel(hide)

		// Blank sheets usually come clipped in a bundle.
		var/obj/structure/research_bench/interface_fixture/desk = new(locate(5,5,1))
		var/mob/living/human/interface_fixture/supply_tester = new(locate(5,4,1))
		var/obj/item/stack/material/woodplank/stock_planks = new(locate(5,4,1))
		stock_planks.amount = 3
		desk.attackby(stock_planks, supply_tester)
		interface_check(desk.supply_points("engineering") == 6 && QDELETED(stock_planks) && !desk.placed_book() && !desk.assigned_node, "an idle bench takes supplies before a book or subject is chosen")
		var/obj/item/weapon/paper_bundle/clip = new(locate(5,4,1))
		for(var/i = 1, i <= 3, i++)
			var/obj/item/weapon/paper/S = new(clip)
			clip.pages += S
		var/obj/item/weapon/paper/written = new(clip)
		written.info = "a note"
		clip.pages += written
		interface_check(bundle_blank_sheets(clip).len == 3, "a bundle's blank sheets are found and written ones are not")
		desk.attackby(clip, supply_tester)
		interface_check(desk.supply_points("mathematics") == 15, "an idle bench preloads mathematics from a bundle ([desk.supply_points("mathematics")])")
		interface_check(QDELETED(clip) && written.loc == locate(5,4,1), "the written sheet is left when the bundle runs out of blanks")
		var/obj/item/weapon/book/first_stock_book = new(supply_tester)
		var/obj/item/weapon/book/second_stock_book = new(supply_tester)
		desk.book_place(first_stock_book, supply_tester)
		desk.book_place(second_stock_book, supply_tester)
		map.book_research = FALSE
		desk.book_try_assign_node(supply_tester, "early_economy")
		interface_check(desk.assigned_node == "early_economy" && desk.use_research_supply(desk.assigned_node, 3) == 1 && desk.supply_points("engineering") == 6, "mathematics draws only from its own stock")
		desk.book_try_assign_node(supply_tester, "iron_tools")
		interface_check(desk.assigned_node == "iron_tools" && desk.use_research_supply(desk.assigned_node) == 1 && desk.supply_points("engineering") == 5 && desk.supply_points("mathematics") == 12, "changing disciplines preserves unused supplies")
		desk.book_try_assign_node(supply_tester, "basic_tools")
		interface_check(desk.assigned_node == "basic_tools" && desk.use_research_supply(desk.assigned_node) == 1 && desk.supply_points("engineering") == 4, "subjects in the same discipline use the same stock")
		desk.book_try_assign_node(supply_tester, "early_economy")
		interface_check(desk.assigned_node == "early_economy" && desk.use_research_supply(desk.assigned_node) == 1 && desk.supply_points("mathematics") == 11, "switching back uses the original reserves")
		map.book_research = TRUE
		var/saved_stock = desk.research_supplies
		desk.book_swap(supply_tester)
		interface_check(desk.placed_book() == second_stock_book && desk.research_supplies == saved_stock, "swapping the research book leaves the bench's stock intact")
		desk.book_take(supply_tester, 1)
		interface_check(desk.placed_book() == first_stock_book && desk.research_supplies == saved_stock, "taking the research book preserves stock on the bench")
		interface_check("research_supplies" in desk.get_saved_vars(), "the bench's supply ledger is included in its saveable fields")
		desk.research_supplies = "engineering=[SCHOLAR_SUPPLY_CAP - 3]"
		var/obj/item/stack/material/woodplank/overflow_planks = new(locate(5,4,1))
		overflow_planks.amount = 3
		desk.assigned_node = null
		desk.attackby(overflow_planks, supply_tester)
		interface_check(overflow_planks.amount == 2 && desk.supply_points("engineering") == SCHOLAR_SUPPLY_CAP - 1, "loading a near-full shelf leaves excess units in the original stack")
		desk.attackby(overflow_planks, supply_tester)
		interface_check(overflow_planks.amount == 2, "the bench does not destroy a unit it cannot fully store")
		desk.research_supplies += ";mathematics=[SCHOLAR_SUPPLY_CAP - 3]"
		var/obj/item/weapon/paper_bundle/excess_clip = new(locate(5,4,1))
		var/obj/item/weapon/paper/extra_sheet = new(excess_clip)
		excess_clip.pages += extra_sheet
		desk.attackby(excess_clip, supply_tester)
		interface_check(!QDELETED(extra_sheet) && extra_sheet.loc == excess_clip && desk.supply_points("mathematics") == SCHOLAR_SUPPLY_CAP - 3, "preloading never destroys a sheet that does not fit")
		var/obj/structure/printingpress/press = new(locate(6,6,1))
		var/obj/item/weapon/paper_bundle/stack = new(locate(6,5,1))
		for(var/i = 1, i <= 2, i++)
			var/obj/item/weapon/paper/S = new(stack)
			stack.pages += S
		interface_check(press.load_paper_bundle(stack, H) && press.printing_sheets == 2 && QDELETED(stack), "a printing press loads a bundle's blank sheets")
		H.empty_hands()
		var/obj/item/weapon/paper_bundle/held = new(H)
		for(var/i = 1, i <= 3, i++)
			var/obj/item/weapon/paper/S = new(held)
			held.pages += S
		H.hold(held)
		interface_check(H.blank_sheet_count() >= 3, "blank sheets in a held bundle are counted")
		var/obj/item/weapon/paper/taken = H.ready_blank_sheet()
		interface_check(blank_writing_sheet(taken) && recipe_held(H, taken) && held.pages.len == 2, "a writer with a free hand takes a sheet off a held bundle")
		H.empty_hands()
		// Pen in one hand, bundle in the other: the chapter goes on the top sheet.
		var/obj/item/weapon/paper_bundle/writing_stack = new(H)
		for(var/i = 1, i <= 3, i++)
			var/obj/item/weapon/paper/S = new(writing_stack)
			writing_stack.pages += S
		H.hold(pencil)
		H.hold(writing_stack)
		var/obj/item/weapon/paper/clipped = H.ready_blank_sheet()
		interface_check(clipped?.loc == writing_stack && writing_sheet_held(H, clipped) && !blank.research_book_write_hands_problem(H), "a pen and a held paper bundle are ready to write")
		H.stats["stamina"][1] = 100
		H.learn_recipe_node(extra[2])
		interface_check(blank.write_research_chapter(H, pencil, extra[2]) && blank.has_research_chapter(extra[2]) && writing_stack.pages.len == 2 && QDELETED(clipped), "a chapter is written on a sheet straight off a held bundle")
		H.empty_hands()
		map.ordinal_age = fixture_age

		// --- Write all: chapter after chapter until the sheets or stamina run out ---
		map.ordinal_age = 0
		var/list/known_now = list()
		for(var/node_id in H.known_research_ids())
			known_now += node_id
		var/obj/item/weapon/book/queuebook = new(H)
		queuebook.name = "queuebook"
		bench.book_place(queuebook, H)
		interface_check(known_now.len > 2 && queuebook.chapters_to_write(H).len == known_now.len && !queuebook.write_all_research_chapters(H, pencil), "write all without a pen writes nothing")
		// A run already under way cannot be started a second time from the window.
		H.hold(pencil)
		queuebook.writing_all = TRUE
		interface_check(queuebook.write_all_research_chapters(H, pencil, queuebook) == 0 && queuebook.chapters_to_write(H).len == known_now.len && !queuebook.research_chapter_list().len, "a run under way refuses a second one")
		queuebook.writing_all = FALSE
		var/list/all_window = queuebook.research_book_ui_data(H)
		var/list/all = all_window["write_all"]
		interface_check(all && all["count"] == known_now.len && all["count"] == length(all_window["writable"]) && all["minutes"] > 0 && all["stamina"] > 0, "the window offers to write every chapter the book lacks ([all ? all["count"] : 0])")
		H.stats["stamina"][1] = 300
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		var/got = queuebook.write_all_research_chapters(H, pencil, queuebook)
		interface_check(got == 2 && queuebook.research_chapter_list().len == 2 && !H.blank_sheet_count() && !queuebook.writing_all, "write all goes on until the sheets run out")
		interface_check(queuebook.chapters_to_write(H).len == known_now.len - 2, "write all leaves the chapters it could not reach ([queuebook.chapters_to_write(H).len] left)")
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		H.stats["stamina"][1] = 300
		interface_check(queuebook.write_all_research_chapters(H, pencil, queuebook) == known_now.len - 2 && queuebook.chapters_to_write(H).len == 0, "bringing more sheets finishes the rest of the book")

		// A tired scholar writes what they can afford and keeps the rest for later.
		for(var/obj/item/weapon/book/old in bench.placed_books())
			old.forceMove(locate(1,1,1))
		var/obj/item/weapon/book/tiredbook = new(H)
		bench.book_place(tiredbook, H)
		H.hold(pencil)
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		H.stats["stamina"][1] = BOOK_WRITE_STAMINA(0) + 1
		interface_check(tiredbook.chapters_to_write(H).len == known_now.len && tiredbook.write_all_research_chapters(H, pencil, tiredbook) == 1 && tiredbook.chapters_to_write(H).len == known_now.len - 1, "a near-tired scholar writes one chapter and stops, keeping the rest for later")

		// A chapter stopped part-way ends the run with nothing written or spent.
		for(var/obj/item/weapon/book/old in bench.placed_books())
			old.forceMove(locate(1,1,1))
		var/obj/item/weapon/book/halfbook = new(H)
		bench.book_place(halfbook, H)
		H.hold(pencil)
		H.stats["stamina"][1] = 300
		var/sheets_before = H.blank_sheet_count()
		interface_wait_result = FALSE
		interface_check(halfbook.write_all_research_chapters(H, pencil, halfbook) == 0 && !halfbook.research_chapter_list().len && H.blank_sheet_count() == sheets_before, "an interrupted chapter ends the run with nothing written or spent")
		interface_wait_result = TRUE

		// Leaving the bench between chapters stops the run where it stands.
		H.stats["stamina"][1] = 300
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		H.forceMove(locate(7,7,1))
		interface_check(halfbook.write_all_research_chapters(H, pencil, halfbook) == 0 && !halfbook.research_chapter_list().len, "write all does nothing away from the bench")
		H.forceMove(locate(3,2,1))

		// Two subjects can share one name ("Archery" is archery and school_archery);
		// both are offered, and both get written, instead of one hiding the other.
		for(var/obj/item/weapon/book/old in bench.placed_books())
			old.forceMove(locate(1,1,1))
		var/obj/item/weapon/book/namebook = new(H)
		bench.book_place(namebook, H)
		// Set directly: knowing a discipline can outrun its groundwork, and the
		// knowledge map still has to offer both subjects.
		H.known_recipe_nodes["archery"] = 1
		H.known_recipe_nodes["school_archery"] = 1
		var/list/name_ids = namebook.chapters_to_write(H)
		var/list/expected_ids = list()
		for(var/node_id in H.known_research_ids())
			if (!namebook.has_research_chapter(node_id))
				expected_ids += node_id
		var/missing = 0
		for(var/node_id in expected_ids)
			if (!(node_id in name_ids))
				missing++
		var/list/name_window = namebook.research_book_ui_data(H)
		interface_check(!missing && ("archery" in name_ids) && ("school_archery" in name_ids) && name_ids.len == expected_ids.len, "two subjects that share a name are both offered ([name_ids.len] of [expected_ids.len], [missing] missing)")
		interface_check(length(name_window["writable"]) == expected_ids.len && name_window["write_all"]["count"] == expected_ids.len, "the window lists both, not one under the other's name")

		// --- Studying a whole book ---
		for(var/obj/item/weapon/book/old in bench.placed_books())
			old.forceMove(locate(1,1,1))
		var/obj/item/weapon/book/coursebook = new(H)
		coursebook.name = "coursebook"
		// The child is written first, so the run has to put its groundwork before it.
		coursebook.add_research_chapter(child)
		coursebook.add_research_chapter(root)
		var/stranded = null
		for(var/node_id in research_nodes)
			var/datum/research_node/SN = get_research_node(node_id)
			if(!length(SN.prereqs) || (root in SN.prereqs) || (child in SN.prereqs))
				continue
			stranded = node_id
			break
		coursebook.add_research_chapter(stranded)
		var/mob/living/human/interface_fixture/reader = new(locate(3,2,1))
		reader.known_recipe_nodes = list()
		H.hold(coursebook)
		bench.book_place(coursebook, H)
		var/list/course = coursebook.chapters_to_study(reader)
		interface_check(course.len == 2 && course[1] == root && course[2] == child, "a whole book is read groundwork first, without the chapter that lacks its groundwork ([jointext(course, ", ")])")
		var/list/course_ui = coursebook.study_all_ui(reader)
		interface_check(course_ui["count"] == 2 && course_ui["minutes"] > 0, "the window offers both chapters and their time")
		interface_check(coursebook.study_book_stays(bench, FALSE) && !coursebook.study_book_stays(reader, FALSE) && coursebook.study_book_stays(reader, TRUE), "taking the book away stops the reading and keeps the part read")
		reader.study_queue = list(root)
		interface_check(coursebook.study_all_chapters(reader) == 0 && length(reader.study_queue) == 1, "a run under way refuses a second one")
		reader.study_queue = null
		interface_wait_result = FALSE
		interface_check(coursebook.study_all_chapters(reader) == 0 && !reader.study_queue && !reader.study_queue_book && !reader.knows_recipe_node(root), "a stopped chapter ends the run and clears the queue")
		interface_wait_result = TRUE
		interface_check(bench.book_study_all(reader, 2) == 0 && bench.book_study_all(reader, null) == 0, "a book that isn't on the bench can't be studied")
		interface_check(bench.book_study_all(reader, 1) == 2 && reader.knows_recipe_node(root) && reader.knows_recipe_node(child) && !reader.knows_recipe_node(stranded) && !reader.study_queue, "one press learns every chapter the reader can follow")
		interface_check(coursebook.study_all_chapters(reader) == 0, "nothing is left to study")
		qdel(reader)

		// Screen data for cloud previews of the two windows.
		bench.book_take(H, 1)
		H.empty_hands()
		journal.research_chapters = ""
		for(var/node_id in list(root) + extra)
			journal.add_research_chapter(node_id)
		H.hold(journal)
		bench.book_place(journal, H)
		H.hold(copybook)
		bench.book_place(copybook, H)
		H.hold(pencil)
		new /obj/item/weapon/paper(H)
		new /obj/item/weapon/paper(H)
		bench.book_try_assign_node(H, child)
		journal.add_research_work(child, round(CN.cost_ticks * 0.4))
		bench.book_queue_node(H, far)
		text2file(json_encode(bench.bench_ui_data(H)), "bench.json")
		text2file(json_encode(journal.research_book_ui_data(novice)), "book.json")
	catch(var/exception/e)
		interface_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	var/list/params = islist(world.params) ? world.params : params2list(world.params)
	text2file(json_encode(list("failures" = interface_failures, "commit" = params["tested_commit"], "byond_build" = world.byond_build)), "result.json")
	shutdown()
