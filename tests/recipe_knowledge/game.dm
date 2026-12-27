// Full production sources; isolate startup, map and human physiology only.
var/knowledge_failures = 0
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
/obj/map_metadata/knowledge_fixture
	recipe_books = TRUE
	// Earlier phases run without book research; check_book_research turns it on.
	book_research = FALSE
/obj/map_metadata/knowledge_fixture/New()
	return
/mob/living/human/knowledge_fixture/New()
	human_mob_list |= src
	human_mob_list |= src
	species = new /datum/species/human
	body_build = new /datum/body_build
	bloodstr = new /datum/reagents/metabolism(1000, src, CHEM_BLOOD)
	ingested = new /datum/reagents/metabolism(1000, src, CHEM_INGEST)
	touching = new /datum/reagents/metabolism(1000, src, CHEM_TOUCH)
	reagents = bloodstr
	vessel = new /datum/reagents(1000, src)
	if (!persistence_saved_atom_construction)
		initialize_recipe_knowledge()
/obj/structure/research_bench/knowledge_fixture/New()
	research_benches |= src
/proc/knowledge_check(condition, label)
	if (!condition)
		knowledge_failures++
	world.log << "[condition ? "PASS" : "FAIL:"] [label]"
/world/Error(exception/e)
	knowledge_failures++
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
	map = new /obj/map_metadata/knowledge_fixture(locate(1,1,1))
	map.ID = MAP_NOMADS_CONTINENTAL
	map.ordinal_age = 6
	map.persistence = TRUE
	build_research_tree()
	try
		knowledge_check(!world.port, "offline fixture")
		var/list/fixture_params = islist(world.params) ? world.params : params2list(world.params)
		if (fixture_params["era_only"])
			map.book_research = TRUE
			check_era_loss()
			finish_knowledge_fixture()
			return
		var/node_id
		var/future_id
		for (var/id in research_nodes)
			var/datum/research_node/N = research_nodes[id]
			if (N.tree == "Main" && N.era_tier <= 6 && !N.book_only) node_id = id
			if (N.tree == "Main" && N.era_tier > 6 && !N.book_only) future_id = id // book-only nodes sleep until book research
		knowledge_check(node_id && future_id, "real node registry supplies era boundaries")
		var/mob/living/human/knowledge_fixture/H = new(locate(2,2,1))
		knowledge_check(H.recipe_knowledge_initialized && !H.known_recipe_nodes.len, "new enabled body starts empty")
		knowledge_check(!crafting_node_allowed(H, node_id) && !crafting_recipe_allowed(H, "/obj/item/stack/material/rope") && !crafting_recipe_allowed(H, "/obj/item/stack/material/stonebrick"), "unknown node blocked and rope/stone bricks need manuals")
		knowledge_check(crafting_recipe_allowed(H, "/obj/structure/research_bench") && crafting_recipe_allowed(H, "/obj/item/weapon/clay/mold/axehead") && crafting_recipe_manual_hint(H, "/obj/structure/research_bench") == "", "research bench and era prototypes need no manual")
		knowledge_check(!crafting_recipe_allowed(H, "/obj/item/weapon/telephone/mobile") && is_research_essential_recipe("/obj/item/weapon/telephone/mobile") && is_research_essential_recipe("/obj/item/stack/cable_coil/red"), "prototype still needs the world's research")
		map.persistence = FALSE
		knowledge_check(crafting_node_allowed(H, node_id), "round maps bypass personal knowledge")
		map.persistence = TRUE
		knowledge_check(!H.migrate_recipe_knowledge() && !H.knows_recipe_node(node_id), "new body never receives legacy grant")
		knowledge_check(!H.learn_recipe_node(null) && !H.learn_recipe_node(12) && !H.learn_recipe_node("missing") && !H.learn_recipe_node(future_id), "invalid IDs and future research rejected")
		knowledge_check(H.learn_recipe_node(node_id) && H.learn_recipe_node(node_id) && H.known_recipe_nodes.len == 1, "learning is idempotent")
		knowledge_check(crafting_node_allowed(H, node_id) && !crafting_node_allowed(H, future_id), "learned node crafts only under research ceiling")
		var/obj/item/weapon/book/node_book/B = create_node_book(locate(2,2,1), node_id)
		knowledge_check(B && B.node_id == node_id && !create_node_book(H, "missing"), "book creation validates text IDs")
		B.attack_self(H)
		knowledge_check(!QDELETED(B) && H.known_recipe_nodes.len == 1, "repeated reading preserves reusable book")
		var/mob/living/human/knowledge_fixture/fresh = new(locate(3,2,1))
		knowledge_check(!fresh.knows_recipe_node(node_id), "fresh body does not inherit another body's knowledge")
		check_manual_menu_views(H, fresh, node_id)
		H.forget_recipe_knowledge()
		H.stat = DEAD
		knowledge_check(!H.knows_recipe_node(node_id) && !H.known_recipe_nodes.len && !H.migrate_recipe_knowledge(), "death clears knowledge and closes migration")
		H.stat = CONSCIOUS
		knowledge_check(H.learn_recipe_node(node_id), "revived body can relearn from reusable book")
		map.recipe_books = FALSE
		var/mob/living/human/knowledge_fixture/legacy = new(locate(4,2,1))
		knowledge_check(!legacy.recipe_knowledge_initialized && !legacy.can_learn_recipe_node(node_id), "disabled mode preserves legacy migration eligibility")
		persistence_save_in_progress = TRUE
		knowledge_check(!map.activate_recipe_books() && !map.recipe_books && !legacy.recipe_knowledge_initialized, "activation refuses an in-progress save or load")
		persistence_save_in_progress = FALSE
		map.activate_recipe_books()
		knowledge_check(legacy.knows_recipe_node(node_id) && !legacy.knows_recipe_node(future_id), "activation grants current research only")
		map.ordinal_age = 9
		knowledge_check(!legacy.migrate_recipe_knowledge() && !legacy.knows_recipe_node(future_id), "later eras cannot repeat migration")
		map.ordinal_age = 6
		var/mob/living/human/knowledge_fixture/old_save = new(locate(5,2,1))
		old_save.persistence_import_fields(list())
		knowledge_check(!old_save.recipe_knowledge_initialized && old_save.migrate_recipe_knowledge() && old_save.knows_recipe_node(node_id), "omitted old-save fields receive one grant")
		old_save.known_recipe_nodes = list(node_id, node_id, "missing", 17)
		old_save.persistence_import_fields(list("recipe_knowledge_initialized", "known_recipe_nodes"))
		knowledge_check(old_save.known_recipe_nodes.len == 1, "restored IDs are text-only validated and deduplicated")
		var/obj/item/weapon/book/node_compendium/compendium = new(locate(6,2,1))
		compendium.node_ids = list("basic_tools", "primitive_construction")
		var/obj/structure/recipe_book_cache/cache = new(locate(7,2,1))
		cache.restock_remaining = 12345
		var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(6,2,1))
		bench.faction = "Fixture"
		knowledge_check(map.complete_node("Fixture", future_id), "research transitions to completed")
		var/book_count = 0
		for (var/obj/item/weapon/book/node_book/copy in locate(6,2,1))
			if (copy.node_id == future_id) book_count++
		knowledge_check(book_count == 1 && !map.complete_node("Fixture", future_id), "one first manual and duplicate completion refused")
		H.civilization = "Fixture"
		knowledge_check(H.learn_recipe_node(future_id) && crafting_node_allowed(H, future_id), "completed faction research allows learning and crafting")
		map.ordinal_age = 6
		H.civilization = "Other faction"
		knowledge_check(H.knows_recipe_node(future_id) && !crafting_node_allowed(H, future_id), "changing factions retains knowledge but not another faction's ceiling")
		H.civilization = "none"
		check_book_research()
		check_agent_book_ceiling()
		knowledge_check(map_storage.Save_World() && map_storage.validate_world_save(), "native body and book durable save")
		map_storage.ClearMap()
		knowledge_check(map_storage.Load_World(), "native durable reload")
		H = locate(/mob/living/human/knowledge_fixture) in locate(2,2,1)
		fresh = locate(/mob/living/human/knowledge_fixture) in locate(3,2,1)
		B = locate(/obj/item/weapon/book/node_book) in locate(2,2,1)
		knowledge_check(H && H.knows_recipe_node(node_id) && H.recipe_knowledge_initialized, "learned body knowledge survives actual reload")
		knowledge_check(fresh && fresh.recipe_knowledge_initialized && !fresh.known_recipe_nodes.len, "empty fresh saved body remains empty after reload")
		knowledge_check(B && B.node_id == node_id, "book text node id survives reload")
		compendium = locate(/obj/item/weapon/book/node_compendium) in locate(6,2,1)
		cache = locate(/obj/structure/recipe_book_cache) in locate(7,2,1)
		knowledge_check(compendium && compendium.node_ids.len == 2 && istext(compendium.node_ids[1]) && ("basic_tools" in compendium.node_ids), "compendium text IDs survive production world reload")
		knowledge_check(cache && cache.restock_remaining == 12345, "cache cooldown survives production world reload")
		knowledge_check(!("recipe_books" in durable_metadata_map_schema()), "opt-in configuration does not expand durable map metadata")
		var/obj/structure/research_bench/knowledge_fixture/open_bench = locate() in locate(7,6,1)
		var/obj/item/weapon/book/journal = open_bench ? locate(/obj/item/weapon/book) in open_bench.contents : null
		knowledge_check(journal && journal.has_research_chapter("iron_tools") && journal.dat == "Day one.", "book on the bench keeps its chapter and writing across reload")
		var/mob/living/human/knowledge_fixture/reloaded_scholar = locate() in locate(7,7,1)
		knowledge_check(reloaded_scholar && reloaded_scholar.scholar_level("engineering") >= 74, "scholarship survives reload")
		knowledge_check(reloaded_scholar && reloaded_scholar.study_fraction("field_defenses") == 0.25, "a chapter read part-way survives reload")
		knowledge_check(reloaded_scholar && abs(reloaded_scholar.study_fraction("digital_computing") - 0.9983333) < 0.000002, "a near-complete chapter keeps its fractional progress on durable reload")
		var/list/scholar_research = reloaded_scholar ? reloaded_scholar.research_knowledge_summary() : null
		knowledge_check(scholar_research && scholar_research["studying"]["field_defenses"] == 25 && !("field_defenses" in scholar_research["known"]) && !scholar_research["exempt"], "admin research view shows a part-way chapter as 25% read")
		var/known_before = H ? H.known_recipe_nodes.len : -1
		var/list/body_research = H ? H.research_knowledge_summary() : null
		knowledge_check(body_research && (node_id in body_research["known"]) && H.known_recipe_nodes.len == known_before && H.research_knowledge_status() != "online", "admin research view lists known research of a body without a player and changes nothing")
		var/obj/item/weapon/book/reloaded_diary
		for (var/obj/item/weapon/book/candidate in locate(6,6,1))
			if (candidate.has_research_chapter("basic_tools"))
				reloaded_diary = candidate
		knowledge_check(reloaded_diary && reloaded_diary.page_list().len == 2 && findtext(reloaded_diary.dat, "New entry.") && !reloaded_diary.page_busy, "pages and written chapters survive reload, without a busy lock")
	catch (var/exception/e)
		knowledge_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	finish_knowledge_fixture()

