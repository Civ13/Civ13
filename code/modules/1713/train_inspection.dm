// Inspect train (docs/vehicle-maintenance.md, part 7b). One window for the
// whole train: every car's axle boxes and brake shoes, and an engine's
// mileage, fire and boiler. Each button walks the worker to the car and does
// the servicing that train_servicing.dm already knows, with the oil, wrench,
// shoes, rake or parts taken from their hands, bags or the cars. Nothing new
// wears here; the window only shows and calls.

#define TRAIN_INSPECT_REACH 1
#define TRAIN_INSPECT_VIEW 8

/// Returns the train's cars, one entry per car (an engine stands for its own sections).
/obj/structure/trains/proc/inspect_cars()
	. = list()
	var/list/seen = list()
	for (var/obj/structure/trains/car in train_consist_list(train_head()))
		var/obj/structure/trains/rep = car
		if (istype(car, /obj/structure/trains/platform))
			var/obj/structure/trains/platform/P = car
			var/obj/structure/trains/locomotive/E = P.car_engine()
			if (E)
				rep = E
		var/key = rep.car_id ? "id:[rep.car_id]" : "\ref[rep]"
		if (seen[key])
			continue
		seen[key] = TRUE
		. += rep

/// Returns how far user stands from the nearest car of the train.
/obj/structure/trains/proc/inspect_distance(mob/user)
	. = 1000
	if (!user || !get_turf(user))
		return
	for (var/obj/structure/trains/car in train_consist_list(train_head()))
		if (car.z == user.z && !storey_out_of_reach(user, car))
			. = min(., get_dist(user, car))

/// Everything of this car that can be serviced by hand: its sections and the decks and sides of a platform car.
/obj/structure/trains/proc/service_parts()
	. = list()
	for (var/obj/structure/trains/S in service_sections())
		. += S
		var/obj/structure/trains/platform/P = S
		if (istype(P))
			. += P.deck_parts

/// Returns TRUE when user can put a hand on this car, from the ground beside it or aboard.
/obj/structure/trains/proc/service_in_reach(mob/user)
	for (var/atom/movable/part as anything in service_parts())
		if (user.Adjacent(part))
			return TRUE
	return FALSE

/obj/structure/trains/verb/inspect_train()
	set category = null
	set name = "Inspect train"
	set desc = "See every car's axles and brakes, and the engine's fire, boiler and mileage, and queue the servicing."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H))
		return
	ui_interact(H)

