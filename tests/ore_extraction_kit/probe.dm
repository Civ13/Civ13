// Extraction kit on ore stacks (code/modules/1713/ores.dm, aluminium.dm):
// each use purifies ONE ore into the 5-unit kit and leaves the rest of the
// stack. A player report had a stack of 50 iron give 5 units and vanish.
// The production attackby bodies run; only the do_after wait is replaced.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/ore_kit_probe/New()
	return
/mob/living/human/ore_kit_probe/New()
	return
/mob/living/human/ore_kit_probe/getStatCoeff(statname)
	return 1
var/ore_kit_failures = 0
var/ore_kit_runtime_error = FALSE
var/ore_kit_wait_ok = TRUE
var/ore_kit_waits = 0
/proc/ore_kit_check(condition, label)
	if (!condition)
		ore_kit_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	ore_kit_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/obj/item/stack/ore/kit_wait(mob/living/human/H, delay)
	ore_kit_waits++
	return ore_kit_wait_ok

/proc/ore_kit_stack(path, amount, turf/T)
	var/obj/item/stack/ore/O = new path(T)
	O.amount = amount
	O.update_icon()
	return O

/proc/ore_kit_checks(mob/living/human/H, turf/T)
	// The reported case: a full stack of iron.
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/K = new(T)
	var/obj/item/stack/ore/iron/I = ore_kit_stack(/obj/item/stack/ore/iron, 50, T)
	I.attackby(K, H)
	ore_kit_check(!QDELETED(I) && I.amount == 49, "a stack of 50 iron loses one ore per use ([I.amount] left)")
	ore_kit_check(K.reagents.get_reagent_amount("iron") == 5, "and the kit gets 5 iron")
	I.attackby(K, H)
	ore_kit_check(I.amount == 49 && K.reagents.total_volume == 5, "a full kit takes nothing more from the stack")
	K.reagents.clear_reagents()
	ore_kit_wait_ok = FALSE
	I.attackby(K, H)
	ore_kit_wait_ok = TRUE
	ore_kit_check(I.amount == 49 && K.reagents.total_volume == 0, "an interrupted purification takes no ore")
	for (var/i in 1 to 3)
		K.reagents.clear_reagents()
		I.attackby(K, H)
	ore_kit_check(I.amount == 46 && K.reagents.get_reagent_amount("iron") == 5, "three more uses take three more ore ([I.amount] left)")
	// The last ore of a stack is used up.
	K.reagents.clear_reagents()
	var/obj/item/stack/ore/iron/last = ore_kit_stack(/obj/item/stack/ore/iron, 1, locate(6, 5, 1))
	last.attackby(K, H)
	ore_kit_check(last.amount == 0 && K.reagents.get_reagent_amount("iron") == 5, "a single ore is used up for its 5 units ([last.amount], [K.reagents.total_volume])")
	qdel(I)
	// The pile sprite follows the smaller stack.
	K.reagents.clear_reagents()
	var/obj/item/stack/ore/iron/pile = ore_kit_stack(/obj/item/stack/ore/iron, 13, locate(7, 5, 1))
	var/big_state = pile.icon_state
	pile.attackby(K, H)
	ore_kit_check(pile.amount == 12 && pile.icon_state == "ore_iron[pile_suffix(12, list(13, 25, 37))]" && pile.icon_state != big_state, "the pile sprite shrinks with the stack ([big_state] -> [pile.icon_state])")
	qdel(pile)
	// Every ore the kit purifies keeps the rest of its stack.
	var/list/kinds = list(
		/obj/item/stack/ore/iron_sponge = "iron", /obj/item/stack/ore/iron_pig = "iron",
		/obj/item/stack/ore/silver = "silver", /obj/item/stack/ore/gold = "gold",
		/obj/item/stack/ore/copper = "copper", /obj/item/stack/ore/tin = "tin",
		/obj/item/stack/ore/zinc = "zinc", /obj/item/stack/ore/saltpeter = "potassium",
		/obj/item/stack/ore/coal = "carbon", /obj/item/stack/ore/charcoal = "charcoal",
		/obj/item/stack/ore/sulphur = "sulfur", /obj/item/stack/ore/lead = "lead",
		/obj/item/stack/ore/bauxite = "aluminum", /obj/item/stack/ore/uranium = "uranium")
	for (var/path in kinds)
		K.reagents.clear_reagents()
		var/obj/item/stack/ore/O = ore_kit_stack(path, 20, T)
		O.attackby(K, H)
		ore_kit_check(!QDELETED(O) && O.amount == 19 && K.reagents.get_reagent_amount(kinds[path]) > 0 && K.reagents.total_volume == 5, "[path]: 20 ore leave 19 and 5 units ([QDELETED(O) ? "gone" : O.amount], [K.reagents.total_volume])")
		qdel(O)

// Combining mined stacks must keep the rough diamond sprite at every pile threshold.
/proc/ore_kit_check_diamond_piles(mob/living/human/H, turf/T)
	usr = H
	var/obj/item/stack/ore/diamond/diamonds = new(H, 12, FALSE)
	H.r_hand = diamonds
	for (var/size in list(13, 25, 37))
		var/obj/item/stack/ore/diamond/find = new(T, size - diamonds.amount, FALSE)
		find.attackby(diamonds, H)
		ore_kit_check(diamonds.amount == size && diamonds.icon_state == "ore_diamond" && (diamonds.icon_state in icon_states(diamonds.icon)), "combined [size] diamonds show the rough diamond sprite ([diamonds.icon_state])")