/proc/finish_knowledge_fixture()
	var/list/params = islist(world.params) ? world.params : params2list(world.params)
	text2file(json_encode(list("failures" = knowledge_failures, "commit" = params["tested_commit"], "byond_build" = world.byond_build)), "result.json")
	shutdown()

// Agent characters skip personal knowledge but not the world's research.
/proc/check_agent_book_ceiling()
	var/old_book = map.book_research
	map.book_research = TRUE
	var/current_id
	var/future_id
	for (var/id in research_nodes)
		var/datum/research_node/N = research_nodes[id]
		if (N.tree != "Main" || N.mode == RESEARCH_MODE_BOOK || !valid_recipe_node_id(id))
			continue
		if (!current_id && N.era_tier <= map.ordinal_age)
			current_id = id
		if (!future_id && N.era_tier > map.ordinal_age)
			future_id = id
	var/mob/living/human/knowledge_fixture/agent = new(locate(9,9,1))
	agent.civilization = "none"
	var/datum/agent_character/synthetic = new
	synthetic.body = agent
	synthetic.owner_agent = "fixture"
	agent_characters[agent] = synthetic
	knowledge_check(map.book_research_enabled() && agent.recipe_knowledge_exempt() && current_id && future_id, "agent fixture is exempt with nodes on both sides of the era")
	knowledge_check(crafting_node_allowed(agent, current_id), "an agent crafts the current era without studying")
	knowledge_check(!crafting_node_allowed(agent, future_id), "an agent cannot craft a later era on a book research world")
	agent_characters -= agent
	qdel(agent)
	map.book_research = old_book

// Call the production action directly, as a saved/stale craft href would.
/obj/item/stack/manual_menu_fixture/New()
	amount = 10

/proc/check_manual_menu_views(mob/living/human/known, mob/living/human/unknown, node_id)
	var/list/recipe = list("research_status" = "gated", "research_nodes" = list(node_id))
	var/snapshot = json_encode(recipe)
	knowledge_check(!crafting_atlas_tgui_presenter.manual_hint(known, recipe), "known reader has no manual hint")
	knowledge_check(crafting_atlas_tgui_presenter.manual_hint(unknown, recipe), "unknown reader sees manual hint")
	knowledge_check(!crafting_atlas_tgui_presenter.manual_hint(known, recipe), "alternating readers cannot poison hints")
	knowledge_check(json_encode(recipe) == snapshot, "manual hints do not mutate catalog records")
	recipe["research_status"] = "excluded"
	knowledge_check(!crafting_atlas_tgui_presenter.manual_hint(unknown, recipe), "reaction and acquisition exclusions ignore output gate")
	recipe["research_status"] = "basic"
	knowledge_check(!crafting_atlas_tgui_presenter.manual_hint(unknown, recipe), "basic route has no manual hint")
	recipe["research_status"] = "gated"
	recipe["manual_free"] = TRUE
	knowledge_check(!crafting_atlas_tgui_presenter.manual_hint(unknown, recipe), "research essential route has no manual hint")
	recipe -= "manual_free"
	map.recipe_books = FALSE
	knowledge_check(!crafting_node_manual_hint(unknown, node_id), "disabled maps have no personal hint")
	map.recipe_books = TRUE
	var/output_type = /obj/item/weapon/material/pickaxe
	knowledge_check(!crafting_recipe_allowed(unknown, "[output_type]"), "unknown direct craft is gated")
	var/obj/item/stack/manual_menu_fixture/materials = new(unknown.loc)
	var/datum/stack_recipe/stale = new("stale fixture", output_type, 1)
	var/before = unknown.loc.contents.len
	materials.produce_recipe(stale, 1, unknown)
	knowledge_check(materials.amount == 10 && unknown.loc.contents.len == before, "stale direct recipe consumes nothing and creates nothing")
	var/datum/agent_character/craft_handover = new
	craft_handover.body = unknown
	craft_handover.handover_ckey = "fixture"
	craft_handover.managed_worker = "fixture"
	agent_characters[unknown] = craft_handover
	knowledge_check(!unknown.recipe_knowledge_exempt() && !crafting_recipe_allowed(unknown, "[output_type]"), "dedicated player handover still needs the recipe chapter")
	materials.produce_recipe(stale, 1, unknown)
	knowledge_check(materials.amount == 10 && unknown.loc.contents.len == before, "dedicated player handover rejects the same stale recipe without spending materials")
	agent_characters -= unknown
	qdel(craft_handover)
	qdel(materials)

/mob/living/human/knowledge_fixture/research_presence()
	return TRUE

// Book research (Val, 2026-11-10): an unowned bench writes research into the
// book placed on it, and nobody learns a node until they study the chapter.
/proc/check_book_research()
	map.book_research = TRUE
	var/mob/living/human/knowledge_fixture/scholar = new(locate(7,7,1))
	// Run the existing chapter, tool, skill, and supply checks with a player
	// control receipt registered. The fixture does not create a client.
	var/datum/agent_character/study_handover = new
	study_handover.body = scholar
	study_handover.handover_ckey = "fixture"
	study_handover.managed_worker = "fixture"
	agent_characters[scholar] = study_handover
	scholar.civilization = "none"
	var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(7,6,1))
	bench.tier = 1
	var/obj/item/weapon/book/journal = new(locate(7,7,1))
	journal.dat = "Day one."
	bench.book_place(journal, scholar)
	knowledge_check(bench.placed_book() == journal && !bench.faction, "any book can be placed on an unowned bench")
	bench.try_assign_node(scholar, "iron_tools")
	knowledge_check(bench.assigned_node == "iron_tools", "a factionless character can set the subject")
	bench.analysis_tick()
	knowledge_check(!journal.research_ticks("iron_tools"), "no progress without someone who knows the groundwork")
	knowledge_check(scholar.can_learn_recipe_node("basic_tools") && scholar.learn_recipe_node("basic_tools"), "a root node can be learned without faction research")
	knowledge_check(!scholar.can_learn_recipe_node("iron_smithing") && scholar.learn_recipe_node("bronze_working") && scholar.learn_recipe_node("iron_smithing"), "groundwork is learned in order: Iron Tools also needs Iron Smithing")
	// Iron Tools is an opening-era node now: set it two eras up for the skill checks.
	var/datum/research_node/N = get_research_node("iron_tools")
	var/listed_era = N.era_tier
	N.era_tier = 2
	bench.analysis_tick()
	knowledge_check(!journal.research_ticks("iron_tools") && node_discipline("iron_tools") == "engineering" && node_scholar_requirement("iron_tools") == 24, "no progress without the discipline's skill")
	var/list/open_disciplines = list()
	for (var/node_id in research_nodes)
		if (!node_scholar_requirement(node_id))
			open_disciplines |= node_discipline(node_id)
	knowledge_check(open_disciplines.len == scholar_disciplines.len && !node_scholar_requirement("early_cells"), "every discipline, Natural Science included, has nodes a beginner can research")
	scholar.scholarship = list("engineering" = 24, "mathematics" = 12)
	bench.analysis_tick()
	knowledge_check(!journal.research_ticks("iron_tools"), "no progress without a writing tool in hand")
	var/obj/item/weapon/pen/pencil/research_pencil = new(locate(7,7,1))
	scholar.put_in_r_hand(research_pencil)
	bench.research_supplies = "engineering=5"
	bench.analysis_tick()
	knowledge_check(scholar.r_hand == research_pencil && journal.research_ticks("iron_tools") == bench.base_tick_rate, "research is written into the book")
	knowledge_check(bench.supply_points("engineering") == 4, "dedicated player research spends the ordinary bench supply")
	knowledge_check(scholar.scholar_level("engineering") > 24 && scholar.scholar_level("mathematics") > 12, "researching raises the discipline and mathematics")
	scholar.scholarship["engineering"] = 74
	knowledge_check(scholar.scholar_research_rate("iron_tools") == 2 && scholar.scholar_research_rate("basic_tools") == 2, "skill well above the requirement doubles the pace")
	var/before = scholar.scholar_level("engineering")
	scholar.gain_scholarship("basic_tools", 1)
	knowledge_check(scholar.scholar_level("engineering") - before < 0.2, "old low-tier work teaches little")
	N.era_tier = listed_era
	var/list/cleaned = clean_scholarship(list("engineering" = 150, "bogus" = 5, "medicine" = "x"))
	knowledge_check(cleaned.len == 1 && cleaned["engineering"] == 100, "restored scholarship is validated and capped")
	knowledge_check(research_node_known(scholar, "basic_tools") && !research_node_known(scholar, "field_defenses"), "older research checks follow personal knowledge")
	knowledge_check(journal.add_research_work("iron_tools", N.cost_ticks) && journal.has_research_chapter("iron_tools") && !journal.research_ticks("iron_tools"), "finished work becomes a chapter")
	knowledge_check(!scholar.knows_recipe_node("iron_tools") && !crafting_node_allowed(scholar, "iron_tools"), "finishing research teaches no one")
	var/mob/living/human/knowledge_fixture/novice = new(locate(6,7,1))
	knowledge_check(!novice.can_learn_recipe_node("iron_tools") && scholar.can_learn_recipe_node("iron_tools"), "studying a chapter needs its groundwork")
	check_chapter_sorting(scholar, novice)
	check_study_progress(scholar, novice)
	knowledge_check(scholar.learn_recipe_node("iron_tools") && crafting_node_allowed(scholar, "iron_tools"), "studying the chapter allows crafting")
	knowledge_check(!scholar.study_fraction("iron_tools") && scholar.study_fraction("field_defenses") == 0.25, "learning a chapter clears only its own reading progress")
	knowledge_check(!crafting_node_allowed(novice, "basic_tools") && crafting_recipe_allowed(novice, "/obj/structure/research_bench"), "no era grants, but anyone can build a bench")
	knowledge_check(!crafting_node_allowed(novice, "basic_tools") && plank_making_allowed(novice), "anyone can make planks without Basic Toolmaking")
	check_book_pages(scholar, novice, journal)
	var/obj/item/weapon/book/other = new(locate(7,7,1))
	bench.book_place(other, scholar)
	var/obj/item/weapon/book/third = new(locate(7,7,1))
	bench.book_place(third, scholar)
	knowledge_check(bench.placed_books().len == 2 && bench.placed_book() == journal && third.loc != bench, "up to two books per bench; research goes into the first")
	var/obj/item/weapon/paper/copy_sheet = new(locate(7,7,1))
	novice.stats["stamina"][1] = 100
	knowledge_check(!novice.knows_recipe_node("iron_tools") && bench.copy_chapter_commit(novice, journal, other, "iron_tools", copy_sheet) && other.has_research_chapter("iron_tools") && QDELETED(copy_sheet), "a scribe copies a chapter between the two books without knowing it")
	var/obj/item/weapon/paper/again = new(locate(7,7,1))
	knowledge_check(!bench.copy_chapter_commit(novice, journal, other, "iron_tools", again), "a chapter the other book has can't be copied again")
	bench.studied_samples = list(/obj/item/weapon/paper)
	bench.book_swap(scholar)
	knowledge_check(bench.placed_book() == other && !bench.studied_samples, "the other book can become the research book, with no sample credit carried over")
	bench.book_swap(scholar)
	knowledge_check(bench.placed_book() == journal, "swapping back restores the first book")
	agent_characters -= scholar
	qdel(study_handover)
	bench.book_take(scholar, 2)
	knowledge_check(other.loc != bench && bench.placed_books().len == 1, "a chosen book can be taken off the bench")
	qdel(other)
	qdel(third)
	qdel(again)
	check_book_clock(journal)
	check_era_loss()
	check_book_fabricator()
	check_book_material_visibility()
	check_scholarship_travel(scholar)
	check_scholar_tools(scholar, novice)
	check_scholar_workplaces(scholar, novice)
	check_scholar_supplies(scholar)
	check_scholar_instruments(scholar)
	check_scholar_tutoring()
	check_read_aloud()
	check_scholar_apprentices()
	check_scholar_titles()
	check_scholar_practice()
	check_scholarship_panel()
	check_book_printing(scholar)
	map.book_research = FALSE

