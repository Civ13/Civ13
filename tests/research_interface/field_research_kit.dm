// The field research kit on production source: folding, inspecting with
// the case in hand, crossing to another region, setting up. Client presence and
// action waits are isolated. run.py --game field_research_kit.dm
var/interface_failures = 0
var/interface_wait_result = TRUE
var/interface_wait_count = 0
var/interface_dark = FALSE
/obj/structure/research_bench/research_lit()
	return !interface_dark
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
/mob/living/human/interface_fixture/reading_light_problem()
	return interface_dark ? "It's too dark." : null
/mob/living/human/interface_fixture/can_use_hands()
	return TRUE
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
/proc/interface_wait(mob/living/human/H, delay, atom/target)
	interface_wait_count++
	return interface_wait_result
/proc/interface_check(condition, label)
	if(!condition) interface_failures++
	world.log << "[condition ? "PASS" : "FAIL:"] [label]"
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
		field_kit_checks()
	catch(var/exception/e)
		interface_failures++
		world.log << "FAIL: exception [e] [e.file]:[e.line]"
	var/list/params = islist(world.params) ? world.params : params2list(world.params)
	text2file(json_encode(list("failures" = interface_failures, "commit" = params["tested_commit"], "byond_build" = world.byond_build)), "result.json")
	shutdown()

