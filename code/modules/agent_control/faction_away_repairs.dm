// Mending the faction's vehicles, a job of its away workers (faction_away_work.dm).
// A vehicle the faction built for itself (faction_vehicles.dm) that stands parked
// within reach is mended when it is worn or damaged and the stockpiles hold what
// that takes. It is the work the Inspect window's "Fix and fit everything I can"
// gives a player (vehicle_inspection.dm), job by job, with the same tools, material
// and times. Workers only mend: they fit no new parts, lamps or upgrades and take
// nothing off. Who does this is the "vehicles" work detail.
//
// A train is serviced car by car as its Inspect train window does (train_inspection.dm).
// A ship moored at a post gets the ship's work of her Inspect ship window
// (hull_inspection.dm): they board over her side with what the job takes, do all of it
// they have the goods for, and come ashore again. An airship isn't mended.

/// What lies in the stockpiles, only while a repair is being planned for this body (vehicle_jobs/sources()).
/mob/living/human/var/tmp/list/repair_goods

/datum/agent_character/disconnect/away
	var/list/repair_job // the job of the vehicle's queue to do next
	var/next_repair_look = 0
	var/mended = 0

/// The jobs of a vehicle's queue that mend what it has.
/proc/away_repair_kinds()
	var/static/list/kinds = list("repair_engine", "patch_tank", "mend_wheel", "mend_wall", "weld_airframe", "mend_gear", "swap_blades", "mend_canopy", "refit_canopy")
	return kinds

/// What stands for the recorded vehicle in repairs: its axis, a train's car or a ship's tiller. Null when it isn't here.
/proc/away_repair_subject(list/row)
	if (row["air"])
		return null
	if (row["train"])
		return faction_train_car(row)
	return row["ship"] ? faction_ship_tiller(row) : faction_vehicle_axis(row)

/// The job queue the Inspect window of subject gives H.
/proc/away_repair_queue(mob/living/human/H, obj/structure/subject)
	if (istype(subject, /obj/structure/trains))
		return new /datum/vehicle_jobs/train(H, null, subject)
	if (istype(subject, /obj/structure/hull_tiller))
		return new /datum/vehicle_jobs/ship(H, null, subject)
	return new /datum/vehicle_jobs(H, subject)

/// The jobs subject wants that H has the goods for, as list(kind, target, side) each.
/proc/away_repair_jobs(mob/living/human/H, obj/structure/subject)
	if (istype(subject, /obj/structure/trains))
		var/obj/structure/trains/car = subject
		return car.train_jobs(H)
	if (istype(subject, /obj/structure/hull_tiller))
		var/obj/structure/hull_tiller/T = subject
		return T.ship_jobs(H)
	var/obj/structure/vehicleparts/axis/A = subject
	. = list()
	for (var/list/job in A.all_jobs(H))
		// Their hands mend a worn wheel; swapping it for a spare is the owner's choice.
		if (job[1] == "replace_wheel")
			job[1] = "mend_wheel"
		if (job[1] in away_repair_kinds())
			. += list(job)

/// TRUE when a worker may mend A: parked and empty, with nobody playing by it.
/datum/agent_character/disconnect/away/proc/repair_usable(obj/structure/vehicleparts/axis/A)
	if (istype(A, /obj/structure/trains))
		var/obj/structure/trains/car = A
		return isturf(car.loc) && car.z == body.z && site_open(car) && !car.train_rolling()
	if (istype(A, /obj/structure/hull_tiller))
		return repair_ship_usable(A)
	if (QDELETED(A) || !A.inspect_covered() || !isturf(A.loc) || A.z != body.z || !site_open(A) || A.moving || A.driver)
		return FALSE
	if (A.engine?.on)
		return FALSE
	var/obj/structure/vehicleparts/axis/aircraft/plane = A
	return !istype(plane) || !plane.airborne()

