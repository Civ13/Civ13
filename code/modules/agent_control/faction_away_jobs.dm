// The jobs of an away worker (faction_away_work.dm) besides hauling: farming in
// the faction's marked fields and felling in its marked woodlots. Building is in
// faction_away_building.dm. Who does which
// is set in faction_work_details.dm.
//
// A worker reaps ripe crops, clears dead ones and sows bare ploughed plots with
// seeds from the field or a stockpile: the crop that stood there last when there
// is seed for it, and only what grows in the present season. They use a tool they
// carry, or borrow one from a stockpile and put it back. They never plough,
// water, or touch a plant or tree outside the marked places.

#define AWAY_LOOK_TIME (15 SECONDS)

/datum/agent_character/disconnect/away
	var/obj/item/tool
	var/tool_slot // where their own tool goes back
	var/borrowed = FALSE // the tool is from a stockpile
	var/obj/item/stack/farming/seeds/seeds // seed in hand or being fetched, for sowing
	var/atom/work_spot // the plant, plot or tree to work on
	var/task // "reap", "sow", "fell", "build", "finish", "vehicle", "trip", "order", "propose", "feed", "stoke" or "water"
	var/list/site_row
	var/busy = FALSE // felling or building
	var/stashing = FALSE // the load is a tool, seed or leftover being put back
	var/next_field_look = 0
	var/next_tree_look = 0
	var/reaped = 0
	var/sown = 0
	var/felled = 0

/datum/agent_character/disconnect/away/proc/may_do(job)
	var/mob/living/human/H = body
	return map.faction_job_allowed(H.civilization, job, owner)

/// TRUE for a blade that reaps a crop (plant/attackby()).
/proc/away_reaping_tool(obj/item/I)
	return is_tool(I, TOOL_HATCHET) || is_tool(I, TOOL_KNIFE) || istype(I, /obj/item/weapon/material/scythe)

/datum/agent_character/disconnect/away/proc/tool_fits(obj/item/I, what)
	return what == "fell" ? tree_chopping_tool(I) : away_reaping_tool(I)

/// A tool for what: held, worn or in a pocket, else the nearest in a stockpile.
/datum/agent_character/disconnect/away/proc/find_tool(what)
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand(), H.l_store, H.r_store) + H.get_equipped_items())
		if (I.loc == H && tool_fits(I, what) && !has_failed(I))
			return I
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		if (tool_fits(I, what) && !has_failed(I) && !claimed(I) && away_dist(I, H) < best)
			best = away_dist(I, H)
			. = I

/// Everything lying free in the faction's stockpiles within reach, on any storey.
/datum/agent_character/disconnect/away/proc/stored_items()
	var/mob/living/human/H = body
	. = list()
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] != H.z || (row["kind"] in faction_work_area_kinds()))
			continue
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			if (!within_leash(T))
				continue
			for (var/obj/item/I in storey_contents_at(T, row["storey"]))
				if (away_goods_loose(I))
					. += I

/// Gets the tool for the task into the active hand. Returns TRUE when it is there.
/datum/agent_character/disconnect/away/proc/ready_tool()
	var/mob/living/human/H = body
	if (tool && (QDELETED(tool) || (tool.loc != H && !away_goods_loose(tool)) || has_failed(tool)))
		SET_WEAK(tool, null)
	if (tool && !tool_fits(tool, task))
		put_away_tool()
		if (haul_load)
			return FALSE
	if (!tool)
		SET_WEAK(tool, find_tool(task))
		if (!tool)
			drop_site()
			return FALSE
		borrowed = tool.loc != H
		tool_slot = borrowed || H.item_is_in_hands(tool) ? null : H.get_inventory_slot(tool)
	if (tool.loc != H)
		if (!hand_free())
			drop_site()
			return FALSE
		return fetch(tool)
	if (bring_to_hand(tool))
		return TRUE
	note_failed(tool)
	return FALSE

/datum/agent_character/disconnect/away/proc/drop_site()
	note_failed(work_spot)
	SET_WEAK(work_spot, null)
	site_row = null

/// Makes I, in hand, the load to put back in a stockpile. With no place for it, it is set down here.
/datum/agent_character/disconnect/away/proc/stash(obj/item/I)
	var/mob/living/human/H = body
	if (QDELETED(I) || I.loc != H)
		return FALSE
	// A bucket or a spare part is of no stockpile kind: it goes back to the nearest.
	store = store_for(I) || any_store_for(I)
	if (!store)
		note_failed(I)
		H.unEquip(I)
		return FALSE
	SET_WEAK(haul_load, I)
	stashing = TRUE
	return TRUE