/datum/topic_state/train_inspect/can_use_topic(src_object, mob/user)
	var/obj/structure/trains/T = src_object
	if (!istype(T) || QDELETED(T) || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = T.inspect_distance(user)
	if (best <= TRAIN_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= TRAIN_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/obj/structure/trains/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/trains/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/datum/topic_state/train_inspect/state = new
	open_panel(user, "Inspect: train", 520, 640, train_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns the Inspect train window's sections as user sees them.
/obj/structure/trains/proc/train_sections(mob/user)
	var/mob/living/human/H = user
	var/list/cars = inspect_cars()
	var/list/wanting = list()
	var/n = 0
	for (var/obj/structure/trains/car in cars)
		n++
		if (length(car.service_needs()))
			wanting += "[car.name] [n]"
	var/list/top = list(panel_row("Serviced", wanting.len ? "No" : "Yes", wanting.len ? "warn" : "good"))
	if (wanting.len)
		top += list(panel_row("Wants work", english_list(wanting), "warn"))
	top += list(panel_row("Cars", "[cars.len]"))
	var/datum/vehicle_jobs/train/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.train == src && Q.busy()
	var/list/notes = list("Each button walks you to the car. Oil, tools, shoes and parts are taken from your hands, bags or what lies on the cars. Stop the train first.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Service everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	var/list/sections = list(panel_section("Condition", notes = notes, rows = top, buttons = buttons))
	n = 0
	for (var/obj/structure/trains/car in cars)
		n++
		var/list/rows = list()
		for (var/list/R in car.service_rows())
			var/list/b = R[4] ? list(panel_button(train_job_button(R[4]), "job", "[R[4]]:[n]")) : null
			rows += list(panel_row(R[1], R[2], R[3], b))
		sections += list(panel_section("[capitalize(car.name)] [n]", rows = rows))
	return sections

/// Returns the button text for a servicing job kind.
/proc/train_job_button(kind)
	var/list/names = list("oil" = "Oil", "bearing" = "Change bearing", "shoes" = "New shoes", "overhaul" = "Overhaul", "fire" = "Clean fire", "washout" = "Wash out")
	return names[kind] || kind

/obj/structure/trains/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || inspect_distance(H) > TRAIN_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/train/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (istype(Q))
				Q.stop("you stop working")
		if ("all")
			var/list/jobs = train_jobs(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the oil, tools and parts for."))
			else
				train_jobs_for(H).add(jobs)
		if ("job")
			var/list/job = parse_train_job(params ? params["value"] : null)
			if (job)
				train_jobs_for(H).add(list(job))
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this train, making a new one when needed.
/obj/structure/trains/proc/train_jobs_for(mob/living/human/H)
	var/datum/vehicle_jobs/train/Q = H.vehicle_jobs
	if (!istype(Q) || Q.train != src || QDELETED(Q))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs/train(H, null, src)
	return H.vehicle_jobs

/// Returns list(kind, car, null) for the window's job id text, or null when it no longer fits.
/obj/structure/trains/proc/parse_train_job(text)
	if (!istext(text) || length(text) > 24)
		return null
	var/list/parts = splittext(text, ":")
	if (parts.len != 2 || !(parts[1] in list("oil", "bearing", "shoes", "overhaul", "fire", "washout")))
		return null
	var/list/cars = inspect_cars()
	var/n = text2num(parts[2])
	if (!n || n < 1 || n > cars.len)
		return null
	return list(parts[1], cars[n], null)

/// Returns every servicing job H has what it takes for now.
/obj/structure/trains/proc/train_jobs(mob/living/human/H)
	. = list()
	var/datum/vehicle_jobs/train/probe = new(H, null, src)
	for (var/obj/structure/trains/car in inspect_cars())
		for (var/kind in car.service_needs())
			var/list/job = list(kind, car, null)
			if (!probe.missing(job))
				. += list(job)
	qdel(probe)

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs/train
	var/obj/structure/trains/train

/datum/vehicle_jobs/train/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/trains/new_train)
	..(H, null)
	train = new_train

/datum/vehicle_jobs/train/Destroy()
	train = null
	return ..()

/datum/vehicle_jobs/train/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && train && !QDELETED(train) && worker.stat == CONSCIOUS)
		if (train.inspect_distance(worker) > TRAIN_INSPECT_VIEW)
			stop("you have left the train")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (train && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(train)
	running = FALSE
	current_label = ""
	if (train && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(train)

/datum/vehicle_jobs/train/job_label(list/job)
	var/list/verbs = list("oil" = "oiling the axle boxes", "bearing" = "changing a bearing", "shoes" = "fitting brake shoes", "overhaul" = "overhauling the engine", "fire" = "cleaning the fire", "washout" = "washing out the boiler")
	var/atom/A = job[2]
	var/text = verbs[job[1]] || job[1]
	if (A)
		text += " of \the [A]"
	return text

/datum/vehicle_jobs/train/sources()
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
	if (worker.repair_goods)
		. |= worker.repair_goods // planning a repair from the stockpiles (faction_away_repairs.dm)
	if (!train)
		return
	for (var/obj/structure/trains/car in train_consist_list(train.train_head()))
		if (!isturf(car.loc))
			continue
		for (var/obj/item/I in storey_contents(car.loc, car))
			. |= I
		for (var/obj/structure/closet/C in storey_contents(car.loc, car))
			for (var/obj/item/I in C)
				. |= I

/// Returns an open vessel of axle oil the worker can reach, or null.
/datum/vehicle_jobs/train/proc/oil_vessel()
	for (var/obj/item/I in sources())
		if (train_oil_in(I))
			return I
	return null

/// Returns iron, steel or Inconel enough for an overhaul, or null.
/datum/vehicle_jobs/train/proc/overhaul_parts()
	for (var/obj/item/stack/S in sources())
		if (train_overhaul_parts(S))
			return S
	return null

/// Walks the worker to the nearest side of car. Returns TRUE when it is in reach.
/datum/vehicle_jobs/train/proc/reach_car(obj/structure/trains/car)
	if (!worker || car.service_in_reach(worker))
		return !!worker
	var/atom/movable/nearest
	for (var/atom/movable/part as anything in car.service_parts())
		if (!nearest || get_dist(worker, part) < get_dist(worker, nearest))
			nearest = part
	return reach(nearest) || car.service_in_reach(worker)

/datum/vehicle_jobs/train/missing(list/job)
	var/obj/structure/trains/car = job[2]
	if (!car || QDELETED(car) || !isturf(car.loc))
		return "the car is gone"
	if (!(job[1] in car.service_needs()))
		return "nothing to do"
	if (car.train_rolling())
		return "the train stopped"
	switch (job[1])
		if ("oil")
			if (!oil_vessel())
				return "an open vessel of oil or lard"
		if ("bearing")
			if (!find_item(null, TOOL_WRENCH))
				return "a wrench"
		if ("shoes")
			if (car.handbrake)
				return "the handbrake off"
			if (!find_item(/obj/item/train_brake_shoes))
				return "a set of brake shoes"
		if ("overhaul")
			var/obj/structure/trains/locomotive/L = car
			var/why = L.overhaul_refusal()
			if (why)
				return why
			var/obj/item/parts = overhaul_parts()
			if (!parts)
				return "10 iron or steel, or 5 Inconel"
			if (!find_item(null, TOOL_WRENCH, parts))
				return "a wrench"
		if ("fire")
			var/obj/structure/trains/locomotive/coal/C = car
			var/why = C.fire_job_refusal()
			if (why)
				return why
			if (!C.firebox_tile())
				return "a way to the firebox door"
			if (!find_item(/obj/item/train_fire_rake))
				return "a fire rake"
		if ("washout")
			var/obj/structure/trains/locomotive/coal/C = car
			var/why = C.washout_refusal()
			if (why)
				return why
	return null

/datum/vehicle_jobs/train/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	var/obj/structure/trains/car = job[2]
	if (job[1] == "fire")
		var/obj/structure/trains/locomotive/coal/C = car
		if (!reach_tile(C.firebox_tile()))
			to_chat(worker, SPAN_WARNING("You can't get to the firebox door of \the [car]."))
			return FALSE
	else if (!reach_car(car))
		to_chat(worker, SPAN_WARNING("You can't reach \the [car]."))
		return FALSE
	if (job[1] == "washout")
		var/obj/structure/trains/locomotive/coal/C = car
		return C.wash_out_by(worker)
	var/obj/item/main = null
	var/obj/item/other = null
	switch (job[1])
		if ("oil")
			main = oil_vessel()
		if ("bearing")
			main = find_item(null, TOOL_WRENCH)
		if ("shoes")
			main = find_item(/obj/item/train_brake_shoes)
		if ("overhaul")
			other = overhaul_parts()
			main = find_item(null, TOOL_WRENCH, other)
		if ("fire")
			main = find_item(/obj/item/train_fire_rake)
	if (!ready_hands(main, other))
		return FALSE
	return car.service_use(main, worker)

#undef TRAIN_INSPECT_REACH
#undef TRAIN_INSPECT_VIEW