// Scholar tools (Val, 2026-11-10): research needs a writing tool in hand and
// better tools are faster; the writing slate is a Stone Age research tool.
/proc/check_scholar_tools(mob/living/human/scholar, mob/living/human/novice)
	var/obj/item/weapon/writing_slate/slate = new(locate(6,6,1))
	var/obj/item/weapon/pen/pencil/pencil = new(locate(6,6,1))
	var/obj/item/weapon/pen/quill = new(locate(6,6,1))
	var/obj/item/weapon/pen/fancy/fancy = new(locate(6,6,1))
	knowledge_check(scholar_tool_rate(slate) == 1 && scholar_tool_rate(pencil) == 1 && scholar_tool_rate(quill) == 1.25 && scholar_tool_rate(fancy) == 1.5 && !scholar_tool_rate(new /obj/item/weapon/paper(locate(6,6,1))), "writing tools rank slate and pencil, then quill, then the expensive pen")
	knowledge_check(!scholar_pen_rate(slate) && scholar_pen_rate(quill) == 1.25, "a slate helps research but can't write into books")
	knowledge_check(scholar_write_time(2, fancy) < scholar_write_time(2, quill) && scholar_write_time(2, quill) < scholar_write_time(2, pencil) && scholar_write_time(2, pencil) == BOOK_WRITE_TIME(2), "better pens write chapters faster")
	knowledge_check(crafting_recipe_allowed(novice, "/obj/item/weapon/writing_slate"), "anyone can make a writing slate from 5000 B.C.")
	knowledge_check(map.ordinal_age >= 4 || quill.name == "quill", "the plain pen is a quill before the Industrial Age")
	novice.put_in_l_hand(slate)
	knowledge_check(novice.research_tool_rate() == 1 && !novice.held_writing_pen(), "a slate in hand counts for research but not for writing")
	novice.put_in_r_hand(fancy)
	knowledge_check(novice.research_tool_rate() == 1.5 && novice.held_writing_pen() == fancy, "the best tool in hand sets the pace")
	novice.drop_from_inventory(slate)
	novice.drop_from_inventory(fancy)
	qdel(slate)
	qdel(pencil)
	qdel(quill)
	qdel(fancy)

// Workplaces (Val, 2026-11-10): a writing desk speeds studying and writing;
// related chapters shelved near a bench (a library) speed research.
/proc/check_scholar_workplaces(mob/living/human/scholar, mob/living/human/novice)
	var/obj/structure/writing_desk/desk = new(locate(5,7,1))
	desk.anchored = FALSE
	var/plain_study = novice.scholar_study_time(2)
	var/obj/item/weapon/pen/pencil/pencil = new(locate(6,6,1))
	var/plain_write = scholar_write_time(2, pencil, novice)
	knowledge_check(!novice.at_writing_desk() && plain_study == BOOK_STUDY_TIME(2) && plain_write == BOOK_WRITE_TIME(2), "an unfastened desk gives no bonus")
	desk.anchored = TRUE
	knowledge_check(novice.at_writing_desk() && novice.scholar_study_time(2) < plain_study && scholar_write_time(2, pencil, novice) < plain_write, "studying and writing beside a writing desk are faster")
	knowledge_check(!crafting_recipe_allowed(novice, "/obj/structure/writing_desk") && scholar.learn_recipe_node("basic_furniture") && crafting_recipe_allowed(scholar, "/obj/structure/writing_desk"), "the writing desk is Basic Furniture")
	// A new character's first fire needs no research (Val, 2026-11-13).
	knowledge_check(!novice.knows_recipe_node("basic_furniture") && crafting_recipe_allowed(novice, "/obj/structure/oven/fireplace") && !get_recipe_node_req("/obj/structure/oven/fireplace"), "a novice can make a campfire")
	// Beside someone who knows it, a prepared novice may make it as guided work
	// (trade_learning.dm); alone, the subject is still needed.
	var/turf/scholar_spot = scholar.loc
	scholar.loc = null
	knowledge_check(!crafting_recipe_allowed(novice, "/obj/structure/brazier"), "a brazier still needs Basic Furniture")
	scholar.loc = scholar_spot
	var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(2,2,1))
	var/obj/structure/bookcase/near = new(locate(3,2,1))
	var/obj/structure/bookcase/far = new(locate(8,8,1))
	knowledge_check(bench.library_rate("iron_tools") == 1, "no library, no bonus")
	var/obj/item/weapon/book/far_book = new(far)
	far_book.add_research_chapter("basic_tools")
	var/obj/item/weapon/book/near_book = new(near)
	near_book.add_research_chapter("early_cells")
	knowledge_check(node_discipline("early_cells") != node_discipline("iron_tools") && !bench.library_chapters("iron_tools").len, "far bookcases and unrelated chapters don't count")
	near_book.add_research_chapter("basic_tools")
	near_book.add_research_chapter("iron_tools")
	var/list/shelved = bench.library_chapters("iron_tools")
	knowledge_check(shelved.len == 1 && ("basic_tools" in shelved) && bench.library_rate("iron_tools") == 1.1, "a related chapter shelved nearby speeds research")
	qdel(desk)
	qdel(pencil)
	qdel(near)
	qdel(far)
	qdel(bench)

// Consumables (Val, 2026-11-10): research uses supplies for its discipline,
// running at half speed without them, and needs light.
/proc/check_scholar_supplies(mob/living/human/scholar)
	var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(2,2,1))
	bench.research_supplies = "engineering=5;bogus=3;medicine=x;agriculture=999"
	var/list/supplies = bench.supply_map()
	knowledge_check(supplies.len == 2 && supplies["engineering"] == 5 && supplies["agriculture"] == SCHOLAR_SUPPLY_CAP, "saved supplies are validated and capped")
	bench.research_supplies = ""
	bench.assigned_node = "iron_tools"
	var/obj/item/stack/material/woodplank/planks = new(locate(2,3,1))
	planks.amount = 10
	var/obj/item/weapon/paper/sheet = new(locate(2,3,1))
	knowledge_check(bench.feed_research_supply(sheet, scholar) && bench.supply_points("mathematics") == 5 && !bench.supply_points("engineering"), "an engineering assignment can stock paper without treating it as engineering supplies")
	knowledge_check(bench.feed_research_supply(planks, scholar) && bench.supply_points("engineering") == 20, "wood feeds engineering research")
	knowledge_check(bench.use_research_supply("iron_tools") == 1 && bench.supply_points("engineering") == 19, "each research tick uses a supply")
	bench.research_supplies = ""
	knowledge_check(bench.use_research_supply("iron_tools") == SCHOLAR_UNSUPPLIED_RATE, "without supplies research runs at half speed")
	var/obj/item/weapon/paper/fresh_sheet = new(locate(2,3,1))
	knowledge_check(scholar_supply_value(fresh_sheet, "mathematics") == 5 && scholar_supply_value(new /obj/item/stack/farming/seeds(locate(2,3,1)), "agriculture") > 0 && !scholar_supply_value(fresh_sheet, "medicine"), "each discipline has its own supplies")
	knowledge_check(bench.research_lit(), "a lit bench can research")
	qdel(fresh_sheet)
	qdel(bench)

// Instruments (Val, 2026-11-10): from the Imperial Age a node needs its
// discipline's instrument at the bench.
/proc/check_scholar_instruments(mob/living/human/scholar)
	var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(2,2,1))
	knowledge_check(!node_needs_instrument("iron_tools") && bench.has_research_instrument("iron_tools"), "earlier ages need no instrument")
	var/advanced = null
	for (var/node_id in research_nodes)
		if (node_needs_instrument(node_id) && node_discipline(node_id) == "engineering")
			advanced = node_id
			break
	knowledge_check(advanced && !bench.has_research_instrument(advanced, scholar), "advanced engineering needs an instrument")
	var/obj/item/weapon/drafting_set/drafting = new(locate(3,2,1))
	knowledge_check(bench.has_research_instrument(advanced), "a drafting set next to the bench serves engineering")
	drafting.loc = locate(6,6,1)
	knowledge_check(!bench.has_research_instrument(advanced), "an instrument away from the bench doesn't count")
	var/obj/item/weapon/abacus/abacus = new(locate(2,2,1))
	knowledge_check(!bench.has_research_instrument(advanced), "another discipline's instrument doesn't count")
	knowledge_check(is_scholar_instrument(abacus, "mathematics") && is_scholar_instrument(new /obj/item/weapon/surgery/scalpel(locate(6,6,1)), "medicine") && scholar_instrument_types("natural_science").len == 2, "each discipline has its instrument")
	knowledge_check(get_recipe_node_req("/obj/item/weapon/abacus") == "early_economy" && get_recipe_node_req("/obj/item/weapon/drafting_set") == "iron_tools", "instruments are made before they are needed")
	qdel(drafting)
	qdel(abacus)
	qdel(bench)

// Tutoring (Val, 2026-11-10): someone who knows a chapter, beside a student,
// speeds the study and raises the student's skill more.
/proc/check_scholar_tutoring()
	var/mob/living/human/knowledge_fixture/teacher = new(locate(2,5,1))
	var/mob/living/human/knowledge_fixture/student = new(locate(3,5,1))
	teacher.learn_recipe_node("basic_tools")
	knowledge_check(student.find_tutor("basic_tools") == teacher && !student.find_tutor("primitive_construction") && !teacher.find_tutor("basic_tools"), "a tutor must know the chapter")
	knowledge_check(teacher.still_tutoring(student, "basic_tools"), "a tutor beside the student is teaching")
	teacher.loc = locate(6,2,1)
	knowledge_check(!student.find_tutor("basic_tools") && !teacher.still_tutoring(student, "basic_tools"), "a tutor who walks away stops teaching")
	knowledge_check(SCHOLAR_TUTOR_RATE > 1 && SCHOLAR_TUTOR_GAIN_MULT > 1, "tutoring speeds study and raises skill more")
	qdel(teacher)
	qdel(student)

