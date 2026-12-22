// Vehicle projects (docs/piece-projects.md): the automobile workshop and the
// aircraft hangar can build a car or a plane piece by piece in their bay, the
// way the slipway builds a ship. A player starts a project for one model;
// then anyone brings the materials for each piece in turn (chassis, wheels,
// engine, bodywork, windows, seats) to the press or to any part of the
// vehicle in the bay, and the vehicle grows in the bay from the back to the
// front. When the last piece is fitted the press rolls it out, drawing power
// like an ordinary assembly, and the finished vehicle is exactly the one the
// press builds in one go.
//
// The project lives in the press's saved vars (project, project_done,
// project_paid); the parts shown in the bay are rebuilt from them and are
// never saved.

#define VEHICLE_PIECE_TIME 30 // ticks to fit one piece by hand

/obj/structure/car_workshop
	var/piece_projects = TRUE     // offers piece-by-piece projects
	var/project = null            // model being built piece by piece
	var/project_hull = null       // its hull when not steel (vehicle_hulls.dm)
	var/project_done = 0
	var/list/project_paid = list()
	var/tmp/list/project_frames = list()

/obj/structure/car_workshop/shipyard
	piece_projects = FALSE
/obj/structure/car_workshop/rover_bay
	piece_projects = FALSE
/obj/structure/car_workshop/extraction_private
	piece_projects = FALSE

var/global/list/vehicle_project_plans = list()  // "type|model" -> plan
var/global/list/vehicle_project_layouts = list() // "type|model" -> layout

// What each stage of a project is called on this press: part -> list(stage
// name, piece name).
/// Returns the names used for each stage of a piece by piece project.
/obj/structure/car_workshop/proc/project_words()
	return list(
		"frames" = list("Chassis", "chassis section"),
		"wheels" = list("Wheels", "wheel"),
		"tracks" = list("Tracks", "track"),
		"turret" = list("Turret", "turret and gun"),
		"engine" = list("Engine", "engine and wiring"),
		"body" = list("Bodywork", "set of body panels"),
		"windows" = list("Windows", "set of windows"),
		"seats" = list("Seats", "set of seats"),
	)

// The piece plan for model, made from the press's ordinary costs, so a
// project costs exactly what a one-go assembly does.
/// Returns the piece plan for model, or null if it cannot be built piece by piece.
/obj/structure/car_workshop/proc/project_plan(model)
	if (!piece_projects || !(model in models()))
		return null
	var/key = "[type]|[model]|[project == model ? project_hull : null]"
	if (vehicle_project_plans[key])
		return vehicle_project_plans[key]
	var/list/cost = costs(model)
	if (!cost)
		return null
	var/list/words = project_words()
	var/steel = cost["steel"] || 0
	// A works tank's turret and gun are a stage of their own, in steel.
	var/list/spec = works_spec(model)
	var/gun = spec ? spec["gun"] : 0
	steel -= gun
	// An airframe of wood or aluminium pays its frame and skin in that
	// material and its engine in steel; otherwise all three are steel.
	var/hull = vehicle_project_hull(cost)
	var/per = hull == "steel" ? round(steel / 5) : round(cost[hull] / 4)
	var/datum/piece_plan/P = new
	P.name = model
	var/list/stages = list()
	if (per > 0)
		stages += list(list("name" = words["frames"][1], "pieces" = 2, "cost" = list("[hull]" = per), "part" = "frames", "verb" = words["frames"][2]))
	if (cost["wheels"])
		stages += list(list("name" = words["wheels"][1], "pieces" = cost["wheels"], "cost" = list("wheels" = 1), "part" = "wheels", "verb" = words["wheels"][2]))
	if (cost["tracks"])
		stages += list(list("name" = words["tracks"][1], "pieces" = cost["tracks"], "cost" = list("tracks" = 1), "part" = "wheels", "verb" = words["tracks"][2]))
	var/list/engine = list("steel" = hull == "steel" ? steel - 4 * per : steel)
	if (cost["cable"])
		engine["cable"] = cost["cable"]
	stages += list(list("name" = words["engine"][1], "pieces" = 1, "cost" = engine, "part" = "engine", "verb" = words["engine"][2]))
	if (per > 0)
		stages += list(list("name" = words["body"][1], "pieces" = 2, "cost" = list("[hull]" = per), "part" = "body", "verb" = words["body"][2]))
	if (cost["glass"])
		stages += list(list("name" = words["windows"][1], "pieces" = 1, "cost" = list("glass" = cost["glass"]), "part" = "windows", "verb" = words["windows"][2]))
	if (cost["cloth"])
		stages += list(list("name" = words["seats"][1], "pieces" = 1, "cost" = list("cloth" = cost["cloth"]), "part" = "seats", "verb" = words["seats"][2]))
	if (gun)
		stages += list(list("name" = words["turret"][1], "pieces" = 1, "cost" = list("steel" = gun), "part" = "turret", "verb" = words["turret"][2]))
	P.stages = stages
	vehicle_project_plans[key] = P
	return P

