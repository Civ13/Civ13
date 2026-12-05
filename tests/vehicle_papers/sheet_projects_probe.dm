// Sheets built piece by piece in a press bay
// (code/modules/craft/vehicle_sheet_projects.dm, docs/piece-projects.md):
// the automobile workshop lays a car sheet down as a jig, sets each real
// piece in the bay as it is paid and rolls the car out at the end; the
// submarine pen does the same with a submarine sheet and launches her.
/world
	hub = ""
	hub_password = ""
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
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return TRUE
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Dry ground in the west half, open deep sea in the east half.
/proc/projects_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(x <= 30 ? /turf/floor/dirt : /turf/floor/beach/water/deep/saltwater)

// Pays every piece of the press's sheet in turn, as players would: stacks
// for materials, a loose wheel for a wheel. Returns FALSE if a piece would
// not take its payment.
/proc/projects_pay_all(obj/structure/car_workshop/P)
	var/guard = 0
	while (!P.project_finished() && guard++ < 500)
		var/list/needed = P.project_needed()
		if (!needed.len)
			return FALSE
		var/key = needed[1]
		var/before = P.project_done
		if (key == "wheels")
			var/obj/structure/vehicleparts/movement/W = new(get_turf(P))
			if (!P.project_pay_wheel(W))
				return FALSE
			continue
		var/path = piece_material_stack(key)
		if (!path)
			return FALSE
		var/obj/item/stack/S = new path(get_turf(P), needed[key])
		P.project_pay(S)
		if (P.project_done == before && length(P.project_needed()) && P.project_needed()[key])
			return FALSE
	return P.project_finished()

/proc/naval_checks()
	projects_fixture()
	if (!research_nodes.len)
		build_research_tree()

	// ---- A car sheet at the automobile workshop ----
	var/list/examples = vehicle_draught_examples()
	var/datum/vehicle_draught/car = examples[1]
	var/obj/structure/car_workshop/W = new(locate(5, 5, 1))
	var/code = car.to_code()
	naval_check(isnull(W.sheet_project_refusal(null, code)), "an empty workshop takes the field car sheet piece by piece ([W.sheet_project_refusal(null, code)])")
	var/datum/piece_plan/sheet/plan = sheet_project_plan_for(code)
	var/list/total = plan.total_cost()
	var/list/press_cost = W.sheet_costs(car)
	naval_check(total["steel"] == press_cost["steel"] && total["wheels"] == press_cost["wheels"] && total["cable"] == press_cost["cable"], "piece by piece costs what the one-go build does ([json_encode(total)] / [json_encode(press_cost)])")
	naval_check(plan.order.len == plan.total_pieces(), "every piece has its place ([plan.order.len] / [plan.total_pieces()])")
	qdel(plan)
	var/datum/vehicle_draught/plane = examples[4]
	naval_check(findtext(W.sheet_project_refusal(null, plane.to_code()), "aircraft hangar"), "a plane sheet is sent to the hangar")
	W.sheet_project = code
	W.project_done = 0
	W.project_paid = list()
	W.update_project_frames()
	var/jigs = 0
	for (var/obj/structure/vehicle_project_part/J in W.project_frames)
		jigs++
	naval_check(jigs == car.width * car.length, "the jig marks every tile of the car ([jigs])")
	naval_check(W.project_refusal("ASNO Piccolino", null) && W.sheet_refusal(null, car), "nothing else can start while the sheet is laid down")
	var/obj/item/stack/material/steel/first = new(get_turf(W), 2)
	W.project_pay(first)
	naval_check(W.project_done == 1 && (locate(/obj/structure/vehicleparts/frame) in locate(W.x + 1, W.y + 1, 1)), "the first steel frame stands in the back row once paid")
	naval_check(projects_pay_all(W), "every piece takes its payment")
	var/frames = 0
	for (var/turf/T in block(locate(W.x + 1, W.y + 1, 1), locate(W.x + 3, W.y + 3, 1)))
		frames += (locate(/obj/structure/vehicleparts/frame) in T) ? 1 : 0
	naval_check(frames == 6 && !W.project_frames.len, "the bay holds the six frames and no jig is left ([frames])")
	var/obj/structure/vehicleparts/axis/car/axis = W.sheet_project_axis()
	naval_check(axis && axis.vehicle_sheet_code == code, "the axis stands in the bay with the sheet clipped")
	if (axis)
		axis.new_number()
		naval_check(isnull(axis.assemble(NORTH)) && axis.components.len && axis.wheels.len == 4 && axis.engine && axis.wheel, "what the press set down assembles into the field car")
	W.end_sheet_project()
	naval_check(!W.sheet_project && !W.project_done, "rolled out, the press is free again")

	// Abandoning gives back what was paid towards the next piece only.
	W.sheet_project = code
	W.project_done = 0
	W.project_paid = list("steel" = 1)
	var/list/back = W.abandon_sheet_project()
	naval_check(back["steel"] == 1 && !W.sheet_project, "abandoning stacks the part payment ([json_encode(back)])")

	// ---- A submarine sheet at the pen ----
	var/obj/structure/car_workshop/submarine_pen/pen = new(locate(32, 5, 1))
	var/list/subs = pen.sheet_project_examples()
	naval_check(("Scout" in subs) && ("Explorer" in subs), "the pen offers the Scout and the Explorer piece by piece")
	var/list/options = pen.project_options()
	naval_check(options["Lay down the Scout piece by piece"] == "sheet:[subs["Scout"]]", "its menu lists them ([json_encode(options)])")
	var/sub_code = subs["Scout"]
	naval_check(isnull(pen.sheet_project_refusal(null, sub_code)), "the pen takes the Scout's sheet over open sea ([pen.sheet_project_refusal(null, sub_code)])")
	naval_check(pen.sheet_project_refusal(null, code), "and refuses a car sheet")
	naval_check(W.sheet_project_refusal(null, sub_code), "the workshop refuses a submarine sheet")
	var/obj/item/ship_draught/sheet = new(get_turf(pen))
	sheet.draught_code = sub_code
	naval_check(pen.sheet_offered(sheet), "the pen answers a submarine sheet")
	pen.sheet_project = sub_code
	pen.project_done = 0
	pen.project_paid = list()
	pen.update_project_frames()
	naval_check(pen.project_frames.len == 15, "the jig marks her fifteen sections ([pen.project_frames.len])")
	naval_check(projects_pay_all(pen), "every piece of the Scout takes its payment")
	var/sections = 0
	for (var/turf/T in block(locate(pen.x + 1, pen.y + 1, 1), locate(pen.x + 3, pen.y + 5, 1)))
		sections += (locate(/obj/structure/vehicleparts/frame/ship/steel/submarine/section) in T) ? 1 : 0
	naval_check(sections == 15, "her fifteen sections float in the bay ([sections])")
	var/obj/structure/vehicleparts/axis/ship/submarine/controls/C = pen.sheet_project_axis()
	naval_check(C && C.sheet_code == sub_code, "her controls stand in the stern with the sheet clipped")
	if (C)
		var/result = C.assemble(NORTH)
		var/obj/structure/vehicleparts/shipwheel/helm = null
		for (var/obj/structure/vehicleparts/shipwheel/SW in world)
			helm = SW
		naval_check(isnull(result) && C.frames().len == 15 && C.engine && C.engine.fueltank && helm && helm.ship == C && C.hull_class == "scout", "what the pen set down assembles into a Scout ([result], [C.frames().len], [C.engine], [helm])")
	pen.end_sheet_project()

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