// Reading aloud (Val, 2026-11-17): everyone within hearing of a reader who
// knows the chapter takes it in at half pace, on the same progress record
// as reading it themselves.
/proc/check_read_aloud()
	var/mob/living/human/knowledge_fixture/reader = new(locate(2,5,1))
	var/mob/living/human/knowledge_fixture/near = new(locate(5,5,1))
	var/mob/living/human/knowledge_fixture/deaf = new(locate(3,5,1))
	var/mob/living/human/knowledge_fixture/knower = new(locate(2,4,1))
	reader.learn_recipe_node("basic_tools")
	knower.learn_recipe_node("basic_tools")
	deaf.sdisabilities |= DEAF
	var/list/audience = reader.read_aloud_audience("basic_tools")
	knowledge_check((near in audience) && !(reader in audience) && !(deaf in audience) && !(knower in audience), "the audience is everyone in hearing who can still learn the chapter, never the reader")
	knowledge_check(!reader.read_aloud_audience("iron_tools").len, "listeners need the chapter's groundwork")
	near.sleeping = 5
	knowledge_check(!(near in reader.read_aloud_audience("basic_tools")), "a sleeper hears nothing")
	near.sleeping = 0
	var/total = near.scholar_study_time(get_research_node("basic_tools").era_tier, "basic_tools")
	knowledge_check(!near.hear_chapter_read("basic_tools", 50, reader) && abs(near.study_fraction("basic_tools") - 25 / total) < 0.002, "listening credits half the time heard")
	near.note_study_progress("basic_tools", 0.4)
	near.hear_chapter_read("basic_tools", 50, reader)
	knowledge_check(near.study_fraction("basic_tools") > 0.4, "listening carries on from a chapter read part-way")
	near.note_study_progress("basic_tools", 0.99)
	knowledge_check(near.hear_chapter_read("basic_tools", total, reader) && near.knows_recipe_node("basic_tools") && !near.study_fraction("basic_tools"), "hearing the rest teaches the chapter")
	knowledge_check(!(near in reader.read_aloud_audience("basic_tools")), "a listener who has learned it leaves the audience")
	var/obj/item/weapon/book/tome = new(locate(2,5,1))
	tome.research_chapters = "basic_tools"
	knowledge_check(findtext(tome.read_aloud_problem(reader, "basic_tools"), "Hold the book"), "the reader must hold the book")
	tome.loc = deaf
	knowledge_check(findtext(tome.read_aloud_problem(deaf, "basic_tools"), "already know"), "only someone who knows the chapter can read it aloud")
	knowledge_check(findtext(tome.read_aloud_problem(reader, "iron_tools"), "not in this book"), "the chapter must be in the book")
	knowledge_check(("aloud" in tome.ui_actions("research_book")), "the book window can start a reading")
	tome.loc = reader
	reader.traits += "Mute"
	reader.traits_dirty = TRUE
	knowledge_check(tome.read_aloud_problem(reader, "basic_tools") == "You can't speak." && tome.read_aloud_speaker_problem(reader), "the Mute trait blocks read-aloud admission and continuing credit")
	reader.traits -= "Mute"
	reader.traits_dirty = TRUE
	reader.silent = 5
	knowledge_check(tome.read_aloud_problem(reader, "basic_tools") == "You can't speak." && tome.read_aloud_speaker_problem(reader), "temporary silence blocks read-aloud admission and continuing credit")
	reader.silent = 0
	reader.sdisabilities |= MUTE
	knowledge_check(tome.read_aloud_problem(reader, "basic_tools") == "You can't speak." && tome.read_aloud_speaker_problem(reader), "the MUTE disability blocks read-aloud admission and continuing credit")
	reader.sdisabilities &= ~MUTE
	knowledge_check(!tome.read_aloud_speaker_problem(reader), "the credit gate accepts a well and unmuted speaker")

	var/digital = "digital_computing"
	var/list/digital_groundwork = list("automation", "electricity", "electronic_computing")
	near.known_recipe_nodes |= digital_groundwork
	knower.known_recipe_nodes |= digital_groundwork
	reader.known_recipe_nodes |= digital_groundwork
	reader.learn_recipe_node(digital)
	total = near.scholar_study_time(get_research_node(digital).era_tier, digital)
	knowledge_check(total == 3000 && near.knows_research_prereqs(digital), "Digital Computing uses its normal study duration in the listening regression")
	for (var/i in 1 to 119)
		near.hear_chapter_read(digital, 50, reader)
	knowledge_check(!near.knows_recipe_node(digital) && abs(near.study_fraction(digital) - 119.0 / 120) < 0.00001, "119 ordinary read-aloud credits preserve elapsed time without teaching early")
	knowledge_check(near.hear_chapter_read(digital, 50, reader) && near.knows_recipe_node(digital) && !near.study_fraction(digital), "the 120th ordinary credit teaches Digital Computing and clears progress")

	knower.note_study_progress(digital, 0.99)
	knowledge_check(!knower.hear_chapter_read(digital, 50, reader) && knower.study_fraction(digital) > 0.99 && knower.study_percent(digital) == 99, "a single ordinary credit advances legacy 99% progress without teaching early or displaying 100%")
	var/fraction_before_export = knower.study_fraction(digital)
	knower.persistence_owner_ckey = "fixturelistener"
	var/list/travel = region_travel_decode(knower.region_travel_payload(list()))
	var/list/travelling_progress = travel ? travel["reading"] : null
	knower.study_progress = clean_study_progress(travelling_progress)
	knowledge_check(abs(knower.study_fraction(digital) - fraction_before_export) < 0.000002 && knower.study_time_left(digital, total) <= 5, "a high partial fraction survives the travel round trip and leaves only a short solo study")
	knowledge_check(knower.hear_chapter_read(digital, 50, reader) && knower.knows_recipe_node(digital), "the next ordinary credit teaches a continued legacy chapter")
	qdel(tome)
	qdel(reader)
	qdel(near)
	qdel(deaf)
	qdel(knower)

// Apprentices (Val, 2026-11-10): an apprentice learns faster researching
// beside their master, and learns by watching the master research.
/proc/check_scholar_apprentices()
	var/obj/structure/research_bench/knowledge_fixture/bench = new(locate(2,2,1))
	var/mob/living/human/knowledge_fixture/master = new(locate(2,3,1))
	var/mob/living/human/knowledge_fixture/apprentice = new(locate(3,3,1))
	master.real_name = "Master Scholar"
	apprentice.real_name = "Young Scholar"
	knowledge_check(!master.scholar_apprentice_problem(apprentice) && master.scholar_apprentice_problem(master), "a master can take someone else beside them")
	apprentice.scholar_master = master.scholar_identity()
	knowledge_check(apprentice.is_apprentice_of(master) && !master.is_apprentice_of(apprentice) && master.scholar_apprentice_count() == 1, "the apprenticeship is recorded on the apprentice")
	knowledge_check(master.scholar_apprentice_problem(apprentice) && apprentice.scholar_apprentice_problem(master), "no double or reversed apprenticeship")
	knowledge_check(apprentice.master_nearby() && bench.apprentice_research_gain(apprentice, "basic_tools") == SCHOLAR_APPRENTICE_GAIN_MULT, "an apprentice researching beside their master learns faster")
	var/before = apprentice.scholar_level("engineering")
	knowledge_check(bench.apprentice_research_gain(master, "basic_tools") == 1 && apprentice.scholar_level("engineering") > before, "an apprentice learns by watching their master research")
	var/old_name = master.real_name
	apprentice.note_revival_window()
	var/mob/living/human/knowledge_fixture/unrelated = new(locate(4,3,1))
	unrelated.scholar_master = "anotheraccount:[old_name]"
	knowledge_check(master.take_new_name("Renamed Scholar", "chose a new name") && apprentice.is_apprentice_of(master), "renaming a master keeps the same local apprentice")
	apprentice.restore_revival_knowledge()
	knowledge_check(apprentice.master_nearby() && bench.apprentice_research_gain(apprentice, "basic_tools") == SCHOLAR_APPRENTICE_GAIN_MULT, "a restored apprentice keeps the bonus beside a renamed master")
	unrelated.real_name = old_name
	knowledge_check(!apprentice.is_apprentice_of(unrelated) && unrelated.scholar_master == "anotheraccount:[old_name]", "reusing the old name cannot take that apprentice and another account's link is unchanged")
	qdel(unrelated)
	master.loc = locate(8,8,1)
	knowledge_check(!apprentice.master_nearby() && bench.apprentice_research_gain(apprentice, "basic_tools") == 1, "no bonus with the master away")
	apprentice.forget_recipe_knowledge()
	knowledge_check(!apprentice.scholar_master && !apprentice.is_apprentice_of(master), "death ends the apprenticeship")
	qdel(master)
	qdel(apprentice)
	qdel(bench)

// Titles (Val, 2026-11-10): examine shows the highest discipline as a title.
/proc/check_scholar_titles()
	var/mob/living/human/knowledge_fixture/H = new(locate(4,4,1))
	H.scholarship = list("engineering" = 5)
	knowledge_check(!H.scholar_title(), "beginners have no title")
	H.scholarship = list("engineering" = 20, "medicine" = 12)
	knowledge_check(H.scholar_title() == "Apprentice of Engineering", "the highest discipline names the title")
	H.scholarship = list("engineering" = 20, "medicine" = 50)
	knowledge_check(H.scholar_title() == "Scholar of Medicine", "a skilled character is a Scholar")
	H.scholarship = list("mathematics" = 80)
	knowledge_check(H.scholar_title() == "Master of Basic Mathematics", "the most skilled are Masters")
	qdel(H)

// Practice tool waits succeed this many times, then fail as if the player moved.
var/knowledge_practice_waits = 0
/mob/living/human/knowledge_fixture/scholar_practice_wait(obj/item/tool, duration)
	if (knowledge_practice_waits <= 0)
		return FALSE
	knowledge_practice_waits--
	return TRUE

