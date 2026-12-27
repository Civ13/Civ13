// Native DesignPlanner TGUI backend probe (never included in civ13.dme).
// Run via: py -3 tests/ship_draught/run_design_planner_probe.py
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/dp_probe/New()
	icon_update = FALSE
	return

// Headless DreamDaemon cannot attach a real /client to a mob, so this subclass
// stands in for a client-authenticated drawer only for ui_act() persistence checks.
/datum/design_planner_session/dp_probe_editable/can_edit_sheet(mob/living/human/H)
	return sheet && !QDELETED(sheet)

var/dp_failures = 0
var/dp_runtime_error = FALSE

/proc/dp_check(condition, label)
	if (!condition)
		dp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	dp_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		for (var/turf/T in block(locate(1, 1, 1), locate(20, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		dp_check_state_roundtrips()
		dp_check_mech_scaling()
		dp_check_topic_state_and_session()
		dp_check_discord_json_mode()
	catch(var/exception/e)
		dp_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = dp_failures, "runtime_error" = dp_runtime_error)), "dp_result.json")
	del(world)

/proc/dp_check_state_roundtrips()
	// SHIP (including GridCanvasViewport slots/furniture wire shape)
	var/datum/ship_draught/ship_base = new
	var/list/ship_state = design_planner_state("SHIP", ship_base)
	ship_state["name"] = "Probe Sloop"
	ship_state["grid"] = list("width" = 11, "height" = 15, "cells" = list("6,6" = list("base" = "w", "slots" = list("T"), "furniture" = "T"), "6,7" = list("base" = "w")))
	var/datum/ship_draught/ship_out = design_planner_plan_from_state("SHIP", ship_state, ship_base, "Probe Sloop")
	var/found_tiller = FALSE
	if (istype(ship_out))
		for (var/ck in ship_out.cells)
			var/list/sc = ship_out.cells[ck]
			if (islist(sc) && sc[2] == "T")
				found_tiller = TRUE
	dp_check(istype(ship_out) && ship_out.name == "Probe Sloop" && ship_out.cells.len == 2 && found_tiller, "SHIP state -> plan roundtrip (incl. slots/furniture)")
	qdel(ship_base)
	if (ship_out) qdel(ship_out)

	// HOUSE
	var/datum/house_plan/house_base = new
	var/list/house_state = list(
		"name" = "Probe Cottage",
		"lofts" = list(),
		"grid" = list("width" = HOUSE_PLAN_SIDE, "height" = HOUSE_PLAN_SIDE, "decks" = list("1" = list("3,3" = list("base" = "floor_w", "piece" = "T")))),
	)
	var/datum/house_plan/house_out = design_planner_plan_from_state("HOUSE", house_state, house_base, "Probe Cottage")
	dp_check(istype(house_out) && house_out.name == "Probe Cottage" && house_out.piece_key(1, 3, 3) == "T", "HOUSE state -> plan roundtrip")
	qdel(house_base)
	if (house_out) qdel(house_out)

	// CAR (including GridCanvasViewport slots array holding mover + part)
	var/list/car_exs = vehicle_draught_examples()
	var/datum/vehicle_draught/car_base = car_exs[1]
	for (var/i = 2, i <= car_exs.len, i++)
		qdel(car_exs[i])
	var/list/car_state = design_planner_state("CAR", car_base)
	car_state["name"] = "Probe Rover"
	var/list/car_painted = car_state["grid"]["cells"].Copy()
	car_painted["1,1"] = list("base" = "s", "slots" = list("W", "D"), "furniture" = "D")
	car_state["grid"]["cells"] = car_painted
	var/datum/vehicle_draught/car_out = design_planner_plan_from_state("CAR", car_state, car_base, "Probe Rover")
	var/list/cc = car_out ? car_out.cells["1,1"] : null
	dp_check(istype(car_out) && car_out.name == "Probe Rover" && car_out.axis == car_base.axis && islist(cc) && cc[2] == "W" && cc[3] == "D", "CAR state -> plan roundtrip (incl. mover+part slots)")
	qdel(car_base)
	if (car_out) qdel(car_out)

	// RAIL (GridCanvasViewport writes piece, not base)
	var/list/rail_state = list("name" = "Probe Line", "grid" = list("width" = RAIL_PLAN_SIDE, "height" = RAIL_PLAN_SIDE, "cells" = list("3,3" = list("piece" = "track"), "4,3" = list("piece" = "track"))))
	var/datum/rail_plan/rail_out = design_planner_plan_from_state("RAIL", rail_state, null, "Probe Line")
	dp_check(istype(rail_out) && rail_out.tile_count() == 2, "RAIL state -> plan roundtrip (piece key)")
	if (rail_out) qdel(rail_out)

	// STATION (GridCanvasViewport writes piece, not base)
	var/list/sp_keys = station_plan_pieces()
	var/first_sp = sp_keys[1]
	var/list/sta_state = list("name" = "Probe Outpost", "grid" = list("width" = STATION_PLAN_SIDE, "height" = STATION_PLAN_SIDE, "cells" = list("4,4" = list("piece" = first_sp))))
	var/datum/station_plan/sta_out = design_planner_plan_from_state("STATION", sta_state, null, "Probe Outpost")
	dp_check(istype(sta_out) && sta_out.module_count() == 1, "STATION state -> plan roundtrip (piece key)")
	if (sta_out) qdel(sta_out)

	// TRAIN
	var/list/tr_exs = train_draught_examples()
	var/datum/train_draught/tr_base = tr_exs[1]
	for (var/i = 2, i <= tr_exs.len, i++)
		qdel(tr_exs[i])
	var/list/tr_state = design_planner_state("TRAIN", tr_base)
	tr_state["name"] = "Probe Express"
	var/datum/train_draught/tr_out = design_planner_plan_from_state("TRAIN", tr_state, tr_base, "Probe Express")
	dp_check(istype(tr_out) && tr_out.name == "Probe Express" && tr_out.cars.len == tr_base.cars.len, "TRAIN state -> plan roundtrip")
	qdel(tr_base)
	if (tr_out) qdel(tr_out)

	// ROCKET
	var/list/rk_exs = rocket_plan_examples()
	var/datum/rocket_plan/rk_base = rk_exs[1]
	for (var/i = 2, i <= rk_exs.len, i++)
		qdel(rk_exs[i])
	var/list/rk_state = design_planner_state("ROCKET", rk_base)
	rk_state["name"] = "Probe Arrow"
	rk_state["stack"]["boosters"] = 2
	var/datum/rocket_plan/rk_out = design_planner_plan_from_state("ROCKET", rk_state, rk_base, "Probe Arrow")
	dp_check(istype(rk_out) && rk_out.name == "Probe Arrow" && rk_out.boosters == 2 && rk_out.stack.len == rk_base.stack.len, "ROCKET state -> plan roundtrip")
	qdel(rk_base)
	if (rk_out) qdel(rk_out)

	// WATER
	var/datum/waterworks_plan/w_base = new
	var/list/w_state = list(
		"name" = "Probe Aqueduct",
		"route" = list("mode" = "A", "steps" = list(list("x" = 1, "y" = 1, "part" = "I"), list("x" = 2, "y" = 1, "part" = "C"), list("x" = 3, "y" = 1, "part" = "U"))),
	)
	var/datum/waterworks_plan/w_out = design_planner_plan_from_state("WATER", w_state, w_base, "Probe Aqueduct")
	dp_check(istype(w_out) && w_out.name == "Probe Aqueduct" && w_out.route.len == 3, "WATER state -> plan roundtrip")
	qdel(w_base)
	if (w_out) qdel(w_out)

	// HARBOR
	var/datum/harbor_plan/h_base = new
	h_base.site = locate(5, 5, 1)
	h_base.heading = EAST
	var/list/h_state = list("route" = list("mode" = "dock", "length" = 12, "width" = 5, "hull" = "schooner", "heading" = EAST))
	var/datum/harbor_plan/h_out = design_planner_plan_from_state("HARBOR", h_state, h_base)
	dp_check(istype(h_out) && h_out.part == "dock" && h_out.length == 12 && h_out.width == 5 && h_out.site == h_base.site && h_out.heading == EAST, "HARBOR state -> plan roundtrip preserves site/heading")
	qdel(h_base)
	if (h_out) qdel(h_out)