// The material a project's frame and body are paid in: "wood" or
// "aluminium" when the cost names one (a quarter each for the four pieces,
// so those costs are multiples of 4), else "steel".
/// Returns the hull material used in a cost list: aluminium, wood or steel.
/proc/vehicle_project_hull(list/cost)
	for (var/hull in list("aluminium", "wood"))
		if (cost[hull])
			return hull
	return "steel"

// Where the parts of model stand in the bay: "dx,dy" from the press -> part
// paths, the same cells complete_assembly() fills.
/// Returns the layout used to build model piece by piece, or null.
/obj/structure/car_workshop/proc/project_layout(model)
	var/key = "[type]|[model]"
	if (vehicle_project_layouts[key])
		return vehicle_project_layouts[key]
	var/list/choices = models()
	var/path = choices[model]
	if (!ispath(path, /obj/effects/premadevehicles))
		return null
	var/size = model_size(model)
	var/obj/effects/premadevehicles/B = new path(null, TRUE)
	. = list()
	var/width = workshop_layout_width(B)
	for (var/coords in B.tocreate)
		var/list/made = list()
		for (var/partpath in B.tocreate[coords])
			partpath = workshop_layout_part(partpath)
			if (partpath)
				made += partpath
		if (!made.len)
			continue
		var/list/C = splittext(coords, ",")
		.["[size - width + text2num(C[1])],[text2num(C[2])]"] = made
	qdel(B)
	vehicle_project_layouts[key] = .

/obj/structure/car_workshop/hangar/project_words()
	return list(
		"frames" = list("Airframe", "airframe section"),
		"wheels" = list("Landing gear", "landing wheel"),
		"engine" = list("Engine", "engine and propeller"),
		"body" = list("Skin", "run of skin panels"),
		"windows" = list("Canopy", "canopy"),
		"seats" = list("Seats", "pair of seats"),
	)

/obj/structure/car_workshop/hangar/project_layout(model)
	var/list/layout = aircraft_model_layout(model)
	if (!layout)
		return null
	. = list()
	// build_aircraft(): origin x + 1, the body against the east edge of the
	// model's turning square.
	var/size = aircraft_model_size(model)
	var/width = aircraft_model_width(model)
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		.["[1 + size - width + text2num(C[1]) - 1],[text2num(C[2])]"] = layout[coords]

/// Returns the piece plan of the current project, or null.
/obj/structure/car_workshop/proc/get_project_plan()
	// A sheet laid down piece by piece (craft/vehicle_sheet_projects.dm).
	if (sheet_project)
		return sheet_project_plan()
	return project ? project_plan(project) : null

/// Returns TRUE when every piece of the current project is done.
/obj/structure/car_workshop/proc/project_finished()
	var/datum/piece_plan/P = get_project_plan()
	return P && !P.next_piece(project_done)

/// Returns the materials still needed for the current piece.
/obj/structure/car_workshop/proc/project_needed()
	var/datum/piece_plan/P = get_project_plan()
	return P ? P.still_needed(project_done, project_paid) : list()

/// Returns a text status of the current project.
/obj/structure/car_workshop/proc/project_status()
	var/datum/piece_plan/P = get_project_plan()
	if (!P)
		return "No project is under way in the bay."
	if (project_finished())
		return "The [P.name] is finished ([P.total_pieces()] pieces). [sub_sheets() ? "Launch her" : "Roll it out"] from the [name] (assembly draws 20 power)."
	return P.progress_text(project_done, project_paid)

