// A second deck above on player-built hulls (naval/hull_storeys.dm): a deck
// built on her upper deck is storey 2 of her own tiles, and it sails and turns
// with her like her upper deck; her lines draw it, and the slipway builds it
// from a draught.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 4
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			for (var/z = 3, z <= 4, z++)
				var/turf/S = locate(x, y, z)
				S.ChangeTurf(/turf/sky/building)

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

// A roof built the way a player builds one, with its floor on the level above.
/proc/deck_roof(x, y, z)
	return building_construct_roof(locate(x, y, z), /obj/roof/wood, null)

/proc/deck_floors(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		.++

/proc/naval_checks()
	naval_fixture()
	naval_research_done = TRUE
	for (var/x = 22, x <= 60, x++)
		for (var/y = 4, y <= 50, y++)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(/turf/floor/beach/water)
	naval_check(building_upper_z(2) == 3 && building_upper_z(3) == 4, "two building levels stand over the sea (they stay clear of her decks)")

	// ---- A hull with two decks above, both storeys of her own tiles ----
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(30, 11, 2))
	naval_check(isnull(tiller.commission("Osprey", EAST)) && tiller.craft, "she is commissioned")
	var/datum/craft/C = tiller.craft
	var/datum/craft_body/built/B = C.body
	new /obj/structure/roof_support(locate(32, 11, 2))
	var/roofs = 0
	for (var/x = 30, x <= 34, x++)
		for (var/y = 10, y <= 12, y++)
			if (deck_roof(x, y, 2))
				roofs++
	var/obj/structure/roof_support/upper_pillar = new(locate(32, 11, 2))
	upper_pillar.storey_fitting_put(1)
	var/upper_roofs = 0
	for (var/x = 31, x <= 33, x++)
		for (var/y = 10, y <= 12, y++)
			var/turf/T = locate(x, y, 2)
			if (!hull_storey_roof_refusal(T, 2) && hull_storey_roof_build(T, 2, /obj/roof/wood))
				upper_roofs++
	naval_check(roofs == 15 && upper_roofs == 9 && loft_at(locate(32, 11, 2), 2) && !deck_floors(locate(32, 11, 4)), "her deck is roofed over and nine tiles of the upper deck are decked again ([roofs], [upper_roofs])")
	naval_check(findtext(hull_storey_roof_refusal(locate(32, 11, 2), 3), "no deck higher"), "and no deck goes higher than her second")
	var/obj/structure/loft_stairs/deck_ladder/upper/ladder = new(locate(31, 11, 2))
	ladder.dir = EAST
	ladder.storey_fitting_put(1)
	naval_check(ladder.from_storey == 1 && storey_of(ladder) == 1 && loft_walkable(ladder.top_turf(), null, 2), "a ladder on her upper deck climbs to her second deck")
	naval_check(B.upper_tile_count() == 15 && B.top_tile_count() == 9, "her second deck above is nine tiles ([B.top_tile_count()])")
	naval_check(findtext(tiller.status_text(), "15 of upper deck with 9 of second deck above"), "the tiller reads out her second deck ([tiller.status_text()])")
	var/mob/living/human/naval_probe/kit = new(locate(33, 11, 2))
	kit.real_name = "Kit"
	kit.loft_floor = loft_at(get_turf(kit), 2)
	kit.loft_hide_from_below()
	var/obj/item/weapon/reagent_containers/glass/bucket/pail = new(locate(32, 12, 2))
	pail.loft_item_put_up(2)
	naval_check((kit in B.aboard()) && storey_of(kit) == 2 && storey_of(pail) == 2, "a sailor and a pail on her second deck are aboard")

	// ---- One step east ----
	var/turf/O = B.origin()
	naval_check(B.move_to(O.x + 1, O.y, EAST), "she steps one tile east ([B.last_refusal])")
	naval_check(kit.x == 34 && kit.z == 2 && storey_of(kit) == 2 && pail.x == 33 && storey_of(pail) == 2, "the sailor and the pail on her second deck ride along ([kit.x],[kit.y],[kit.z])")
	naval_check(!loft_at(locate(31, 11, 2), 2) && loft_at(locate(34, 11, 2), 2) && loft_at(locate(32, 11, 2), 2), "her second deck moved with her and none is left behind")
	naval_check(B.top_tile_count() == 9 && B.upper_tile_count() == 15, "both decks above came along whole")
	naval_check(ladder.x == 32 && storey_of(ladder) == 1, "the ladder up to her second deck came along")

	// ---- The levels over the sea are no longer hers ----
	var/obj/covers/repairedfloor/bridge = new(locate(35, 11, 4))
	var/obj/structure/probe_rock/kite = new(locate(35, 12, 3))
	O = B.origin()
	naval_check(B.move_to(O.x + 1, O.y, EAST) && tiller.x == 32, "floors and rocks on the levels above do not stop her: her decks are her own tiles ([B.last_refusal])")
	qdel(bridge)
	qdel(kite)

	// ---- Coming about ----
	naval_check(B.turn_to(NORTH) && B.dir == NORTH, "she comes about to the north")
	naval_check(B.top_tile_count() == 9, "her second deck swung with her")
	naval_check(storey_of(kit) == 2 && loft_at(get_turf(kit), 2) && B.contains(get_turf(kit)), "the sailor still stands on her second deck, over her hull")

	// ---- Her lines ----
	var/datum/ship_draught/lines = ship_draught_survey(tiller)
	naval_check(istype(lines) && lines.deck_tiles(1) == 15 && lines.deck_tiles(2) == 9, "her lines draw her second deck ([istype(lines) ? lines.deck_tiles(2) : lines])")
	if (istype(lines))
		var/list/errors = lines.problems()
		naval_check(!errors.len, "her own lines pass the design checks ([jointext(errors, " ")])")
		qdel(lines)

	// ---- Sinking ----
	qdel(kit)
	var/turf/pail_was = get_turf(pail)
	var/foundered = C.ledger.sink()
	// Foundering disables her; she keeps her decks and what stands on them.
	naval_check(foundered && get_turf(pail) == pail_was && storey_of(pail) == 2, "when she founders the pail stays on her second deck ([pail.x],[pail.y],[pail.z])")
	naval_check(loft_at(pail_was, 2), "her second deck stays with her")
	qdel(tiller)

	// ---- The slipway builds a second deck ----
	var/datum/ship_draught/D = new
	D.name = "Skua"
	for (var/x = 0, x < 3, x++)
		for (var/y = 0, y < 4, y++)
			D.set_floor(x, y, "w")
	D.set_piece(1, 0, "T")
	for (var/x = 0, x < 3, x++)
		for (var/y = 1, y < 4, y++)
			D.set_deck(1, x, y, TRUE)
	D.set_piece(1, 2, "S")
	D.set_piece(0, 1, "X")
	D.set_deck(2, 1, 2, TRUE)
	D.set_deck(2, 1, 3, TRUE)
	D.set_deck_piece(1, 1, 2, "S")
	D.set_deck_piece(1, 1, 3, "X")
	naval_check(D.buildable(), "a draught with a second deck above can be built ([jointext(D.problems(), " ")])")
	var/datum/design_report/DR = design_report("ship", D)
	naval_check(!findtext(jointext(DR.texts(DESIGN_NOTE), " "), "drawn for later"), "her second deck is no longer noted as drawn for later ([jointext(DR.texts(DESIGN_NOTE), " ")])")
	qdel(DR)
	var/datum/slipway_design/draught/plan = slipway_draught_plan(D)
	var/list/stages = list()
	for (var/list/stage in plan.stages)
		stages += stage["name"]
	naval_check(findtext(jointext(stages, "|"), "Deck above|Second deck above|Deck pillars below and above|Ladders"), "the slipway builds her deck above, then her second deck, what stands on them and her ladders ([jointext(stages, "|")])")
	plan.draught = null
	qdel(plan)
	var/obj/structure/slipway/ways = new(locate(5, 40, 2))
	ways.dir = EAST
	naval_check(!ways.draught_refusal(D), "the berth takes her: her decks above need no open air ([ways.draught_refusal(D)])")
	ways.lay_draught(D)
	var/list/pay_paths = list("wood" = /obj/item/stack/material/wood, "steel" = /obj/item/stack/material/steel, "iron" = /obj/item/stack/material/iron, "planks" = /obj/item/stack/material/woodplank)
	var/guard = 0
	while (ways.next_piece() && guard++ < 80)
		var/list/needed = ways.still_needed()
		for (var/key in needed)
			var/path = pay_paths[key]
			var/obj/item/stack/stack = new path(ways.loc)
			stack.amount = needed[key]
			ways.pay(stack)
	naval_check(ways.finished(), "every piece is built ([ways.status_text()])")
	var/obj/structure/loft_stairs/deck_ladder/upper/top_ladder = null
	for (var/turf/T in block(locate(6, 39, 2), locate(9, 41, 2)))
		if (!top_ladder)
			top_ladder = locate(/obj/structure/loft_stairs/deck_ladder/upper) in T
	naval_check(top_ladder && storey_of(top_ladder) == 1, "a ladder joins her deck above to her second deck")
	var/obj/structure/hull_tiller/skua_tiller = null
	for (var/turf/T in block(locate(6, 39, 2), locate(9, 41, 2)))
		if (!skua_tiller)
			skua_tiller = locate(/obj/structure/hull_tiller) in T
	var/launched = ways.launch()
	var/datum/craft_body/built/SB = istype(launched, /obj/structure/hull_tiller) && skua_tiller && skua_tiller.craft ? skua_tiller.craft.body : null
	naval_check(SB && SB.tile_count() == 12 && SB.upper_tile_count() == 9 && SB.top_tile_count() == 2, "she launches with both decks above ([istext(launched) ? launched : "launched"]; [SB ? "[SB.upper_tile_count()] above, [SB.top_tile_count()] second" : "no body"])")

	deep_deck_checks()

