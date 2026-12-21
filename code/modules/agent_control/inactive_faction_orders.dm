// Exact-slot assignment and reclaim are handled by inactive_slot_jobs.dm.
// This planner can read only a board the body reaches and can turn in only
// items in that body's hands. Its observation is discarded at handback.

#define FACTION_WORK_RETRY (5 SECONDS)
#define FACTION_WORK_NODES 96
#define FACTION_WORK_VIEW 7
#define FACTION_HAUL_ROUTE 160
#define FACTION_HAUL_STACK 10

/datum/agent_character/inactive_slot
	var/obj/structure/noticeboard/faction_order_board
	var/list/faction_orders_seen
	var/obj/structure/wild/rock/faction_order_rock
	var/faction_work_timer
	var/obj/item/faction_haul_item
	var/faction_haul_stockpile
	var/faction_haul_order_id

/datum/agent_character/inactive_slot/proc/work_order_survival_ready()
	var/mob/living/human/H = body
	return H.canmove && !H.confused && !H.lying && !H.prone && !H.restrained() && !H.pulling && !H.pulledby && !H.riding && !H.driver && !agent_holds_arrow_controls(H) && H.health > H.maxHealth * 0.5 && H.nutrition > H.max_nutrition * 0.25 && H.water > H.max_water * 0.25 && !H.on_fire

/datum/agent_character/inactive_slot/proc/work_order_route_step(turf/T)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	if (!work_order_survival_ready() || !T || T.z != H.z || T.x <= 1 || T.x >= world.maxx || T.y <= 1 || T.y >= world.maxy || get_dist(T, from) != 1)
		return FALSE
	if (!persistence_character_turf_safe(T, H) || click_route_hazard_turf(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T) || (locate(/obj/structure/barbwire) in T) || !click_route_can_step(H, from, T))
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
/datum/agent_character/inactive_slot/proc/work_order_choose(mob/living/human/H, list/orders, list/flint, list/wood)
	var/list/best
	var/best_units = -1
	var/best_urgent = -1
	var/best_travel = 1e6
	var/list/worker_goods = faction_work_commodities()
	for (var/list/row in orders)
		if (row["kind"] == "haul" || !(row["item"] in worker_goods))
			continue
		var/obj/item/I = work_order_held(H, row["item"])
		var/datum/faction_wood_work/plan = wood?[row["item"]]
		var/travel
		if (I)
			travel = 0
		else if (flint && row["item"] == "flint")
			travel = length(flint["path"])
		else if (plan)
			travel = plan.estimated_travel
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

/datum/agent_character/inactive_slot/proc/clear_faction_work_timer()
	if (faction_work_timer)
		deltimer(faction_work_timer)
		faction_work_timer = null

/datum/agent_character/inactive_slot/proc/clear_faction_work()
	clear_faction_work_timer()
	faction_order_board = null
	faction_orders_seen = null
	faction_order_rock = null
	faction_wood_plan = null
	clear_haul_state()

/datum/agent_character/inactive_slot/proc/clear_haul_state()
	faction_haul_item = null
	faction_haul_stockpile = null
	faction_haul_order_id = null

/// Returns a safe loose item a hauling worker may pick up for an open order.
/datum/agent_character/inactive_slot/proc/work_order_haul_candidate(obj/item/I, mob/living/human/H, datum/faction_stockpile/S)
	if (!I || QDELETED(I) || !map.faction_stockpile_loose_item(I) || I.z != H.z || I.invisibility > H.see_invisible || storey_blocks(H, I))
		return FALSE
	if (!S.takes(I))
		return FALSE
	if (get_dist(H, I) < 1)
		return FALSE
	if (I.loc == H.loc && I.density)
		return FALSE
	if (locate(/obj/structure/closet) in I.loc || locate(/obj/structure/table) in I.loc)
		return FALSE
	return TRUE

/// Returns a safe stockpile tile for setting down goods, or null.
/datum/agent_character/inactive_slot/proc/work_order_haul_drop_tile(datum/faction_stockpile/S, mob/living/human/H)
	var/best
	var/best_count
	for (var/turf/T in S.turfs())
		if (T.z != H.z || T.density || locate(/obj/structure/table) in T || locate(/obj/structure/closet) in T || persistence_character_turf_safe(T, H) || click_route_hazard_turf(T) || flood_band_at(T) >= FLOOD_BAND_WAIST || justice_exile_refusal(H, T) || (locate(/obj/structure/barbwire) in T))
			continue
		var/count = length(T.contents)
		if (count >= FACTION_HAUL_STACK)
			continue
		if (!best || count < best_count)
			best = T
			best_count = count
	return best

