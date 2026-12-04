// Exact-slot assignment and reclaim are handled by inactive_slot_jobs.dm.
// This planner can read only a board the body reaches and can turn in only
// items in that body's hands. Its observation is discarded at handback.

#define FACTION_WORK_RETRY (5 SECONDS)
#define FACTION_WORK_NODES 96
#define FACTION_WORK_VIEW 7

/datum/agent_character/inactive_slot
	var/obj/structure/noticeboard/faction_order_board
	var/list/faction_orders_seen
	var/obj/structure/wild/rock/faction_order_rock

/datum/agent_character/inactive_slot/proc/work_order_survival_ready()
	var/mob/living/human/H = body
	return H.canmove && !H.confused && !H.lying && !H.prone && !H.restrained() && !H.pulling && !H.pulledby && !H.riding && !H.driver && !agent_holds_arrow_controls(H) && H.health > H.maxHealth * 0.5 && H.nutrition > H.max_nutrition * 0.25 && H.water > H.max_water * 0.25 && !H.on_fire

/datum/agent_character/inactive_slot/proc/work_order_route_step(turf/T)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	if (!work_order_survival_ready() || !T || T.z != H.z || T.x <= 1 || T.x >= world.maxx || T.y <= 1 || T.y >= world.maxy || get_dist(T, from) != 1)
		return FALSE
	if (!persistence_character_turf_safe(T, H) || click_route_hazard_turf(T) || sea_layer_cell(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T) || (locate(/obj/structure/barbwire) in T) || !click_route_can_step(H, from, T))
		return FALSE
	try
		agent_control.agent_walk_step(controller, src, get_dir(from, T), TRUE)
	catch (var/exception/E)
		if (E.name != "agent_control_error")
			throw E
		return FALSE
	return get_turf(H) == T

/datum/agent_character/inactive_slot/proc/work_order_held(mob/living/human/H, commodity)
	var/obj/item/first = H.get_active_hand()
	var/obj/item/second = H.get_inactive_hand()
	if (faction_work_item_units(second, commodity) > faction_work_item_units(first, commodity))
		return second
	return faction_work_item_units(first, commodity) ? first : null

/datum/agent_character/inactive_slot/proc/work_order_search_valid(obj/structure/wild/rock/R, generation, turf/origin)
	return work_order_survival_ready() && gather_current(R, generation, origin)

/datum/agent_character/inactive_slot/proc/work_order_nearby_flint(mob/living/human/H)
	if (H.get_active_hand())
		return null
	var/list/best
	var/scanned = 0
	for (var/obj/structure/wild/rock/R in view(FACTION_WORK_VIEW, H))
		if (++scanned > 8)
			break
		if (!R.anchored || R.density || !isturf(R.loc) || R.invisibility > H.see_invisible || !inactive_flint_site(H, R.loc) || !R.rock_flint_stock().available())
			continue
		var/list/path = agent_route_search(H.loc, R.loc, eligible_rock(R) ? 1 : 0, FALSE, FACTION_WORK_NODES)
		if (path?.len && (!best || path.len < length(best["path"])))
			best = list("rock" = R, "path" = path)
	return best

/// Selects from a read snapshot. Feasible urgent orders win first, then
/// already held units, then travel cost. Order IDs settle remaining ties.
/datum/agent_character/inactive_slot/proc/work_order_choose(mob/living/human/H, list/orders, list/flint, datum/faction_plank_work/plank_work)
	var/list/best
	var/best_units = -1
	var/best_urgent = -1
	var/best_travel = 1e6
	for (var/list/row in orders)
		var/obj/item/I = work_order_held(H, row["item"])
		var/travel
		if (I)
			travel = 0
		else if (flint && row["item"] == "flint")
			travel = length(flint["path"])
		else if (plank_work && row["item"] == "planks")
			travel = plank_work.estimated_travel
		else
			continue
		var/units = I ? min(row["remaining"], faction_work_item_units(I, row["item"])) : 0
		var/urgent = row["urgent"] ? 1 : 0
		if (!best || urgent > best_urgent || urgent == best_urgent && (units > best_units || units == best_units && travel < best_travel))
			best = row
			best_units = units
			best_urgent = urgent
			best_travel = travel
	return best

/datum/agent_character/inactive_slot/proc/work_order_wait(generation, delay, reason)
	status = "waiting"
	detail = reason
	addtimer(CALLBACK(src, PROC_REF(work_order_cycle), generation), delay)