/proc/field_kit_checks()
	var/subject = "basic_tools"
	var/mob/living/human/interface_fixture/H = new(locate(5,5,1))
	H.real_name = "Ines"
	H.name = "Ines"
	H.dir = NORTH
	// --- Set up empty, filled, folded ---
	var/obj/item/weapon/storage/backpack/field_research_kit/F = new(H)
	H.hold(F)
	interface_check(!F.inspection_node(), "an empty case has nothing to inspect for")
	var/obj/structure/research_bench/P = F.set_up_bench(H)
	interface_check(P && P.loc == locate(5,6,1) && QDELETED(F) && !H.l_hand && !H.r_hand, "the bench stands in front of its owner and the case is gone")
	interface_check(P.type == /obj/structure/research_bench && P.density && P.anchored, "it is the ordinary bench, standing fast")
	var/obj/structure/research_bench/adminbench/debug = new(locate(6,5,1))
	interface_check(!debug.fold_up(H) && !QDELETED(debug), "the debug bench stays where it is")
	qdel(debug)
	var/obj/item/weapon/book/draft = new(H)
	draft.name = "draft"
	var/obj/item/weapon/book/second = new(H)
	var/obj/item/weapon/pen/pencil/pencil = new(H)
	P.book_place(draft, H)
	P.book_place(second, H)
	P.rest_writing_tool(pencil, H)
	P.book_try_assign_node(H, subject)
	P.set_supply_map(list("engineering" = 4))
	interface_check(P.assigned_node == subject, "it takes books and a subject")
	P.writing = TRUE
	interface_check(!P.fold_up(H) && !QDELETED(P), "it can't be folded under someone who is writing")
	P.writing = FALSE
	interface_wait_result = FALSE
	interface_check(!P.fold_up(H) && P.placed_book() == draft, "an interrupted fold changes nothing")
	interface_wait_result = TRUE
	F = P.fold_up(H)
	interface_check(F && QDELETED(P) && !(P in research_benches) && H.item_is_in_hands(F), "folded, it is in hand and off the bench list")
	interface_check(F.packed_book() == draft && draft.loc == F && second.loc == F && pencil.loc == F && F.assigned_node == subject, "the case keeps both books in order, the pencil and the subject")

	// --- Worn like a backpack, holding only what a bench takes ---
	interface_check((F.slot_flags & SLOT_BACK) && istype(F, /obj/item/weapon/storage/backpack), "it is worn on the back in place of a backpack")
	var/fits_in = 0
	for(var/bag_type in typesof(/obj/item/weapon/storage/backpack) - typesof(/obj/item/weapon/storage/backpack/field_research_kit))
		var/obj/item/weapon/storage/bag = new bag_type(locate(8,1,1))
		if(bag.can_be_inserted(F, TRUE))
			fits_in++
			world.log << "it fits in [bag_type]"
		qdel(bag)
	interface_check(!fits_in, "no backpack holds it")
	var/obj/item/weapon/paper/sheet = new(H)
	var/obj/item/stack/material/wood/planks = new(H)
	var/obj/item/weapon/pen/spare = new(H)
	var/obj/item/clothing/under/clothes = new(H)
	var/obj/item/weapon/paper/letter = new(H)
	letter.info = "Dear Tom"
	interface_check(F.can_be_inserted(sheet) && F.can_be_inserted(planks) && F.can_be_inserted(spare), "it takes blank paper, building material and pens")
	interface_check(!F.can_be_inserted(clothes) && !F.can_be_inserted(letter), "it takes no clothes and no written letter")
	for(var/obj/item/I in list(sheet, planks, spare))
		F.handle_item_insertion(I, TRUE)
	H.back = F
	H.l_hand = null
	H.r_hand = null
	interface_check(find_active_draft_book(H, subject) == draft, "worn, deeds go into its book too")
	H.back = null
	H.hold(F)
	P = F.set_up_bench(H)
	interface_check(P?.placed_books().len == 2 && P.placed_book() == draft && P.resting_tool() == pencil && P.contents.len == 3, "set up, the bench holds its books and one writing tool")
	interface_check(sheet.loc == P.loc && planks.loc == P.loc && spare.loc == P.loc, "and the rest lies on top")
	clothes.forceMove(P.loc)
	F = P.fold_up(H)
	interface_check(sheet.loc == F && planks.loc == F && spare.loc == F && clothes.loc == locate(5,6,1), "folding takes back what a bench uses and leaves the clothes")
	interface_check(F.packed_book() == draft && F.assigned_node == subject, "with the research book still first")
	for(var/obj/item/I in list(sheet, planks, spare, clothes, letter))
		qdel(I)

	// --- Inspecting on the spot ---
	var/obj/structure/component_workbench/work = new(locate(5,4,1))
	var/obj/structure/writing_desk/desk = new(locate(4,5,1))
	interface_check(!research_inspectable(H, desk, subject) && findtext(F.inspection_refusal(desk), "nothing to do with"), "a thing of another subject is turned down by name")
	interface_wait_result = FALSE
	interface_check(!F.inspect_with(H, work) && !draft.research_ticks(subject) && research_inspectable(H, work, subject), "an interrupted inspection earns nothing and can be tried again")
	interface_wait_result = TRUE
	interface_dark = TRUE
	var/dark_waits = interface_wait_count
	interface_check(!F.inspect_with(H, work) && interface_wait_count == dark_waits && !draft.research_ticks(subject), "an inspection can't start in the dark")
	interface_dark = FALSE
	interface_wait_result = TRUE
	interface_check(F.resolve_attackby(work, H) && draft.research_ticks(subject) == 35, "clicking a structure of the subject writes 35 points into the book inside ([draft.research_ticks(subject)])")
	interface_check(milestone_state_for(subject, H) >= 1, "and counts as physical contact")
	interface_check(!F.inspect_with(H, work) && draft.research_ticks(subject) == 35 && findtext(F.inspection_refusal(work), "already inspected"), "the same kind pays once")
	interface_check(find_active_draft_book(H, subject) == draft, "deeds done with the case in hand go into its book")
	var/obj/structure/component_workbench/far_work = new(locate(1,1,1))
	H.contact_nodes = null
	interface_check(!F.inspect_with(H, far_work) && draft.research_ticks(subject) == 35, "a structure out of reach can't be inspected")

	var/obj/structure/research_bench/other = new(locate(2,2,1))
	var/obj/item/weapon/book/other_book = new(H)
	other.book_place(other_book, H)
	other.book_try_assign_node(H, subject)
	other.attackby(F, H)
	interface_check(!QDELETED(F) && F.packed_book() == draft && !other_book.research_ticks(subject), "another bench never takes the case apart as a sample")
	qdel(other)

	// --- Carried to another region ---
	map.ordinal_age = 3
	var/list/record = region_travel_generic_capture(F)
	map.ordinal_age = 1
	interface_check(islist(record), "the case may cross between regions")
	interface_check(!region_travel_bag_kind(F) && copytext(region_travel_worn_kind(F), 1, 6) == "item:", "worn, it travels whole instead of as a plain bag")
	record = json_decode(json_encode(record))
	var/obj/item/weapon/storage/backpack/field_research_kit/crossed = region_travel_generic_build(record, H)
	var/obj/item/weapon/book/crossed_book = crossed?.packed_book()
	interface_check(crossed && crossed.contents.len == 3 && crossed_book?.name == "draft" && crossed_book.research_ticks(subject) == 35 && crossed.assigned_node == subject, "it arrives with its books, pencil, points and subject")
	H.empty_hands()
	H.hold(crossed)
	qdel(F)
	P = crossed.set_up_bench(H)
	interface_check(P && P.bench_tier() == 3 && P.supply_points("engineering") == 4 && P.resting_tool() && P.placed_books().len == 2 && P.placed_book() == crossed_book, "set up again it keeps its age, supplies, pencil and book order")
	interface_check(crossed_book.loc == P && !QDELETED(crossed_book), "deleting the case leaves the books on the bench")
	map.ordinal_age = 0

	// --- The bench's own button skips kinds already inspected ---
	H.contact_nodes = null
	qdel(far_work)
	new /obj/structure/researchdesk(locate(6,6,1))
	interface_check(P.inspect_nearby_structure(H), "Inspect Nearby Structure takes the first kind")
	interface_check(P.inspect_nearby_structure(H), "and pressed again it moves on to another kind nearby")
	var/waits = interface_wait_count
	while(P.inspect_nearby_structure(H) && interface_wait_count < waits + 5)
	waits = interface_wait_count
	H.contact_nodes[subject] |= list("inspect:[/obj/structure/component_workbench]", "inspect:[/obj/structure/researchdesk]")
	interface_check(!P.inspect_nearby_structure(H) && interface_wait_count == waits, "with every kind done it says so without a wait")

	// --- No room, and faction research ---
	F = P.fold_up(H)
	var/obj/structure/writing_desk/block = new(locate(5,6,1))
	interface_check(!F.set_up_bench(H) && !QDELETED(F), "it needs a free tile in front")
	qdel(block)
	map.book_research = FALSE
	map.recipe_books = FALSE
	H.civilization = "Ashvale"
	var/list/made = list()
	for(var/i in 1 to map.get_bench_cap("Ashvale"))
		var/obj/structure/research_bench/B = new(locate(8,8,1))
		B.faction = "Ashvale"
		made += B
	interface_check(!F.set_up_bench(H) && !QDELETED(F), "under faction research it can't go past the faction's bench limit")
	qdel(made[1])
	P = F.set_up_bench(H)
	interface_check(P?.faction == "Ashvale", "and once there is room it belongs to the faction")
	H.civilization = "Other"
	interface_check(P && !P.fold_up(H) && !QDELETED(P), "another faction can't carry it off")
	map.book_research = TRUE
	map.recipe_books = TRUE