// Why a project for model could not start here, or null.
/// Returns the reason H cannot start a project for model, or null if allowed.
/obj/structure/car_workshop/proc/project_refusal(model, mob/living/human/H)
	if (!piece_projects || !project_plan(model) || !project_layout(model))
		return "The [name] cannot build a [model] piece by piece."
	if (project || sheet_project)
		return "Something is already being built in the bay."
	if (H && !allowed(H))
		return requirement_text(H)
	var/list/unknown = H ? model_missing_research(H, model) : list()
	if (unknown.len)
		return "[english_list(unknown)] research is required to build a [model]."
	if (!clear_footprint(model))
		return "Clear the northeast [model_size(model)]x[model_size(model)] bay of people and objects, on dry open floor, before starting."
	return null

// What a project for model will cost in all once started in hull, for the
// confirmation before the jig is set up (costs() only applies the hull of a
// project already under way).
/// Returns the materials needed to start model, using the given hull.
/obj/structure/car_workshop/proc/project_start_cost(model, hull = null)
	var/list/spec = works_spec(model)
	if (spec && hull == "aluminium")
		var/list/works_cost = spec["cost"]
		return works_hull_cost(works_cost.Copy(), spec["gun"], hull)
	return costs(model)

/// Starts a piece by piece project for model with the given hull.
/obj/structure/car_workshop/proc/start_project(model, hull = null)
	project = model
	var/list/hulls = hull_choices(model)
	project_hull = hull && hull != "steel" ? hull : (hulls.len == 1 && hulls[1] != "steel" ? hulls[1] : null)
	project_done = 0
	project_paid = list()
	update_project_frames()

// Gives up the project: what was fitted is taken apart and its materials
// stacked by the workshop. Returns what was given back (material -> amount).
/// Abandons the current project and returns the refunded materials.
/obj/structure/car_workshop/proc/abandon_project()
	var/datum/piece_plan/P = get_project_plan()
	var/turf/refund_tile = get_turf(src)
	. = list()
	if (P && refund_tile)
		var/list/spent = P.spent(project_done, project_paid)
		. = piece_refund(spent, refund_tile)
		// Wheels and tracks are loose structures, so the stack refund skips them.
		var/list/running_gear = list("wheels" = /obj/structure/vehicleparts/movement, "tracks" = /obj/structure/vehicleparts/movement/tracks)
		for (var/key in running_gear)
			var/amount = spent[key]
			if (amount > 0)
				var/path = running_gear[key]
				for (var/i in 1 to amount)
					new path(refund_tile)
				.[key] = amount
	project = null
	project_hull = null
	project_done = 0
	project_paid = list()
	clear_project_frames()

// One piece is fitted once it is fully paid.
/// Advances the project to the next piece once all its materials are paid. Returns FALSE if more are needed.
/obj/structure/car_workshop/proc/project_piece_paid()
	var/list/left = project_needed()
	if (left.len)
		return FALSE
	project_done++
	project_paid = list()
	if (sheet_project)
		place_sheet_piece(project_done)
	update_project_frames()
	return TRUE

// Pays from a stack. Returns the amount taken.
/// Pays materials from stack S toward the current piece. Returns the amount used.
/obj/structure/car_workshop/proc/project_pay(obj/item/stack/S)
	var/datum/piece_plan/P = get_project_plan()
	if (!P)
		return 0
	var/list/result = piece_pay(P, project_done, project_paid, S)
	if (result[2])
		project_piece_paid()
	return result[1]

// Pays one free wheel. TRUE when it was taken.
/// Pays the wheel W into the current piece. Returns TRUE if it was accepted.
/obj/structure/car_workshop/proc/project_pay_wheel(obj/structure/vehicleparts/movement/W)
	var/list/needed = project_needed()
	var/key = workshop_wheel_key(W)
	if (!key || !needed[key] || W.axis || W.connected || W.broken || W.anchored)
		return FALSE
	project_paid[key] = (project_paid[key] || 0) + 1
	qdel(W)
	project_piece_paid()
	return TRUE

