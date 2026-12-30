// Settlement chores, multi-storey warmth and defensive threat reactions for
// away workers (faction_away_work.dm).
//
// While hauling is allowed on their work details, an away worker keeps lit
// braziers and fireplaces near the faction's stockpiles fed with small batches
// of stored fuel before they burn out, and fills empty open buckets and drink
// vessels from clean wells or water barrels nearby.
//
// Against danger they still never strike anyone: a worker carrying a tool or
// weapon shoos small wild pests away, and against larger beasts or assaulting
// raiders calls out to nearby guards and retreats indoors behind a shut door.

#define AWAY_STOKE_BRAZIER_LOW 240
#define AWAY_STOKE_HEARTH_LOW 4
#define AWAY_STOKE_BATCH 2
#define AWAY_CHORE_SIGHT 10
#define AWAY_CHORE_NEAR 27
#define AWAY_THREAT_RANGE 7
#define AWAY_ALARM_COOLDOWN (20 SECONDS)
#define AWAY_PEST_MAX_HP 35

/datum/agent_character/disconnect/proc/active_threat()
	return threat_animal()

/datum/agent_character/disconnect/away
	var/obj/item/chore_item
	var/next_chore_look = 0
	var/next_alarm_at = 0
	var/stoked = 0
	var/water_drawn = 0

/datum/agent_character/disconnect/away/active_threat()
	return away_threat()

// --- Multi-storey warmth ---------------------------------------------------------

/datum/agent_character/disconnect/away/visible_heat_source()
	. = ..()
	if (.)
		return
	var/mob/living/human/H = body
	var/best = INFINITY
	for (var/obj/structure/S in range(AWAY_CHORE_SIGHT, H))
		if (!disconnect_heat_lit(S) || has_failed(S) || !within_leash(S))
			continue
		var/dist = away_dist(S, H)
		if (dist < best && length(fireside_tiles(S)))
			best = dist
			. = S

// --- Smart threat detection, alarms and indoor shelter ---------------------------

/// Finds an immediate threat to the away worker: hunting animals, zombies or assaulting raiders.
/datum/agent_character/disconnect/away/proc/away_threat()
	var/mob/living/human/H = body
	. = threat_animal()
	if (.)
		return
	var/best = INFINITY
	for (var/mob/living/simple_animal/hostile/A in view(AWAY_THREAT_RANGE, H))
		if (A.stat != CONSCIOUS || A.client)
			continue
		var/dist = get_dist(A, H)
		if (!same_storey(A, H) && dist > 2)
			continue
		var/hostile_raider = FALSE
		if (istype(A, /mob/living/simple_animal/hostile/human/nomad_raider))
			var/mob/living/simple_animal/hostile/human/nomad_raider/NR = A
			hostile_raider = NR.party && NR.party.hostile
		else if (istype(A, /mob/living/simple_animal/hostile/human/zombie))
			hostile_raider = dist <= 6
		if (A.target_mob != H && !hostile_raider)
			continue
		if (dist < best)
			best = dist
			. = A

/// TRUE when the worker carries or wears a tool or weapon imposing enough to shoo small pests.
/datum/agent_character/disconnect/away/proc/away_holds_deterrent()
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand(), H.l_store, H.r_store) + H.get_equipped_items())
		if (!I || I.loc != H)
			continue
		if (I.force >= 8 || is_tool(I, TOOL_HATCHET) || is_tool(I, TOOL_KNIFE) || is_tool(I, TOOL_SHOVEL) || is_tool(I, TOOL_HAMMER) || tree_chopping_tool(I))
			return TRUE
	return FALSE

