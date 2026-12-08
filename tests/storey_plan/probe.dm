// Full-source probe: the building plan display (storey_plan_mfd.dm). A walled
// house with a locked side room, a loft over part of it and a crawlspace under
// it: which storeys are listed and named, what the footprint leaves blank, the
// support grades, the rows sent only when they change, and the orders.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_plan_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_plan_probe/New()
	map = src

/turf/floor/plating/storey_plan_probe

/mob/living/human/storey_plan_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_plan_probe_checks = 0
// The first failed check and whether the run reached its end: a thrown
// exception can be lost once a proc in the run has slept, so the result never
// rests on the throw alone.
var/storey_plan_probe_failed = null
var/storey_plan_probe_finished = FALSE

/proc/storey_plan_probe_assert(ok, label)
	storey_plan_probe_checks++
	if (!ok)
		if (!storey_plan_probe_failed)
			storey_plan_probe_failed = label
		throw EXCEPTION(label)

/proc/storey_plan_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_plan_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_plan_probe_refusal(x, y, path, mob/user = null)
	return storey_land_build_refusal(locate(x, y, 1), path, user)

/proc/storey_plan_probe_build(x, y, path, mob/user, dir = SOUTH)
	var/obj/O = new path(locate(x, y, 1))
	O.dir = dir
	storey_fitting_settle(O, user)
	return O


/proc/storey_plan_probe_row(list/S, n, layer, x, y)
	var/list/entries = S["storeys"]
	var/list/E = entries[n]
	var/list/rows = E[layer]
	var/col = x - S["ox"]
	var/row = S["oy"] - y
	if (row < 0 || row >= rows.len || col < 0 || col >= S["w"])
		return null
	return copytext(rows[row + 1], col + 1, col + 2)

/proc/storey_plan_probe_index(list/S, name)
	var/list/names = S["names"]
	return names.Find(name)