/// Runs the delay for fitting a piece by H, using the mechanic skill. Returns TRUE if completed.
/obj/structure/car_workshop/proc/wait_for_piece(mob/living/human/H, atom/target)
	return do_after(H, trade_time(H, VEHICLE_PIECE_TIME, "mechanic"), target || src)

// A player brings a stack or a wheel to the press or to the vehicle in the bay.
/// Adds item I to the project for H. Returns TRUE if the item was handled.
/obj/structure/car_workshop/proc/project_add(mob/living/human/H, atom/movable/I, atom/target)
	if (busy || !istype(H) || QDELETED(I))
		return FALSE
	var/datum/piece_plan/P = get_project_plan()
	if (!P)
		return FALSE
	if (!allowed(H))
		to_chat(H, SPAN_WARNING(requirement_text(H)))
		return TRUE
	var/list/next = P.next_piece(project_done)
	if (!next)
		to_chat(H, SPAN_NOTICE("The [P.name] is finished. [sub_sheets() ? "Launch her" : "Roll it out"] from the [name]."))
		return TRUE
	var/list/needed = project_needed()
	var/key = istype(I, /obj/structure/vehicleparts/movement) ? workshop_wheel_key(I) : (istype(I, /obj/item/stack) ? piece_material(I) : null)
	if (!key || !needed[key])
		to_chat(H, SPAN_WARNING("The next piece needs [piece_cost_text(needed)], not [I.name]."))
		return TRUE
	var/list/stage = P.stages[next[1]]
	// An engine piece from a sheet takes metal machine parts from its fitter (engines.dm).
	var/list/engine_parts = sheet_project ? engine_parts_total(sheet_piece_engines(project_done + 1)) : list()
	var/parts_refusal = machine_parts_refusal(H, engine_parts)
	if (parts_refusal)
		to_chat(H, SPAN_WARNING(parts_refusal))
		return TRUE
	busy = TRUE
	to_chat(H, SPAN_NOTICE("You start work on the [stage["verb"]]..."))
	var/index = P.index_of(next)
	if (!wait_for_piece(H, target) || QDELETED(src) || QDELETED(I) || get_project_plan() != P || project_done != index)
		busy = FALSE
		return TRUE
	parts_refusal = machine_parts_refusal(H, engine_parts)
	if (parts_refusal)
		busy = FALSE
		to_chat(H, SPAN_WARNING(parts_refusal))
		return TRUE
	var/before = project_done
	var/took = istype(I, /obj/structure/vehicleparts/movement) ? project_pay_wheel(I) : project_pay(I)
	busy = FALSE
	if (!took)
		return TRUE
	if (project_done > before && length(engine_parts))
		take_machine_parts(H, engine_parts)
	if (project_done > before)
		log_game("[key_name(H)] fitted [stage["verb"]] [next[2]]/[stage["pieces"]] of a [P.name] at [x],[y],[z].")
		H.visible_message(SPAN_NOTICE("[H] fits the [stage["verb"]] on the [P.name]."), SPAN_NOTICE("You fit the [stage["verb"]]. [project_status()]"))
	else
		to_chat(H, SPAN_NOTICE("You set out [took] [key] for the [stage["verb"]]; it still needs [piece_cost_text(project_needed())]."))
	return TRUE

// The finished project goes through the press's ordinary assembly: its
// materials are credited to the stock and spent by complete_assembly(), so
// cars get their keys and planes their empty tank exactly as in one go.
/// Rolls the finished project out of the bay as a vehicle for H. Returns null if it cannot.
/obj/structure/car_workshop/proc/roll_out_project(mob/living/human/H)
	if (busy || !project_finished())
		return null
	var/datum/piece_plan/P = get_project_plan()
	var/model = project
	clear_project_frames()
	if (!clear_footprint(model))
		update_project_frames()
		to_chat(H, SPAN_WARNING("Move everyone and everything loose out of the bay first."))
		return null
	busy = TRUE
	powerneeded = 20
	if (!draw_cable_power())
		finish_work()
		update_project_frames()
		to_chat(H, SPAN_WARNING("Connect an active cable supply with 20 available power."))
		return null
	var/completed = wait_for_assembly(H)
	if (QDELETED(src))
		return null
	var/obj/structure/vehicleparts/axis/result
	if (completed && project == model && Adjacent(H) && allowed(H) && draw_cable_power())
		var/list/cost = P.total_cost()
		for (var/key in cost)
			stock[key] = (stock[key] || 0) + cost[key]
		result = complete_assembly(model)
		if (result)
			project = null
			project_hull = null
			project_done = 0
			project_paid = list()
			log_game("[key_name(H)] rolled out a [model] built piece by piece at [x],[y],[z].")
			to_chat(H, SPAN_NOTICE(assembled_message(model)))
		else
			for (var/key in cost)
				stock[key] -= cost[key]
	finish_work()
	if (!result)
		update_project_frames()
	return result