/// Returns the open hauling order row a worker should fill next, or null.
/datum/agent_character/inactive_slot/proc/work_order_haul_pick(mob/living/human/H, list/orders)
	var/list/best
	var/list/best_path
	for (var/list/row in orders)
		if (row["kind"] != "haul" || row["remaining"] <= 0)
			continue
		var/datum/faction_stockpile/S = map.faction_stockpile_named(H.civilization, row["stockpile"])
		if (!S)
			continue
		var/turf/drop = work_order_haul_drop_tile(S, H)
		if (!drop)
			continue
		var/list/path = agent_route_search(H.loc, drop, 0, FALSE, FACTION_HAUL_ROUTE)
		if (!path?.len)
			continue
		if (!best || path.len < best_path.len)
			best = row
			best_path = path
	return best ? list("row" = best, "path" = best_path) : null

/// Returns the nearest safe loose item a hauling worker can carry for S.
/datum/agent_character/inactive_slot/proc/work_order_haul_find_item(mob/living/human/H, datum/faction_stockpile/S)
	var/list/best
	var/list/best_path
	var/turf/own_tile
	var/obj/item/on_own_tile
	var/scanned = 0
	for (var/turf/T in view(FACTION_WORK_VIEW, H))
		if (++scanned > 64)
			break
		if (T.z != H.z || T.density || locate(/obj/structure/closet) in T)
			continue
		var/obj/item/found_here
		for (var/obj/item/I in T)
			if (!work_order_haul_candidate(I, H, S))
				continue
			found_here = I
			break
		if (!found_here)
			continue
		if (T == H.loc)
			own_tile = T
			on_own_tile = found_here
			continue
		if (get_dist(T, H.loc) == 1)
			if (!best || best_path.len > 0)
				best = found_here
				best_path = list(T)
			continue
		var/list/path = agent_route_search(H.loc, T, 1, FALSE, FACTION_HAUL_ROUTE)
		if (!path?.len)
			continue
		if (!best || path.len < best_path.len)
			best = found_here
			best_path = path
	if (on_own_tile)
		return list("item" = on_own_tile, "tile" = own_tile, "path" = list(own_tile))
	return best ? list("item" = best, "tile" = best_path[best_path.len], "path" = best_path) : null

/// Continues an already carried hauling drop, returning TRUE when it took the cycle.
/datum/agent_character/inactive_slot/proc/work_order_haul_carry(mob/living/human/H, generation, list/orders)
	var/obj/item/I = faction_haul_item
	if (!istype(I) || QDELETED(I) || I.loc != H || !H.item_is_in_hands(I))
		clear_haul_state()
		return FALSE
	var/datum/faction_stockpile/S = map.faction_stockpile_named(H.civilization, faction_haul_stockpile)
	if (!S || !S.takes(I))
		clear_haul_state()
		return FALSE
	var/obj/item/faction_work_order/O
	if (islist(orders))
		O = null
		for (var/list/row in orders)
			if (row["id"] == faction_haul_order_id && row["kind"] == "haul" && row["stockpile"] == S.name)
				O = row
				break
	if (!O && islist(orders))
		clear_haul_state()
		work_order_wait(generation, FACTION_WORK_RETRY, "The hauling order changed. Checking orders again.")
		return TRUE
	var/turf/T = get_turf(H)
	if (!T || !S.contains(T))
		var/target = work_order_haul_drop_tile(S, H)
		if (!target)
			clear_haul_state()
			work_order_wait(generation, FACTION_WORK_RETRY, "No safe place to set down goods in the stockpile.")
			return TRUE
		var/list/path = agent_route_search(H.loc, target, 0, FALSE, FACTION_HAUL_ROUTE)
		var/moved = path?.len >= 2 && work_order_route_step(path[2])
		work_order_wait(generation, moved ? max(1, next_action - world.time) : FACTION_WORK_RETRY, moved ? "Carrying goods to the [S.name] stockpile." : "No clear route to the [S.name] stockpile.")
		return TRUE
	if (!verify_custody(generation))
		return TRUE
	if (!work_order_survival_ready())
		work_order_wait(generation, FACTION_WORK_RETRY, "Paused for safety before setting down goods.")
		return TRUE
	if (I.loc != H || !H.item_is_in_hands(I) || faction_stockpile_item_blocked(I) || !H.drop_from_inventory(I, T) || I.loc != T)
		work_order_wait(generation, FACTION_WORK_RETRY, "The goods could not be set down in the stockpile.")
		return TRUE
	var/count = 0
	var/obj/structure/noticeboard/B = faction_order_board
	if (B && !QDELETED(B))
		count = B.work_orders_haul_deliver(H, I, S.name)
	clear_haul_state()
	work_order_wait(generation, count ? 1 : FACTION_WORK_RETRY, count ? "Set down [count] unit(s) in the [S.name] stockpile." : "The stockpile did not need those goods.")
	return TRUE

