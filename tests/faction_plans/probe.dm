// Native faction plans probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME. It drives faction_plans.dm: a pegged hut and a vehicle sheet posted on a
// work board, approved, copied, claimed, built and finished.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/plan_probe/New()
	map = src
/obj/map_metadata/plan_probe/uses_durable_metadata()
	return TRUE
var/plan_p_failures = 0
var/plan_p_runtime_error = FALSE
/proc/plan_p_check(condition, label)
	if (!condition)
		plan_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	plan_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		new /obj/map_metadata/plan_probe
		map.ID = MAP_NOMADS_GAIA
		map.persistence = TRUE
		if (!all_species.len)
			makeDatumRefLists()
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		time_of_day = "Morning"
		plan_p_checks()
	catch(var/exception/e)
		plan_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = plan_p_failures, "runtime_error" = plan_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/plan_p_member(name, account, x, y)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.real_name = name
	H.name = name
	H.civilization = "Eagles"
	H.take_persistence_ownership(account)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	H.stat = CONSCIOUS
	human_mob_list |= H
	return H

/// Presses a board button as H.
/proc/plan_p_press(obj/structure/noticeboard/B, mob/living/human/H, action, id)
	B.ui_act(action, list("value" = "[id]"), H, null)

/// Builds what the pegs of set_id ask for on their tiles, at most n pieces.
/proc/plan_p_build(set_id, n = INFINITY)
	. = 0
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		for (var/want in M.want_list())
			if (. >= n)
				return
			switch (build_marker_want_kind(want))
				if ("wall")
					var/path = house_plan_pieces()["T"]["type"]
					new path(M.loc)
				if ("door")
					var/path = house_plan_pieces()["D"]["type"]
					new path(M.loc)
				if ("roof")
					new /obj/roof/wood(M.loc)
				else
					continue
			.++

