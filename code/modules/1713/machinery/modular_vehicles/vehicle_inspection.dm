// ============================================================
// Inspect vehicle window (docs/vehicle-maintenance.md, part 4)
// ------------------------------------------------------------
// One window lists every part of a car or heavy vehicle with its condition,
// says whether it is ready to drive and why not, and offers a button for each
// job you could do by hand: mend a worn wheel, swap a wheel for a spare, fit a
// part to an empty slot, patch a tank, mend a wall or glass. A button queues
// the job; your character walks to the part, takes the tools and spares from
// their hands, bags or the vehicle's own crates, and does the same hand job
// with the same timers. "Fix and fit everything I can" queues every job the
// character has the tools and spares for. "Stop", being knocked out, or
// walking away from the vehicle ends the queue; a walk stops if you are hurt.
//
// A bare frame on an axis opens the window too: its empty slots get Fit
// buttons, so a vehicle can be finished from it. While a sheet is still being
// built piece by piece at a car workshop (craft/vehicle_sheet_projects.dm),
// the window says how many pieces are left; the press places those.
//
// Open it with the "Inspect vehicle" verb on any frame of the vehicle.
// ============================================================

#define VEHICLE_INSPECT_REACH 1
#define VEHICLE_INSPECT_VIEW 6
#define VEHICLE_JOB_WALK_TIMEOUT (30 SECONDS)
#define VEHICLE_SPARE_REACH 2
#define VEHICLE_ARMOUR_WALL 10

/mob/living/human
	var/tmp/datum/vehicle_jobs/vehicle_jobs = null

// ------------------------------------------------------------ opening

/obj/structure/vehicleparts/frame/verb/inspect_vehicle()
	set category = null
	set name = "Inspect vehicle"
	set desc = "See every part of this vehicle and queue repairs and fitting."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || !axis)
		to_chat(usr, SPAN_WARNING("Connect the frame to an axis first."))
		return
	if (!axis.inspect_covered())
		to_chat(usr, SPAN_WARNING("This kind of vehicle is not covered by the Inspect window yet; examine its parts instead."))
		return
	axis.remember_sheet() // a vehicle with no sheet draws its own lines (vehicle_repair_outlines.dm)
	axis.ui_interact(H)

/datum/topic_state/vehicle_inspect/can_use_topic(src_object, mob/user)
	var/obj/structure/vehicleparts/axis/A = src_object
	if (!istype(A) || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = A.inspect_distance(user)
	if (best <= VEHICLE_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= VEHICLE_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/// Returns how far user stands from the nearest frame of this vehicle.
/obj/structure/vehicleparts/axis/proc/inspect_distance(mob/user)
	. = 1000
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.z == user.z)
			. = min(., get_dist(F, user))

// ------------------------------------------------------------ naming

/// Returns where frame F sits in this vehicle, as "front left" and the like.
/obj/structure/vehicleparts/axis/proc/frame_place(obj/structure/vehicleparts/frame/F)
	var/col = frame_col(F)
	return col ? "[frame_row(F)] [col]" : frame_row(F)

/// Returns list(lowest forward, highest forward, lowest rightward, highest rightward) over the frames.
/obj/structure/vehicleparts/axis/proc/frame_extent()
	var/list/e = list(1000, -1000, 1000, -1000)
	var/list/dirv = inspect_dir_vector()
	for (var/obj/structure/vehicleparts/frame/G in components)
		var/f = G.x * dirv[1] + G.y * dirv[2]
		var/r = G.x * dirv[2] - G.y * dirv[1]
		e[1] = min(e[1], f)
		e[2] = max(e[2], f)
		e[3] = min(e[3], r)
		e[4] = max(e[4], r)
	return e

/// Returns the row of frame F: "front", "rear", "middle" or "row N".
/obj/structure/vehicleparts/axis/proc/frame_row(obj/structure/vehicleparts/frame/F)
	var/list/e = frame_extent()
	var/list/dirv = inspect_dir_vector()
	var/f = F.x * dirv[1] + F.y * dirv[2]
	if (e[2] != e[1])
		if (f == e[2])
			return "front"
		if (f == e[1])
			return "rear"
	if (e[2] - e[1] > 2)
		return "row [e[2] - f + 1]"
	return "middle"

/// Returns the column of frame F: "left", "right", "centre", or "" for a one-wide vehicle.
/obj/structure/vehicleparts/axis/proc/frame_col(obj/structure/vehicleparts/frame/F)
	var/list/e = frame_extent()
	var/list/dirv = inspect_dir_vector()
	var/r = F.x * dirv[2] - F.y * dirv[1]
	if (e[4] == e[3])
		return ""
	if (r == e[4])
		return "right"
	if (r == e[3])
		return "left"
	return "centre"

/// Returns the vehicle's facing as list(dx, dy).
/obj/structure/vehicleparts/axis/proc/inspect_dir_vector()
	switch (dir)
		if (SOUTH)
			return list(0, -1)
		if (EAST)
			return list(1, 0)
		if (WEST)
			return list(-1, 0)
	return list(0, 1)

/// Returns the frame at position index of components, or null.
/obj/structure/vehicleparts/axis/proc/inspect_frame(index)
	index = text2num(index)
	if (!isnum(index) || index < 1 || index > components.len)
		return null
	var/obj/structure/vehicleparts/frame/F = components[index]
	return istype(F) && F.axis == src ? F : null

/// Returns the frame holding this vehicle's engine, or null.
/obj/structure/vehicleparts/axis/proc/inspect_engine_frame()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.engine_frame())
			return F
	return null

/// Returns the frames on the vehicle's front row.
/obj/structure/vehicleparts/axis/proc/inspect_front_frames()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.front_frame())
			. += F