// Menu entries for projects: label -> action. With H, models whose own
// research H lacks are left out.
/// Returns the project menu options available to H.
/obj/structure/car_workshop/proc/project_options(mob/living/human/H = null)
	. = list()
	if (!piece_projects)
		return
	if (sheet_project)
		var/datum/piece_plan/sheet/S = sheet_project_plan()
		var/sheet_name = S ? S.name : "sheet"
		if (project_finished())
			.["[sub_sheets() ? "Launch" : "Roll out"] the [sheet_name]"] = "roll out"
		.["Abandon the [sheet_name]"] = "abandon"
		return
	if (!project)
		for (var/model in models())
			if (H && length(model_missing_research(H, model)))
				continue
			if (project_plan(model) && project_layout(model))
				.["Start a [model] piece by piece"] = model
		var/list/examples = sheet_project_examples()
		for (var/example in examples)
			.["Lay down the [example] piece by piece"] = "sheet:[examples[example]]"
		return
	if (project_finished())
		.["Roll out the [project]"] = "roll out"
	.["Abandon the [project]"] = "abandon"

/// Handles a project menu action chosen by H, such as rolling out or abandoning.
/obj/structure/car_workshop/proc/project_action(mob/living/human/H, action)
	if (action == "roll out")
		if (sheet_project)
			roll_out_sheet_project(H)
		else
			roll_out_project(H)
		return
	if (copytext(action, 1, 7) == "sheet:")
		start_sheet_project(H, copytext(action, 7))
		return
	if (action == "abandon" && sheet_project)
		var/datum/piece_plan/sheet/S = sheet_project_plan()
		if (!S || WWinput(H, "Give up building the [S.name]? What was paid towards the next piece is stacked by the [name]; the pieces already built stay in the bay.", name, "No", list("Yes", "No")) != "Yes" || busy || !Adjacent(H) || !sheet_project)
			return
		log_game("[key_name(H)] abandoned a [S.name] sheet ([project_done] pieces) at [x],[y],[z].")
		var/list/sheet_back = abandon_sheet_project()
		to_chat(H, SPAN_NOTICE("The jig is cleared.[sheet_back.len ? " [capitalize(piece_cost_text(sheet_back))] [sheet_back.len == 1 && sheet_back[sheet_back[1]] == 1 ? "is" : "are"] stacked by the [name]." : ""]"))
		return
	if (action == "abandon")
		var/datum/piece_plan/P = get_project_plan()
		if (!P || WWinput(H, "Break up the [P.name]? Everything fitted so far is taken apart and its materials stacked by the [name].", name, "No", list("Yes", "No")) != "Yes" || busy || !Adjacent(H))
			return
		log_game("[key_name(H)] abandoned a [P.name] project ([project_done] pieces) at [x],[y],[z].")
		var/list/back = abandon_project()
		to_chat(H, SPAN_NOTICE("The bay is cleared.[back.len ? " [capitalize(piece_cost_text(back))] [back.len == 1 && back[back[1]] == 1 ? "is" : "are"] stacked by the [name]." : ""]"))
		return
	var/refusal = project_refusal(action, H)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return
	var/hull = null
	var/list/hulls = hull_choices(action, H)
	if (hulls.len > 1)
		hull = WWinput(H, "Build the [action]'s hull in steel, or in lighter aluminium that drives faster but stops less? Aluminium costs four fifths as much as the hull's steel.", name, "steel", hulls)
		if (!(hull in hulls))
			hull = null
		if (busy || !Adjacent(H) || project_refusal(action, H))
			return
	// A misclick in the menu must not commit the bay to the wrong vehicle.
	var/datum/piece_plan/plan = project_plan(action)
	if (WWinput(H, "Set up the jig for a [action][hull && hull != "steel" ? " in [hull]" : ""]? It takes [plan.total_pieces()] pieces: [piece_cost_text(project_start_cost(action, hull))] in all. Bring them to the [name] or to the vehicle in the bay.", name, "No", list("Yes", "No")) != "Yes" || busy || !Adjacent(H) || project_refusal(action, H))
		return
	start_project(action, hull)
	var/datum/piece_plan/P = get_project_plan()
	log_game("[key_name(H)] started a [action] project at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("The jig is set up for a [action][project_hull ? " in [project_hull]" : ""]: [P.total_pieces()] pieces, [piece_cost_text(P.total_cost())] in all. [project_status()] Bring the materials to the press or to the vehicle in the bay; drag wheels or tank tracks onto either."))

// ---- The vehicle in the bay ----

// One cell of the vehicle being built. It shows the bare cell, the chassis
// or the finished body with the parts fitted so far, and takes materials
// and wheels like the press.
/obj/structure/vehicle_project_part
	name = "vehicle under construction"
	desc = "Part of a vehicle being built piece by piece. Bring the materials for the next piece here or to the press."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "grid"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	layer = TURF_LAYER + 0.1
	should_save = FALSE
	var/tmp/obj/structure/car_workshop/workshop

/obj/structure/vehicle_project_part/Destroy()
	if (workshop)
		workshop.project_frames -= src
		SET_WEAK(workshop, null)
	return ..()

/obj/structure/vehicle_project_part/examine(mob/user, distance)
	..()
	if (workshop)
		to_chat(user, workshop.project_status())

/obj/structure/vehicle_project_part/attackby(obj/item/W as obj, mob/user as mob)
	if (workshop && istype(W, /obj/item/stack))
		workshop.project_add(user, W, src)
		return
	return ..()

/obj/structure/vehicle_project_part/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (workshop && istype(O, /obj/structure/vehicleparts/movement) && istype(H) && Adjacent(H) && O.Adjacent(H))
		workshop.project_add(H, O, src)
		return
	return ..()

/// Removes all project frame markers from the bay.
/obj/structure/car_workshop/proc/clear_project_frames()
	for (var/obj/structure/vehicle_project_part/F in project_frames.Copy())
		SET_WEAK_ON(F, workshop, null)
		qdel(F)
	project_frames = list()

// The look of a frame part: list(icon, state), as the chassis (bare) or the
// finished body seen from outside.
/// Returns the icon and state used to draw a frame project of this path, for a plane drawn as airframe_look (aircraft_skin.dm).
/proc/vehicle_project_frame_look(path, finished, airframe_look = "")
	if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft))
		var/obj/structure/vehicleparts/frame/car/aircraft/A = path
		var/hull = airframe_state(initial(A.hull_icon), airframe_look, initial(A.hull_state))
		return list(initial(A.hull_icon), (finished || initial(A.noroof)) ? hull : "[hull]_floor")
	var/obj/structure/vehicleparts/frame/F = path
	return list(initial(F.icon), initial(F.icon_state))