/proc/dp_check_mech_scaling()
	var/datum/contraption_plan/M = new
	M.place("1,1", "L")
	M.place("7,7", "B")
	M.tie("1,1", "7,7")
	var/list/st = design_planner_state("MECH", M)
	var/list/nodes = st["graph"]["nodes"]
	dp_check(nodes.len == 2, "MECH state exports 2 nodes")
	var/list/n1 = nodes[1]
	var/list/n2 = nodes[2]
	dp_check(n1["x"] >= 14 && n1["y"] >= 12 && n2["x"] <= 326 && n2["y"] <= 288 && (n2["x"] - n1["x"]) >= 300, "MECH node coords scaled into 460x340 viewport space")
	var/datum/contraption_plan/M2 = design_planner_plan_from_state("MECH", st, M, "Probe Gate")
	dp_check(istype(M2) && M2.cells["1,1"] == "L" && M2.cells["7,7"] == "B" && M2.cords.len == 1, "MECH scaled state -> plan roundtrip")
	dp_check(design_planner_mech_cell("new-node", 14, 12) == "1,1" && design_planner_mech_cell("new-node", 326, 288) == "7,7", "MECH inverse coord mapping matches corners")
	qdel(M)
	if (M2) qdel(M2)

/proc/dp_check_topic_state_and_session()
	var/mob/living/human/dp_probe/H = new(locate(5, 5, 1))
	var/mob/living/human/dp_probe/other = new(locate(5, 5, 1))
	var/obj/item/ship_draught/sheet = new(locate(5, 5, 1))
	var/datum/design_planner_session/dp_probe_editable/S = new
	S.drawer = H
	S.sheet = sheet
	S.kind = "HOUSE"
	S.cached_plan = new /datum/house_plan
	design_planner_sessions()[H] = S
	dp_check(S.ui_max_payload_length("design_planner") == 65536 && S.ui_max_params("design_planner") == 12, "session overrides payload/param limits")
	var/datum/topic_state/design_planner/TS = new
	dp_check(TS.can_use_topic(S, other) == STATUS_CLOSE, "topic_state closes for wrong user")
	dp_check(TS.can_use_topic(S, H) == STATUS_CLOSE, "topic_state closes with no client attached")
	dp_check(S.ui_act("save", list(), other, null) == FALSE, "ui_act returns FALSE for unauthorized user")
	var/list/edited = list(
		"name" = "Saved Cottage",
		"lofts" = list(),
		"grid" = list("width" = HOUSE_PLAN_SIDE, "height" = HOUSE_PLAN_SIDE, "decks" = list("1" = list("2,2" = list("base" = "floor_w", "piece" = "T")))),
	)
	var/handled = S.ui_act("save", list("name" = "Saved Cottage", "code" = S.cached_plan:to_code(), "state" = json_encode(edited)), H, null)
	dp_check(handled == TRUE, "ui_act(save) returns TRUE")
	dp_check(S.status_text == "Saved on the sheet." && S.revision == 2, "ui_act(save) updates status and revision")
	var/datum/house_plan/saved_hp = house_plan_from_code(sheet.draught_code)
	dp_check(istype(saved_hp) && saved_hp.name == "Saved Cottage" && saved_hp.piece_key(1, 2, 2) == "T", "ui_act(save) persists mutated state JSON instead of stale code")
	if (saved_hp) qdel(saved_hp)
	// Verify MECH forecast action returns TRUE and sets status
	S.kind = "MECH"
	if (S.cached_plan) qdel(S.cached_plan)
	var/datum/contraption_plan/MP = new
	MP.place("1,1", "L")
	MP.place("2,1", "B")
	MP.tie("1,1", "2,1")
	S.cached_plan = MP
	var/fh = S.ui_act("forecast", list("trigger" = "1,1", "back" = 0, "state" = json_encode(design_planner_state("MECH", MP))), H, null)
	var/list/fc = S.last_forecast
	var/list/fc_lines = islist(fc) ? fc["lines"] : null
	dp_check(fh == TRUE && islist(fc) && fc["trigger_id"] == "1,1" && islist(fc_lines) && fc_lines.len > 0, "ui_act(forecast) returns TRUE and records {trigger_id, lines}")
	// Verify HARBOR survey_site action returns TRUE and sets site/heading
	S.kind = "HARBOR"
	if (S.cached_plan) qdel(S.cached_plan)
	S.cached_plan = new /datum/harbor_plan
	var/sh = S.ui_act("domain_action", list("domain_action" = "survey_site"), H, null)
	dp_check(sh == TRUE && S.cached_plan:site == H.loc, "ui_act(survey_site) returns TRUE and surveys H.loc")
	// Verify force_classic_designer flag resets cleanly
	sheet.force_classic_designer = TRUE
	dp_check(sheet.open_design_planner_tgui(H, "HOUSE", null) == FALSE && sheet.force_classic_designer == FALSE, "force_classic_designer bypasses TGUI once and resets")
	qdel(S)
	dp_check(design_planner_sessions()[H] == null, "Destroy() cleans design_planner_sessions registry")
	qdel(TS)
	qdel(sheet)
	qdel(H)
	qdel(other)