/// Returns the vehicle's fuel tanks standing on its frames.
/obj/structure/vehicleparts/axis/proc/inspect_tanks()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in F.loc) // any storey: store_aboard() checks the storey
			if (store_aboard(T, F))
				. |= T

/// Returns the name of the bolt-on part type path, for the window.
/proc/vehicle_wall_name(list/wall)
	if (!wall || !wall[1])
		return "open"
	var/path = vehicle_body_part_type(wall)
	if (path)
		var/obj/item/vehicle_body_part/P = path
		return initial(P.name)
	if (vehicle_wall_glass(wall))
		return "glass"
	// The frame's own drawn body ("none" and model walls) is hull; armour is what stops shots.
	return (wall[1] != "none" && isnum(wall[4]) && wall[4] >= VEHICLE_ARMOUR_WALL) ? "armour" : "hull"

// ------------------------------------------------------------ the sheet press

// Read-only: the window asks, the press decides (craft/vehicle_sheet_projects.dm).
/// Returns the workshop building this axis from a sheet piece by piece, or null.
/obj/structure/vehicleparts/axis/proc/sheet_press()
	if (!vehicle_sheet_code)
		return null
	for (var/obj/structure/car_workshop/W in range(VEHICLE_INSPECT_VIEW + 6, src))
		if (W.sheet_project == vehicle_sheet_code && W.sheet_project_axis() == src)
			return W
	return null

/// Returns how many pieces of the sheet this press still has to place.
/obj/structure/car_workshop/proc/sheet_pieces_left()
	var/datum/piece_plan/sheet/P = sheet_project_plan()
	return P ? max(0, P.total_pieces() - project_done) : 0

// ------------------------------------------------------------ readiness

/// Returns TRUE when the Inspect window covers this kind of vehicle. Aircraft answer too (aircraft_maintenance.dm).
/obj/structure/vehicleparts/axis/proc/inspect_covered()
	return uses_starter()

/// Returns the label of the window's readiness row.
/obj/structure/vehicleparts/axis/proc/ready_label()
	return "Ready to drive"

/// Returns what this vehicle still needs before it can drive; empty when it is ready.
/obj/structure/vehicleparts/axis/proc/drive_needs()
	. = list()
	if (!engine)
		. += "an engine"
	else
		if (engine.broken)
			. += "the engine repaired"
		if (istype(engine, /obj/structure/engine/internal))
			var/obj/structure/engine/internal/E = engine
			if (!E.fueltank)
				. += "a fuel tank"
			else if (E.fuel_start_refusal())
				. += "fuel"
		if (machine_broken_slot(engine))
			. += "a new engine part"
	if (!wheel)
		. += "a driver's seat"
	if (isemptylist(corners))
		check_corners()
	var/fitted = 0
	for (var/obj/structure/vehicleparts/frame/F in corners)
		if (F.mwheel)
			fitted++
			if (F.mwheel.broken)
				. += "a broken [F.mwheel.ntype] mended"
	if (fitted < 4)
		. += "[4 - fitted] wheel\s"
	if (jacked_frame())
		. += "the jack lowered"

// ------------------------------------------------------------ the window

/obj/structure/vehicleparts/axis/ui_actions(ui_key)
	return list("job", "all", "stop", "outline", "strip")