/// Finds a vehicle of the faction to mend. Returns TRUE when site and job are set, or when something in hand goes back to a stockpile first.
/datum/agent_character/disconnect/away/proc/find_repair()
	var/mob/living/human/H = body
	for (var/list/row in map.faction_vehicles(H.civilization))
		var/obj/structure/A = row["z"] == H.z ? away_repair_subject(row) : null
		if (!A || !repair_usable(A))
			continue
		var/list/plan = plan_repair(A)
		if (!plan)
			continue
		// The job wants both hands: nothing in them but what it takes.
		if (stock && stock != plan[2] && put_away_stock())
			return TRUE
		if (tool && tool != plan[3] && put_away_tool())
			return TRUE
		repair_job = plan[1]
		SET_WEAK(stock, plan[2])
		if (!tool && plan[3])
			SET_WEAK(tool, plan[3])
			borrowed = tool.loc != H
			tool_slot = borrowed || H.item_is_in_hands(tool) ? null : H.get_inventory_slot(tool)
		SET_WEAK(work_spot, A)
		task = "repair"
		return TRUE
	return FALSE

/// list(job, material or null, tool or null) for a job on A that can be done with what the worker carries and the stockpiles hold, or null. One that needs what is in hand comes first.
/datum/agent_character/disconnect/away/proc/plan_repair(obj/structure/A)
	var/mob/living/human/H = body
	var/datum/vehicle_jobs/probe = away_repair_queue(H, A)
	H.repair_goods = list()
	for (var/obj/item/I in stored_items())
		if (!has_failed(I) && !claimed(I))
			H.repair_goods += I
	var/best = -1
	for (var/list/job in away_repair_jobs(H, A))
		if (has_failed(repair_target(A, job)))
			continue
		var/list/items = repair_items(probe, job)
		if (!items)
			continue
		var/score = (items[1] == stock) + (items[2] == tool)
		if (score > best)
			best = score
			. = list(job, items[1], items[2])
	H.repair_goods = null
	qdel(probe)

/// list(material or null, tool or null) for job, or null when something is lacking.
/datum/agent_character/disconnect/away/proc/repair_items(datum/vehicle_jobs/probe, list/job)
	if (probe.missing(job))
		return null
	if (istype(probe, /datum/vehicle_jobs/train))
		return train_repair_items(probe, job)
	if (istype(probe, /datum/vehicle_jobs/ship))
		return ship_repair_items(probe, job)
	var/obj/structure/vehicleparts/frame/F = job[2]
	switch (job[1])
		if ("repair_engine", "mend_wheel", "weld_airframe", "mend_gear")
			return list(null, probe.find_item(null, TOOL_WELDER))
		if ("mend_wall")
			if (vehicle_wall_glass(F.wall_list(job[3])))
				return list(probe.find_item(/obj/item/stack/material/glass), null)
			return list(probe.find_item(/obj/item/stack/material/steel), probe.find_item(null, TOOL_WELDER))
		if ("patch_tank")
			for (var/obj/item/stack/S in probe.sources())
				if (vehicle_tank_patch(S))
					return list(S, null)
		if ("mend_canopy", "refit_canopy")
			for (var/obj/item/stack/material/glass/G in probe.sources())
				if (G.amount >= (job[1] == "refit_canopy" ? 2 : 1))
					return list(G, null)
		if ("swap_blades")
			var/obj/structure/vehicleparts/frame/car/aircraft/blades = F
			return list(probe.spare_blades(blades.blade_kind(), blades.blade_part_condition()), probe.find_item(null, TOOL_WRENCH))
	return null

/// list(material or null, tool or null) for a job on a train.
/proc/train_repair_items(datum/vehicle_jobs/train/probe, list/job)
	switch (job[1])
		if ("oil")
			return list(probe.oil_vessel(), null)
		if ("bearing")
			return list(null, probe.find_item(null, TOOL_WRENCH))
		if ("shoes")
			return list(probe.find_item(/obj/item/train_brake_shoes), null)
		if ("overhaul")
			var/obj/item/parts = probe.overhaul_parts()
			return list(parts, probe.find_item(null, TOOL_WRENCH, parts))
		if ("fire")
			return list(null, probe.find_item(/obj/item/train_fire_rake))
	return list(null, null) // a washout takes only the hose