/proc/dp_check_discord_json_mode()
	var/list/page_ans = discord_plan_answer(list("op" = "page", "kind" = "HOUSE", "format" = "json"))
	dp_check(page_ans["mode"] == "json" && page_ans["template"] == "design_planner.tmpl" && islist(page_ans["data"]["catalog"]), "discord page JSON returns envelope")
	var/list/edited = list(
		"name" = "Discord House",
		"lofts" = list(),
		"grid" = list("width" = HOUSE_PLAN_SIDE, "height" = HOUSE_PLAN_SIDE, "decks" = list("1" = list("4,4" = list("base" = "floor_w", "piece" = "T")))),
	)
	var/list/save_ans = discord_plan_answer(list("op" = "act", "action" = "save", "kind" = "HOUSE", "format" = "json", "name" = "Discord House", "code" = page_ans["code"], "payload" = json_encode(edited)))
	var/datum/house_plan/dp_hp = house_plan_from_code(save_ans["code"])
	dp_check(save_ans["note"] == "Saved in the app." && istype(dp_hp) && dp_hp.name == "Discord House" && dp_hp.piece_key(1, 4, 4) == "T", "discord act(save) applies payload state JSON instead of stale code")
	if (dp_hp) qdel(dp_hp)
	var/list/mech_ans = discord_plan_answer(list("op" = "page", "kind" = "MECH", "format" = "json"))
	var/list/mech_state = mech_ans["data"]["state"]
	mech_state["graph"]["nodes"] = list(
		list("id" = "1,1", "key" = "L", "x" = 14, "y" = 12),
		list("id" = "2,1", "key" = "B", "x" = 66, "y" = 12),
	)
	mech_state["graph"]["edges"] = list(list("from" = "1,1", "to" = "2,1", "bus" = "cord"))
	var/list/fc_ans = discord_plan_answer(list("op" = "act", "action" = "forecast", "kind" = "MECH", "format" = "json", "trigger" = "1,1", "back" = "0", "payload" = json_encode(mech_state)))
	var/list/dfc = fc_ans["data"]["state"]["graph"]["forecast"]
	var/list/dfc_lines = islist(dfc) ? dfc["lines"] : null
	dp_check(islist(dfc) && dfc["trigger_id"] == "1,1" && islist(dfc_lines) && dfc_lines.len > 0, "discord act(forecast) returns {trigger_id, lines}")
