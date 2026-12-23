// Airships built by members working while away (docs/faction-plans.md). An airship
// sheet posted on the faction's work board is built at the airship yard
// (naval/airship_yard.dm) by the yard's own rules: its stock is filled from the
// stockpiles with what the sheet costs, the engines' machine parts are laid at the
// builder's feet, and the builder stands by while her deck is laid. She is left
// where she is laid, held in place, with her gas cells and tanks empty.
// Only posted sheets are built; workers never choose to build an airship.

/datum/agent_character/disconnect/away
	var/tmp/list/works_row // the plan of the airship or train found to build
	var/tmp/works_type // the workshop the "load" step fills

/// What a workshop of type stocks I as, or null.
/proc/away_stock_key(type, obj/item/I)
	if (!istype(I, /obj/item/stack))
		return null
	if (ispath(type, /obj/structure/car_workshop))
		return car_workshop_prototype(type).stock_key(I)
	var/static/obj/structure/rail_works/rail
	if (QDELETED(rail))
		rail = new(null)
		rail.should_save = FALSE
	return rail.stock_key(I)

/// TRUE when a worker may use Y, a workshop that builds from its own stock.
/datum/agent_character/disconnect/away/proc/yard_usable(obj/structure/car_workshop/Y)
	return !QDELETED(Y) && !Y.busy && !storey_of(Y) && Y.allowed(body) && site_open(Y) && length(workshop_stands(Y))

/// What a workshop with this stock still lacks of costs and machine parts, counting the stockpiles and what workers there carry, as text, or null.
/datum/agent_character/disconnect/away/proc/yard_lack(obj/structure/W, list/stock, list/costs, list/parts)
	var/mob/living/human/me = body
	var/list/goods = stored_items()
	for (var/mob/living/human/H in human_mob_list)
		if (H == me || (H.away_worker?.work_spot == W && H.civilization == me.civilization))
			for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
				goods |= I
	for (var/obj/item/I in works_turf(W))
		goods |= I
	var/list/have = list()
	for (var/obj/item/I as anything in goods)
		var/key = away_stock_key(W.type, I)
		if (key)
			var/obj/item/stack/S = I
			have[key] += S.amount
			continue
		for (var/part in parts)
			if (away_metal_part(I, part))
				have[part] += 1
	var/list/short = list()
	for (var/key in costs)
		var/n = costs[key] - (stock[key] || 0) - have[key]
		if (n > 0)
			short += "[n] [key == "casings" ? "sausage casings" : key]"
	for (var/part in parts)
		var/n = parts[part] - have[part]
		if (n > 0)
			var/obj/item/machine_part/kind = part
			short += "[n] metal [initial(kind.part_noun)][n > 1 ? "s" : ""]"
	return short.len ? english_list(short) : null

/// Sets works_step to "load" for a workshop of type whose stock is short of costs. Returns TRUE when it is filled, FALSE when this member has something to bring, null when others are bringing the rest.
/datum/agent_character/disconnect/away/proc/yard_filled(type, list/stock, list/costs)
	. = TRUE
	works_type = type
	for (var/key in costs)
		if ((stock[key] || 0) >= costs[key])
			continue
		. = null
		works_step = "load"
		works_want = key
		if (find_works_item())
			return FALSE

/// The posted airship to build at Y now, or null. The caller owns it. Sets works_code.
/datum/agent_character/disconnect/away/proc/wanted_airship(obj/structure/car_workshop/airship_yard/Y)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization)) // faction_plans.dm
		if (row["kind"] != "vehicle" || design_code_kind(row["code"]) != "AIR" || !faction_plan_place_fits(row, Y) || faction_plan_progress(row))
			continue
		var/claimant = faction_plan_claimant(row)
		if (claimant && claimant != owner)
			continue
		var/datum/air_draught/D = air_draught_from_code(row["code"])
		var/refusal = Y.air_sheet_refusal(H, D)
		if (!refusal && !(locate(/obj/structure/cable) in range(1, Y)))
			refusal = "The airship yard needs a power cable beside it."
		if (!refusal)
			var/lack = yard_lack(Y, Y.stock, D.costs(), engine_parts_total(D.engine_builds()))
			refusal = lack ? "Waiting for [lack] in the stockpiles." : null
		row["note"] = refusal
		if (!refusal)
			works_code = row["code"]
			works_row = row
			return D
		qdel(D)
	return null

/// Sets works_step for the yard Y. Returns FALSE when there is nothing for this member to do.
/datum/agent_character/disconnect/away/proc/airship_yard_step(obj/structure/car_workshop/airship_yard/Y)
	works_step = null
	works_want = null
	var/datum/air_draught/D = wanted_airship(Y)
	if (!D)
		return FALSE
	var/list/costs = D.costs()
	var/list/parts = engine_parts_total(D.engine_builds())
	qdel(D)
	var/filled = yard_filled(Y.type, Y.stock, costs)
	if (!filled)
		return !isnull(filled)
	for (var/part in parts)
		if (works_parts_near(Y, part) < parts[part])
			works_step = "parts"
			works_want = part
			return !!find_works_item()
	// As her builder will draw it (lay_air_sheet()).
	Y.powerneeded = 20
	var/powered = Y.draw_cable_power()
	Y.finish_work()
	if (!powered)
		works_row["note"] = "The airship yard's cable needs 20 power to build her."
		return FALSE
	works_step = "sheet"
	return !!find_works_item()

/// Does the step at the yard Y. Returns TRUE when it was done.
/datum/agent_character/disconnect/away/proc/airship_yard_action(obj/structure/car_workshop/airship_yard/Y)
	var/mob/living/human/H = body
	switch (works_step)
		if ("load")
			var/datum/air_draught/D = air_draught_from_code(works_code)
			var/list/costs = D?.costs()
			qdel(D)
			return length(costs) && Y.take_stock(stock, works_want, costs[works_want] - (Y.stock[works_want] || 0)) > 0
		if ("sheet")
			var/obj/item/ship_draught/sheet = drawn_sheet_in_hand()
			if (!sheet)
				return FALSE
			var/obj/structure/airship_helm/helm = Y.lay_air_sheet(H, sheet)
			if (!still_registered())
				return !!helm
			if (helm)
				vehicles_built++
			SET_WEAK(stock, null)
			stash_anywhere(sheet)
			return !!helm
	return FALSE