/obj/structure/vehicleparts/axis/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!inspect_covered())
		return ..()
	var/datum/topic_state/vehicle_inspect/state = new
	open_panel(user, "Inspect: [name]", 520, 640, inspect_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns the Inspect vehicle window's sections as user sees them.
/obj/structure/vehicleparts/axis/proc/inspect_sections(mob/user)
	var/list/sections = list(condition_section(user))
	sections += kind_sections(user)
	sections += list(sheet_section(user)) // vehicle_repair_outlines.dm
	return sections

/// Returns the window's Condition section: readiness, notes and the queue buttons.
/obj/structure/vehicleparts/axis/proc/condition_section(mob/user)
	var/mob/living/human/H = user
	var/list/needs = drive_needs()
	var/list/top = list()
	top += list(panel_row(ready_label(), needs.len ? "No" : "Yes", needs.len ? "warn" : "good"))
	if (needs.len)
		top += list(panel_row("Still needs", english_list(needs), "warn"))
	var/obj/structure/car_workshop/press = sheet_press()
	if (press)
		top += list(panel_row("Sheet", "[press.sheet_pieces_left()] pieces still to place at \the [press]", "progress"))
	var/datum/vehicle_jobs/Q = istype(H) ? H.vehicle_jobs : null
	var/working = Q && Q.axis == src && Q.busy()
	var/list/notes = list("Each button walks you to the part. Tools and spares are taken from your hands, bags or the vehicle's crates.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/top_buttons = list(panel_button("Fix and fit everything I can", "all"))
	if (working)
		top_buttons += list(panel_button("Stop", "stop"))
	return panel_section("Condition", notes = notes, rows = top, buttons = top_buttons)

/// Returns the window's sections for this kind of vehicle's parts.
/obj/structure/vehicleparts/axis/proc/kind_sections(mob/user)
	var/list/sections = list()
	sections += list(panel_section("Engine, fuel and seat", rows = engine_rows()))
	sections += list(panel_section("Wheels and tracks", rows = wheel_rows()))
	sections += list(panel_section("Battery and lights", rows = electric_rows()))
	sections += list(panel_section("Axis and turret", rows = conversion_rows()))
	for (var/side in list("front", "left", "right", "back"))
		var/list/rows = body_rows(side)
		if (rows.len)
			sections += list(panel_section("Body: [side == "back" ? "rear" : side][side == "left" || side == "right" ? " side" : ""]", rows = rows))
	return sections

/// Returns a job id for the window: kind, then frame index and side when they apply.
/obj/structure/vehicleparts/axis/proc/job_id(kind, obj/structure/vehicleparts/frame/F, side)
	return "[kind]:[F ? components.Find(F) : 0]:[side ? side : ""]"

/obj/structure/vehicleparts/axis/proc/engine_rows()
	. = list()
	var/obj/structure/vehicleparts/frame/front = null
	var/list/fronts = inspect_front_frames()
	if (fronts.len)
		front = fronts[1]
	if (!engine)
		. += list(panel_row("Engine", "None", "warn", list(panel_button("Fit", "job", job_id("fit_engine", front)))))
	else
		var/list/buttons = list()
		var/value = engine.on ? "Running" : "Stopped"
		var/tone = "good"
		if (engine.broken)
			value = "Broken"
			tone = "warn"
			buttons += list(panel_button("Repair", "job", job_id("repair_engine")))
		var/list/slots = machine_slots(engine)
		if (slots)
			var/worst = 0
			for (var/slot in slots)
				worst = max(worst, machine_slot_wear(engine, slot))
			var/word = machine_wear_word(worst)
			value += ", parts [word]"
			if (word != "sound")
				tone = "warn"
				buttons += list(panel_button("Fit spare part", "job", job_id("engine_part")))
		. += list(panel_row("Engine", value, tone, buttons))
		if (istype(engine, /obj/structure/engine/internal))
			var/obj/structure/engine/internal/E = engine
			if (!E.fueltank)
				. += list(panel_row("Fuel tank", "None connected", "warn", list(panel_button("Fit", "job", job_id("fit_tank")))))
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in inspect_tanks())
		var/amount = T.reagents ? round(T.reagents.total_volume) : 0
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in T.loc
		var/list/buttons = list()
		if (T.holes > 0 && F)
			buttons += list(panel_button("Patch", "job", job_id("patch_tank", F)))
		. += list(panel_row("Fuel tank", "[amount] units[T.holes ? ", holed in [T.holes] place\s" : ""]", T.holes ? "warn" : (amount ? "good" : "warn"), buttons))
	if (!wheel)
		. += list(panel_row("Driver's seat", "None", "warn", list(panel_button("Fit", "job", job_id("fit_seat")))))

/obj/structure/vehicleparts/axis/proc/wheel_rows()
	. = list()
	if (isemptylist(corners))
		check_corners()
	var/list/names = list("Front right", "Front left", "Rear right", "Rear left")
	for (var/i in list(2, 1, 4, 3))
		var/obj/structure/vehicleparts/frame/F = corners.len >= i ? corners[i] : null
		if (!istype(F))
			continue
		var/list/buttons = list()
		var/value
		var/tone
		if (!F.mwheel)
			value = "Empty"
			tone = "warn"
			buttons += list(panel_button("Fit", "job", job_id("fit_wheel", F)))
		else
			var/c = F.mwheel.part_condition()
			var/band = vehicle_part_band(c)
			value = "[capitalize(F.mwheel.ntype)], [band] ([round(c)]%)"
			if (F.mwheel.upgrade)
				value += ", [wheel_upgrade_name(F.mwheel.upgrade)]"
			tone = band == "good" ? "good" : "warn"
			if (band != "good")
				buttons += list(panel_button("Mend", "job", job_id("mend_wheel", F)))
			if (c < 100)
				buttons += list(panel_button("Replace", "job", job_id("replace_wheel", F)))
			buttons += list(F.mwheel.upgrade ? panel_button("Remove upgrade", "job", job_id("remove_upgrade", F)) : panel_button("Upgrade", "job", job_id("fit_upgrade", F)))
		if (F.jacked)
			value += ", on a jack"
			buttons += list(panel_button("Lower jack", "job", job_id("lower_jack", F)))
		. += list(panel_row(names[i], value, tone, buttons))

/// Returns the frames in reading order for side: front to rear along a flank, left to right across the front or rear.
/obj/structure/vehicleparts/axis/proc/body_side_frames(side)
	var/list/frames = list()
	var/list/keys = list()
	var/list/dirv = inspect_dir_vector()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/key = (side == "front" || side == "back") ? (F.x * dirv[2] - F.y * dirv[1]) : -(F.x * dirv[1] + F.y * dirv[2])
		var/at = keys.len + 1
		for (var/i in 1 to keys.len)
			if (key < keys[i])
				at = i
				break
		keys.Insert(at, key)
		frames.Insert(at, F)
	return frames

/// Returns the window rows for the outer walls on side of every frame; walled_only leaves out open sides.
/obj/structure/vehicleparts/axis/proc/body_rows(side, walled_only = FALSE)
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in body_side_frames(side))
		if (!F.outer_side(side))
			continue
		var/list/wall = F.wall_list(side)
		if (walled_only && (!wall || !wall[1]))
			continue
		var/list/buttons = list()
		var/value
		var/tone = "good"
		if (!wall || !wall[1])
			value = "Open"
			tone = "muted"
			buttons += list(panel_button("Fit", "job", job_id("fit_body", F, side)))
		else
			var/full = F.wall_full_health(side)
			var/share = full > 0 ? round(100 * wall[5] / full) : 100
			value = "[capitalize(vehicle_wall_name(wall))], [share]%"
			if (wall[5] <= 0)
				value = "[capitalize(vehicle_wall_name(wall))], wrecked"
				tone = "warn"
			else if (side in F.worn_wall_sides())
				tone = "warn"
				buttons += list(panel_button("Mend", "job", job_id("mend_wall", F, side)))
			if (side in F.removable_body_sides())
				buttons += list(panel_button("Remove", "job", job_id("remove_body", F, side)))
		var/along = (side == "front" || side == "back") ? frame_col(F) : frame_row(F)
		. += list(panel_row(capitalize(along ? along : "middle"), value, tone, buttons))