/// Shoos a small wild pest away without striking it when the worker holds a tool.
/datum/agent_character/disconnect/away/proc/scare_small_pest(mob/living/simple_animal/A)
	var/mob/living/human/H = body
	if (!istype(A) || istype(A, /mob/living/simple_animal/hostile/human))
		return FALSE
	if (A.mob_size > MOB_SMALL || A.maxHealth > AWAY_PEST_MAX_HP || !away_holds_deterrent())
		return FALSE
	if (world.time >= next_alarm_at)
		next_alarm_at = world.time + AWAY_ALARM_COOLDOWN
		H.say("Shoo! Get back!")
	A.animal_flee_attacker(H)
	if (get_dist(H, A) <= 1)
		flee_from(A)
	return TRUE

/// Shouts an audible warning and points nearby allied guards or watchmen at threat.
/datum/agent_character/disconnect/away/proc/alert_nearby_guards(mob/living/simple_animal/threat)
	var/mob/living/human/H = body
	if (world.time >= next_alarm_at)
		next_alarm_at = world.time + AWAY_ALARM_COOLDOWN
		H.say(istype(threat, /mob/living/simple_animal/hostile/human) ? "Raiders at the settlement!" : "Wild beast near the settlement!")
	for (var/mob/living/simple_animal/hostile/human/G in range(AWAY_CHORE_SIGHT, H))
		if (G == threat || G.stat != CONSCIOUS || G.client || G.target_mob)
			continue
		if ((H.civilization && H.civilization != "none" && G.faction == H.civilization) || G.name == "hired watchman" || G.name == "caravan guard")
			G.npc_set_combat_target(threat)

/// TRUE when T on storey lies indoors, under a built roof or down in a cellar.
/proc/away_tile_sheltered(turf/T, storey = 0)
	if (!T)
		return FALSE
	if (storey < 0 || (locate(/obj/roof) in T))
		return TRUE
	var/area/A = get_area(T)
	return A && A.location == AREA_INSIDE

/// TRUE when an unlocked passable door lies near T on storey so the worker can shut it behind them.
/datum/agent_character/disconnect/away/proc/away_room_has_door(turf/T, storey = 0)
	for (var/turf/N in range(4, T))
		var/obj/structure/simple_door/D = storey_locate_at(/obj/structure/simple_door, N, storey)
		if (D && !D.door_lock?.blocks() && D.door_route_passable(body))
			return TRUE
	return FALSE

/// Nearby indoor tiles behind an unlocked door that put more ground between the worker and threat.
/datum/agent_character/disconnect/away/proc/shelter_tiles(mob/living/simple_animal/threat)
	var/mob/living/human/H = body
	var/storey = storey_of(H)
	var/now_dist = get_dist(H, threat)
	var/list/tiles = list()
	for (var/turf/T in range(AWAY_CHORE_SIGHT, H))
		if (!away_tile_sheltered(T, storey) || !route_step_safe(T, storey) || (!storey && route_wades(T)))
			continue
		if (get_dist(T, threat) < max(3, now_dist + 1) || !away_room_has_door(T, storey))
			continue
		var/at = tiles.len + 1
		for (var/i in 1 to tiles.len)
			if (get_dist(tiles[i], H) > get_dist(T, H))
				at = i
				break
		tiles.Insert(at, T)
	if (tiles.len > 4)
		tiles.Cut(5)
	return tiles

/// Steps clear of adjacent attacks, or routes indoors to a sheltered bed or room behind a closed door.
/datum/agent_character/disconnect/away/proc/retreat_to_shelter(mob/living/simple_animal/threat)
	var/mob/living/human/H = body
	if (get_dist(H, threat) <= 1)
		return flee_from(threat)
	if (away_tile_sheltered(get_turf(H), storey_of(H)) && !same_storey(H, threat))
		return TRUE
	if (bed_usable() && !has_failed(bed) && get_dist(H, bed) <= AWAY_CHORE_NEAR && away_tile_sheltered(get_turf(bed), storey_of(bed)) && get_dist(bed, threat) > get_dist(H, threat))
		walk_short_route(get_turf(bed), bed, bed)
		return TRUE
	if (!away_tile_sheltered(get_turf(H), storey_of(H)))
		var/list/shelters = shelter_tiles(threat)
		if (shelters.len && !has_failed(shelters[1]))
			walk_short_route(shelters, shelters[1], null, storey_of(H))
			return TRUE
	return flee_from(threat)