var/global/list/vehicle_project_body_cache = list()

// The bodywork a finished frame draws over itself facing south (its walls,
// doors, windows and trim, tinted like the car), as frame update_icon() does.
/// Returns the cached list of body images for a vehicle project of path in the given tint, for a plane drawn as airframe_look.
/proc/vehicle_project_body(path, tint, airframe_look = "")
	var/key = "[path]|[tint]|[airframe_look]"
	if (vehicle_project_body_cache[key])
		return vehicle_project_body_cache[key]
	. = list()
	if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft))
		. += airframe_project_skin(path, airframe_look, tint)
	else
		var/obj/structure/vehicleparts/frame/F = new path(null)
		F.should_save = FALSE
		var/list/walls = list(list(F.w_left, EAST), list(F.w_right, WEST), list(F.w_front, SOUTH), list(F.w_back, NORTH))
		for (var/list/W in walls)
			var/list/spec = W[1]
			if (!islist(spec) || !spec.len || spec[1] == "" || spec[1] == "none")
				continue
			var/image/I = image(icon = F.normal_icon, icon_state = "[spec[1]]", dir = W[2])
			if (spec.len <= 8 && tint)
				I.color = tint
			. += I
		if (F.hasoverlay)
			. += image(icon = F.normal_icon, icon_state = F.hasoverlay, dir = NORTH)
		qdel(F)
	vehicle_project_body_cache[key] = .