/obj/structure/vehicleparts/axis/proc/electric_rows()
	. = list()
	var/obj/structure/vehicleparts/frame/E = inspect_engine_frame()
	if (battery_charge < 0)
		. += list(panel_row("Battery", "None (hand crank start)", "muted", E ? list(panel_button("Fit", "job", job_id("fit_battery", E))) : null))
	else
		var/list/buttons = E ? list(panel_button("Remove", "job", job_id("remove_battery", E))) : null
		. += list(panel_row("Battery", "[round(battery_charge)]%[battery_can_start() ? "" : ": flat, the engine starts by hand crank"]", battery_can_start() ? "good" : "warn", buttons))
	for (var/obj/structure/vehicleparts/frame/F in inspect_front_frames())
		var/col = frame_col(F)
		var/label = col ? "[capitalize(col)] headlight" : "Headlight"
		if (!F.headlight)
			. += list(panel_row(label, "None", "muted", list(panel_button("Fit", "job", job_id("fit_headlight", F)))))
		else if (F.headlight < 0)
			. += list(panel_row(label, "Smashed", "warn", list(panel_button("Replace", "job", job_id("replace_headlight", F)))))
		else
			. += list(panel_row(label, F.headlight_lit ? "Lit" : "Whole", "good", list(panel_button("Remove", "job", job_id("remove_headlight", F)))))

/obj/structure/vehicleparts/axis/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || !inspect_covered() || inspect_distance(H) > VEHICLE_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (Q)
				Q.stop("you stop working")
		if ("outline")
			show_repair_outlines(H)
		if ("strip")
			field_strip(H) // vehicle_field_strip.dm
		if ("all")
			var/list/jobs = all_jobs(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and parts for."))
			else
				vehicle_jobs_for(H).add(jobs)
		if ("job")
			var/value = params ? params["value"] : null
			var/list/job = parse_job(value)
			if (job)
				vehicle_jobs_for(H).add(list(job))
	GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this vehicle, making a new one when needed.
/obj/structure/vehicleparts/axis/proc/vehicle_jobs_for(mob/living/human/H)
	if (!H.vehicle_jobs || H.vehicle_jobs.axis != src || QDELETED(H.vehicle_jobs))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs(H, src)
	return H.vehicle_jobs

/// Returns list(kind, frame, side) for the window's job id text, or null when it no longer fits.
/obj/structure/vehicleparts/axis/proc/parse_job(text)
	if (!istext(text))
		return null
	var/list/parts = splittext(text, ":")
	if (parts.len != 3 || !(parts[1] in vehicle_job_kinds()))
		return null
	var/obj/structure/vehicleparts/frame/F = parts[2] == "0" ? null : inspect_frame(parts[2])
	if (parts[2] != "0" && !F)
		return null
	var/side = parts[3]
	if (side && !(side in list("front", "back", "left", "right")))
		return null
	return list(parts[1], F, side || null)

/proc/vehicle_job_kinds()
	return list("fit_engine", "repair_engine", "engine_part", "fit_tank", "patch_tank", "fit_seat",
		"fit_wheel", "mend_wheel", "replace_wheel", "lower_jack", "jack", "unbolt_wheel",
		"fit_body", "mend_wall", "remove_body",
		"fit_battery", "remove_battery", "fit_headlight", "replace_headlight", "remove_headlight",
		"fit_upgrade", "remove_upgrade", "swap_axis", "fit_turret",
		"weld_airframe", "mend_gear", "swap_blades", "mend_canopy", "refit_canopy")

/// Returns every repair and fitting job H has the tools and parts for now.
/obj/structure/vehicleparts/axis/proc/all_jobs(mob/living/human/H)
	. = list()
	var/datum/vehicle_jobs/probe = new(H, src)
	if (engine && engine.broken)
		. += list(list("repair_engine", null, null))
	if (engine && istype(engine, /obj/structure/engine/internal))
		var/obj/structure/engine/internal/E = engine
		if (!E.fueltank)
			. += list(list("fit_tank", null, null))
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in inspect_tanks())
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in T.loc
		for (var/i = 1 to T.holes)
			. += list(list("patch_tank", F, null))
	if (!engine)
		var/list/fronts = inspect_front_frames()
		. += list(list("fit_engine", fronts.len ? fronts[1] : null, null))
	if (!wheel)
		. += list(list("fit_seat", null, null))
	if (isemptylist(corners))
		check_corners()
	for (var/obj/structure/vehicleparts/frame/F in corners)
		if (!F.mwheel)
			. += list(list("fit_wheel", F, null))
		else if (F.mwheel.part_condition() < 60)
			. += list(list(probe.spare_wheel(F) ? "replace_wheel" : "mend_wheel", F, null))
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/side in F.worn_wall_sides())
			. += list(list("mend_wall", F, side))
		for (var/side in F.open_body_sides())
			. += list(list("fit_body", F, side))
		if (F.front_frame() && F.headlight <= 0)
			. += list(list(F.headlight < 0 ? "replace_headlight" : "fit_headlight", F, null))
	var/obj/structure/vehicleparts/frame/EF = inspect_engine_frame()
	if (EF && battery_charge < 0)
		. += list(list("fit_battery", EF, null))
	// Only what H can do now: the rest would only say what is missing.
	var/list/doable = list()
	for (var/list/job in .)
		if (!probe.missing(job))
			doable += list(job)
	qdel(probe)
	return doable

/// Returns what Q's worker lacks for a job only this kind of vehicle has, or null.
/obj/structure/vehicleparts/axis/proc/extra_job_missing(list/job, datum/vehicle_jobs/Q)
	return null

/// Does a job only this kind of vehicle has for Q's worker. Returns TRUE when it was done.
/obj/structure/vehicleparts/axis/proc/extra_do_job(list/job, datum/vehicle_jobs/Q)
	return FALSE

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs
	var/mob/living/human/worker
	var/obj/structure/vehicleparts/axis/axis
	var/list/queue = list()
	var/running = FALSE
	var/stopped = FALSE
	var/current_label = ""
	var/turf/start_turf
	/// A full refusal sentence from the last missing() check, shown as is.
	var/refusal_text