// Practice (Val, 2026-11-11): practice tools train a discipline a little per
// session, more with an instrument or beside a master, never past the cap.
/proc/check_scholar_practice()
	var/mob/living/human/knowledge_fixture/H = new(locate(4,3,1))
	H.stats["stamina"][1] = 100
	H.scholarship = list()
	var/list/tools = list(
		new /obj/item/weapon/writing_slate(H.loc), new /obj/item/weapon/abacus(H.loc),
		new /obj/item/weapon/scholar_practice/model_kit(H.loc), new /obj/item/weapon/scholar_practice/specimen_box(H.loc),
		new /obj/item/weapon/scholar_practice/study_bones(H.loc), new /obj/item/weapon/scholar_practice/seed_tray(H.loc),
		new /obj/item/weapon/scholar_practice/war_game(H.loc))
	var/list/trained = list()
	for (var/obj/item/I in tools)
		trained |= scholar_practice_discipline(I)
	knowledge_check(trained.len == scholar_disciplines.len, "every discipline has a practice tool")
	for (var/path in list("/obj/item/weapon/scholar_practice/model_kit", "/obj/item/weapon/scholar_practice/specimen_box", "/obj/item/weapon/scholar_practice/study_bones", "/obj/item/weapon/scholar_practice/seed_tray", "/obj/item/weapon/scholar_practice/war_game"))
		knowledge_check(get_recipe_node_req(path) == "basic_tools", "[path] is made from the Stone Age")
	knowledge_check(!H.scholar_practice_problem("mathematics"), "a rested character in the light can practise")
	var/session_cost = H.training_stamina_cost(H.scholar_practice_time())
	var/gained = H.scholar_practice_commit("mathematics", scholar_practice_tool_rate(tools[1]))
	knowledge_check(gained == SCHOLAR_PRACTICE_GAIN && H.scholar_level("mathematics") == SCHOLAR_PRACTICE_GAIN, "a slate session teaches Basic Mathematics")
	knowledge_check(session_cost > 0 && abs(H.stats["stamina"][1] - (100 - session_cost)) < 0.001, "practice costs stamina")
	knowledge_check(H.scholar_level("engineering") == 0, "practice trains only its own discipline")
	knowledge_check(scholar_practice_tool_rate(tools[2]) > scholar_practice_tool_rate(tools[1]), "an abacus teaches more than a slate")
	H.scholarship = list("medicine" = SCHOLAR_PRACTICE_CAP - 2)
	knowledge_check(H.scholar_practice_gain("medicine") < SCHOLAR_PRACTICE_GAIN, "practice teaches less near its cap")
	H.scholarship = list("medicine" = SCHOLAR_PRACTICE_CAP)
	knowledge_check(H.scholar_practice_problem("medicine") && !H.scholar_practice_commit("medicine") && H.scholar_level("medicine") == SCHOLAR_PRACTICE_CAP, "practice stops at its cap")
	H.stats["stamina"][1] = H.training_stamina_cost(SCHOLAR_PRACTICE_TICK) / 2
	knowledge_check(H.scholar_practice_problem("agriculture") && !H.scholar_practice_commit("agriculture"), "a tired character can't practise")
	// Continuous practice (Val, 2026-11-22): one use keeps practising, tick by
	// tick, until the player moves (here: the fourth wait fails) or tires.
	H.stats["stamina"][1] = 100
	H.scholarship = list()
	var/obj/item/weapon/abacus/abacus = tools[2]
	H.put_in_active_hand(abacus)
	knowledge_practice_waits = 3
	H.practise_scholarship(abacus)
	var/expected = H.scholar_practice_gain("mathematics", SCHOLAR_PRACTICE_INSTRUMENT_RATE) * 3 * SCHOLAR_PRACTICE_TICK / H.scholar_practice_time()
	knowledge_check(!H.scholar_practising && abs(H.scholar_level("mathematics") - expected) < 0.001, "continuous practice pays each tick until the player stops")
	knowledge_check(abs(H.stats["stamina"][1] - (100 - H.training_stamina_cost(3 * SCHOLAR_PRACTICE_TICK))) < 0.001, "continuous practice drains stamina as it goes")
	H.stats["stamina"][1] = H.training_stamina_cost(SCHOLAR_PRACTICE_TICK) * 2.5 + H.stats["stamina"][2] * TRAINING_STAMINA_START
	var/before_practice = H.scholar_level("mathematics")
	knowledge_practice_waits = 1000
	H.practise_scholarship(abacus)
	knowledge_check(!H.scholar_practising && knowledge_practice_waits < 1000 && H.scholar_level("mathematics") > before_practice && !H.training_has_stamina(SCHOLAR_PRACTICE_TICK), "continuous practice ends when stamina runs out")
	H.stats["stamina"][1] = H.stats["stamina"][2] * TRAINING_STAMINA_START / 2
	knowledge_practice_waits = 1000
	H.practise_scholarship(abacus)
	knowledge_check(knowledge_practice_waits == 1000, "a winded character can't start practising")
	H.drop_from_inventory(abacus)
	// A save taken mid-session must not lock the restored character out of
	// practice for good (Gaia, 2026-11-13: "You are already practising").
	H.scholar_practising = TRUE
	knowledge_check(!("scholar_practising" in H.get_saved_vars()), "a practice session's lock is never saved")
	knowledge_check(H.persistence_runtime_var("scholar_practising") && H.persistence_runtime_var("tree_climb_busy") && H.persistence_runtime_var("cpr_revival_busy"), "a saved body's action locks are skipped on load")
	H.scholar_practising = FALSE
	for (var/obj/item/I in tools)
		qdel(I)
	qdel(H)

// Scholarship tab (Val, 2026-11-10): each discipline's level and the latest
// era it can research, plus title, master and apprentices.
/proc/check_scholarship_panel()
	var/mob/living/human/knowledge_fixture/H = new(locate(4,5,1))
	H.scholarship = list("engineering" = 30, "mathematics" = 6)
	knowledge_check(H.scholar_research_reach("engineering") == scholar_entry_tier("engineering") + 1, "Basic Mathematics at half the level caps how far a discipline reaches")
	H.scholarship["mathematics"] = 30
	knowledge_check(H.scholar_research_reach("engineering") == scholar_entry_tier("engineering") + 2 && H.scholar_research_reach("mathematics") == scholar_entry_tier("mathematics") + 2, "each 12 levels reach one more era")
	H.scholarship = list("medicine" = 100, "mathematics" = 60)
	knowledge_check(H.scholar_research_reach("medicine") == 9, "reach stops at the last era")
	H.scholar_master = "someone:Ada Lovelace"
	var/list/rows = H.scholarship_panel_rows()
	var/text = ""
	for (var/list/row in rows)
		text += "[row[1]] [row[2]]|"
	knowledge_check(rows.len == scholar_disciplines.len + 5 && findtext(text, "Skills Guide") && findtext(text, "Medicine:</b> 100 / 100, research up to the Digital Age") && findtext(text, "Master of Medicine") && findtext(text, "Master:</b> Ada Lovelace"), "the Scholarship tab lists levels, reach, title and master")
	qdel(H)

// Printing (Val, 2026-11-10): a press prints a whole book, pages and
// chapters, into a blank book, using one sheet of printing paper per chapter.
/proc/check_book_printing(mob/living/human/scholar)
	var/obj/structure/printingpress/press = new(locate(3,3,1))
	var/obj/item/weapon/book/original = new(locate(3,3,1))
	original.title = "Field notes"
	original.add_written_page("Notes on the river.")
	original.add_research_chapter("basic_tools")
	original.add_research_chapter("iron_tools")
	original.add_research_work("bronze_working", 5)
	var/obj/item/weapon/book/stock = new(locate(3,3,1))
	var/obj/item/weapon/book/used = new(locate(3,3,1))
	used.add_written_page("Already written.")
	press.base = list(original)
	press.copy = list(used)
	// The press prints only documents that are still inside it.
	for (var/obj/item/weapon/book/loaded in list(original, stock, used))
		loaded.forceMove(press)
	knowledge_check(findtext(press.whole_book_print_problem(original, used), "The copy must be a blank book.") == 1 && !press.finish_whole_book_print(), "the press prints only into a blank book")
	press.copy = list(stock)
	knowledge_check(findtext(press.whole_book_print_problem(original, stock), "needs 2 sheets") && !press.finish_whole_book_print() && !QDELETED(stock), "printing needs one sheet per chapter")
	var/obj/item/weapon/paper/sheet = new(locate(3,3,1))
	scholar.put_in_l_hand(sheet)
	knowledge_check(press.load_printing_sheet(sheet, scholar) && press.printing_sheets == 1 && QDELETED(sheet), "a blank sheet loads as printing paper")
	var/obj/item/weapon/paper/written = new(locate(3,3,1))
	written.info = "A letter."
	scholar.put_in_l_hand(written)
	knowledge_check(!press.load_printing_sheet(written, scholar) && press.printing_sheets == 1, "written paper isn't printing paper")
	scholar.drop_from_inventory(written)
	qdel(written)
	var/obj/item/weapon/paper_bin/bin = new(locate(3,3,1))
	bin.amount = 3
	knowledge_check(press.load_paper_bin(bin, scholar) && press.printing_sheets == 4 && bin.amount == 0, "a paper bin empties its blank sheets into the press")
	var/obj/item/weapon/book/printed = press.finish_whole_book_print()
	knowledge_check(istype(printed) && printed.has_research_chapter("basic_tools") && printed.has_research_chapter("iron_tools") && printed.title == "Field notes", "the printed book carries every chapter and the title")
	var/list/printed_pages = printed ? printed.page_list() : list()
	knowledge_check(printed_pages.len == 1 && printed_pages[1] == "Notes on the river." && printed && !printed.research_ticks("bronze_working"), "pages are printed, unfinished research is not")
	knowledge_check(press.printing_sheets == 2 && QDELETED(stock) && original.has_research_chapter("iron_tools") && original.research_ticks("bronze_working") && !press.base.len && !press.copy.len, "printing uses the sheets and the blank book, and the original keeps everything")
	knowledge_check(!press_prints_whole_book(new /obj/item/weapon/book/holybook(locate(3,3,1))), "holy books keep their own press copying")
	qdel(printed)
	qdel(original)
	qdel(used)
	qdel(press)

// Use real global rows and the public material menu entry point. Personal
// knowledge can precede a capstone, while recipe expiry remains a separate gate.
/proc/knowledge_has_material_recipe(list/entries, result_type)
	for (var/entry in entries)
		if (istype(entry, /datum/stack_recipe_list))
			var/datum/stack_recipe_list/group = entry
			if (knowledge_has_material_recipe(group.recipes, result_type))
				return TRUE
		else if (istype(entry, /datum/stack_recipe))
			var/datum/stack_recipe/R = entry
			if (R.result_type == result_type)
				return TRUE
	return FALSE

/proc/check_book_material_visibility()
	var/list/old_rows = craftlist_lists["global"]
	var/old_age = map.ordinal_age
	var/old_civilizations = map.civilizations
	craftlist_lists["global"] = list()
	for (var/line in file2list("config/crafting/material_recipes_global.txt", "\n"))
		if (findtext(line, "RECIPE: ") && !findtext(line, "//"))
			craftlist_lists["global"] += list(splittext(replacetext(line, "RECIPE: ", ""), ","))
	map.ordinal_age = 0
	map.civilizations = FALSE
	var/mob/living/human/knowledge_fixture/reader = new(locate(5,7,1))
	reader.civilization = "none"
	var/material/stone/stone = new
	var/path = /obj/covers/stone_wall
	knowledge_check(!knowledge_has_material_recipe(stone.get_recipes_civs(reader), path) && !crafting_recipe_allowed(reader, "[path]"), "unknown future Stone Masonry stays hidden and blocked")
	reader.learn_recipe_node("primitive_construction")
	reader.learn_recipe_node("stone_masonry")
	knowledge_check(crafting_recipe_allowed(reader, "[path]") && knowledge_has_material_recipe(stone.get_recipes_civs(reader), path), "learned Stone Masonry appears before the world advances")
	map.civilizations = TRUE
	knowledge_check(knowledge_has_material_recipe(stone.get_recipes_civs(reader), path), "civilization menu also uses personal knowledge")
	map.book_research = FALSE
	knowledge_check(!knowledge_has_material_recipe(stone.get_recipes_civs(reader), path), "legacy menu still requires faction or era research")
	map.book_research = TRUE
	map.ordinal_age = 3
	knowledge_check(knowledge_has_material_recipe(stone.get_recipes_civs(reader), path), "an era advance on a persistent world keeps a learned recipe")
	map.persistence = FALSE
	knowledge_check(!knowledge_has_material_recipe(stone.get_recipes_civs(reader), path), "other worlds still retire a recipe after its last permitted age")
	map.persistence = TRUE
	check_fortress_walls(reader)
	map.ordinal_age = old_age
	map.civilizations = old_civilizations
	craftlist_lists["global"] = old_rows