/// Reacts to threat: shoos small pests, or alerts guards and retreats indoors.
/datum/agent_character/disconnect/away/proc/handle_away_threat(mob/living/simple_animal/threat)
	if (scare_small_pest(threat))
		return TRUE
	alert_nearby_guards(threat)
	return retreat_to_shelter(threat)

// --- Settlement chores: stoking lit fires and drawing clean water ----------------

/datum/agent_character/disconnect/away/proc/put_away_chore()
	var/obj/item/I = chore_item
	SET_WEAK(chore_item, null)
	if (!I || QDELETED(I) || I.loc != body)
		return FALSE
	return stash(I)

/// TRUE when A stands within sight of one of the faction's stockpiles on this level.
/datum/agent_character/disconnect/away/proc/near_faction_stockpile(atom/A)
	var/mob/living/human/H = body
	var/turf/at = get_turf(A)
	if (!at || at.z != H.z)
		return FALSE
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] != at.z || (row["kind"] in faction_work_area_kinds()))
			continue
		var/turf/middle = locate(round((row["x1"] + row["x2"]) / 2), round((row["y1"] + row["y2"]) / 2), at.z)
		if (middle && get_dist(at, middle) <= AWAY_CHORE_SIGHT)
			return TRUE
	return FALSE

/// Solid fuel rate table for a settlement fire, or null when away workers leave it alone.
/proc/away_chore_fuel_rates(obj/structure/S)
	if (istype(S, /obj/structure/brazier))
		return brazier_fuel_rates
	if (istype(S, /obj/structure/oven/fireplace) && !istype(S, /obj/structure/oven/fireplace/practice))
		return hearth_fuel_rates
	return null

/// TRUE when S is an anchored lit brazier or fireplace running low on fuel.
/proc/away_hearth_needs_fuel(obj/structure/S)
	if (istype(S, /obj/structure/brazier))
		var/obj/structure/brazier/B = S
		return B.anchored && B.on && B.fuel > 0 && B.fuel < AWAY_STOKE_BRAZIER_LOW
	if (istype(S, /obj/structure/oven/fireplace) && !istype(S, /obj/structure/oven/fireplace/practice))
		var/obj/structure/oven/fireplace/FP = S
		return FP.anchored && FP.on && FP.fuel > 0 && FP.fuel < AWAY_STOKE_HEARTH_LOW
	return FALSE

/// Stored solid fuel suitable for rates, nearest first.
/datum/agent_character/disconnect/away/proc/find_chore_fuel(list/rates)
	var/mob/living/human/H = body
	if (!rates)
		return null
	if (chore_item && chore_item.loc == H && !istype(chore_item, /obj/item/weapon/book) && solid_fuel_unit_value(chore_item, rates) > 0)
		return chore_item
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		if (istype(I, /obj/item/weapon/book) || has_failed(I) || claimed(I) || solid_fuel_unit_value(I, rates) <= 0)
			continue
		var/dist = away_dist(I, H)
		if (dist < best)
			best = dist
			. = I

/// TRUE for an empty open bucket or drink container that can hold drawn water.
/proc/away_empty_water_vessel(obj/item/I)
	if (!istype(I, /obj/item/weapon/reagent_containers/glass/bucket) && !istype(I, /obj/item/weapon/reagent_containers/food/drinks))
		return FALSE
	var/obj/item/weapon/reagent_containers/RG = I
	return RG.is_open_container() && RG.reagents && RG.reagents.total_volume <= 0 && RG.volume >= 10

/// Stored empty open vessel for water drawing, nearest first.
/datum/agent_character/disconnect/away/proc/find_empty_vessel()
	var/mob/living/human/H = body
	if (chore_item && chore_item.loc == H && away_empty_water_vessel(chore_item))
		return chore_item
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		if (!away_empty_water_vessel(I) || has_failed(I) || claimed(I))
			continue
		var/dist = away_dist(I, H)
		if (dist < best)
			best = dist
			. = I