/datum/vehicle_jobs/New(mob/living/human/H, obj/structure/vehicleparts/axis/A)
	..()
	worker = H
	axis = A

/datum/vehicle_jobs/Destroy()
	if (istype(worker) && worker.vehicle_jobs == src)
		worker.vehicle_jobs = null
	worker = null
	axis = null
	queue = null
	return ..()

/// Returns TRUE while jobs are running or waiting.
/datum/vehicle_jobs/proc/busy()
	return running || (queue && queue.len)

/// Adds jobs to the end of the queue and starts working if idle.
/datum/vehicle_jobs/proc/add(list/jobs)
	stopped = FALSE
	queue += jobs
	if (!running)
		running = TRUE
		addtimer(CALLBACK(src, PROC_REF(work)), 1)

/// Ends the queue, telling the worker why when reason is given.
/datum/vehicle_jobs/proc/stop(reason)
	stopped = TRUE
	queue = list()
	if (worker)
		worker.click_route_cancel()
		if (reason)
			to_chat(worker, SPAN_NOTICE("[capitalize(reason)]."))

/datum/vehicle_jobs/proc/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && axis && !QDELETED(axis) && worker.stat == CONSCIOUS)
		if (axis.inspect_distance(worker) > VEHICLE_INSPECT_VIEW)
			stop("you have left the vehicle")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (axis)
			GLOB.nanomanager.update_uis(axis)
	running = FALSE
	current_label = ""
	if (axis)
		GLOB.nanomanager.update_uis(axis)

/// Returns a short description of job for the window and messages, as "fitting a body part, front left".
/datum/vehicle_jobs/proc/job_label(list/job)
	var/list/verbs = list(
		"fit_engine" = "fitting the engine", "repair_engine" = "repairing the engine", "engine_part" = "fitting an engine part",
		"fit_tank" = "connecting a fuel tank", "patch_tank" = "patching the fuel tank", "fit_seat" = "fitting the driver's seat",
		"fit_wheel" = "fitting a wheel", "mend_wheel" = "mending a wheel", "replace_wheel" = "replacing a wheel",
		"lower_jack" = "lowering the jack", "jack" = "jacking up a corner", "unbolt_wheel" = "taking off a wheel",
		"fit_body" = "fitting a body part", "mend_wall" = "mending a wall", "remove_body" = "unbolting a body part",
		"fit_battery" = "fitting the battery", "remove_battery" = "taking out the battery", "fit_headlight" = "fitting a headlight",
		"replace_headlight" = "replacing a headlight", "remove_headlight" = "unbolting a headlight",
		"fit_upgrade" = "fitting a wheel upgrade", "remove_upgrade" = "taking off a wheel upgrade",
		"swap_axis" = "changing the axis", "fit_turret" = "fitting the turret or gun mount",
		"weld_airframe" = "welding the airframe", "mend_gear" = "mending the landing gear", "swap_blades" = "swapping the blades",
		"mend_canopy" = "mending the canopy", "refit_canopy" = "refitting the canopy")
	var/obj/structure/vehicleparts/frame/F = job[2]
	var/text = verbs[job[1]] || replacetext(job[1], "_", " ")
	if (F && axis)
		text += ", [axis.frame_place(F)]"
	if (job[3])
		text += " [job[3] == "back" ? "rear" : job[3]]"
	return text

// ---- finding tools and parts ----

/// Returns where the worker may take things from: carried things first, then the vehicle's crates and floor.
/datum/vehicle_jobs/proc/sources()
	. = list()
	if (!worker)
		return
	var/obj/item/A = worker.get_active_hand()
	var/obj/item/B = worker.get_inactive_hand()
	if (A)
		. += A
	if (B)
		. += B
	. |= worker.get_contents()
	if (ishuman(worker))
		var/mob/living/human/WH = worker
		if (WH.repair_goods)
			. |= WH.repair_goods // planning a repair from the stockpiles (faction_away_repairs.dm)
	if (!axis)
		return
	for (var/obj/structure/vehicleparts/frame/F in axis.components)
		for (var/obj/item/I in F.loc) // any storey: store_aboard() checks the storey
			if (axis.store_aboard(I, F))
				. |= I
		for (var/obj/structure/closet/C in F.loc) // any storey: store_aboard() checks the storey
			if (!axis.store_aboard(C, F))
				continue
			for (var/obj/item/I in C)
				. |= I

/// Returns the first thing the worker can reach of type path, or with tool quality tool.
/datum/vehicle_jobs/proc/find_item(path, tool = 0, obj/item/except)
	for (var/obj/item/I in sources())
		if (I == except || QDELETED(I))
			continue
		if (path && istype(I, path))
			return I
		if (tool && is_tool(I, tool))
			return I
	return null

/// Returns a loose spare wheel or track near frame F in better shape than its own, or null.
/datum/vehicle_jobs/proc/spare_wheel(obj/structure/vehicleparts/frame/F)
	var/best = F.mwheel ? F.mwheel.part_condition() : 0
	var/obj/structure/vehicleparts/movement/pick = null
	for (var/obj/structure/vehicleparts/movement/W in range(VEHICLE_SPARE_REACH, F))
		if (W.connected || W.axis || W.broken || istype(W, /obj/structure/vehicleparts/movement/sail))
			continue
		if (F.mwheel && W.ntype != F.mwheel.ntype)
			continue
		if (W.part_condition() > best)
			best = W.part_condition()
			pick = W
	return pick