// Era advances keep unlocked technology on persistent worlds (#6279). The
// fortress walls last until the Imperial Age (ordinal 3) everywhere else.
/proc/check_fortress_walls(mob/living/human/knowledge_fixture/reader)
	var/mob/living/human/knowledge_fixture/stranger = new(locate(4,7,1))
	stranger.civilization = "none"
	var/material/stone/stone = new
	var/material/sandstone/sandstone = new
	var/stone_wall = /obj/covers/stone_wall/fortress
	var/sand_wall = /obj/covers/sandstone_wall/fortress
	knowledge_check(reader.learn_recipe_node("field_defenses") && reader.learn_recipe_node("fortifications"), "the reader learns Fortifications")
	knowledge_check(get_recipe_node_req("[stone_wall]") == "stone_masonry" && get_recipe_node_req("[sand_wall]") == "fortifications", "fortress walls keep their research requirements")
	for (var/age in list(2, 3, 4, 7))
		map.ordinal_age = age
		knowledge_check(knowledge_has_material_recipe(stone.get_recipes_civs(reader), stone_wall) && knowledge_has_material_recipe(sandstone.get_recipes_civs(reader), sand_wall), "persistent world, age [age]: both fortress walls stay craftable")
		knowledge_check(!crafting_recipe_allowed(stranger, "[stone_wall]") && !crafting_recipe_allowed(stranger, "[sand_wall]"), "persistent world, age [age]: unknown research stays locked")
		knowledge_check(crafting_recipe_allowed(reader, "[stone_wall]") && crafting_recipe_allowed(reader, "[sand_wall]"), "persistent world, age [age]: the learned walls can still be built")
		knowledge_check(!knowledge_has_material_recipe(sandstone.get_recipes_civs(reader), stone_wall) && !knowledge_has_material_recipe(stone.get_recipes_civs(reader), sand_wall), "persistent world, age [age]: each wall still needs its own material")
	map.persistence = FALSE
	map.ordinal_age = 3
	knowledge_check(knowledge_has_material_recipe(stone.get_recipes_civs(reader), stone_wall) && knowledge_has_material_recipe(sandstone.get_recipes_civs(reader), sand_wall), "other worlds: fortress walls are craftable at their last age")
	map.ordinal_age = 4
	knowledge_check(!knowledge_has_material_recipe(stone.get_recipes_civs(reader), stone_wall) && !knowledge_has_material_recipe(sandstone.get_recipes_civs(reader), sand_wall), "other worlds: fortress walls retire after it")
	knowledge_check(!recipe_age_allowed(3) && recipe_age_allowed(RECIPE_OPEN_ENDED_AGE) && !recipe_age_allowed("3"), "other worlds: the shared age check retires capped rows")
	map.persistence = TRUE
	knowledge_check(recipe_age_allowed(3) && !recipe_age_allowed("3") && !recipe_age_allowed(null), "persistent world: the shared age check keeps capped rows and still rejects malformed ages")
	var/datum/crafting_atlas_presenter/tgui/atlas = crafting_atlas_tgui_presenter
	knowledge_check(!atlas.retired(list("maximum_era" = 3)), "persistent world: the Crafting Atlas does not mark fortress walls retired")
	map.persistence = FALSE
	knowledge_check(atlas.retired(list("maximum_era" = 3)), "other worlds: the Crafting Atlas marks them retired")
	map.persistence = TRUE
	qdel(stranger)

// Books from memory (Val, 2026-11-10): pages, chapters written from memory,
// ripping pages out and putting them back, parchment and writing supplies.
/proc/check_book_pages(mob/living/human/scholar, mob/living/human/novice, obj/item/weapon/book/journal)
	check_monk_book_copy()
	knowledge_check(crafting_recipe_allowed(novice, "/obj/item/weapon/pen/pencil") && crafting_recipe_allowed(novice, "/obj/item/weapon/paper") && crafting_recipe_allowed(novice, "/obj/item/weapon/book") && !crafting_recipe_allowed(novice, "/obj/item/weapon/pen"), "pencil, paper and blank book are free; the pen is not")
	var/obj/item/weapon/book/diary = new(locate(6,6,1))
	diary.dat = "Old entry."
	knowledge_check(diary.add_written_page("New entry.") && diary.page_list().len == 2 && findtext(diary.dat, "Old entry.") && findtext(diary.dat, "New entry."), "a book is written as pages, older text first")
	var/obj/item/weapon/paper/torn = diary.tear_out_page(1, locate(6,6,1))
	knowledge_check(torn && torn.info == "Old entry." && diary.page_list().len == 1 && !findtext(diary.dat, "Old entry."), "a ripped-out page takes its writing with it")
	knowledge_check(bindable_loose_page(torn) && diary.bind_loose_page(torn) && diary.page_list().len == 2, "a loose page can be bound back in")
	qdel(torn)
	var/obj/item/weapon/paper/stamped_doc = new(locate(6,6,1))
	stamped_doc.info = "Decree."
	stamped_doc.stamps = "<br><i>Stamped.</i>"
	var/obj/item/weapon/paper/recorded_doc = new(locate(6,6,1))
	recorded_doc.info = "Ledger."
	recorded_doc.document_record = list("sections" = list())
	knowledge_check(!bindable_loose_page(stamped_doc) && !bindable_loose_page(recorded_doc), "stamped sheets and documents can't be bound")
	knowledge_check(!diary.reinsert_page(scholar, stamped_doc) && !QDELETED(stamped_doc) && stamped_doc.stamps && diary.page_list().len == 2, "refusing to bind a document keeps it intact")
	qdel(stamped_doc)
	qdel(recorded_doc)
	var/obj/item/weapon/paper/parchment/sheet = new(locate(6,6,1))
	knowledge_check(blank_writing_sheet(sheet), "parchment works as a blank sheet")
	scholar.stats["stamina"][1] = 100
	knowledge_check(diary.commit_written_chapter(scholar, "basic_tools", sheet) && diary.has_research_chapter("basic_tools") && QDELETED(sheet) && scholar.stats["stamina"][1] == 100 - BOOK_WRITE_STAMINA(0), "writing a known node uses a sheet and stamina")
	var/obj/item/weapon/paper/spare = new(locate(6,6,1))
	knowledge_check(!diary.commit_written_chapter(novice, "basic_tools", spare) && !diary.commit_written_chapter(scholar, "steelmaking", spare), "only known, unwritten nodes can be written")
	scholar.stats["stamina"][1] = 1
	var/obj/item/weapon/book/tired = new(locate(6,6,1))
	knowledge_check(!tired.commit_written_chapter(scholar, "basic_tools", spare) && !QDELETED(spare), "too tired to write")
	scholar.stats["stamina"][1] = 100
	var/obj/item/weapon/paper/research_page/page = journal.tear_out_page("iron_tools", locate(6,6,1))
	knowledge_check(istype(page) && page.node_id == "iron_tools" && !journal.has_research_chapter("iron_tools") && page.holds_research_chapter("iron_tools"), "a ripped-out chapter becomes a studyable page")
	knowledge_check(journal.bind_loose_page(page) && journal.has_research_chapter("iron_tools"), "a torn chapter can be bound back in")
	qdel(page)
	qdel(spare)
	qdel(tired)
	diary.page_busy = TRUE
	knowledge_check(!("page_busy" in diary.get_saved_vars()), "a book's busy lock is never saved")

// The monk's older copy action consumes its input; it must not destroy a
// legacy master book or silently produce an ordinary book without its chapters.
/proc/check_monk_book_copy()
	var/turf/site = locate(6,6,1)
	var/mob/living/human/knowledge_fixture/monk = new(site)
	monk.religious_clergy = "Monks"
	var/obj/item/weapon/book/master = create_stone_age_master_book(site)
	var/obj/item/weapon/book/blank = new(site)
	var/obj/item/weapon/book/ordinary = new(site)
	ordinary.add_written_page("First page")
	ordinary.add_written_page("Second page")
	knowledge_check(blank.monk_copy_blank() && ordinary.monk_copy_source_allowed(), "a blank book and ordinary journal admit monk copying")
	knowledge_check(!master.monk_copy_blank() && !master.monk_copy_source_allowed(), "the authorless legacy master book is neither blank nor an ordinary copy source")
	ordinary.attackby(master, monk)
	knowledge_check(!QDELETED(master) && master.has_research_chapter("basic_tools"), "monk copying refuses to consume the legacy master book")
	master.attackby(blank, monk)
	knowledge_check(!QDELETED(blank) && !blank.research_chapter_list().len && master.has_research_chapter("basic_tools"), "monk copying refuses a chapterless copy and keeps both books")
	var/obj/item/weapon/book/unfinished = new(site)
	unfinished.add_research_work("basic_tools", 1)
	knowledge_check(!unfinished.monk_copy_blank() && !unfinished.monk_copy_source_allowed(), "unfinished research is protected in either copy direction")
	var/obj/item/weapon/book/node_book/manual = create_node_book(site, "basic_tools")
	var/obj/item/weapon/book/node_compendium/collection = new(site)
	collection.node_ids = list("basic_tools")
	knowledge_check(!manual.monk_copy_source_allowed() && !collection.monk_copy_source_allowed(), "recipe manuals and compendiums cannot be copied as ordinary books")
	manual.attackby(blank, monk)
	collection.attackby(blank, monk)
	knowledge_check(!QDELETED(blank) && manual.node_id == "basic_tools" && ("basic_tools" in collection.node_ids), "manual copy attempts leave the blank and knowledge intact")
	knowledge_check(!ordinary.monk_copy_blank(), "an authorless journal with writing is not a blank input")
	blank.page_busy = TRUE
	knowledge_check(!blank.monk_copy_blank() && !blank.monk_copy_source_allowed(), "a book under a timed page action is not copied or consumed")