/// Puts the tool back: their own where they wore it, a borrowed one in a stockpile. Returns TRUE when it became the load.
/datum/agent_character/disconnect/away/proc/put_away_tool()
	var/mob/living/human/H = body
	var/obj/item/I = tool
	SET_WEAK(tool, null)
	if (QDELETED(I) || I.loc != H || !H.item_is_in_hands(I))
		return FALSE
	if (borrowed)
		return stash(I)
	if (tool_slot)
		H.equip_to_slot_if_possible(I, tool_slot, FALSE, TRUE)
	return FALSE

/// Puts seed, then the tool, away. Returns TRUE while there is something to carry back.
/datum/agent_character/disconnect/away/proc/put_away()
	var/obj/item/S = seeds
	SET_WEAK(seeds, null)
	if (S && stash(S))
		return TRUE
	S = pet_food
	SET_WEAK(pet_food, null)
	return (S && stash(S)) || put_away_chore() || put_away_stock() || put_away_tool() || put_away_key()

// --- Finding work ---------------------------------------------------------------------

/// The faction's marked places of kind on the worker's ground.
/datum/agent_character/disconnect/away/proc/work_areas(kind)
	var/mob/living/human/H = body
	. = list()
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["kind"] == kind && !row["storey"] && row["z"] == H.z)
			. += list(row)

/// TRUE when a worker may work on A now.
/datum/agent_character/disconnect/away/proc/site_open(atom/A)
	return !has_failed(A) && within_leash(A) && !claimed(A) && !away_player_near(get_turf(A))

/// What to do with the plot T: "reap", "sow" or null.
/proc/away_plot_task(turf/T)
	var/obj/structure/farming/plant/P = storey_locate_at(/obj/structure/farming/plant, T)
	if (P)
		if (P.vstatic || P.wild || istype(P, /obj/structure/farming/plant/tree))
			return null
		return P.stage >= P.readyStageMin ? "reap" : null
	return istype(T, /turf/floor/dirt/ploughed) && T.is_plowed ? "sow" : null

/// Finds the nearest plot to reap or sow. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_field_work()
	var/mob/living/human/H = body
	SET_WEAK(work_spot, null)
	var/best = INFINITY
	var/atom/found
	var/blade
	for (var/list/row in work_areas("field"))
		var/seed // looked for once a field
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			var/what = away_plot_task(T)
			var/dist = get_dist(T, H)
			// Ripe crops come before bare plots.
			if (what == "sow")
				dist += 1000
			if (!what || dist >= best)
				continue
			var/atom/A = what == "reap" ? storey_locate_at(/obj/structure/farming/plant, T) : T
			if (!site_open(A) || !route_step_safe(T))
				continue
			if (what == "reap")
				if (isnull(blade))
					blade = find_tool("reap") || FALSE
				if (!blade)
					continue
			else
				if (isnull(seed))
					seed = find_seeds(row) || FALSE
				if (!seed)
					continue
			best = dist
			found = A
			site_row = row
			task = what
	SET_WEAK(work_spot, found)
	return !!work_spot

/// Seed to sow in the field row: what is in hand, else what lies in the field or a stockpile, the last crop's first.
/datum/agent_character/disconnect/away/proc/find_seeds(list/row)
	var/mob/living/human/H = body
	var/area/A = get_area(locate(row["x1"], row["y1"], row["z"]))
	if (seeds && seeds.loc == H && away_seed_grows(seeds, A))
		return seeds
	var/list/found = stored_items()
	for (var/turf/T as anything in faction_stockpile_turfs(row))
		for (var/obj/item/stack/farming/seeds/S in storey_contents_at(T, 0))
			if (away_goods_loose(S))
				found += S
	var/best = INFINITY
	for (var/obj/item/stack/farming/seeds/S in found)
		var/dist = away_dist(S, H) + (S.plant == row["crop"] ? 0 : 1000)
		if (dist < best && !has_failed(S) && !claimed(S) && away_seed_grows(S, A))
			best = dist
			. = S