/proc/plan_p_checks()
	var/mob/living/human/L = plan_p_member("Ada Reeve", "adareeve", 6, 5)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/W = plan_p_member("Bo Tanner", "botanner", 5, 6)
	var/mob/living/human/X = plan_p_member("Cy Fox", "cyfox", 5, 5)
	X.civilization = "Wolves"
	var/obj/structure/noticeboard/B = new(locate(6, 6, 1))
	B.anchored = TRUE
	B.work_order_faction = "Eagles"
	B.work_orders_register()

	// A three by three hut: walls, a door and a roof, pegged out at 15,15.
	var/datum/house_plan/D = new
	D.name = "Tanner hut"
	for (var/x in 1 to 3)
		for (var/y in 1 to 3)
			D.set_cell(1, x, y, null, (x == 2 && y == 2) ? null : ((x == 2 && y == 3) ? "D" : "T"), "w")
	var/obj/item/ship_draught/S = new(W)
	W.put_in_hands(S)
	S.take_house(D)
	plan_p_check(findtext(B.plans_post(W), "Peg the plan out"), "a building must be pegged out before it is posted")
	var/set_id = "house-botanner-1-1"
	S.peg_x = 14
	S.peg_y = 18
	S.peg_z = 1
	S.peg_set = set_id
	house_plan_peg_out(D, 1, S.peg_x, S.peg_y, 1, set_id)
	plan_p_check(length(build_markers_of(set_id)) == 9, "the hut takes nine pegs")

	// Posting and approval.
	plan_p_check(!B.plans_panel(X) && B.plans_post(X), "an outsider neither reads nor posts plans")
	B.ui_act("plan_post", list("wanted" = "1"), W, null)
	var/list/row = map.faction_plan("Eagles", set_id)
	plan_p_check(row && row["status"] == "proposed" && row["x"] == 15 && row["y"] == 15 && row["total"] == 17, "a member's sheet is a proposal with its site and seventeen pieces ([json_encode(row)])")
	plan_p_check(map.faction_plan_rank("Eagles", set_id) == 0 && !length(map.faction_open_plans("Eagles")) && !length(build_markers_shared_with(set_id)), "nobody works on a proposal and its pegs stay private")
	plan_p_check(B.plans_post(W) == "That plan is already posted.", "a plan is posted once")
	plan_p_press(B, W, "plan_open", set_id)
	plan_p_check(row["status"] == "proposed", "a member can't approve")
	plan_p_press(B, L, "plan_open", set_id)
	plan_p_check(row["status"] == "open" && build_markers_shared_with(set_id) == "Eagles" && map.faction_plan_rank("Eagles", set_id) == 1, "the leader approves it and the faction sees its pegs")
	plan_p_check(isnull(map.faction_plan_rank("Eagles", "house-other-1-1")), "pegs never posted have no place in the list")

	// Working from a copy.
	var/obj/item/ship_draught/copy = new(L)
	L.put_in_hands(copy)
	plan_p_check(B.plans_copy(L, row), "a copy needs a pen")
	var/obj/item/weapon/pen/pen = new(L)
	L.put_in_hands(pen)
	plan_p_check(!B.plans_copy(L, row) && copy.draught_code == S.draught_code && copy.peg_set == set_id && copy.peg_x == 14 && copy.peg_z == 1, "a copy carries the drawing and its site")
	copy.house_pegs_forget(L)
	plan_p_check(length(build_markers_of(set_id)) == 9 && copy.peg_set == set_id, "a copy can't pull up the pegs of a posted plan")
	plan_p_check(!faction_plan_redrawn(L, set_id, S.draught_code) && faction_plan_redrawn(L, set_id, "C13HOUSE/other"), "a redrawn sheet can't move the posted plan's pegs")

	// Progress, with nobody of the faction near the site.
	for (var/mob/living/human/H in list(L, W, X))
		H.forceMove(locate(H.x, H.y, 1))
	plan_p_check(plan_p_build(set_id, 4) == 4, "four pieces are built")
	plan_p_wait(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(plan_p_left), row, 13))
	plan_p_check(plan_p_left(row, 13) && findtext(faction_plan_text(row), "4 of 17 pieces built") && findtext(faction_plan_text(row), "That takes about"), "the board counts them: [faction_plan_text(row)]")
	plan_p_press(B, L, "plan_pause", set_id)
	plan_p_check(map.faction_plan_rank("Eagles", set_id) == 0, "a paused plan is not worked on")
	plan_p_press(B, L, "plan_open", set_id)
	map.recruitment_rename_faction("Eagles", "Hawks")
	plan_p_check(map.faction_plan("Hawks", set_id) == row && build_markers_shared_with(set_id) == "Hawks", "plans and their pegs follow a renamed faction")
	map.recruitment_rename_faction("Hawks", "Eagles")

	// Vehicles.
	var/list/examples = vehicle_draught_examples()
	var/datum/vehicle_draught/V = examples[1]
	var/obj/structure/car_workshop/press = new(locate(4, 6, 1))
	var/obj/item/ship_draught/sheet = new(W)
	W.drop_from_inventory(S)
	W.put_in_hands(sheet)
	sheet.take_vehicle(V)
	plan_p_check(sheet.build_place_label(W) && !S.build_place_label(W), "a vehicle sheet can mark its place; a house is pegged out instead")
	sheet.mark_build_place(W)
	plan_p_check(sheet.build_x == press.x && sheet.build_y == press.y && sheet.build_z == 1, "the workshop beside the member is its place")
	plan_p_check(B.plans_post(W, 0) && B.plans_post(W, 1.5) && B.plans_post(W, 21), "a wrong number to build is refused")
	B.ui_act("plan_post", list("wanted" = "2"), W, null)
	var/list/rows = map.faction_plans("Eagles")
	var/list/car = rows.len == 2 ? rows[2] : null
	plan_p_check(car && car["kind"] == "vehicle" && car["wanted"] == 2 && car["x"] == press.x, "two of the vehicle are proposed at the workshop")
	var/id = car["id"]
	var/bo = W.persistence_owner_ckey
	var/ada = L.persistence_owner_ckey
	plan_p_check(!map.claim_faction_plan("Eagles", id, bo, "Bo Tanner"), "a proposal can't be taken on")
	plan_p_press(B, L, "plan_open", id)
	plan_p_press(B, L, "plan_up", id)
	rows = map.faction_open_plans("Eagles")
	plan_p_check(rows[1] == car && map.faction_plan_rank("Eagles", set_id) == 2, "the leader moves it to the top")
	plan_p_press(B, W, "plan_claim", id)
	plan_p_check(faction_plan_claimant(car) == bo && !map.claim_faction_plan("Eagles", id, ada, "Ada Reeve"), "one member takes it on")
	car["claimed_at"] = world.realtime - 900000
	plan_p_check(map.claim_faction_plan("Eagles", id, ada, "Ada Reeve"), "a stale claim lapses")
	plan_p_press(B, L, "plan_release", id)
	plan_p_check(!faction_plan_claimant(car), "a claim can be given up")

	press.sheet_project = car["code"]
	faction_plan_laid_by(press, car["code"], W)
	press.project_done = 3
	plan_p_check(faction_plan_claimant(car) == bo && findtext(faction_plan_text(car), "Under way: 3 of"), "laying it down claims it and shows its pieces: [faction_plan_text(car)]")
	press.end_sheet_project()
	plan_p_check(!faction_plan_progress(car) && isnull(car["at"]), "an abandoned sheet is not under way")
	press.sheet_project = car["code"]
	faction_plan_laid_by(press, car["code"], W)
	faction_plan_finished_at(press, car["code"], X)
	press.end_sheet_project()
	plan_p_check(car["built"] == 1 && car["status"] == "open" && !faction_plan_claimant(car), "rolling it out counts one, whoever turned the crank")
	faction_plan_finished_at(press, car["code"], W)
	plan_p_check(car["built"] == 2 && car["status"] == "done", "the last one finishes the plan")
	plan_p_check(!map.faction_plan_vehicle_built("Eagles", id), "a finished plan counts no more")

	var/list/panel = B.plans_panel(L)
	plan_p_check(panel && length(panel["items"]) == 2, "the board lists both plans")

	// The hut is finished.
	plan_p_build(set_id)
	plan_p_wait(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(plan_p_done), row))
	plan_p_check(row["status"] == "done" && !length(build_markers_of(set_id)) && !length(map.faction_open_plans("Eagles")), "the last piece finishes the building's plan")
	row["done_at"] = world.realtime - 2600000
	plan_p_check(length(map.faction_plans("Eagles")) == 1, "a finished plan leaves the board in time")
	plan_p_press(B, W, "plan_remove", id)
	plan_p_check(length(map.faction_plans("Eagles")) == 1, "a member can't take an approved plan down")
	plan_p_press(B, L, "plan_remove", id)
	plan_p_check(!length(map.faction_plans("Eagles")), "the leader can")
	var/list/saved = json_decode(json_encode(map.recruitment_state()))
	plan_p_check(islist(saved["plans"]), "the plans are plain data that saves")

/proc/plan_p_left(list/row, n)
	var/sum = 0
	var/list/left = row["left"]
	for (var/label in left)
		sum += left[label]
	return sum == n

/proc/plan_p_done(list/row)
	return row["status"] == "done"

/// Waits for done, at most 40 seconds.
/proc/plan_p_wait(datum/callback/done)
	var/deadline = world.time + 40 SECONDS
	while (world.time < deadline && !done.Invoke())
		sleep(5)