/// list(material or null, tool or null) for a job on a ship.
/proc/ship_repair_items(datum/vehicle_jobs/ship/probe, list/job)
	switch (job[1])
		if ("patch")
			var/obj/item/wood = probe.patch_wood()
			return list(wood, probe.find_item(null, TOOL_HAMMER, wood))
		if ("bail")
			return list(null, probe.empty_bucket())
		if ("caulk")
			var/obj/item/oakum = probe.find_item(/obj/item/stack/tarred_oakum)
			return list(oakum, probe.caulk_tool(oakum))
		if ("swab")
			return list(null, probe.swab_water())
		if ("mend_sail")
			return list(probe.mend_cloth(), null)
		if ("splice")
			return list(probe.find_item(/obj/item/stack/material/rope), null)
	return null

/// TRUE when I lies on the train or ship A, where the job itself takes it up.
/proc/away_repair_aboard(obj/structure/A, obj/item/I)
	if (!isturf(I.loc))
		return FALSE
	if (istype(A, /obj/structure/hull_tiller))
		return !!craft_at(I.loc)
	if (istype(A, /obj/structure/trains))
		var/obj/structure/trains/train = A
		for (var/obj/structure/trains/car in train_consist_list(train.train_head()))
			if (car.loc == I.loc)
				return TRUE
	return FALSE

/// TRUE while the vehicle can still be mended.
/datum/agent_character/disconnect/away/proc/repair_wanted()
	return repair_job && may_do("vehicles") && repair_usable(work_spot)

/// One step of a repair: the material and the tool, then the way there, then the work.
/datum/agent_character/disconnect/away/proc/work_repair()
	var/mob/living/human/H = body
	var/obj/structure/A = work_spot
	for (var/obj/item/I in list(stock, tool))
		if (away_repair_aboard(A, I))
			continue
		if (QDELETED(I) || has_failed(I) || (isturf(I.loc) && !away_goods_loose(I)))
			forget_repair()
			return
		if (!isturf(I.loc))
			continue
		if (hand_free())
			fetch(I)
		else
			// Something else is in the way: it goes back to the stockpiles.
			for (var/obj/item/held in list(H.get_active_hand(), H.get_inactive_hand()))
				if (held != stock && held != tool && stash(held))
					return
			forget_repair()
		return
	var/atom/target = repair_target(A, repair_job)
	if (QDELETED(target) || has_failed(target))
		forget_repair()
		return
	var/obj/structure/hull_tiller/ship = A
	if (istype(ship) && craft_at(H.loc) != ship.craft)
		if (!ship_cross_side(ship))
			forget_repair()
		return
	var/list/stands = repair_stands(A, target)
	if (length(stands))
		walk_short_route(stands, target)
	else
		mend_vehicle(A)

/// The tiles to do the present job on target from, or null when they stand where it can be done.
/datum/agent_character/disconnect/away/proc/repair_stands(obj/structure/A, atom/target)
	var/mob/living/human/H = body
	var/turf/spot
	if (istype(A, /obj/structure/hull_tiller))
		var/obj/structure/hull_tiller/T = A
		if (repair_job[1] == "patch")
			var/datum/vehicle_jobs/ship/Q = away_repair_queue(H, A)
			spot = Q.deck_beside(target)
			qdel(Q)
		else if (repair_job[1] in list("bail", "caulk", "swab"))
			spot = get_turf(T.hull_plank(repair_job[1] == "bail", H))
	else if (repair_job[1] == "fire")
		var/obj/structure/trains/locomotive/L = target
		spot = L.firebox_tile()
	else if (istype(A, /obj/structure/trains))
		var/obj/structure/trains/car = target
		return car.service_in_reach(H) ? null : train_stands(car)
	if (spot)
		return stands_on(spot) ? null : list(spot)
	return H.Adjacent(target) ? null : fireside_tiles(target)

