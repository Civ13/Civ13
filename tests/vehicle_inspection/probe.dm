// Inspect vehicle window (docs/vehicle-maintenance.md, vehicle_inspection.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_inspection_probe/New()
	return
var/body_failures = 0
var/body_runtime_error = FALSE
/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/body_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// A bare 2x2 car: frames on an axis, nothing else.
	var/obj/structure/vehicleparts/axis/car/A = new(locate(4, 4, 1))
	A.dir = NORTH
	var/list/frames = list()
	for (var/xy in list(list(4, 5), list(5, 5), list(4, 4), list(5, 4)))
		var/obj/structure/vehicleparts/frame/F = new(locate(xy[1], xy[2], 1))
		F.dir = NORTH
		F.axis = A
		frames += F
	A.components = frames.Copy()
	var/obj/structure/vehicleparts/frame/FL = frames[1]
	var/obj/structure/vehicleparts/frame/FR = frames[2]

	A.check_corners()
	body_check(A.corners[1] == FR && A.corners[2] == FL, "the front corners are found")
	body_check(A.frame_place(FL) == "front left" && A.frame_place(frames[4]) == "rear right", "frames are named by where they sit")

	var/list/why = A.drive_needs()
	body_check(("an engine" in why) && ("a driver's seat" in why) && ("4 wheels" in why), "a bare frame says what it still needs to drive")

	// Job ids round trip and are checked.
	var/id = A.job_id("fit_body", FL, "left")
	var/list/job = A.parse_job(id)
	body_check(job && job[1] == "fit_body" && job[2] == FL && job[3] == "left", "a job id names the job, frame and side")
	body_check(!A.parse_job("explode:1:left") && !A.parse_job("fit_body:99:left") && !A.parse_job("fit_body:1:up") && !A.parse_job(5), "a forged job id is refused")
	body_check(A.parse_job(A.job_id("fit_seat"))[2] == null, "a job with no frame parses")

	// The window's rows build on a bare frame, with Fit buttons on empty slots.
	var/list/wheels = A.wheel_rows()
	body_check(wheels.len == 4 && wheels[1]["label"] == "Front left" && wheels[1]["value"] == "Empty" && wheels[1]["buttons"][1]["label"] == "Fit", "every empty corner offers Fit, left first")
	var/list/engine_rows = A.engine_rows()
	body_check(engine_rows.len >= 2 && engine_rows[1]["label"] == "Engine" && engine_rows[1]["tone"] == "warn", "no engine is a warning with Fit")
	var/list/body = A.body_rows("front") + A.body_rows("left") + A.body_rows("right") + A.body_rows("back")
	body_check(body.len == 8, "a 2x2 car has eight outer sides")
	var/list/fronts = A.body_rows("front")
	body_check(fronts.len == 2 && fronts[1]["label"] == "Left", "front rows are named along the side")
	var/list/lefts = A.body_rows("left")
	body_check(lefts.len == 2 && lefts[1]["label"] == "Front" && lefts[2]["label"] == "Rear", "flank rows read front to rear")
	var/list/keep_left = FL.w_left
	FL.w_left = list("none", TRUE, TRUE, 0, 0.1, FALSE, FALSE)
	var/list/hull_row = null
	for (var/list/R in A.body_rows("left"))
		if (findtext(R["value"], "Hull"))
			hull_row = R
	body_check(hull_row && hull_row["value"] == "Hull, 100%", "a factory hull wall of 0.1 health reads Hull, 100% ([hull_row ? hull_row["value"] : "no row"])")
	FL.w_left = keep_left
	var/list/electric = A.electric_rows()
	body_check(electric.len == 3, "the battery and two front headlight rows show")

	// What a worker can reach: carried first, then the vehicle's floor.
	var/mob/living/W = new(locate(8, 8, 1))
	var/datum/vehicle_jobs/Q = new(W, A)
	body_check(Q.missing(list("fit_body", FL, "left")) == "a car door, window or panel", "a missing part is named")
	var/obj/item/vehicle_body_part/door/D = new(locate(4, 4, 1))
	body_check(Q.missing(list("fit_body", FL, "left")) == "a wrench", "the part on the vehicle floor is found; the wrench is missing")
	new /obj/item/weapon/wrench(locate(5, 4, 1))
	body_check(!Q.missing(list("fit_body", FL, "left")), "with the part and a wrench nothing is missing")
	var/was_locked = A.non_dismantlable
	A.non_dismantlable = TRUE
	var/refused = Q.missing(list("fit_turret", null, null))
	body_check(refused && Q.refusal_text == "this vehicle cannot be refitted", "a refusal is kept as its own sentence ([Q.refusal_text])")
	A.non_dismantlable = was_locked
	new /obj/item/vehicle_body_part/glass/windshield(locate(4, 4, 1))
	body_check(istype(Q.body_part_for("front"), /obj/item/vehicle_body_part/glass/windshield) && Q.body_part_for("left") == D, "the usual part is picked for each side")

	// Spare wheels beside the vehicle.
	body_check(Q.missing(list("fit_wheel", FL, null)) == "a spare wheel beside the vehicle", "no spare wheel is named")
	var/obj/structure/vehicleparts/movement/S = new(locate(3, 5, 1))
	body_check(Q.spare_wheel(FL) == S && !Q.missing(list("fit_wheel", FL, null)), "a loose wheel beside the vehicle is a spare")
	S.MouseDrop(FL)
	body_check(FL.mwheel == S, "the spare goes on the empty corner")
	S.condition = 40
	var/obj/structure/vehicleparts/movement/S2 = new(locate(3, 4, 1))
	body_check(Q.spare_wheel(FL) == S2, "a spare in better shape is offered to replace a worn wheel")
	body_check(Q.missing(list("replace_wheel", FL, null)) == "a jack", "replacing a wheel needs a jack")
	new /obj/item/vehicle_jack(locate(5, 5, 1))
	body_check(!Q.missing(list("replace_wheel", FL, null)), "with a jack, wrench and spare the wheel can be replaced")

	// Everything I can: only the jobs the worker has things for.
	var/list/all = A.all_jobs(W)
	var/list/kinds = list()
	for (var/list/J in all)
		kinds |= J[1]
	body_check(("fit_body" in kinds) && ("replace_wheel" in kinds) && !("fit_battery" in kinds) && !("fit_engine" in kinds), "everything I can lists only jobs with tools and parts at hand")

	// A part-built car for the window: doors, a damaged windshield, a headlight.
	FL.fit_body_part(new /obj/item/vehicle_body_part/door(locate(1, 1, 1)), "left")
	FR.fit_body_part(new /obj/item/vehicle_body_part/glass/windshield(locate(1, 1, 1)), "front")
	FR.update_icon()
	FR.w_front[5] = 12
	FL.fit_headlight()
	var/list/sections = A.inspect_sections(W)
	body_check(sections.len == 10 && sections[10]["title"] == "Against its sheet" && sections[1]["title"] == "Condition" && sections[5]["title"] == "Axis and turret" && sections[6]["title"] == "Body: front", "the window has its sections, one per body side")

	// Repair outlines (vehicle_repair_outlines.dm): the car draws its own lines,
	// then shows what it lacks against them.
	var/drew = A.remember_sheet()
	body_check(drew && A.vehicle_sheet_code, "a car with no sheet draws its own lines")
	var/list/lacks = A.sheet_lacks_by_turf()
	body_check(islist(lacks) && !lacks.len, "just drawn, it lacks nothing against its sheet ([json_encode(lacks)])")
	var/list/tiles = A.repair_outline_tiles()
	body_check(tiles[get_turf(FL)] == "worn", "the worn wheel's tile is outlined amber ([tiles[get_turf(FL)]])")
	FR.w_front[5] = 0
	tiles = A.repair_outline_tiles()
	body_check(tiles[get_turf(FR)] == "missing", "a windshield beaten to nothing is outlined red ([tiles[get_turf(FR)]])")
	var/obj/structure/vehicleparts/movement/gone = FL.mwheel
	FL.mwheel = null
	gone.forceMove(locate(9, 9, 1))
	lacks = A.sheet_lacks_by_turf()
	body_check(lacks && lacks[get_turf(FL)] && findtext(english_list(lacks[get_turf(FL)]), "wheel"), "a wheel taken off is missing against the sheet ([json_encode(lacks)])")
	body_check(A.repair_outline_tiles()[get_turf(FL)] == "missing", "and its tile is outlined red")
	var/list/sheet = A.sheet_section(W)
	body_check(sheet["title"] == "Against its sheet" && length(sheet["rows"]) >= 1 && findtext(sheet["rows"][1]["value"], "wheel") && sheet["buttons"][1]["label"] == "Show what's missing", "the window lists what it lacks with the outline button")

	// The sheet press is asked, not changed.
	body_check(!A.sheet_press(), "a vehicle not on a press has no sheet line")

	// Field stripping (vehicle_field_strip.dm): a steel car comes apart with a
	// torch or a chisel, not a wood saw; its door key opens it, and without
	// the key the strip is forced.
	body_check(!A.field_strip_wooden(), "a car hull is metal")
	var/obj/item/weapon/saw/saw = new(locate(9, 1, 1))
	var/obj/item/weapon/weldingtool/torch = new(locate(9, 1, 1))
	var/obj/item/weapon/chisel/chisel = new(locate(9, 1, 1))
	body_check(!A.field_strip_tool_time(saw), "a wood saw does not cut a car")
	body_check(A.field_strip_tool_time(torch) > 0 && A.field_strip_tool_time(chisel) > A.field_strip_tool_time(torch), "a torch cuts a car, a chisel more slowly")
	body_check(A.field_strip_tool_words() == "a cutting torch or a chisel", "the tools a metal hull needs are named")
	body_check(isnull(A.field_strip_refusal(null)), "a stopped, empty car may be stripped")
	FL.doorcode = 4242
	body_check(!A.field_strip_key_held(W), "without the door key the strip is forced")
	var/obj/item/weapon/key/K = new(W)
	K.code = 4242
	body_check(A.field_strip_key_held(W), "the door key in hand opens it")
	FL.doorcode = 0
	var/was_locked_strip = A.non_dismantlable
	A.non_dismantlable = FALSE
	sheet = A.sheet_section(W)
	body_check(length(sheet["buttons"]) == 2 && sheet["buttons"][2]["action"] == "strip", "an ordinary vehicle offers Strip it down")
	A.non_dismantlable = TRUE
	sheet = A.sheet_section(W)
	body_check(length(sheet["buttons"]) == 1, "a locked vehicle cannot be stripped")
	A.non_dismantlable = was_locked_strip

	// Tipping (vehicle_tipping.dm): weight on one side rolls it in hard turns.
	body_check(A.footprint_width() == 2 && A.can_tip(), "a 2x2 car is wide enough to roll")
	var/even = A.side_balance()
	body_check(abs(even) < 0.15, "an evenly loaded car has its weight near the middle ([even])")
	A.currentspeed = 5
	body_check(!A.turn_tip_chance("left") && !A.turn_tip_chance("right"), "an evenly loaded car never rolls in a turn")
	var/list/load = list()
	for (var/i = 1, i <= 6, i++)
		load += new /mob/living(get_turf(FR))
	var/side = A.side_balance()
	body_check(side > 0.15, "a crowd on its right puts the weight to the right ([side])")
	body_check(A.turn_tip_chance("left") > 0, "a hard left turn at speed risks rolling it ([A.turn_tip_chance("left")]%)")
	body_check(!A.turn_tip_chance("right"), "a right turn throws the weight inward and is safe")
	A.currentspeed = 2
	body_check(!A.turn_tip_chance("left"), "in second gear the turn is safe")
	body_check(!A.slope_tip_chance(), "flat ground never rolls it")
	A.currentspeed = 0
	body_check(A.tip_over(EAST, "rolls over") && A.tipped == EAST, "it rolls onto its right side")
	body_check(!A.do_matrix(NORTH, WEST, "left"), "a rolled vehicle can't turn")
	var/why_down = A.right_refusal(W)
	body_check(findtext(why_down, "people pushing"), "righting it needs people or a tow ([why_down])")
	body_check(A.right_needed() >= 2, "at least two people push it upright ([A.right_needed()])")
	A.tipped = 0
	A.tip_draw()
	for (var/mob/living/L in load)
		qdel(L)
	qdel(Q)


/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_inspection_probe
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
