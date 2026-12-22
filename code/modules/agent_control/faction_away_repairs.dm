// Mending the faction's vehicles, a job of its away workers (faction_away_work.dm).
// A vehicle the faction built for itself (faction_vehicles.dm) that stands parked
// within reach is mended when it is worn or damaged and the stockpiles hold what
// that takes. It is the work the Inspect window's "Fix and fit everything I can"
// gives a player (vehicle_inspection.dm), job by job, with the same tools, material
// and times. Workers only mend: they fit no new parts, lamps or upgrades and take
// nothing off. Who does this is the "vehicles" work detail.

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

/// TRUE when a worker may mend A: parked and empty, with nobody playing by it.
/datum/agent_character/disconnect/away/proc/repair_usable(obj/structure/vehicleparts/axis/A)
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
		var/obj/structure/vehicleparts/axis/A = row["z"] == H.z ? faction_vehicle_axis(row) : null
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
/datum/agent_character/disconnect/away/proc/plan_repair(obj/structure/vehicleparts/axis/A)
	var/mob/living/human/H = body
	var/datum/vehicle_jobs/probe = new(H, A)
	H.repair_goods = list()
	for (var/obj/item/I in stored_items())
		if (!has_failed(I) && !claimed(I))
			H.repair_goods += I
	var/best = -1
	for (var/list/job in A.all_jobs(H))
		// Their hands mend a worn wheel; swapping it for a spare is the owner's choice.
		if (job[1] == "replace_wheel")
			job[1] = "mend_wheel"
		if (!(job[1] in away_repair_kinds()) || has_failed(repair_target(A, job)))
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

/// TRUE while the vehicle can still be mended.
/datum/agent_character/disconnect/away/proc/repair_wanted()
	return repair_job && may_do("vehicles") && repair_usable(work_spot)

/// One step of a repair: the material and the tool, then the way there, then the work.
/datum/agent_character/disconnect/away/proc/work_repair()
	var/mob/living/human/H = body
	var/obj/structure/vehicleparts/axis/A = work_spot
	for (var/obj/item/I in list(stock, tool))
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
	if (QDELETED(target))
		forget_repair()
		return
	var/list/stands = H.Adjacent(target) ? null : fireside_tiles(target)
	if (length(stands))
		walk_short_route(stands, A)
	else
		mend_vehicle(A)

/// What job is done to: a frame of A, or its engine.
/datum/agent_character/disconnect/away/proc/repair_target(obj/structure/vehicleparts/axis/A, list/job)
	return job[1] == "repair_engine" ? A.engine : job[2]

/// Leaves this repair for a while and goes on to the next.
/datum/agent_character/disconnect/away/proc/forget_repair()
	note_failed(repair_target(work_spot, repair_job))
	repair_job = null
	SET_WEAK(work_spot, null)
	next_repair_look = 0

/// Does the job in the background through the vehicle's own queue. Danger moves the worker, which ends it.
/datum/agent_character/disconnect/away/proc/mend_vehicle(obj/structure/vehicleparts/axis/A)
	set waitfor = FALSE
	busy = TRUE
	var/datum/vehicle_jobs/Q
	try
		usr = body
		Q = new(body, A)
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
