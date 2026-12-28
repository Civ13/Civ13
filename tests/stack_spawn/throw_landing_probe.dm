// Native throw and final pile quantities. Run with tests/ecology_spawning/run_linux.py . tests/stack_spawn/throw_landing_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 2
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/stack_landing_probe/New()
	return
var/landing_failures = 0
var/landing_runtime_error = FALSE
/proc/landing_check(condition, label)
	if (!condition)
		landing_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	landing_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/stack_landing_probe
		start_timers()
		landing_checks()
	catch(var/exception/e)
		landing_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = landing_failures, "runtime_error" = landing_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/finish_probe_flight(process/throwing/P, obj/item/stack/S)
	for (var/i = 1 to 24)
		if (!(S in thrown_list))
			break
		P.current_list = list(S)
		P.fire()
	sleep(3)

/proc/landing_checks()
	var/mob/living/human/H = new(locate(3, 4, 1))
	var/turf/landing = locate(7, 4, 1)
	var/process/throwing/P = new
	P.priority = PROCESS_PRIORITY_VERY_HIGH
	var/obj/item/stack/ore/iron/path_pile = new(locate(5, 4, 1), 3, FALSE)
	var/obj/item/stack/ore/iron/upper = new(locate(7, 4, 2), 4, FALSE)
	var/obj/item/weapon/storage/backpack/bag = new(landing)
	var/obj/item/stack/ore/iron/stored = new(bag, 5, FALSE)
	var/obj/item/stack/ore/iron/pile = new(landing, 10, FALSE)
	var/obj/item/stack/ore/iron/thrown = new(H, 11, FALSE)
	H.put_in_active_hand(thrown)
	usr = H
	H.throw_item(landing)
	landing_check((thrown in thrown_list) && H.get_active_hand() != thrown, "ordinary human throw releases held ore into flight")
	finish_probe_flight(P, thrown)
	landing_check(QDELETED(thrown) && pile.amount == 21, "11 thrown onto 10 leaves a single 21-unit pile")
	landing_check(path_pile.amount == 3 && upper.amount == 4 && stored.amount == 5 && stored.loc == bag, "path, other z-level and stored ore stay separate")
	landing_check(pile.icon_state == "ore_iron[pile_suffix(21, list(13,25,37))]", "merged ore displays its new quantity")
	var/obj/item/stack/ore/iron/overflow = new(H.loc, 50, FALSE)
	overflow.throw_at(landing, 12, 2, H)
	finish_probe_flight(P, overflow)
	landing_check(pile.amount == 50 && overflow.loc == landing && overflow.amount == 21, "a full thrown stack fills 29 available places and leaves 21")
	landing_check(overflow.icon_state == "ore_iron[pile_suffix(21, list(13,25,37))]", "remainder displays its new quantity")
	overflow.forceMove(null)
	qdel(overflow)
	var/obj/item/stack/ore/iron/refused = new(H.loc, 8, FALSE)
	refused.throw_at(landing, 12, 2, H)
	finish_probe_flight(P, refused)
	landing_check(pile.amount == 50 && refused.loc == landing && refused.amount == 8, "a full receiving pile accepts nothing")
	var/turf/empty = locate(8, 6, 1)
	var/obj/item/stack/ore/iron/solo = new(locate(4, 6, 1), 13, FALSE)
	solo.throw_at(empty, 12, 2, H)
	finish_probe_flight(P, solo)
	landing_check(solo.amount == 13 && solo.loc == empty, "with no pile the original stack lands unchanged")
	var/obj/item/stack/ore/iron/limited = new(locate(3, 8, 1), 6, FALSE)
	var/obj/item/stack/ore/iron/reached = new(locate(5, 8, 1), 7, FALSE)
	var/obj/item/stack/ore/iron/aimed = new(locate(8, 8, 1), 9, FALSE)
	limited.throw_at(aimed, 2, 2, H)
	finish_probe_flight(P, limited)
	landing_check(QDELETED(limited) && reached.amount == 13 && aimed.amount == 9, "a range-limited throw tops up only the reached tile")
	var/obj/item/stack/ore/iron/colored = new(H.loc, 3, FALSE)
	colored.color = "#ff8800"
	colored.throw_at(empty, 12, 2, H)
	finish_probe_flight(P, colored)
	landing_check(colored.loc == empty && colored.amount == 3 && solo.amount == 13, "distinct colors retain their separate stacks")
	var/obj/item/stack/ore/iron/caught = new(H.loc, 7, FALSE)
	caught.throw_at(landing, 12, 2, H)
	caught.forceMove(bag)
	finish_probe_flight(P, caught)
	landing_check(caught.loc == bag && caught.amount == 7 && stored.amount == 5 && refused.amount == 8, "a stack caught in storage cannot combine through its container")
	var/turf/mint_tile = locate(15, 4, 1)
	var/obj/item/stack/money/silvercoin/foreign = new(mint_tile, 4, FALSE)
	var/obj/item/stack/money/silvercoin/debased = new(mint_tile, 5, FALSE)
	var/obj/item/stack/money/silvercoin/local = new(mint_tile, 6, FALSE)
	foreign.apply_coin_mark("North", 1)
	debased.apply_coin_mark("South", 0.5)
	local.apply_coin_mark("South", 1)
	var/obj/item/stack/money/silvercoin/coins = new(locate(12, 4, 1), 3, FALSE)
	coins.apply_coin_mark("South", 1)
	coins.throw_at(mint_tile, 12, 2, H)
	finish_probe_flight(P, coins)
	landing_check(QDELETED(coins) && local.amount == 9 && foreign.amount == 4 && debased.amount == 5, "minted coins retain issuer and fineness")
	var/turf/short_tile = locate(15, 6, 1)
	var/obj/item/stack/ore/iron/first = new(short_tile, 48, FALSE)
	var/obj/item/stack/ore/iron/second = new(short_tile, 46, FALSE)
	var/obj/item/stack/ore/iron/spread = new(locate(11, 6, 1), 9, FALSE)
	spread.throw_at(short_tile, 12, 2, H)
	finish_probe_flight(P, spread)
	landing_check(first.amount == 50 && second.amount == 50 && spread.amount == 3 && spread.loc == short_tile, "two nearly full piles accept six and leave three")
	var/turf/catch_tile = locate(15, 8, 1)
	var/mob/living/human/catcher = new(catch_tile)
	catcher.in_throw_mode = TRUE
	var/obj/item/stack/ore/iron/at_feet = new(catch_tile, 9, FALSE)
	var/obj/item/stack/ore/iron/ball = new(locate(11, 8, 1), 2, FALSE)
	ball.w_class = 0.5 // Make the normal catch roll deterministic.
	ball.throw_at(catch_tile, 12, 1, H)
	finish_probe_flight(P, ball)
	landing_check(catcher.get_active_hand() == ball && ball.amount == 2 && at_feet.amount == 9, "native catch keeps the ore in hand and the pile at the catcher's feet intact")
	populate_material_list()
	var/turf/sheets_tile = locate(22, 5, 1)
	var/obj/item/stack/material/iron/other_sheets = new(sheets_tile, 4, FALSE)
	var/obj/item/stack/material/iron/iron_sheets = new(locate(19, 5, 1), 3, FALSE)
	other_sheets.material = get_material_by_name("wood")
	iron_sheets.throw_at(sheets_tile, 8, 2, H)
	finish_probe_flight(P, iron_sheets)
	landing_check(iron_sheets.loc == sheets_tile && iron_sheets.amount == 3 && other_sheets.amount == 4, "sheets of distinct materials stay separate even with identical type, stacktype and color")
	var/turf/preset_tile = locate(22, 7, 1)
	var/obj/item/stack/material/iron/ingots = new(preset_tile, 3, FALSE)
	var/obj/item/stack/material/iron/twentyfive/preset = new(locate(19, 7, 1), 25, FALSE)
	preset.throw_at(preset_tile, 8, 2, H)
	finish_probe_flight(P, preset)
	landing_check(QDELETED(preset) && ingots.amount == 28, "a mapped 25-unit preset shares the base iron material's stack identity")
	// Keep the receiving pile full during pickup/drop so ordinary Crossed merging cannot mask a stale landing callback.
	var/turf/return_tile = locate(22, 12, 1)
	var/obj/item/stack/ore/iron/returned_pile = new(return_tile, 50, FALSE)
	var/obj/item/stack/ore/iron/returned = new(locate(19, 12, 1), 3, FALSE)
	returned.throw_at(return_tile, 8, 2, H)
	for (var/i = 1 to 6)
		if (returned in thrown_list)
			P.current_list = list(returned)
			P.fire()
	H.forceMove(return_tile)
	returned.attack_hand(H)
	landing_check(H.get_active_hand() == returned, "native pickup takes the just-landed stack")
	H.drop_from_inventory(returned)
	landing_check(returned.loc == return_tile && returned.amount == 3 && returned_pile.amount == 50, "drop returns the same stack to its original turf")
	returned_pile.use(1)
	sleep(4)
	// The drop lets the pile join the stack. The landing would have moved the stack into the pile.
	landing_check(returned.amount == 50 && returned_pile.amount == 2 && returned.loc == return_tile, "pickup and drop cancel the earlier landing even on the same turf")