/// Returns a loose structure of type path within reach of the vehicle, or null.
/datum/vehicle_jobs/proc/loose_structure(path)
	for (var/obj/structure/vehicleparts/frame/F in axis.components)
		for (var/obj/structure/S in range(VEHICLE_SPARE_REACH, F))
			if (istype(S, path) && !S.anchored)
				return S
	return null

/// Returns the body part the worker can reach for side, preferring the usual kind for that side.
/datum/vehicle_jobs/proc/body_part_for(side)
	// A heavy vehicle takes armour plates first; a car never does (vehicle_conversions.dm).
	if (vehicle_axis_heavy(axis))
		var/obj/item/vehicle_body_part/armour_plate/A = find_item(/obj/item/vehicle_body_part/armour_plate)
		if (A)
			return A
	var/list/order
	switch (side)
		if ("front")
			order = list(/obj/item/vehicle_body_part/glass/windshield, /obj/item/vehicle_body_part/glass, /obj/item/vehicle_body_part)
		if ("left", "right")
			order = list(/obj/item/vehicle_body_part/door/glazed, /obj/item/vehicle_body_part/door, /obj/item/vehicle_body_part/glass, /obj/item/vehicle_body_part)
		else
			order = list(/obj/item/vehicle_body_part, /obj/item/vehicle_body_part/glass, /obj/item/vehicle_body_part/door)
	for (var/path in order)
		for (var/obj/item/vehicle_body_part/P in sources())
			if (P.type == path)
				return P
	for (var/obj/item/vehicle_body_part/P in sources())
		if (!istype(P, /obj/item/vehicle_body_part/armour_plate))
			return P
	return null

/// Returns what the worker lacks for job, or null when they have everything.
/datum/vehicle_jobs/proc/missing(list/job)
	var/kind = job[1]
	var/obj/structure/vehicleparts/frame/F = job[2]
	var/side = job[3]
	switch (kind)
		if ("fit_engine")
			return loose_structure(/obj/structure/engine/internal) ? null : "a loose engine beside the vehicle"
		if ("repair_engine", "mend_wheel")
			return find_item(null, TOOL_WELDER) ? null : "a welding tool"
		if ("engine_part")
			return find_item(/obj/item/machine_part) ? null : "a spare engine part"
		if ("fit_tank")
			return find_item(/obj/item/weapon/reagent_containers/glass/barrel) ? null : "a fuel tank"
		if ("patch_tank")
			for (var/obj/item/stack/S in sources())
				if (vehicle_tank_patch(S))
					return null
			return "cloth, rubber or plastic"
		if ("fit_seat")
			return loose_structure(/obj/structure/bed/chair/drivers) ? null : "a loose driver's seat beside the vehicle"
		if ("fit_wheel")
			return spare_wheel(F) ? null : "a spare wheel beside the vehicle"
		if ("replace_wheel")
			if (!spare_wheel(F))
				return "a spare wheel in better shape beside the vehicle"
			if (!F.jacked && !find_item(/obj/item/vehicle_jack))
				return "a jack"
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("jack")
			return find_item(/obj/item/vehicle_jack) ? null : "a jack"
		if ("lower_jack", "unbolt_wheel", "remove_body", "remove_battery", "remove_headlight")
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("fit_body")
			if (!body_part_for(side))
				return "a car door, window or panel"
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("mend_wall")
			var/list/wall = F.wall_list(side)
			if (vehicle_wall_glass(wall))
				return find_item(/obj/item/stack/material/glass) ? null : "a glass sheet"
			if (!find_item(/obj/item/stack/material/steel))
				return "a steel sheet"
			return find_item(null, TOOL_WELDER) ? null : "a welding tool"
		if ("fit_battery")
			if (!find_item(/obj/item/car_battery))
				return "a car battery"
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("fit_headlight", "replace_headlight")
			if (!find_item(/obj/item/headlight))
				return "a headlight"
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("fit_upgrade")
			var/obj/item/wheel_upgrade/U = upgrade_for(F)
			if (!U)
				return F.mwheel && F.mwheel.is_track() ? "track grousers" : "snow chains or a new tyre"
			if (U.needs_jack && !F.jacked && !find_item(/obj/item/vehicle_jack))
				return "a jack"
			if ((U.needs_wrench || U.needs_jack) && !find_item(null, TOOL_WRENCH))
				return "a wrench"
			return null
		if ("swap_axis")
			var/why = axis.swap_refusal(axis.swap_candidate(), worker)
			if (why)
				refusal_text = why
				return why
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("fit_turret")
			var/why = axis.turret_refusal(worker)
			if (why)
				refusal_text = why
				return why
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("remove_upgrade")
			if (!F.mwheel || !F.mwheel.upgrade)
				return "an upgrade to take off"
			var/obj/item/wheel_upgrade/P = wheel_upgrade_type(F.mwheel.upgrade)
			if (initial(P.needs_jack) && !F.jacked && !find_item(/obj/item/vehicle_jack))
				return "a jack"
			return find_item(null, TOOL_WRENCH) ? null : "a wrench"
	// Kinds of vehicle with their own jobs answer here (aircraft_maintenance.dm).
	return axis.extra_job_missing(job, src)

/// Returns the wheel upgrade the worker can reach that suits frame F's wheel or track, or null.
/datum/vehicle_jobs/proc/upgrade_for(obj/structure/vehicleparts/frame/F)
	if (!F || !F.mwheel || F.mwheel.upgrade)
		return null
	for (var/obj/item/wheel_upgrade/U in sources())
		if (U.for_tracks == F.mwheel.is_track())
			return U
	return null

// ---- getting there and getting ready ----