/// Picks a loose item and starts carrying it toward stockpile S.
/datum/agent_character/inactive_slot/proc/work_order_haul_start(mob/living/human/H, generation, list/orders, list/target_order)
	var/list/row = target_order
	var/datum/faction_stockpile/S = map.faction_stockpile_named(H.civilization, row["stockpile"])
	if (!S)
		clear_haul_state()
		work_order_wait(generation, FACTION_WORK_RETRY, "The stockpile is gone. Checking orders again.")
		return TRUE
	if (!work_order_haul_drop_tile(S, H))
		clear_haul_state()
		work_order_wait(generation, FACTION_WORK_RETRY, "The stockpile has no safe place for goods.")
		return TRUE
	var/list/found = work_order_haul_find_item(H, S)
	if (!found)
		return FALSE
	if (!H.has_empty_hand())
		work_order_wait(generation, FACTION_WORK_RETRY, "A free hand is needed to carry goods.")
		return TRUE
	var/obj/item/I = found["item"]
	var/turf/target_tile = found["tile"]
	var/distance = get_dist(H.loc, target_tile)
	if (distance > 1)
		if (distance > 2)
			var/list/path = agent_route_search(H.loc, target_tile, 1, FALSE, FACTION_HAUL_ROUTE)
			if (path?.len >= 2 && work_order_route_step(path[2]))
				work_order_wait(generation, max(1, next_action - world.time), "Walking to loose goods for the [S.name] stockpile.")
				return TRUE
			work_order_wait(generation, FACTION_WORK_RETRY, "No safe route to loose goods for the [S.name] stockpile.")
			return TRUE
	var/turf/T = get_turf(I)
	if (!T || !H.Adjacent(I) || !work_order_haul_candidate(I, H, S))
		work_order_wait(generation, FACTION_WORK_RETRY, "The loose goods cannot be picked up now.")
		return TRUE
	if (!verify_custody(generation))
		clear_haul_state()
		return TRUE
	if (!work_order_survival_ready() || !work_order_haul_candidate(I, H, S))
		clear_haul_state()
		work_order_wait(generation, FACTION_WORK_RETRY, "The loose goods cannot be picked up now.")
		return TRUE
	if (!H.put_in_hands(I) || I.loc != H || !H.item_is_in_hands(I))
		clear_haul_state()
		work_order_wait(generation, FACTION_WORK_RETRY, "The loose goods could not be picked up.")
		return TRUE
	faction_haul_item = I
	faction_haul_stockpile = S.name
	faction_haul_order_id = row["id"]
	work_order_wait(generation, 1, "Picked up goods for the [S.name] stockpile.")
	return TRUE

/datum/agent_character/inactive_slot/proc/work_order_wait(generation, delay, reason)
	if (generation != queue_generation || !still_registered())
		return
	clear_faction_work_timer()
	status = "waiting"
	detail = reason
	faction_work_timer = addtimer(CALLBACK(src, PROC_REF(work_order_cycle), generation), delay, TIMER_STOPPABLE)

/datum/agent_character/inactive_slot/proc/stow_faction_work_payment(mob/living/human/H, list/payment)
	var/obj/item/weapon/storage/backpack/pack = H.back
	if (!istype(pack) || pack.loc != H)
		return
	usr = H // Use the normal storage insertion context for the worker's own pack.
	// Coins, or a tally stick from a credit order (faction_credit.dm).
	for (var/obj/item/I in payment)
		if ((istype(I, /obj/item/stack/money) || istype(I, /obj/item/tally_stick)) && I.loc == H && H.item_is_in_hands(I) && pack.can_be_inserted(I, TRUE))
			pack.handle_item_insertion(I, TRUE)