// No clock (Val, 2026-11-10): book research starts at 5000 B.C. with no WW2
// floor and no auto-research; a capstone needs a book and a local scholar.
/proc/check_book_clock(obj/item/weapon/book/journal)
	var/old_age = map.age
	var/old_ordinal = map.ordinal_age
	var/old_auto = map.autoresearch
	var/list/old_flags = list()
	for (var/i = 1, i <= 9, i++)
		old_flags += map.vars["age[i]_done"]
	map.age = "5000 B.C."
	map.ordinal_age = 0
	map.autoresearch = TRUE
	map.apply_persistence_age_floor()
	knowledge_check(map.age == "5000 B.C." && map.ordinal_age == 0 && !map.autoresearch, "book research has no 1943 floor and no auto-research")
	var/datum/research_node/cap = get_research_node("bronze_working")
	journal.add_research_work("bronze_working", cap.cost_ticks)
	knowledge_check(map.ordinal_age == 0 && !journal.has_research_chapter("bronze_working"), "a capstone needs its prototype before it is finished")
	journal.add_research_work("bronze_working", 0, TRUE)
	knowledge_check(journal.has_research_chapter("bronze_working") && map.ordinal_age == 0, "finishing a capstone does not advance the era before anyone here has learned it")
	map.age = "1969"
	map.ordinal_age = 7
	map.age1_done = TRUE
	map.autoresearch = TRUE
	knowledge_check(map.start_book_research_world() && map.age == "5000 B.C." && !map.ordinal_age && !map.age1_done && !map.autoresearch, "a fresh book research world starts in the Stone Age")
	var/list/stone = stone_age_node_ids()
	var/stone_ok = stone.len >= 5 && ("basic_tools" in stone)
	for (var/node_id in stone)
		var/datum/research_node/SN = get_research_node(node_id)
		if (SN.era_tier > 0)
			stone_ok = FALSE
	knowledge_check(stone_ok, "the Stone Age set holds only era-0 nodes")
	var/mob/living/human/knowledge_fixture/founder = new(locate(5,5,1))
	var/obj/item/weapon/book/blank = founder.receive_founding_books()
	var/obj/item/weapon/writing_slate/slate = locate(/obj/item/weapon/writing_slate) in founder.contents
	knowledge_check(blank && blank.loc == founder && !blank.research_chapter_list().len && !blank.research_progress_map().len && slate, "a founder receives a blank book and a writing slate")
	knowledge_check(!founder.knows_recipe_node("basic_tools") && !crafting_node_allowed(founder, "basic_tools"), "founding alone does not grant Stone Age research")
	var/obj/structure/research_bench/starter = new(get_turf(founder))
	starter.book_place(blank, founder)
	starter.book_try_assign_node(founder, "basic_tools")
	knowledge_check(starter.assigned_node == "basic_tools" && starter.placed_book() == blank && founder.can_research_node_at(starter, "basic_tools", TRUE), "a new founder can start a root subject with the blank book and slate")
	// Emulate time spent at the bench without waiting out 60 research points.
	var/datum/research_node/root = get_research_node("basic_tools")
	knowledge_check(blank.add_research_work(root.id, root.cost_ticks, FALSE, founder) && blank.has_research_chapter(root.id), "bench work writes Basic Toolmaking into the starter book")
	knowledge_check(!founder.knows_recipe_node(root.id) && founder.can_learn_recipe_node(root.id), "the written chapter still must be studied")
	knowledge_check(founder.learn_recipe_node(root.id) && crafting_node_allowed(founder, root.id), "studying the researched chapter unlocks its crafting node")
	qdel(starter)
	map.age = old_age
	map.ordinal_age = old_ordinal
	map.autoresearch = old_auto
	for (var/i = 1, i <= 9, i++)
		map.vars["age[i]_done"] = old_flags[i]

// Each land's era follows its books (Val, 2026-11-12, 2026-11-23): with the
// capstone gone the land keeps its era for the return window, then falls one
// era per step; a later capstone that stays rises it one era per step.
/proc/check_era_loss()
	var/old_age = map.age
	var/old_ordinal = map.ordinal_age
	var/old_ready = persistence_player_restore_ready
	var/old_state = map.era_records_state
	persistence_player_restore_ready = TRUE
	map.age = "1013"
	map.ordinal_age = 2
	map.era_records_state = list()
	var/t = 100000
	var/obj/item/weapon/book/record = new(locate(4,6,1))
	knowledge_check(record in era_record_items, "new books join the era record list")
	record.research_chapters = "watermills"
	var/list/kept = list(record)
	var/mob/living/human/knowledge_fixture/keeper = new(locate(3, 6, 1))
	keeper.persistence_owner_ckey = "fixturekeeper"
	keeper.known_recipe_nodes = list("bronze_working", "watermills")
	keeper.sleeping = 1
	knowledge_check(surviving_era_record_tier(kept) == 2 && !map.check_era_records(kept, t) && !map.check_era_records(kept, t + 10 HOURS) && map.ordinal_age == 2 && isnull(map.era_record_clock("missing_since")), "a matching book and an offline sleeping scholar keep the era")
	keeper.known_recipe_nodes = list("bronze_working")
	knowledge_check(!map.check_era_records(kept, t) && map.era_record_clock("missing_since") == t, "an intact book and a scholar who knows a different capstone start the grace clock")
	keeper.known_recipe_nodes |= "watermills"
	knowledge_check(!map.check_era_records(kept, t + ERA_RECORD_RETURN_WINDOW - 600) && isnull(map.era_record_clock("missing_since")), "restoring the scholar before the deadline resets the clock")
	keeper.loc = null
	knowledge_check(!map.check_era_records(kept, t + ERA_RECORD_RETURN_WINDOW) && map.ordinal_age == 2, "an off-map scholar does not maintain the pair; the second loss starts a fresh window")
	knowledge_check(map.check_era_records(kept, t + 2 * ERA_RECORD_RETURN_WINDOW) && map.ordinal_age == 1, "the book alone does not prevent decline after the grace window")
	keeper.loc = locate(3, 6, 1)
	map.ordinal_age = 2
	map.age = "1013"
	map.era_records_state = list()
	var/obj/item/weapon/paper/research_page/torn = new(locate(4,6,1))
	torn.node_id = "watermills"
	var/obj/item/weapon/book/node_book/manual = create_node_book(locate(4,6,1), "watermills")
	var/obj/item/weapon/book/node_compendium/compendium = new(locate(4,6,1))
	compendium.node_ids = list("basic_tools", "watermills")
	knowledge_check(surviving_era_record_tier(list(torn)) == 2 && surviving_era_record_tier(list(manual)) == 2 && surviving_era_record_tier(list(compendium)) == 2, "torn chapters, manuals and compendiums count as records")
	var/obj/item/weapon/book/older = new(locate(4,6,1))
	older.research_chapters = "bronze_working"
	var/list/only_older = list(older)
	knowledge_check(!map.check_era_records(only_older, t) && !map.check_era_records(only_older, t + ERA_RECORD_RETURN_WINDOW - 600) && map.ordinal_age == 2, "the land keeps its era through the return window")
	knowledge_check(!map.check_era_records(kept, t + ERA_RECORD_RETURN_WINDOW - 300) && !map.check_era_records(only_older, t + ERA_RECORD_RETURN_WINDOW + 600) && map.ordinal_age == 2, "a copy brought back in time restarts the window")
	var/back = t + ERA_RECORD_RETURN_WINDOW + 600
	knowledge_check(map.check_era_records(only_older, back + ERA_RECORD_RETURN_WINDOW) && map.ordinal_age == 1 && map.age == "313 B.C." && !map.age2_done, "after the return window the land falls one era")
	knowledge_check(!map.check_era_records(only_older, back + ERA_RECORD_RETURN_WINDOW + 10 HOURS) && map.ordinal_age == 1, "an era whose written capstone and local scholar survive holds")
	var/list/nothing = list()
	map.ordinal_age = 2
	map.era_records_state = list()
	map.check_era_records(nothing, t)
	knowledge_check(map.check_era_records(nothing, t + ERA_RECORD_RETURN_WINDOW) && map.ordinal_age == 1, "with no records left the first era falls after the window")
	knowledge_check(!map.check_era_records(nothing, t + ERA_RECORD_RETURN_WINDOW + ERA_RECORD_STEP - 600) && map.ordinal_age == 1, "the next era waits a step")
	knowledge_check(map.check_era_records(nothing, t + ERA_RECORD_RETURN_WINDOW + ERA_RECORD_STEP) && map.ordinal_age == 0 && map.age == "5000 B.C.", "then the eras fall one a step")
	knowledge_check(!map.check_era_records(nothing, t + 50 HOURS) && map.ordinal_age == 0, "the Stone Age is never lost")
	map.era_records_state = list("missing_since" = "[t]", "last_step" = "[t]")
	knowledge_check(map.era_records_state["missing_since"] == "[t]" && map.era_record_clock("missing_since") == t, "the saved clocks read back")
	map.era_records_state = list()
	var/obj/item/weapon/book/later = new(locate(4,6,1))
	later.research_chapters = "gunpowder"
	var/list/arrived = list(later, older)
	map.ordinal_age = 1
	knowledge_check(surviving_era_record_tier(arrived) == 3 && !map.check_era_records(arrived, t) && !map.check_era_records(arrived, t + ERA_RECORD_SETTLE_TIME - 600) && map.ordinal_age == 1, "a later capstone carried in does nothing before it settles")
	knowledge_check(!map.check_era_records(only_older, t + ERA_RECORD_SETTLE_TIME - 300) && !map.check_era_records(arrived, t + ERA_RECORD_SETTLE_TIME + 600) && map.ordinal_age == 1, "a book taken away before it settles starts again")
	var/came = t + ERA_RECORD_SETTLE_TIME + 600
	var/eligible = came + ERA_RECORD_SETTLE_TIME
	knowledge_check(!map.check_era_records(arrived, eligible) && map.ordinal_age == 1, "even a settled capstone book cannot raise the land on its own")
	var/mob/living/human/knowledge_fixture/local_scholar = new(locate(3, 6, 1))
	local_scholar.persistence_owner_ckey = "fixturecapstone"
	local_scholar.known_recipe_nodes = list("watermills")
	knowledge_check(era_record_tier_for(list(record, later), era_local_capstone_subjects()) == 2, "an unmatched newer chapter does not hide the lower matched capstone")
	knowledge_check(!map.check_era_records(arrived, eligible) && map.ordinal_age == 1, "knowing a different capstone does not satisfy the written Gunpowder chapter")
	local_scholar.known_recipe_nodes = list("gunpowder")
	knowledge_check(!map.check_era_records(only_older, eligible) && map.ordinal_age == 1, "a scholar cannot advance the region without their capstone written here")
	local_scholar.loc = null
	map.set_era_record_clock("above_since", came)
	knowledge_check(!map.check_era_records(arrived, eligible) && map.ordinal_age == 1, "an off-map scholar cannot count")
	local_scholar.loc = locate(3, 6, 1)
	local_scholar.stat = DEAD
	knowledge_check(!map.check_era_records(arrived, eligible) && map.ordinal_age == 1, "a corpse cannot count even with the correct chapter")
	local_scholar.stat = CONSCIOUS
	knowledge_check(map.check_era_records(arrived, eligible) && map.ordinal_age == 2 && map.age == "1013", "a settled capstone and a local scholar who knows it raise the land one era")
	knowledge_check(!map.check_era_records(arrived, came + ERA_RECORD_SETTLE_TIME + ERA_RECORD_STEP - 600) && map.ordinal_age == 2, "the next era waits a step")
	local_scholar.loc = null
	knowledge_check(!map.check_era_records(arrived, eligible + ERA_RECORD_STEP) && map.ordinal_age == 2, "the scholar must be present for each step")
	local_scholar.loc = locate(3, 6, 1)
	knowledge_check(map.check_era_records(arrived, eligible + ERA_RECORD_STEP) && map.ordinal_age == 3, "the land reaches the written capstone's era once the scholar is back")
	knowledge_check(!map.check_era_records(arrived, came + 50 HOURS) && map.ordinal_age == 3, "never past the book's era")
	knowledge_check(surviving_era_record_tier(list(later, record)) == 3 && !map.check_era_records(list(later), came + 60 HOURS) && map.ordinal_age == 3, "the matched capstone continues to maintain the era")
	map.ordinal_age = 2
	map.era_records_state = list()
	map.persistence = FALSE
	map.check_era_records(nothing, t)
	knowledge_check(!map.check_era_records(nothing, t + 50 HOURS) && map.ordinal_age == 2, "round maps never lose an era")
	map.persistence = TRUE
	map.book_research = FALSE
	map.check_era_records(nothing, t)
	knowledge_check(!map.check_era_records(nothing, t + 50 HOURS) && map.ordinal_age == 2, "worlds without book research never lose an era")
	map.book_research = TRUE
	persistence_player_restore_ready = FALSE
	knowledge_check(!map.check_era_records(nothing, t) && !map.check_era_records(nothing, t + 50 HOURS) && map.ordinal_age == 2 && !map.era_records_state.len, "no clock starts before the world has finished loading")
	persistence_player_restore_ready = TRUE
	var/old_enabled = shard_group.enabled
	var/old_region = shard_group.region
	var/old_mainland = shard_group.mainland
	var/old_peers = shard_group.peers
	shard_group.enabled = TRUE
	shard_group.region = "fixture_region"
	shard_group.mainland = "fixture_mainland"
	shard_group.peers = list("fixture_mainland" = list("state" = "UP", "ordinal_age" = 2))
	map.era_records_state = list()
	map.check_era_records(nothing, t)
	knowledge_check(map.check_era_records(nothing, t + ERA_RECORD_RETURN_WINDOW) && map.ordinal_age == 1, "a land falls below its mainland's era without books of its own")
	knowledge_check(!shard_group.follow_mainland_epoch(5) && map.ordinal_age == 1, "with book research a land never follows the mainland's era")
	shard_group.enabled = old_enabled
	shard_group.region = old_region
	shard_group.mainland = old_mainland
	shard_group.peers = old_peers
	qdel(keeper)
	map.ordinal_age = 1
	map.era_records_state = list("missing_since" = "[t]")
	var/obj/item/weapon/book/rewrite = new(locate(4,6,1))
	knowledge_check(rewrite.add_research_chapter("watermills") && map.ordinal_age == 1, "copying a chapter with no matching scholar cannot bypass the periodic gate")
	local_scholar.known_recipe_nodes = list("watermills")
	var/obj/item/weapon/book/off_map_rewrite = new
	knowledge_check(off_map_rewrite.add_research_chapter("watermills") && map.ordinal_age == 1, "an off-map book cannot trigger immediate advancement")
	qdel(off_map_rewrite)
	var/obj/item/weapon/book/local_rewrite = new(locate(4,6,1))
	knowledge_check(local_rewrite.add_research_chapter("watermills") && map.ordinal_age == 1, "copying, printing or rewriting a chapter cannot jump the era without waiting on the periodic clock")
	qdel(local_rewrite)
	var/obj/item/weapon/book/local_discovery = new(locate(4,6,1))
	local_scholar.known_recipe_nodes = list("resource_processing", "iron_smithing")
	knowledge_check(local_discovery.add_research_chapter("watermills", TRUE, local_scholar) && local_scholar.knows_recipe_node("watermills") && map.ordinal_age == 2 && map.age == "1013" && isnull(map.era_record_clock("missing_since")), "discovering a capstone teaches its inventor and advances the land immediately")
	qdel(local_discovery)
	qdel(local_scholar)
	map.ordinal_age = 2
	qdel(rewrite)
	knowledge_check(!(rewrite in era_record_items), "destroyed books leave the era record list")
	qdel(record)
	qdel(torn)
	qdel(manual)
	qdel(compendium)
	qdel(later)
	qdel(older)
	map.age = old_age
	map.ordinal_age = old_ordinal
	map.era_records_state = old_state
	persistence_player_restore_ready = old_ready