/datum/agent_character/inactive_slot/proc/work_order_cycle(generation)
	set waitfor = FALSE
	if (generation != queue_generation || action != "complete_work_orders" || !current())
		return
	var/mob/living/human/H = body
	if (!work_order_survival_ready())
		work_order_wait(generation, FACTION_WORK_RETRY, "Paused for health, hunger, thirst or safe movement.")
		return
	var/obj/structure/noticeboard/B = faction_order_board
	if (QDELETED(B) || B.invisibility > H.see_invisible || B.work_order_faction != H.civilization || !B.anchored || !isturf(B.loc) || B.z != H.z)
		B = null
		faction_order_board = null
		faction_orders_seen = null
		faction_order_rock = null
		faction_plank_plan = null
		for (var/obj/structure/noticeboard/candidate in view(FACTION_WORK_VIEW, H))
			if (candidate.invisibility <= H.see_invisible && candidate.work_order_faction == H.civilization && faction_work_board(H.civilization) == candidate)
				B = candidate
				faction_order_board = B
				break
	if (!B)
		work_order_wait(generation, FACTION_WORK_RETRY, "No faction work board in sight.")
		return
	var/list/orders = B.work_orders_read(H)
	if (islist(orders))
		faction_orders_seen = orders
		if (faction_plank_plan)
			var/commission_open = FALSE
			for (var/list/row in orders)
				if (row["id"] == faction_plank_plan.order_id)
					commission_open = TRUE
					break
			if (!commission_open)
				faction_plank_plan = null
	if (faction_plank_plan)
		faction_plank_plan.advance()
		return
	if (!islist(orders) && (!faction_order_rock || !faction_orders_seen?.len))
		var/list/board_path = agent_route_search(H.loc, B.loc, 1, FALSE, FACTION_WORK_NODES)
		var/moved = board_path?.len >= 2 && work_order_route_step(board_path[2])
		work_order_wait(generation, moved ? max(1, next_action - world.time) : FACTION_WORK_RETRY, moved ? "Walking to the faction work board." : "No clear route to read the work board.")
		return
	if (!faction_orders_seen.len)
		work_order_wait(generation, FACTION_WORK_RETRY, "The faction board has no open work orders.")
		return

	var/list/flint
	var/datum/faction_plank_work/plank_work
	var/checked_flint = FALSE
	var/checked_plank = FALSE
	for (var/list/row in faction_orders_seen)
		if (!checked_flint && row["item"] == "flint" && !work_order_held(H, "flint"))
			checked_flint = TRUE
			flint = work_order_nearby_flint(H)
		if (!checked_plank && islist(orders) && row["item"] == "planks" && !work_order_held(H, "planks"))
			checked_plank = TRUE
			plank_work = plan_faction_plank(B)
	var/list/selected = work_order_choose(H, faction_orders_seen, flint, plank_work)
	if (!selected)
		faction_order_rock = null
		work_order_wait(generation, FACTION_WORK_RETRY, "No feasible order. Check held goods, reachable resources, or the axe, sharpened flint and primitive mill research for making planks.")
		return
	var/obj/item/I = work_order_held(H, selected["item"])
	if (I)
		faction_order_rock = null
		if (!islist(orders))
			work_order_wait(generation, 1, "Returning with goods to recheck the order.")
			return
		if (!verify_custody(generation))
			return
		if (!work_order_survival_ready())
			work_order_wait(generation, FACTION_WORK_RETRY, "Paused for safety before turning in goods.")
			return
		var/count = B.work_orders_deliver(H, selected["id"], I)
		work_order_wait(generation, count ? 1 SECOND : FACTION_WORK_RETRY, count ? "Delivered [count] unit(s) to order #[selected["id"]]." : "Turn-in refused. Waiting for board space, funding or a refreshed order.")
		return
	if (selected["item"] == "planks")
		faction_plank_plan = plank_work
		faction_plank_plan.order_id = selected["id"]
		faction_plank_plan.advance()
		return
	var/obj/structure/wild/rock/R = flint["rock"]
	faction_order_rock = R
	if (!eligible_rock(R))
		var/list/path = flint["path"]
		var/moved = path.len >= 2 && work_order_route_step(path[2])
		if (!moved)
			faction_order_rock = null
		work_order_wait(generation, moved ? max(1, next_action - world.time) : FACTION_WORK_RETRY, moved ? "Walking to a rock for the selected order." : "No safe path to the flint.")
		return
	status = "working"
	detail = "Gathering flint for the selected work order."
	var/gathered = R.search_rock_flint(H, CALLBACK(src, PROC_REF(work_order_search_valid), R, generation, H.loc))
	if (generation != queue_generation || !current())
		return
	faction_order_rock = null
	work_order_wait(generation, gathered ? 1 : FACTION_WORK_RETRY, gathered ? "Returning with flint." : "The rock yielded no available flint.")

#undef FACTION_WORK_VIEW
#undef FACTION_WORK_NODES
#undef FACTION_WORK_RETRY
