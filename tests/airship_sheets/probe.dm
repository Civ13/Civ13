// Airship sheets (code/modules/naval/air_draught.dm, air_draught_checks.dm,
// airship_yard.dm, docs/airship-sheets.md): the ready-made sheets pass their
// checks and read back from their codes, bad codes are refused, each
// air_sheet check fires, every key has a part description, the airship yard
// refuses what it cannot build and lays and commissions a sheet from its
// stock, and her lines are drawn back onto a sheet tile for tile.
/world
	hub = ""
	hub_password = ""
	tick_lag = 0.4
	maxx = 60
	maxy = 60
	maxz = 1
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

/proc/air_report_has(datum/air_draught/D, level, text)
	var/datum/design_report/R = D.check_design()
	. = FALSE
	for (var/t in R.texts(level))
		if (findtext(t, text))
			. = TRUE
	qdel(R)

/proc/air_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/dirt)

/proc/naval_checks()
	air_fixture()
	if (!research_nodes.len)
		build_research_tree()

	// ---- Codes and the ready-made sheets ----
	var/list/examples = air_draught_examples()
	naval_check(examples.len == 3, "three ready-made airship sheets")
	for (var/datum/air_draught/E in examples)
		var/datum/design_report/R = E.check_design()
		naval_check(!R.blocked(), "the [E.name] can be built as drawn ([jointext(R.texts(DESIGN_ERROR), " ")])")
		qdel(R)
		var/code = E.to_code()
		var/datum/air_draught/back = air_draught_from_code(code)
		naval_check(back && back.to_code() == code && length(code) <= DESIGN_CODE_AIR_MAX, "the [E.name] reads back from its code ([code])")
		naval_check(findtext(E.summary_text(), "Building her takes"), "and has a summary")
	var/datum/air_draught/scout = examples[1]
	var/good = scout.to_code()
	naval_check(!air_draught_from_code(replacetext(good, "2,1,p,c,W", "2,1,q,c,W")), "an unknown deck is refused")
	naval_check(!air_draught_from_code(replacetext(good, "2,1,p,c,W", "9,1,p,c,W")), "a tile off the sheet is refused")
	naval_check(!air_draught_from_code(replacetext(good, "/gasoline/300/", "/gasoline/90000/")), "an engine bigger than the engine maker makes is refused")
	naval_check(!air_draught_from_code(replacetext(good, "/3/3/4/", "/3/30/4/")), "a sheet wider than 12 is refused")
	naval_check(draught_kinds["AIR"] && draught_kinds["AIR"]["read"] == /proc/air_draught_from_code, "the airship sheet is a kind of ship's draught")
	naval_check(design_code_kind_name("AIR") == "an airship sheet", "a pasted airship code is named")

	// ---- Checks ----
	var/datum/air_draught/D = air_draught_from_code(good)
	D.set_part(2, 1, null)
	naval_check(air_report_has(D, DESIGN_ERROR, "no helm"), "no helm is an error")
	D = air_draught_from_code(good)
	D.set_deck(2, 4, null)
	D.set_deck(1, 4, "p")
	D.set_deck(1, 3, null)
	naval_check(air_report_has(D, DESIGN_ERROR, "in pieces"), "a deck in pieces is an error")
	D = air_draught_from_code(good)
	for (var/key in D.cells)
		var/list/at = splittext(key, ",")
		D.set_gas_cell(text2num(at[1]), text2num(at[2]), null)
	naval_check(air_report_has(D, DESIGN_ERROR, "no gas cells"), "no gas cells is an error")
	D = air_draught_from_code(good)
	D.set_crew(60)
	for (var/col = 1, col <= 3, col++)
		D.set_gas_cell(col, 2, null)
	D.set_gas_cell(2, 4, null)
	naval_check(air_report_has(D, DESIGN_ERROR, "lifts empty but not crewed"), "too big a crew is an error")
	D = air_draught_from_code(good)
	D.set_part(3, 3, null)
	naval_check(air_report_has(D, DESIGN_WARNING, "will not run"), "an engine with no tank is a warning")
	D = air_draught_from_code(good)
	D.set_part(2, 3, null)
	naval_check(air_report_has(D, DESIGN_WARNING, "no engine to burn"), "a tank with no engine is a warning")
	naval_check(air_report_has(D, DESIGN_NOTE, "slow ahead only"), "and no engine is a note")
	naval_check(findtext(jointext(D.figure_lines(), " "), "Best speed: slow ahead, [air_draught_step_pace(VESSEL_SPEED_SLOW)] tiles a minute") && !findtext(jointext(D.figure_lines(), " "), "Fuel tank"), "with no engine the figures give her drifting pace and no fuel")
	D = air_draught_from_code(good)
	D.set_engine("gasoline", 20000)
	// At real-world economy even a thirsty engine runs for hours on a small tank.
	naval_check(!air_report_has(D, DESIGN_WARNING, "barely off her mooring") && air_report_has(D, DESIGN_NOTE, "keeps an engine running about"), "a thirsty engine on a small tank still runs for hours ([D.step_seconds(D.best_step())] s)")
	for (var/datum/air_draught/ready in examples)
		var/datum/design_report/RR = ready.check_design()
		naval_check(!length(RR.texts(DESIGN_WARNING)) && findtext(jointext(RR.texts(DESIGN_NOTE), " "), "keeps an engine running about"), "the [ready.name] draws no warning and her checks tell how long a tank lasts ([jointext(RR.texts(DESIGN_WARNING), " ")])")
		qdel(RR)
	var/list/book = design_part_help_for("air_sheet")
	var/list/missing = list()
	for (var/key in air_draught_decks() + air_draught_cells() + air_draught_parts() + vehicle_draught_engines)
		if (!book[key])
			missing += key
	naval_check(!missing.len && book["x"], "every key on the sheet has a part description ([jointext(missing, " ")])")

	// Unloading the yard's extra materials must deliver the exact stock.
	var/turf/refund_site = locate(8, 10, 1)
	var/obj/structure/car_workshop/airship_yard/refund_yard = new(refund_site)
	new /obj/item/stack/material/plastic(refund_site, 7, FALSE)
	refund_yard.stock["plastic"] = 63
	refund_yard.stock["casings"] = 55
	refund_yard.unload()
	var/plastic_count = 0
	var/casing_count = 0
	var/legal = TRUE
	for (var/obj/item/stack/material/plastic/P in refund_site)
		if (!QDELETED(P))
			plastic_count += P.amount
			legal = legal && P.amount > 0 && P.amount <= P.max_amount
	for (var/obj/item/stack/sausagecasing/C in refund_site)
		if (!QDELETED(C))
			casing_count += C.amount
			legal = legal && C.amount > 0 && C.amount <= C.max_amount
	naval_check(plastic_count == 70 && !refund_yard.stock["plastic"], "the yard unloads all 63 plastic beside 7 already on the ground ([plastic_count])")
	naval_check(casing_count == 55 && !refund_yard.stock["casings"] && legal, "unloaded casings and plastic are all in legal stack sizes")

	// ---- The airship yard ----
	var/obj/structure/car_workshop/airship_yard/Y = new(locate(10, 10, 1))
	naval_check(get_recipe_node_req("/obj/structure/car_workshop/airship_yard") == "lighter_than_air_flight", "Lighter-than-Air Flight gates the yard")
	naval_check(!Y.sheet_axes().len && !Y.models().len, "the yard builds no cars and no fixed models")
	var/refusal = Y.air_refusal(null, scout)
	naval_check(findtext(refusal, "Combustion"), "a sheet with an engine needs the Combustion Engine ([refusal])")
	Y.stock = list("wood" = 100, "cloth" = 400, "steel" = 200)
	naval_check(Y.stock_key(new /obj/item/stack/material/plastic(null)) == "plastic" && Y.stock_cap("cloth") == 1200, "the yard takes plastic and holds 1200 cloth")
	var/obj/structure/airship_helm/helm = Y.build_airship(scout)
	naval_check(istype(helm) && helm.craft && helm.craft.name == "scout airship", "the yard lays and commissions the scout airship ([helm])")
	if (istype(helm))
		var/list/deck = scout.deck_cells()
		naval_check(helm.x == Y.x + 2 && helm.y == Y.y + 4 && helm.dir == NORTH, "her helm is on the bow row, facing north ([helm.x],[helm.y])")
		var/datum/craft_body/built/air/B = helm.craft.body
		naval_check(B.cells().len == deck.len, "her deck is all [deck.len] tiles (got [B.cells().len])")
		var/obj/structure/airship_gas_cell/G = locate() in locate(Y.x + 1, Y.y + 3, 1)
		naval_check(istype(G) && !G.gas && !G.lift(), "her cells hang empty")
		var/obj/structure/engine/internal/E = locate() in locate(Y.x + 2, Y.y + 2, 1)
		naval_check(istype(E) && E.enginesize == 300 && E.fueltank && !E.fueltank.reagents.total_volume, "her 300cc engine is connected to an empty tank")
		// What the sheet says she will do (air_figures.dm) against the built airship.
		if (istype(E) && E.fueltank)
			naval_check(scout.fuel_capacity() == E.fueltank.volume && scout.engine_burn() == E.fuelefficiency && scout.start_fuel() == E.start_fuel_needed(), "the sheet has her tank, her engine's burn and its starting fuel ([scout.fuel_capacity()], [scout.engine_burn()], [scout.start_fuel()])")
			E.fueltank.reagents.add_reagent("gasoline", 120, safety = TRUE)
			E.on = TRUE
			E.currentpower = E.process_power_output()
			var/idle = engine_fuel_per_second(E.fuelefficiency, E.currentpower / E.maxpower)
			helm.craft.fit_drives()
			naval_check(helm.craft.max_speed() == scout.best_step() && scout.best_step() == VESSEL_SPEED_FULL, "the sheet has the best speed her engine makes ([helm.craft.max_speed()] against [scout.best_step()])")
			helm.craft.speed = VESSEL_SPEED_FULL
			naval_check(helm.craft.sail_interval() == AIRSHIP_DELAY_FULL, "airship full ahead steps at [AIRSHIP_DELAY_FULL] ds/tile ([helm.craft.sail_interval()])")
			helm.craft.speed = VESSEL_SPEED_HALF
			naval_check(helm.craft.sail_interval() == AIRSHIP_DELAY_HALF, "airship half ahead steps at [AIRSHIP_DELAY_HALF] ds/tile ([helm.craft.sail_interval()])")
			helm.craft.speed = VESSEL_SPEED_SLOW
			naval_check(helm.craft.sail_interval() == AIRSHIP_DELAY_SLOW, "airship slow ahead steps at [AIRSHIP_DELAY_SLOW] ds/tile ([helm.craft.sail_interval()])")
			for (var/step = VESSEL_SPEED_SLOW, step <= VESSEL_SPEED_FULL, step++)
				var/before = E.fueltank.reagents.get_reagent_amount("gasoline")
				helm.craft.speed = step
				helm.craft.burn_drives()
				var/paid = before - E.fueltank.reagents.get_reagent_amount("gasoline")
				var/reckoned = (scout.step_burn(step) - idle) * VESSEL_HOP_INTERVAL / 10
				naval_check(paid > 0 && abs(paid - reckoned) < 0.01, "at step [step] her engine pays what the sheet reckons for a half minute under way ([paid] against [reckoned])")
			helm.craft.speed = VESSEL_SPEED_STOP
			E.on = FALSE
			E.run_generation++
			E.fueltank.reagents.clear_reagents()
			naval_check(scout.step_burn(0) == idle, "holding position she burns her engine's idle share ([scout.step_burn(0)])")
			var/full_pace = air_draught_step_pace(VESSEL_SPEED_FULL)
			naval_check(full_pace == 500 && scout.step_range(VESSEL_SPEED_FULL) == round(scout.step_seconds(VESSEL_SPEED_FULL) * full_pace / 60), "full ahead is [full_pace] tiles a minute and her range follows ([scout.step_range(VESSEL_SPEED_FULL)] tiles)")
			var/told = jointext(scout.figure_lines(), " ")
			naval_check(findtext(told, "Best speed: full ahead, [full_pace] tiles a minute") && findtext(told, "Fuel tank: 120 units an engine") && findtext(told, "Full tank lasts:") && findtext(told, "Range:") && findtext(told, "Lifting gas: 480 units"), "her summary tells them ([told])")
			naval_check(findtext(scout.summary_text(), "Full tank lasts:"), "inside the sheet's summary")
		naval_check(Y.stock["wood"] == 100 - 8 * 3 - 10 && Y.stock["cloth"] == 400 - 8 * 20, "the yard spends its stock (wood [Y.stock["wood"]], cloth [Y.stock["cloth"]])")
		naval_check(findtext(Y.air_refusal(null, examples[2]), "clear") || findtext(Y.air_refusal(null, examples[2]), "research"), "her deck blocks the next build")
		var/datum/air_draught/drawn = air_draught_survey(helm)
		if (istype(drawn))
			drawn.set_crew(scout.crew)
		naval_check(istype(drawn) && drawn.to_code() == scout.to_code(), "her lines are drawn back tile for tile ([istype(drawn) ? drawn.to_code() : drawn])")
		// Broken down for parts (craft/vehicle_breakdown.dm).
		naval_check(helm in Y.breakdown_targets(), "the yard offers to break her down")
		var/list/air_cost = Y.breakdown_cost(helm)
		naval_check(islist(air_cost) && air_cost["cloth"] == 8 * 20, "she is costed from her sheet (cloth [islist(air_cost) ? air_cost["cloth"] : air_cost])")
		var/obj/item/stack/material/rope/coil = new(locate(Y.x + 1, Y.y + 3, 1), 2)
		var/cloth_was = Y.stock["cloth"]
		var/list/got = Y.break_down(helm)
		naval_check(islist(got) && Y.stock["cloth"] == cloth_was + 160, "all her cloth goes back into stock ([Y.stock["cloth"]])")
		naval_check(QDELETED(helm) && !(locate(/obj/structure/airship_gas_cell) in locate(Y.x + 1, Y.y + 3, 1)) && !(locate(/obj/covers/airship_deck) in locate(Y.x + 1, Y.y + 3, 1)), "her helm, cells and deck are gone")
		naval_check(coil.loc == get_turf(Y), "loose rope aboard is set down by the yard")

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