/// TRUE when S is an unlocked clean water barrel, fountain or unpolluted non-dry well.
/proc/away_clean_water_source(obj/structure/S)
	if (istype(S, /obj/structure/reagent_dispensers/largebarrel/water) || istype(S, /obj/structure/reagent_dispensers/fountain))
		var/obj/structure/reagent_dispensers/D = S
		return !D.locked && disconnect_reagents_safe(D.reagents, TRUE) && D.reagents.total_volume >= 10
	if (istype(S, /obj/structure/sink/well))
		var/obj/structure/sink/well/W = S
		if (W.dirty || W.heat_dried() || W.volume <= 0 || W.has_nearby_fecal_waste() || W.well_flood_ingress())
			return FALSE
		return !W.well_cover_closed || istype(W.well_fitting(), /obj/structure/well_fitting/pump)
	return FALSE

/// Finds a low settlement fire to stoke or an empty stockpile vessel to fill with clean water.
/datum/agent_character/disconnect/away/proc/find_chore()
	var/mob/living/human/H = body
	if (!hand_free() && (!chore_item || chore_item.loc != H))
		return FALSE
	SET_WEAK(work_spot, null)
	var/best = INFINITY
	var/obj/structure/found
	var/chosen_task
	var/obj/item/chosen_item
	var/obj/item/empty_vessel
	var/looked_vessel = FALSE
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] != H.z || (row["kind"] in faction_work_area_kinds()))
			continue
		var/turf/middle = locate(round((row["x1"] + row["x2"]) / 2), round((row["y1"] + row["y2"]) / 2), H.z)
		if (!middle)
			continue
		for (var/obj/structure/S in range(AWAY_CHORE_SIGHT, middle))
			if (!site_open(S) || !length(fireside_tiles(S)))
				continue
			var/dist = away_dist(S, H)
			if (away_hearth_needs_fuel(S) && dist < best)
				var/obj/item/fuel = find_chore_fuel(away_chore_fuel_rates(S))
				if (fuel)
					best = dist
					found = S
					chosen_task = "stoke"
					chosen_item = fuel
					continue
			if (away_clean_water_source(S) && dist + 500 < best)
				if (!looked_vessel)
					looked_vessel = TRUE
					empty_vessel = find_empty_vessel()
				if (empty_vessel)
					best = dist + 500
					found = S
					chosen_task = "water"
					chosen_item = empty_vessel
	if (!found)
		return FALSE
	SET_WEAK(work_spot, found)
	SET_WEAK(chore_item, chosen_item)
	task = chosen_task
	return TRUE

/// TRUE while the chosen settlement chore still needs doing.
/datum/agent_character/disconnect/away/proc/chore_wanted()
	if (QDELETED(work_spot) || !site_open(work_spot) || !may_do("hauling") || !near_faction_stockpile(work_spot))
		return FALSE
	if (task == "stoke")
		return away_hearth_needs_fuel(work_spot) && !!find_chore_fuel(away_chore_fuel_rates(work_spot))
	if (task == "water")
		return away_clean_water_source(work_spot) && !!find_empty_vessel()
	return FALSE