/proc/storey_plan_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_plan_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	building_collapse_running = TRUE
	storey_plan_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	storey_plan_probe_assert(storey_plan_grade(list(1, 4)) == "g" && storey_plan_grade(list(2, 2)) == "a" && storey_plan_grade(null) == "r" && storey_plan_grade(list(1, 4), TRUE) == "r", "grade_bands")

	// A house walled in rock, x 10-16, y 10-13; a locked room at x 16 behind a wall at x 15.
	for (var/x = 9 to 17)
		for (var/y = 9 to 14)
			if (x == 9 || x == 17 || y == 9 || y == 14 || (x == 15))
				locate(x, y, 1).ChangeTurf(/turf/wall/rockwall)
			else
				new /obj/roof/wood(locate(x, y, 1))
	new /obj/structure/mine_support/stone(locate(12, 12, 1))
	var/mob/living/human/storey_plan_probe/bob = storey_plan_probe_actor(14, 13, "Bob")
	var/mob/living/human/storey_plan_probe/ann = storey_plan_probe_actor(11, 11, "Ann")
	var/obj/structure/loft_stairs/built/S1 = storey_plan_probe_build(11, 10, /obj/structure/loft_stairs/built, bob, EAST)
	var/obj/structure/loft/built/F1 = storey_plan_probe_build(12, 10, /obj/structure/loft/built, bob)
	storey_plan_probe_build(13, 10, /obj/structure/loft/built, bob)
	storey_plan_probe_build(13, 11, /obj/structure/loft/built, bob)
	storey_plan_probe_assert(F1.storey == 1 && F1.structural, "loft_laid")
	storey_plan_probe_assert(storey_plan_indoors(ann), "ann_is_indoors")
	var/mob/living/human/storey_plan_probe/out = storey_plan_probe_actor(3, 3, "Out")
	storey_plan_probe_assert(!storey_plan_indoors(out), "outdoors_is_not_a_building")
	storey_plan_probe_assert(findtext(storey_plan_open(out), "not inside"), "no_plan_outdoors")

	// The snapshot from the ground floor.
	var/list/S = storey_plan_take(ann)
	storey_plan_probe_assert(S && S["z"] == 1, "snapshot_taken")
	var/ground = storey_plan_probe_index(S, "Ground floor")
	var/loft = storey_plan_probe_index(S, "Loft 1")
	storey_plan_probe_assert(ground && loft == ground + 1 && S["here"] == ground, "storeys_bottom_up")
	storey_plan_probe_assert(!storey_plan_probe_index(S, "Crawlspace"), "no_crawlspace_yet")
	storey_plan_probe_assert(S["w"] <= 24 && S["h"] <= 24, "footprint_capped")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "p", 15, 11) != " ", "wall_beside_seen")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "f", 16, 11) == " " || isnull(storey_plan_probe_row(S, ground, "f", 16, 11)), "locked_room_blank")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "p", 11, 10) == "^", "stairs_up_on_the_ground")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "p", 12, 12) == "P", "stone_pillar_on_the_ground")
	storey_plan_probe_assert(storey_plan_probe_row(S, loft, "f", 12, 10) == "w" && storey_plan_probe_row(S, loft, "f", 11, 11) == " ", "loft_boards_only_where_laid")
	storey_plan_probe_assert(storey_plan_probe_row(S, loft, "p", 12, 10) == "x", "stairs_arrive_on_the_loft")
	var/g = storey_plan_probe_row(S, loft, "g", 13, 11)
	storey_plan_probe_assert(g == "g" || g == "a", "loft_held")
	var/list/me = S["me"]
	storey_plan_probe_assert(me[1] == 11 - S["ox"] && me[2] == S["oy"] - 11, "viewer_marked")
	var/found_pillar = FALSE
	for (var/list/sup in S["supports"])
		if (sup[1] == 12 - S["ox"] && sup[2] == S["oy"] - 12 && sup[5] == 2 && sup[6] == 4)
			found_pillar = TRUE
	storey_plan_probe_assert(found_pillar, "pillar_reach_ring")

	// A crawlspace under the floor shows only once a way down is in sight.
	var/obj/structure/loft/crawlspace/C = new(locate(14, 11, 1))
	storey_plan_probe_assert(!storey_plan_probe_index(storey_plan_take(ann), "Crawlspace"), "hidden_crawlspace_stays_hidden")
	var/obj/structure/loft_stairs/hatch/hatch = new(locate(14, 12, 1))
	hatch.dir = NORTH
	S = storey_plan_take(ann)
	var/crawl = storey_plan_probe_index(S, "Crawlspace")
	storey_plan_probe_assert(crawl && crawl < storey_plan_probe_index(S, "Ground floor"), "crawlspace_listed_below")
	storey_plan_probe_assert(storey_plan_probe_row(S, crawl, "f", 14, 11) == "k", "crawlspace_drawn")
	storey_plan_probe_assert(storey_plan_probe_row(S, storey_plan_probe_index(S, "Ground floor"), "p", 14, 12) == "v", "hatch_is_a_way_down")
	qdel(hatch)
	qdel(C)

	// Services, water and exits.
	var/obj/item/connector/riser/R0 = new(locate(13, 11, 1))
	R0.anchored = TRUE
	var/obj/item/connector/riser/R1 = new(locate(13, 11, 1))
	R1.anchored = TRUE
	R1.loft_item_put_up(1)
	storey_plan_probe_assert(storey_of(R1) == 1 && storey_of(R0) == 0, "risers_on_two_storeys")
	var/obj/item/connector/riser/lone = new(locate(11, 12, 1))
	lone.anchored = TRUE
	S = storey_plan_take(ann)
	ground = storey_plan_probe_index(S, "Ground floor")
	loft = storey_plan_probe_index(S, "Loft 1")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "v", 13, 11) == "u" && storey_plan_probe_row(S, loft, "v", 13, 11) == "d", "riser_pair_up_and_down")
	storey_plan_probe_assert(storey_plan_probe_row(S, ground, "v", 11, 12) == "!", "lone_riser_flagged")
	var/list/by = S["faults_by"]
	var/list/service_faults = by["SERVICES"]
	storey_plan_probe_assert(service_faults[ground] == 1 && service_faults[loft] == 0, "service_faults_counted")
	storey_plan_probe_assert(storey_plan_probe_row(S, loft, "a", 12, 10) == "0" && storey_plan_probe_row(S, loft, "a", 11, 11) == " ", "dry_loft")
	var/list/loft_entry = S["storeys"][loft]
	storey_plan_probe_assert(!loft_entry["noexit"] && loft_entry["xbad"] == 0, "loft_has_a_way_down")
	storey_plan_probe_assert(findtext(storey_plan_inspect(S, loft, 12 - S["ox"], S["oy"] - 10, "WATER"), "dry"), "inspect_water")
	storey_plan_probe_assert(findtext(storey_plan_inspect(S, ground, 11 - S["ox"], S["oy"] - 12, "SERVICES"), "no partner"), "inspect_lone_riser")
	storey_plan_probe_assert(findtext(storey_plan_inspect(S, loft, 12 - S["ox"], S["oy"] - 10, "EXITS"), "arrive"), "inspect_landing")
	qdel(lone)
	qdel(R0)
	qdel(R1)

	// The display: rows go once, then only when the plan changes.
	var/obj/storey_plan_survey/survey = new(null, ann)
	var/datum/vehicle_mfd/V = new
	V.viewer = ann
	V.source = survey
	V.page = "PLAN"
	storey_plan_probe_assert(survey.mfd_kind() == "building" && ("SUPPORT" in survey.mfd_pages(ann)) && ("EXITS" in survey.mfd_pages(ann)) && !survey.mfd_pages(bob), "pages_for_the_owner_only")
	storey_plan_probe_assert(survey.mfd_usable(ann) && !survey.mfd_usable(bob), "usable_by_the_owner")
	var/list/R = survey.mfd_reading("PLAN", ann, V)
	storey_plan_probe_assert(R["storeys"] && R["storey"] == R["here"], "first_reading_has_rows")
	R = survey.mfd_reading("PLAN", ann, V)
	storey_plan_probe_assert(isnull(R["storeys"]) && R["rev"] == survey.rev, "rows_not_sent_again")
	R = survey.mfd_reading("SUPPORT", ann, V)
	storey_plan_probe_assert(R["storeys"] && R["supports"], "support_page_sends_supports")
	var/before = survey.rev
	F1.storey_set_sagging(TRUE)
	survey.taken_at -= 1000
	R = survey.mfd_reading("SUPPORT", ann, V)
	storey_plan_probe_assert(survey.rev == before + 1 && R["storeys"], "sag_redraws")
	S = survey.snapshot
	storey_plan_probe_assert(storey_plan_probe_row(S, storey_plan_probe_index(S, "Loft 1"), "g", 12, 10) == "r", "sag_is_red")
	F1.storey_set_sagging(FALSE)

	// Orders: up and down through the storeys, inspecting a tile.
	var/start = V.setting("storey", survey.snapshot["here"])
	storey_plan_probe_assert(isnull(survey.mfd_order("SUPPORT", "up", null, ann, V)) && V.setting("storey") == start + 1, "up_a_storey")
	survey.taken_at -= 1000
	var/said = survey.mfd_order("SUPPORT", "inspect", "[12 - S["ox"]],[S["oy"] - 10]", ann, V)
	storey_plan_probe_assert(findtext(said, "Held by"), "inspect_says_what_holds_it")
	said = survey.mfd_order("SUPPORT", "inspect", "[S["w"] - 1],0", ann, V)
	storey_plan_probe_assert(istext(said), "inspect_any_tile")
	storey_plan_probe_assert(isnull(survey.mfd_order("SUPPORT", "down", null, ann, V)) && V.setting("storey") == start, "down_a_storey")
	// The trace and designer keys want a sheet in hand, and tracing wants the storey stood on.
	storey_plan_probe_assert(findtext(survey.mfd_order("PLAN", "trace", null, ann, V), "Hold a blank sheet"), "trace_wants_a_sheet")
	storey_plan_probe_assert(findtext(survey.mfd_order("PLAN", "designer", null, ann, V), "Hold a house plan"), "designer_wants_a_plan")
	V.set_setting("storey", start + 1)
	storey_plan_probe_assert(findtext(survey.mfd_order("PLAN", "trace", null, ann, V), "storey you stand on"), "trace_only_where_you_stand")
	V.set_setting("storey", start)
	storey_plan_probe_assert(findtext(survey.mfd_order("SUPPORT", "storey", "99", ann, V), "no such"), "no_storey_99")

	// House plans laid as lofts: placement, the code, the checks, the pegs.
	var/datum/house_plan/D = new
	D.name = "probe loft"
	storey_plan_probe_assert(!D.set_loft(1, TRUE) && D.set_loft(2, TRUE) && D.is_loft(2), "storey_2_may_be_a_loft")
	var/list/at2 = D.place(2, 1)
	storey_plan_probe_assert(at2 && at2[1] == 1 && at2[2] == 1 && D.storey_at(1, 1, 1) == 2 && D.storey_at(1, 0, 1) == 1, "loft_placed_on_the_same_level")
	for (var/list/xy in list(list(3, 5), list(4, 5), list(4, 4), list(2, 4)))
		D.set_roof(1, xy[1], xy[2], "w")
	D.set_piece(1, 2, 5, "U")
	D.set_piece(1, 3, 4, "P")
	storey_plan_probe_assert(D.stack_top(1) == 2 && D.stack_base(2) == 1 && D.roof_check_storey(2) == 1 && D.roof_is_loft_floor(1), "stack_known")
	var/datum/design_report/report = D.check_design()
	var/found_roof = FALSE
	for (var/text in report.texts(DESIGN_ERROR))
		if (findtext(text, "A loft goes under a roof"))
			found_roof = TRUE
	qdel(report)
	storey_plan_probe_assert(found_roof, "loft_needs_a_roof_on_top")
	for (var/list/xy in list(list(3, 5), list(4, 5), list(4, 4), list(2, 4)))
		D.set_roof(2, xy[1], xy[2], "w")
	report = D.check_design()
	found_roof = FALSE
	for (var/text in report.texts(DESIGN_ERROR))
		if (findtext(text, "A loft goes under a roof"))
			found_roof = TRUE
	qdel(report)
	storey_plan_probe_assert(!found_roof, "roofed_loft_passes")
	var/code = D.to_code()
	var/datum/house_plan/back = house_plan_from_code(code)
	storey_plan_probe_assert(findtext(code, "/2") && back && back.is_loft(2) && !back.is_loft(3), "code_keeps_lofts")
	qdel(back)
	storey_plan_probe_assert(("loftstairs=loft stairs" in D.tile_wants(1, 2, 5)) && ("loftfloor=loft floor" in D.tile_wants(2, 3, 5)), "loft_wants")
	var/list/ground_wants = D.tile_wants(1, 3, 5)
	storey_plan_probe_assert(("roof=" + house_plan_roofs()["w"]["name"]) in ground_wants, "real_roof_on_the_room")
	storey_plan_probe_assert(!length(D.tile_wants(2, 3, 5) & list("roof=" + house_plan_roofs()["w"]["name"])), "no_roof_peg_on_the_loft")
	storey_plan_probe_assert(build_marker_built("loftfloor", locate(12, 10, 1), 1) && !build_marker_built("loftfloor", locate(11, 11, 1), 1), "loft_floor_built_check")
	storey_plan_probe_assert(build_marker_built("loftstairs", locate(11, 10, 1), 0), "loft_stairs_built_check")
	var/list/pegged = house_plan_peg_out(D, 2, 9, 15, 1, "probe-set", 1)
	storey_plan_probe_assert(pegged && pegged["pegs"] == 1 && build_marker_at(locate(11, 11, 1), "probe-set", 1) && !build_marker_at(locate(11, 11, 1), "probe-set", 0), "loft_pegs_on_their_storey")
	storey_plan_probe_assert(build_markers_pull("probe-set", 1, 0) == 0 && build_markers_pull("probe-set", 1, 1) == 1, "pull_by_storey")

	// The plan sheet in hand: the SHEET page.
	var/obj/item/ship_draught/sheet = new(locate(11, 11, 1))
	sheet.draught_code = D.to_code()
	sheet.peg_x = 9
	sheet.peg_y = 15
	sheet.peg_z = 1
	ann.put_in_active_hand(sheet)
	storey_plan_probe_assert(storey_plan_sheet_of(ann) == sheet, "sheet_in_hand")
	S = storey_plan_take(ann)
	loft = storey_plan_probe_index(S, "Loft 1")
	var/list/loft_plan = S["storeys"][loft]
	storey_plan_probe_assert(loft_plan["plan"] == 2 && S["sheet"] == "probe loft", "sheet_storey_matched")
	storey_plan_probe_assert(storey_plan_probe_row(S, loft, "ps", 12, 10) == "+" && storey_plan_probe_row(S, loft, "ps", 11, 11) == "-" && storey_plan_probe_row(S, loft, "pp", 11, 11) == "l", "sheet_built_and_left")
	var/list/sheet_faults = S["faults_by"]["SHEET"]
	storey_plan_probe_assert(sheet_faults[loft] == 1, "sheet_left_counted")
	ann.drop_from_inventory(sheet)
	qdel(sheet)
	qdel(D)

	// Up on the loft: the plan is taken from there.
	ann.forceMove(get_turf(S1))
	storey_plan_probe_assert(ann.loft_climb(S1) && storey_of(ann) == 1, "ann_up")
	S = storey_plan_take(ann)
	storey_plan_probe_assert(S && S["here"] == storey_plan_probe_index(S, "Loft 1"), "here_on_the_loft")
	var/datum/house_plan/traced = new
	traced.set_loft(2, TRUE)
	storey_plan_probe_assert(house_plan_trace_loft(traced, 2, ann, 1, 9, 15) >= 3 && traced.roof_key(1, 3, 5) == "w" && traced.roof_key(1, 4, 4) == "w" && !traced.has_roof(1, 2, 4), "loft_traced_as_boards")
	qdel(traced)
	V.viewer = null
	V.source = null
	qdel(survey)
	storey_plan_probe_finished = TRUE

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_plan_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && storey_plan_probe_failed)
		error = storey_plan_probe_failed
	if (!error && !storey_plan_probe_finished)
		error = "the run stopped after [storey_plan_probe_checks] checks"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_plan_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