// ---- Three decks above and three below, from a sheet ----
/proc/deep_deck_checks()
	var/datum/ship_draught/D = new
	D.name = "Fulmar"
	for (var/x = 0, x < 5, x++)
		for (var/y = 0, y < 6, y++)
			D.set_floor(x, y, "w")
			D.set_deck(-1, x, y, TRUE)
	D.set_piece(2, 0, "T")
	for (var/x = 1, x <= 3, x++)
		for (var/y = 1, y <= 4, y++)
			D.set_deck(-2, x, y, TRUE)
			D.set_deck(1, x, y, TRUE)
	for (var/list/xy in list(list(3, 2), list(3, 3), list(2, 2)))
		D.set_deck(-3, xy[1], xy[2], TRUE)
	for (var/x = 1, x <= 3, x++)
		for (var/y = 2, y <= 3, y++)
			D.set_deck(2, x, y, TRUE)
	naval_check(D.set_deck(3, 2, 3, TRUE) && D.set_deck(3, 3, 3, TRUE), "a third deck above rests on her second")
	naval_check(!D.set_deck(3, 1, 1, TRUE) && !D.set_deck(-3, 0, 0, TRUE), "no deck is drawn where the one under or over it is missing")
	D.set_deck_piece(-1, 2, 4, "X")
	D.set_deck_piece(-2, 1, 3, "X")
	D.set_deck_piece(-3, 3, 2, "X")
	D.set_piece(2, 1, "X")
	D.set_deck_piece(1, 2, 3, "X")
	D.set_deck_piece(2, 3, 3, "X")
	D.set_piece(1, 2, "S")
	D.set_deck_piece(1, 1, 2, "S")
	D.set_deck_piece(2, 2, 2, "S")
	naval_check(!D.set_deck_piece(3, 2, 3, "X"), "no ladder stands on her topmost deck")
	naval_check(D.buildable(), "a sheet with three decks above and three below can be built ([jointext(D.problems(), " ")])")

	// The code carries every deck.
	var/datum/ship_draught/R = ship_draught_from_code(D.to_code())
	naval_check(istype(R) && R.deck_tiles(-3) == 3 && R.deck_tiles(-2) == 12 && R.deck_tiles(3) == 2 && R.to_code() == D.to_code(), "her design code reads back with all six decks ([istype(R) ? "[R.deck_tiles(-3)], [R.deck_tiles(-2)], [R.deck_tiles(3)]" : "no draught"])")
	if (istype(R))
		qdel(R)

	// A hull too narrow for her decks would roll over.
	var/datum/ship_draught/N = new
	N.name = "Narrow"
	for (var/y = 0, y < 4, y++)
		N.set_floor(0, y, "w")
		N.set_floor(1, y, "w")
		N.set_deck(1, 0, y, TRUE)
		N.set_deck(1, 1, y, TRUE)
		N.set_deck(2, 0, y, TRUE)
		N.set_deck(3, 0, y, TRUE)
	naval_check(findtext(jointext(N.problems(), " "), "no more than 2 decks above"), "a hull two tiles wide is refused a third deck above ([jointext(N.problems(), " ")])")
	qdel(N)

	// The slipway lays every deck, then the ladders and hatches between them.
	var/datum/slipway_design/draught/plan = slipway_draught_plan(D)
	var/list/stages = list()
	for (var/list/stage in plan.stages)
		stages += stage["name"]
	naval_check(findtext(jointext(stages, "|"), "Hold floors|Deck under her hold|Lowest deck|Deck above|Second deck above|Third deck above"), "the slipway lays her decks each on the one before ([jointext(stages, "|")])")
	plan.draught = null
	qdel(plan)
	var/obj/structure/slipway/ways = new(locate(5, 20, 2))
	ways.dir = EAST
	naval_check(!ways.draught_refusal(D), "the berth takes her ([ways.draught_refusal(D)])")
	ways.lay_draught(D)
	var/list/pay_paths = list("wood" = /obj/item/stack/material/wood, "steel" = /obj/item/stack/material/steel, "iron" = /obj/item/stack/material/iron, "planks" = /obj/item/stack/material/woodplank)
	var/guard = 0
	while (ways.next_piece() && guard++ < 200)
		var/list/needed = ways.still_needed()
		for (var/key in needed)
			var/path = pay_paths[key]
			var/obj/item/stack/stack = new path(ways.loc)
			stack.amount = needed[key]
			ways.pay(stack)
	naval_check(ways.finished(), "every piece is built ([ways.status_text()])")
	var/list/storeys = list()
	var/list/joins = list()
	for (var/turf/T in block(locate(1, 12, 2), locate(16, 28, 2)))
		for (var/obj/structure/loft/F in T)
			if (F.storey)
				storeys["[F.storey]"] = (storeys["[F.storey]"] || 0) + 1
		for (var/obj/structure/loft_stairs/S in T)
			joins["[storey_of(S)]"] = (joins["[storey_of(S)]"] || 0) + 1
	var/list/seen = list()
	for (var/k in storeys)
		seen += "[k]=[storeys[k]]"
	var/list/seen_joins = list()
	for (var/k in joins)
		seen_joins += "[k]=[joins[k]]"
	naval_check(storeys["-3"] == 3 && storeys["-2"] == 12 && storeys["3"] == 2 && storeys["2"] == 6 && storeys["1"] == 12, "her decks stand as storeys of her own tiles ([jointext(seen, " ")])")
	naval_check(joins["-2"] == 1 && joins["-1"] == 1, "hatches lead down to her two lowest decks ([jointext(seen_joins, " ")])")
	naval_check(joins["2"] == 1, "a ladder climbs from her second deck to her third ([jointext(seen_joins, " ")])")
	var/obj/structure/hull_tiller/tiller = null
	for (var/turf/T in block(locate(1, 12, 2), locate(16, 28, 2)))
		if (!tiller)
			tiller = locate(/obj/structure/hull_tiller) in T
	var/launched = ways.launch()
	naval_check(istype(launched, /obj/structure/hull_tiller) && tiller && tiller.craft, "she launches ([istext(launched) ? launched : "launched"])")
	if (!tiller || !tiller.craft)
		return
	var/datum/ship_draught/lines = ship_draught_survey(tiller)
	naval_check(istype(lines) && lines.deck_tiles(-3) == 3 && lines.deck_tiles(-2) == 12 && lines.deck_tiles(3) == 2, "her lines draw all six decks ([istype(lines) ? "[lines.deck_tiles(-3)], [lines.deck_tiles(-2)], [lines.deck_tiles(3)]" : lines])")
	if (istype(lines))
		qdel(lines)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
