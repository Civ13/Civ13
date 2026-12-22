// Train sheets (code/modules/1713/train_draught.dm, train_draught_checks.dm,
// train_works.dm, docs/train-sheets.md): the ready-made sheets pass their
// checks and read back from their codes, bad codes are refused, each
// train_sheet check fires, every key has a part description, a drawn car
// lays out as a real platform car, and the rail works refuses what it cannot
// build, then builds and couples a whole train from its stock and draws it
// back onto a sheet.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 140
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/train_sheet_research_done = FALSE
/obj/map_metadata/train_sheet_probe/New()
	return
/obj/map_metadata/train_sheet_probe/is_node_done(faction, node_id)
	return train_sheet_research_done
/obj/map_metadata/train_sheet_probe/book_research_enabled()
	return FALSE
var/train_sheet_failures = 0
var/train_sheet_runtime_error = FALSE
/proc/train_sheet_check(condition, label)
	if (!condition)
		train_sheet_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	train_sheet_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/mob/living/human/train_sheet_probe/New()
	return

/proc/train_report_has(datum/train_draught/D, level, text)
	var/datum/design_report/R = D.check_design()
	. = FALSE
	for (var/t in R.texts(level))
		if (findtext(t, text))
			. = TRUE
	qdel(R)

/proc/train_sheet_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/dirt)
	// Straight track running north up column 20.
	for (var/y = 2, y <= world.maxy - 1, y++)
		var/obj/structure/rail_bed/B = track_place_bed(locate(20, y, 1), NORTH)
		B.place_rails()
		B.spike()