/// TRUE when S is a field crop that grows in A in the present season.
/proc/away_seed_grows(obj/item/stack/farming/seeds/S, area/A)
	if (!A || istype(S, /obj/item/stack/farming/seeds/tree))
		return FALSE
	var/path = text2path("/obj/structure/farming/plant/[S.plant]")
	for (var/list/entry in farmers_almanac_seeds())
		if (entry["plant"] == path)
			return !farmers_almanac_climate_matters() || farmers_almanac_grows(entry, A.climate, season, A.location == AREA_INSIDE)
	return FALSE

/// Finds the nearest tree to fell. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_tree()
	var/mob/living/human/H = body
	SET_WEAK(work_spot, null)
	var/best = INFINITY
	var/obj/structure/wild/tree/live_tree/found
	for (var/list/row in work_areas("woodlot"))
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			var/obj/structure/wild/tree/live_tree/tree = storey_locate_at(/obj/structure/wild/tree/live_tree, T)
			var/dist = get_dist(T, H)
			if (!tree || dist >= best || tree.stored_unit || tree.health <= 0 || !site_open(tree) || !length(fireside_tiles(tree)))
				continue
			best = dist
			found = tree
			site_row = row
	if (!found)
		return FALSE
	SET_WEAK(work_spot, found)
	task = "fell"
	if (!find_tool("fell"))
		SET_WEAK(work_spot, null)
	return !!work_spot

// --- Doing it -----------------------------------------------------------------------------

/// TRUE while the chosen site still wants the chosen task.
/datum/agent_character/disconnect/away/proc/site_wanted()
	if (task == "build" || task == "finish")
		return building_wanted()
	if (task == "vehicle")
		return vehicle_wanted()
	if (task == "trip")
		return trip_wanted()
	if (task == "repair")
		return repair_wanted()
	if (task == "order" || task == "propose")
		return order_wanted()
	if (task == "feed")
		return cat_open(work_spot) && may_do("animals")
	if (task == "stoke" || task == "water")
		return chore_wanted()
	if (QDELETED(work_spot) || !site_open(work_spot) || !may_do(task == "fell" ? "woodcutting" : "farming"))
		return FALSE
	if (task == "fell")
		var/obj/structure/wild/tree/live_tree/tree = work_spot
		return istype(tree) && tree.health > 0 && !tree.stored_unit
	return away_plot_task(get_turf(work_spot)) == task

/// One step of the work at the site.
/datum/agent_character/disconnect/away/proc/work_site()
	var/mob/living/human/H = body
	if (task == "build" || task == "finish")
		work_building()
		return
	if (task == "vehicle")
		work_vehicle()
		return
	if (task == "trip")
		work_trip()
		return
	if (task == "repair")
		work_repair()
		return
	if (task == "order" || task == "propose")
		work_order()
		return
	if (task == "feed")
		work_feed()
		return
	if (task == "stoke" || task == "water")
		work_chore()
		return
	if (task == "sow")
		if (!seeds || QDELETED(seeds) || has_failed(seeds) || (seeds.loc != H && !away_goods_loose(seeds)))
			SET_WEAK(seeds, find_seeds(site_row))
		if (!seeds)
			drop_site()
			return
		if (seeds.loc != H)
			// The tool may be in one hand; anything else in the way ends it.
			if (hand_free())
				fetch(seeds)
			else if (!put_away_tool())
				drop_site()
			return
	else if (!ready_tool())
		return
	var/turf/T = get_turf(work_spot)
	if (get_dist(H, T) > 1 || storey_of(H) || !work_spot.Adjacent(H))
		walk_short_route(task == "fell" ? fireside_tiles(work_spot) : T, work_spot)
		return
	switch (task)
		if ("reap")
			var/obj/structure/farming/plant/P = work_spot
			var/ripe = P.readyHarvest()
			site_row["crop"] = P.plant
			H.use_by_hand(P, tool)
			if (!QDELETED(P))
				drop_site()
				return
			if (ripe)
				reaped++
		if ("sow")
			if (!bring_to_hand(seeds))
				note_failed(seeds)
				return
			T.attackby(seeds, H)
			if (!storey_locate_at(/obj/structure/farming/plant, T))
				drop_site()
				return
			sown++
			if (QDELETED(seeds))
				SET_WEAK(seeds, null)
		if ("fell")
			fell(work_spot)
			return
	SET_WEAK(work_spot, null)