/// Up to four tiles on the ground beside car to service it from, nearest first.
/datum/agent_character/disconnect/away/proc/train_stands(obj/structure/trains/car)
	var/list/tiles = list()
	. = tiles
	var/list/on_it = list()
	for (var/atom/movable/part as anything in car.service_parts())
		on_it[get_turf(part)] = TRUE
	for (var/turf/T in on_it)
		for (var/d in cardinal)
			var/turf/beside = get_step(T, d)
			if (!beside || on_it[beside] || (beside in tiles) || !route_step_safe(beside) || (locate(/obj/structure/rails) in storey_contents_at(beside, 0)))
				continue
			var/at = 1
			for (var/turf/other in tiles)
				if (get_dist(body, other) <= get_dist(body, beside))
					at++
			tiles.Insert(at, beside)
			if (tiles.len > 4)
				tiles.Cut(5)

/// What job is done to: a part of A, its engine, or A itself for work on the whole ship.
/datum/agent_character/disconnect/away/proc/repair_target(obj/structure/A, list/job)
	if (job[1] == "repair_engine")
		var/obj/structure/vehicleparts/axis/vehicle = A
		return vehicle.engine
	return job[2] || A

/// Leaves this repair for a while and goes on to the next.
/datum/agent_character/disconnect/away/proc/forget_repair()
	note_failed(repair_target(work_spot, repair_job))
	repair_job = null
	SET_WEAK(work_spot, null)
	next_repair_look = 0

/// Does the job in the background through the vehicle's own queue. Danger moves the worker, which ends it.
/datum/agent_character/disconnect/away/proc/mend_vehicle(obj/structure/A)
	set waitfor = FALSE
	busy = TRUE
	var/datum/vehicle_jobs/Q
	try
		usr = body
		Q = away_repair_queue(body, A)
		var/done = Q.do_job(repair_job)
		if (still_registered() && !QDELETED(A) && repair_job)
			if (done)
				mended++
				repair_job = null
				SET_WEAK(work_spot, null)
				next_repair_look = 0
			else
				forget_repair()
	catch (var/exception/E)
		busy = FALSE
		throw E
	qdel(Q)
	busy = FALSE

// --- Aboard a moored ship ----------------------------------------------------------------------

/// The tiller of the faction's moored ship that H stands on with no trip to make, or null.
/proc/away_moored_aboard(mob/living/human/H)
	var/datum/craft/C = isturf(H.loc) && !H.buckled && !length(H.away_errand) ? craft_at(H.loc) : null
	var/obj/structure/berth/quay/Q = C?.berth
	return istype(Q) ? away_moored_ship(Q, H.civilization) : null

/// TRUE when a worker may work on the ship at T: moored at a post, with a way aboard and nobody's trip.
/datum/agent_character/disconnect/away/proc/repair_ship_usable(obj/structure/hull_tiller/T)
	var/datum/craft/C = isturf(T.loc) && T.z == body.z ? T.craft : null
	return C?.ledger && ship_moored(C) && site_open(T) && !C.ledger.under_way() && !ship_on_trip(T) && length(ship_ways(T))

/// Aboard the moored ship at T: goes on with the work there while they have what it takes, then ashore.
/datum/agent_character/disconnect/away/proc/work_aboard(obj/structure/hull_tiller/T)
	if (!day_over())
		if (work_spot == T && task == "repair" && repair_wanted())
			work_repair()
			return
		var/list/plan = may_do("vehicles") && repair_usable(T) ? plan_repair(T) : null
		if (plan && repair_in_reach(T, plan[2], stock) && repair_in_reach(T, plan[3], tool))
			repair_job = plan[1]
			SET_WEAK(work_spot, T)
			task = "repair"
			return
	repair_job = null
	SET_WEAK(work_spot, null)
	ship_cross_side(T)

/// TRUE when I, which a job on the ship at T takes, is the one held or lies on her.
/datum/agent_character/disconnect/away/proc/repair_in_reach(obj/structure/hull_tiller/T, obj/item/I, obj/item/held)
	return !I || I == held || away_repair_aboard(T, I)