/proc/train_sheet_checks()
	train_sheet_fixture()
	if (!research_nodes.len)
		build_research_tree()

	// ---- Codes and the ready-made sheets ----
	var/list/examples = train_draught_examples()
	train_sheet_check(examples.len == 3, "three ready-made train sheets")
	for (var/datum/train_draught/E in examples)
		var/list/errors = E.problems()
		train_sheet_check(!errors.len, "[E.name] passes its checks ([jointext(errors, "; ")])")
		var/datum/train_draught/back = train_draught_from_code(E.to_code())
		train_sheet_check(back && back.to_code() == E.to_code() && back.cars.len == E.cars.len, "[E.name] reads back from its code")
		train_sheet_check(length(E.to_code()) <= DESIGN_CODE_TRAIN_MAX, "[E.name] code fits")
	var/datum/train_draught/branch = examples[1]
	train_sheet_check(draught_kinds["TRAIN"] && draught_kinds["TRAIN"]["read"] == /proc/train_draught_from_code, "train is a draught kind")
	train_sheet_check(design_code_kind_name("TRAIN") == "a train sheet", "pasted train codes have a name")
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/no_such_car"), "an unknown car kind is refused")
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/c:5:w:.:...:...:.....,.....,.....,.....,.....:odd"), "a drawn car five long is refused")
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/c:4:w:.:...:...:.....,.....,.....:short"), "a drawn car with too few sections is refused")
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/c:4:w:.:...:...:Q....,.....,.....,.....:bad"), "an unknown edge is refused")
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/c:4:w:.:...:...:..Z..,.....,.....,.....:bad"), "an unknown fitting is refused")
	var/list/many = list()
	for (var/i in 1 to TRAIN_DRAUGHT_MAX_CARS + 1)
		many += "flatbed"
	train_sheet_check(!train_draught_from_code("C13TRAIN/1/x/[jointext(many, ";")]"), "too many cars are refused")

	// ---- A drawn car is a real car kind ----
	var/saloon = branch.cars[3]
	var/list/L = train_car_layout(saloon)
	train_sheet_check(L && L["name"] == "private saloon" && train_car_length(saloon) == 4, "a drawn car has a layout of its own")
	var/list/first = L ? L["segments"][1] : null
	train_sheet_check(first && first["edges"].len == 5 && first["fit"][2] == /obj/structure/table/modern/table, "a drawn car's first section has its sides, front and fittings")
	train_sheet_check(L && L["roof"] == "coach" && L["center"] == "carpet" && L["side"] == "carpet", "a drawn car's floor and roof")
	var/list/costs = branch.costs()
	train_sheet_check(costs["iron"] == 16 + 12 + 24 && costs["steel"] == 45, "stock costs are their kits' and a drawn frame is a platform kit's")

	// ---- Checks ----
	var/datum/train_draught/D = train_draught_from_code("C13TRAIN/1/x/coach;flatbed")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "no locomotive"), "no engine warns")
	qdel(D)
	D = train_draught_from_code("C13TRAIN/1/x/loco_mainline;coach")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "put a tender right behind it"), "a main-line engine with no tender warns")
	qdel(D)
	D = train_draught_from_code("C13TRAIN/1/x/loco_diesel;tender")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "not next to a steam engine"), "a tender away from steam warns")
	qdel(D)
	D = train_draught_from_code("C13TRAIN/1/x/loco_steam;coach;coach;coach;coach")
	train_sheet_check(train_report_has(D, DESIGN_NOTE, "no brake van"), "a long train with no brakes notes it")
	qdel(D)
	D = train_draught_from_code("C13TRAIN/1/x/loco_steam;c:4:w:.:www:www:wwL.L,ww...,ww...,ww...:sealed")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "nobody can get aboard"), "a car with no way in warns")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "no ice bunker"), "cold lockers with no bunker warn")
	qdel(D)
	D = train_draught_from_code("C13TRAIN/1/x/loco_steam;c:4:w:.:...:...:...R.,...R.,...R.,...R.:blocked")
	train_sheet_check(train_report_has(D, DESIGN_WARNING, "nobody can walk its length"), "a car blocked down the middle warns")
	qdel(D)
	var/list/long = list()
	for (var/i in 1 to 16)
		long += "long_flatbed"
	D = train_draught_from_code("C13TRAIN/1/x/[jointext(long, ";")]")
	train_sheet_check(D && train_report_has(D, DESIGN_ERROR, "tiles long; a train can be"), "a train over the tile cap is an error")
	qdel(D)
	D = new
	train_sheet_check(train_report_has(D, DESIGN_ERROR, "no cars"), "an empty sheet is an error")
	qdel(D)
	var/list/book = design_part_help_for("train_sheet")
	var/list/missing = list()
	for (var/key in train_draught_stock())
		if (!book[key])
			missing += key
	var/list/tables = list("floor_" = train_draught_floors(), "roof_" = train_draught_roofs(), "edge_" = train_draught_edges(), "fit_" = train_draught_fittings())
	for (var/prefix in tables)
		for (var/key in tables[prefix])
			if (!book["[prefix][key]"])
				missing += "[prefix][key]"
	train_sheet_check(!missing.len && book["custom"] && book["x"], "every key has a part description ([jointext(missing, ", ")])")

	// ---- The rail works ----
	var/obj/structure/rail_works/W = new(locate(18, 130, 1))
	W.dir = EAST // the rail tile in front is (20, 130); a train heading north runs back south from it
	var/mob/living/human/train_sheet_probe/builder = new(locate(17, 130, 1))
	var/refusal = W.sheet_refusal(builder, branch)
	train_sheet_check(findtext(refusal, "research"), "the works refuses without the research ([refusal])")
	train_sheet_research_done = TRUE
	refusal = W.sheet_refusal(builder, branch)
	train_sheet_check(findtext(refusal, "The works needs"), "the works refuses without the stock ([refusal])")
	W.stock = list("iron" = 500, "steel" = 500, "wood" = 500, "glass" = 100, "cloth" = 100)
	train_sheet_check(!W.sheet_refusal(builder, branch), "the works takes a sheet it can build")
	train_sheet_check(findtext(W.track_problem(branch, SOUTH), "track"), "the works refuses a heading the track does not have room for")
	train_sheet_check(!W.track_problem(branch, NORTH), "the track north is clear")
	var/steel_was = W.stock["steel"]
	var/obj/structure/trains/head = W.build_train(branch, NORTH)
	train_sheet_check(istype(head, /obj/structure/trains/locomotive), "the works builds the train engine first ([head])")
	if (istype(head))
		var/obj/structure/trains/locomotive/E = head
		train_sheet_check(E.loc == locate(20, 130, 1) && E.dir == NORTH, "the front car stands in front of the works")
		var/list/consist = train_consist_list(head)
		train_sheet_check(consist.len == branch.total_tiles(), "every section is coupled into one train ([consist.len] of [branch.total_tiles()])")
		var/list/kinds = list()
		for (var/obj/structure/trains/platform/P in consist)
			kinds |= P.car_kind
		train_sheet_check((saloon in kinds) && ("coach" in kinds) && ("brake_van" in kinds), "the drawn saloon and the stock cars are in it")
		var/obj/structure/trains/platform/S = null
		for (var/obj/structure/trains/platform/P in consist)
			if (P.car_kind == saloon && P.seg_index == 1)
				S = P
		train_sheet_check(S && S.name == "private saloon" && S.deck_parts && S.deck_parts.len >= 7, "the saloon is laid out with its walls")
		var/list/tiles = S ? train_platform_tiles(S.loc, S.dir) : list(null, null, null)
		train_sheet_check(tiles[2] && (locate(/obj/structure/table/modern/table) in tiles[2]), "the saloon is furnished")
		train_sheet_check(W.stock["steel"] == steel_was - 45 && W.stock["iron"] == 500 - 52, "the works spends its stock")
		train_sheet_check(W.track_problem(branch, NORTH), "the built train blocks the next build")
		// The sheet's display is the one the built train's cab shows (naval/draught_mfd.dm).
		var/list/shown = branch.display_reading()
		var/list/real = E.mfd_consist(builder)
		var/list/unlike = list()
		for (var/key in shown)
			if (key != "cars" && "[shown[key]]" != "[real[key]]")
				unlike += "[key]: [shown[key]], built [real[key]]"
		var/list/drawn_cars = shown["cars"]
		var/list/real_cars = real["cars"]
		for (var/i in 1 to max(drawn_cars.len, real_cars.len))
			var/list/a = i <= drawn_cars.len ? drawn_cars[i] : list()
			var/list/b = i <= real_cars.len ? real_cars[i] : list()
			for (var/key in list("name", "weight", "brake", "axle", "wrecked", "locked", "tiles", "engine"))
				if ("[a[key]]" != "[b[key]]")
					unlike += "car [i] [key]: [a[key]], built [b[key]]"
		train_sheet_check(!unlike.len, "the sheet's cab display is the built train's ([jointext(unlike, "; ")])")
		var/list/room = branch.room()
		var/seats = 0
		var/beds = 0
		for (var/obj/structure/trains/platform/P in consist)
			for (var/turf/T in train_platform_tiles(P.loc, P.dir))
				for (var/obj/structure/bed/B in T)
					if (istype(B, /obj/structure/bed/chair))
						seats++
					else
						beds++
		train_sheet_check(seats && room[1] == seats && room[2] == beds, "the sheet counts the built train's seats and beds ([room[1]] and [room[2]], built [seats] and [beds])")
		// The sheet's figures are the built train's own (train_figures.dm).
		var/built_weight = 0
		for (var/obj/structure/trains/built_car in consist)
			built_weight += built_car.car_load_weight()
		train_sheet_check(abs(branch.weight() - built_weight) < 0.001 && branch.pull() == E.haul, "the sheet weighs and pulls what the built train does ([branch.weight()] against [built_weight], pull [branch.pull()])")
		train_sheet_check(abs(branch.engine_fuel_per_tile(1) - E.fuel_per_tile(train_full_notch(), built_weight)) < 0.0001 && branch.engine_fuel(1) == E.max_fuel && branch.fuel_tiles(1) == round(E.max_fuel / E.fuel_per_tile(train_full_notch(), built_weight)), "and burns what its engine does at full throttle ([branch.engine_fuel_per_tile(1)] a tile, [branch.fuel_tiles(1)] tiles a firebox)")
		var/obj/structure/trains/locomotive/coal/steamer = E
		train_sheet_check(istype(steamer) && branch.engine_water(1) == steamer.max_water + steamer.max_boiler && branch.water_tiles(1) > 0 && branch.water_tiles(1, TRUE) == branch.water_tiles(1), "its water is the engine's tank and boiler, and no tender adds to it ([branch.engine_water(1)] units, [branch.water_tiles(1)] tiles)")
		E.on = TRUE
		E.fuel = E.max_fuel
		E.throttle = train_full_notch()
		E.refresh_consist(0)
		var/cruise = E.cruise_speed()
		E.on = FALSE
		E.throttle = 0
		train_sheet_check(cruise > 0 && abs(branch.top_speed() - train_top_speed(E.max_train_speed) * min(1, E.haul / built_weight)) < 0.0001, "its top speed is the engine's pace on that weight ([branch.top_speed()] tiles a second; the standing engine cruises at [cruise])")
		var/datum/train_draught/drawn = train_draught_survey(W.train_in_front())
		train_sheet_check(istype(drawn) && drawn.cars.len == branch.cars.len && drawn.cars[3] == saloon && drawn.cars[1] == "loco_steam", "the train is drawn back onto a sheet car for car")
		// A drawn car keeps its layout in a kit.
		var/obj/structure/train_car_kit/K = S ? S.pack_car() : null
		train_sheet_check(K && K.car_kind == saloon && K.car_length() == 4, "a drawn car packs into a kit that keeps its design")

	// Unloading must deliver the whole reserve even beside a partly filled pile.
	var/turf/stock_site = locate(16, 130, 1)
	var/obj/structure/rail_works/stores = new(stock_site)
	new /obj/item/stack/material/wood(stock_site, 7, FALSE)
	stores.stock = list("wood" = 63)
	stores.unload()
	var/wood_total = 0
	var/valid_wood_piles = TRUE
	for (var/obj/item/stack/material/wood/pile in stock_site)
		if (QDELETED(pile))
			continue
		wood_total += pile.amount
		valid_wood_piles = valid_wood_piles && pile.amount > 0 && pile.amount <= pile.max_amount
	train_sheet_check(wood_total == 70 && valid_wood_piles && !stores.stock["wood"], "unloading 63 wood beside a pile of 7 returns all 70 in legal stacks ([wood_total])")