/// Walks the worker to work on frame F. Returns TRUE when they are close enough.
/datum/vehicle_jobs/proc/reach(atom/target)
	if (!worker || !target)
		return FALSE
	if (worker.Adjacent(target) || get_turf(worker) == get_turf(target))
		return TRUE
	var/turf/goal = null
	var/best = 1000
	for (var/turf/T in orange(1, target))
		if (T.density || !worker.Adjacent(T) && get_dist(worker, T) <= 0)
			continue
		var/blocked = FALSE
		for (var/atom/movable/M in storey_contents(T, worker))
			if (M.density && !istype(M, /mob))
				blocked = TRUE
				break
		if (blocked)
			continue
		var/d = get_dist(worker, T)
		if (d < best)
			best = d
			goal = T
	if (!goal)
		goal = get_turf(target)
	if (!worker.click_route_to(goal) || !worker.click_route)
		return worker.Adjacent(target) || get_turf(worker) == get_turf(target)
	var/datum/click_route/R = worker.click_route
	var/until = world.time + VEHICLE_JOB_WALK_TIMEOUT
	while (!stopped && R && !R.done && world.time < until && worker)
		sleep(5)
	if (R && !R.done)
		worker.click_route_cancel()
	return worker && (worker.Adjacent(target) || get_turf(worker) == get_turf(target))

/// Walks the worker onto tile T. Returns TRUE when they stand on it.
/datum/vehicle_jobs/proc/reach_tile(turf/T)
	if (!worker || !T)
		return FALSE
	if (get_turf(worker) == T)
		return TRUE
	if (!worker.click_route_to(T) || !worker.click_route)
		return get_turf(worker) == T
	var/datum/click_route/R = worker.click_route
	var/until = world.time + VEHICLE_JOB_WALK_TIMEOUT
	while (!stopped && R && !R.done && world.time < until && worker)
		sleep(5)
	if (R && !R.done)
		worker.click_route_cancel()
	return worker && get_turf(worker) == T

/// Puts main in the worker's active hand and other (if any) in the other. Returns TRUE when both are held.
/datum/vehicle_jobs/proc/ready_hands(obj/item/main, obj/item/other = null)
	if (!worker || !main)
		return FALSE
	for (var/obj/item/held in list(worker.get_active_hand(), worker.get_inactive_hand()))
		if (held == main || held == other)
			continue
		if (!worker.equip_to_storage(held))
			to_chat(worker, SPAN_WARNING("Your hands are full: put away \the [held] first."))
			return FALSE
		worker.update_inv_l_hand()
		worker.update_inv_r_hand()
	if (worker.get_active_hand() == other && other || worker.get_inactive_hand() == main)
		worker.swap_hand()
	if (!take(main, TRUE))
		return FALSE
	if (other && !take(other, FALSE))
		return FALSE
	return worker.get_active_hand() == main && (!other || worker.get_inactive_hand() == other)