// With book research a fabricator lists what its user knows, even when the
// faction never researched it (review finding, 2026-11-10).
/proc/check_book_fabricator()
	var/datum/factory_recipe/R = null
	var/list/recipes = factory_get_recipes()
	for (var/name in recipes)
		var/datum/factory_recipe/candidate = recipes[name]
		if (candidate.tier == 1 && valid_recipe_node_id(candidate.node))
			R = candidate
			break
	var/obj/structure/factory_fabricator/F = new(locate(2,6,1))
	F.tier = 3
	var/mob/living/human/knowledge_fixture/worker = new(locate(2,7,1))
	worker.civilization = "none"
	var/before = R && !(R.name in F.available_recipes("none", worker))
	worker.known_recipe_nodes = list(R ? R.node : "basic_tools")
	knowledge_check(before && (R.name in F.available_recipes("none", worker)), "a fabricator lists recipes its user has learned")
	qdel(F)
	qdel(worker)

// Region travel carries scholarship (review finding, 2026-11-10).
/proc/check_scholarship_travel(mob/living/human/scholar)
	var/old_owner = scholar.persistence_owner_ckey
	scholar.persistence_owner_ckey = "fixturescholar"
	var/list/P = region_travel_decode(scholar.region_travel_payload(list()))
	scholar.persistence_owner_ckey = old_owner
	knowledge_check(P && P["v"] == 3 && region_travel_scholarship_valid(P["scholarship"]), "a scholar travels with version 3 and their scholarship")
	knowledge_check(P && P["scholarship"]["engineering"] == scholar.scholar_level("engineering") && P["scholarship"]["mathematics"] == scholar.scholar_level("mathematics"), "the payload carries each discipline's level")
	knowledge_check(!region_travel_scholarship_valid(list("bogus" = 5)) && !region_travel_scholarship_valid(list("engineering" = 500)) && !region_travel_scholarship_valid(list()), "travelling scholarship is validated")
	if (P)
		P["v"] = 2
		knowledge_check(!region_travel_decode(json_encode(P)), "an older payload version can't smuggle scholarship")

// Reading a book sorts its chapters (Val, 2026-11-11): what the reader can
// study now, then what needs groundwork, then what they already know.
/proc/check_chapter_sorting(mob/living/human/scholar, mob/living/human/novice)
	var/obj/item/weapon/book/shelf = new(locate(6,6,1))
	shelf.research_chapters = "iron_tools;basic_tools"
	var/tools_name = get_research_node("basic_tools").name
	var/iron_name = get_research_node("iron_tools").name
	var/list/novice_choices = chapter_reading_choices(novice, shelf.research_chapter_list())
	knowledge_check(novice_choices.len == 2 && novice_choices[1] == "Study: [tools_name]" && novice_choices[2] == "Needs groundwork: [iron_name]" && novice_choices[novice_choices[1]] == "basic_tools", "a novice sees the chapter they can study first and the locked one after")
	var/list/scholar_choices = chapter_reading_choices(scholar, shelf.research_chapter_list())
	knowledge_check(scholar_choices.len == 2 && scholar_choices[1] == "Study: [iron_name]" && scholar_choices[2] == "Known: [tools_name]", "a known chapter sorts after the new one")
	var/list/lines = chapter_reading_summary(scholar, shelf.research_chapter_list())
	knowledge_check(lines.len == 2 && findtext(lines[1], "new to you: [iron_name]") && findtext(lines[2], "already know: [tools_name]"), "examining the book splits new and known chapters")
	qdel(shelf)

// Stopping part-way through a chapter keeps the part read (Val, 2026-11-11).
/proc/check_study_progress(mob/living/human/scholar, mob/living/human/novice)
	var/iron_name = get_research_node("iron_tools").name
	knowledge_check(!scholar.study_fraction("iron_tools") && scholar.study_time_left("iron_tools", 1000) == 1000, "an unread chapter takes the full time")
	scholar.note_study_progress("iron_tools", 0.4)
	knowledge_check(scholar.study_percent("iron_tools") == 40 && scholar.study_time_left("iron_tools", 1000) == 600, "a chapter read part-way takes only the rest of the time")
	var/obj/item/weapon/book/shelf = new(locate(6,6,1))
	shelf.research_chapters = "iron_tools"
	var/list/choices = chapter_reading_choices(scholar, shelf.research_chapter_list())
	knowledge_check(choices.len == 1 && choices[1] == "Continue: [iron_name] (40% read)" && choices[choices[1]] == "iron_tools", "the book offers to continue a chapter read part-way")
	var/list/novice_choices = chapter_reading_choices(novice, shelf.research_chapter_list())
	knowledge_check(novice_choices.len == 1 && novice_choices[1] == "Needs groundwork: [iron_name]", "another reader keeps their own progress")
	var/list/book_data = shelf.research_book_ui_data(scholar)
	var/list/rows = book_data["chapters"]
	var/list/row = rows.len ? rows[1] : list()
	knowledge_check(row["read_percent"] == 40, "the book window shows how far the reader got")
	qdel(shelf)
	scholar.note_study_progress("field_defenses", 5)
	knowledge_check(scholar.study_fraction("field_defenses") > 0.99 && scholar.study_fraction("field_defenses") < 1 && scholar.study_percent("field_defenses") == 99, "reading progress never finishes a chapter by itself")
	scholar.note_study_progress("field_defenses", 0)
	knowledge_check(!("field_defenses" in scholar.study_progress), "zero progress is dropped")
	scholar.note_study_progress("field_defenses", 0.25)
	scholar.note_study_progress("digital_computing", 0.9983333)
	var/list/cleaned = clean_study_progress(list("iron_tools" = 0.5, "bogus" = 0.5, "basic_tools" = 2, "field_defenses" = "x"))
	knowledge_check(cleaned.len == 1 && cleaned["iron_tools"] == 0.5, "restored reading progress is validated")
	var/old_owner = scholar.persistence_owner_ckey
	scholar.persistence_owner_ckey = "fixturescholar"
	var/list/P = region_travel_decode(scholar.region_travel_payload(list()))
	scholar.persistence_owner_ckey = old_owner
	knowledge_check(P && islist(P["reading"]) && abs(P["reading"]["iron_tools"] - 0.4) < 0.001 && abs(P["reading"]["field_defenses"] - 0.25) < 0.001, "reading progress travels between regions")
	if (P)
		P["reading"] = list("bogus" = 0.5)
		knowledge_check(!region_travel_decode(json_encode(P)), "travelling reading progress is validated")