// Figures of sheets no works builds here: a tender, an overloaded engine,
// an electric and a train without an engine.
/proc/train_figure_checks()
	var/datum/train_draught/goods = new
	goods.name = "goods"
	for (var/kind in list("loco_mainline", "tender", "boxcar", "boxcar"))
		goods.add_car(kind)
	train_sheet_check(goods.tenders_beside(1) == 1 && goods.fuel_tiles(1, TRUE) > goods.fuel_tiles(1) && goods.water_tiles(1, TRUE) > goods.water_tiles(1), "a tender beside the engine adds to its fuel and water ([goods.fuel_tiles(1)] and [goods.fuel_tiles(1, TRUE)] tiles of fuel, [goods.water_tiles(1)] and [goods.water_tiles(1, TRUE)] of water)")
	var/told = jointext(goods.figure_lines(), " ")
	train_sheet_check(findtext(told, "Weight: [goods.weight()] empty") && findtext(told, "Pull: 60 from 1 engine") && findtext(told, "with its tender") && findtext(goods.summary_text(), "Top speed:") && !findtext(goods.summary_text(FALSE), "Top speed:"), "the summary lists the figures and the window's leaves them to its panel ([told])")
	qdel(goods)
	var/datum/train_draught/heavy = new
	heavy.add_car("loco_tram")
	for (var/n in 1 to 8)
		heavy.add_car("bogie_coach")
	var/obj/structure/trains/locomotive/electric/tram/tram = /obj/structure/trains/locomotive/electric/tram
	train_sheet_check(heavy.weight() > heavy.pull() && heavy.top_speed() < train_top_speed(initial(tram.max_train_speed)) && heavy.top_speed() > 0, "a train heavier than its pull runs slower in proportion ([heavy.weight()] against [heavy.pull()]: [heavy.top_speed()] tiles a second)")
	told = jointext(heavy.figure_lines(), " ")
	train_sheet_check(findtext(told, "Fuel: none") && !findtext(told, "Water:") && !heavy.fuel_tiles(1), "an electric burns no fuel and boils no water ([told])")
	qdel(heavy)
	var/datum/train_draught/rake = new
	rake.add_car("coach")
	told = jointext(rake.figure_lines(), " ")
	train_sheet_check(findtext(told, "Pull: no engine") && !rake.top_speed() && !findtext(told, "Top speed"), "a train with no engine says so ([told])")
	qdel(rake)

/proc/train_sheet_run()
	try
		train_sheet_checks()
		train_figure_checks()
	catch(var/exception/caught)
		train_sheet_runtime_error = TRUE
		world.log << "exception [caught] [caught.file]:[caught.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = train_sheet_failures, "runtime_error" = train_sheet_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/train_sheet_probe
	catch(var/exception/setup_error)
		world.log << "setup [setup_error]"
	spawn(0)
		train_sheet_run()