var/global/list/vehicle_project_wheel_cache = list() // wheel and seat looks by path

// A part fitted in a cell, as the finished vehicle shows it. side is -1 on
// the right-hand (west) column, 1 on the left and 0 in the middle.
/// Returns the image of a vehicle project part for the given side.
/proc/vehicle_project_image(path, part, side)
	if (part == "wheels")
		var/key = "[path]"
		var/list/look = vehicle_project_wheel_cache[key]
		if (!look)
			var/obj/structure/vehicleparts/movement/W = new path(null)
			W.should_save = FALSE
			look = list(W.icon, W.wconfig ? W.wconfig.base_icon_state : W.icon_state)
			qdel(W)
			vehicle_project_wheel_cache[key] = look
		var/image/I = image(icon = look[1], icon_state = look[2], dir = SOUTH)
		I.pixel_x = 16 * side
		return I
	if (part == "seats")
		var/key = "[path]"
		var/list/look = vehicle_project_wheel_cache[key]
		if (!look)
			// Seats take their colour from their upholstery when made.
			var/obj/structure/bed/chair/seat = new path(null)
			seat.should_save = FALSE
			seat.update_icon()
			look = list(seat.icon, seat.icon_state, seat.color)
			qdel(seat)
			vehicle_project_wheel_cache[key] = look
		var/image/I = image(icon = look[1], icon_state = look[2], dir = SOUTH)
		I.color = look[3]
		return I
	var/obj/O = path
	var/icon_file = initial(O.icon)
	var/state = initial(O.icon_state)
	if (part == "engine")
		if (ispath(path, /obj/structure/engine))
			icon_file = 'icons/obj/vehicles/vehicleparts.dmi'
			state = "carengine_static"
		else
			state = "fueltank_incar"
	var/image/I = image(icon = icon_file, icon_state = state, dir = SOUTH)
	I.pixel_x = initial(O.pixel_x)
	I.pixel_y = initial(O.pixel_y)
	return I