/// Fetches a small batch of fuel or an empty vessel, then stokes the fire or draws water.
/datum/agent_character/disconnect/away/proc/work_chore()
	var/mob/living/human/H = body
	var/obj/structure/S = work_spot
	if (!istype(S))
		drop_site()
		return
	if (task == "stoke")
		var/list/rates = away_chore_fuel_rates(S)
		if (!chore_item || QDELETED(chore_item) || has_failed(chore_item) || (chore_item.loc != H && !away_goods_loose(chore_item)) || solid_fuel_unit_value(chore_item, rates) <= 0)
			SET_WEAK(chore_item, find_chore_fuel(rates))
		if (!chore_item)
			drop_site()
			return
		if (chore_item.loc != H)
			if (!hand_free())
				drop_site()
				return
			if (!stands_on(chore_item.loc, storey_of(chore_item)))
				walk_short_route(chore_item.loc, chore_item)
				return
			if (istype(chore_item, /obj/item/stack))
				var/obj/item/stack/ST = chore_item
				if (ST.amount > AWAY_STOKE_BATCH)
					var/obj/item/stack/part = ST.split(AWAY_STOKE_BATCH)
					if (part)
						SET_WEAK(chore_item, part)
			if (!bring_to_hand(chore_item))
				note_failed(chore_item)
				SET_WEAK(chore_item, null)
			return
		if (!same_storey(H, S) || !S.Adjacent(H))
			walk_short_route(fireside_tiles(S), S, null, storey_of(S))
			return
		if (!bring_to_hand(chore_item))
			note_failed(chore_item)
			return
		var/before_fuel = istype(S, /obj/structure/brazier) ? S:fuel : (istype(S, /obj/structure/oven) ? S:fuel : 0)
		H.use_by_hand(S, chore_item)
		var/after_fuel = !QDELETED(S) && (istype(S, /obj/structure/brazier) ? S:fuel : (istype(S, /obj/structure/oven) ? S:fuel : 0))
		if (after_fuel > before_fuel)
			stoked++
		else
			note_failed(S)
		if (!QDELETED(chore_item) && chore_item.loc == H)
			stash(chore_item)
		SET_WEAK(chore_item, null)
		SET_WEAK(work_spot, null)
		return

	if (task == "water")
		if (!chore_item || QDELETED(chore_item) || has_failed(chore_item) || (chore_item.loc != H && !away_goods_loose(chore_item)) || !away_empty_water_vessel(chore_item))
			SET_WEAK(chore_item, find_empty_vessel())
		if (!chore_item)
			drop_site()
			return
		if (chore_item.loc != H)
			if (!hand_free())
				drop_site()
				return
			fetch(chore_item)
			return
		if (!same_storey(H, S) || !S.Adjacent(H))
			walk_short_route(fireside_tiles(S), S, null, storey_of(S))
			return
		if (!bring_to_hand(chore_item))
			note_failed(chore_item)
			return
		var/obj/item/weapon/reagent_containers/RG = chore_item
		if (istype(S, /obj/structure/reagent_dispensers))
			RG.standard_dispenser_refill(H, S)
			finish_water_draw(S, RG)
			return
		draw_well_water(S, RG)

/// Draws water from a well in the background when a windlass, pump or deep rope takes time.
/datum/agent_character/disconnect/away/proc/draw_well_water(obj/structure/sink/well/W, obj/item/weapon/reagent_containers/RG)
	set waitfor = FALSE
	var/mob/living/human/H = body
	busy = TRUE
	try
		H.use_by_hand(W, RG)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE
	if (still_registered() && can_drive(controller))
		finish_water_draw(W, RG)

/datum/agent_character/disconnect/away/proc/finish_water_draw(obj/structure/S, obj/item/weapon/reagent_containers/RG)
	if (!QDELETED(RG) && RG.loc == body && RG.reagents && RG.reagents.total_volume > 0)
		water_drawn++
		stash(RG)
	else
		note_failed(S)
		if (!QDELETED(RG) && RG.loc == body)
			stash(RG)
	SET_WEAK(chore_item, null)
	SET_WEAK(work_spot, null)

#undef AWAY_STOKE_BRAZIER_LOW
#undef AWAY_STOKE_HEARTH_LOW
#undef AWAY_STOKE_BATCH
#undef AWAY_CHORE_SIGHT
#undef AWAY_CHORE_NEAR
#undef AWAY_THREAT_RANGE
#undef AWAY_ALARM_COOLDOWN
#undef AWAY_PEST_MAX_HP