/// Chops the tree down in the background. Danger moves the worker, which ends the chop.
/datum/agent_character/disconnect/away/proc/fell(obj/structure/wild/tree/live_tree/tree)
	set waitfor = FALSE
	busy = TRUE
	try
		if (!tree.chop_with_tool(tool, body, CALLBACK(src, PROC_REF(commit_felling), tree)))
			note_failed(tree)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE
	SET_WEAK(work_spot, null)

/// The last check before the tree falls: still at work, with nobody back in the body.
/datum/agent_character/disconnect/away/proc/commit_felling(obj/structure/wild/tree/live_tree/tree)
	if (!can_drive(controller) || QDELETED(tree) || tree.stored_unit)
		return FALSE
	tree.finish_felling()
	felled++
	return TRUE

/// Hungry cats, then farming, then a truck when one is needed, then orders with no place, then hauling, then building, then felling, each if this member does it. Returns TRUE when site or load is set.
/datum/agent_character/disconnect/away/proc/choose_work()
	if (work_spot && !site_wanted())
		SET_WEAK(work_spot, null)
	if (work_spot && task != "fell")
		return TRUE
	if (world.time >= next_pet_look && may_do("animals"))
		var/atom/tree = work_spot
		if (find_hungry_cat())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_pet_look = world.time + away_cat_look_time()
	if (world.time >= next_field_look && may_do("farming"))
		var/atom/tree = work_spot
		if (find_field_work())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_field_look = world.time + AWAY_LOOK_TIME
	// A worn vehicle is mended before it is driven again.
	if (!haul_load && world.time >= next_repair_look && may_do("vehicles"))
		var/atom/tree = work_spot
		if (find_repair())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_repair_look = world.time + AWAY_LOOK_TIME
	// Goods far off are fetched with the faction's truck when it has one.
	if (!haul_load && world.time >= next_trip_look && may_do("vehicles") && may_do("hauling"))
		var/atom/tree = work_spot
		if (find_trip())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_trip_look = world.time + AWAY_LOOK_TIME
	// A truck is wanted only when there is more to carry than hands can.
	if (!haul_load && world.time >= next_works_look && may_do("vehicles"))
		var/atom/tree = work_spot
		if (find_vehicle_work())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_works_look = world.time + AWAY_LOOK_TIME
	// An order with no place gets one, and its building goes on with the others.
	if (!haul_load && world.time >= next_order_look && may_do("building"))
		var/atom/tree = work_spot
		if (find_order())
			return TRUE
		SET_WEAK(work_spot, tree)
	if (haul_load || (may_do("hauling") && find_job()))
		return TRUE
	if (!haul_load && world.time >= next_chore_look && may_do("hauling"))
		var/atom/tree = work_spot
		if (find_chore())
			return TRUE
		SET_WEAK(work_spot, tree)
		next_chore_look = world.time + AWAY_LOOK_TIME
	if (!work_spot && world.time >= next_build_look && may_do("building") && !find_building())
		next_build_look = world.time + AWAY_LOOK_TIME
	if (!work_spot && world.time >= next_tree_look && may_do("woodcutting") && !find_tree())
		next_tree_look = world.time + AWAY_LOOK_TIME
	return !!work_spot

/// What was done, for the returning player.
/datum/agent_character/disconnect/away/proc/done_text()
	var/list/parts = list()
	if (carried)
		parts += "carried [carried] load\s of goods to the stockpiles"
	if (stoked)
		parts += "stoked [stoked] fire\s"
	if (water_drawn)
		parts += "drew [water_drawn] vessel\s of water"
	if (reaped)
		parts += "reaped [reaped] crop\s"
	if (sown)
		parts += "sowed [sown] plot\s"
	if (cats_fed)
		parts += "fed the cats [cats_fed] time\s"
	if (sites_pegged)
		parts += "pegged out [sites_pegged] building\s"
	if (works_built)
		parts += "built [works_built] workshop\s"
	if (built)
		parts += "built [built] part\s of what was pegged out"
	if (vehicles_built)
		parts += "built [vehicles_built] vehicle\s at the workshop"
	if (mended)
		parts += "made [mended] repair\s to the faction's vehicles"
	if (trips)
		parts += "made [trips] trip\s with a truck"
	if (felled)
		parts += "felled [felled] tree\s"
	return parts.len ? "You [english_list(parts)]." : "You had not finished anything yet."

#undef AWAY_LOOK_TIME