// Count redraws while retaining the production ore sprite selection.
/obj/item/stack/ore/iron/var/tmp/probe_draws = 0
/obj/item/stack/ore/iron/update_icon()
	probe_draws++
	return ..()

// Use the ordinary click entry point, with a real ore in the human's active hand.
/proc/ore_stack_click_case(mob/living/human/H, turf/site, ground_count, hand_count, expected_ground, expected_hand)
	usr = H
	var/obj/item/stack/ore/iron/ground = new(site, ground_count, FALSE)
	var/obj/item/stack/ore/iron/held = new(H, hand_count, FALSE)
	H.hand = FALSE
	H.r_hand = held
	ore_kit_check(H.get_active_hand() == held && ground.loc == site, "click uses a held iron stack on ground iron")
	ore_kit_check(ground.icon_state == "ore_iron[pile_suffix(ground_count, list(13, 25, 37))]" && held.icon_state == "ore_iron[pile_suffix(hand_count, list(13, 25, 37))]", "new iron displays the supplied ground and held quantities")
	var/ground_icon = ground.icon_state
	var/hand_icon = held.icon_state
	// Snapshot the entire native appearance, including the position and overlays.
	var/ground_appearance = ground.appearance
	var/hand_appearance = held.appearance
	var/ground_draws = ground.probe_draws
	var/hand_draws = held.probe_draws
	if (ground_count == ground.max_amount)
		ground.maxhealth = 10
		ground.health = 7
		held.maxhealth = 9
		held.health = 4
	var/ground_health = ground.health
	var/hand_health = held.health
	var/ground_maxhealth = ground.maxhealth
	var/hand_maxhealth = held.maxhealth
	H.next_click = world.time - 1
	H.next_move = world.time
	H.ClickOn(ground, "left=1;icon-x=16;icon-y=16")
	var/ground_unchanged = ground.appearance == ground_appearance
	var/hand_unchanged = held.appearance == hand_appearance
	world.log << "Iron click ground [ground_count]/[ground_icon] -> [ground.amount]/[ground.icon_state], hand [hand_count]/[hand_icon] -> [held.amount]/[held.icon_state], appearances unchanged [ground_unchanged]/[hand_unchanged], health [json_encode(list(ground_health, hand_health))] -> [json_encode(list(ground.health, held.health))]"
	ore_kit_check(ground.amount == expected_ground && held.amount == expected_hand, "transfer leaves [expected_ground] on ground and [expected_hand] in hand")
	ore_kit_check(ground.health == ground_health && held.health == hand_health && ground.maxhealth == ground_maxhealth && held.maxhealth == hand_maxhealth, "click preserves both items' condition")
	var/ground_suffix = pile_suffix(ground.amount, list(13, 25, 37))
	var/hand_suffix = pile_suffix(held.amount, list(13, 25, 37))
	ore_kit_check(ground.icon_state == "ore_iron[ground_suffix]" && held.icon_state == "ore_iron[hand_suffix]", "both stacks display their current size")
	if (expected_ground == ground_count)
		ore_kit_check(ground.probe_draws == ground_draws && held.probe_draws == hand_draws, "a refused transfer redraws neither stack")
		ore_kit_check(ground_unchanged && hand_unchanged, "refused transfer leaves both appearances alone")
	else
		ore_kit_check(ground.probe_draws == ground_draws + 1 && held.probe_draws == hand_draws + 1, "a partial transfer redraws each stack once")
		ore_kit_check(ground.icon_state != ground_icon && held.icon_state != hand_icon, "a partial transfer crossing both thresholds changes both icons")
	ground_appearance = ground.appearance
	hand_appearance = held.appearance
	H.examinate(ground)
	item_pile_flush()
	var/list/options = item_pile_options(H, site)
	ore_kit_check(options.len && ground.mouse_opacity, "ground iron is available for menu selection")
	ore_kit_check(ground.appearance == ground_appearance && held.appearance == hand_appearance && ground.amount == expected_ground && held.amount == expected_hand && ground.health == ground_health && held.health == hand_health, "Examine and menu enumeration preserve appearance, quantity and condition")
	H.r_hand = null
	qdel(held)
	qdel(ground)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/ore_kit_probe
		map.ordinal_age = 5
		populate_material_list()
		var/turf/T = locate(5, 5, 1)
		var/mob/living/human/ore_kit_probe/H = new(locate(5, 6, 1))
		H.a_intent = I_HELP
		ore_kit_check(!world.port, "fixture has no listening port")
		config = new
		ore_stack_click_case(H, T, 39, 50, 39, 50)
		ore_stack_click_case(H, T, 50, 32, 50, 32)
		ore_stack_click_case(H, T, 39, 32, 21, 50)
		// The roll happens on first spawn (on_runtime_spawn); an amount asked for keeps that amount.
		var/obj/item/stack/ore/uranium/random/find = new(locate(10, 10, 1), 0, FALSE)
		ore_kit_check(find.amount >= 1 && find.amount <= 25 && find.icon_state == "[initial(find.icon_state)][pile_suffix(find.amount, list(13, 25, 37))]", "random uranium draws its final rolled amount")
		var/obj/item/stack/ore/uranium/random/asked = new(locate(11, 10, 1), 40, FALSE)
		ore_kit_check(asked.amount == 40 && asked.icon_state == "[initial(asked.icon_state)][pile_suffix(asked.amount, list(13, 25, 37))]", "random uranium keeps an amount asked for")
		ore_kit_checks(H, T)
		ore_kit_check_diamond_piles(H, T)
	catch(var/exception/e)
		ore_kit_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ore_kit_failures, "runtime_error" = ore_kit_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