// Lays out the bay for the project as it stands. Each stage covers the
// vehicle from the back row to the front, a share per piece fitted.
/// Redraws the project frame markers in the bay to match the project progress.
/obj/structure/car_workshop/proc/update_project_frames()
	if (sheet_project)
		update_sheet_frames()
		return
	clear_project_frames()
	var/datum/piece_plan/P = get_project_plan()
	var/list/layout = project ? project_layout(project) : null
	if (!P || !layout || !isturf(loc))
		return
	var/list/done = P.stage_progress(project_done)
	// Rows from the back (north, highest dy) to the front.
	var/front = null
	var/back = null
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		var/dy = text2num(C[2])
		front = isnull(front) ? dy : min(front, dy)
		back = isnull(back) ? dy : max(back, dy)
	var/nrows = back - front + 1
	var/left_col = null
	var/right_col = null
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		var/dx = text2num(C[1])
		left_col = isnull(left_col) ? dx : min(left_col, dx)
		right_col = isnull(right_col) ? dx : max(right_col, dx)
	var/list/reach = list()
	var/list/part_stages = list()
	for (var/i in 1 to P.stages.len)
		var/list/stage = P.stages[i]
		part_stages[stage["part"]] = i
		reach[stage["part"]] = CEILING(nrows * done["[i]"] / stage["pieces"], 1)
	// Wheels go on one at a time, back wheels first.
	var/list/wheel_cells = list()
	for (var/dy = back, dy >= front, dy--)
		for (var/coords in layout)
			var/list/C = splittext(coords, ",")
			if (text2num(C[2]) != dy)
				continue
			for (var/path in layout[coords])
				if (ispath(path, /obj/structure/vehicleparts/movement))
					wheel_cells += coords
	var/wheels_on = part_stages["wheels"] ? done["[part_stages["wheels"]]"] : 0
	var/obj/effects/premadevehicles/look_color
	var/list/choices = models()
	var/model_path = choices[project]
	var/tint = null
	var/body_make = null
	if (ispath(model_path, /obj/effects/premadevehicles))
		look_color = model_path
		tint = initial(look_color.custom_color)
		var/obj/structure/vehicleparts/axis/planned = initial(look_color.axis)
		body_make = initial(planned.body_make)
	var/airframe_look = ""
	if (ispath(model_path, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/kind = model_path
		tint = initial(kind.skin_tint)
		var/list/large = aircraft_large_model(project)
		if (length(large) >= 4 && length(large[4])) // it has bomb bays
			airframe_look = "bomber"
		else
			for (var/coords in layout)
				for (var/path in layout[coords])
					airframe_look = airframe_look_of(path) || airframe_look
	// The finished body, drawn as one car (vehicle_body_art.dm).
	var/list/body_plan = reach["body"] ? vehicle_project_body_plan(layout, body_make) : null
	for (var/coords in layout)
		var/list/C = splittext(coords, ",")
		var/turf/T = locate(x + text2num(C[1]), y + text2num(C[2]), z)
		if (!T)
			continue
		// Rank 1 is the back row.
		var/rank = back - text2num(C[2]) + 1
		var/obj/structure/vehicle_project_part/F = new(T)
		SET_WEAK_ON(F, workshop, src)
		project_frames += F
		var/frame_path = null
		for (var/path in layout[coords])
			if (ispath(path, /obj/structure/vehicleparts/frame))
				frame_path = path
		var/body_done = reach["body"] && rank <= reach["body"]
		var/frame_done = reach["frames"] && rank <= reach["frames"]
		var/list/fitted = list()
		if (frame_path && (frame_done || body_done))
			var/list/look = vehicle_project_frame_look(frame_path, body_done, airframe_look)
			F.icon = look[1]
			F.icon_state = look[2]
			F.name = body_done ? "body of a [P.name]" : "chassis of a [P.name]"
		else
			F.icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
			F.icon_state = "grid"
			F.alpha = 110
			F.name = "assembly jig"
		// Under an aircraft's skin the engine, seats and landing gear are out of sight.
		var/skinned = body_done && ispath(frame_path, /obj/structure/vehicleparts/frame/car/aircraft)
		var/dx = text2num(C[1])
		// Car wheels stand out at the sides; a plane's are under the airframe.
		var/side = ispath(frame_path, /obj/structure/vehicleparts/frame/car/aircraft) ? 0 : (dx == left_col ? -1 : (dx == right_col ? 1 : 0))
		for (var/path in layout[coords])
			var/part = vehicle_project_part_of(path)
			if (!part || skinned)
				continue
			var/shown = FALSE
			if (part == "wheels")
				var/at = wheel_cells.Find(coords)
				shown = at && at <= wheels_on
			else
				shown = reach[part] && rank <= reach[part]
			if (shown)
				fitted += (ispath(frame_path, /obj/structure/vehicleparts/frame/car/aircraft) && airframe_project_fitting(path, frame_path)) || vehicle_project_image(path, part, side)
		if (body_done && frame_path)
			var/list/look = body_plan?[coords]
			fitted += look ? vehicle_project_body_images(look, tint) : vehicle_project_body(frame_path, tint, airframe_look)
		F.overlays += fitted

// Which stage shows a part that is not a frame, or null for none.
/// Returns the part group, such as wheels or engine, that a vehicle project path belongs to.
/proc/vehicle_project_part_of(path)
	if (ispath(path, /obj/structure/vehicleparts/movement))
		return "wheels"
	if (ispath(path, /obj/structure/engine) || ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
		return "engine"
	if (ispath(path, /obj/structure/bed/chair))
		return "seats"
	if (ispath(path, /obj/structure/vehicleparts/license_plate))
		return "windows"
	return null

#undef VEHICLE_PIECE_TIME
