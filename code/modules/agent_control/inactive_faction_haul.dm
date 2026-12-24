// Hauling orders for an inactive character on Complete Work Orders. When the
// board has no paid order they can fill, they carry goods lying loose near a
// stockpile to the one its hauling order names. Setting the goods down counts
// against the order as it does for a player (faction_haul_set_down()).

#define FACTION_HAUL_RETRY (5 SECONDS)
#define FACTION_HAUL_ROUTE 600
#define FACTION_HAUL_TILE_ITEMS 5

/datum/agent_character/inactive_slot
	var/obj/item/faction_haul_item // the goods in hand or being fetched
	var/faction_haul_order
	var/list/faction_haul_path
	var/list/faction_haul_failed

/datum/agent_character/inactive_slot/proc/clear_faction_haul()
	SET_WEAK(faction_haul_item, null)
	faction_haul_order = null
	faction_haul_path = null

/// TRUE when the worker may take I from where it lies.
/datum/agent_character/inactive_slot/proc/faction_haul_loose(obj/item/I)
	if (!away_goods_loose(I) || storey_of(I) || I.z != body.z || I.nodrop || I.nodrop_special_check() || I.extraction_surface_source || I.magic_repo_id || I.woodwork_owner || away_player_near(I.loc))
		return FALSE
	for (var/mob/living/human/H in human_mob_list)
		if (H.away_worker?.haul_load == I)
			return FALSE
	return TRUE

/// The tile of stockpile row where goods go next: the emptiest safe one, or null.
/datum/agent_character/inactive_slot/proc/faction_haul_tile(list/row)
	var/mob/living/human/H = body
	var/best = FACTION_HAUL_TILE_ITEMS
	for (var/turf/T as anything in faction_stockpile_turfs(row))
		if (T.density || !persistence_character_turf_safe(T, H) || click_route_hazard_turf(T))
			continue
		var/count = 0
		for (var/obj/item/other in storey_contents_at(T, 0))
			count++
		if (count < best)
			best = count
			. = T

/// Takes the next step towards T. Returns FALSE when there is no way there.
/datum/agent_character/inactive_slot/proc/faction_haul_step(turf/T, reach)
	var/mob/living/human/H = body
	var/turf/next
	if (faction_haul_path?.len)
		next = faction_haul_path[1]
		if (get_dist(next, H) != 1 || get_dist(faction_haul_path[faction_haul_path.len], T) > reach)
			next = null
	if (!next)
		faction_haul_path = agent_route_search(H.loc, T, reach, FALSE, FACTION_HAUL_ROUTE)
		if (!faction_haul_path || faction_haul_path.len < 2)
			faction_haul_path = null
			return FALSE
		faction_haul_path.Cut(1, 2) // the tile they stand on
		next = faction_haul_path[1]
	if (!work_order_route_step(next))
		faction_haul_path = null
		return FALSE
	faction_haul_path.Cut(1, 2)
	return TRUE

/// Looks for goods an open hauling order wants. Returns TRUE when the worker set off for some.
/datum/agent_character/inactive_slot/proc/start_faction_haul(generation)
	var/mob/living/human/H = body
	clear_faction_haul()
	if (QDELETED(faction_order_board) || !H.has_empty_hand() || storey_of(H) || !map.faction_job_allowed(H.civilization, "hauling", owner))
		return FALSE
	var/best = INFINITY
	var/list/goods
	for (var/obj/item/faction_work_order/O in faction_order_board)
		var/list/row = O.haul_row(H.civilization)
		if (!row || O.remaining < 1 || row["z"] != H.z || row["storey"] || !faction_haul_tile(row))
			continue
		if (!goods)
			goods = map.faction_haul_goods(H.civilization, H.z)
		for (var/obj/item/I in goods)
			var/dist = get_dist(I, H)
			if (dist >= best || (faction_haul_failed && faction_haul_failed["\ref[I]"]) || !faction_stockpile_takes(row["kind"], I) || !faction_haul_loose(I))
				continue
			best = dist
			SET_WEAK(faction_haul_item, I)
			faction_haul_order = O.order_id
	if (!faction_haul_item)
		return FALSE
	work_order_wait(generation, 1, "Fetching goods for hauling order #[faction_haul_order].")
	return TRUE

/// Gives the goods up for this assignment.
/datum/agent_character/inactive_slot/proc/fail_faction_haul(generation, reason)
	if (faction_haul_item)
		LAZYINITLIST(faction_haul_failed)
		faction_haul_failed["\ref[faction_haul_item]"] = TRUE
	clear_faction_haul()
	work_order_wait(generation, FACTION_HAUL_RETRY, reason)

/// One step of hauling: walk, pick up, walk, set down.
/datum/agent_character/inactive_slot/proc/advance_faction_haul(generation)
	var/mob/living/human/H = body
	var/obj/item/I = faction_haul_item
	var/obj/item/faction_work_order/O = faction_order_board?.work_order_find(faction_haul_order)
	var/list/row = O?.haul_row(H.civilization)
	if (QDELETED(I) || !row || !faction_stockpile_takes(row["kind"], I))
		clear_faction_haul()
		work_order_wait(generation, 1, "The hauling order changed. Checking orders again.")
		return
	if (I.loc != H)
		if (!faction_haul_loose(I))
			fail_faction_haul(generation, "The loose goods are gone.")
			return
		if (!H.Adjacent(I))
			if (faction_haul_step(I.loc, 1))
				work_order_wait(generation, max(1, next_action - world.time), "Walking to loose goods for the [O.stockpile_name] stockpile.")
			else
				fail_faction_haul(generation, "No clear route to the loose goods.")
			return
		if (!verify_custody(generation))
			return
		if (!work_order_survival_ready() || !H.has_empty_hand() || QDELETED(I) || !H.Adjacent(I) || !faction_haul_loose(I))
			fail_faction_haul(generation, "The loose goods could not be picked up.")
			return
		var/swapped = !!H.get_active_hand()
		if (swapped)
			H.swap_hand()
		usr = H
		H.use_by_hand(I)
		if (swapped)
			H.swap_hand() // wood orders need the axe back in the active hand
		if (generation != queue_generation || !current())
			return
		faction_haul_path = null
		if (QDELETED(I) || I.loc != H || !H.item_is_in_hands(I))
			fail_faction_haul(generation, "The loose goods could not be picked up.")
			return
		work_order_wait(generation, 1, "Picked up goods for the [O.stockpile_name] stockpile.")
		return
	if (!H.item_is_in_hands(I))
		clear_faction_haul()
		work_order_wait(generation, 1, "Checking orders again.")
		return
	if (!faction_stockpile_contains(row, get_turf(H), storey_of(H)))
		var/turf/T = faction_haul_tile(row)
		if (T && faction_haul_step(T, 0))
			work_order_wait(generation, max(1, next_action - world.time), "Carrying goods to the [O.stockpile_name] stockpile.")
			return
		// Nowhere to put the goods, or no way there: set them down here.
		H.unEquip(I)
		fail_faction_haul(generation, "The [O.stockpile_name] stockpile can't be reached or is full.")
		return
	if (!verify_custody(generation))
		return
	var/name = O.stockpile_name
	if (!H.unEquip(I) || I.loc == H)
		fail_faction_haul(generation, "The goods could not be set down.")
		return
	// Another load straight away while the board still asks for one.
	if (!start_faction_haul(generation))
		work_order_wait(generation, 1, "Set goods down in the [name] stockpile.")

#undef FACTION_HAUL_RETRY
#undef FACTION_HAUL_ROUTE
#undef FACTION_HAUL_TILE_ITEMS