/datum/agent_character/inactive_slot/proc/work_order_cycle(generation)
	set waitfor = FALSE
	if (generation != queue_generation || action != "complete_work_orders" || !current())
		return
	var/mob/living/human/H = body
	var/pause_reason = map.faction_labour_pause_reason(H)
	if (pause_reason)
		work_order_wait(generation, FACTION_WORK_RETRY, pause_reason)
		return
	if (!work_order_survival_ready())
		work_order_wait(generation, FACTION_WORK_RETRY, "Paused for health, hunger, thirst or safe movement.")
		return
	if (faction_haul_item && !QDELETED(faction_haul_item) && faction_haul_item.loc == H && H.item_is_in_hands(faction_haul_item))
		var/list/carry_orders = faction_order_board && !QDELETED(faction_order_board) ? faction_order_board.work_orders_read(H) : null
		if (faction_order_board && !QDELETED(faction_order_board) && work_order_haul_carry(H, generation, carry_orders))
			return
		clear_haul_state()
	else
		clear_haul_state()
	var/obj/structure/noticeboard/B = faction_order_board
	if (QDELETED(B) || B.invisibility > H.see_invisible || B.work_order_faction != H.civilization || !B.anchored || !isturf(B.loc) || B.z != H.z)
		B = null
		faction_order_board = null
		faction_orders_seen = null
		faction_order_rock = null
		faction_wood_plan = null
		for (var/obj/structure/noticeboard/candidate in view(FACTION_WORK_VIEW, H))
			if (candidate.invisibility <= H.see_invisible && candidate.work_order_faction == H.civilization && faction_work_board(H.civilization) == candidate)
				B = candidate
				faction_order_board = B
				break
	if (!B)
		work_order_wait(generation, FACTION_WORK_RETRY, "No faction work board in sight.")
		return
	map.faction_stockpiles_ensure_drawn(H.civilization)
	var/list/orders = B.work_orders_read(H)
	if (islist(orders))
		faction_orders_seen = orders
		var/paid_open = FALSE
		for (var/list/row in orders)
			if (row["kind"] != "haul")
				paid_open = TRUE
				break
		if (paid_open && !B.work_order_delivery_space())
			work_order_wait(generation, FACTION_WORK_RETRY, "The faction work board needs room for deliveries.")
			return
		if (faction_wood_plan)
			var/commission_open = FALSE
			for (var/list/row in orders)
				if (row["id"] == faction_wood_plan.order_id)
					commission_open = TRUE
					break
			if (!commission_open)
				faction_wood_plan = null
	if (faction_wood_plan)
		faction_wood_plan.advance()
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
	var/list/wood = list()
	var/checked_flint = FALSE
	for (var/list/row in faction_orders_seen)
		if (row["kind"] == "haul")
			continue
		var/commodity = row["item"]
		if (!checked_flint && commodity == "flint" && !work_order_held(H, "flint"))
			checked_flint = TRUE
			flint = work_order_nearby_flint(H)
		if (islist(orders) && (commodity in list("logs", "planks")) && !(commodity in wood) && !work_order_held(H, commodity))
			wood[commodity] = plan_faction_wood(B, commodity)
	var/list/selected = work_order_choose(H, faction_orders_seen, flint, wood)
	if (!selected)
		faction_order_rock = null
		var/list/haul = islist(orders) ? work_order_haul_pick(H, faction_orders_seen) : null
		if (haul)
			if (work_order_haul_start(H, generation, orders, haul["row"]))
				return
		work_order_wait(generation, FACTION_WORK_RETRY, "No feasible order. Check held goods, free hands, reachable resources, and tools or research.")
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
		var/list/payment = list()
		var/count = B.work_orders_deliver(H, selected["id"], I, payment)
		if (payment.len)
			stow_faction_work_payment(H, payment)
		work_order_wait(generation, count ? 1 SECOND : FACTION_WORK_RETRY, count ? "Delivered [count] unit(s) to order #[selected["id"]]." : "Turn-in refused. Waiting for board space, funding or a refreshed order.")
		return
	var/datum/faction_wood_work/plan = wood[selected["item"]]
	if (plan)
		faction_wood_plan = plan
		faction_wood_plan.order_id = selected["id"]
		if (!plan.make_plank)
			plan.log_units = selected["remaining"]
		faction_wood_plan.advance()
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

#undef FACTION_HAUL_STACK
#undef FACTION_HAUL_ROUTE
#undef FACTION_WORK_VIEW
#undef FACTION_WORK_NODES
#undef FACTION_WORK_RETRY