/// Takes I from wherever it is into the worker's active or other hand.
/datum/vehicle_jobs/proc/take(obj/item/I, active)
	if ((active ? worker.get_active_hand() : worker.get_inactive_hand()) == I)
		return TRUE
	var/turf/T = get_turf(worker)
	if (istype(I.loc, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/S = I.loc
		S.remove_from_storage(I, T)
	else if (I.loc != T)
		I.forceMove(T)
	return active ? worker.put_in_active_hand(I) : worker.put_in_inactive_hand(I)

// ---- doing the job ----

/// Does one job: checks, walks, takes the tools and does the hand job. Returns TRUE when it was done.
/datum/vehicle_jobs/proc/do_job(list/job)
	var/kind = job[1]
	var/obj/structure/vehicleparts/frame/F = job[2]
	var/side = job[3]
	if (F && (QDELETED(F) || F.axis != axis))
		return FALSE
	refusal_text = null
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING(refusal_text ? "Skipped [job_label(job)]: [refusal_text]." : "Skipped [job_label(job)]: you need [lack]."))
		return FALSE
	var/obj/structure/vehicleparts/frame/where = F ? F : axis.inspect_engine_frame()
	var/atom/target = where
	switch (kind)
		if ("repair_engine", "engine_part", "fit_tank")
			target = axis.engine
	if (!target)
		target = axis.components.len ? axis.components[1] : null
	if (!reach(target))
		if (!stopped)
			to_chat(worker, SPAN_WARNING("You can't get to \the [target]."))
		return FALSE
	switch (kind)
		if ("fit_engine")
			var/obj/structure/engine/internal/E = loose_structure(/obj/structure/engine/internal)
			if (!E || !F || axis.engine)
				return FALSE
			if (!do_after(worker, 3 SECONDS, F))
				return FALSE
			F.MouseDrop_T(E, worker)
			return axis.engine == E
		if ("repair_engine")
			var/obj/item/W = find_item(null, TOOL_WELDER)
			if (!ready_hands(W))
				return FALSE
			axis.engine.attackby(W, worker)
			return !axis.engine.broken
		if ("engine_part")
			var/obj/item/machine_part/P = find_item(/obj/item/machine_part)
			if (!ready_hands(P))
				return FALSE
			return machine_install_part(axis.engine, P, worker)
		if ("fit_tank")
			var/obj/item/T = find_item(/obj/item/weapon/reagent_containers/glass/barrel)
			if (!ready_hands(T))
				return FALSE
			axis.engine.attackby(T, worker)
			return TRUE
		if ("patch_tank")
			var/obj/item/stack/patch = null
			for (var/obj/item/stack/S in sources())
				if (vehicle_tank_patch(S))
					patch = S
					break
			if (!ready_hands(patch))
				return FALSE
			for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in F.loc) // any storey: store_aboard() checks the storey
				if (T.holes > 0 && axis.store_aboard(T, F))
					return T.patch_hole(patch, worker)
			return FALSE
		if ("fit_seat")
			var/obj/structure/bed/chair/drivers/C = loose_structure(/obj/structure/bed/chair/drivers)
			var/obj/structure/vehicleparts/frame/dest = null
			var/best = 1000
			for (var/obj/structure/vehicleparts/frame/G in axis.components)
				if (get_dist(G, C) < best)
					best = get_dist(G, C)
					dest = G
			if (!C || !dest || !reach(dest) || !do_after(worker, 3 SECONDS, dest))
				return FALSE
			dest.MouseDrop_T(C, worker)
			return !!axis.wheel
		if ("fit_wheel")
			var/obj/structure/vehicleparts/movement/W = spare_wheel(F)
			if (!W || F.mwheel || !do_after(worker, 3 SECONDS, F))
				return FALSE
			W.MouseDrop(F)
			return F.mwheel == W
		if ("mend_wheel")
			var/obj/item/W = find_item(null, TOOL_WELDER)
			if (!F.mwheel || !ready_hands(W))
				return FALSE
			return F.mwheel.weld_mend(W, worker)
		if ("replace_wheel")
			// Lift, swap, lower: four hand jobs in a row, first in the queue.
			var/list/steps = list()
			if (!F.jacked)
				steps += list(list("jack", F, null))
			steps += list(list("unbolt_wheel", F, null), list("fit_wheel", F, null), list("lower_jack", F, null))
			queue.Insert(1, steps)
			return TRUE
		if ("jack")
			var/obj/item/vehicle_jack/J = find_item(/obj/item/vehicle_jack)
			if (!ready_hands(J))
				return FALSE
			return F.jack_by(J, worker)
		if ("unbolt_wheel", "lower_jack", "remove_battery", "remove_headlight")
			var/obj/item/W = find_item(null, TOOL_WRENCH)
			if (!ready_hands(W))
				return FALSE
			var/list/ids = list("unbolt_wheel" = "wheel", "lower_jack" = "jack", "remove_battery" = "battery", "remove_headlight" = "headlight")
			return F.wrench_job_by(ids[kind], worker)
		if ("replace_headlight")
			if (F.headlight)
				queue.Insert(1, list(list("remove_headlight", F, null), list("fit_headlight", F, null)))
			else
				queue.Insert(1, list(list("fit_headlight", F, null)))
			return TRUE
		if ("fit_battery", "fit_headlight")
			var/obj/item/part = find_item(kind == "fit_battery" ? /obj/item/car_battery : /obj/item/headlight)
			var/obj/item/W = find_item(null, TOOL_WRENCH, part)
			if (!ready_hands(part, W))
				return FALSE
			return F.fit_electric_by(part, worker)
		if ("fit_body")
			var/obj/item/vehicle_body_part/P = body_part_for(side)
			var/obj/item/W = find_item(null, TOOL_WRENCH, P)
			if (!(side in F.open_body_sides()) || !ready_hands(P, W))
				return FALSE
			return F.fit_body_by(P, side, worker)
		if ("remove_body")
			var/obj/item/W = find_item(null, TOOL_WRENCH)
			if (!(side in F.removable_body_sides()) || !ready_hands(W))
				return FALSE
			if (F.has_door_lock() && !F.door_unlocked && !F.door_inside(worker))
				to_chat(worker, SPAN_WARNING("\The [F] is locked. Its doors and panels unbolt only from inside."))
				return FALSE
			return !!F.unbolt_body_by(side, worker)
		if ("swap_axis")
			var/obj/item/W = find_item(null, TOOL_WRENCH)
			if (!ready_hands(W))
				return FALSE
			var/obj/structure/vehicleparts/axis/N = axis.swap_axis_by(worker)
			if (N)
				// The window belongs to the old axis: the rest of the queue ends here.
				stop()
				to_chat(worker, SPAN_NOTICE("\The [N] is on its new axis. Inspect it again to go on."))
			return !!N
		if ("fit_turret")
			var/obj/item/W = find_item(null, TOOL_WRENCH)
			if (!ready_hands(W))
				return FALSE
			return axis.fit_turret_by(worker)
		if ("fit_upgrade")
			var/obj/item/wheel_upgrade/U = upgrade_for(F)
			if (!U)
				return FALSE
			if (U.needs_jack && !F.jacked)
				queue.Insert(1, list(list("jack", F, null), list("fit_upgrade", F, null), list("lower_jack", F, null)))
				return TRUE
			var/obj/item/W = U.needs_wrench ? find_item(null, TOOL_WRENCH, U) : null
			if (!ready_hands(U, W))
				return FALSE
			return F.fit_wheel_upgrade_by(U, worker)
		if ("remove_upgrade")
			if (!F.mwheel || !F.mwheel.upgrade)
				return FALSE
			var/obj/item/wheel_upgrade/P = wheel_upgrade_type(F.mwheel.upgrade)
			if (initial(P.needs_jack) && !F.jacked)
				queue.Insert(1, list(list("jack", F, null), list("remove_upgrade", F, null), list("lower_jack", F, null)))
				return TRUE
			var/obj/item/W = find_item(null, TOOL_WRENCH)
			if (!ready_hands(W))
				return FALSE
			return F.wrench_job_by("upgrade", worker)
		if ("mend_wall")
			var/list/wall = F.wall_list(side)
			var/glass = vehicle_wall_glass(wall)
			var/obj/item/stack/material/S = find_item(glass ? /obj/item/stack/material/glass : /obj/item/stack/material/steel)
			var/obj/item/W = glass ? null : find_item(null, TOOL_WELDER, S)
			if (!(side in F.mendable_wall_sides(S)) || !ready_hands(S, W))
				return FALSE
			return F.mend_wall_by(side, S, worker)
	return axis.extra_do_job(job, src)

#undef VEHICLE_INSPECT_REACH
#undef VEHICLE_INSPECT_VIEW
#undef VEHICLE_JOB_WALK_TIMEOUT
#undef VEHICLE_SPARE_REACH
#undef VEHICLE_ARMOUR_WALL
